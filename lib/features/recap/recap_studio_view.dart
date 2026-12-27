import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/security/recap_scope_guard.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/jotlook_persona.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/journey.dart';
import '../../data/models/moment.dart';
import '../../services/audio_bite_service.dart';
import '../../services/local_intelligence_service.dart';
import '../../services/pdf_memory_book_service.dart';
import '../../services/video_export_service.dart';
import '../../state/app_providers.dart';
import '../../state/root_nav_provider.dart';
import 'living_film_reel_dialog.dart';
import 'recap_studio_catalog.dart';
import 'v2_recap_templates_screen.dart';

enum RecapScope { day, month, year, journey }

enum RecapAspectRatio { story9x16, post4x5 }

enum RecapTemplate {
  poster,
  colorMosaic,
  contactSheet,
  receipt,
  film,
}

enum CreateOutputKind { photoCard, shortFilm, photoBook }

/// Focused, calm `Tạo / Create` Studio (V4.0 Section A4 & C).
///
/// Only 3 clear destinations:
/// 1. `Thiệp ảnh` (Photo Card PNG — 8 genuinely distinct finished layouts)
/// 2. `Phim ngắn` (Short Film MP4 — shown only when platform supports it)
/// 3. `Sách ảnh` (Photo Book PDF — paper size/orientation shown ONLY here!)
///
/// Linear flow: Content scope (auto-skipped if pre-selected from Memories!) ->
/// Layout / Options -> Live Preview -> Save / Share, with fresh SQLite policy
/// re-validation right before render AND right before share!
class RecapStudioView extends ConsumerStatefulWidget {
  const RecapStudioView({
    super.key,
    required this.allMoments,
    required this.journeys,
    required this.selectedYear,
    required this.selectedMonth,
    required this.l10n,
    required this.isPro,
    this.personaProfile = const PersonaProfile(),
    this.isRootTab = false,
  });

  final List<Moment> allMoments;
  final List<Journey> journeys;
  final int selectedYear;
  final int selectedMonth;
  final AppL10n l10n;
  final bool isPro;
  final PersonaProfile personaProfile;
  final bool isRootTab;

  @override
  ConsumerState<RecapStudioView> createState() => _RecapStudioViewState();
}

class _RecapStudioViewState extends ConsumerState<RecapStudioView> {
  final GlobalKey _posterKey = GlobalKey();
  CreateOutputKind _outputKind = CreateOutputKind.photoCard;
  RecapScope _scope = RecapScope.month;
  RecapAspectRatio _aspect = RecapAspectRatio.post4x5;
  RecapLayoutId _cardLayout = RecapLayoutId.calendarPoster;
  late int _year;
  late int _month;
  String? _selectedJourneyId;
  bool _darkCard = true;
  bool _includeLocationOnBook = false;
  MemoryBookTheme _pdfTheme = MemoryBookTheme.editorial;
  MemoryBookPaperSize _pdfPaper = MemoryBookPaperSize.a4;
  MemoryBookOrientation _pdfOrientation = MemoryBookOrientation.portrait;
  bool _busy = false;
  List<String>? _autoBestSelectionIds;

  @override
  void initState() {
    super.initState();
    _year = widget.selectedYear;
    _month = widget.selectedMonth;
    _selectedJourneyId =
        widget.journeys.isNotEmpty ? widget.journeys.first.id : null;
  }

  double get _canvasAspectRatio =>
      _aspect == RecapAspectRatio.story9x16 ? (9.0 / 16.0) : (4.0 / 5.0);

  List<String>? get _explicitSelectedIds {
    final fromNav = ref.read(rootNavControllerProvider).recapSelectedMomentIds;
    if (fromNav != null && fromNav.isNotEmpty) return fromNav;
    return _autoBestSelectionIds;
  }

