import 'dart:async';

import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/config/app_config.dart';
import 'core/design_system/jotlook_tokens.dart';
import 'core/l10n/app_l10n.dart';
import 'core/security/memory_access_policy.dart';
import 'core/theme/jotlook_theme.dart';
import 'core/widgets/jotlook_transitions.dart';
import 'data/db/jotlook_database.dart';
import 'features/calendar/memory_detail_screen.dart';
import 'features/calendar/day_timeline_screen.dart';
import 'features/capsule/capsule_studio_screen.dart';
import 'features/recap/time_capsule_vault_screen.dart';
import 'features/security/pin_lock_screen.dart';
import 'features/shell/jotlook_root_shell.dart';
import 'services/audio_bite_service.dart';
import 'services/capture_persistence_service.dart';
import 'services/local_metrics_service.dart';
import 'services/media_storage_service.dart';
import 'services/notification_service.dart';
import 'services/security_service.dart';
import 'state/app_providers.dart';
import 'state/root_nav_provider.dart';

const MethodChannel _launchChannel = MethodChannel('com.phd.jotlook/launch');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Keep portrait orientation for phones while allowing tablets/foldables
  // (shortestSide >= 600dp) to rotate freely (V2 Section 12 & Play Large Screen).
  final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
  final shortestLogical = view == null
      ? 400.0
      : (view.physicalSize.shortestSide / view.devicePixelRatio);
  if (shortestLogical < 600.0) {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  }
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  // Keep high-DPI organic thumbnails warm in RAM for silky 120fps scrolling.
  PaintingBinding.instance.imageCache
    ..maximumSize = 1500
    ..maximumSizeBytes = 180 << 20;

  await MediaStorageService.instance.ensureDirectories();
  final db = await JotlookDatabase.open();
  final prefs = await SharedPreferences.getInstance();

  String? initialWidgetUri;
  try {
    final uri = await HomeWidget.initiallyLaunchedFromHomeWidget();
    initialWidgetUri = uri?.toString();
  } catch (_) {}
  if (initialWidgetUri == null || initialWidgetUri.isEmpty) {
    try {
      initialWidgetUri =
          await _launchChannel.invokeMethod<String>('getInitialDeepLink');
    } catch (_) {}
  }

  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: JotlookApp(initialWidgetUri: initialWidgetUri),
    ),
  );

  // Defer timezone DB decompression, stale cache pruning & 30-day trash cleanup past first frame.
  unawaited(NotificationService.instance.initialize());
  unawaited(MediaStorageService.instance.cleanupStaleTempFiles());
  unawaited(LocalMetricsService.instance.recordFirstOpen(prefsOverride: prefs));
}

class JotlookApp extends ConsumerStatefulWidget {
  const JotlookApp({super.key, this.initialWidgetUri});

  final String? initialWidgetUri;

  @override
  ConsumerState<JotlookApp> createState() => _JotlookAppState();
}

