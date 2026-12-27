import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../core/config/app_config.dart';
import '../core/dna/memory_dna_engine.dart';
import '../core/l10n/app_l10n.dart';
import '../core/theme/jotlook_theme.dart';
import '../core/utils/date_utils.dart';
import '../core/utils/film_looks.dart';
import '../core/utils/jotlook_persona.dart';
import '../data/models/jotlook_space.dart';
import '../data/models/journey.dart';
import '../data/models/moment.dart';
import '../data/repositories/chain_fusion_repository.dart';
import '../data/repositories/journey_repository.dart';
import '../data/repositories/moment_repository.dart';
import '../data/repositories/space_repository.dart';
import '../data/repositories/v5_extras_repository.dart';
import '../services/capture_persistence_service.dart';
import '../services/device_gallery_sync_service.dart';
import '../services/local_intelligence_service.dart';
import '../services/local_metrics_service.dart';
import '../services/location_service.dart';
import '../services/media_storage_service.dart';
import '../services/memory_echo_service.dart';
import '../services/monetization_service.dart';
import '../services/notification_service.dart';
import '../services/performance_profile_service.dart';
import '../services/widget_sync_service.dart';

bool _resolveEffectiveIsDark(AppBrightnessPreference pref) {
  switch (pref) {
    case AppBrightnessPreference.dark:
      return true;
    case AppBrightnessPreference.light:
      return false;
    case AppBrightnessPreference.system:
      return ui.PlatformDispatcher.instance.platformBrightness ==
          Brightness.dark;
  }
}

final databaseProvider = Provider<Database>((ref) {
  throw UnimplementedError('databaseProvider must be overridden in main()');
});

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'sharedPreferencesProvider must be overridden in main()',
  );
});

final momentRepositoryProvider = Provider<MomentRepository>((ref) {
  return MomentRepository(ref.watch(databaseProvider));
});

final journeyRepositoryProvider = Provider<JourneyRepository>((ref) {
  return JourneyRepository(ref.watch(databaseProvider));
});

final spaceRepositoryProvider = Provider<SpaceRepository>((ref) {
  return SpaceRepository(ref.watch(databaseProvider));
});

final chainFusionRepositoryProvider = Provider<ChainFusionRepository>((ref) {
  return ChainFusionRepository(ref.watch(databaseProvider));
});

final v5ExtrasRepositoryProvider = Provider<V5ExtrasRepository>((ref) {
  return V5ExtrasRepository(ref.watch(databaseProvider));
});

final adServiceProvider = Provider<AdService>((ref) => const NoopAdService());

final cloudBackupServiceProvider = Provider<CloudBackupService>(
  (ref) => const GoogleDriveBackupService(),
);

final purchaseServiceProvider = Provider<PurchaseService>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return LocalProPreviewService(
    readLocalPro: () async => prefs.getBool('jotlook_is_pro') ?? false,
    writeLocalPro: (value) async {
      await prefs.setBool('jotlook_is_pro', value);
      ref.read(settingsControllerProvider.notifier).refreshProFlag();
    },
  );
});

enum PhotoQualityPreset {
  standard(1080, 86),
  crisp(1440, 88),
  original(2048, 92);

  const PhotoQualityPreset(this.pixelSize, this.jpegQuality);
  final int pixelSize;
  final int jpegQuality;
}

@immutable
class AppSettingsState {
  const AppSettingsState({
    this.brightness = AppBrightnessPreference.dark,
    this.moodId = MoodThemeId.minimal,
    this.language = AppLanguagePreference.vi,
    this.mirrorFrontCamera = true,
    this.saveCopyToGallery = false,
    this.previewBeforeSave = false,
    this.livePhotoEnabled = true,
    this.reduceMotionOverride = false,
    this.filmLook = JotlookFilmLook.original,
    this.photoQuality = PhotoQualityPreset.standard,
    this.showGridLines = false,
    this.showDailyPrompt = false,
    this.autoGpsTag = false,
    this.dailyReminderEnabled = false,
    this.dailyReminderHour = 21,
    this.dailyReminderMinute = 0,
    this.pinLockEnabled = false,
    this.biometricEnabled = false,
    this.widgetShowPhotos = false,
    this.mapOfflineOnly = false,
    this.enableMemoriesDiscovery = true,
    this.maxFloatingBubbles = 3,
    this.enableGyroscope = true,
    this.enableBubbleDrift = true,
    this.enableHaptics = true,
    this.enableSoundEffects = true,
    this.enableAdvancedReflections = true,
    this.activeSpaceId = JotlookSpace.defaultSpaceId,
    this.viewAllSpaces = false,
    this.performanceTier = PerformanceTierMode.automatic,
    this.ocrIndexEnabled = false,
    this.echoPreferences = const MemoryEchoPreferences(),
    this.isPro = false,
    this.personaProfile = const PersonaProfile(),
  });

  final AppBrightnessPreference brightness;
  final MoodThemeId moodId;
  final AppLanguagePreference language;
  final bool mirrorFrontCamera;

  /// Defaults to `false` (private in-app storage by default, Section 05.5).
  final bool saveCopyToGallery;

  /// V5.0 Quick Capture Auto-Save DEFAULT (`false`). When enabled (`true`),
  /// holds the captured photo in-place so the user can review/caption before saving.
  final bool previewBeforeSave;

  /// V5.1 True 1-Tap Rolling Live Photo (captures ~1.1s pre + ~0.9s post motion
  /// in RAM on a single shutter tap, silent by default, zero waiting).
  final bool livePhotoEnabled;

  /// Explicit in-app Reduce Motion toggle (combined with OS disableAnimations).
  final bool reduceMotionOverride;

  /// V5.1 Selected optical film look applied live & to display JPEG while
  /// keeping `originals/<id>.jpg` 100% raw & uncropped.
  final JotlookFilmLook filmLook;
  final PhotoQualityPreset photoQuality;
  final bool showGridLines;
  final bool showDailyPrompt;

  /// Defaults to `false` until user explicitly opts in (Section 06).
  final bool autoGpsTag;
  final bool dailyReminderEnabled;
  final int dailyReminderHour;
  final int dailyReminderMinute;
  final bool pinLockEnabled;
  final bool biometricEnabled;

  /// Defaults to `false` (privacy-first widgets, Section 12).
  final bool widgetShowPhotos;

