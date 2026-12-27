import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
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
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/jotlook_persona.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../core/widgets/living_video_player.dart';
import '../../core/widgets/tactile_artifacts.dart';
import '../../core/widgets/tag_icon_widget.dart';
import '../../data/models/journey.dart';
import '../../data/models/moment.dart';
import '../../data/repositories/moment_repository.dart';
import '../../services/audio_bite_service.dart';
import '../../services/device_gallery_sync_service.dart';
import '../../services/location_service.dart';
import '../../services/media_storage_service.dart';
import '../../services/notification_service.dart';
import '../../services/tactile_sfx_service.dart';
import '../../services/video_export_service.dart';
import '../../state/app_providers.dart';
import '../camera/camera_home_screen.dart';
import '../chains/memory_chains_screen.dart';
import '../recap/then_and_now_screen.dart';

class DayTimelineScreen extends ConsumerStatefulWidget {
  const DayTimelineScreen({
    super.key,
    required this.initialLocalDate,
    this.initialMomentId,
  });

  final String initialLocalDate;

  /// Optional exact Moment ID to focus first when opened from Grid / Deep Link
  /// so the user lands directly on the tapped photo (V4.0 Section B & 07).
  final String? initialMomentId;

  @override
  ConsumerState<DayTimelineScreen> createState() => _DayTimelineScreenState();
}

class _DayTimelineScreenState extends ConsumerState<DayTimelineScreen> {
  static const int _kCenterPage = 10000;

  late final DateTime _anchorDate;
  late final PageController _pageController;
  late String _currentDate;
  int _currentPage = _kCenterPage;
  int _daySlideDir = 1;
  String? _activeTimelineVideoId;
  bool _timelineVideoMuted = true;

  @override
  void initState() {
    super.initState();
    _currentDate = widget.initialLocalDate;
    _anchorDate = parseLocalDate(widget.initialLocalDate);
    _pageController = PageController(initialPage: _kCenterPage);
  }

  @override
  void dispose() {
    unawaited(AudioBiteService.instance.stopPlayback());
    _pageController.dispose();
    super.dispose();
  }

  String _dateForPage(int pageIndex) {
    return formatLocalDate(_anchorDate.add(Duration(days: pageIndex - _kCenterPage)));
  }

  String _formatEditorialDate(String ymd, bool isVi) {
    final dt = parseLocalDate(ymd);
    final nowYear = DateTime.now().year;
    if (isVi) {
      const wdVi = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
      final wd = wdVi[(dt.weekday - 1).clamp(0, 6)];
      final yearSuffix = dt.year == nowYear ? '' : ' · ${dt.year}';
      return '$wd, ${dt.day} Th${dt.month}$yearSuffix';
    }
    const wdEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const moEn = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final wd = wdEn[(dt.weekday - 1).clamp(0, 6)];
    final mo = moEn[(dt.month - 1).clamp(0, 11)];
    final yearSuffix = dt.year == nowYear ? '' : ', ${dt.year}';
    return '$wd, $mo ${dt.day}$yearSuffix';
  }