  String _scopeLabel(bool isVi) {
    final navLabel = ref.read(rootNavControllerProvider).recapScopeLabel;
    if (navLabel != null && navLabel.isNotEmpty) return navLabel;
    if (_autoBestSelectionIds != null) {
      return isVi
          ? 'Chọn tự động (${_autoBestSelectionIds!.length} ảnh)'
          : 'Auto-picked (${_autoBestSelectionIds!.length})';
    }
    if (_cardLayout == RecapLayoutId.yearInRealColor &&
        _outputKind == CreateOutputKind.photoCard &&
        _scope != RecapScope.journey) {
      return '$_year';
    }
    return switch (_scope) {
      RecapScope.day => widget.l10n.scopeDay,
      RecapScope.month => isVi ? 'Tháng $_month/$_year' : '$_month/$_year',
      RecapScope.year => '$_year',
      RecapScope.journey => widget.journeys
              .where((j) => j.id == _selectedJourneyId)
              .firstOrNull
              ?.name ??
          (isVi ? 'Theo nhãn' : 'By label'),
    };
  }

  List<Moment> _resolveScopedMoments() {
    final explicitIds = _explicitSelectedIds;
    final ctx = MemoryAccessContext(isAppLocked: false);
    if (explicitIds != null) {
      return RecapScopeGuard.resolveScopedMoments(
        sourceMoments: widget.allMoments,
        selectedMomentIds: explicitIds,
        accessContext: ctx,
      );
    }

    final today = formatLocalDate(DateTime.now());
    final monthPrefix =
        '${_year.toString().padLeft(4, '0')}-${_month.toString().padLeft(2, '0')}-';
    final yearPrefix = '${_year.toString().padLeft(4, '0')}-';
    final effectiveScope = (_cardLayout == RecapLayoutId.yearInRealColor &&
            _outputKind == CreateOutputKind.photoCard &&
            _scope != RecapScope.journey)
        ? RecapScope.year
        : _scope;

    final filtered = widget.allMoments.where((m) {
      if (!MemoryAccessPolicy.canShowInRecap(m, ctx)) return false;
      return switch (effectiveScope) {
        RecapScope.day => m.localDate == today,
        RecapScope.month => m.localDate.startsWith(monthPrefix),
        RecapScope.year => m.localDate.startsWith(yearPrefix),
        RecapScope.journey =>
          _selectedJourneyId == null || m.journeyId == _selectedJourneyId,
      };
    }).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return filtered;
  }

  void _shiftPeriod(int delta) {
    HapticFeedback.selectionClick();
    final stepByYear = _scope == RecapScope.year ||
        (_outputKind == CreateOutputKind.photoCard &&
            _cardLayout == RecapLayoutId.yearInRealColor);
    setState(() {
      if (stepByYear) {
        _year = (_year + delta).clamp(2000, 2100);
      } else {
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
        _year = y.clamp(2000, 2100);
      }
    });
  }