  /// Disables external OSM map tile network fetches when toggled ON (Section 11).
  final bool mapOfflineOnly;

  /// Controls On This Day & Memory Roulette visibility (Section 09).
  final bool enableMemoriesDiscovery;

  /// Default 3 floating bubbles, configurable up to 5 (Section 08).
  final int maxFloatingBubbles;

  /// V5.0 Motion & Living Bubble preferences.
  final bool enableGyroscope;
  final bool enableBubbleDrift;
  final bool enableHaptics;
  final bool enableSoundEffects;
  final bool enableAdvancedReflections;

  /// Currently selected Space ID for camera capture & single-Space views.
  final String activeSpaceId;

  /// When true, Hub views merge all Spaces while deduplicating shared memories.
  final bool viewAllSpaces;

  /// V2 Adaptive performance mode (Automatic/Low/Balanced/High/Battery Saver).
  final PerformanceTierMode performanceTier;

  /// Opt-in on-device text index (never indexes sealed/locked memories).
  final bool ocrIndexEnabled;

  /// Granular V2 Memory Echo preferences (per-type toggles + mutes).
  final MemoryEchoPreferences echoPreferences;

  final bool isPro;
  final PersonaProfile personaProfile;

  TimeOfDay get reminderTime =>
      TimeOfDay(hour: dailyReminderHour, minute: dailyReminderMinute);

  AppSettingsState copyWith({
    AppBrightnessPreference? brightness,
    MoodThemeId? moodId,
    AppLanguagePreference? language,
    bool? mirrorFrontCamera,
    bool? saveCopyToGallery,
    bool? previewBeforeSave,
    bool? livePhotoEnabled,
    bool? reduceMotionOverride,
    JotlookFilmLook? filmLook,
    PhotoQualityPreset? photoQuality,
    bool? showGridLines,
    bool? showDailyPrompt,
    bool? autoGpsTag,
    bool? dailyReminderEnabled,
    int? dailyReminderHour,
    int? dailyReminderMinute,
    bool? pinLockEnabled,
    bool? biometricEnabled,
    bool? widgetShowPhotos,
    bool? mapOfflineOnly,
    bool? enableMemoriesDiscovery,
    int? maxFloatingBubbles,
    bool? enableGyroscope,
    bool? enableBubbleDrift,
    bool? enableHaptics,
    bool? enableSoundEffects,
    bool? enableAdvancedReflections,
    String? activeSpaceId,
    bool? viewAllSpaces,
    PerformanceTierMode? performanceTier,
    bool? ocrIndexEnabled,
    MemoryEchoPreferences? echoPreferences,
    bool? isPro,
    PersonaProfile? personaProfile,
  }) {
    return AppSettingsState(
      brightness: brightness ?? this.brightness,
      moodId: moodId ?? this.moodId,
      language: language ?? this.language,
      mirrorFrontCamera: mirrorFrontCamera ?? this.mirrorFrontCamera,
      saveCopyToGallery: saveCopyToGallery ?? this.saveCopyToGallery,
      previewBeforeSave: previewBeforeSave ?? this.previewBeforeSave,
      livePhotoEnabled: livePhotoEnabled ?? this.livePhotoEnabled,
      reduceMotionOverride: reduceMotionOverride ?? this.reduceMotionOverride,
      filmLook: filmLook ?? this.filmLook,
      photoQuality: photoQuality ?? this.photoQuality,
      showGridLines: showGridLines ?? this.showGridLines,
      showDailyPrompt: showDailyPrompt ?? this.showDailyPrompt,
      autoGpsTag: autoGpsTag ?? this.autoGpsTag,
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      dailyReminderHour: dailyReminderHour ?? this.dailyReminderHour,
      dailyReminderMinute: dailyReminderMinute ?? this.dailyReminderMinute,
      pinLockEnabled: pinLockEnabled ?? this.pinLockEnabled,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      widgetShowPhotos: widgetShowPhotos ?? this.widgetShowPhotos,
      mapOfflineOnly: mapOfflineOnly ?? this.mapOfflineOnly,
      enableMemoriesDiscovery:
          enableMemoriesDiscovery ?? this.enableMemoriesDiscovery,
      maxFloatingBubbles: maxFloatingBubbles ?? this.maxFloatingBubbles,
      enableGyroscope: enableGyroscope ?? this.enableGyroscope,
      enableBubbleDrift: enableBubbleDrift ?? this.enableBubbleDrift,
      enableHaptics: enableHaptics ?? this.enableHaptics,
      enableSoundEffects: enableSoundEffects ?? this.enableSoundEffects,
      enableAdvancedReflections:
          enableAdvancedReflections ?? this.enableAdvancedReflections,
      activeSpaceId: activeSpaceId ?? this.activeSpaceId,
      viewAllSpaces: viewAllSpaces ?? this.viewAllSpaces,
      performanceTier: performanceTier ?? this.performanceTier,
      ocrIndexEnabled: ocrIndexEnabled ?? this.ocrIndexEnabled,
      echoPreferences: echoPreferences ?? this.echoPreferences,
      isPro: isPro ?? this.isPro,
      personaProfile: personaProfile ?? this.personaProfile,
    );
  }
}