  void _shiftDay(int delta) {
    final targetPage = _currentPage + delta;
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        targetPage,
        duration: const Duration(milliseconds: 300),
        curve: kEditorialCurve,
      );
    } else {
      HapticFeedback.selectionClick();
      setState(() {
        _daySlideDir = delta >= 0 ? 1 : -1;
        _currentPage = targetPage;
        _currentDate = _dateForPage(targetPage);
      });
    }
  }

  void _jumpToDate(String targetLocalDate) {
    final targetDt = parseLocalDate(targetLocalDate);
    final diffDays = targetDt.difference(_anchorDate).inDays;
    final targetPage = _kCenterPage + diffDays;
    setState(() {
      _daySlideDir = targetPage >= _currentPage ? 1 : -1;
      _currentPage = targetPage;
      _currentDate = targetLocalDate;
    });
    if (_pageController.hasClients) {
      _pageController.jumpToPage(targetPage);
    }
  }

  void _openOrganicLightbox({
    required List<Moment> dayMoments,
    required int initialIndex,
    required List<Journey> journeys,
    required AppL10n l10n,
  }) {
    final journeyById = {for (final j in journeys) j.id: j};
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierDismissible: true,
        barrierColor: Colors.transparent,
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (_, animation, _) => FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: kEditorialCurve,
            reverseCurve: Curves.easeInCubic,
          ),
          child: _OrganicPhotoLightbox(
            moments: dayMoments,
            initialIndex: initialIndex.clamp(0, dayMoments.length - 1),
            journeyById: journeyById,
            l10n: l10n,
            onRequestEdit: (target) {
              Navigator.of(context).pop();
              _editMoment(target, journeys, l10n);
            },
            onRequestShare: (target) {
              Navigator.of(context).pop();
              _sharePolaroid(target, l10n);
            },
          ),
        ),
      ),
    );
  }

  Future<void> _deleteWithUndo(Moment moment, AppL10n l10n) async {
    HapticFeedback.lightImpact();
    await ref
        .read(momentsControllerProvider.notifier)
        .deleteMoment(moment, deleteFiles: false);
    if (!mounted) return;

    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          l10n.isVi
              ? 'Đã chuyển vào Thùng rác (lưu 30 ngày).'
              : 'Moved to Trash (kept for 30 days).',
        ),
        action: SnackBarAction(
          label: l10n.undo,
          onPressed: () {
            ref
                .read(momentsControllerProvider.notifier)
                .restoreFromTrash(moment.id);
          },
        ),
      ),
    );
  }

  Future<void> _editMoment(
    Moment moment,
    List<Journey> journeys,
    AppL10n l10n,
  ) async {
    final tokens = context.tokens;
    final captionCtrl = TextEditingController(text: moment.caption);
    final placeCtrl = TextEditingController(text: moment.locationLabel ?? '');
    var selectedJourneyId = moment.journeyId;
    var selectedDate = moment.localDate;
    var selectedMoodLevel = moment.moodLevel;
    var isFavorite = moment.isFavorite;
    var hideFromMemories = moment.hideFromMemories;
    var editedLat = moment.lat;
    var editedLng = moment.lng;
    var editedAudioPath = moment.audioPath;
    var recordingAudio = false;
    var recordSeconds = 0;
    Timer? recordTimer;
    var editedUnlockAt = moment.unlockAt;
    final personaProfile = ref.read(settingsControllerProvider).personaProfile;
    final lockPresets =
        personaProfile.timeLockPresets(DateTime.now(), isVi: l10n.isVi);
    var lockStep = 0;
    if (editedUnlockAt != null) {
      lockStep = 99;
      for (var i = 0; i < lockPresets.length; i++) {
        if ((lockPresets[i].unlockAtUtcMs - editedUnlockAt).abs() <
            const Duration(days: 3).inMilliseconds) {
          lockStep = i + 1;
          break;
        }
      }
    }
    var fetchingGps = false;

    try {
      await showJotlookFrostedSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const JotlookSheetHandle(),
                  TextField(
                    controller: captionCtrl,
                    autofocus: moment.caption.isEmpty,
                    maxLength: 140,
                    style: TextStyle(color: tokens.textPrimary, fontSize: 15),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: l10n.captionPlaceholder,
                      hintStyle: TextStyle(color: tokens.textMuted),
                      border: InputBorder.none,
                    ),
                  ),
                  Divider(height: 16, thickness: 0.5, color: tokens.hairline),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: placeCtrl,
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 14,
                          ),
                          decoration: InputDecoration(
                            prefixIcon: Icon(
                              LucideIcons.mapPin,
                              size: 15,
                              color: editedLat != null
                                  ? tokens.textPrimary
                                  : tokens.textMuted,
                            ),
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 28,
                              minHeight: 24,
                            ),
                            hintText: l10n.addPlaceManually,
                            hintStyle: TextStyle(
                              color: tokens.textMuted,
                              fontSize: 14,
                            ),
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                      JotlookTapScale(
                        onTap: fetchingGps
                            ? null
                            : () async {
                                setModalState(() => fetchingGps = true);
                                try {
                                  final pos = await LocationService.instance
                                      .getQuickForegroundPosition(
                                    requestPermission: true,
                                    forceRefresh: true,
                                  );
                                  if (pos != null) {
                                    editedLat = pos.latitude;
                                    editedLng = pos.longitude;
                                    final label = await LocationService.instance
                                        .reverseGeocodeConcise(
                                      pos.latitude,
                                      pos.longitude,
                                    );
                                    if (label != null && label.isNotEmpty) {
                                      placeCtrl.text = label;
                                    } else if (placeCtrl.text.trim().isEmpty) {
                                      placeCtrl.text =
                                          '${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)}';
                                    }
                                  }
                                } finally {
                                  if (ctx.mounted) {
                                    setModalState(() => fetchingGps = false);
                                  }
                                }
                              },
                        child: Container(
                          height: 32,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: tokens.slotEmpty,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (fetchingGps)
                                SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.5,
                                    color: tokens.textPrimary,
                                  ),
                                )
                              else
                                Icon(
                                  LucideIcons.locateFixed,
                                  size: 13,
                                  color: editedLat != null
                                      ? tokens.textPrimary
                                      : tokens.textMuted,
                                ),
                              const SizedBox(width: 5),
                              Text(
                                'GPS',
                                style: TextStyle(
                                  color: editedLat != null
                                      ? tokens.textPrimary
                                      : tokens.textMuted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Monochrome Tag selector (calm elevated active highlight)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: [
                        for (final j in journeys)
                          () {
                            final sel = selectedJourneyId == j.id;
                            return GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setModalState(() {
                                  selectedJourneyId = sel ? null : j.id;
                                });
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                curve: kEditorialCurve,
                                margin: const EdgeInsets.only(right: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: sel
                                      ? (tokens.isDark
                                          ? const Color(0xFF282832)
                                          : tokens.textPrimary
                                              .withValues(alpha: 0.10))
                                      : tokens.slotEmpty,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: sel
                                        ? tokens.textPrimary
                                            .withValues(alpha: 0.6)
                                        : Colors.transparent,
                                    width: 0.9,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TagIconGlyph(
                                      iconName: j.iconName,
                                      size: 13,
                                      color: tokens.textPrimary,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      j.name,
                                      style: TextStyle(
                                        color: sel
                                            ? tokens.textPrimary
                                            : tokens.textMuted,
                                        fontSize: 12,
                                        fontWeight: sel
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }(),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Optional 5-level Mood chips + Favorite + Hide from Memories
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: [
                        for (final mood in MomentMood.values)
                          () {
                            final sel = selectedMoodLevel == mood.level;
                            return GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setModalState(() {
                                  selectedMoodLevel = sel ? null : mood.level;
                                });
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                margin: const EdgeInsets.only(right: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: sel
                                      ? tokens.brandAccent
                                          .withValues(alpha: 0.16)
                                      : tokens.slotEmpty,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: sel
                                        ? tokens.brandAccent
                                        : Colors.transparent,
                                    width: 0.85,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      mood.icon,
                                      size: 12.5,
                                      color: sel
                                          ? tokens.brandAccent
                                          : tokens.textMuted,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      mood.label(l10n.isVi),
                                      style: TextStyle(
                                        color: sel
                                            ? tokens.brandAccent
                                            : tokens.textMuted,
                                        fontSize: 11.5,
                                        fontWeight: sel
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setModalState(() => isFavorite = !isFavorite);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: isFavorite
                                ? tokens.brandAccent.withValues(alpha: 0.14)
                                : tokens.slotEmpty,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isFavorite
                                  ? tokens.brandAccent
                                  : Colors.transparent,
                              width: 0.85,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.heart,
                                size: 12.5,
                                color: isFavorite
                                    ? tokens.brandAccent
                                    : tokens.textMuted,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                l10n.isVi ? 'Yêu thích' : 'Favorite',
                                style: TextStyle(
                                  color: isFavorite
                                      ? tokens.brandAccent
                                      : tokens.textMuted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setModalState(
                            () => hideFromMemories = !hideFromMemories,
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: hideFromMemories
                                ? tokens.textPrimary.withValues(alpha: 0.12)
                                : tokens.slotEmpty,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                hideFromMemories
                                    ? LucideIcons.eyeOff
                                    : LucideIcons.eye,
                                size: 12.5,
                                color: hideFromMemories
                                    ? tokens.textPrimary
                                    : tokens.textMuted,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                l10n.isVi
                                    ? 'Ẩn khỏi Gợi ý ký ức'
                                    : 'Hide from Memories',
                                style: TextStyle(
                                  color: hideFromMemories
                                      ? tokens.textPrimary
                                      : tokens.textMuted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),
                  Row(
                    children: [
                      JotlookTapScale(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: parseLocalDate(selectedDate),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                            builder: (dCtx, child) => Theme(
                              data: jotlookPickerTheme(dCtx),
                              child: child!,
                            ),
                          );
                          if (picked != null) {
                            setModalState(
                              () => selectedDate = formatLocalDate(picked),
                            );
                          }
                        },
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: tokens.slotEmpty,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.calendar,
                                size: 14,
                                color: tokens.textMuted,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                selectedDate,
                                style: jotlookNumericStyle(
                                  color: tokens.textPrimary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onLongPress: () async {
                          HapticFeedback.mediumImpact();
                          final now = DateTime.now();
                          final tomorrow =
                              DateTime(now.year, now.month, now.day + 1);
                          final initDt = editedUnlockAt != null
                              ? DateTime.fromMillisecondsSinceEpoch(
                                  editedUnlockAt!,
                                  isUtc: true,
                                ).toLocal()
                              : DateTime(now.year, now.month + 3, now.day);
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate:
                                initDt.isBefore(tomorrow) ? tomorrow : initDt,
                            firstDate: tomorrow,
                            lastDate: DateTime(now.year + 25, 12, 31),
                            builder: (dCtx, child) => Theme(
                              data: jotlookPickerTheme(dCtx),
                              child: child!,
                            ),
                          );
                          if (picked != null) {
                            setModalState(() {
                              lockStep = 99;
                              editedUnlockAt = DateTime(
                                picked.year,
                                picked.month,
                                picked.day,
                                9,
                              ).toUtc().millisecondsSinceEpoch;
                            });
                          }
                        },
                        child: JotlookTapScale(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setModalState(() {
                              lockStep = lockStep >= lockPresets.length
                                  ? 0
                                  : lockStep + 1;
                              editedUnlockAt =
                                  (lockStep >= 1 &&
                                          lockStep <= lockPresets.length)
                                      ? lockPresets[lockStep - 1].unlockAtUtcMs
                                      : null;
                            });
                          },
                          child: Container(
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 11),
                            decoration: BoxDecoration(
                              color: editedUnlockAt != null
                                  ? tokens.textPrimary.withValues(alpha: 0.14)
                                  : tokens.slotEmpty,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: editedUnlockAt != null
                                    ? tokens.textPrimary.withValues(alpha: 0.45)
                                    : Colors.transparent,
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.lock,
                                  size: 13.5,
                                  color: editedUnlockAt != null
                                      ? tokens.textPrimary
                                      : tokens.textMuted,
                                ),
                                if (editedUnlockAt != null) ...[
                                  const SizedBox(width: 4),
                                  Text(
                                    (lockStep >= 1 &&
                                            lockStep <= lockPresets.length)
                                        ? lockPresets[lockStep - 1].shortLabel
                                        : () {
                                            final d = DateTime
                                                    .fromMillisecondsSinceEpoch(
                                                  editedUnlockAt!,
                                                  isUtc: true,
                                                ).toLocal();
                                            return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
                                          }(),
                                    style: jotlookNumericStyle(
                                      color: tokens.textPrimary,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (AudioBiteService.instance.isSupported) ...[
                        const SizedBox(width: 8),
                        GestureDetector(
                          onLongPress: editedAudioPath != null && !recordingAudio
                              ? () {
                                  HapticFeedback.lightImpact();
                                  unawaited(
                                    AudioBiteService.instance.stopPlayback(),
                                  );
                                  setModalState(() => editedAudioPath = null);
                                }
                              : null,
                          child: JotlookTapScale(
                            onTap: () async {
                              if (recordingAudio) {
                                recordTimer?.cancel();
                                final saved = await AudioBiteService.instance
                                    .stopRecording();
                                if (!ctx.mounted) return;
                                HapticFeedback.lightImpact();
                                setModalState(() {
                                  recordingAudio = false;
                                  recordSeconds = 0;
                                  if (saved != null) editedAudioPath = saved;
                                });
                                return;
                              }
                              if (editedAudioPath != null) {
                                HapticFeedback.selectionClick();
                                await AudioBiteService.instance.togglePlayback(
                                  momentId: moment.id,
                                  relativeAudioPath: editedAudioPath!,
                                );
                                return;
                              }
                              HapticFeedback.mediumImpact();
                              final started = await AudioBiteService.instance
                                  .startRecording(moment.id);
                              if (started == null || !ctx.mounted) return;
                              setModalState(() {
                                recordingAudio = true;
                                recordSeconds = 1;
                              });
                              recordTimer?.cancel();
                              recordTimer = Timer.periodic(
                                const Duration(seconds: 1),
                                (t) async {
                                  if (!ctx.mounted || !recordingAudio) {
                                    t.cancel();
                                    return;
                                  }
                                  if (recordSeconds >= 5) {
                                    t.cancel();
                                    final saved = await AudioBiteService
                                        .instance
                                        .stopRecording();
                                    if (!ctx.mounted) return;
                                    HapticFeedback.lightImpact();
                                    setModalState(() {
                                      recordingAudio = false;
                                      recordSeconds = 0;
                                      if (saved != null) {
                                        editedAudioPath = saved;
                                      }
                                    });
                                  } else {
                                    setModalState(() => recordSeconds++);
                                  }
                                },
                              );
                            },
                            child: Container(
                              height: 40,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 11),
                              decoration: BoxDecoration(
                                color: recordingAudio
                                    ? tokens.brandAccent
                                        .withValues(alpha: 0.16)
                                    : (editedAudioPath != null
                                        ? tokens.textPrimary
                                            .withValues(alpha: 0.14)
                                        : tokens.slotEmpty),
                                borderRadius: JotlookRadius.brMd,
                                border: Border.all(
                                  color: recordingAudio
                                      ? tokens.brandAccent
                                      : (editedAudioPath != null
                                          ? tokens.textPrimary
                                              .withValues(alpha: 0.45)
                                          : Colors.transparent),
                                  width: 0.85,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    recordingAudio
                                        ? LucideIcons.square
                                        : (editedAudioPath != null
                                            ? LucideIcons.volume2
                                            : LucideIcons.mic),
                                    size: 13.5,
                                    color: recordingAudio
                                        ? tokens.brandAccent
                                        : (editedAudioPath != null
                                            ? tokens.textPrimary
                                            : tokens.textMuted),
                                  ),
                                  if (recordingAudio) ...[
                                    const SizedBox(width: 4),
                                    Text(
                                      '${recordSeconds}s',
                                      style: jotlookNumericStyle(
                                        color: tokens.brandAccent,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      JotlookButton(
                        label: l10n.save,
                        variant: JotlookButtonVariant.primary,
                        size: JotlookButtonSize.sm,
                        onPressed: () async {
                          if (recordingAudio) {
                            recordTimer?.cancel();
                            final saved = await AudioBiteService.instance
                                .stopRecording();
                            recordingAudio = false;
                            if (saved != null) editedAudioPath = saved;
                          }
                          var updated = moment.copyWith(
                            caption: captionCtrl.text.trim(),
                            lat: editedLat,
                            lng: editedLng,
                            locationLabel: placeCtrl.text.trim().isEmpty
                                ? null
                                : placeCtrl.text.trim(),
                            clearLocationLabel: placeCtrl.text.trim().isEmpty,
                            journeyId: selectedJourneyId,
                            clearJourney: selectedJourneyId == null,
                            audioPath: editedAudioPath,
                            clearAudio: editedAudioPath == null,
                            unlockAt: editedUnlockAt,
                            clearUnlockAt: editedUnlockAt == null,
                            isFavorite: isFavorite,
                            moodLevel: selectedMoodLevel,
                            clearMoodLevel: selectedMoodLevel == null,
                            hideFromMemories: hideFromMemories,
                            localDate: selectedDate,
                            updatedAt:
                                DateTime.now().toUtc().millisecondsSinceEpoch,
                          );
                          final settings = ref.read(settingsControllerProvider);
                          final activeJ = selectedJourneyId != null
                              ? journeys
                                  .where((j) => j.id == selectedJourneyId)
                                  .firstOrNull
                              : null;
                          final syncedUri = await DeviceGallerySyncService
                              .instance
                              .syncMomentToDeviceGallery(
                            moment: updated,
                            journey: activeJ,
                            saveToDeviceGallery: settings.saveCopyToGallery,
                          );
                          updated = updated.copyWith(
                            deviceGalleryUri: syncedUri,
                            clearDeviceGalleryUri: syncedUri == null,
                          );
                          await ref
                              .read(momentsControllerProvider.notifier)
                              .updateMoment(updated);
                          if (editedUnlockAt != null) {
                            unawaited(
                              NotificationService.instance
                                  .scheduleUnlockNotification(
                                momentId: updated.id,
                                localDate: updated.localDate,
                                unlockAtLocal:
                                    DateTime.fromMillisecondsSinceEpoch(
                                  editedUnlockAt!,
                                  isUtc: true,
                                ).toLocal(),
                                isVi: l10n.isVi,
                              ),
                            );
                          } else {
                            unawaited(
                              NotificationService.instance
                                  .cancelUnlockNotification(updated.id),
                            );
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted && selectedDate != _currentDate) {
                            _jumpToDate(selectedDate);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
      );
    } finally {
      recordTimer?.cancel();
      if (recordingAudio) {
        unawaited(AudioBiteService.instance.stopRecording());
      }
      unawaited(AudioBiteService.instance.stopPlayback());
    }
  }

  Future<void> _openMomentActionsSheet({
    required Moment moment,
    required List<Journey> journeys,
    required bool isPro,
    required AppL10n l10n,
  }) async {
    final tokens = context.tokens;
    final isSealed = moment.isTimeLocked || moment.isReadyToUnseal;
    await showJotlookFrostedSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const JotlookSheetHandle(bottomMargin: 12),
              if (!isSealed) ...[
                _actionSheetRow(
                  tokens: tokens,
                  icon: LucideIcons.pencil,
                  label: l10n.editMoment,
                  onTap: () {
                    Navigator.pop(ctx);
                    _editMoment(moment, journeys, l10n);
                  },
                ),
                _actionSheetRow(
                  tokens: tokens,
                  icon: LucideIcons.heart,
                  label: moment.isFavorite
                      ? (l10n.isVi ? 'Bỏ Yêu thích' : 'Remove Favorite')
                      : (l10n.isVi ? 'Đánh dấu Yêu thích' : 'Mark as Favorite'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await ref
                        .read(momentsControllerProvider.notifier)
                        .updateMoment(
                          moment.copyWith(
                            isFavorite: !moment.isFavorite,
                            updatedAt:
                                DateTime.now().toUtc().millisecondsSinceEpoch,
                          ),
                        );
                  },
                ),
                _actionSheetRow(
                  tokens: tokens,
                  icon: LucideIcons.star,
                  label: l10n.setAsDayCover,
                  onTap: () async {
                    Navigator.pop(ctx);
                    await ref
                        .read(momentsControllerProvider.notifier)
                        .setDayCover(
                          localDate: moment.localDate,
                          momentId: moment.id,
                        );
                  },
                ),
                _actionSheetRow(
                  tokens: tokens,
                  icon: LucideIcons.camera,
                  label: l10n.isVi ? 'Chụp lại cùng góc' : 'Reshoot same angle',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(
                      JotlookPageRoute(
                        direction: JotlookSlideDirection.fromRight,
                        builder: (_) => ThenAndNowScreen(anchorMoment: moment),
                      ),
                    );
                  },
                ),
                _actionSheetRow(
                  tokens: tokens,
                  icon: LucideIcons.folderPlus,
                  label: l10n.isVi ? 'Thêm vào bộ ảnh' : 'Add to photo set',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(
                      JotlookPageRoute(
                        direction: JotlookSlideDirection.fromRight,
                        builder: (_) => const MemoryChainsScreen(),
                      ),
                    );
                  },
                ),
                _actionSheetRow(
                  tokens: tokens,
                  icon: LucideIcons.download,
                  label: moment.hasUncroppedOriginal
                      ? (l10n.isVi
                          ? 'Xuất ảnh gốc nguyên khung'
                          : 'Export full-frame original')
                      : (l10n.isVi
                          ? 'Xuất ảnh (bản vuông 1:1)'
                          : 'Export photo (1:1 legacy)'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await _exportOriginalPhoto(moment, l10n);
                  },
                ),
                _actionSheetRow(
                  tokens: tokens,
                  icon: LucideIcons.share2,
                  label: l10n.sharePolaroid,
                  onTap: () {
                    Navigator.pop(ctx);
                    _sharePolaroid(moment, l10n);
                  },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Divider(
                    height: 1,
                    thickness: 0.5,
                    color: tokens.hairline,
                  ),
                ),
              ],
              _actionSheetRow(
                tokens: tokens,
                icon: LucideIcons.trash2,
                label: l10n.deleteMoment,
                isDestructive: true,
                onTap: () {
                  Navigator.pop(ctx);
                  _deleteWithUndo(moment, l10n);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _exportOriginalPhoto(Moment moment, AppL10n l10n) async {
    final isVi = l10n.isVi;
    final relPath =
        moment.hasUncroppedOriginal ? moment.originalImagePath! : moment.imagePath;
    final absPath =
        await MediaStorageService.instance.resolveAbsolutePath(relPath);
    final file = File(absPath);
    if (!await file.exists()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isVi ? 'Không tìm thấy tệp ảnh trên máy.' : 'Photo file not found.',
            ),
          ),
        );
      }
      return;
    }
    try {
      await Gal.putImage(file.path, album: 'Jotlook');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              moment.hasUncroppedOriginal
                  ? (isVi
                      ? 'Đã xuất ảnh gốc nguyên khung vào thư viện máy.'
                      : 'Exported full-frame original photo to your gallery.')
                  : (isVi
                      ? 'Đã xuất bản 1:1 vào thư viện (ảnh cũ không có bản nguyên khung).'
                      : 'Exported 1:1 photo (legacy item has no uncropped original).'),
            ),
          ),
        );
      }
    } catch (_) {
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
    }
  }

  Widget _actionSheetRow({
    required JotlookThemeTokens tokens,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    final fg = isDestructive ? tokens.error : tokens.textPrimary;
    return JotlookTapScale(
      scaleDown: 0.98,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 14),
            Text(
              label,
              style: TextStyle(
                color: fg,
                fontSize: 14.5,
                fontWeight: isDestructive ? FontWeight.w500 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sharePolaroid(Moment moment, AppL10n l10n) async {
    if (moment.isTimeLocked || moment.isReadyToUnseal) return;
    final key = GlobalKey();
    final tokens = context.tokens;
    final blob = moment.effectiveBlobSpec;
    final realColor = Color(moment.dominantColor ?? 0xFF8A8882);
    final hexLabel = () {
      final r = (realColor.r * 255).round().toRadixString(16).padLeft(2, '0');
      final g = (realColor.g * 255).round().toRadixString(16).padLeft(2, '0');
      final b = (realColor.b * 255).round().toRadixString(16).padLeft(2, '0');
      return '#${(r + g + b).toUpperCase()}';
    }();
    var darkCard = tokens.isDark;
    var showLocation = false; // Privacy-first default: strip location/GPS!
    var showCaption = true;
    var showHex = true;
    var busy = false;

    Future<File?> captureCardPng() async {
      final boundary =
          key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final img = await boundary.toImage(pixelRatio: 3.2);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return null;
      final tempDir = await getTemporaryDirectory();
      final f = File(
        p.join(
          tempDir.path,
          'jotlook_card_${moment.id}_${DateTime.now().millisecondsSinceEpoch}.png',
        ),
      );
      await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
      return f;
    }

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'SignatureCard',
      barrierColor: Colors.black.withValues(alpha: 0.72),
      transitionDuration: const Duration(milliseconds: 240),
      transitionBuilder: (_, anim, _, child) {
        final c = CurvedAnimation(parent: anim, curve: kEditorialCurve);
        return FadeTransition(
          opacity: c,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(c),
            child: child,
          ),
        );
      },
      pageBuilder: (ctx, _, _) => StatefulBuilder(
        builder: (ctx, setCardState) {
          final cardBg =
              darkCard ? const Color(0xFF0D0D10) : const Color(0xFFFAF8F4);
          final primaryInk =
              darkCard ? const Color(0xFFF5F4F0) : const Color(0xFF1C1B18);
          final mutedInk =
              darkCard ? const Color(0xFF8E8C86) : const Color(0xFF6E6A61);
          final borderCol = darkCard
              ? Colors.white.withValues(alpha: 0.12)
              : const Color(0xFFE6E2D8);

          return BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Dialog(
              backgroundColor: Colors.transparent,
              elevation: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RepaintBoundary(
                    key: key,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: kEditorialCurve,
                      width: 304,
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: borderCol, width: 0.8),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 32,
                            offset: const Offset(0, 14),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${moment.localDate} · ${formatTimeHm(moment.createdDateTime)}',
                                style: jotlookNumericStyle(
                                  color: mutedInk,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (showHex)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 9,
                                      height: 9,
                                      decoration: BoxDecoration(
                                        color: realColor,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color:
                                              primaryInk.withValues(alpha: 0.2),
                                          width: 0.6,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      hexLabel,
                                      style: jotlookNumericStyle(
                                        color: mutedInk,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          AspectRatio(
                            aspectRatio: 1.0,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CustomPaint(
                                  painter: _TimelineOrganicShadowPainter(
                                    spec: blob,
                                    shadowColor: Colors.black.withValues(
                                      alpha: darkCard ? 0.55 : 0.14,
                                    ),
                                  ),
                                ),
                                ClipPath(
                                  clipper: OrganicBlobClipper(blob),
                                  child: RelativeImage(
                                    relativePath: moment.imagePath,
                                    cacheWidth: 960,
                                  ),
                                ),
                                IgnorePointer(
                                  child: CustomPaint(
                                    painter: OrganicBlobBorderPainter(
                                      spec: blob,
                                      color: realColor.withValues(alpha: 0.38),
                                      strokeWidth: 0.9,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (showCaption && moment.caption.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Text(
                              moment.caption,
                              textAlign: TextAlign.center,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: primaryInk,
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                height: 1.4,
                              ),
                            ),
                          ],
                          if (showLocation &&
                              !moment.hideLocation &&
                              (moment.locationLabel ?? '').isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  LucideIcons.mapPin,
                                  size: 11,
                                  color: mutedInk,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    moment.locationLabel!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: mutedInk,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Explicit Share Privacy Preview toggles (GPS stripped by default)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      if ((moment.locationLabel ?? '').isNotEmpty &&
                          !moment.hideLocation)
                        GestureDetector(
                          onTap: () =>
                              setCardState(() => showLocation = !showLocation),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: showLocation
                                  ? tokens.brandAccent.withValues(alpha: 0.90)
                                  : const Color(0xCC14161C),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: showLocation
                                    ? tokens.brandAccent
                                    : Colors.white.withValues(alpha: 0.24),
                                width: 0.75,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  showLocation
                                      ? LucideIcons.mapPin
                                      : LucideIcons.mapPinOff,
                                  size: 11.5,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  l10n.isVi
                                      ? (showLocation
                                          ? 'Hiện vị trí'
                                          : 'Ẩn vị trí')
                                      : (showLocation
                                          ? 'Location ON'
                                          : 'Location OFF'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (moment.caption.isNotEmpty)
                        GestureDetector(
                          onTap: () =>
                              setCardState(() => showCaption = !showCaption),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: showCaption
                                  ? const Color(0xE6242730)
                                  : const Color(0xB314161C),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.24),
                                width: 0.75,
                              ),
                            ),
                            child: Text(
                              l10n.isVi
                                  ? (showCaption ? 'Ghi chú: Bật' : 'Ghi chú: Ẩn')
                                  : (showCaption ? 'Note: ON' : 'Note: OFF'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                      GestureDetector(
                        onTap: () => setCardState(() => showHex = !showHex),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: showHex
                                ? const Color(0xE6242730)
                                : const Color(0xB314161C),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.24),
                              width: 0.75,
                            ),
                          ),
                          child: Text(
                            l10n.isVi
                                ? (showHex ? 'Mã màu: Bật' : 'Mã màu: Ẩn')
                                : (showHex ? 'HEX: ON' : 'HEX: OFF'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      JotlookTapScale(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setCardState(() => darkCard = !darkCard);
                        },
                        child: Container(
                          height: 40,
                          width: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: tokens.surface.withValues(alpha: 0.92),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                              width: 0.75,
                            ),
                          ),
                          child: Icon(
                            darkCard ? LucideIcons.sun : LucideIcons.moon,
                            size: 15,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      JotlookTapScale(
                        onTap: busy
                            ? null
                            : () async {
                                setCardState(() => busy = true);
                                try {
                                  final f = await captureCardPng();
                                  if (f != null) {
                                    await Gal.putImage(
                                      f.path,
                                      album: 'Jotlook Recap',
                                    );
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(l10n.savedToGalleryMsg),
                                        ),
                                      );
                                    }
                                  }
                                } finally {
                                  if (ctx.mounted) {
                                    setCardState(() => busy = false);
                                  }
                                }
                              },
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: tokens.surface.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                              width: 0.75,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.download,
                                size: 14,
                                color: tokens.textPrimary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                l10n.isVi ? 'Lưu' : 'Save',
                                style: TextStyle(
                                  color: tokens.textPrimary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (moment.hasAudio &&
                          VideoExportService.instance.isSupported) ...[
                        const SizedBox(width: 10),
                        JotlookTapScale(
                          onTap: busy
                              ? null
                              : () async {
                                  setCardState(() => busy = true);
                                  try {
                                    final mp4 = await VideoExportService
                                        .instance
                                        .exportLivingMomentMp4(moment);
                                    if (mp4 == null) return;
                                    try {
                                      await Gal.putVideo(
                                        mp4.path,
                                        album: 'Jotlook Recap',
                                      );
                                    } catch (_) {}
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    await SharePlus.instance.share(
                                      ShareParams(files: [XFile(mp4.path)]),
                                    );
                                  } finally {
                                    if (ctx.mounted) {
                                      setCardState(() => busy = false);
                                    }
                                  }
                                },
                          child: Container(
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: tokens.surface.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                                width: 0.75,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (busy)
                                  SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.5,
                                      color: tokens.textPrimary,
                                    ),
                                  )
                                else
                                  Icon(
                                    LucideIcons.clapperboard,
                                    size: 14,
                                    color: tokens.textPrimary,
                                  ),
                                const SizedBox(width: 6),
                                Text(
                                  'MP4',
                                  style: jotlookNumericStyle(
                                    color: tokens.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 10),
                      JotlookTapScale(
                        onTap: busy
                            ? null
                            : () async {
                                setCardState(() => busy = true);
                                try {
                                  final f = await captureCardPng();
                                  if (f == null) return;
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  await SharePlus.instance.share(
                                    ShareParams(files: [XFile(f.path)]),
                                  );
                                } finally {
                                  if (ctx.mounted) {
                                    setCardState(() => busy = false);
                                  }
                                }
                              },
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: tokens.textPrimary,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.share2,
                                size: 14,
                                color: tokens.background,
                              ),
                              const SizedBox(width: 7),
                              Text(
                                l10n.isVi ? 'Chia sẻ' : 'Share',
                                style: TextStyle(
                                  color: tokens.background,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final settings = ref.watch(settingsControllerProvider);
    final l10n = AppL10n.of(context, settings.language);
    final allMoments = ref.watch(momentsControllerProvider).value ?? const [];
    final journeys = ref.watch(journeysControllerProvider).value ?? const [];

    return Scaffold(
      backgroundColor: tokens.background,
      body: TactileDeskBackdrop(
        child: SafeArea(
          child: Column(
          children: [
            JotlookTopBar(
                left: StrokeIconButton(
                  icon: LucideIcons.arrowLeft,
                  tooltip: l10n.isVi ? 'Quay lại' : 'Back',
                  onTap: () => Navigator.of(context).pop(),
                ),
                center: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StrokeIconButton(
                      icon: LucideIcons.chevronLeft,
                      size: 16,
                      padding: const EdgeInsets.all(6),
                      tooltip: l10n.isVi ? 'Ngày trước' : 'Previous day',
                      onTap: () => _shiftDay(-1),
                    ),
                    ClipRect(
                      child: AnimatedSwitcher(
                        duration: JotlookMotion.resolve(
                          context,
                          JotlookMotion.component,
                        ),
                        switchInCurve: kEditorialCurve,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, anim) {
                          final isIncoming =
                              child.key == ValueKey(_currentDate);
                          final dx = isIncoming
                              ? 0.25 * _daySlideDir
                              : -0.20 * _daySlideDir;
                          return SlideTransition(
                            position: Tween<Offset>(
                              begin: Offset(dx, 0),
                              end: Offset.zero,
                            ).animate(anim),
                            child: FadeTransition(opacity: anim, child: child),
                          );
                        },
                        child: Text(
                          _formatEditorialDate(_currentDate, l10n.isVi),
                          key: ValueKey(_currentDate),
                          style: jotlookNumericStyle(
                            color: tokens.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                    ),
                    StrokeIconButton(
                      icon: LucideIcons.chevronRight,
                      size: 16,
                      padding: const EdgeInsets.all(6),
                      tooltip: l10n.isVi ? 'Ngày sau' : 'Next day',
                      onTap: () => _shiftDay(1),
                    ),
                  ],
                ),
                right: StrokeIconButton(
                  icon: LucideIcons.camera,
                  tooltip: l10n.takePhotoForDay,
                  onTap: () {
                    Navigator.of(context).push(
                      JotlookPageRoute(
                        direction: JotlookSlideDirection.fromBottom,
                        builder: (_) => CameraHomeScreen(
                          targetLocalDate: _currentDate,
                        ),
                      ),
                    );
                  },
                ),
              ),
            Divider(height: 1, thickness: 0.5, color: tokens.hairline),

            // Interactive finger-tracking PageView across calendar days
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                physics: const BouncingScrollPhysics(),
                onPageChanged: (pageIdx) {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _daySlideDir = pageIdx >= _currentPage ? 1 : -1;
                    _currentPage = pageIdx;
                    _currentDate = _dateForPage(pageIdx);
                    _activeTimelineVideoId = null;
                    _timelineVideoMuted = true;
                  });
                },
                itemBuilder: (context, pageIdx) {
                  final pageDate = _dateForPage(pageIdx);
                  final dayMoments = allMoments
                      .where((m) => m.localDate == pageDate)
                      .toList()
                    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
                  // When opened for a specific tapped photo ID, surface that
                  // exact photo at index 0 so the user sees it immediately!
                  if (widget.initialMomentId != null &&
                      pageDate == widget.initialLocalDate) {
                    final focusIdx = dayMoments.indexWhere(
                      (m) => m.id == widget.initialMomentId,
                    );
                    if (focusIdx > 0) {
                      final focused = dayMoments.removeAt(focusIdx);
                      dayMoments.insert(0, focused);
                    }
                  }
                  final coverId = MomentRepository.pickDayCover(dayMoments)?.id;

                  if (dayMoments.isEmpty) {
                    return _BreathingEmptyDayView(
                      localDate: pageDate,
                      tokens: tokens,
                      l10n: l10n,
                      onTakePhoto: () {
                        Navigator.of(context).push(
                          JotlookPageRoute(
                            direction: JotlookSlideDirection.fromBottom,
                            builder: (_) => CameraHomeScreen(
                              targetLocalDate: pageDate,
                            ),
                          ),
                        );
                      },
                    );
                  }

                  return JotlookResponsiveBody(
                    child: ListView.separated(
                      key: ValueKey('list_$pageDate'),
                      physics: const BouncingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      padding: EdgeInsets.fromLTRB(
                        JotlookLayoutInfo.of(context).horizontalPadding,
                        JotlookSpacing.s16,
                        JotlookLayoutInfo.of(context).horizontalPadding,
                        JotlookSpacing.s40,
                      ),
                      itemCount: dayMoments.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 40,
                        thickness: 0.75,
                        color: tokens.hairline,
                      ),
                      itemBuilder: (context, idx) {
                        final m = dayMoments[idx];
                        final journey = journeys
                            .where((j) => j.id == m.journeyId)
                            .firstOrNull;
                        final isCover = m.id == coverId;
                        final firstVideoId = dayMoments
                            .where((x) => !x.isSealed && x.hasVideo)
                            .map((x) => x.id)
                            .firstOrNull;
                        final isActiveVideo = m.hasVideo &&
                            !m.isSealed &&
                            m.id == (_activeTimelineVideoId ?? firstVideoId);

                        return EditorialEntrance(
                          delayMs: (idx * 55).clamp(0, 220),
                          child: _buildMomentEntry(
                            moment: m,
                            dayMoments: dayMoments,
                            momentIndex: idx,
                            journey: journey,
                            journeys: journeys,
                            isCover: isCover,
                            isActiveVideo: isActiveVideo,
                            isPro: settings.isPro,
                            tokens: tokens,
                            l10n: l10n,
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Future<void> _completeUnsealRitual(Moment moment, AppL10n l10n) async {
    var unsealed = moment.copyWith(
      clearUnlockAt: true,
      updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
    );
    final settings = ref.read(settingsControllerProvider);
    final journeys = ref.read(journeysControllerProvider).value ?? const [];
    final activeJ = unsealed.journeyId != null
        ? journeys.where((j) => j.id == unsealed.journeyId).firstOrNull
        : null;
    final syncedUri =
        await DeviceGallerySyncService.instance.syncMomentToDeviceGallery(
      moment: unsealed,
      journey: activeJ,
      saveToDeviceGallery: settings.saveCopyToGallery,
    );
    if (syncedUri != null) {
      unsealed = unsealed.copyWith(deviceGalleryUri: syncedUri);
    }
    await ref.read(momentsControllerProvider.notifier).updateMoment(unsealed);
    unawaited(NotificationService.instance.cancelUnlockNotification(moment.id));
    // Emotional payoff: if this unsealed capsule holds ambient audio from the
    // past, breathe it alive automatically right as the frost clears!
    if (moment.hasAudio) {
      unawaited(
        AudioBiteService.instance.togglePlayback(
          momentId: moment.id,
          relativeAudioPath: moment.audioPath!,
        ),
      );
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l10n.isVi
                ? 'Đã mở niêm phong hộp thời gian.'
                : 'Time Capsule unsealed.',
          ),
        ),
      );
    }
  }

  Future<void> _handleSealedMomentTap(Moment moment, AppL10n l10n) async {
    if (moment.isReadyToUnseal) {
      HapticFeedback.selectionClick();
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(milliseconds: 1600),
            content: Text(
              l10n.isVi
                  ? 'Nhấn giữ lên ảnh để bóc lớp sương niêm phong.'
                  : 'Press and hold the frame to unseal this memory.',
            ),
          ),
        );
      }
      return;
    }

    final dt = moment.unlockDateTime;
    final dateStr = dt != null
        ? '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}'
        : '';
    final openEarly = await showJotlookConfirmSheet(
      context: context,
      title: l10n.isVi ? 'Đang niêm phong cho tương lai' : 'Sealed Time Capsule',
      message: l10n.isVi
          ? 'Khoảnh khắc này sẽ tự mở vào ngày $dateStr. Bạn có chắc muốn phá niêm phong sớm không?'
          : 'This memory is scheduled to open on $dateStr. Break the seal early?',
      cancelLabel: l10n.isVi ? 'Giữ niêm phong' : 'Keep sealed',
      confirmLabel: l10n.isVi ? 'Mở sớm' : 'Open early',
    );
    if (!openEarly || !mounted) return;
    HapticFeedback.mediumImpact();
    TactileSfxService.instance.playWaxCrack();
    await _completeUnsealRitual(moment, l10n);
  }

  Widget _buildMomentEntry({
    required Moment moment,
    required List<Moment> dayMoments,
    required int momentIndex,
    required Journey? journey,
    required List<Journey> journeys,
    required bool isCover,
    required bool isActiveVideo,
    required bool isPro,
    required JotlookThemeTokens tokens,
    required AppL10n l10n,
  }) {
    final blob = moment.effectiveBlobSpec;
    final exactTime = formatTimeHm(moment.createdDateTime);
    final isSealed = moment.isTimeLocked || moment.isReadyToUnseal;
    final profile = ref.read(settingsControllerProvider).personaProfile;
    final milestoneBadge = profile.formatMilestoneForDate(
      parseLocalDate(moment.localDate),
      isVi: l10n.isVi,
    );
    final retinaCacheWidth = (MediaQuery.sizeOf(context).width *
            MediaQuery.devicePixelRatioOf(context))
        .round()
        .clamp(720, 1440);

    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        // Quiet monochrome metadata header with crisp HH:mm timestamp, persona milestone & tag pill
        Row(
          children: [
            Text(
              exactTime,
              style: jotlookNumericStyle(
                color: tokens.textMuted,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (milestoneBadge != null) ...[
              const SizedBox(width: 8),
              JotlookBadge(
                icon: profile.persona.icon,
                label: milestoneBadge,
                tone: JotlookBadgeTone.brand,
              ),
            ],
            if (journey != null) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: tokens.slotEmpty,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TagIconGlyph(
                      iconName: journey.iconName,
                      size: 12.5,
                      color: tokens.textPrimary,
                    ),
                    const SizedBox(width: 4.5),
                    Text(
                      journey.name,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (!isSealed && moment.hasAudio) ...[
              const SizedBox(width: 8),
              JotlookAudioWavePill(
                momentId: moment.id,
                relativeAudioPath: moment.audioPath!,
                isVi: l10n.isVi,
                compact: true,
              ),
            ],
            if (!isSealed && moment.isFavorite) ...[
              const SizedBox(width: 6),
              Icon(
                LucideIcons.heart,
                size: 13,
                color: tokens.brandAccent,
              ),
            ],
            if (!isSealed && moment.mood != null) ...[
              const SizedBox(width: 6),
              Icon(
                moment.mood!.icon,
                size: 13,
                color: tokens.textSecondary,
              ),
            ],
            if (isCover) ...[
              const SizedBox(width: 8),
              Text(
                '· ${l10n.dayCoverBadge}',
                style: TextStyle(color: tokens.textMuted, fontSize: 11.5),
              ),
            ],
            const Spacer(),
            StrokeIconButton(
              icon: LucideIcons.ellipsis,
              size: 18,
              color: tokens.textMuted,
              padding: const EdgeInsets.all(8),
              onTap: () => _openMomentActionsSheet(
                moment: moment,
                journeys: journeys,
                isPro: isPro,
                l10n: l10n,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Exact captured organic lens shape preserved verbatim: tap to open
        // Fullscreen Organic Lightbox (or unseal if Time-Locked)!
        JotlookLiquidTap(
          scaleDown: 0.975,
          wobbleIntensity: 0.032,
          onTap: () {
            if (isSealed) {
              _handleSealedMomentTap(moment, l10n);
              return;
            }
            final unlockedMoments = dayMoments
                .where((m) => !m.isTimeLocked && !m.isReadyToUnseal)
                .toList();
            final targetIdx =
                unlockedMoments.indexWhere((m) => m.id == moment.id);
            _openOrganicLightbox(
              dayMoments: unlockedMoments.isNotEmpty ? unlockedMoments : [moment],
              initialIndex: targetIdx >= 0 ? targetIdx : 0,
              journeys: journeys,
              l10n: l10n,
            );
          },
          onLongPress: isSealed ? null : () => _editMoment(moment, journeys, l10n),
          child: Hero(
            tag: 'moment_hero_${moment.id}',
            child: AspectRatio(
              aspectRatio: 1.0,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: _TimelineOrganicShadowPainter(
                      spec: blob,
                      shadowColor: Colors.black.withValues(
                        alpha: tokens.isDark ? 0.50 : 0.14,
                      ),
                    ),
                  ),
                  ClipPath(
                    clipper: OrganicBlobClipper(blob),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (!isSealed && moment.hasVideo && isActiveVideo)
                          LivingVideoPlayer(
                            relativeVideoPath: moment.videoPath!,
                            coverRelativePath: moment.imagePath,
                            muted: _timelineVideoMuted,
                            looping: true,
                            playing: true,
                          )
                        else
                          RelativeImage(
                            relativePath: moment.imagePath,
                            cacheWidth: retinaCacheWidth,
                          ),
                        if (!isSealed && moment.hasVideo) ...[
                          Positioned(
                            top: 16,
                            left: 16,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.56),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: tokens.brandAccent,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    'LIVE 3s',
                                    style: jotlookNumericStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            right: 16,
                            bottom: 16,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  if (!isActiveVideo) {
                                    _activeTimelineVideoId = moment.id;
                                    _timelineVideoMuted = false;
                                  } else {
                                    _timelineVideoMuted = !_timelineVideoMuted;
                                  }
                                });
                              },
                              child: Container(
                                width: 34,
                                height: 34,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.black.withValues(alpha: 0.60),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.22),
                                    width: 0.7,
                                  ),
                                ),
                                child: Icon(
                                  (!isActiveVideo || _timelineVideoMuted)
                                      ? LucideIcons.volumeX
                                      : LucideIcons.volume2,
                                  size: 15,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (isSealed)
                          JotlookSealedOverlay(
                            unlockDate: moment.unlockDateTime,
                            isVi: l10n.isVi,
                            isReadyToUnseal: moment.isReadyToUnseal,
                            onUnsealCompleted: moment.isReadyToUnseal
                                ? () => _completeUnsealRitual(moment, l10n)
                                : null,
                          ),
                      ],
                    ),
                  ),
                  IgnorePointer(
                    child: CustomPaint(
                      painter: OrganicBlobBorderPainter(
                        spec: blob,
                        color: tokens.hairline.withValues(alpha: 0.75),
                        strokeWidth: 0.9,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Tactile analog cassette player for still photos with 4.5s ambient sound
        if (!isSealed && moment.hasAudio && !moment.hasVideo) ...[
          TactileCassettePlayer(
            momentId: moment.id,
            relativeAudioPath: moment.audioPath!,
            isVi: l10n.isVi,
          ),
          const SizedBox(height: 12),
        ],

        // Effortless 1-tap note editing right under the photo (hidden while sealed)
        if (!isSealed)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _editMoment(moment, journeys, l10n),
            child: Text(
              moment.caption.isNotEmpty
                  ? moment.caption
                  : (l10n.isVi
                      ? 'Chạm để thêm ghi chú...'
                      : 'Tap to add a note...'),
              style: TextStyle(
                color: moment.caption.isNotEmpty
                    ? tokens.textPrimary
                    : tokens.textMuted.withValues(alpha: 0.7),
                fontSize: moment.caption.isNotEmpty ? 15.5 : 13.5,
                height: 1.45,
              ),
            ),
          ),

        // Quiet place line only — NEVER leak coordinates/location on sealed capsules!
        if (!isSealed &&
            !moment.hideLocation &&
            ((moment.locationLabel ?? '').isNotEmpty ||
                moment.hasVisibleCoordinates)) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(LucideIcons.mapPin, size: 12, color: tokens.textMuted),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  (moment.locationLabel ?? '').isNotEmpty
                      ? moment.locationLabel!
                      : '${moment.lat!.toStringAsFixed(4)}, ${moment.lng!.toStringAsFixed(4)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: tokens.textMuted, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ],
      ),
    );
  }
}

class _TimelineOrganicShadowPainter extends CustomPainter {
  const _TimelineOrganicShadowPainter({
    required this.spec,
    required this.shadowColor,
  });

  final OrganicBlobSpec spec;
  final Color shadowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final path = OrganicBlobPathGenerator.buildPath(size, spec)
        .shift(const Offset(0, 8));
    canvas.drawPath(
      path,
      Paint()
        ..color = shadowColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
  }

  @override
  bool shouldRepaint(covariant _TimelineOrganicShadowPainter oldDelegate) =>
      oldDelegate.spec != spec || oldDelegate.shadowColor != shadowColor;
}

/// Calm, breathing organic silhouette empty-day state with 1-tap direct capture.
class _BreathingEmptyDayView extends StatefulWidget {
  const _BreathingEmptyDayView({
    required this.localDate,
    required this.tokens,
    required this.l10n,
    required this.onTakePhoto,
  });

  final String localDate;
  final JotlookThemeTokens tokens;
  final AppL10n l10n;
  final VoidCallback onTakePhoto;

  @override
  State<_BreathingEmptyDayView> createState() => _BreathingEmptyDayViewState();
}

class _BreathingEmptyDayViewState extends State<_BreathingEmptyDayView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breathCtrl;

  @override
  void initState() {
    super.initState();
    _breathCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _breathCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final dt = parseLocalDate(widget.localDate);
    final seed = dt.year * 419 + dt.month * 37 + dt.day * 13;
    final spec = OrganicBlobSpec.random(seed);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            JotlookLiquidTap(
              scaleDown: 0.94,
              wobbleIntensity: 0.04,
              onTap: widget.onTakePhoto,
              child: AnimatedBuilder(
                animation: _breathCtrl,
                builder: (_, child) {
                  final s = 0.982 +
                      0.036 * Curves.easeInOutSine.transform(_breathCtrl.value);
                  return Transform.scale(scale: s, child: child);
                },
                child: SizedBox(
                  width: 156,
                  height: 156,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: const Size(156, 156),
                        painter: _DashedOrganicOutlinePainter(
                          spec: spec,
                          color: tokens.hairline.withValues(alpha: 0.95),
                        ),
                      ),
                      Icon(
                        LucideIcons.camera,
                        size: 24,
                        color: tokens.textMuted.withValues(alpha: 0.8),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              widget.l10n.emptyDayTitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: JotlookSpacing.s20),
            JotlookButton(
              label: widget.l10n.takePhotoForDay,
              icon: LucideIcons.camera,
              variant: JotlookButtonVariant.primary,
              onPressed: widget.onTakePhoto,
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedOrganicOutlinePainter extends CustomPainter {
  const _DashedOrganicOutlinePainter({
    required this.spec,
    required this.color,
  });

  final OrganicBlobSpec spec;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = OrganicBlobPathGenerator.buildPath(size, spec);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;

    for (final metric in path.computeMetrics()) {
      const dashLen = 6.5;
      const gapLen = 5.5;
      var dist = 0.0;
      while (dist < metric.length) {
        final end = math.min(dist + dashLen, metric.length);
        canvas.drawPath(metric.extractPath(dist, end), paint);
        dist += dashLen + gapLen;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedOrganicOutlinePainter oldDelegate) =>
      oldDelegate.spec != spec || oldDelegate.color != color;
}

/// Fullscreen Frosted Organic Photo Lightbox supporting horizontal gallery
/// swiping across all moments in the day, animated focal double-tap zoom,
/// 1-tap chrome hide for pure OLED immersion, and vertical drag-to-dismiss.
class _OrganicPhotoLightbox extends StatefulWidget {
  const _OrganicPhotoLightbox({
    required this.moments,
    required this.initialIndex,
    required this.journeyById,
    required this.l10n,
    required this.onRequestEdit,
    required this.onRequestShare,
  });

  final List<Moment> moments;
  final int initialIndex;
  final Map<String, Journey> journeyById;
  final AppL10n l10n;
  final ValueChanged<Moment> onRequestEdit;
  final ValueChanged<Moment> onRequestShare;

  @override
  State<_OrganicPhotoLightbox> createState() => _OrganicPhotoLightboxState();
}

class _OrganicPhotoLightboxState extends State<_OrganicPhotoLightbox>
    with TickerProviderStateMixin {
  late final PageController _galleryController;
  final TransformationController _transformCtrl = TransformationController();
  late final AnimationController _snapBackCtrl;
  late final AnimationController _zoomAnimCtrl;
  Animation<Matrix4>? _zoomMatrixAnim;
  TapDownDetails? _doubleTapDetails;

  late int _activeIndex;
  Offset _dragOffset = Offset.zero;
  Offset _snapStartOffset = Offset.zero;
  bool _isZoomed = false;
  bool _chromeHidden = false;
  bool _videoMuted = false;

  Moment get _currentMoment => widget.moments[_activeIndex];

  @override
  void initState() {
    super.initState();
    _activeIndex = widget.initialIndex;
    _galleryController = PageController(initialPage: widget.initialIndex);
    _transformCtrl.addListener(_onTransformChanged);
    _snapBackCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    )..addListener(() {
        final t = kEditorialCurve.transform(_snapBackCtrl.value);
        setState(() {
          _dragOffset = Offset.lerp(_snapStartOffset, Offset.zero, t)!;
        });
      });
    _zoomAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    )..addListener(() {
        final anim = _zoomMatrixAnim;
        if (anim != null) {
          _transformCtrl.value = anim.value;
        }
      });
  }

  @override
  void dispose() {
    unawaited(AudioBiteService.instance.stopPlayback());
    _galleryController.dispose();
    _transformCtrl.removeListener(_onTransformChanged);
    _transformCtrl.dispose();
    _snapBackCtrl.dispose();
    _zoomAnimCtrl.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final scale = _transformCtrl.value.getMaxScaleOnAxis();
    final zoomed = scale > 1.04;
    if (zoomed != _isZoomed && mounted) {
      setState(() => _isZoomed = zoomed);
    }
  }

  void _handleDoubleTap(double stageSize) {
    HapticFeedback.selectionClick();
    final Matrix4 target;
    if (_isZoomed) {
      target = Matrix4.identity();
    } else {
      const scale = 2.25;
      final tap = _doubleTapDetails?.localPosition ??
          Offset(stageSize / 2.0, stageSize / 2.0);
      final minShift = -(scale - 1.0) * stageSize;
      final tx = (-tap.dx * (scale - 1.0)).clamp(minShift, 0.0);
      final ty = (-tap.dy * (scale - 1.0)).clamp(minShift, 0.0);
      target = Matrix4.diagonal3Values(scale, scale, 1.0)
        ..setTranslationRaw(tx, ty, 0.0);
    }
    _zoomMatrixAnim = Matrix4Tween(
      begin: _transformCtrl.value.clone(),
      end: target,
    ).animate(
      CurvedAnimation(parent: _zoomAnimCtrl, curve: kEditorialCurve),
    );
    _zoomAnimCtrl.forward(from: 0.0);
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (_isZoomed) return;
    setState(() {
      _dragOffset += details.delta;
    });
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if (_isZoomed) return;
    final vy = details.primaryVelocity ?? 0.0;
    if (_dragOffset.dy.abs() > 95 || vy.abs() > 540) {
      HapticFeedback.lightImpact();
      Navigator.of(context).pop();
      return;
    }
    _snapStartOffset = _dragOffset;
    _snapBackCtrl.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final current = _currentMoment;
    final journey = current.journeyId != null
        ? widget.journeyById[current.journeyId!]
        : null;
    final dragProgress = (_dragOffset.dy.abs() / 220.0).clamp(0.0, 1.0);
    final veilAlpha = (0.88 * (1.0 - dragProgress * 0.65)).clamp(0.15, 0.88);
    final blurSigma = (18.0 * (1.0 - dragProgress * 0.55)).clamp(2.0, 18.0);
    final dragScale = (1.0 - dragProgress * 0.14).clamp(0.84, 1.0);
    final chromeOpacity =
        _chromeHidden ? 0.0 : (1.0 - dragProgress * 2.2).clamp(0.0, 1.0);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Frosted darkroom veil — tap backdrop to close
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).pop(),
            child: ClipRect(
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(
                  sigmaX: blurSigma,
                  sigmaY: blurSigma,
                ),
                child: Container(
                  color: Colors.black.withValues(alpha: veilAlpha),
                ),
              ),
            ),
          ),

          // Swipeable multi-photo gallery stage across all moments in the day
          GestureDetector(
            onVerticalDragUpdate: _isZoomed ? null : _onVerticalDragUpdate,
            onVerticalDragEnd: _isZoomed ? null : _onVerticalDragEnd,
            child: Transform.translate(
              offset: _dragOffset,
              child: Transform.scale(
                scale: dragScale,
                child: PageView.builder(
                  controller: _galleryController,
                  physics: _isZoomed
                      ? const NeverScrollableScrollPhysics()
                      : const BouncingScrollPhysics(),
                  itemCount: widget.moments.length,
                  onPageChanged: (idx) {
                    HapticFeedback.selectionClick();
                    unawaited(AudioBiteService.instance.stopPlayback());
                    _transformCtrl.value = Matrix4.identity();
                    setState(() {
                      _activeIndex = idx;
                      _isZoomed = false;
                    });
                  },
                  itemBuilder: (_, idx) {
                    final item = widget.moments[idx];
                    final blob = item.effectiveBlobSpec;
                    final isCurrent = idx == _activeIndex;
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: LayoutBuilder(
                          builder: (_, constraints) {
                            final stageSize = constraints.maxWidth;
                            final photo = Hero(
                              tag: 'moment_hero_${item.id}',
                              child: AspectRatio(
                                aspectRatio: 1.0,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    CustomPaint(
                                      painter: _TimelineOrganicShadowPainter(
                                        spec: blob,
                                        shadowColor: Colors.black
                                            .withValues(alpha: 0.55),
                                      ),
                                    ),
                                    ClipPath(
                                      clipper: OrganicBlobClipper(blob),
                                      child: (item.hasVideo && isCurrent)
                                          ? LivingVideoPlayer(
                                              relativeVideoPath:
                                                  item.videoPath!,
                                              coverRelativePath: item.imagePath,
                                              muted: _videoMuted,
                                              looping: true,
                                              playing: true,
                                            )
                                          : RelativeImage(
                                              relativePath: item.imagePath,
                                            ),
                                    ),
                                    IgnorePointer(
                                      child: CustomPaint(
                                        painter: OrganicBlobBorderPainter(
                                          spec: blob,
                                          color: Colors.white
                                              .withValues(alpha: 0.22),
                                          strokeWidth: 0.9,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                            if (!isCurrent) return photo;
                            return GestureDetector(
                              onTap: () => setState(
                                () => _chromeHidden = !_chromeHidden,
                              ),
                              onDoubleTapDown: (d) => _doubleTapDetails = d,
                              onDoubleTap: () => _handleDoubleTap(stageSize),
                              child: InteractiveViewer(
                                transformationController: _transformCtrl,
                                minScale: 1.0,
                                maxScale: 3.5,
                                clipBehavior: Clip.none,
                                panEnabled: _isZoomed,
                                child: photo,
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),

          // Quiet top bar (Close + Edit shortcut)
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            right: 12,
            child: IgnorePointer(
              ignoring: chromeOpacity < 0.05,
              child: AnimatedOpacity(
                opacity: chromeOpacity,
                duration: const Duration(milliseconds: 200),
                curve: kEditorialCurve,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    StrokeIconButton(
                      icon: LucideIcons.x,
                      color: Colors.white,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (current.hasVideo) ...[
                          StrokeIconButton(
                            icon: _videoMuted
                                ? LucideIcons.volumeX
                                : LucideIcons.volume2,
                            size: 18,
                            color: Colors.white.withValues(
                              alpha: _videoMuted ? 0.55 : 0.92,
                            ),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _videoMuted = !_videoMuted);
                            },
                          ),
                          const SizedBox(width: 4),
                        ],
                        StrokeIconButton(
                          icon: LucideIcons.share2,
                          size: 18,
                          color: Colors.white.withValues(alpha: 0.85),
                          onTap: () => widget.onRequestShare(current),
                        ),
                        const SizedBox(width: 4),
                        StrokeIconButton(
                          icon: LucideIcons.pencil,
                          size: 18,
                          color: Colors.white.withValues(alpha: 0.85),
                          onTap: () => widget.onRequestEdit(current),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Quiet bottom editorial caption, metadata, sound pill & page dots
          Positioned(
            left: 24,
            right: 24,
            bottom: MediaQuery.of(context).padding.bottom + 24,
            child: IgnorePointer(
              ignoring: _isZoomed || chromeOpacity < 0.05,
              child: AnimatedOpacity(
                opacity: _isZoomed ? 0.0 : chromeOpacity,
                duration: const Duration(milliseconds: 200),
                curve: kEditorialCurve,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (current.hasAudio) ...[
                      JotlookAudioWavePill(
                        momentId: current.id,
                        relativeAudioPath: current.audioPath!,
                        isVi: widget.l10n.isVi,
                        onDarkBackdrop: true,
                      ),
                      const SizedBox(height: 12),
                    ],
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      switchInCurve: kEditorialCurve,
                      child: Column(
                        key: ValueKey('meta_${current.id}'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (current.caption.isNotEmpty) ...[
                            Text(
                              current.caption,
                              textAlign: TextAlign.center,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFFF5F4F0),
                                fontSize: 15,
                                height: 1.4,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (journey != null) ...[
                                TagIconGlyph(
                                  iconName: journey.iconName,
                                  size: 12,
                                  color: Colors.white.withValues(alpha: 0.78),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  journey.name,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.78),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  ' · ',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.45),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                              Flexible(
                                child: Text(
                                  '${current.localDate} · ${formatTimeHm(current.createdDateTime)}'
                                  '${(!current.hideLocation && (current.locationLabel ?? '').isNotEmpty) ? ' · ${current.locationLabel}' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: jotlookNumericStyle(
                                    color: Colors.white.withValues(alpha: 0.68),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (widget.moments.length > 1) ...[
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < widget.moments.length; i++)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              curve: kEditorialCurve,
                              width: i == _activeIndex ? 14 : 4,
                              height: 3.5,
                              margin: const EdgeInsets.symmetric(horizontal: 2.5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(
                                  alpha: i == _activeIndex ? 0.90 : 0.30,
                                ),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
