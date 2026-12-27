import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/graphics/living_bubble_painter.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/utils/vietnamese_search.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../core/widgets/living_video_player.dart';
import '../../data/models/journey.dart';
import '../../data/models/moment.dart';
import '../../data/repositories/moment_repository.dart';
import '../../services/audio_bite_service.dart';
import '../../state/app_providers.dart';
import '../../state/root_nav_provider.dart';
import '../chains/v5_albums_screen.dart';
import '../recap/memory_movie_screen.dart';
import '../recap/time_capsule_vault_screen.dart';
import 'photo_universe_screen.dart';
import 'v5_photo_actions_sheet.dart';

enum HubTab { calendar, map, recap }

/// Pure testable filter engine kept for backward compatibility & regression tests.
@immutable
class MemoriesFilterCriteria {
  const MemoriesFilterCriteria({
    this.query = '',
    this.journeyId,
    this.onlyFavorites = false,
    this.onlyWithAudio = false,
    this.onlyWithVideo = false,
    this.onlyTimeCapsules = false,
    this.moodLevel,
  });

  final String query;
  final String? journeyId;
  final bool onlyFavorites;
  final bool onlyWithAudio;
  final bool onlyWithVideo;
  final bool onlyTimeCapsules;
  final int? moodLevel;

  bool get hasAnyFilter =>
      query.trim().isNotEmpty ||
      journeyId != null ||
      onlyFavorites ||
      onlyWithAudio ||
      onlyWithVideo ||
      onlyTimeCapsules ||
      moodLevel != null;

  MemoriesFilterCriteria cleared() => const MemoriesFilterCriteria();

  MemoriesFilterCriteria toggleTimeCapsules() {
    final next = !onlyTimeCapsules;
    if (next) {
      return MemoriesFilterCriteria(query: query, onlyTimeCapsules: true);
    }
    return MemoriesFilterCriteria(query: query);
  }

  MemoriesFilterCriteria copyWithNonSealed({
    String? query,
    String? journeyId,
    bool clearJourney = false,
    bool? onlyFavorites,
    bool? onlyWithAudio,
    bool? onlyWithVideo,
    int? moodLevel,
    bool clearMood = false,
  }) {
    final nextJourney = clearJourney ? null : (journeyId ?? this.journeyId);
    final nextFav = onlyFavorites ?? this.onlyFavorites;
    final nextAudio = onlyWithAudio ?? this.onlyWithAudio;
    final nextVideo = onlyWithVideo ?? this.onlyWithVideo;
    final nextMood = clearMood ? null : (moodLevel ?? this.moodLevel);
    final anyNonSealed = nextJourney != null ||
        nextFav ||
        nextAudio ||
        nextVideo ||
        nextMood != null;
    return MemoriesFilterCriteria(
      query: query ?? this.query,
      journeyId: nextJourney,
      onlyFavorites: nextFav,
      onlyWithAudio: nextAudio,
      onlyWithVideo: nextVideo,
      onlyTimeCapsules: anyNonSealed ? false : onlyTimeCapsules,
      moodLevel: nextMood,
    );
  }

  List<Moment> apply(List<Moment> input, List<Journey> journeys) {
    final journeyNameById = {for (final j in journeys) j.id: j.name};
    return input.where((m) {
      if (onlyTimeCapsules) {
        if (!m.isSealed) return false;
      } else {
        if (journeyId != null && (m.isSealed || m.journeyId != journeyId)) {
          return false;
        }
        if (onlyFavorites && (m.isSealed || !m.isFavorite)) return false;
        if (onlyWithAudio && (m.isSealed || !m.hasAudio)) return false;
        if (onlyWithVideo && (m.isSealed || !m.hasVideo)) return false;
        if (moodLevel != null && (m.isSealed || m.moodLevel != moodLevel)) {
          return false;
        }
      }
      if (query.trim().isNotEmpty) {
        final jName = (!m.isSealed && m.journeyId != null)
            ? journeyNameById[m.journeyId!]
            : null;
        if (!VietnameseSearch.matchesQuery(
          [
            m.isSealed ? null : m.caption,
            (m.isSealed || m.hideLocation) ? null : m.locationLabel,
            m.localDate,
            jName,
          ],
          query,
        )) {
          return false;
        }
      }
      return true;
    }).toList();
  }
}

/// V5 Unified Memories Hub:
/// - **Viewer (`feed`, default on swipe-up)**: Opens directly on newest photo
///   preserving its captured organic shape; tap once for full uncropped original;
///   hold 200ms for Live (cancels cleanly on drag); swipe/strip moves inside the
///   exact active scope; 4 compact tools below (`Vũ trụ · Phim · Album · Hộp thư`).
/// - **Grid (`grid`)**: 3-column date-grouped grid preserving scroll & selected day.
/// - **Calendar (`calendar`)**: Monday-first Month grid with day photo tray below
///   + On This Day reminder (only when earlier years exist) + 12-Month Year View
///   (tap Month title or pinch) with horizontal year swipe.
class CalendarHubScreen extends ConsumerStatefulWidget {
  const CalendarHubScreen({
    super.key,
    this.initialTab = HubTab.calendar,
    this.isRootTab = false,
    this.isActivePage = true,
    this.onReturnToCamera,
    this.onPullDownUpdate,
    this.onPullDownEnd,
  });

  final HubTab initialTab;
  final bool isRootTab;
  final bool isActivePage;
  final VoidCallback? onReturnToCamera;
  final ValueChanged<double>? onPullDownUpdate;
  final ValueChanged<double>? onPullDownEnd;

  @override
  ConsumerState<CalendarHubScreen> createState() => _CalendarHubScreenState();
}

class _CalendarHubScreenState extends ConsumerState<CalendarHubScreen> {
  final PageController _viewerPageCtrl = PageController();
  final ScrollController _thumbStripCtrl = ScrollController();
  final ScrollController _gridScroll = ScrollController();
  final ScrollController _calendarScroll = ScrollController();

  int _viewerIndex = 0;
  bool _fullOriginalMode = false;

  // Scoped viewing state (e.g., opened from Calendar Day, Album, Filter, or Grid)
  List<String>? _scopedIds;
  String? _scopedTitle;
  String? _scopedAlbumId;
  MemoriesViewMode? _returnModeAfterScope;