class SettingsController extends Notifier<AppSettingsState> {
  static const _kBrightness = 'jotlook_brightness';
  static const _kMood = 'jotlook_mood';
  static const _kLanguage = 'jotlook_language';
  static const _kMirrorFront = 'jotlook_mirror_front';
  static const _kSaveCopy = 'jotlook_save_copy';
  static const _kPreviewBeforeSave = 'jotlook_preview_before_save_v5';
  static const _kLivePhotoEnabled = 'jotlook_live_photo_enabled_v51';
  static const _kReduceMotionOverride = 'jotlook_reduce_motion_v5';
  static const _kFilmLook = 'jotlook_film_look_v51';
  static const _kPhotoQuality = 'jotlook_photo_quality';
  static const _kShowGrid = 'jotlook_show_grid';
  static const _kShowDailyPrompt = 'jotlook_show_daily_prompt';
  static const _kAutoGps = 'jotlook_auto_gps';
  static const _kReminderEnabled = 'jotlook_reminder_enabled';
  static const _kReminderHour = 'jotlook_reminder_hour';
  static const _kReminderMin = 'jotlook_reminder_min';
  static const _kPinEnabled = 'jotlook_pin_enabled';
  static const _kBioEnabled = 'jotlook_bio_enabled';
  static const _kWidgetShowPhotos = 'jotlook_widget_show_photos';
  static const _kMapOfflineOnly = 'jotlook_map_offline_only';
  static const _kEnableMemories = 'jotlook_enable_memories_discovery';
  static const _kMaxBubbles = 'jotlook_max_floating_bubbles';
  static const _kEnableGyroscope = 'jotlook_enable_gyroscope_v5';
  static const _kEnableBubbleDrift = 'jotlook_enable_bubble_drift_v5';
  static const _kEnableHaptics = 'jotlook_enable_haptics_v5';
  static const _kEnableSoundEffects = 'jotlook_enable_sound_effects_v5';
  static const _kEnableReflections = 'jotlook_enable_reflections_v5';
  static const _kActiveSpaceId = 'jotlook_active_space_id';
  static const _kViewAllSpaces = 'jotlook_view_all_spaces';
  static const _kPerformanceTier = 'jotlook_performance_tier_v2';
  static const _kOcrIndexEnabled = 'jotlook_ocr_index_enabled_v2';
  static const _kEchoPrefsJson = 'jotlook_memory_echo_prefs_v2';
  static const _kIsPro = 'jotlook_is_pro';
  static const _kPersonaId = 'jotlook_persona_id_v1';
  static const _kPersonaOnboarded = 'jotlook_persona_onboarded_v1';
  static const _kPersonaSubject = 'jotlook_persona_subject_v1';
  static const _kPersonaAnchorDate = 'jotlook_persona_anchor_date_v1';

