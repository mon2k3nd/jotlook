import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/graphics/living_bubble_painter.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/moment.dart';
import '../../services/video_export_service.dart';
import '../../state/app_providers.dart';

enum MovieScope { day, month, year }

/// V5 Phim kỷ niệm (Memory Movie):
/// - Scope: Day / Month / Year chosen by user
/// - Target durations: 10s / 30s / 60s (shortens cleanly when few photos exist;
///   never loops meaninglessly)
/// - Chronological ordering prioritizing Live moments when available
/// - Toggle individual photos out before exporting
/// - Muted by default, live in-app preview, cancelable local MP4 export,
///   verifies file validity before opening OS share sheet, cleans temp files
class MemoryMovieScreen extends ConsumerStatefulWidget {
  const MemoryMovieScreen({
    super.key,
    this.initialYear,
    this.initialMonth,
    this.initialLocalDate,
  });

  final int? initialYear;
  final int? initialMonth;
  final String? initialLocalDate;

  @override
  ConsumerState<MemoryMovieScreen> createState() => _MemoryMovieScreenState();
}

class _MemoryMovieScreenState extends ConsumerState<MemoryMovieScreen> {
  MovieScope _scope = MovieScope.month;
  int _targetSeconds = 30;
  bool _includeAudio = false; // Muted by default per V5 spec
  late int _year;
  late int _month;
  late String _localDate;

  final Set<String> _excludedIds = {};
  bool _previewing = false;
  int _previewIndex = 0;
  Timer? _previewTimer;

