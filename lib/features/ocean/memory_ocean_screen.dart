import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/moment.dart';
import '../../data/repositories/chain_fusion_repository.dart';
import '../../services/audio_bite_service.dart';
import '../../services/performance_profile_service.dart';
import '../../state/app_providers.dart';
import '../calendar/day_timeline_screen.dart';
import '../camera/time_window_screen.dart';
import '../chains/memory_chains_screen.dart';

enum OceanExploreMode {
  all,
  year,
  month,
  color,
  mood,
  location,
  space,
  sound,
  favorites,
}

/// V2 Sections 06 & 10 (T23 & T27) — Memory Ocean & Accessible Memory Fusion:
/// - 9 Explore Modes + Zoom-Out Spatial Clustering (LOD) + Viewport Capping so
///   10,000+ libraries stay smooth without loading all bitmaps into RAM!
/// - Tap to open, Multi-select + Fuse into reversible Memory Chain or Time Window.
/// - Strictly enforces [MemoryAccessPolicy] (zero locked/sealed/trashed leaks).
class MemoryOceanScreen extends ConsumerStatefulWidget {
  const MemoryOceanScreen({super.key, this.embedded = false});

  /// True when hosted inside Memories -> `Giọt ảnh` view switcher so it omits
  /// its own redundant Scaffold & TopBar (V4.0 Section C).
  final bool embedded;

  @override
  ConsumerState<MemoryOceanScreen> createState() => _MemoryOceanScreenState();
}

class _MemoryOceanScreenState extends ConsumerState<MemoryOceanScreen> {
  final TransformationController _transformCtrl = TransformationController();
  OceanExploreMode _mode = OceanExploreMode.all;
  bool _multiSelect = false;
  final Set<String> _selectedIds = {};
  double _currentScale = 1.0;

  // Interactive drag-to-fuse metaball proximity state (V2 Section 10)
  String? _draggingId;
  Offset? _dragCenter;
  String? _fuseCandidateId;
  Offset? _fuseCandidateCenter;