  @override
  AppSettingsState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final bStr = prefs.getString(_kBrightness);
    final brightness = AppBrightnessPreference.values.firstWhere(
      (e) => e.name == bStr,
      orElse: () => AppBrightnessPreference.dark,
    );
    final moodId = MoodThemeIdX.fromKey(prefs.getString(_kMood));
    final lStr = prefs.getString(_kLanguage);
    final language = AppLanguagePreference.values.firstWhere(
      (e) => e.name == lStr,
      orElse: () => AppLanguagePreference.vi,
    );
    final qStr = prefs.getString(_kPhotoQuality);
    final photoQuality = PhotoQualityPreset.values.firstWhere(
      (e) => e.name == qStr,
      orElse: () => PhotoQualityPreset.standard,
    );
    final personaProfile = PersonaProfile(
      persona: JotlookPersonaX.fromKey(prefs.getString(_kPersonaId)),
      onboarded: prefs.getBool(_kPersonaOnboarded) ?? false,
      subjectName: prefs.getString(_kPersonaSubject) ?? '',
      anchorDateYmd: prefs.getString(_kPersonaAnchorDate),
    );
    return AppSettingsState(
      brightness: brightness,
      moodId: moodId,
      language: language,
      mirrorFrontCamera: prefs.getBool(_kMirrorFront) ?? true,
      saveCopyToGallery: prefs.getBool(_kSaveCopy) ?? false,
      previewBeforeSave: prefs.getBool(_kPreviewBeforeSave) ?? false,
      livePhotoEnabled: prefs.getBool(_kLivePhotoEnabled) ?? true,
      reduceMotionOverride: prefs.getBool(_kReduceMotionOverride) ?? false,
      filmLook: JotlookFilmLookX.fromKey(prefs.getString(_kFilmLook)),
      photoQuality: photoQuality,
      showGridLines: prefs.getBool(_kShowGrid) ?? false,
      showDailyPrompt: prefs.getBool(_kShowDailyPrompt) ?? false,
      autoGpsTag: prefs.getBool(_kAutoGps) ?? false,
      dailyReminderEnabled: prefs.getBool(_kReminderEnabled) ?? false,
      dailyReminderHour: prefs.getInt(_kReminderHour) ?? 21,
      dailyReminderMinute: prefs.getInt(_kReminderMin) ?? 0,
      pinLockEnabled: prefs.getBool(_kPinEnabled) ?? false,
      biometricEnabled: prefs.getBool(_kBioEnabled) ?? false,
      widgetShowPhotos: prefs.getBool(_kWidgetShowPhotos) ?? false,
      mapOfflineOnly: prefs.getBool(_kMapOfflineOnly) ?? false,
      enableMemoriesDiscovery: prefs.getBool(_kEnableMemories) ?? true,
      maxFloatingBubbles: (prefs.getInt(_kMaxBubbles) ?? 3).clamp(1, 5),
      enableGyroscope: prefs.getBool(_kEnableGyroscope) ?? true,
      enableBubbleDrift: prefs.getBool(_kEnableBubbleDrift) ?? true,
      enableHaptics: prefs.getBool(_kEnableHaptics) ?? true,
      enableSoundEffects: prefs.getBool(_kEnableSoundEffects) ?? true,
      enableAdvancedReflections: prefs.getBool(_kEnableReflections) ?? true,
      activeSpaceId:
          prefs.getString(_kActiveSpaceId) ?? JotlookSpace.defaultSpaceId,
      viewAllSpaces: prefs.getBool(_kViewAllSpaces) ?? false,
      performanceTier: PerformanceTierMode.values.firstWhere(
        (e) => e.name == prefs.getString(_kPerformanceTier),
        orElse: () => PerformanceTierMode.automatic,
      ),
      ocrIndexEnabled: prefs.getBool(_kOcrIndexEnabled) ?? false,
      echoPreferences: _decodeEchoPrefs(prefs.getString(_kEchoPrefsJson)),
      isPro: (kReleaseMode && !AppConfig.enableIap)
          ? false
          : (prefs.getBool(_kIsPro) ?? false),
      personaProfile: personaProfile,
    );
  }

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  Future<void> setBrightness(AppBrightnessPreference value) async {
    await _prefs.setString(_kBrightness, value.name);
    state = state.copyWith(brightness: value);
    _syncWidgetsAfterThemeChange();
  }

  Future<void> setMood(MoodThemeId mood) async {
    await _prefs.setString(_kMood, mood.key);
    state = state.copyWith(moodId: mood);
    _syncWidgetsAfterThemeChange();
  }

  Future<void> setLanguage(AppLanguagePreference lang) async {
    await _prefs.setString(_kLanguage, lang.name);
    state = state.copyWith(language: lang);
  }

  Future<void> setMirrorFrontCamera(bool value) async {
    await _prefs.setBool(_kMirrorFront, value);
    state = state.copyWith(mirrorFrontCamera: value);
  }

  Future<void> setSaveCopyToGallery(bool value) async {
    await _prefs.setBool(_kSaveCopy, value);
    state = state.copyWith(saveCopyToGallery: value);
  }

  Future<void> setPreviewBeforeSave(bool value) async {
    await _prefs.setBool(_kPreviewBeforeSave, value);
    state = state.copyWith(previewBeforeSave: value);
  }

  Future<void> setLivePhotoEnabled(bool value) async {
    await _prefs.setBool(_kLivePhotoEnabled, value);
    state = state.copyWith(livePhotoEnabled: value);
  }

  Future<void> setReduceMotionOverride(bool value) async {
    await _prefs.setBool(_kReduceMotionOverride, value);
    state = state.copyWith(reduceMotionOverride: value);
  }

  Future<void> setFilmLook(JotlookFilmLook look) async {
    await _prefs.setString(_kFilmLook, look.key);
    state = state.copyWith(filmLook: look);
  }

  Future<void> setEnableGyroscope(bool value) async {
    await _prefs.setBool(_kEnableGyroscope, value);
    state = state.copyWith(enableGyroscope: value);
  }

  Future<void> setEnableBubbleDrift(bool value) async {
    await _prefs.setBool(_kEnableBubbleDrift, value);
    state = state.copyWith(enableBubbleDrift: value);
  }

  Future<void> setEnableHaptics(bool value) async {
    await _prefs.setBool(_kEnableHaptics, value);
    state = state.copyWith(enableHaptics: value);
  }

  Future<void> setEnableSoundEffects(bool value) async {
    await _prefs.setBool(_kEnableSoundEffects, value);
    state = state.copyWith(enableSoundEffects: value);
  }

  Future<void> setEnableAdvancedReflections(bool value) async {
    await _prefs.setBool(_kEnableReflections, value);
    state = state.copyWith(enableAdvancedReflections: value);
  }

  Future<void> setPhotoQuality(PhotoQualityPreset value) async {
    await _prefs.setString(_kPhotoQuality, value.name);
    state = state.copyWith(photoQuality: value);
  }

  Future<void> setShowGridLines(bool value) async {
    await _prefs.setBool(_kShowGrid, value);
    state = state.copyWith(showGridLines: value);
  }

  Future<void> setShowDailyPrompt(bool value) async {
    await _prefs.setBool(_kShowDailyPrompt, value);
    state = state.copyWith(showDailyPrompt: value);
  }

  Future<void> setAutoGpsTag(bool value) async {
    await _prefs.setBool(_kAutoGps, value);
    state = state.copyWith(autoGpsTag: value);
  }

  Future<void> setWidgetShowPhotos(bool value) async {
    await _prefs.setBool(_kWidgetShowPhotos, value);
    state = state.copyWith(widgetShowPhotos: value);
    _syncWidgetsAfterThemeChange();
  }

  Future<void> setMapOfflineOnly(bool value) async {
    await _prefs.setBool(_kMapOfflineOnly, value);
    state = state.copyWith(mapOfflineOnly: value);
  }

  Future<void> setEnableMemoriesDiscovery(bool value) async {
    await _prefs.setBool(_kEnableMemories, value);
    state = state.copyWith(enableMemoriesDiscovery: value);
  }

  Future<void> setMaxFloatingBubbles(int value) async {
    final clamped = value.clamp(1, 5);
    await _prefs.setInt(_kMaxBubbles, clamped);
    state = state.copyWith(maxFloatingBubbles: clamped);
  }

  Future<void> setActiveSpace(
    JotlookSpace space, {
    bool viewAll = false,
  }) async {
    await _prefs.setString(_kActiveSpaceId, space.id);
    await _prefs.setBool(_kViewAllSpaces, viewAll);
    final profile = space.toPersonaProfile();
    await _prefs.setString(_kPersonaId, profile.persona.name);
    await _prefs.setBool(_kPersonaOnboarded, true);
    await _prefs.setString(_kPersonaSubject, profile.trimmedName);
    if (profile.anchorDateYmd != null && profile.anchorDateYmd!.isNotEmpty) {
      await _prefs.setString(_kPersonaAnchorDate, profile.anchorDateYmd!);
    } else {
      await _prefs.remove(_kPersonaAnchorDate);
    }
    state = state.copyWith(
      activeSpaceId: space.id,
      viewAllSpaces: viewAll,
      personaProfile: profile,
    );
  }

  Future<void> setViewAllSpaces(bool value) async {
    await _prefs.setBool(_kViewAllSpaces, value);
    state = state.copyWith(viewAllSpaces: value);
  }

  Future<void> setPerformanceTier(PerformanceTierMode mode) async {
    await _prefs.setString(_kPerformanceTier, mode.name);
    state = state.copyWith(performanceTier: mode);
  }

  Future<void> setOcrIndexEnabled(bool value) async {
    await _prefs.setBool(_kOcrIndexEnabled, value);
    state = state.copyWith(ocrIndexEnabled: value);
  }

  static MemoryEchoPreferences _decodeEchoPrefs(String? raw) {
    if (raw == null || raw.isEmpty) return const MemoryEchoPreferences();
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return MemoryEchoPreferences(
        enabled: (m['enabled'] as bool?) ?? true,
        enableLocation: (m['location'] as bool?) ?? true,
        enableTime: (m['time'] as bool?) ?? true,
        enableColor: (m['color'] as bool?) ?? true,
        enableSound: (m['sound'] as bool?) ?? true,
        enableMood: (m['mood'] as bool?) ?? true,
        enableAnniversary: (m['anniversary'] as bool?) ?? true,
        mutedMomentIds: ((m['mutedMoments'] as List<dynamic>?) ?? const [])
            .map((e) => e.toString())
            .toSet(),
        mutedLocalDates: ((m['mutedDates'] as List<dynamic>?) ?? const [])
            .map((e) => e.toString())
            .toSet(),
        mutedSpaceIds: ((m['mutedSpaces'] as List<dynamic>?) ?? const [])
            .map((e) => e.toString())
            .toSet(),
      );
    } catch (_) {
      return const MemoryEchoPreferences();
    }
  }

  Future<void> updateEchoPreferences(MemoryEchoPreferences next) async {
    final encoded = jsonEncode({
      'enabled': next.enabled,
      'location': next.enableLocation,
      'time': next.enableTime,
      'color': next.enableColor,
      'sound': next.enableSound,
      'mood': next.enableMood,
      'anniversary': next.enableAnniversary,
      'mutedMoments': next.mutedMomentIds.toList(),
      'mutedDates': next.mutedLocalDates.toList(),
      'mutedSpaces': next.mutedSpaceIds.toList(),
    });
    await _prefs.setString(_kEchoPrefsJson, encoded);
    state = state.copyWith(echoPreferences: next);
  }

  Future<bool> setDailyReminder({
    required bool enabled,
    TimeOfDay? time,
    required bool isVi,
  }) async {
    final targetTime = time ?? state.reminderTime;
    if (enabled) {
      final granted = await NotificationService.instance.requestPermission();
      if (!granted) return false;
      final moments = ref.read(momentsControllerProvider).value ?? const [];
      final onThisDay = findOnThisDayDates(
        moments
            .where((m) => !m.isSealed && !m.hideFromMemories)
            .map((m) => m.localDate)
            .toSet(),
      );
      await NotificationService.instance.scheduleDailyReminder(
        time: targetTime,
        isVi: isVi,
        onThisDayYearsAgo:
            onThisDay.isNotEmpty ? onThisDay.first.yearsAgo : null,
      );
    } else {
      await NotificationService.instance.cancelDailyReminder();
    }
    await _prefs.setBool(_kReminderEnabled, enabled);
    await _prefs.setInt(_kReminderHour, targetTime.hour);
    await _prefs.setInt(_kReminderMin, targetTime.minute);
    state = state.copyWith(
      dailyReminderEnabled: enabled,
      dailyReminderHour: targetTime.hour,
      dailyReminderMinute: targetTime.minute,
    );
    return true;
  }

  Future<void> setPinLockEnabled(bool value) async {
    await _prefs.setBool(_kPinEnabled, value);
    state = state.copyWith(pinLockEnabled: value);
    // Immediately refresh widgets so turning PIN lock ON hides widget photos!
    _syncWidgetsAfterThemeChange();
  }

  Future<void> setBiometricEnabled(bool value) async {
    await _prefs.setBool(_kBioEnabled, value);
    state = state.copyWith(biometricEnabled: value);
  }

  /// Persists the selected Persona Space profile, synchronizes the active
  /// SQLite `JotlookSpace`, and optionally installs its 4 tailored Camera tags
  /// without ever harming existing user moments!
  Future<void> savePersonaProfile(
    PersonaProfile profile, {
    required bool isVi,
    bool applyTailoredTags = true,
  }) async {
    final finalized = profile.copyWith(onboarded: true);
    await _prefs.setString(_kPersonaId, finalized.persona.name);
    await _prefs.setBool(_kPersonaOnboarded, true);
    await _prefs.setString(_kPersonaSubject, finalized.trimmedName);
    if (finalized.anchorDateYmd != null &&
        finalized.anchorDateYmd!.isNotEmpty) {
      await _prefs.setString(_kPersonaAnchorDate, finalized.anchorDateYmd!);
    } else {
      await _prefs.remove(_kPersonaAnchorDate);
    }
    state = state.copyWith(personaProfile: finalized);

    // Sync active SQLite Space record seamlessly
    final spaceRepo = ref.read(spaceRepositoryProvider);
    final existing = await spaceRepo.getById(state.activeSpaceId);
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final syncedSpace = (existing ??
            JotlookSpace(
              id: state.activeSpaceId,
              kind: JotlookSpaceKindX.fromPersona(finalized.persona),
              name: finalized.trimmedName.isNotEmpty
                  ? finalized.trimmedName
                  : finalized.persona.shortBadge(isVi),
              createdAt: now,
              updatedAt: now,
            ))
        .copyWith(
      kind: JotlookSpaceKindX.fromPersona(finalized.persona),
      name: finalized.trimmedName.isNotEmpty
          ? finalized.trimmedName
          : finalized.persona.shortBadge(isVi),
      anchorDateYmd: finalized.anchorDateYmd,
      clearAnchorDate: finalized.anchorDateYmd == null,
      updatedAt: now,
    );
    await ref.read(spacesControllerProvider.notifier).upsert(syncedSpace);

    if (applyTailoredTags) {
      await ref
          .read(journeysControllerProvider.notifier)
          .applyPersonaTags(finalized.persona, isVi: isVi);
    }
  }

  void refreshProFlag() {
    state = state.copyWith(isPro: _prefs.getBool(_kIsPro) ?? false);
  }

  void syncWidgetsForCurrentTheme() => _syncWidgetsAfterThemeChange();

  void _syncWidgetsAfterThemeChange() {
    final moments = ref.read(momentsControllerProvider).value ?? const [];
    final isDark = _resolveEffectiveIsDark(state.brightness);
    final tokens = JotlookThemeTokens.forBrightness(
      isDark: isDark,
      moodId: state.moodId,
    );
    WidgetSyncService.instance.syncWidgets(
      allMoments: moments,
      tokens: tokens,
      isAppLocked: state.pinLockEnabled,
      allowWidgetPhotos: state.widgetShowPhotos,
    );
  }
}