  bool _exporting = false;
  bool _cancelRequested = false;
  File? _exportedFile;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = widget.initialYear ?? now.year;
    _month = widget.initialMonth ?? now.month;
    _localDate = widget.initialLocalDate ?? formatLocalDate(now);
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    if (_exporting) {
      unawaited(VideoExportService.instance.cancelSlideshowExport());
    }
    super.dispose();
  }

  List<Moment> _selectScopeMoments(List<Moment> visible) {
    final prefix = switch (_scope) {
      MovieScope.day => _localDate,
      MovieScope.month =>
        '${_year.toString().padLeft(4, '0')}-${_month.toString().padLeft(2, '0')}-',
      MovieScope.year => '${_year.toString().padLeft(4, '0')}-',
    };
    final matched = visible
        .where(
          (m) => _scope == MovieScope.day
              ? m.localDate == prefix
              : m.localDate.startsWith(prefix),
        )
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return matched;
  }

  /// Distributes photos chronologically up to target count, prioritizing Live
  /// photos if the candidate pool exceeds target clip budget.
  List<Moment> _buildStoryboard(List<Moment> included) {
    if (included.isEmpty) return const [];
    final maxPhotos = switch (_targetSeconds) {
      10 => 14,
      30 => 36,
      _ => 64,
    };
    if (included.length <= maxPhotos) return included;

    // Bucket chronologically across time so the full span is represented,
    // picking Live photos first inside each bucket.
    final out = <Moment>[];
    final bucketSize = included.length / maxPhotos;
    for (var i = 0; i < maxPhotos; i++) {
      final start = (i * bucketSize).floor();
      final end = math.min(included.length, ((i + 1) * bucketSize).ceil());
      final slice = included.sublist(start, math.max(start + 1, end));
      final pick = slice.firstWhere(
        (m) => m.hasVideo,
        orElse: () => slice.first,
      );
      out.add(pick);
    }
    return out;
  }

  /// Computes honest frame duration: shortens total duration cleanly when
  /// few photos exist instead of stretching or looping meaninglessly.
  int _frameDurationMsFor(int photoCount) {
    if (photoCount <= 0) return 1000;
    final ideal = (_targetSeconds * 1000 / photoCount).round();
    // Clamp per-photo hold between 550ms and 1800ms so 2 photos => ~3.6s, never 60s!
    return ideal.clamp(550, 1800);
  }

  void _togglePreview(List<Moment> storyboard) {
    if (_previewing) {
      _previewTimer?.cancel();
      setState(() => _previewing = false);
      return;
    }
    if (storyboard.isEmpty) return;
    final stepMs = _frameDurationMsFor(storyboard.length);
    setState(() {
      _previewing = true;
      _previewIndex = 0;
    });
    _previewTimer?.cancel();
    _previewTimer = Timer.periodic(Duration(milliseconds: stepMs), (t) {
      if (!mounted || !_previewing) {
        t.cancel();
        return;
      }
      if (_previewIndex + 1 >= storyboard.length) {
        t.cancel();
        setState(() => _previewing = false);
      } else {
        setState(() => _previewIndex++);
      }
    });
  }

  Future<void> _exportMovie(List<Moment> storyboard, bool isVi) async {
    if (_exporting || storyboard.isEmpty) return;
    if (!VideoExportService.instance.isSupported) {
      setState(() {
        _statusMessage = isVi
            ? 'Xuất video MP4 trên máy hiện hỗ trợ Android.'
            : 'Local MP4 export is currently supported on Android.';
      });
      return;
    }

    _previewTimer?.cancel();
    setState(() {
      _previewing = false;
      _exporting = true;
      _cancelRequested = false;
      _exportedFile = null;
      _statusMessage = null;
    });

    final frameMs = _frameDurationMsFor(storyboard.length);
    final outFile = await VideoExportService.instance.exportSlideshowMp4(
      moments: storyboard,
      frameDurationMs: frameMs,
      includeAudio: _includeAudio,
    );

    if (!mounted) return;
    if (_cancelRequested) {
      if (outFile != null && await outFile.exists()) {
        try {
          await outFile.delete();
        } catch (_) {}
      }
      setState(() {
        _exporting = false;
        _statusMessage = isVi ? 'Đã hủy xuất phim.' : 'Export cancelled.';
      });
      return;
    }

    final valid =
        outFile != null && await outFile.exists() && await outFile.length() > 2048;
    setState(() {
      _exporting = false;
      _exportedFile = valid ? outFile : null;
      _statusMessage = valid
          ? (isVi ? 'Đã tạo phim MP4 sẵn sàng chia sẻ.' : 'MP4 movie ready to share.')
          : (isVi
              ? 'Không thể xuất phim trên thiết bị này.'
              : 'Could not export MP4 on this device.');
    });
  }

  Future<void> _cancelExport() async {
    _cancelRequested = true;
    await VideoExportService.instance.cancelSlideshowExport();
  }

  Future<void> _shareExportedFile(bool isVi) async {
    final f = _exportedFile;
    if (f == null || !await f.exists() || await f.length() < 2048) return;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(f.path)],
        subject: isVi ? 'Phim kỷ niệm Jotlook' : 'Jotlook Memory Movie',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final settings = ref.watch(settingsControllerProvider);
    final isVi = AppL10n.of(context, settings.language).isVi;
    final all = ref.watch(momentsControllerProvider).value ?? const [];
    final visible = MemoryAccessPolicy.filterVisible(
      all,
      MemoryAccessContext(isAppLocked: false),
    );

    final scoped = _selectScopeMoments(visible);
    final included =
        scoped.where((m) => !_excludedIds.contains(m.id)).toList();
    final storyboard = _buildStoryboard(included);
    final frameMs = _frameDurationMsFor(storyboard.length);
    final actualSec =
        storyboard.isEmpty ? 0 : ((storyboard.length * frameMs) / 1000).round();

    final currentPreview = storyboard.isEmpty
        ? null
        : storyboard[_previewIndex.clamp(0, storyboard.length - 1)];

    return Scaffold(
      backgroundColor: tokens.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          PhotoAmbientAura(
            dominantColorArgb: currentPreview?.dominantColor,
            alignment: const Alignment(0, -0.25),
            radius: 0.90,
            intensity: 0.90,
          ),
          SafeArea(
            child: Column(
              children: [
                JotlookTopBar(
                  left: StrokeIconButton(
                    icon: LucideIcons.arrowLeft,
                    tooltip: isVi ? 'Quay lại' : 'Back',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  center: Text(
                    isVi ? 'Phim kỷ niệm' : 'Memory Movie',
                    style: JotlookTypography.title(tokens.textPrimary),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                    children: [
                      // Sleek unified Scope selector (Day / Month / Year)
                      JotlookSlidingSegment<MovieScope>(
                        value: _scope,
                        height: 40,
                        options: [
                          (MovieScope.day, isVi ? 'Ngày' : 'Day'),
                          (MovieScope.month, isVi ? 'Tháng' : 'Month'),
                          (MovieScope.year, isVi ? 'Năm' : 'Year'),
                        ],
                        onChanged: (s) => setState(() {
                          _scope = s;
                          _previewIndex = 0;
                          _exportedFile = null;
                        }),
                      ),
                      const SizedBox(height: 10),

                      // Date/Month/Year stepper
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          StrokeIconButton(
                            icon: LucideIcons.chevronLeft,
                            size: 20,
                            color: tokens.textSecondary,
                            tooltip: isVi ? 'Trước' : 'Previous',
                            onTap: () => _stepPeriod(-1),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _periodLabel(isVi),
                            style: JotlookTypography.label(
                              tokens.textPrimary,
                              weight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          StrokeIconButton(
                            icon: LucideIcons.chevronRight,
                            size: 20,
                            color: tokens.textSecondary,
                            tooltip: isVi ? 'Sau' : 'Next',
                            onTap: () => _stepPeriod(1),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Preview frame with sculptural shadow & optical edge
                      Center(
                        child: SizedBox(
                          width: 248,
                          height: 248,
                          child: currentPreview == null
                              ? Container(
                                  decoration: BoxDecoration(
                                    color: tokens.surface,
                                    borderRadius: JotlookRadius.brXl,
                                    border: Border.all(
                                      color: tokens.hairline,
                                      width: 0.75,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.all(20),
                                  child: Text(
                                    isVi
                                        ? 'Không có ảnh trong khoảng thời gian này.'
                                        : 'No photos in this period.',
                                    textAlign: TextAlign.center,
                                    style: JotlookTypography.body(
                                      tokens.textSecondary,
                                    ),
                                  ),
                                )
                              : Stack(
                                  fit: StackFit.expand,
                                  clipBehavior: Clip.none,
                                  children: [
                                    IgnorePointer(
                                      child: CustomPaint(
                                        painter: OrganicBlobShadowPainter(
                                          spec:
                                              currentPreview.effectiveBlobSpec,
                                          isDark: tokens.isDark,
                                          ambientTint: PhotoAmbientAura
                                              .resolveAmbientColor(
                                            currentPreview.dominantColor,
                                            isDark: tokens.isDark,
                                          ),
                                          elevation: 1.05,
                                        ),
                                      ),
                                    ),
                                    ClipPath(
                                      clipper: OrganicBlobClipper(
                                        currentPreview.effectiveBlobSpec,
                                      ),
                                      child: RelativeImage(
                                        relativePath: currentPreview.imagePath,
                                        cacheWidth: 640,
                                      ),
                                    ),
                                    IgnorePointer(
                                      child: CustomPaint(
                                        painter: LivingBubbleOverlayPainter(
                                          path: OrganicBlobPathGenerator
                                              .buildPath(
                                            const Size.square(248),
                                            currentPreview.effectiveBlobSpec,
                                          ),
                                          tokens: tokens,
                                          intensity: 0.9,
                                        ),
                                      ),
                                    ),
                                    Align(
                                      alignment: Alignment.bottomCenter,
                                      child: Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 12),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 11,
                                            vertical: 4.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black
                                                .withValues(alpha: 0.56),
                                            borderRadius: JotlookRadius.brFull,
                                          ),
                                          child: Text(
                                            '${storyboard.length} ${isVi ? 'ảnh' : 'photos'} · ~${actualSec}s',
                                            style: JotlookTypography.numeric(
                                              const Color(0xFFFBFBFA),
                                              size: 12,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Sleek unified Duration selector (10s / 30s / 60s)
                      JotlookSlidingSegment<int>(
                        value: _targetSeconds,
                        height: 38,
                        options: const [
                          (10, '10s'),
                          (30, '30s'),
                          (60, '60s'),
                        ],
                        onChanged: (sec) => setState(() {
                          _targetSeconds = sec;
                          _exportedFile = null;
                        }),
                      ),
                      const SizedBox(height: 14),

                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: tokens.hairline,
                            width: 0.75,
                          ),
                        ),
                        child: SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            isVi
                                ? 'Kèm âm thanh ghi chú'
                                : 'Include voice memos',
                            style: JotlookTypography.body(tokens.textPrimary)
                                .copyWith(fontSize: 15),
                          ),
                          subtitle: Text(
                            isVi ? 'Mặc định tắt tiếng.' : 'Muted by default.',
                            style:
                                JotlookTypography.caption(tokens.textSecondary),
                          ),
                          value: _includeAudio,
                          onChanged: (v) => setState(() {
                            _includeAudio = v;
                            _exportedFile = null;
                          }),
                        ),
                      ),

                      // Photo inclusion strip (let user drop unwanted photos before export)
                      if (scoped.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          isVi
                              ? 'Chạm ảnh để bỏ khỏi phim (${included.length}/${scoped.length})'
                              : 'Tap photos to exclude (${included.length}/${scoped.length})',
                          style: JotlookTypography.caption(tokens.textSecondary),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 68,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: scoped.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (_, idx) {
                              final m = scoped[idx];
                              final isExcluded = _excludedIds.contains(m.id);
                              return GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    if (isExcluded) {
                                      _excludedIds.remove(m.id);
                                    } else {
                                      _excludedIds.add(m.id);
                                    }
                                    _exportedFile = null;
                                  });
                                },
                                child: AnimatedOpacity(
                                  duration: const Duration(milliseconds: 160),
                                  opacity: isExcluded ? 0.30 : 1.0,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(13),
                                    child: SizedBox(
                                      width: 64,
                                      height: 64,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          RelativeImage(
                                            relativePath: m.thumbPath,
                                            cacheWidth: 160,
                                          ),
                                          if (isExcluded)
                                            Container(
                                              color: Colors.black
                                                  .withValues(alpha: 0.45),
                                              alignment: Alignment.center,
                                              child: const Icon(
                                                LucideIcons.x,
                                                size: 18,
                                                color: Color(0xFFFBFBFA),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],

                      const SizedBox(height: 22),

                      // Actions: Preview / Export / Cancel / Share (only when valid!)
                      if (_exporting) ...[
                        const LinearProgressIndicator(),
                        const SizedBox(height: 12),
                        JotlookButton(
                          label: isVi ? 'Hủy xuất phim' : 'Cancel export',
                          variant: JotlookButtonVariant.outline,
                          fullWidth: true,
                          onPressed: _cancelExport,
                        ),
                      ] else ...[
                        Row(
                          children: [
                            Expanded(
                              child: JotlookButton(
                                label: _previewing
                                    ? (isVi ? 'Dừng xem' : 'Stop')
                                    : (isVi ? 'Xem trước' : 'Preview'),
                                icon: _previewing
                                    ? LucideIcons.square
                                    : LucideIcons.play,
                                variant: JotlookButtonVariant.secondary,
                                onPressed: storyboard.isEmpty
                                    ? null
                                    : () => _togglePreview(storyboard),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: JotlookButton(
                                label: isVi ? 'Xuất MP4' : 'Export MP4',
                                icon: LucideIcons.film,
                                onPressed: storyboard.isEmpty
                                    ? null
                                    : () => unawaited(
                                          _exportMovie(storyboard, isVi),
                                        ),
                              ),
                            ),
                          ],
                        ),
                        if (_exportedFile != null) ...[
                          const SizedBox(height: 12),
                          JotlookButton(
                            label: isVi ? 'Chia sẻ phim MP4' : 'Share MP4 Movie',
                            icon: LucideIcons.share2,
                            fullWidth: true,
                            onPressed: () =>
                                unawaited(_shareExportedFile(isVi)),
                          ),
                        ],
                      ],

                      if (_statusMessage != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _statusMessage!,
                          textAlign: TextAlign.center,
                          style: JotlookTypography.caption(tokens.textSecondary),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _stepPeriod(int delta) {
    setState(() {
      _exportedFile = null;
      _previewIndex = 0;
      switch (_scope) {
        case MovieScope.day:
          final dt = parseLocalDate(_localDate).add(Duration(days: delta));
          _localDate = formatLocalDate(dt);
        case MovieScope.month:
          var m = _month + delta;
          var y = _year;
          if (m < 1) {
            m = 12;
            y--;
          } else if (m > 12) {
            m = 1;
            y++;
          }
          _month = m;
          _year = y;
        case MovieScope.year:
          _year += delta;
      }
    });
  }

  String _periodLabel(bool isVi) {
    return switch (_scope) {
      MovieScope.day => _localDate,
      MovieScope.month =>
        isVi ? 'Tháng $_month, $_year' : '$_month / $_year',
      MovieScope.year => '$_year',
    };
  }
}