class _JotlookAppState extends ConsumerState<JotlookApp>
    with WidgetsBindingObserver {
  static const Duration _kAutoLockGracePeriod = Duration(seconds: 30);

  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<Uri?>? _widgetClickSub;
  StreamSubscription<String>? _capsuleNotifSub;
  bool _unlocked = false;
  bool _hasUnlockedOnce = false;
  bool? _lastSecureFlag;
  String? _pendingCapsuleDate;
  String? _pendingDeepLinkUri;
  bool _initialDeepLinkConsumed = false;
  DateTime? _backgroundedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final pinEnabled = ref.read(settingsControllerProvider).pinLockEnabled;
    _unlocked = !pinEnabled;
    _hasUnlockedOnce = _unlocked;
    _lastSecureFlag = pinEnabled;
    unawaited(SecurityService.instance.setSecureScreen(pinEnabled));

    // Handle Home Screen Widget taps even while the app is warm in background!
    _widgetClickSub = HomeWidget.widgetClicked.listen((uri) {
      final str = uri?.toString() ?? '';
      if (str.isEmpty) return;
      if (!_unlocked) {
        _pendingDeepLinkUri = str;
        return;
      }
      _handleExternalDeepLink(str);
    });

    // Handle Android & iOS Deep Link / App Shortcut taps while warm in background!
    _launchChannel.setMethodCallHandler((call) async {
      if (call.method == 'onDeepLink') {
        final uri = call.arguments as String?;
        if (uri != null && uri.isNotEmpty) {
          if (!_unlocked) {
            _pendingDeepLinkUri = uri;
            return;
          }
          _handleExternalDeepLink(uri);
        }
      }
    });

    // Deep-link Time Capsule unlock notifications directly to that day's timeline!
    _capsuleNotifSub = NotificationService.instance.onCapsuleNotificationTapped
        .listen(_handleCapsuleDeepLink);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      unawaited(ref.read(trashControllerProvider.notifier).purgeExpired());
      // Recover/prune any stale interrupted capture journal entries cleanly.
      unawaited(_cleanupInterruptedPendingWrites());
      final initialDate =
          await NotificationService.instance.getInitialCapsuleDateFromLaunch();
      if (initialDate != null && mounted) {
        _handleCapsuleDeepLink(initialDate);
      }
      final initUri = widget.initialWidgetUri;
      if (initUri != null &&
          initUri.isNotEmpty &&
          !_initialDeepLinkConsumed) {
        _initialDeepLinkConsumed = true;
        if (!_unlocked) {
          _pendingDeepLinkUri = initUri;
        } else {
          unawaited(_handleExternalDeepLink(initUri));
        }
      }
    });
  }

  Future<void> _cleanupInterruptedPendingWrites() async {
    try {
      final repo = ref.read(momentRepositoryProvider);
      final chainRepo = ref.read(chainFusionRepositoryProvider);
      final summary =
          await CapturePersistenceService.instance.recoverPendingWrites(
        momentRepo: repo,
        chainRepo: chainRepo,
      );
      if (summary.recoveredCount > 0 && mounted) {
        await ref.read(momentsControllerProvider.notifier).reload();
      }
    } catch (_) {}
  }

  Future<void> _handleExternalDeepLink(String uri) async {
    if (!_unlocked) {
      _pendingDeepLinkUri = uri;
      return;
    }
    final nav = _navigatorKey.currentState;
    if (nav == null) return;
    if (uri.toLowerCase().endsWith('.jotlook')) {
      final parsedFile = Uri.tryParse(uri);
      final localPath =
          parsedFile?.scheme == 'file' ? parsedFile!.toFilePath() : uri;
      nav.popUntil((route) => route.isFirst);
      nav.push(
        JotlookPageRoute(
          direction: JotlookSlideDirection.fromRight,
          builder: (_) => CapsuleStudioScreen(initialImportPath: localPath),
        ),
      );
      return;
    }
    final parsed = Uri.tryParse(uri);
    final momentId = parsed?.queryParameters['moment'];
    if (momentId != null && momentId.isNotEmpty) {
      final target = await ref.read(momentRepositoryProvider).getById(momentId);
      if (!mounted) return;
      final activeNav = _navigatorKey.currentState;
      if (activeNav == null) return;
      final decision = MemoryAccessPolicy.evaluateDeepLink(
        ctx: MemoryAccessContext(isAppLocked: !_unlocked),
        targetMoment: target,
      );
      switch (decision) {
        case DeepLinkDecision.requireUnlock:
          _pendingDeepLinkUri = uri;
          return;
        case DeepLinkDecision.denyMissingOrDeleted:
          return;
        case DeepLinkDecision.allowSealedEnvelope:
          activeNav.popUntil((route) => route.isFirst);
          activeNav.push(
            JotlookPageRoute(
              direction: JotlookSlideDirection.fromRight,
              builder: (_) => const TimeCapsuleVaultScreen(),
            ),
          );
          return;
        case DeepLinkDecision.allowOpen:
          ref.read(rootNavControllerProvider.notifier).openMemories();
          activeNav.popUntil((route) => route.isFirst);
          activeNav.push(
            JotlookPageRoute(
              direction: JotlookSlideDirection.fromRight,
              builder: (_) => MemoryDetailScreen(momentId: target!.id),
            ),
          );
          return;
      }
    }
    if (uri.contains('recap')) {
      nav.popUntil((route) => route.isFirst);
      ref.read(rootNavControllerProvider.notifier).requestOpenRecap();
    } else if (uri.contains('calendar')) {
      nav.popUntil((route) => route.isFirst);
      ref
          .read(rootNavControllerProvider.notifier)
          .openMemories(viewMode: MemoriesViewMode.calendar);
    } else if (uri.contains('camera')) {
      nav.popUntil((route) => route.isFirst);
      ref.read(rootNavControllerProvider.notifier).openCamera();
    }
  }

  void _handleCapsuleDeepLink(String localDate) {
    if (!_unlocked) {
      _pendingCapsuleDate = localDate;
      return;
    }
    _navigateToCapsuleDay(localDate);
  }

  void _navigateToCapsuleDay(String localDate) {
    final nav = _navigatorKey.currentState;
    if (nav == null) {
      _pendingCapsuleDate = localDate;
      return;
    }
    _pendingCapsuleDate = null;
    nav.popUntil((route) => route.isFirst);
    nav.push(
      JotlookPageRoute(
        direction: JotlookSlideDirection.fromRight,
        builder: (_) => DayTimelineScreen(initialLocalDate: localDate),
      ),
    );
  }

  @override
  void dispose() {
    _launchChannel.setMethodCallHandler(null);
    _widgetClickSub?.cancel();
    _capsuleNotifSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    super.didChangePlatformBrightness();
    final settings = ref.read(settingsControllerProvider);
    if (settings.brightness == AppBrightnessPreference.system) {
      ref
          .read(settingsControllerProvider.notifier)
          .syncWidgetsForCurrentTheme();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // ALWAYS stop ambient audio playback, active mic recording, and LIVE video
    // when backgrounded or inactive — regardless of whether PIN Lock is enabled!
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      appPrivacySuspendedNotifier.value = true;
      unawaited(AudioBiteService.instance.stopPlayback());
      if (AudioBiteService.instance.isRecording.value) {
        unawaited(AudioBiteService.instance.stopRecording());
      }
    }

    final pinEnabled = ref.read(settingsControllerProvider).pinLockEnabled;
    if (!pinEnabled) {
      _backgroundedAt = null;
      if (state == AppLifecycleState.resumed) {
        appPrivacySuspendedNotifier.value = false;
      }
      return;
    }

    if (state == AppLifecycleState.paused) {
      _backgroundedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final pausedAt = _backgroundedAt;
      _backgroundedAt = null;
      if (pausedAt != null &&
          _unlocked &&
          DateTime.now().difference(pausedAt) >= _kAutoLockGracePeriod) {
        unawaited(AudioBiteService.instance.stopPlayback());
        appPrivacySuspendedNotifier.value = true;
        setState(() => _unlocked = false);
      } else {
        appPrivacySuspendedNotifier.value = !_unlocked;
      }
    }
  }

  void _onPinUnlocked(String _) {
    appPrivacySuspendedNotifier.value = false;
    setState(() {
      _unlocked = true;
      _hasUnlockedOnce = true;
    });
    final pendingDate = _pendingCapsuleDate;
    final pendingUri = _pendingDeepLinkUri;
    _pendingDeepLinkUri = null;
    if (pendingDate != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _unlocked) {
          _navigateToCapsuleDay(pendingDate);
        }
      });
    } else if (pendingUri != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _unlocked) {
          unawaited(_handleExternalDeepLink(pendingUri));
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    JotlookMotion.appReduceMotion = settings.reduceMotionOverride;
    if (_lastSecureFlag != settings.pinLockEnabled) {
      _lastSecureFlag = settings.pinLockEnabled;
      unawaited(SecurityService.instance.setSecureScreen(settings.pinLockEnabled));
    }
    if (settings.pinLockEnabled && !_unlocked) {
      appPrivacySuspendedNotifier.value = true;
    }
    final themeMode = switch (settings.brightness) {
      AppBrightnessPreference.dark => ThemeMode.dark,
      AppBrightnessPreference.light => ThemeMode.light,
      AppBrightnessPreference.system => ThemeMode.system,
    };
    final explicitLocale = switch (settings.language) {
      AppLanguagePreference.vi => const Locale('vi'),
      AppLanguagePreference.en => const Locale('en'),
      AppLanguagePreference.system => null,
    };

    final initialUri = widget.initialWidgetUri ?? '';
    final JotlookRootPage? coldInitialPage = (initialUri.contains('calendar') ||
            initialUri.contains('moment=') ||
            initialUri.contains('recap'))
        ? JotlookRootPage.memories
        : (initialUri.contains('camera') ? JotlookRootPage.camera : null);
    final MemoriesViewMode? coldInitialMemoriesMode =
        initialUri.contains('calendar') ? MemoriesViewMode.calendar : null;

    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      locale: explicitLocale,
      supportedLocales: const [Locale('en'), Locale('vi')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      themeMode: themeMode,
      themeAnimationDuration: JotlookMotion.page,
      themeAnimationCurve: kEditorialCurve,
      theme: buildJotlookTheme(isDark: false, moodId: settings.moodId),
      darkTheme: buildJotlookTheme(isDark: true, moodId: settings.moodId),
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final showReLockOverlay =
            settings.pinLockEnabled && _hasUnlockedOnce && !_unlocked;
        final baseMq = MediaQuery.of(context);
        final clampedMq = baseMq.copyWith(
          disableAnimations:
              baseMq.disableAnimations || settings.reduceMotionOverride,
          textScaler: MediaQuery.textScalerOf(context).clamp(
            minScaleFactor: 0.90,
            maxScaleFactor: 2.00,
          ),
        );
        return MediaQuery(
          data: clampedMq,
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: jotlookSystemOverlayStyle(isDark),
            child: Stack(
              fit: StackFit.expand,
              children: [
                child ?? const SizedBox.shrink(),
                if (showReLockOverlay)
                  Builder(
                    builder: (ctx) {
                      final l10n = AppL10n.of(ctx, settings.language);
                      return PinLockScreen(
                        isSetup: false,
                        biometricEnabled: settings.biometricEnabled,
                        isVi: l10n.isVi,
                        onSuccess: _onPinUnlocked,
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
      home: !_hasUnlockedOnce
          ? Builder(
              builder: (ctx) {
                final l10n = AppL10n.of(ctx, settings.language);
                return PinLockScreen(
                  isSetup: false,
                  biometricEnabled: settings.biometricEnabled,
                  isVi: l10n.isVi,
                  onSuccess: _onPinUnlocked,
                );
              },
            )
          : JotlookRootShell(
              initialPage: coldInitialPage,
              initialMemoriesViewMode: coldInitialMemoriesMode,
            ),
    );
  }
}