  // Calendar Month & 12-Month Year View state
  late int _year;
  late int _month;
  bool _showYearView = false;
  String? _selectedDayYmd;
  double _calSwipeDx = 0.0;
  bool _calSwipeConsumed = false;
  bool _calPinchConsumed = false;

  // Pull-down-at-top return-to-camera tracking
  double _topOverscroll = 0.0;
  bool _pullReturning = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = now.year;
    _month = now.month;
  }

  @override
  void didUpdateWidget(covariant CalendarHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActivePage && !widget.isActivePage) {
      unawaited(AudioBiteService.instance.stopPlayback());
      if (_fullOriginalMode) {
        setState(() => _fullOriginalMode = false);
      }
    }
  }

  @override
  void dispose() {
    _viewerPageCtrl.dispose();
    _thumbStripCtrl.dispose();
    _gridScroll.dispose();
    _calendarScroll.dispose();
    super.dispose();
  }

  void _returnToCamera() {
    HapticFeedback.selectionClick();
    unawaited(AudioBiteService.instance.stopPlayback());
    if (widget.onReturnToCamera != null) {
      widget.onReturnToCamera!();
    } else if (widget.isRootTab) {
      ref.read(rootNavControllerProvider.notifier).openCamera();
    } else {
      Navigator.of(context).pop();
    }
  }

  bool _handleTopOverscroll(ScrollNotification n) {
    if (widget.onReturnToCamera == null || _pullReturning) return false;
    if (n is OverscrollNotification &&
        n.metrics.axis == Axis.vertical &&
        n.metrics.pixels <= 0.5 &&
        n.overscroll < 0) {
      _topOverscroll += -n.overscroll;
      if (_topOverscroll >= 56.0) {
        _pullReturning = true;
        _topOverscroll = 0.0;
        _returnToCamera();
        Future.delayed(const Duration(milliseconds: 420), () {
          _pullReturning = false;
        });
      }
    } else if (n is ScrollEndNotification) {
      _topOverscroll = 0.0;
    }
    return false;
  }

  void _openMomentInViewer({
    required Moment target,
    required List<Moment> scope,
    String? title,
    String? albumId,
    MemoriesViewMode? returnMode,
  }) {
    final ids = scope.map((m) => m.id).toList();
    final idx = math.max(0, ids.indexOf(target.id));
    setState(() {
      _scopedIds = title != null ? ids : null;
      _scopedTitle = title;
      _scopedAlbumId = albumId;
      _returnModeAfterScope = returnMode;
      _viewerIndex = idx;
      _fullOriginalMode = false;
    });
    ref
        .read(rootNavControllerProvider.notifier)
        .setMemoriesViewMode(MemoriesViewMode.feed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_viewerPageCtrl.hasClients) {
        _viewerPageCtrl.jumpToPage(idx);
      }
      _scrollThumbStripTo(idx);
    });
  }

  void _clearScopeOrReturn(MemoriesViewMode currentMode) {
    if (_scopedIds != null || _returnModeAfterScope != null) {
      final prevMode = _returnModeAfterScope ?? MemoriesViewMode.feed;
      setState(() {
        _scopedIds = null;
        _scopedTitle = null;
        _scopedAlbumId = null;
        _returnModeAfterScope = null;
        _fullOriginalMode = false;
        _viewerIndex = 0;
      });
      ref.read(rootNavControllerProvider.notifier).setMemoriesViewMode(prevMode);
      return;
    }
    if (currentMode == MemoriesViewMode.grid) {
      ref
          .read(rootNavControllerProvider.notifier)
          .setMemoriesViewMode(MemoriesViewMode.feed);
      return;
    }
    _returnToCamera();
  }

  void _scrollThumbStripTo(int index) {
    if (!_thumbStripCtrl.hasClients) return;
    final target = (index * 62.0) - 120.0;
    final clamped = target.clamp(
      0.0,
      _thumbStripCtrl.position.maxScrollExtent,
    );
    _thumbStripCtrl.animateTo(
      clamped,
      duration: JotlookMotion.resolve(
        context,
        const Duration(milliseconds: 220),
      ),
      curve: kEditorialCurve,
    );
  }

  void _stepMonth(int delta) {
    HapticFeedback.selectionClick();
    setState(() {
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
      _selectedDayYmd = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final settings = ref.watch(settingsControllerProvider);
    final isVi = AppL10n.of(context, settings.language).isVi;
    final mode = ref.watch(
      rootNavControllerProvider.select((s) => s.memoriesViewMode),
    );
    final rawMoments = ref.watch(momentsControllerProvider).value ?? const [];
    final visible = MemoryAccessPolicy.filterVisible(
      rawMoments,
      MemoryAccessContext(isAppLocked: false),
    );

    // Resolve active scoped collection (preserving single source of truth!)
    final List<Moment> activeList;
    if (_scopedIds != null) {
      final byId = {for (final m in visible) m.id: m};
      activeList = [
        for (final id in _scopedIds!)
          if (byId.containsKey(id)) byId[id]!,
      ];
    } else {
      activeList = visible;
    }

    if (mode == MemoriesViewMode.calendar) {
      return _buildCalendarMode(tokens, isVi, visible);
    }
    if (mode == MemoriesViewMode.grid) {
      return _buildGridMode(tokens, isVi, visible);
    }
    return _buildViewerMode(tokens, isVi, activeList, visible);
  }

  // ===========================================================================
  // MODE A: SWIPE-UP SINGLE-PHOTO VIEWER (DEFAULT)
  // ===========================================================================

  Widget _buildViewerMode(
    JotlookThemeTokens tokens,
    bool isVi,
    List<Moment> list,
    List<Moment> allVisible,
  ) {
    final safeIdx =
        list.isEmpty ? 0 : _viewerIndex.clamp(0, list.length - 1);
    final current = list.isEmpty ? null : list[safeIdx];

    // Full uncropped original frame mode (tap once on photo -> hide chrome)
    if (_fullOriginalMode && current != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _fullOriginalMode = false),
          child: SafeArea(
            child: InteractiveViewer(
              minScale: 1.0,
              maxScale: 4.0,
              child: Center(
                child: RelativeImage(
                  relativePath: current.hasUncroppedOriginal
                      ? current.originalImagePath!
                      : current.imagePath,
                  fit: BoxFit.contain,
                  cacheWidth: 1600,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: tokens.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Real photo-color darkroom atmosphere (smoothly crossfades on swipe)
          PhotoAmbientAura(
            dominantColorArgb: current?.dominantColor,
            alignment: const Alignment(0, -0.22),
            radius: 0.96,
            intensity: 1.0,
          ),
          SafeArea(
            child: Column(
              children: [
                // Draggable header bar (pull down returns smoothly to Camera!)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragUpdate: widget.onPullDownUpdate != null &&
                          _scopedIds == null
                      ? (d) {
                          if (d.delta.dy > 0) {
                            widget.onPullDownUpdate!(d.delta.dy);
                          }
                        }
                      : null,
                  onVerticalDragEnd: widget.onPullDownEnd != null &&
                          _scopedIds == null
                      ? (d) =>
                          widget.onPullDownEnd!(d.velocity.pixelsPerSecond.dy)
                      : null,
                  child: JotlookTopBar(
                    left: StrokeIconButton(
                      icon: _scopedIds != null || _returnModeAfterScope != null
                          ? LucideIcons.arrowLeft
                          : LucideIcons.chevronDown,
                      tooltip: isVi ? 'Quay lại' : 'Back',
                      onTap: () => _clearScopeOrReturn(MemoriesViewMode.feed),
                    ),
                    center: Text(
                      _scopedTitle ?? (isVi ? 'Kỷ niệm' : 'Memories'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: JotlookTypography.title(tokens.textPrimary),
                    ),
                    right: StrokeIconButton(
                      icon: LucideIcons.layoutGrid,
                      tooltip: isVi ? 'Lưới ảnh' : 'Photo grid',
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ref
                            .read(rootNavControllerProvider.notifier)
                            .setMemoriesViewMode(MemoriesViewMode.grid);
                      },
                    ),
                  ),
                ),

                // Empty state: single clean invite to shoot
                if (list.isEmpty)
                  Expanded(
                    child: _buildEmptyInvite(tokens, isVi),
                  )
                else ...[
                  // Main organic photo pager (tap -> uncropped original, hold 200ms -> Live)
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final photoSize = math
                            .min(box.maxWidth * 0.90, box.maxHeight * 0.92)
                            .clamp(160.0, 440.0);

                        return PageView.builder(
                          controller: _viewerPageCtrl,
                          itemCount: list.length,
                          onPageChanged: (idx) {
                            unawaited(AudioBiteService.instance.stopPlayback());
                            setState(() => _viewerIndex = idx);
                            _scrollThumbStripTo(idx);
                          },
                          itemBuilder: (context, idx) {
                            final m = list[idx];
                            return Center(
                              child: SizedBox(
                                width: photoSize,
                                height: photoSize,
                                child: _V5LivePhotoFrame(
                                  moment: m,
                                  isVi: isVi,
                                  onTapPhoto: () => setState(
                                    () => _fullOriginalMode = true,
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),

                  // Editorial Metadata + Uncluttered Download & More Row (below photo)
                  if (current != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 4, 12, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => unawaited(
                                V5PhotoActions.openNoteMoodAudioSheet(
                                  context: context,
                                  ref: ref,
                                  moment: current,
                                  isVi: isVi,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 2,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        _formatEditorialCaptureTime(
                                          current,
                                          isVi,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: JotlookTypography.label(
                                          tokens.textPrimary,
                                          weight: FontWeight.w500,
                                        ),
                                      ),
                                      if (current.mood != null)
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              current.mood!.icon,
                                              size: 13,
                                              color: tokens.textSecondary,
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              current.mood!.label(isVi),
                                              style: JotlookTypography.caption(
                                                tokens.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  if (current.caption.trim().isNotEmpty)
                                    Text(
                                      current.caption.trim(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: JotlookTypography.caption(
                                        tokens.textSecondary,
                                      ).copyWith(fontSize: 14),
                                    )
                                  else
                                    Text(
                                      isVi
                                          ? 'Thêm ghi chú hoặc cảm xúc...'
                                          : 'Add a note or feeling...',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: JotlookTypography.caption(
                                        tokens.textMuted,
                                      ),
                                    ),
                                  if (current.hasAudio) ...[
                                    const SizedBox(height: 6),
                                    ValueListenableBuilder<String?>(
                                      valueListenable: AudioBiteService
                                          .instance.playingMomentId,
                                      builder: (_, playingId, _) {
                                        final playing = playingId == current.id;
                                        return GestureDetector(
                                          onTap: () => unawaited(
                                            AudioBiteService.instance
                                                .togglePlayback(
                                              momentId: current.id,
                                              relativeAudioPath:
                                                  current.audioPath!,
                                            ),
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: tokens.surfaceElevated,
                                              borderRadius:
                                                  JotlookRadius.brFull,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  playing
                                                      ? LucideIcons.square
                                                      : LucideIcons.volume2,
                                                  size: 13,
                                                  color: tokens.textPrimary,
                                                ),
                                                const SizedBox(width: 5),
                                                Flexible(
                                                  child: Text(
                                                    playing
                                                        ? (isVi
                                                            ? 'Dừng'
                                                            : 'Stop')
                                                        : (isVi
                                                            ? 'Nghe lời nhắn'
                                                            : 'Play voice memo'),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: JotlookTypography
                                                        .caption(
                                                      tokens.textPrimary,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          StrokeIconButton(
                            icon: LucideIcons.download,
                            size: 21,
                            color: tokens.textPrimary,
                            tooltip: isVi ? 'Tải xuống' : 'Download',
                            onTap: () => unawaited(
                              V5PhotoActions.downloadPhoto(
                                context: context,
                                ref: ref,
                                moment: current,
                                isVi: isVi,
                              ),
                            ),
                          ),
                          StrokeIconButton(
                            icon: LucideIcons.ellipsis,
                            size: 21,
                            color: tokens.textPrimary,
                            tooltip: isVi ? 'Thêm' : 'More',
                            onTap: () => unawaited(
                              _openViewerMore(current, isVi),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // iOS-Photos-grade horizontal thumbnail scrubber synced with PageView
                  SizedBox(
                    height: 64,
                    child: ListView.separated(
                      controller: _thumbStripCtrl,
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, idx) {
                        final m = list[idx];
                        final selected = idx == safeIdx;
                        final dim = selected ? 56.0 : 46.0;
                        return Center(
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _viewerIndex = idx);
                              if (_viewerPageCtrl.hasClients) {
                                _viewerPageCtrl.animateToPage(
                                  idx,
                                  duration: JotlookMotion.resolve(
                                    context,
                                    const Duration(milliseconds: 220),
                                  ),
                                  curve: kEditorialCurve,
                                );
                              }
                            },
                            child: AnimatedOpacity(
                              duration: JotlookMotion.resolve(
                                context,
                                const Duration(milliseconds: 160),
                              ),
                              opacity: selected ? 1.0 : 0.56,
                              child: AnimatedContainer(
                                duration: JotlookMotion.resolve(
                                  context,
                                  const Duration(milliseconds: 180),
                                ),
                                curve: kEditorialCurve,
                                width: dim,
                                height: dim,
                                padding: EdgeInsets.all(selected ? 2.2 : 0.0),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    selected ? 14 : 11,
                                  ),
                                  border: selected
                                      ? Border.all(
                                          color: tokens.textPrimary,
                                          width: 1.6,
                                        )
                                      : null,
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    selected ? 11 : 10,
                                  ),
                                  child: RelativeImage(
                                    relativePath: m.thumbPath,
                                    cacheWidth: 140,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Elevated quiet 4-action V5 tool dock: Vũ trụ · Phim · Album · Hộp thư
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: tokens.hairline,
                        width: 0.75,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _V5ToolAction(
                            icon: LucideIcons.orbit,
                            label: isVi ? 'Vũ trụ' : 'Universe',
                            onTap: () => Navigator.of(context).push(
                              JotlookPageRoute(
                                direction: JotlookSlideDirection.fromRight,
                                builder: (_) => PhotoUniverseScreen(
                                  onSelectMoment: (m, scope) {
                                    Navigator.of(context).pop();
                                    _openMomentInViewer(
                                      target: m,
                                      scope: scope,
                                    );
                                  },
                                  onSwitchToGrid: () => ref
                                      .read(rootNavControllerProvider.notifier)
                                      .setMemoriesViewMode(
                                        MemoriesViewMode.grid,
                                      ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: _V5ToolAction(
                            icon: LucideIcons.film,
                            label: isVi ? 'Phim' : 'Movie',
                            onTap: () => Navigator.of(context).push(
                              JotlookPageRoute(
                                direction: JotlookSlideDirection.fromRight,
                                builder: (_) => MemoryMovieScreen(
                                  initialYear: _year,
                                  initialMonth: _month,
                                  initialLocalDate: current?.localDate,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: _V5ToolAction(
                            icon: LucideIcons.folder,
                            label: 'Album',
                            onTap: () => Navigator.of(context).push(
                              JotlookPageRoute(
                                direction: JotlookSlideDirection.fromRight,
                                builder: (_) => V5AlbumsScreen(
                                  onOpenCollection: (
                                    title,
                                    photos, {
                                    albumId,
                                  }) {
                                    Navigator.of(context).pop();
                                    if (photos.isEmpty) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            isVi
                                                ? 'Chưa có ảnh trong "$title".'
                                                : 'No photos in "$title".',
                                          ),
                                        ),
                                      );
                                      return;
                                    }
                                    _openMomentInViewer(
                                      target: photos.first,
                                      scope: photos,
                                      title: title,
                                      albumId: albumId,
                                      returnMode: MemoriesViewMode.feed,
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: _V5ToolAction(
                            icon: LucideIcons.mail,
                            label: isVi ? 'Hộp thư' : 'Capsules',
                            onTap: () => Navigator.of(context).push(
                              JotlookPageRoute(
                                direction: JotlookSlideDirection.fromRight,
                                builder: (_) => const TimeCapsuleVaultScreen(),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openViewerMore(Moment m, bool isVi) async {
    if (_scopedAlbumId != null) {
      final tokens = context.tokens;
      await showJotlookFrostedSheet<void>(
        context: context,
        builder: (sheetCtx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const JotlookSheetHandle(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    LucideIcons.folderMinus,
                    color: tokens.textPrimary,
                  ),
                  title: Text(
                    isVi ? 'Gỡ khỏi Album này' : 'Remove from this Album',
                    style: JotlookTypography.body(tokens.textPrimary),
                  ),
                  onTap: () async {
                    Navigator.pop(sheetCtx);
                    await ref
                        .read(chainFusionRepositoryProvider)
                        .removeMomentFromChain(
                          chainId: _scopedAlbumId!,
                          momentId: m.id,
                        );
                    if (mounted) {
                      setState(() {
                        _scopedIds = _scopedIds
                            ?.where((id) => id != m.id)
                            .toList();
                      });
                    }
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    LucideIcons.ellipsis,
                    color: tokens.textPrimary,
                  ),
                  title: Text(
                    isVi ? 'Tùy chọn ảnh khác...' : 'More photo actions...',
                    style: JotlookTypography.body(tokens.textPrimary),
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    unawaited(
                      V5PhotoActions.openMoreMenu(
                        context: context,
                        ref: ref,
                        moment: m,
                        isVi: isVi,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      );
      return;
    }

    await V5PhotoActions.openMoreMenu(
      context: context,
      ref: ref,
      moment: m,
      isVi: isVi,
    );
  }

  // ===========================================================================
  // MODE B: 3-COLUMN DATE-GROUPED PHOTO GRID
  // ===========================================================================

  Widget _buildGridMode(
    JotlookThemeTokens tokens,
    bool isVi,
    List<Moment> visible,
  ) {
    final layout = JotlookLayoutInfo.of(context);
    final grouped = MomentRepository.groupByLocalDate(visible);
    final sortedDates = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Column(
          children: [
            JotlookTopBar(
              left: StrokeIconButton(
                icon: LucideIcons.arrowLeft,
                tooltip: isVi ? 'Quay lại' : 'Back',
                onTap: () => ref
                    .read(rootNavControllerProvider.notifier)
                    .setMemoriesViewMode(MemoriesViewMode.feed),
              ),
              center: Text(
                isVi ? 'Ảnh gần đây' : 'Recent Photos',
                style: JotlookTypography.title(tokens.textPrimary),
              ),
              right: StrokeIconButton(
                icon: LucideIcons.calendar,
                tooltip: isVi ? 'Lịch' : 'Calendar',
                onTap: () => ref
                    .read(rootNavControllerProvider.notifier)
                    .setMemoriesViewMode(MemoriesViewMode.calendar),
              ),
            ),
            Expanded(
              child: visible.isEmpty
                  ? _buildEmptyInvite(tokens, isVi)
                  : NotificationListener<ScrollNotification>(
                      onNotification: _handleTopOverscroll,
                      child: ListView.builder(
                        controller: _gridScroll,
                        padding: EdgeInsets.fromLTRB(
                          layout.horizontalPadding,
                          8,
                          layout.horizontalPadding,
                          28,
                        ),
                        itemCount: sortedDates.length,
                        itemBuilder: (context, sectionIdx) {
                          final ymd = sortedDates[sectionIdx];
                          final dayPhotos = grouped[ymd] ?? const [];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          _formatEditorialDateHeading(
                                            ymd,
                                            isVi,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: JotlookTypography.label(
                                            tokens.textPrimary,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${dayPhotos.length}',
                                        style: JotlookTypography.numeric(
                                          tokens.textMuted,
                                          size: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                GridView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: layout.gridColumns,
                                    mainAxisSpacing: 6,
                                    crossAxisSpacing: 6,
                                  ),
                                  itemCount: dayPhotos.length,
                                  itemBuilder: (_, idx) {
                                    final m = dayPhotos[idx];
                                    return _EditorialGridTile(
                                      moment: m,
                                      onTap: () => _openMomentInViewer(
                                        target: m,
                                        scope: visible,
                                        returnMode: MemoriesViewMode.grid,
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // MODE C: MONDAY-FIRST MONTH CALENDAR & 12-MONTH YEAR VIEW
  // ===========================================================================

  Widget _buildCalendarMode(
    JotlookThemeTokens tokens,
    bool isVi,
    List<Moment> visible,
  ) {
    final grouped = MomentRepository.groupByLocalDate(visible);
    final onThisDay = findOnThisDayDates(
      visible
          .where((m) => !m.hideFromMemories)
          .map((m) => m.localDate)
          .toSet(),
    );

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Column(
          children: [
            JotlookTopBar(
              left: StrokeIconButton(
                icon: LucideIcons.chevronDown,
                tooltip: isVi ? 'Về máy ảnh' : 'Back to Camera',
                onTap: _returnToCamera,
              ),
              center: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 52),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _showYearView = !_showYearView);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            _showYearView
                                ? '$_year'
                                : (isVi
                                    ? 'Tháng $_month, $_year'
                                    : '$_month / $_year'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: JotlookTypography.title(tokens.textPrimary),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          _showYearView
                              ? LucideIcons.chevronUp
                              : LucideIcons.chevronDown,
                          size: 18,
                          color: tokens.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              right: StrokeIconButton(
                icon: LucideIcons.layoutGrid,
                tooltip: isVi ? 'Lưới ảnh' : 'Grid',
                onTap: () => ref
                    .read(rootNavControllerProvider.notifier)
                    .setMemoriesViewMode(MemoriesViewMode.grid),
              ),
            ),
            Expanded(
              child: visible.isEmpty
                  ? _buildEmptyInvite(tokens, isVi)
                  : _showYearView
                      ? _buildYear12MonthGrid(tokens, isVi, visible)
                      : _buildMonthCalendarBody(
                          tokens: tokens,
                          isVi: isVi,
                          grouped: grouped,
                          onThisDay: onThisDay,
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildYear12MonthGrid(
    JotlookThemeTokens tokens,
    bool isVi,
    List<Moment> visible,
  ) {
    // Latest photo & total count per month in `_year`
    final coverByMonth = <int, Moment>{};
    final countByMonth = <int, int>{};
    var yearTotal = 0;
    for (final m in visible) {
      if (!m.localDate.startsWith('$_year-')) continue;
      final parts = m.localDate.split('-');
      if (parts.length < 2) continue;
      final mon = int.tryParse(parts[1]);
      if (mon == null) continue;
      yearTotal++;
      countByMonth[mon] = (countByMonth[mon] ?? 0) + 1;
      final prev = coverByMonth[mon];
      if (prev == null || m.createdAt > prev.createdAt) {
        coverByMonth[mon] = m;
      }
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0.0;
        if (v < -250) {
          setState(() => _year++);
        } else if (v > 250) {
          setState(() => _year--);
        }
      },
      child: Column(
        children: [
          // Single calm sub-bar: year stats on left, prev/next arrows on right (ZERO duplicate year title!)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    yearTotal > 0
                        ? (isVi
                            ? '$yearTotal khoảnh khắc · ${coverByMonth.length} tháng'
                            : '$yearTotal memories · ${coverByMonth.length} months')
                        : (isVi
                            ? 'Chưa có ảnh năm $_year'
                            : 'No photos in $_year'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: JotlookTypography.caption(tokens.textSecondary),
                  ),
                ),
                StrokeIconButton(
                  icon: LucideIcons.chevronLeft,
                  size: 20,
                  color: tokens.textSecondary,
                  tooltip: '${_year - 1}',
                  onTap: () => setState(() => _year--),
                ),
                StrokeIconButton(
                  icon: LucideIcons.chevronRight,
                  size: 20,
                  color: tokens.textSecondary,
                  tooltip: '${_year + 1}',
                  onTap: () => setState(() => _year++),
                ),
              ],
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.90,
              ),
              itemCount: 12,
              itemBuilder: (context, idx) {
                final mNum = idx + 1;
                final cover = coverByMonth[mNum];
                final count = countByMonth[mNum] ?? 0;
                final isCurrentMonth = _year == DateTime.now().year &&
                    mNum == DateTime.now().month;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _month = mNum;
                      _selectedDayYmd = null;
                      _showYearView = false;
                    });
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: cover != null
                        ? Stack(
                            fit: StackFit.expand,
                            children: [
                              RelativeImage(
                                relativePath: cover.thumbPath,
                                cacheWidth: 260,
                              ),
                              // Editorial bottom scrim for crisp legibility
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      Color(0x00000000),
                                      Color(0xA6000000),
                                    ],
                                    stops: [0.0, 0.45, 1.0],
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 10,
                                right: 10,
                                bottom: 9,
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        isVi ? 'Th $mNum' : 'M$mNum',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: JotlookTypography.label(
                                          const Color(0xFFFBFBFA),
                                          weight: FontWeight.w600,
                                        ).copyWith(fontSize: 13.5),
                                      ),
                                    ),
                                    Text(
                                      '$count',
                                      style: JotlookTypography.numeric(
                                        const Color(0xD9FBFBFA),
                                        size: 12,
                                        weight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: tokens.surface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: isCurrentMonth
                                    ? tokens.textPrimary.withValues(alpha: 0.35)
                                    : tokens.hairline,
                                width: isCurrentMonth ? 1.1 : 0.75,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  isVi ? 'Th $mNum' : 'M$mNum',
                                  style: JotlookTypography.label(
                                    isCurrentMonth
                                        ? tokens.textPrimary
                                        : tokens.textSecondary,
                                    weight: isCurrentMonth
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ).copyWith(fontSize: 13),
                                ),
                                // Minimal Swiss editorial micro-dot calendar motif
                                _MiniMonthDotMatrix(
                                  color: tokens.textMuted.withValues(
                                    alpha: 0.24,
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMonthCalendarBody({
    required JotlookThemeTokens tokens,
    required bool isVi,
    required Map<String, List<Moment>> grouped,
    required List<OnThisDayMatch> onThisDay,
  }) {
    final firstDay = DateTime(_year, _month, 1);
    final daysInMonth = DateTime(_year, _month + 1, 0).day;
    // Monday-first offset: Monday=1 -> 0, Sunday=7 -> 6
    final leadingBlanks = (firstDay.weekday - DateTime.monday) % 7;
    final totalCells = leadingBlanks + daysInMonth;
    final weekdays = isVi
        ? const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN']
        : const ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final todayYmd = formatLocalDate(DateTime.now());
    final monthPrefix =
        '${_year.toString().padLeft(4, '0')}-${_month.toString().padLeft(2, '0')}-';
    var monthPhotosCount = 0;
    var monthActiveDays = 0;
    grouped.forEach((ymd, items) {
      if (ymd.startsWith(monthPrefix) && items.isNotEmpty) {
        monthActiveDays++;
        monthPhotosCount += items.length;
      }
    });
    final selectedDayPhotos = _selectedDayYmd == null
        ? const <Moment>[]
        : (grouped[_selectedDayYmd!] ?? const []);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onScaleStart: (d) {
        _calSwipeDx = 0.0;
        _calSwipeConsumed = false;
        _calPinchConsumed = false;
      },
      onScaleUpdate: (d) {
        if (d.pointerCount >= 2 && !_calPinchConsumed && d.scale < 0.82) {
          _calPinchConsumed = true;
          setState(() => _showYearView = true);
          return;
        }
        if (d.pointerCount == 1 && !_calSwipeConsumed) {
          _calSwipeDx += d.focalPointDelta.dx;
          if (_calSwipeDx.abs() >= 64.0) {
            _calSwipeConsumed = true;
            _stepMonth(_calSwipeDx < 0 ? 1 : -1);
          }
        }
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: _handleTopOverscroll,
        child: ListView(
          controller: _calendarScroll,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 32),
          children: [
            // Single clean editorial sub-row: real month stats on left + compact arrows on right
            Row(
              children: [
                Expanded(
                  child: Text(
                    monthPhotosCount > 0
                        ? (isVi
                            ? '$monthPhotosCount khoảnh khắc · $monthActiveDays ngày'
                            : '$monthPhotosCount memories · $monthActiveDays day(s)')
                        : (isVi
                            ? 'Chưa có ảnh trong tháng này'
                            : 'No photos this month'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: JotlookTypography.caption(tokens.textSecondary),
                  ),
                ),
                StrokeIconButton(
                  icon: LucideIcons.chevronLeft,
                  size: 20,
                  color: tokens.textSecondary,
                  tooltip: isVi ? 'Tháng trước' : 'Previous month',
                  onTap: () => _stepMonth(-1),
                ),
                StrokeIconButton(
                  icon: LucideIcons.chevronRight,
                  size: 20,
                  color: tokens.textSecondary,
                  tooltip: isVi ? 'Tháng sau' : 'Next month',
                  onTap: () => _stepMonth(1),
                ),
              ],
            ),

            // On This Day reminder — ONLY displayed if earlier years have matching date!
            if (onThisDay.isNotEmpty) ...[
              const SizedBox(height: 8),
              _buildOnThisDayBanner(
                tokens: tokens,
                isVi: isVi,
                entries: onThisDay,
                grouped: grouped,
              ),
            ],

            const SizedBox(height: 10),

            // Monday-first weekday header
            Row(
              children: [
                for (var i = 0; i < weekdays.length; i++)
                  Expanded(
                    child: Center(
                      child: Text(
                        weekdays[i],
                        style: JotlookTypography.caption(
                          i >= 5 ? tokens.textSecondary : tokens.textMuted,
                        ).copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            // Month Grid
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 8,
                crossAxisSpacing: 6,
                childAspectRatio: 0.92,
              ),
              itemCount: totalCells,
              itemBuilder: (context, idx) {
                if (idx < leadingBlanks) return const SizedBox.shrink();
                final day = idx - leadingBlanks + 1;
                final ymd =
                    '${_year.toString().padLeft(4, '0')}-${_month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
                final dayList = grouped[ymd] ?? const [];
                final newest = dayList.isNotEmpty
                    ? (List<Moment>.from(dayList)
                          ..sort((a, b) => b.createdAt.compareTo(a.createdAt)))
                        .first
                    : null;
                final isSelected = _selectedDayYmd == ymd;
                final isToday = ymd == todayYmd;

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: dayList.isEmpty
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedDayYmd = ymd);
                        },
                  child: AnimatedContainer(
                    duration: JotlookMotion.resolve(
                      context,
                      const Duration(milliseconds: 160),
                    ),
                    padding: EdgeInsets.all(isSelected ? 2.4 : 0.0),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: isSelected
                          ? Border.all(color: tokens.textPrimary, width: 1.7)
                          : null,
                    ),
                    child: newest != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(
                              isSelected ? 10.5 : 12.5,
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                RelativeImage(
                                  relativePath: newest.thumbPath,
                                  cacheWidth: 140,
                                ),
                                // Subtle bottom scrim ensures day numeral is always razor-legible
                                const DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.transparent,
                                        Color(0x00000000),
                                        Color(0x99000000),
                                      ],
                                      stops: [0.0, 0.52, 1.0],
                                    ),
                                  ),
                                ),
                                Align(
                                  alignment: Alignment.bottomLeft,
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      5,
                                      0,
                                      0,
                                      3.5,
                                    ),
                                    child: Text(
                                      '$day',
                                      style: JotlookTypography.numeric(
                                        const Color(0xFFFBFBFA),
                                        size: 11,
                                        weight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                if (dayList.length > 1)
                                  Positioned(
                                    top: 3.5,
                                    right: 3.5,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4.5,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black
                                            .withValues(alpha: 0.54),
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: Text(
                                        '${dayList.length}',
                                        style: JotlookTypography.numeric(
                                          const Color(0xFFFBFBFA),
                                          size: 9.5,
                                          weight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          )
                        : Center(
                            child: isToday
                                ? Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 30,
                                        height: 30,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: tokens.surfaceElevated,
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          '$day',
                                          style: JotlookTypography.numeric(
                                            tokens.textPrimary,
                                            size: 13.5,
                                            weight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Container(
                                        width: 4,
                                        height: 4,
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Color(0xFFF57E76),
                                        ),
                                      ),
                                    ],
                                  )
                                : Text(
                                    '$day',
                                    style: JotlookTypography.numeric(
                                      tokens.textMuted,
                                      size: 14,
                                      weight: FontWeight.w400,
                                    ),
                                  ),
                          ),
                  ),
                );
              },
            ),

            // Selected Day Photo Tray right underneath the month grid
            if (_selectedDayYmd != null && selectedDayPhotos.isNotEmpty) ...[
              const SizedBox(height: 18),
              Divider(height: 1, thickness: 0.75, color: tokens.hairline),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      _formatEditorialDateHeading(_selectedDayYmd!, isVi),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: JotlookTypography.label(
                        tokens.textPrimary,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    isVi
                        ? '${selectedDayPhotos.length} ảnh'
                        : '${selectedDayPhotos.length} photo(s)',
                    style: JotlookTypography.caption(tokens.textSecondary),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemCount: selectedDayPhotos.length,
                itemBuilder: (_, idx) {
                  final m = selectedDayPhotos[idx];
                  return _EditorialGridTile(
                    moment: m,
                    onTap: () => _openMomentInViewer(
                      target: m,
                      scope: selectedDayPhotos,
                      title: _formatDateHeading(_selectedDayYmd!, isVi),
                      returnMode: MemoriesViewMode.calendar,
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildOnThisDayBanner({
    required JotlookThemeTokens tokens,
    required bool isVi,
    required List<OnThisDayMatch> entries,
    required Map<String, List<Moment>> grouped,
  }) {
    final first = entries.first;
    final dayMoments = grouped[first.localDate] ?? const [];
    if (dayMoments.isEmpty) return const SizedBox.shrink();
    final cover = dayMoments.first;
    final dt = parseLocalDate(first.localDate);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          _year = dt.year;
          _month = dt.month;
          _selectedDayYmd = first.localDate;
          _showYearView = false;
        });
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: JotlookRadius.brLg,
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: JotlookRadius.brMd,
              child: SizedBox(
                width: 46,
                height: 46,
                child: RelativeImage(
                  relativePath: cover.thumbPath,
                  cacheWidth: 120,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isVi ? 'Ngày này năm xưa' : 'On This Day',
                    style: JotlookTypography.label(tokens.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isVi
                        ? '${first.yearsAgo} năm trước · Năm ${dt.year}'
                        : '${first.yearsAgo} year(s) ago · ${dt.year}',
                    style: JotlookTypography.caption(tokens.textSecondary),
                  ),
                ],
              ),
            ),
            Icon(
              LucideIcons.chevronRight,
              size: 18,
              color: tokens.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyInvite(JotlookThemeTokens tokens, bool isVi) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isVi
                  ? 'Chưa có khoảnh khắc nào.'
                  : 'No memories yet.',
              style: JotlookTypography.body(tokens.textSecondary),
            ),
            const SizedBox(height: 16),
            JotlookButton(
              label: isVi ? 'Chụp ảnh đầu tiên' : 'Take first photo',
              icon: LucideIcons.camera,
              onPressed: _returnToCamera,
            ),
          ],
        ),
      ),
    );
  }

  String _formatEditorialCaptureTime(Moment m, bool isVi) {
    final utc = DateTime.fromMillisecondsSinceEpoch(m.createdAt, isUtc: true);
    final wall = m.tzOffsetMinutes != null
        ? utc.add(Duration(minutes: m.tzOffsetMinutes!))
        : utc.toLocal();
    final hh = wall.hour.toString().padLeft(2, '0');
    final mm = wall.minute.toString().padLeft(2, '0');
    final todayYmd = formatLocalDate(DateTime.now());
    final yesterdayYmd =
        formatLocalDate(DateTime.now().subtract(const Duration(days: 1)));
    if (m.localDate == todayYmd) {
      return isVi ? 'Hôm nay · $hh:$mm' : 'Today · $hh:$mm';
    }
    if (m.localDate == yesterdayYmd) {
      return isVi ? 'Hôm qua · $hh:$mm' : 'Yesterday · $hh:$mm';
    }
    return '${_formatDateHeading(m.localDate, isVi)} · $hh:$mm';
  }

  String _formatEditorialDateHeading(String ymd, bool isVi) {
    final todayYmd = formatLocalDate(DateTime.now());
    final yesterdayYmd =
        formatLocalDate(DateTime.now().subtract(const Duration(days: 1)));
    final formatted = _formatDateHeading(ymd, isVi);
    if (ymd == todayYmd) {
      return isVi ? 'Hôm nay · $formatted' : 'Today · $formatted';
    }
    if (ymd == yesterdayYmd) {
      return isVi ? 'Hôm qua · $formatted' : 'Yesterday · $formatted';
    }
    final dt = parseLocalDate(ymd);
    const viWeekdays = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
    const enWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final wd = (isVi ? viWeekdays : enWeekdays)[(dt.weekday - 1).clamp(0, 6)];
    return '$wd · $formatted';
  }

  String _formatDateHeading(String ymd, bool isVi) {
    final parts = ymd.split('-');
    if (parts.length != 3) return ymd;
    return '${parts[2]}/${parts[1]}/${parts[0]}';
  }
}

/// Organic photo frame implementing exact V5 interaction:
/// - Preserves captured blob silhouette with sculptural shadow & optical hairline
/// - Tap once -> full uncropped original frame
/// - Hold 200 ms -> plays Live clip; cancels hold immediately if finger moves to swipe!
/// - Crisp subtle `LIVE` micro-cue when Live clip exists
/// - Accessible screen-reader Live toggle button when Live clip exists
class _V5LivePhotoFrame extends StatefulWidget {
  const _V5LivePhotoFrame({
    required this.moment,
    required this.isVi,
    required this.onTapPhoto,
  });

  final Moment moment;
  final bool isVi;
  final VoidCallback onTapPhoto;

  @override
  State<_V5LivePhotoFrame> createState() => _V5LivePhotoFrameState();
}

class _V5LivePhotoFrameState extends State<_V5LivePhotoFrame> {
  Timer? _holdTimer;
  Offset? _downPos;
  bool _playingLive = false;
  bool _didTriggerLive = false;

  bool get _hasLive =>
      !widget.moment.isSealed &&
      widget.moment.hasVideo &&
      widget.moment.videoPath != null;

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  void _cancelHold({bool stopPlayback = true}) {
    _holdTimer?.cancel();
    _holdTimer = null;
    _downPos = null;
    if (stopPlayback && _playingLive && mounted) {
      setState(() => _playingLive = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final m = widget.moment;
    final spec = m.effectiveBlobSpec;
    final ambientTint = PhotoAmbientAura.resolveAmbientColor(
      m.dominantColor,
      isDark: tokens.isDark,
    );

    return Semantics(
      label: widget.isVi ? 'Ảnh kỷ niệm' : 'Memory photo',
      customSemanticsActions: _hasLive
          ? {
              CustomSemanticsAction(
                label: widget.isVi ? 'Phát ảnh Live' : 'Play Live photo',
              ): () {
                setState(() => _playingLive = !_playingLive);
              },
            }
          : null,
      child: Listener(
        onPointerDown: (e) {
          _didTriggerLive = false;
          _downPos = e.position;
          if (!_hasLive) return;
          _holdTimer?.cancel();
          _holdTimer = Timer(const Duration(milliseconds: 200), () {
            if (!mounted) return;
            HapticFeedback.lightImpact();
            _didTriggerLive = true;
            setState(() => _playingLive = true);
          });
        },
        onPointerMove: (e) {
          final start = _downPos;
          if (start != null && (e.position - start).distance > 12.0) {
            // Finger moved to swipe horizontally/vertically -> cancel Live hold cleanly!
            _cancelHold(stopPlayback: true);
          }
        },
        onPointerUp: (_) => _cancelHold(stopPlayback: true),
        onPointerCancel: (_) => _cancelHold(stopPlayback: true),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_didTriggerLive) {
              _didTriggerLive = false;
              return;
            }
            widget.onTapPhoto();
          },
          child: LayoutBuilder(
            builder: (context, box) {
              final dim = box.biggest.shortestSide;
              return Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  IgnorePointer(
                    child: CustomPaint(
                      painter: OrganicBlobShadowPainter(
                        spec: spec,
                        isDark: tokens.isDark,
                        ambientTint: ambientTint,
                        elevation: 1.15,
                      ),
                    ),
                  ),
                  ClipPath(
                    clipper: OrganicBlobClipper(spec),
                    child: _playingLive && _hasLive
                        ? LivingVideoPlayer(
                            key: ValueKey('v5_live_${m.id}'),
                            relativeVideoPath: m.videoPath!,
                            coverRelativePath: m.imagePath,
                            muted: true,
                            looping: false,
                            playing: true,
                            onCompleted: () {
                              if (mounted) setState(() => _playingLive = false);
                            },
                          )
                        : RelativeImage(
                            relativePath: m.imagePath,
                            cacheWidth: 960,
                          ),
                  ),
                  IgnorePointer(
                    child: CustomPaint(
                      painter: LivingBubbleOverlayPainter(
                        path: OrganicBlobPathGenerator.buildPath(
                          Size.square(dim),
                          spec,
                        ),
                        tokens: tokens,
                        intensity: 0.9,
                      ),
                    ),
                  ),
                  if (_hasLive)
                    Positioned(
                      left: 12,
                      top: 6,
                      child: IgnorePointer(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _playingLive
                                ? const Color(0xFFF57E76)
                                : Colors.black.withValues(alpha: 0.48),
                            borderRadius: JotlookRadius.brFull,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.circleDot,
                                size: 11,
                                color: Color(0xFFFBFBFA),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'LIVE',
                                style: JotlookTypography.numeric(
                                  const Color(0xFFFBFBFA),
                                  size: 10.5,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Editorial grid tile with crisp micro-cues for Live / Voice / Note moments.
class _EditorialGridTile extends StatelessWidget {
  const _EditorialGridTile({
    required this.moment,
    required this.onTap,
  });

  final Moment moment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasLive = moment.hasVideo;
    final hasAudio = moment.hasAudio;
    final hasNote = moment.caption.trim().isNotEmpty;

    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Stack(
          fit: StackFit.expand,
          children: [
            RelativeImage(
              relativePath: moment.thumbPath,
              cacheWidth: 260,
            ),
            if (hasLive || hasAudio || hasNote)
              Positioned(
                right: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.52),
                    borderRadius: JotlookRadius.brFull,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasLive)
                        const Icon(
                          LucideIcons.circleDot,
                          size: 10.5,
                          color: Color(0xFFFBFBFA),
                        ),
                      if (hasAudio) ...[
                        if (hasLive) const SizedBox(width: 3),
                        const Icon(
                          LucideIcons.mic,
                          size: 10.5,
                          color: Color(0xFFFBFBFA),
                        ),
                      ],
                      if (hasNote && !hasAudio) ...[
                        if (hasLive) const SizedBox(width: 3),
                        const Icon(
                          LucideIcons.fileText,
                          size: 10.5,
                          color: Color(0xFFFBFBFA),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Quiet Swiss 4×3 micro-dot matrix motif inside empty Year View month tiles.
class _MiniMonthDotMatrix extends StatelessWidget {
  const _MiniMonthDotMatrix({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        3,
        (row) => Padding(
          padding: EdgeInsets.only(top: row == 0 ? 0 : 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(
              5,
              (_) => Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _V5ToolAction extends StatelessWidget {
  const _V5ToolAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      button: true,
      label: label,
      child: JotlookTapScale(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: tokens.textPrimary),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: JotlookTypography.caption(tokens.textSecondary)
                      .copyWith(fontSize: 12, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