final settingsControllerProvider =
    NotifierProvider<SettingsController, AppSettingsState>(
  SettingsController.new,
);

class SpacesController extends AsyncNotifier<List<JotlookSpace>> {
  @override
  Future<List<JotlookSpace>> build() async {
    return ref.watch(spaceRepositoryProvider).getAll(includeArchived: true);
  }

  Future<void> reload() async {
    state = AsyncData(
      await ref.read(spaceRepositoryProvider).getAll(includeArchived: true),
    );
  }

  Future<void> upsert(JotlookSpace space) async {
    await ref.read(spaceRepositoryProvider).upsertSpace(space);
    await reload();
  }

  Future<void> setArchived(String id, bool archived) async {
    await ref.read(spaceRepositoryProvider).setArchived(id, archived);
    await reload();
  }

  Future<void> deleteSpace(String id) async {
    await ref.read(spaceRepositoryProvider).deleteSpace(id);
    await reload();
  }

  Future<void> reorder(List<JotlookSpace> ordered) async {
    await ref.read(spaceRepositoryProvider).reorderSpaces(ordered);
    await reload();
  }
}

final spacesControllerProvider =
    AsyncNotifierProvider<SpacesController, List<JotlookSpace>>(
  SpacesController.new,
);

class TrashController extends AsyncNotifier<List<Moment>> {
  @override
  Future<List<Moment>> build() async {
    return ref.watch(momentRepositoryProvider).getTrash();
  }