  Future<bool> _revalidateFresh(List<Moment> scoped, bool isVi) async {
    final repo = ref.read(momentRepositoryProvider);
    final res = await RecapScopeGuard.revalidateFreshFromRepo(
      momentIds: scoped.map((m) => m.id).toList(),
      repo: repo,
      accessContext: MemoryAccessContext(isAppLocked: false),
    );
    if (res.hasBlocked || res.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isVi
                  ? 'Một số ảnh vừa bị khóa hoặc xóa nên không thể xuất.'
                  : 'Some photos were locked or deleted; export cancelled.',
            ),
          ),
        );
      }
      return false;
    }
    return true;
  }

  Future<void> _openScopeSheet(bool isVi) async {
    final tokens = context.tokens;
    HapticFeedback.selectionClick();
    await showJotlookFrostedSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const JotlookSheetHandle(),
                Text(
                  isVi ? 'Chọn nội dung' : 'Select Content',
                  style: JotlookTypography.title(tokens.textPrimary),
                ),
                const SizedBox(height: JotlookSpacing.s12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    StrokeIconButton(
                      icon: LucideIcons.chevronLeft,
                      onTap: () {
                        _shiftPeriod(-1);
                        setS(() {});
                      },
                    ),
                    Text(
                      _scope == RecapScope.year
                          ? '$_year'
                          : widget.l10n.monthYearTitle(_year, _month),
                      style: JotlookTypography.title(tokens.textPrimary)
                          .copyWith(fontSize: 15),
                    ),
                    StrokeIconButton(
                      icon: LucideIcons.chevronRight,
                      onTap: () {
                        _shiftPeriod(1);
                        setS(() {});
                      },
                    ),
                  ],
                ),
                const SizedBox(height: JotlookSpacing.s12),
                JotlookSlidingSegment<RecapScope>(
                  value: _scope == RecapScope.journey ? RecapScope.month : _scope,
                  options: [
                    (RecapScope.day, widget.l10n.scopeDay),
                    (RecapScope.month, widget.l10n.scopeMonth),
                    (RecapScope.year, widget.l10n.scopeYear),
                  ],
                  onChanged: (next) {
                    ref
                        .read(rootNavControllerProvider.notifier)
                        .clearCreateSelection();
                    setState(() {
                      _autoBestSelectionIds = null;
                      _scope = next;
                    });
                    setS(() {});
                  },
                ),
                if (widget.journeys.isNotEmpty) ...[
                  const SizedBox(height: JotlookSpacing.s16),
                  Text(
                    isVi ? 'Theo nhãn' : 'By label',
                    style: JotlookTypography.caption(tokens.textMuted),
                  ),
                  const SizedBox(height: JotlookSpacing.s8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final j in widget.journeys)
                        GestureDetector(
                          onTap: () {
                            ref
                                .read(rootNavControllerProvider.notifier)
                                .clearCreateSelection();
                            setState(() {
                              _autoBestSelectionIds = null;
                              _scope = RecapScope.journey;
                              _selectedJourneyId = j.id;
                            });
                            Navigator.pop(ctx);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: (_scope == RecapScope.journey &&
                                      _selectedJourneyId == j.id)
                                  ? tokens.brandAccent.withValues(alpha: 0.14)
                                  : tokens.surfaceSecondary,
                              borderRadius: JotlookRadius.brFull,
                            ),
                            child: Text(
                              j.name,
                              style: JotlookTypography.caption(
                                (_scope == RecapScope.journey &&
                                        _selectedJourneyId == j.id)
                                    ? tokens.brandAccent
                                    : tokens.textPrimary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: JotlookSpacing.s16),
                // Smart auto-selection belongs cleanly under Create (V4.0 Section C)!
                JotlookButton(
                  label: isVi
                      ? 'Chọn tự động ảnh nổi bật'
                      : 'Auto-pick standout photos',
                  icon: LucideIcons.wandSparkles,
                  variant: JotlookButtonVariant.secondary,
                  fullWidth: true,
                  onPressed: () {
                    final picks = LocalIntelligenceService.curateSmartRecap(
                      candidates: widget.allMoments,
                      accessContext: MemoryAccessContext(isAppLocked: false),
                      targetCount: 12,
                    );
                    ref
                        .read(rootNavControllerProvider.notifier)
                        .clearCreateSelection();
                    setState(() {
                      _autoBestSelectionIds =
                          picks.map((m) => m.id).toList();
                    });
                    Navigator.pop(ctx);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<File?> _renderCardPng(List<Moment> scoped, bool isVi) async {
    if (!await _revalidateFresh(scoped, isVi)) return null;
    final boundary =
        _posterKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final ratio = (1080.0 / boundary.size.width).clamp(2.0, 3.5);
    final img = await boundary.toImage(pixelRatio: ratio);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    if (!await _revalidateFresh(scoped, isVi)) return null;
    final dir = await getTemporaryDirectory();
    final f = File(
      p.join(
        dir.path,
        'jotlook_card_${DateTime.now().millisecondsSinceEpoch}.png',
      ),
    );
    await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
    return f;
  }

  Future<void> _saveOrShareCard(
    List<Moment> scoped, {
    required bool share,
    required bool isVi,
  }) async {
    if (_busy || scoped.isEmpty) return;
    setState(() => _busy = true);
    try {
      final f = await _renderCardPng(scoped, isVi);
      if (f == null || !mounted) return;
      if (share) {
        await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
      } else {
        await Gal.putImage(f.path, album: 'Jotlook Recap');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(widget.l10n.savedToGalleryMsg)),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _playShortFilm(List<Moment> scoped, bool isVi) async {
    if (scoped.isEmpty) return;
    if (!await _revalidateFresh(scoped, isVi)) return;
    if (!mounted) return;
    final clips = scoped.take(40).toList();
    HapticFeedback.mediumImpact();
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'ShortFilmReel',
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (ctx, _, _) => LivingFilmReelDialog(
        moments: clips,
        l10n: widget.l10n,
        personaProfile: widget.personaProfile,
        canExportMp4: VideoExportService.instance.isSupported,
        onExportMp4: () {
          Navigator.of(ctx).pop();
          _exportShortFilmMp4(clips, isVi);
        },
      ),
      transitionBuilder: (_, anim, _, child) =>
          FadeTransition(opacity: anim, child: child),
    );
    unawaited(AudioBiteService.instance.stopPlayback());
  }

  Future<void> _exportShortFilmMp4(List<Moment> scoped, bool isVi) async {
    if (_busy || scoped.isEmpty) return;
    setState(() => _busy = true);
    try {
      if (!await _revalidateFresh(scoped, isVi)) return;
      final clipMoments = scoped.take(40).toList();
      final mp4 = await VideoExportService.instance.exportSlideshowMp4(
        moments: clipMoments,
        frameDurationMs: clipMoments.any((m) => m.hasAudio) ? 460 : 380,
      );
      if (!mounted || mp4 == null) return;
      if (!await _revalidateFresh(clipMoments, isVi)) return;
      try {
        await Gal.putVideo(mp4.path, album: 'Jotlook Recap');
      } catch (_) {}
      await SharePlus.instance.share(ShareParams(files: [XFile(mp4.path)]));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isVi
                  ? 'Không thể xuất video trên thiết bị này.'
                  : 'Unable to export video on this device.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPhotoBookPdf(List<Moment> scoped, bool isVi) async {
    if (_busy || scoped.isEmpty) return;
    setState(() => _busy = true);
    try {
      if (!await _revalidateFresh(scoped, isVi)) return;
      final pdf = await PdfMemoryBookService.instance.generateMemoryBookPdf(
        title: widget.personaProfile.deskBannerTitle(isVi),
        subtitle: _scopeLabel(isVi),
        moments: scoped,
        accessContext: MemoryAccessContext(isAppLocked: false),
        redaction: ShareRedactionOptions(
          includeLocation: _includeLocationOnBook,
          includeSubjectName: false,
        ),
        paperSize: _pdfPaper,
        theme: _pdfTheme,
        orientation: _pdfOrientation,
        isVi: isVi,
      );
      if (!await _revalidateFresh(scoped, isVi)) return;
      await SharePlus.instance.share(ShareParams(files: [XFile(pdf.path)]));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final layout = JotlookLayoutInfo.of(context);
    final isVi = widget.l10n.isVi;
    final navState = ref.watch(rootNavControllerProvider);
    final hasPreselected = (navState.recapSelectedMomentIds?.isNotEmpty ?? false) ||
        _autoBestSelectionIds != null;
    final scoped = _resolveScopedMoments();
    final supportsVideo = VideoExportService.instance.isSupported;

    final modeOptions = <(CreateOutputKind, String)>[
      (CreateOutputKind.photoCard, isVi ? 'Thiệp ảnh' : 'Photo Card'),
      if (supportsVideo)
        (CreateOutputKind.shortFilm, isVi ? 'Phim ngắn' : 'Short Film'),
      (CreateOutputKind.photoBook, isVi ? 'Sách ảnh' : 'Photo Book'),
    ];
    final effectiveKind = (!supportsVideo &&
            _outputKind == CreateOutputKind.shortFilm)
        ? CreateOutputKind.photoCard
        : _outputKind;

    final content = Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: layout.horizontalPadding,
            vertical: JotlookSpacing.s8,
          ),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  isVi ? 'Tạo' : 'Create',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: JotlookTypography.h2(tokens.textPrimary)
                      .copyWith(fontSize: 21),
                ),
              ),
              const SizedBox(width: 8),
              // Single Scope Picker chip (skips redundant selection if already picked!)
              Expanded(
                flex: 2,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: GestureDetector(
                    onTap: () => _openScopeSheet(isVi),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 38),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: JotlookRadius.brFull,
                        border: Border.all(color: tokens.hairline, width: 0.85),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              _scopeLabel(isVi),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: JotlookTypography.caption(
                                tokens.textPrimary,
                              ).copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            LucideIcons.chevronDown,
                            size: 14,
                            color: tokens.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (hasPreselected) ...[
                const SizedBox(width: 4),
                StrokeIconButton(
                  icon: LucideIcons.x,
                  size: 17,
                  tooltip: isVi ? 'Bỏ chọn riêng' : 'Clear selection',
                  onTap: () {
                    ref
                        .read(rootNavControllerProvider.notifier)
                        .clearCreateSelection();
                    setState(() => _autoBestSelectionIds = null);
                  },
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            layout.horizontalPadding,
            0,
            layout.horizontalPadding,
            JotlookSpacing.s12,
          ),
          child: JotlookSlidingSegment<CreateOutputKind>(
            value: effectiveKind,
            height: 38,
            options: modeOptions,
            onChanged: (next) {
              HapticFeedback.selectionClick();
              setState(() => _outputKind = next);
            },
          ),
        ),
        JotlookHairlineProgress(active: _busy),
        Expanded(
          child: scoped.isEmpty
              ? JotlookEmptyState(
                  icon: LucideIcons.sparkles,
                  title: isVi
                      ? 'Chưa có ảnh trong phạm vi này'
                      : 'No photos in this selection',
                  subtitle: isVi
                      ? 'Đổi thời gian hoặc chọn một sổ khác để bắt đầu tạo.'
                      : 'Choose another period or journal to start creating.',
                  actionLabel: isVi ? 'Đổi nội dung' : 'Change content',
                  onAction: () => _openScopeSheet(isVi),
                )
              : JotlookResponsiveBody(
                  child: ListView(
                    physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics(),
                    ),
                    padding: EdgeInsets.fromLTRB(
                      layout.horizontalPadding,
                      JotlookSpacing.s8,
                      layout.horizontalPadding,
                      JotlookSpacing.s40,
                    ),
                    children: switch (effectiveKind) {
                      CreateOutputKind.photoCard =>
                        _buildPhotoCardSection(tokens, scoped, isVi),
                      CreateOutputKind.shortFilm =>
                        _buildShortFilmSection(tokens, scoped, isVi),
                      CreateOutputKind.photoBook =>
                        _buildPhotoBookSection(tokens, scoped, isVi),
                    },
                  ),
                ),
        ),
      ],
    );

    if (widget.isRootTab) {
      return SafeArea(bottom: false, child: content);
    }
    return content;
  }

  List<Widget> _buildPhotoCardSection(
    JotlookThemeTokens tokens,
    List<Moment> scoped,
    bool isVi,
  ) {
    final layouts = RecapStudioCatalog.distinctLayouts;
    final bg = _darkCard ? const Color(0xFF111D2B) : const Color(0xFFF5F9FC);
    final ink = _darkCard ? const Color(0xFFEDF5FC) : const Color(0xFF253849);
    final muted = _darkCard ? const Color(0xFFA4B7C9) : const Color(0xFF617587);
    final spec = layouts.firstWhere(
      (e) => e.id == _cardLayout,
      orElse: () => layouts.first,
    );

    return [
      // Horizontal picker of the 8 genuinely distinct layouts
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final item in layouts)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _cardLayout = item.id);
                  },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 36),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: _cardLayout == item.id
                          ? tokens.brandAccent.withValues(alpha: 0.14)
                          : tokens.surface,
                      borderRadius: JotlookRadius.brFull,
                      border: Border.all(
                        color: _cardLayout == item.id
                            ? tokens.brandAccent
                            : tokens.hairline,
                        width: 0.85,
                      ),
                    ),
                    child: Text(
                      item.title(isVi),
                      style: JotlookTypography.caption(
                        _cardLayout == item.id
                            ? tokens.brandAccent
                            : tokens.textPrimary,
                      ).copyWith(
                        fontWeight: _cardLayout == item.id
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: JotlookSpacing.s16),

      // Live Preview Card (ZERO technical seed/DNA version strings!)
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 312),
          child: RepaintBoundary(
            key: _posterKey,
            child: AspectRatio(
              aspectRatio: _canvasAspectRatio,
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: JotlookRadius.brLg,
                  border: Border.all(
                    color: ink.withValues(alpha: 0.12),
                    width: 0.85,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            spec.title(isVi),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: JotlookTypography.label(
                              ink,
                              weight: FontWeight.w600,
                            ).copyWith(fontSize: 12),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _scopeLabel(isVi),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: JotlookTypography.numeric(muted, size: 10.5),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: _buildCardPreviewBody(
                        scoped: scoped,
                        ink: ink,
                        muted: muted,
                        accent: tokens.brandAccent,
                        isVi: isVi,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Jotlook',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: muted.withValues(alpha: 0.6),
                        fontSize: 9.5,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: JotlookSpacing.s16),

      // Compact Card controls: Aspect ratio + Light/Dark + Fullscreen Template Studio
      Row(
        children: [
          Expanded(
            child: JotlookSlidingSegment<RecapAspectRatio>(
              value: _aspect,
              height: 36,
              options: [
                (RecapAspectRatio.post4x5, '4:5'),
                (RecapAspectRatio.story9x16, '9:16'),
              ],
              onChanged: (v) => setState(() => _aspect = v),
            ),
          ),
          const SizedBox(width: 8),
          StrokeIconButton(
            icon: _darkCard ? LucideIcons.sun : LucideIcons.moon,
            tooltip: isVi ? 'Đổi nền sáng/tối' : 'Toggle card theme',
            onTap: () => setState(() => _darkCard = !_darkCard),
          ),
          StrokeIconButton(
            icon: LucideIcons.maximize2,
            tooltip: isVi ? 'Chọn mẫu toàn màn hình' : 'Full template preview',
            onTap: () => Navigator.of(context).push(
              JotlookPageRoute(
                direction: JotlookSlideDirection.fromRight,
                builder: (_) => V2RecapTemplatesScreen(
                  initialLayout: _cardLayout,
                  selectedMomentIds: scoped.map((m) => m.id).toList(),
                  scopeLabel: _scopeLabel(isVi),
                ),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: JotlookSpacing.s16),

      // 1 Primary Action + 1 Secondary Action
      Row(
        children: [
          Expanded(
            child: JotlookButton(
              label: isVi ? 'Lưu ảnh' : 'Save Image',
              icon: LucideIcons.download,
              variant: JotlookButtonVariant.secondary,
              fullWidth: true,
              onPressed: _busy
                  ? null
                  : () => _saveOrShareCard(scoped, share: false, isVi: isVi),
            ),
          ),
          const SizedBox(width: JotlookSpacing.s12),
          Expanded(
            child: JotlookButton(
              label: isVi ? 'Chia sẻ' : 'Share',
              icon: LucideIcons.share2,
              fullWidth: true,
              loading: _busy,
              onPressed: _busy
                  ? null
                  : () => _saveOrShareCard(scoped, share: true, isVi: isVi),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildShortFilmSection(
    JotlookThemeTokens tokens,
    List<Moment> scoped,
    bool isVi,
  ) {
    final clips = scoped.take(40).toList();
    final withSound = clips.where((m) => m.hasAudio || m.hasVideo).length;
    return [
      ClipRRect(
        borderRadius: JotlookRadius.brLg,
        child: AspectRatio(
          aspectRatio: 4 / 5,
          child: Stack(
            fit: StackFit.expand,
            children: [
              RelativeImage(
                relativePath: clips.last.imagePath,
                cacheWidth: 960,
              ),
              Container(
                color: Colors.black.withValues(alpha: 0.34),
                alignment: Alignment.center,
                child: JotlookTapScale(
                  onTap: () => _playShortFilm(clips, isVi),
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.7),
                        width: 1.4,
                      ),
                    ),
                    child: const Icon(
                      LucideIcons.play,
                      size: 26,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: Text(
                  isVi
                      ? '${clips.length} ảnh · $withSound mục có âm thanh'
                      : '${clips.length} photos · $withSound with sound',
                  style: JotlookTypography.caption(Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: JotlookSpacing.s20),
      JotlookButton(
        label: isVi ? 'Xuất video MP4' : 'Export MP4 Video',
        icon: LucideIcons.clapperboard,
        fullWidth: true,
        loading: _busy,
        onPressed: _busy ? null : () => _exportShortFilmMp4(clips, isVi),
      ),
      const SizedBox(height: JotlookSpacing.s12),
      JotlookButton(
        label: isVi ? 'Xem trước phim ngắn' : 'Preview Short Film',
        icon: LucideIcons.play,
        variant: JotlookButtonVariant.secondary,
        fullWidth: true,
        onPressed: _busy ? null : () => _playShortFilm(clips, isVi),
      ),
    ];
  }

  List<Widget> _buildPhotoBookSection(
    JotlookThemeTokens tokens,
    List<Moment> scoped,
    bool isVi,
  ) {
    return [
      JotlookSurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isVi ? 'Tạo sách ảnh PDF' : 'Create PDF Photo Book',
              style: JotlookTypography.title(tokens.textPrimary)
                  .copyWith(fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              isVi
                  ? '${scoped.length} ảnh trong "${_scopeLabel(isVi)}". Khổ giấy và bố cục chỉ áp dụng cho sách in PDF.'
                  : '${scoped.length} photos in "${_scopeLabel(isVi)}". Paper size and layout apply to PDF export.',
              style: JotlookTypography.caption(tokens.textSecondary),
            ),
            const SizedBox(height: JotlookSpacing.s16),
            Text(
              isVi ? 'Phong cách sách' : 'Book theme',
              style: JotlookTypography.label(tokens.textSecondary),
            ),
            const SizedBox(height: JotlookSpacing.s8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final th in MemoryBookTheme.values)
                  GestureDetector(
                    onTap: () => setState(() => _pdfTheme = th),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _pdfTheme == th
                            ? tokens.brandAccent.withValues(alpha: 0.14)
                            : tokens.surfaceSecondary,
                        borderRadius: JotlookRadius.brSm,
                        border: Border.all(
                          color: _pdfTheme == th
                              ? tokens.brandAccent
                              : tokens.hairline,
                        ),
                      ),
                      child: Text(
                        PdfMemoryBookService.localizedThemeLabel(th, isVi: isVi),
                        style: JotlookTypography.caption(
                          _pdfTheme == th
                              ? tokens.brandAccent
                              : tokens.textPrimary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: JotlookSpacing.s16),
            Row(
              children: [
                Expanded(
                  child: JotlookSlidingSegment<MemoryBookPaperSize>(
                    value: _pdfPaper,
                    height: 36,
                    options: const [
                      (MemoryBookPaperSize.a4, 'A4'),
                      (MemoryBookPaperSize.a5, 'A5'),
                    ],
                    onChanged: (v) => setState(() => _pdfPaper = v),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: JotlookSlidingSegment<MemoryBookOrientation>(
                    value: _pdfOrientation,
                    height: 36,
                    options: [
                      (
                        MemoryBookOrientation.portrait,
                        isVi ? 'Khổ dọc' : 'Portrait',
                      ),
                      (
                        MemoryBookOrientation.landscape,
                        isVi ? 'Khổ ngang' : 'Landscape',
                      ),
                    ],
                    onChanged: (v) => setState(() => _pdfOrientation = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: JotlookSpacing.s12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    isVi
                        ? 'Hiển thị địa điểm trong sách'
                        : 'Show locations in book',
                    style: JotlookTypography.caption(tokens.textPrimary),
                  ),
                ),
                JotlookSwitch(
                  value: _includeLocationOnBook,
                  onChanged: (v) => setState(() => _includeLocationOnBook = v),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: JotlookSpacing.s20),
      JotlookButton(
        label: isVi ? 'Tạo sách PDF' : 'Create PDF Book',
        icon: LucideIcons.bookOpen,
        fullWidth: true,
        loading: _busy,
        onPressed: _busy ? null : () => _exportPhotoBookPdf(scoped, isVi),
      ),
    ];
  }

  Widget _buildCardPreviewBody({
    required List<Moment> scoped,
    required Color ink,
    required Color muted,
    required Color accent,
    required bool isVi,
  }) {
    final ordered = scoped.reversed.toList();
    switch (_cardLayout) {
      case RecapLayoutId.memoryDnaPoster:
        final m = ordered.first;
        final dna = m.effectiveMemoryDna;
        return LayoutBuilder(
          builder: (_, box) {
            final dropSz = (box.maxHeight - 40).clamp(48.0, 152.0);
            return FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: dropSz,
                    height: dropSz,
                    child: ClipPath(
                      clipper: OrganicBlobClipper(dna.effectiveBlobSpec),
                      child: RelativeImage(
                        relativePath: m.thumbPath,
                        cacheWidth: 360,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final c in dna.colorPalette)
                        Container(
                          width: 13,
                          height: 13,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            );
          },
        );

      case RecapLayoutId.yearInRealColor:
        return Wrap(
          spacing: 5,
          runSpacing: 5,
          alignment: WrapAlignment.center,
          runAlignment: WrapAlignment.center,
          children: [
            for (final m in ordered.take(36))
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: Color(m.dominantColor ?? 0xFF398BC8),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        );

      case RecapLayoutId.organicContactSheet:
        final items = ordered.take(6).toList();
        return GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
          ),
          itemCount: items.length,
          itemBuilder: (_, idx) {
            final m = items[idx];
            return ClipPath(
              clipper: OrganicBlobClipper(m.effectiveMemoryDna.effectiveBlobSpec),
              child: RelativeImage(relativePath: m.thumbPath, cacheWidth: 200),
            );
          },
        );

      case RecapLayoutId.filmStrip:
        return Column(
          children: [
            for (final m in ordered.take(3))
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: RelativeImage(
                      relativePath: m.thumbPath,
                      cacheWidth: 280,
                    ),
                  ),
                ),
              ),
          ],
        );

      case RecapLayoutId.beforeAndAfter:
        if (ordered.length < 2) {
          return Center(
            child: Text(
              isVi ? 'Cần ít nhất 2 ảnh' : 'Need at least 2 photos',
              style: TextStyle(color: muted, fontSize: 12),
            ),
          );
        }
        return Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: JotlookRadius.brMd,
                child: RelativeImage(
                  relativePath: ordered.last.thumbPath,
                  cacheWidth: 300,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ClipRRect(
                borderRadius: JotlookRadius.brMd,
                child: RelativeImage(
                  relativePath: ordered.first.thumbPath,
                  cacheWidth: 300,
                ),
              ),
            ),
          ],
        );

      case RecapLayoutId.lifeReceipt:
        final days = scoped.map((m) => m.localDate).toSet().length;
        final sounds = scoped.where((m) => m.hasAudio).length;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _line(isVi ? 'Số ảnh' : 'Photos', '${scoped.length}', ink, muted),
            _line(isVi ? 'Số ngày' : 'Days', '$days', ink, muted),
            _line(isVi ? 'Có âm thanh' : 'With sound', '$sounds', ink, muted),
          ],
        );

      case RecapLayoutId.minimalEditorial:
        final hero = ordered.first;
        return Column(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: JotlookRadius.brSm,
                child: RelativeImage(
                  relativePath: hero.thumbPath,
                  cacheWidth: 420,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hero.caption.isNotEmpty ? hero.caption : hero.localDate,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: ink,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        );

      case RecapLayoutId.calendarPoster:
      default:
        final refDate = parseLocalDate(ordered.first.localDate);
        final byDay = <int, Moment>{};
        for (final m in scoped) {
          final dt = parseLocalDate(m.localDate);
          if (dt.year == refDate.year && dt.month == refDate.month) {
            byDay.putIfAbsent(dt.day, () => m);
          }
        }
        final totalDays = daysInMonth(refDate.year, refDate.month);
        return GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 3,
            crossAxisSpacing: 3,
          ),
          itemCount: totalDays,
          itemBuilder: (_, i) {
            final m = byDay[i + 1];
            return ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: m != null
                  ? RelativeImage(relativePath: m.thumbPath, cacheWidth: 100)
                  : Container(color: ink.withValues(alpha: 0.08)),
            );
          },
        );
    }
  }

  Widget _line(String k, String v, Color ink, Color muted) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: JotlookTypography.caption(muted)),
          Text(
            v,
            style: JotlookTypography.numeric(ink, size: 12.5, weight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