  @override
  void initState() {
    super.initState();
    _transformCtrl.addListener(_onTransformChanged);
    // Center the initial InteractiveViewer camera directly over the droplet
    // constellation center (560, 460) instead of blank top-left (0, 0)!
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final size = MediaQuery.sizeOf(context);
      final dx = (size.width / 2.0) - 560.0;
      final dy = ((size.height - 180.0) / 2.0) - 460.0;
      _transformCtrl.value = Matrix4.translationValues(dx, dy, 0.0);
    });
  }

  void _onTransformChanged() {
    final s = _transformCtrl.value.getMaxScaleOnAxis();
    if ((s - _currentScale).abs() > 0.05 && mounted) {
      setState(() => _currentScale = s);
    }
  }

  @override
  void dispose() {
    unawaited(AudioBiteService.instance.stopPlayback());
    _transformCtrl.removeListener(_onTransformChanged);
    _transformCtrl.dispose();
    super.dispose();
  }

  List<Moment> _filterByMode(List<Moment> visible) {
    final now = DateTime.now();
    return switch (_mode) {
      OceanExploreMode.all => visible,
      OceanExploreMode.year =>
        visible.where((m) => m.localDate.startsWith('${now.year}-')).toList(),
      OceanExploreMode.month => visible
          .where(
            (m) => m.localDate.startsWith(
              '${now.year}-${now.month.toString().padLeft(2, '0')}-',
            ),
          )
          .toList(),
      OceanExploreMode.color => List<Moment>.from(visible)
        ..sort(
          (a, b) => (a.dominantColor ?? 0).compareTo(b.dominantColor ?? 0),
        ),
      OceanExploreMode.mood => visible.where((m) => m.moodLevel != null).toList(),
      OceanExploreMode.location =>
        visible.where((m) => m.hasVisibleCoordinates).toList(),
      OceanExploreMode.space => visible,
      OceanExploreMode.sound => visible.where((m) => m.hasAudio).toList(),
      OceanExploreMode.favorites =>
        visible.where((m) => m.isFavorite).toList(),
    };
  }

  String _modeLabel(OceanExploreMode m, bool isVi) => switch (m) {
        OceanExploreMode.all => isVi ? 'Tất cả' : 'All',
        OceanExploreMode.year => isVi ? 'Năm nay' : 'Year',
        OceanExploreMode.month => isVi ? 'Tháng này' : 'Month',
        OceanExploreMode.color => isVi ? 'Màu sắc' : 'Color',
        OceanExploreMode.mood => isVi ? 'Cảm xúc' : 'Mood',
        OceanExploreMode.location => isVi ? 'Địa điểm' : 'Places',
        OceanExploreMode.space => isVi ? 'Không gian' : 'Space',
        OceanExploreMode.sound => isVi ? 'Âm thanh' : 'Sound',
        OceanExploreMode.favorites => isVi ? 'Yêu thích' : 'Favorites',
      };

  Future<void> _openFusionSheet(List<Moment> selected, bool isVi) async {
    if (selected.length < 2) return;
    final tokens = context.tokens;
    final action = await showJotlookFrostedSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const JotlookSheetHandle(),
              Text(
                isVi
                    ? 'Hợp nhất ${selected.length} giọt ký ức (Memory Fusion)'
                    : 'Fuse ${selected.length} Memory Drops',
                style: JotlookTypography.title(tokens.textPrimary),
              ),
              const SizedBox(height: 6),
              Text(
                isVi
                    ? 'Hợp nhất không sửa đổi hay xóa ảnh gốc — luôn có thể tách lại trong Chuỗi Ký Ức.'
                    : 'Fusion never mutates original photos and can always be split/undone.',
                style: JotlookTypography.caption(tokens.textSecondary),
              ),
              const SizedBox(height: 16),
              JotlookButton(
                label: isVi ? 'Tạo Chuỗi Ký Ức mới' : 'Create Memory Chain',
                icon: LucideIcons.link2,
                fullWidth: true,
                onPressed: () => Navigator.pop(ctx, 'chain'),
              ),
              const SizedBox(height: 10),
              JotlookButton(
                label: isVi
                    ? 'So sánh trong Time Window'
                    : 'Compare in Time Window',
                icon: LucideIcons.layers,
                variant: JotlookButtonVariant.secondary,
                fullWidth: true,
                onPressed: () => Navigator.pop(ctx, 'window'),
              ),
            ],
          ),
        ),
      ),
    );
    if (action == null || !mounted) return;

    if (action == 'window') {
      await Navigator.of(context).push(
        JotlookPageRoute(
          direction: JotlookSlideDirection.fromRight,
          builder: (_) => TimeWindowScreen(initialAnchorMoment: selected.first),
        ),
      );
      return;
    }

    if (action == 'chain') {
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      final chainId = const Uuid().v4();
      final fusionId = const Uuid().v4();
      final title = isVi
          ? 'Hợp nhất ${selected.first.localDate}'
          : 'Fusion ${selected.first.localDate}';
      final repo = ref.read(chainFusionRepositoryProvider);
      await repo.upsertChain(
        MemoryChain(
          id: chainId,
          name: title,
          coverMomentId: selected.first.id,
          createdAt: now,
          updatedAt: now,
        ),
      );
      for (var i = 0; i < selected.length; i++) {
        await repo.addMomentToChain(
          chainId: chainId,
          momentId: selected[i].id,
          sortOrder: i,
        );
      }
      await repo.recordFusion(
        MemoryFusionRecord(
          id: fusionId,
          kind: 'chain',
          title: title,
          momentIds: selected.map((e) => e.id).toList(),
          linkedChainId: chainId,
          createdAt: now,
        ),
      );
      setState(() {
        _multiSelect = false;
        _selectedIds.clear();
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isVi
                ? 'Đã hợp nhất thành Chuỗi Ký Ức (có thể tách bất kỳ lúc nào).'
                : 'Fused into a reversible Memory Chain.',
          ),
          action: SnackBarAction(
            label: isVi ? 'Mở' : 'Open',
            onPressed: () => Navigator.of(context).push(
              JotlookPageRoute(
                direction: JotlookSlideDirection.fromRight,
                builder: (_) => const MemoryChainsScreen(),
              ),
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final settings = ref.watch(settingsControllerProvider);
    final l10n = AppL10n.of(context, settings.language);
    final isVi = l10n.isVi;
    final reduceMotion = JotlookMotion.reduceMotion(context);
    final budget = PerformanceProfileService.resolve(
      mode: settings.performanceTier,
      reduceMotion: reduceMotion,
    );

    final all = ref.watch(momentsControllerProvider).value ?? const [];
    final visible = MemoryAccessPolicy.filterVisible(
      all,
      MemoryAccessContext(isAppLocked: false),
    );
    final filtered = _filterByMode(visible);
    final capped = filtered.take(budget.oceanVisibleDropCap).toList();
    final isClusteredLod = _currentScale < 0.72 || filtered.length > budget.oceanVisibleDropCap;

    // Group into month clusters for Zoom-Out LOD (never renders 10,000 individual bitmaps!)
    final clustersByMonth = <String, List<Moment>>{};
    for (final m in filtered) {
      final key = m.localDate.length >= 7 ? m.localDate.substring(0, 7) : m.localDate;
      clustersByMonth.putIfAbsent(key, () => []).add(m);
    }
    final clusterEntries = clustersByMonth.entries.toList()
      ..sort((a, b) => b.key.compareTo(a.key));

    final bodyColumn = Column(
      children: [
        if (!widget.embedded)
          JotlookTopBar(
            left: StrokeIconButton(
              icon: LucideIcons.arrowLeft,
              tooltip: isVi ? 'Quay lại' : 'Back',
              onTap: () => Navigator.of(context).pop(),
            ),
            center: Text(
              isVi ? 'Giọt ảnh' : 'Drops',
              style: JotlookTypography.title(tokens.textPrimary)
                  .copyWith(fontSize: 16),
            ),
            right: StrokeIconButton(
              icon: _multiSelect ? LucideIcons.check : LucideIcons.gitMerge,
              color: _multiSelect ? tokens.brandAccent : tokens.textPrimary,
              tooltip: isVi ? 'Chọn nhiều' : 'Multi-select',
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _multiSelect = !_multiSelect;
                  if (!_multiSelect) _selectedIds.clear();
                });
              },
            ),
          ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  for (var idx = 0; idx < OceanExploreMode.values.length; idx++)
                    () {
                      final mode = OceanExploreMode.values[idx];
                      final sel = _mode == mode;
                      return Padding(
                        padding: EdgeInsets.only(
                          right: idx < OceanExploreMode.values.length - 1 ? 8 : 0,
                        ),
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _mode = mode);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: sel
                                  ? tokens.brandAccent.withValues(alpha: 0.16)
                                  : tokens.surface,
                              borderRadius: JotlookRadius.brFull,
                              border: Border.all(
                                color: sel ? tokens.brandAccent : tokens.hairline,
                                width: 0.85,
                              ),
                            ),
                            child: Text(
                              _modeLabel(mode, isVi),
                              style: JotlookTypography.caption(
                                sel ? tokens.brandAccent : tokens.textSecondary,
                              ).copyWith(
                                fontWeight:
                                    sel ? FontWeight.w600 : FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                      );
                    }(),
                ],
              ),
            ),
            Divider(height: 1, thickness: 0.75, color: tokens.hairline),
            Expanded(
              child: filtered.isEmpty
                  ? JotlookEmptyState(
                      icon: LucideIcons.waves,
                      title: isVi
                          ? 'Đại dương đang chờ những giọt ký ức'
                          : 'Your Memory Ocean awaits',
                      subtitle: isVi
                          ? 'Mỗi khoảnh khắc được hiển thị theo đúng dấu vân tay Memory DNA và bảng màu thật. Kỷ niệm đang khóa không xuất hiện ở đây.'
                          : 'Each memory floats with its unique Memory DNA shape and real color. Sealed or deleted items never appear.',
                    )
                  : InteractiveViewer(
                      transformationController: _transformCtrl,
                      minScale: 0.45,
                      maxScale: 2.6,
                      boundaryMargin: const EdgeInsets.all(240),
                      constrained: false,
                      child: SizedBox(
                        width: 1120,
                        height: 920,
                        child: Stack(
                          children: [
                            if (_dragCenter != null &&
                                _fuseCandidateCenter != null)
                              IgnorePointer(
                                child: CustomPaint(
                                  size: const Size(1120, 920),
                                  painter: _MetaballBridgePainter(
                                    a: _dragCenter!,
                                    b: _fuseCandidateCenter!,
                                    color: tokens.brandAccent,
                                  ),
                                ),
                              ),
                            if (isClusteredLod && _currentScale < 0.72)
                              for (var i = 0; i < clusterEntries.length; i++)
                                _buildClusterDrop(
                                  index: i,
                                  monthKey: clusterEntries[i].key,
                                  group: clusterEntries[i].value,
                                  tokens: tokens,
                                )
                            else
                              for (var i = 0; i < capped.length; i++)
                                _buildSingleDrop(
                                  index: i,
                                  moment: capped[i],
                                  allCapped: capped,
                                  tokens: tokens,
                                  thumbCacheW: budget.thumbnailCacheWidth,
                                  isVi: isVi,
                                ),
                          ],
                        ),
                      ),
                    ),
            ),
            if (_multiSelect && _selectedIds.length >= 2)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: JotlookButton(
                    label: isVi
                        ? 'Hợp nhất ${_selectedIds.length} giọt (Memory Fusion)'
                        : 'Fuse ${_selectedIds.length} Drops (Memory Fusion)',
                    icon: LucideIcons.gitMerge,
                    fullWidth: true,
                    onPressed: () {
                      final picked = filtered
                          .where((m) => _selectedIds.contains(m.id))
                          .toList();
                      _openFusionSheet(picked, isVi);
                    },
                  ),
                ),
              ),
          ],
        );

    if (widget.embedded) {
      return bodyColumn;
    }
    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(child: bodyColumn),
    );
  }

  Widget _buildClusterDrop({
    required int index,
    required String monthKey,
    required List<Moment> group,
    required JotlookThemeTokens tokens,
  }) {
    final angle = index * 2.39996;
    final radius = 90.0 + math.sqrt(index + 1) * 95.0;
    final x = 560.0 + math.cos(angle) * radius - 52;
    final y = 460.0 + math.sin(angle) * radius - 52;
    final color = Color(group.first.dominantColor ?? 0xFF398BC8);

    return Positioned(
      left: x.clamp(24.0, 990.0),
      top: y.clamp(24.0, 790.0),
      child: GestureDetector(
        onTap: () {
          _transformCtrl.value = Matrix4.identity();
          setState(() => _currentScale = 1.0);
        },
        child: Container(
          width: 104,
          height: 104,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: 0.24),
            border: Border.all(color: color, width: 1.4),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${group.length}',
                style: JotlookTypography.numeric(
                  tokens.textPrimary,
                  size: 20,
                  weight: FontWeight.w700,
                ),
              ),
              Text(
                monthKey,
                style: JotlookTypography.numeric(
                  tokens.textSecondary,
                  size: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Offset _baseDropCenter(int index) {
    final angle = index * 2.39996;
    final radius = 48.0 + math.sqrt(index + 1) * 58.0;
    return Offset(
      (560.0 + math.cos(angle) * radius).clamp(64.0, 1056.0),
      (460.0 + math.sin(angle) * radius).clamp(64.0, 856.0),
    );
  }

  Widget _buildSingleDrop({
    required int index,
    required Moment moment,
    required List<Moment> allCapped,
    required JotlookThemeTokens tokens,
    required int thumbCacheW,
    required bool isVi,
  }) {
    final dropSize = moment.isFavorite ? 92.0 : 76.0;
    final baseCenter = _baseDropCenter(index);
    final isDragging = _draggingId == moment.id;
    final activeCenter = isDragging && _dragCenter != null
        ? _dragCenter!
        : baseCenter;
    final x = activeCenter.dx - dropSize / 2;
    final y = activeCenter.dy - dropSize / 2;
    final dna = moment.effectiveMemoryDna;
    final selected =
        _selectedIds.contains(moment.id) || _fuseCandidateId == moment.id;

    return Positioned(
      left: x.clamp(12.0, 1020.0),
      top: y.clamp(12.0, 820.0),
      child: GestureDetector(
        onLongPress: moment.hasAudio
            ? () {
                HapticFeedback.lightImpact();
                AudioBiteService.instance.togglePlayback(
                  momentId: moment.id,
                  relativeAudioPath: moment.audioPath!,
                );
              }
            : null,
        onPanStart: (_) {
          HapticFeedback.selectionClick();
          setState(() {
            _draggingId = moment.id;
            _dragCenter = baseCenter;
            _fuseCandidateId = null;
            _fuseCandidateCenter = null;
          });
        },
        onPanUpdate: (details) {
          final nextCenter = (_dragCenter ?? baseCenter) + details.delta;
          String? nearestId;
          Offset? nearestCenter;
          var bestDist = 92.0;
          for (var j = 0; j < allCapped.length; j++) {
            final other = allCapped[j];
            if (other.id == moment.id) continue;
            final oc = _baseDropCenter(j);
            final d = (oc - nextCenter).distance;
            if (d < bestDist) {
              bestDist = d;
              nearestId = other.id;
              nearestCenter = oc;
            }
          }
          if (nearestId != _fuseCandidateId && nearestId != null) {
            HapticFeedback.lightImpact();
          }
          setState(() {
            _dragCenter = nextCenter;
            _fuseCandidateId = nearestId;
            _fuseCandidateCenter = nearestCenter;
          });
        },
        onPanEnd: (_) {
          final targetId = _fuseCandidateId;
          setState(() {
            _draggingId = null;
            _dragCenter = null;
            _fuseCandidateId = null;
            _fuseCandidateCenter = null;
          });
          if (targetId != null) {
            final partner =
                allCapped.where((m) => m.id == targetId).firstOrNull;
            if (partner != null) {
              _openFusionSheet([moment, partner], isVi);
            }
          }
        },
        onPanCancel: () => setState(() {
          _draggingId = null;
          _dragCenter = null;
          _fuseCandidateId = null;
          _fuseCandidateCenter = null;
        }),
        onTap: () {
          HapticFeedback.selectionClick();
          if (_multiSelect) {
            setState(() {
              if (selected) {
                _selectedIds.remove(moment.id);
              } else {
                _selectedIds.add(moment.id);
              }
            });
            return;
          }
          Navigator.of(context).push(
            JotlookPageRoute(
              direction: JotlookSlideDirection.fromRight,
              builder: (_) =>
                  DayTimelineScreen(initialLocalDate: moment.localDate),
            ),
          );
        },
        child: SizedBox(
          width: dropSize,
          height: dropSize,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipPath(
                clipper: OrganicBlobClipper(dna.effectiveBlobSpec),
                child: RelativeImage(
                  relativePath: moment.thumbPath,
                  cacheWidth: thumbCacheW,
                ),
              ),
              IgnorePointer(
                child: CustomPaint(
                  painter: OrganicBlobBorderPainter(
                    spec: dna.effectiveBlobSpec,
                    color: selected
                        ? tokens.brandAccent
                        : Color(dna.dominantColor)
                            .withValues(alpha: dna.borderLuminanceAlpha),
                    strokeWidth: selected ? 2.4 : 1.0,
                  ),
                ),
              ),
              if (moment.hasAudio || moment.hasVideo)
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      moment.hasVideo ? LucideIcons.play : LucideIcons.volume2,
                      size: 11,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Renders an organic surface-tension Metaball bridge connecting two nearby
/// droplets during drag-to-fuse interaction (V2 Section 10).
class _MetaballBridgePainter extends CustomPainter {
  const _MetaballBridgePainter({
    required this.a,
    required this.b,
    required this.color,
  });

  final Offset a;
  final Offset b;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
    final dir = b - a;
    final len = dir.distance;
    if (len < 4) return;
    final perp = Offset(-dir.dy / len, dir.dx / len);
    final neck = (22.0 - len * 0.14).clamp(6.0, 20.0);

    final path = Path()
      ..moveTo(a.dx + perp.dx * 22, a.dy + perp.dy * 22)
      ..quadraticBezierTo(
        mid.dx + perp.dx * neck,
        mid.dy + perp.dy * neck,
        b.dx + perp.dx * 22,
        b.dy + perp.dy * 22,
      )
      ..lineTo(b.dx - perp.dx * 22, b.dy - perp.dy * 22)
      ..quadraticBezierTo(
        mid.dx - perp.dx * neck,
        mid.dy - perp.dy * neck,
        a.dx - perp.dx * 22,
        a.dy - perp.dy * 22,
      )
      ..close();

    canvas.drawPath(
      path,
      Paint()..color = color.withValues(alpha: 0.34),
    );
    canvas.drawCircle(
      b,
      46,
      Paint()
        ..color = color.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _MetaballBridgePainter old) =>
      old.a != a || old.b != b || old.color != color;
}