  Future<void> reload() async {
    state = AsyncData(await ref.read(momentRepositoryProvider).getTrash());
  }

  Future<void> restore(String momentId) async {
    await ref.read(momentRepositoryProvider).restoreMomentFromTrash(momentId);
    await reload();
    await ref.read(momentsControllerProvider.notifier).reload();
  }

  Future<void> _deleteUnreferencedMedia(Moment moment) async {
    final repo = ref.read(momentRepositoryProvider);
    Future<String> safeIfUnref(String rel) async {
      if (rel.trim().isEmpty) return '';
      return (await repo.countMediaReferences(rel)) == 0 ? rel : '';
    }

    final img = await safeIfUnref(moment.imagePath);
    final thumb = await safeIfUnref(moment.thumbPath);
    final orig = moment.hasUncroppedOriginal
        ? await safeIfUnref(moment.originalImagePath!)
        : '';
    final audio = moment.hasAudio ? await safeIfUnref(moment.audioPath!) : '';
    final video = moment.hasVideo ? await safeIfUnref(moment.videoPath!) : '';
    await MediaStorageService.instance.deleteMomentMedia(
      relativeImagePath: img,
      relativeThumbPath: thumb,
      relativeOriginalPath: orig.isEmpty ? null : orig,
      relativeAudioPath: audio.isEmpty ? null : audio,
      relativeVideoPath: video.isEmpty ? null : video,
    );
  }

  Future<void> deletePermanently(Moment moment) async {
    await ref.read(momentRepositoryProvider).deleteMoment(moment.id);
    await _deleteUnreferencedMedia(moment);
    unawaited(NotificationService.instance.cancelUnlockNotification(moment.id));
    unawaited(
      DeviceGallerySyncService.instance
          .deleteMomentFromDeviceGallery(moment.deviceGalleryUri),
    );
    await reload();
  }

  Future<int> purgeExpired() async {
    final purged = await ref.read(momentRepositoryProvider).purgeExpiredTrash(
          retention: const Duration(days: AppConfig.defaultTrashRetentionDays),
        );
    for (final m in purged) {
      await _deleteUnreferencedMedia(m);
      unawaited(NotificationService.instance.cancelUnlockNotification(m.id));
      unawaited(
        DeviceGallerySyncService.instance
            .deleteMomentFromDeviceGallery(m.deviceGalleryUri),
      );
    }
    if (purged.isNotEmpty) {
      await reload();
    }
    return purged.length;
  }
}

final trashControllerProvider =
    AsyncNotifierProvider<TrashController, List<Moment>>(
  TrashController.new,
);

class MomentsController extends AsyncNotifier<List<Moment>> {
  static const _kLastWidgetSyncDate = 'jotlook_last_widget_sync_date';
  bool _backfillRunning = false;
  bool _colorBackfillRunning = false;

  String? get _activeScopeSpaceId {
    final settings = ref.read(settingsControllerProvider);
    return settings.viewAllSpaces ? null : settings.activeSpaceId;
  }

  Future<List<Moment>> _fetchScopedMoments() {
    return ref
        .read(momentRepositoryProvider)
        .getAll(spaceId: _activeScopeSpaceId);
  }

  @override
  Future<List<Moment>> build() async {
    final scope = ref.watch(
      settingsControllerProvider.select(
        (s) => (s.activeSpaceId, s.viewAllSpaces),
      ),
    );
    final scopedSpaceId = scope.$2 ? null : scope.$1;
    final moments = await ref
        .watch(momentRepositoryProvider)
        .getAll(spaceId: scopedSpaceId);
    final prefs = ref.read(sharedPreferencesProvider);
    final todayYmd = formatLocalDate(DateTime.now());
    if (prefs.getString(_kLastWidgetSyncDate) != todayYmd) {
      unawaited(prefs.setString(_kLastWidgetSyncDate, todayYmd));
      unawaited(_syncWidgets());
    }
    return moments;
  }

  Future<void> backfillMissingDominantColors() async {
    if (_colorBackfillRunning) return;
    final list = state.value;
    if (list == null || list.isEmpty) return;

    final pending = list.where((m) => m.dominantColor == null).take(24).toList();
    if (pending.isEmpty) return;

    _colorBackfillRunning = true;
    try {
      var changed = false;
      final repo = ref.read(momentRepositoryProvider);
      for (final m in pending) {
        final col = await MediaStorageService.instance
            .extractDominantColorFromRelativePath(m.thumbPath);
        if (col != null) {
          await repo.updateMoment(m.copyWith(dominantColor: col));
          changed = true;
        }
      }
      if (changed) {
        state = AsyncData(await _fetchScopedMoments());
      }
    } catch (_) {
    } finally {
      _colorBackfillRunning = false;
    }
  }

  Future<void> backfillMissingLocationLabels() async {
    if (_backfillRunning) return;
    final list = state.value;
    if (list == null || list.isEmpty) return;

    final pending = list
        .where(
          (m) =>
              m.hasVisibleCoordinates &&
              (m.locationLabel == null || m.locationLabel!.trim().isEmpty),
        )
        .take(6)
        .toList();
    if (pending.isEmpty) return;

    _backfillRunning = true;
    try {
      var changed = false;
      final repo = ref.read(momentRepositoryProvider);
      for (final m in pending) {
        final label = await LocationService.instance
            .reverseGeocodeConcise(m.lat!, m.lng!);
        if (label != null && label.trim().isNotEmpty) {
          await repo.updateMoment(
            m.copyWith(
              locationLabel: label.trim(),
              updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
            ),
          );
          changed = true;
        }
      }
      if (changed) {
        state = AsyncData(await _fetchScopedMoments());
      }
    } catch (_) {
    } finally {
      _backfillRunning = false;
    }
  }

  Future<void> reload() async {
    state = const AsyncLoading();
    state = AsyncData(await _fetchScopedMoments());
  }

