import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../services/location_service.dart';
import '../../services/memory_echo_service.dart';
import '../../state/app_providers.dart';
import '../calendar/day_timeline_screen.dart';
import '../camera/time_window_screen.dart';

/// V2 Section 07 & T24 — Live Memory Echo ("Tiếng vọng ký ức") & Granular Controls:
/// Displays ranked local echoes across Location (150m), Time, CIELAB Color,
/// Sound, Mood, and Anniversaries with per-kind toggles and unmute controls.
class MemoryEchoScreen extends ConsumerStatefulWidget {
  const MemoryEchoScreen({
    super.key,
    this.currentLat,
    this.currentLng,
    this.locationAccuracyMeters,
  });

  final double? currentLat;
  final double? currentLng;
  final double? locationAccuracyMeters;

  @override
  ConsumerState<MemoryEchoScreen> createState() => _MemoryEchoScreenState();
}

class _MemoryEchoScreenState extends ConsumerState<MemoryEchoScreen> {
  double? _lat;
  double? _lng;
  double? _accuracyMeters;

  @override
  void initState() {
    super.initState();
    _lat = widget.currentLat;
    _lng = widget.currentLng;
    _accuracyMeters = widget.locationAccuracyMeters;
    if (_lat == null || _lng == null) {
      unawaited(_loadCachedLocationSilently());
    }
  }

  Future<void> _loadCachedLocationSilently() async {
    try {
      final fix = await LocationService.instance.getQuickForegroundPosition(
        requestPermission: false,
      );
      if (fix != null && mounted) {
        setState(() {
          _lat = fix.latitude;
          _lng = fix.longitude;
          _accuracyMeters = fix.accuracy;
        });
      }
    } catch (_) {}
  }

  IconData _iconFor(MemoryEchoKind kind) => switch (kind) {
        MemoryEchoKind.location => LucideIcons.mapPin,
        MemoryEchoKind.time => LucideIcons.clock,
        MemoryEchoKind.color => LucideIcons.palette,
        MemoryEchoKind.sound => LucideIcons.audioLines,
        MemoryEchoKind.mood => LucideIcons.heart,
        MemoryEchoKind.anniversary => LucideIcons.sparkles,
      };

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final layout = JotlookLayoutInfo.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final ctrl = ref.read(settingsControllerProvider.notifier);
    final l10n = AppL10n.of(context, settings.language);
    final isVi = l10n.isVi;
    final prefs = settings.echoPreferences;
    final all = ref.watch(momentsControllerProvider).value ?? const [];
    final spaces = ref.watch(spacesControllerProvider).value ?? const [];
    final activeSpace =
        spaces.where((s) => s.id == settings.activeSpaceId).firstOrNull;

    final latestUnlocked = MemoryAccessPolicy.filterVisible(
      all,
      MemoryAccessContext(isAppLocked: false),
    );
    final refColor = latestUnlocked
        .where((m) => m.dominantColor != null)
        .firstOrNull
        ?.dominantColor;
    final refMood = latestUnlocked
        .where((m) => m.moodLevel != null)
        .firstOrNull
        ?.moodLevel;
    final refAudioMoment = latestUnlocked
        .where((m) => m.audioRms != null && m.audioCentroid != null)
        .firstOrNull;