  /// Called by [CapturePersistenceService] right after a capture/import has
  /// been durably committed to private SQLite + media storage.
  Future<void> onCommittedMoment(
    Moment committed, {
    String? targetSpaceId,
    bool isImport = false,
  }) async {
    final settings = ref.read(settingsControllerProvider);
    unawaited(
      LocalMetricsService.instance.recordSaveEvent(
        isImport: isImport,
        success: true,
        prefsOverride: ref.read(sharedPreferencesProvider),
      ),
    );
    final budget = PerformanceProfileService.resolve(
      mode: settings.performanceTier,
    );
    if (budget.allowBackgroundAnalysis && !committed.isSealed) {
      unawaited(_analyzeMomentInBackground(committed));
    }
    final updated = await _fetchScopedMoments();
    state = AsyncData(updated);
    await _syncWidgets();
  }

  Future<void> addMoment(
    Moment moment, {
    String? targetSpaceId,
    String? targetChainId,
    bool isImport = false,
  }) async {
    final settings = ref.read(settingsControllerProvider);
    final spaceId = targetSpaceId ?? settings.activeSpaceId;

    // Persist deterministic V2 Memory DNA anchored to frozen viewfinder silhouette
    final enriched = moment.dnaJson != null
        ? moment
        : moment.copyWith(
            dnaJson: moment.effectiveMemoryDna.toJsonString(),
          );

    await ref.read(momentRepositoryProvider).insertMoment(
          enriched,
          spaceId: spaceId,
        );
    if (targetChainId != null && targetChainId.isNotEmpty) {
      await ref.read(chainFusionRepositoryProvider).addMomentToChain(
            chainId: targetChainId,
            momentId: enriched.id,
          );
    }
    unawaited(
      LocalMetricsService.instance.recordSaveEvent(
        isImport: isImport,
        success: true,
        prefsOverride: ref.read(sharedPreferencesProvider),
      ),
    );
    final budget = PerformanceProfileService.resolve(
      mode: settings.performanceTier,
    );
    if (budget.allowBackgroundAnalysis && !enriched.isSealed) {
      unawaited(_analyzeMomentInBackground(enriched));
    }
    final updated = await _fetchScopedMoments();
    state = AsyncData(updated);
    await _syncWidgets();

    if (settings.dailyReminderEnabled &&
        moment.localDate == formatLocalDate(DateTime.now())) {
      final allMoments = await ref.read(momentRepositoryProvider).getAll();
      final onThisDay = findOnThisDayDates(
        allMoments
            .where((m) => !m.isSealed && !m.hideFromMemories)
            .map((m) => m.localDate)
            .toSet(),
      );
      unawaited(
        NotificationService.instance.scheduleDailyReminder(
          time: settings.reminderTime,
          isVi: settings.language != AppLanguagePreference.en,
          onThisDayYearsAgo:
              onThisDay.isNotEmpty ? onThisDay.first.yearsAgo : null,
          skipToday: true,
        ),
      );
    }
  }

  Future<void> updateMoment(Moment moment) async {
    await ref.read(momentRepositoryProvider).updateMoment(moment);
    final updated = await _fetchScopedMoments();
    state = AsyncData(updated);
    await _syncWidgets();

    final settings = ref.read(settingsControllerProvider);
    final journeys = ref.read(journeysControllerProvider).value ?? const [];
    final journey = moment.journeyId != null
        ? journeys.where((j) => j.id == moment.journeyId).firstOrNull
        : null;
    final uri = await DeviceGallerySyncService.instance.syncMomentToDeviceGallery(
      moment: moment,
      journey: journey,
      saveToDeviceGallery: settings.saveCopyToGallery,
    );
    if (uri != null && uri != moment.deviceGalleryUri) {
      await ref
          .read(momentRepositoryProvider)
          .updateMoment(moment.copyWith(deviceGalleryUri: uri));
    }
  }

  /// Moves a moment to 30-day Trash (default safe behavior, Section 04) or
  /// hard-deletes immediately when [permanent] is true.
  Future<void> deleteMoment(
    Moment moment, {
    bool deleteFiles = true,
    bool permanent = false,
  }) async {
    // Prevent any in-flight background capture or Live clip task from resurrecting this photo!
    CapturePersistenceService.instance.markDeleted(moment.id);
    if (!permanent && deleteFiles) {
      // Safe 30-day Trash soft-delete preserves assets & links for lossless restore!
      await ref.read(momentRepositoryProvider).softDeleteMoment(moment.id);
      unawaited(ref.read(trashControllerProvider.notifier).reload());
    } else if (!permanent && !deleteFiles) {
      await ref.read(momentRepositoryProvider).softDeleteMoment(moment.id);
      unawaited(ref.read(trashControllerProvider.notifier).reload());
    } else {
      final repo = ref.read(momentRepositoryProvider);
      await repo.deleteMoment(moment.id);
      if (deleteFiles) {
        final img = (await repo.countMediaReferences(moment.imagePath)) == 0
            ? moment.imagePath
            : '';
        final thumb = (await repo.countMediaReferences(moment.thumbPath)) == 0
            ? moment.thumbPath
            : '';
        final orig = moment.hasUncroppedOriginal &&
                (await repo.countMediaReferences(moment.originalImagePath!)) ==
                    0
            ? moment.originalImagePath
            : null;
        final audio = moment.hasAudio &&
                (await repo.countMediaReferences(moment.audioPath!)) == 0
            ? moment.audioPath
            : null;
        final video = moment.hasVideo &&
                (await repo.countMediaReferences(moment.videoPath!)) == 0
            ? moment.videoPath
            : null;
        await MediaStorageService.instance.deleteMomentMedia(
          relativeImagePath: img,
          relativeThumbPath: thumb,
          relativeOriginalPath: orig,
          relativeAudioPath: audio,
          relativeVideoPath: video,
        );
        unawaited(
          NotificationService.instance.cancelUnlockNotification(moment.id),
        );
        unawaited(
          DeviceGallerySyncService.instance
              .deleteMomentFromDeviceGallery(moment.deviceGalleryUri),
        );
      }
    }
    final updated = await _fetchScopedMoments();
    state = AsyncData(updated);
    await _syncWidgets();
  }

  Future<void> restoreFromTrash(String momentId) async {
    await ref.read(momentRepositoryProvider).restoreMomentFromTrash(momentId);
    final updated = await _fetchScopedMoments();
    state = AsyncData(updated);
    unawaited(ref.read(trashControllerProvider.notifier).reload());
    await _syncWidgets();
  }