    final echoes = MemoryEchoService.findEchoes(
      candidates: all,
      accessContext: MemoryAccessContext(isAppLocked: false),
      prefs: prefs,
      currentLat: _lat,
      currentLng: _lng,
      locationAccuracyMeters: _accuracyMeters,
      referenceColorArgb: refColor,
      referenceMoodLevel: refMood,
      referenceAudioRms: refAudioMoment?.audioRms,
      referenceAudioCentroid: refAudioMoment?.audioCentroid,
      activeSpace: activeSpace,
      maxResults: 12,
    );

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Column(
          children: [
            JotlookTopBar(
              left: StrokeIconButton(
                icon: LucideIcons.arrowLeft,
                tooltip: isVi ? 'Quay lại' : 'Back',
                onTap: () => Navigator.of(context).pop(),
              ),
              center: Text(
                isVi ? 'Gợi nhớ' : 'Memory Echo',
                style: JotlookTypography.title(tokens.textPrimary)
                    .copyWith(fontSize: 16),
              ),
              right: prefs.mutedMomentIds.isNotEmpty
                  ? StrokeIconButton(
                      icon: LucideIcons.rotateCcw,
                      tooltip: isVi
                          ? 'Hiện lại ${prefs.mutedMomentIds.length} kỷ niệm đã ẩn'
                          : 'Unmute ${prefs.mutedMomentIds.length} muted echoes',
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ctrl.updateEchoPreferences(
                          MemoryEchoPreferences(
                            enabled: prefs.enabled,
                            enableLocation: prefs.enableLocation,
                            enableTime: prefs.enableTime,
                            enableColor: prefs.enableColor,
                            enableSound: prefs.enableSound,
                            enableMood: prefs.enableMood,
                            enableAnniversary: prefs.enableAnniversary,
                            mutedMomentIds: const {},
                            mutedLocalDates: const {},
                            mutedSpaceIds: const {},
                          ),
                        );
                      },
                    )
                  : null,
            ),
            Divider(height: 1, thickness: 0.75, color: tokens.hairline),
            Expanded(
              child: JotlookResponsiveBody(
                child: ListView(
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  padding: EdgeInsets.fromLTRB(
                    layout.horizontalPadding,
                    JotlookSpacing.s16,
                    layout.horizontalPadding,
                    JotlookSpacing.s40,
                  ),
                  children: [
                    JotlookSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  isVi ? 'Bật gợi nhớ' : 'Enable Memory Echo',
                                  style: JotlookTypography.body(
                                    tokens.textPrimary,
                                  ).copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                              JotlookSwitch(
                                value: prefs.enabled,
                                onChanged: (v) => ctrl.updateEchoPreferences(
                                  MemoryEchoPreferences(
                                    enabled: v,
                                    enableLocation: prefs.enableLocation,
                                    enableTime: prefs.enableTime,
                                    enableColor: prefs.enableColor,
                                    enableSound: prefs.enableSound,
                                    enableMood: prefs.enableMood,
                                    enableAnniversary: prefs.enableAnniversary,
                                    mutedMomentIds: prefs.mutedMomentIds,
                                    mutedLocalDates: prefs.mutedLocalDates,
                                    mutedSpaceIds: prefs.mutedSpaceIds,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (prefs.enabled) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final (kind, label) in [
                                  (
                                    MemoryEchoKind.location,
                                    isVi ? 'Địa điểm' : 'Location'
                                  ),
                                  (
                                    MemoryEchoKind.time,
                                    isVi ? 'Khung giờ' : 'Time'
                                  ),
                                  (
                                    MemoryEchoKind.color,
                                    isVi ? 'Màu tương tự' : 'Similar color'
                                  ),
                                  (
                                    MemoryEchoKind.sound,
                                    isVi ? 'Âm thanh' : 'Sound'
                                  ),
                                  (
                                    MemoryEchoKind.mood,
                                    isVi ? 'Cảm xúc' : 'Mood'
                                  ),
                                  (
                                    MemoryEchoKind.anniversary,
                                    isVi ? 'Cột mốc' : 'Anniversary'
                                  ),
                                ])
                                  () {
                                    final on = prefs.isKindEnabled(kind);
                                    return GestureDetector(
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        ctrl.updateEchoPreferences(
                                          MemoryEchoPreferences(
                                            enabled: prefs.enabled,
                                            enableLocation:
                                                kind == MemoryEchoKind.location
                                                    ? !on
                                                    : prefs.enableLocation,
                                            enableTime:
                                                kind == MemoryEchoKind.time
                                                    ? !on
                                                    : prefs.enableTime,
                                            enableColor:
                                                kind == MemoryEchoKind.color
                                                    ? !on
                                                    : prefs.enableColor,
                                            enableSound:
                                                kind == MemoryEchoKind.sound
                                                    ? !on
                                                    : prefs.enableSound,
                                            enableMood:
                                                kind == MemoryEchoKind.mood
                                                    ? !on
                                                    : prefs.enableMood,
                                            enableAnniversary: kind ==
                                                    MemoryEchoKind.anniversary
                                                ? !on
                                                : prefs.enableAnniversary,
                                            mutedMomentIds:
                                                prefs.mutedMomentIds,
                                            mutedLocalDates:
                                                prefs.mutedLocalDates,
                                            mutedSpaceIds: prefs.mutedSpaceIds,
                                          ),
                                        );
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: on
                                              ? tokens.brandAccent
                                                  .withValues(alpha: 0.16)
                                              : tokens.surfaceSecondary,
                                          borderRadius: JotlookRadius.brFull,
                                          border: Border.all(
                                            color: on
                                                ? tokens.brandAccent
                                                : tokens.hairline,
                                            width: 0.8,
                                          ),
                                        ),
                                        child: Text(
                                          label,
                                          style: JotlookTypography.caption(
                                            on
                                                ? tokens.brandAccent
                                                : tokens.textMuted,
                                          ),
                                        ),
                                      ),
                                    );
                                  }(),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: JotlookSpacing.s16),
                    if (!prefs.enabled || echoes.isEmpty)
                      JotlookEmptyState(
                        icon: LucideIcons.sparkles,
                        title: isVi
                            ? 'Hiện chưa có Tiếng vọng nào'
                            : 'No Memory Echoes right now',
                        subtitle: isVi
                            ? 'Khi có kỷ niệm cùng khung giờ, màu sắc, âm thanh, địa điểm hoặc cột mốc 7/30/100/365 ngày, Jotlook sẽ khẽ gợi nhớ tại đây (luôn loại bỏ ảnh khóa & ảnh đã ẩn).'
                            : 'Past memories matching this hour, palette, sound, place, or milestone appear quietly here (never locked or hidden items).',
                      )
                    else
                      for (final echo in echoes)
                        JotlookSurfaceCard(
                          margin: const EdgeInsets.only(
                            bottom: JotlookSpacing.s12,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  SizedBox(
                                    width: 60,
                                    height: 60,
                                    child: ClipPath(
                                      clipper: OrganicBlobClipper(
                                        echo.moment.effectiveMemoryDna
                                            .effectiveBlobSpec,
                                      ),
                                      child: RelativeImage(
                                        relativePath: echo.moment.thumbPath,
                                        cacheWidth: 160,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                              _iconFor(echo.primaryKind),
                                              size: 13,
                                              color: tokens.brandAccent,
                                            ),
                                            const SizedBox(width: 5),
                                            Expanded(
                                              child: Text(
                                                echo.headline(isVi),
                                                style: JotlookTypography.body(
                                                  tokens.textPrimary,
                                                ).copyWith(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${echo.moment.localDate}${echo.moment.caption.isNotEmpty ? " · ${echo.moment.caption}" : ""}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: JotlookTypography.caption(
                                            tokens.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  JotlookButton(
                                    label: isVi ? 'Mở ngày này' : 'Open Day',
                                    size: JotlookButtonSize.sm,
                                    variant: JotlookButtonVariant.secondary,
                                    onPressed: () => Navigator.of(context).push(
                                      JotlookPageRoute(
                                        direction:
                                            JotlookSlideDirection.fromRight,
                                        builder: (_) => DayTimelineScreen(
                                          initialLocalDate:
                                              echo.moment.localDate,
                                        ),
                                      ),
                                    ),
                                  ),
                                  JotlookButton(
                                    label: isVi
                                        ? 'Cánh cửa Thời gian'
                                        : 'Time Window',
                                    size: JotlookButtonSize.sm,
                                    variant: JotlookButtonVariant.secondary,
                                    onPressed: () => Navigator.of(context).push(
                                      JotlookPageRoute(
                                        direction:
                                            JotlookSlideDirection.fromRight,
                                        builder: (_) => TimeWindowScreen(
                                          initialAnchorMoment: echo.moment,
                                        ),
                                      ),
                                    ),
                                  ),
                                  JotlookButton(
                                    label: isVi ? 'Ẩn kỷ niệm' : 'Mute',
                                    icon: LucideIcons.eyeOff,
                                    size: JotlookButtonSize.sm,
                                    variant: JotlookButtonVariant.ghost,
                                    onPressed: () {
                                      final muted = Set<String>.from(
                                        prefs.mutedMomentIds,
                                      )..add(echo.moment.id);
                                      ctrl.updateEchoPreferences(
                                        MemoryEchoPreferences(
                                          enabled: prefs.enabled,
                                          enableLocation: prefs.enableLocation,
                                          enableTime: prefs.enableTime,
                                          enableColor: prefs.enableColor,
                                          enableSound: prefs.enableSound,
                                          enableMood: prefs.enableMood,
                                          enableAnniversary:
                                              prefs.enableAnniversary,
                                          mutedMomentIds: muted,
                                          mutedLocalDates:
                                              prefs.mutedLocalDates,
                                          mutedSpaceIds: prefs.mutedSpaceIds,
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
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