  Future<void> _analyzeMomentInBackground(Moment moment) async {
    try {
      final docs = await MediaStorageService.instance.getDocsDir();
      final fullPath = p.joinAll([docs.path, ...moment.imagePath.split('/')]);
      final analysis = await LocalIntelligenceService.analyzeFile(fullPath);
      if (analysis == null) return;

      final dna = MemoryDnaEngine.generate(
        stableMemoryId: moment.id,
        captureTimestampUtcMs: moment.createdAt,
        dominantColor: moment.dominantColor,
        brightness: analysis.brightness,
        contrast: analysis.contrastScore,
        saturation: analysis.saturation,
        audioRms: moment.audioRms,
        audioSpectralCentroid: moment.audioCentroid,
        motionIntensity: moment.hasVideo ? 0.55 : 0.0,
        userMoodLevel: moment.moodLevel,
        focalX: moment.focalX,
        focalY: moment.focalY,
        frozenBaseBlob: moment.effectiveBlobSpec,
      );

      final updated = moment.copyWith(
        dnaJson: dna.toJsonString(),
        blurScore: analysis.blurVariance,
        perceptualHash: analysis.perceptualHash64,
        updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
      );
      await ref.read(momentRepositoryProvider).updateMoment(updated);
      final latest = await _fetchScopedMoments();
      state = AsyncData(latest);
    } catch (_) {}
  }

  /// Clears all locally computed analysis indexes (`blur_score`, `perceptual_hash`,
  /// `ocr_text`) while leaving photos, captions, and DNA silhouettes intact!
  Future<void> clearLocalAnalysisMetadata() async {
    final db = ref.read(databaseProvider);
    await db.update('moments', {
      'blur_score': null,
      'perceptual_hash': null,
      'ocr_text': null,
    });
    final latest = await _fetchScopedMoments();
    state = AsyncData(latest);
  }

  Future<void> setDayCover({
    required String localDate,
    required String momentId,
  }) async {
    await ref.read(momentRepositoryProvider).setDayCover(
          localDate: localDate,
          momentId: momentId,
        );
    final updated = await _fetchScopedMoments();
    state = AsyncData(updated);
    await _syncWidgets();
  }

  Future<void> _syncWidgets() async {
    final settings = ref.read(settingsControllerProvider);
    final allGlobal = await ref.read(momentRepositoryProvider).getAll();
    final isDark = _resolveEffectiveIsDark(settings.brightness);
    final tokens = JotlookThemeTokens.forBrightness(
      isDark: isDark,
      moodId: settings.moodId,
    );
    unawaited(
      ref.read(sharedPreferencesProvider).setString(
            _kLastWidgetSyncDate,
            formatLocalDate(DateTime.now()),
          ),
    );
    await WidgetSyncService.instance.syncWidgets(
      allMoments: allGlobal,
      tokens: tokens,
      isAppLocked: settings.pinLockEnabled,
      allowWidgetPhotos: settings.widgetShowPhotos,
      isVi: settings.language != AppLanguagePreference.en,
    );
  }
}

final momentsControllerProvider =
    AsyncNotifierProvider<MomentsController, List<Moment>>(
  MomentsController.new,
);

class JourneysController extends AsyncNotifier<List<Journey>> {
  @override
  Future<List<Journey>> build() async {
    return ref.watch(journeyRepositoryProvider).getAll();
  }

  Future<void> reload() async {
    state = AsyncData(await ref.read(journeyRepositoryProvider).getAll());
  }

  Future<void> upsert(Journey journey) async {
    await ref.read(journeyRepositoryProvider).upsertJourney(journey);
    state = AsyncData(await ref.read(journeyRepositoryProvider).getAll());
  }

  Future<void> delete(String id) async {
    await ref.read(journeyRepositoryProvider).deleteJourney(id);
    state = AsyncData(await ref.read(journeyRepositoryProvider).getAll());
    await ref.read(momentsControllerProvider.notifier).reload();
  }

  Future<void> reorder(int oldIndex, int newIndex) async {
    final current = List<Journey>.from(state.value ?? const []);
    if (oldIndex < 0 || oldIndex >= current.length) return;
    final target = newIndex.clamp(0, current.length - 1);
    final item = current.removeAt(oldIndex);
    current.insert(target, item);
    final updated = [
      for (var i = 0; i < current.length; i++) current[i].copyWith(sortOrder: i),
    ];
    state = AsyncData(updated);
    await ref.read(journeyRepositoryProvider).reorderJourneys(updated);
  }

  Future<void> applyPersonaTags(
    JotlookPersona persona, {
    required bool isVi,
  }) async {
    final journeyRepo = ref.read(journeyRepositoryProvider);
    final momentRepo = ref.read(momentRepositoryProvider);
    final existingJourneys = await journeyRepo.getAll();
    final allMoments = await momentRepo.getAll(includeDeleted: true);
    final usedJourneyIds =
        allMoments.map((m) => m.journeyId).whereType<String>().toSet();

    final targetSeeds = persona.tagSeeds;
    final targetIds = targetSeeds.map((s) => s.id).toSet();

    final preserved = <Journey>[];
    for (final j in existingJourneys) {
      if (targetIds.contains(j.id)) continue;
      final isUnusedSeed = JotlookPersonaX.allKnownSeedIds.contains(j.id) &&
          !usedJourneyIds.contains(j.id);
      if (isUnusedSeed) {
        await journeyRepo.deleteJourney(j.id);
      } else {
        preserved.add(j);
      }
    }

    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final hexColor =
        '#${(persona.accentColor.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
    final newPersonaJourneys = <Journey>[
      for (final seed in targetSeeds)
        Journey(
          id: seed.id,
          name: seed.label(isVi),
          iconName: seed.iconName,
          colorHex: hexColor,
          sortOrder: seed.sortOrder,
          createdAt: nowMs,
        ),
    ];
    for (final j in newPersonaJourneys) {
      await journeyRepo.upsertJourney(j);
    }

    final combined = <Journey>[
      ...newPersonaJourneys,
      for (var i = 0; i < preserved.length; i++)
        preserved[i].copyWith(sortOrder: newPersonaJourneys.length + i),
    ];
    await journeyRepo.reorderJourneys(combined);
    state = AsyncData(await journeyRepo.getAll());
  }
}

final journeysControllerProvider =
    AsyncNotifierProvider<JourneysController, List<Journey>>(
  JourneysController.new,
);
