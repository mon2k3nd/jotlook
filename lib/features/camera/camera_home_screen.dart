import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/graphics/living_bubble_painter.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/film_looks.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/moment.dart';
import '../../data/repositories/v5_extras_repository.dart';
import '../../services/capture_persistence_service.dart';
import '../../services/media_storage_service.dart';
import '../../services/native_camera_service.dart';
import '../../services/tactile_sfx_service.dart';
import '../../state/app_providers.dart';
import '../settings/settings_screen.dart';
import 'v5_pinch_drop_overlay.dart';

/// Immutable draft model kept for compatibility with sub-flows, recovery, and tests.
@immutable
class CapturePreviewDraft {
  const CapturePreviewDraft({
    required this.momentId,
    required this.tempPhotoPath,
    required this.blobSpec,
    required this.pinnedSpaceId,
    required this.localDate,
    required this.capturedAt,
    required this.isFront,
    required this.mirrorHorizontal,
    required this.zoomRatio,
    required this.flashMode,
    this.fixedSensorRotationDegrees,
    this.filmLook = JotlookFilmLook.original,
    this.previewBytes,
    this.audioPath,
    this.relativeVideoPath,
    this.targetChainId,
  });

  final String momentId;
  final String tempPhotoPath;
  final OrganicBlobSpec blobSpec;
  final String pinnedSpaceId;
  final String localDate;
  final DateTime capturedAt;
  final bool isFront;
  final bool mirrorHorizontal;
  final double zoomRatio;
  final String flashMode;
  final int? fixedSensorRotationDegrees;
  final JotlookFilmLook filmLook;
  final Uint8List? previewBytes;
  final String? audioPath;
  final String? relativeVideoPath;
  final String? targetChainId;

  CapturePreviewDraft copyWith({
    String? tempPhotoPath,
    String? audioPath,
    bool clearAudio = false,
    String? relativeVideoPath,
  }) {
    return CapturePreviewDraft(
      momentId: momentId,
      tempPhotoPath: tempPhotoPath ?? this.tempPhotoPath,
      blobSpec: blobSpec,
      pinnedSpaceId: pinnedSpaceId,
      localDate: localDate,
      capturedAt: capturedAt,
      isFront: isFront,
      mirrorHorizontal: mirrorHorizontal,
      zoomRatio: zoomRatio,
      flashMode: flashMode,
      fixedSensorRotationDegrees: fixedSensorRotationDegrees,
      filmLook: filmLook,
      previewBytes: previewBytes,
      audioPath: clearAudio ? null : (audioPath ?? this.audioPath),
      relativeVideoPath: relativeVideoPath ?? this.relativeVideoPath,
      targetChainId: targetChainId,
    );
  }
}

/// V5 Single-Hand Camera-First Home Screen:
/// - Top bar: Today's Calendar date icon (left) | `Jotlook` 23 sp w600 (center) | Settings (right)
/// - Center: Near-circular 8-point Bézier organic viewfinder (up to 92% W / 60% H)
///   with tap-to-focus, double-tap flip, 2-finger pinch zoom (blocking swipe-up)
/// - Bottom controls: Flash (left) | Crisp 82 dp white shutter with 5 dp gap (center) | Flip camera (right)
/// - Bottom edge: Single `Kỷ niệm` bar with 29 dp latest thumbnail + chevron-up
/// - Exact 540ms non-blocking liquid pinch-off -> curved flight -> +8% thumb pulse
/// - Silent RAM-bounded Rolling Live capture (~1.1s pre + ~0.9s post); NEVER prompts mic
class CameraHomeScreen extends ConsumerStatefulWidget {
  const CameraHomeScreen({
    super.key,
    this.targetLocalDate,
    this.ghostOverlayMoment,
    this.targetChainId,
    this.isRootTab = false,
    this.isActiveTab = true,
    this.onOpenMemories,
    this.onOpenCalendar,
    this.onVerticalDragUpdate,
    this.onVerticalDragEnd,
    this.initialPreviewDraft,
    this.initialFloatingBubbles,
  });

  final String? targetLocalDate;
  final Moment? ghostOverlayMoment;
  final String? targetChainId;
  final bool isRootTab;
  final bool isActiveTab;
  final VoidCallback? onOpenMemories;
  final VoidCallback? onOpenCalendar;
  final ValueChanged<double>? onVerticalDragUpdate;
  final ValueChanged<double>? onVerticalDragEnd;
  final CapturePreviewDraft? initialPreviewDraft;
  final List<Moment>? initialFloatingBubbles;

  @override
  ConsumerState<CameraHomeScreen> createState() => _CameraHomeScreenState();
}

class _CameraHomeScreenState extends ConsumerState<CameraHomeScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  static const _kLastFlash = 'jotlook_last_flash';
  static const _kLastIsFront = 'jotlook_last_is_front';

  bool get _useNativeAndroidCamera => Platform.isAndroid;

  // Native Android CameraX state
  final Completer<void> _nativeViewCreated = Completer<void>();
  bool _nativeCameraBound = false;
  bool _hasHardwareFlash = true;
  bool _canSwitchCamera = true;
  bool _rollingLiveActive = false;
  int? _nativeSensorRotationDegrees;

  // iOS / Flutter camera fallback state
  CameraController? _iosController;
  List<CameraDescription> _iosCameras = const [];

  bool _isFrontCamera = false;
  FlashMode _flashMode = FlashMode.off;
  bool _permissionGranted = false;
  bool _permissionDenied = false;
  bool _isRequestingPermission = false;
  bool _isBindingCamera = false;
  bool _captureBusy = false;
  bool _isAppPaused = false;
  bool _routeCovered = false;
  bool _isDisposed = false;
  Timer? _watchdogTimer;

  // Silent Rolling Live pending & completed paths keyed by momentId
  final Map<String, String> _pendingLiveRelPaths = {};
  final Map<String, String> _completedLiveRelPaths = {};

  // 8-point Bézier organic viewfinder silhouette (deterministic seed, never
  // re-randomized on rebuild; elastically morphs to a distinct seed after shot)
  late OrganicBlobSpec _fromBlob;
  late OrganicBlobSpec _toBlob;
  late final AnimationController _blobMorphCtrl;

  // Exact V5 540ms mother recoil & shutter press state
  late final AnimationController _motherRecoilCtrl;
  late final AnimationController _thumbPulseCtrl;
  final List<V5PinchFlight> _activeFlights = [];
  int _flightSeq = 0;
  bool _shutterPressed = false;
  bool _screenFlashActive = false;
  String? _transientNotice;
  Timer? _noticeTimer;

  // Latest in-flight temporary snapshot displayed immediately on 29 dp thumb
  Uint8List? _pendingThumbBytes;
  String? _pendingThumbFilePath;
  bool _pendingThumbMirror = false;

  // Zoom, focus, flip & gesture isolation
  final ValueNotifier<double> _zoomNotifier = ValueNotifier<double>(1.0);
  final ValueNotifier<bool> _showZoomHud = ValueNotifier<bool>(false);
  Timer? _zoomHudTimer;
  double _minZoom = 1.0;
  double _maxZoom = 4.0;
  double _baseZoom = 1.0;
  bool _isPinching = false;
  bool _draggingSheet = false;
  int _activePointers = 0;
  DateTime _lastZoomSent = DateTime.fromMillisecondsSinceEpoch(0);
  Offset? _focusPoint;
  int _focusSeq = 0;
  Timer? _focusTimer;
  double _flipSpinTurns = 0.0;

  // Then & Now ("Ngày ấy và bây giờ") ghost overlay opacity (35-40% default)
  double _ghostOpacity = 0.38;

  // Keys for exact pinch-off origin & 29 dp thumbnail target coordinates
  final GlobalKey _stageKey = GlobalKey();
  final GlobalKey _viewfinderKey = GlobalKey();
  final GlobalKey _nativeAndroidViewKey = GlobalKey();
  final GlobalKey _memoriesThumbKey = GlobalKey();

  // Optional compatibility draft preview (when widget.initialPreviewDraft is passed)
  CapturePreviewDraft? _previewDraft;
  final TextEditingController _draftCaptionCtrl = TextEditingController();
  bool _draftSaving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final prefs = ref.read(sharedPreferencesProvider);
    _isFrontCamera = prefs.getBool(_kLastIsFront) ?? false;
    final flashStr = prefs.getString(_kLastFlash);
    _flashMode = FlashMode.values.firstWhere(
      (e) => e.name == flashStr,
      orElse: () => FlashMode.off,
    );

    _previewDraft = widget.initialPreviewDraft;
    _fromBlob = widget.initialPreviewDraft?.blobSpec ?? OrganicBlobSpec.random();
    _toBlob = _fromBlob;
    _blobMorphCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    )..value = 1.0;

    _motherRecoilCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _thumbPulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );

    if (_useNativeAndroidCamera) {
      NativeCameraService.instance.onRollingLivePhotoReady = (liveRes) {
        if (mounted && !_isDisposed) {
          unawaited(_handleRollingLivePhotoReady(liveRes));
        }
      };
      NativeCameraService.instance.onNativeZoomChanged = (z) {
        if (mounted && !_isDisposed) {
          _zoomNotifier.value = z;
          _revealZoomHud();
        }
      };
      NativeCameraService.instance.onZoomRangeChanged = (minZ, maxZ) {
        if (mounted) {
          setState(() {
            _minZoom = minZ;
            _maxZoom = maxZ;
          });
        }
      };
      NativeCameraService.instance.onVolumeShutterPressed = () {
        if (mounted &&
            !_isDisposed &&
            !_isAppPaused &&
            !_routeCovered &&
            _previewDraft == null) {
          unawaited(_capturePhoto());
        }
      };
    }

    _routeCovered = !widget.isActiveTab;
    if (widget.isActiveTab && _previewDraft == null) {
      unawaited(_bootstrapPermissionAndBind());
    }
  }

  @override
  void didUpdateWidget(covariant CameraHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActiveTab && !widget.isActiveTab) {
      unawaited(_pauseCameraForRoute());
    } else if (!oldWidget.isActiveTab && widget.isActiveTab) {
      _routeCovered = false;
      if (_previewDraft == null) {
        if (!_permissionGranted && !_permissionDenied) {
          unawaited(_bootstrapPermissionAndBind());
        } else {
          _resumeCameraAfterRoute();
        }
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      if (_isRequestingPermission) return;
      _isAppPaused = true;
      _watchdogTimer?.cancel();
      if (_useNativeAndroidCamera && _nativeCameraBound) {
        _nativeCameraBound = false;
        _rollingLiveActive = false;
        unawaited(NativeCameraService.instance.unbindAll());
      } else if (!_useNativeAndroidCamera) {
        unawaited(_disposeIosCamera());
      }
    } else if (state == AppLifecycleState.resumed) {
      if (!_isAppPaused) return;
      _isAppPaused = false;
      if (!_routeCovered && widget.isActiveTab && _previewDraft == null) {
        unawaited(_ensureCameraBound(freezeFrame: false));
      }
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _watchdogTimer?.cancel();
    _zoomHudTimer?.cancel();
    _focusTimer?.cancel();
    _noticeTimer?.cancel();
    for (final f in _activeFlights) {
      f.controller.dispose();
    }
    _activeFlights.clear();
    _blobMorphCtrl.dispose();
    _motherRecoilCtrl.dispose();
    _thumbPulseCtrl.dispose();
    _zoomNotifier.dispose();
    _showZoomHud.dispose();
    _draftCaptionCtrl.dispose();
    if (_useNativeAndroidCamera) {
      unawaited(NativeCameraService.instance.unbindAll());
    } else {
      unawaited(_disposeIosCamera());
    }
    super.dispose();
  }

  OrganicBlobSpec _currentBlobSpec() {
    final t = Curves.easeOutCubic.transform(_blobMorphCtrl.value);
    return OrganicBlobSpec.lerp(_fromBlob, _toBlob, t);
  }

  void _showNotice(String text) {
    _noticeTimer?.cancel();
    if (!mounted) return;
    setState(() => _transientNotice = text);
    _noticeTimer = Timer(const Duration(milliseconds: 1700), () {
      if (mounted && !_isDisposed) setState(() => _transientNotice = null);
    });
  }

  void _hapticLight() {
    if (ref.read(settingsControllerProvider).enableHaptics) {
      HapticFeedback.lightImpact();
    }
  }

  void _hapticSelect() {
    if (ref.read(settingsControllerProvider).enableHaptics) {
      HapticFeedback.selectionClick();
    }
  }

  // ---- Camera Lifecycle & Permission ----

  Future<void> _bootstrapPermissionAndBind() async {
    if (_isDisposed || _isRequestingPermission) return;
    PermissionStatus status;
    try {
      status = await Permission.camera.status;
    } catch (_) {
      return;
    }
    if (!mounted || _isDisposed) return;

    if (!status.isGranted) {
      _isRequestingPermission = true;
      try {
        status = await Permission.camera.request();
      } catch (_) {
        status = PermissionStatus.denied;
      } finally {
        _isRequestingPermission = false;
      }
    }
    if (!mounted || _isDisposed) return;

    if (status.isGranted) {
      setState(() {
        _permissionGranted = true;
        _permissionDenied = false;
      });
      await _ensureCameraBound(freezeFrame: false);
    } else {
      setState(() {
        _permissionGranted = false;
        _permissionDenied = true;
      });
    }
  }

  Future<void> _requestCameraPermissionAgain() async {
    if (_isRequestingPermission) return;
    _isRequestingPermission = true;
    PermissionStatus status;
    try {
      status = await Permission.camera.request();
      if (status.isPermanentlyDenied) {
        await openAppSettings();
        status = await Permission.camera.status;
      }
    } catch (_) {
      status = PermissionStatus.denied;
    } finally {
      _isRequestingPermission = false;
    }
    if (!mounted || _isDisposed) return;
    if (status.isGranted) {
      setState(() {
        _permissionGranted = true;
        _permissionDenied = false;
      });
      await _ensureCameraBound(freezeFrame: false);
    } else {
      setState(() => _permissionDenied = true);
    }
  }

  Future<void> _pauseCameraForRoute() async {
    _routeCovered = true;
    _watchdogTimer?.cancel();
    if (_useNativeAndroidCamera && _nativeCameraBound) {
      _nativeCameraBound = false;
      _rollingLiveActive = false;
      await NativeCameraService.instance.unbindAll();
    } else if (!_useNativeAndroidCamera) {
      await _disposeIosCamera();
    }
  }

  void _resumeCameraAfterRoute() {
    _routeCovered = false;
    if (_isAppPaused || !widget.isActiveTab || _previewDraft != null) return;
    if (_permissionGranted) {
      unawaited(_ensureCameraBound(freezeFrame: false));
    }
  }

  Future<void> _ensureCameraBound({bool freezeFrame = false}) async {
    if (_isDisposed ||
        _isBindingCamera ||
        _isAppPaused ||
        _routeCovered ||
        !_permissionGranted ||
        _previewDraft != null) {
      return;
    }

    _isBindingCamera = true;
    try {
      if (_useNativeAndroidCamera) {
        if (!_nativeViewCreated.isCompleted) {
          await _nativeViewCreated.future.timeout(
            const Duration(seconds: 4),
            onTimeout: () {},
          );
        }
        if (!mounted || _isAppPaused || _routeCovered) return;

        final settings = ref.read(settingsControllerProvider);
        final res = await NativeCameraService.instance.bindCamera(
          isFront: _isFrontCamera,
          initialZoom: 1.0,
          flashMode: _flashMode.name,
          freezeFrame: freezeFrame,
          enableVideoMode: false,
          enableRollingLive: settings.livePhotoEnabled,
          mirrorFront: settings.mirrorFrontCamera,
          filmLookKey: 'original',
        );
        if (!mounted) return;
        if (res != null) {
          _nativeCameraBound = true;
          _hasHardwareFlash = res.hasFlash;
          _rollingLiveActive = res.rollingLiveActive;
          _minZoom = res.minZoom;
          _maxZoom = res.maxZoom;
          _canSwitchCamera = res.canSwitchCamera;
          _nativeSensorRotationDegrees = res.sensorRotationDegrees;
          _zoomNotifier.value = res.appliedZoom;
          unawaited(
            NativeCameraService.instance.setVolumeShutterEnabled(
              !_isAppPaused && !_routeCovered && _previewDraft == null,
            ),
          );
          setState(() {});
        } else {
          _scheduleBindWatchdog();
        }
      } else {
        await _bindIosCamera();
      }
    } catch (_) {
      _scheduleBindWatchdog();
    } finally {
      _isBindingCamera = false;
    }
  }

  void _scheduleBindWatchdog() {
    _watchdogTimer?.cancel();
    _watchdogTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted &&
          _permissionGranted &&
          !_isAppPaused &&
          !_routeCovered &&
          _previewDraft == null &&
          !_nativeCameraBound &&
          !_isBindingCamera) {
        unawaited(_ensureCameraBound());
      }
    });
  }

  Future<void> _bindIosCamera() async {
    await _disposeIosCamera();
    try {
      _iosCameras = await availableCameras();
      if (!mounted || _iosCameras.isEmpty) return;
      final desiredDir = _isFrontCamera
          ? CameraLensDirection.front
          : CameraLensDirection.back;
      final desc = _iosCameras.firstWhere(
        (c) => c.lensDirection == desiredDir,
        orElse: () => _iosCameras.first,
      );
      final ctrl = CameraController(
        desc,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await ctrl.initialize();
      try {
        await ctrl.lockCaptureOrientation(DeviceOrientation.portraitUp);
      } catch (_) {}
      try {
        await ctrl.setFlashMode(_flashMode);
      } catch (_) {}
      final minZ = await ctrl.getMinZoomLevel();
      final maxZ = await ctrl.getMaxZoomLevel();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      _iosController = ctrl;
      _hasHardwareFlash = !_isFrontCamera;
      _minZoom = minZ;
      _maxZoom = math.min(maxZ, 8.0);
      _canSwitchCamera = _iosCameras.length > 1;
      _zoomNotifier.value = 1.0.clamp(_minZoom, _maxZoom);
      setState(() {});
    } catch (_) {}
  }

  Future<void> _disposeIosCamera() async {
    final ctrl = _iosController;
    _iosController = null;
    if (ctrl != null) {
      try {
        await ctrl.dispose();
      } catch (_) {}
    }
  }

  // ---- Controls ----

  bool get _usingScreenFlash => _isFrontCamera || !_hasHardwareFlash;

  Future<void> _toggleFlash() async {
    _hapticLight();
    final FlashMode next;
    if (_usingScreenFlash) {
      next = _flashMode == FlashMode.off ? FlashMode.always : FlashMode.off;
    } else {
      next = switch (_flashMode) {
        FlashMode.off => FlashMode.auto,
        FlashMode.auto => FlashMode.always,
        _ => FlashMode.off,
      };
    }
    setState(() => _flashMode = next);
    unawaited(
      ref.read(sharedPreferencesProvider).setString(_kLastFlash, next.name),
    );
    final isVi = AppL10n.of(
      context,
      ref.read(settingsControllerProvider).language,
    ).isVi;
    if (_usingScreenFlash) {
      _showNotice(
        next == FlashMode.off
            ? (isVi ? 'Flash màn hình: Tắt' : 'Screen flash: Off')
            : (isVi ? 'Flash màn hình: Bật' : 'Screen flash: On'),
      );
    }
    if (_useNativeAndroidCamera && !_usingScreenFlash) {
      await NativeCameraService.instance.setFlashMode(next.name);
    } else if (_iosController != null &&
        _iosController!.value.isInitialized &&
        !_usingScreenFlash) {
      try {
        await _iosController!.setFlashMode(next);
      } catch (_) {}
    }
  }

  Future<void> _switchCamera() async {
    if (!_canSwitchCamera || _isBindingCamera) return;
    _hapticSelect();
    setState(() {
      _isFrontCamera = !_isFrontCamera;
      _flipSpinTurns += 0.5;
    });
    unawaited(
      ref.read(sharedPreferencesProvider).setBool(_kLastIsFront, _isFrontCamera),
    );
    await _ensureCameraBound(freezeFrame: true);
  }

  void _revealZoomHud() {
    _showZoomHud.value = true;
    _zoomHudTimer?.cancel();
    _zoomHudTimer = Timer(const Duration(milliseconds: 900), () {
      if (!_isDisposed) _showZoomHud.value = false;
    });
  }

  void _onViewfinderScaleStart(ScaleStartDetails details) {
    if (details.pointerCount >= 2 || _activePointers >= 2) {
      _isPinching = true;
      _draggingSheet = false;
      _baseZoom = _zoomNotifier.value;
    } else {
      _isPinching = false;
      _draggingSheet = false;
    }
  }

  void _onViewfinderScaleUpdate(ScaleUpdateDetails details) {
    if (details.pointerCount >= 2 || _activePointers >= 2 || _isPinching) {
      _isPinching = true;
      _draggingSheet = false;
      final target = (_baseZoom * details.scale).clamp(_minZoom, _maxZoom);
      _zoomNotifier.value = target;
      _revealZoomHud();
      final now = DateTime.now();
      if (now.difference(_lastZoomSent).inMilliseconds >= 22) {
        _lastZoomSent = now;
        if (_useNativeAndroidCamera) {
          NativeCameraService.instance.setZoomRatio(target);
        } else if (_iosController != null &&
            _iosController!.value.isInitialized) {
          unawaited(_iosController!.setZoomLevel(target));
        }
      }
      return;
    }

    // Single finger drag upward pulls Memories live (blocked strictly while zooming!)
    if (!_isPinching &&
        _activePointers <= 1 &&
        widget.onVerticalDragUpdate != null &&
        _previewDraft == null &&
        widget.ghostOverlayMoment == null) {
      final dy = details.focalPointDelta.dy;
      final dx = details.focalPointDelta.dx;
      if (!_draggingSheet && dy < -3.0 && dy.abs() > dx.abs() * 1.15) {
        _draggingSheet = true;
      }
      if (_draggingSheet) {
        widget.onVerticalDragUpdate!(dy);
      }
    }
  }

  void _onViewfinderScaleEnd(ScaleEndDetails details) {
    if (_draggingSheet && !_isPinching && widget.onVerticalDragEnd != null) {
      widget.onVerticalDragEnd!(details.velocity.pixelsPerSecond.dy);
    }
    _isPinching = false;
    _draggingSheet = false;
  }

  void _onScreenVerticalDragUpdate(DragUpdateDetails details) {
    if (_isPinching ||
        _activePointers >= 2 ||
        widget.onVerticalDragUpdate == null ||
        _previewDraft != null ||
        widget.ghostOverlayMoment != null) {
      return;
    }
    widget.onVerticalDragUpdate!(details.delta.dy);
  }

  void _onScreenVerticalDragEnd(DragEndDetails details) {
    if (_isPinching ||
        _activePointers >= 2 ||
        widget.onVerticalDragEnd == null ||
        _previewDraft != null ||
        widget.ghostOverlayMoment != null) {
      return;
    }
    widget.onVerticalDragEnd!(details.velocity.pixelsPerSecond.dy);
  }

  void _onTapToFocus(TapDownDetails details, double boxSize) {
    final pos = details.localPosition;
    final nx = (pos.dx / boxSize).clamp(0.0, 1.0);
    final ny = (pos.dy / boxSize).clamp(0.0, 1.0);
    _hapticSelect();
    setState(() {
      _focusPoint = pos;
      _focusSeq++;
    });
    _focusTimer?.cancel();
    _focusTimer = Timer(const Duration(milliseconds: 1000), () {
      if (mounted) setState(() => _focusPoint = null);
    });
    if (_useNativeAndroidCamera) {
      unawaited(NativeCameraService.instance.setFocusPoint(nx, ny));
    } else if (_iosController != null && _iosController!.value.isInitialized) {
      try {
        unawaited(_iosController!.setFocusPoint(Offset(nx, ny)));
        unawaited(_iosController!.setExposurePoint(Offset(nx, ny)));
      } catch (_) {}
    }
  }

  // ---- Non-Blocking V5 Capture & 540ms Liquid Pinch-Off ----

  Future<void> _capturePhoto() async {
    // Shutter is NEVER blocked by the 540ms animation; only guard re-entrant hardware call
    if (_captureBusy || !_permissionGranted || _previewDraft != null) return;
    if (_useNativeAndroidCamera && !_nativeCameraBound) return;
    if (!_useNativeAndroidCamera &&
        (_iosController == null || !_iosController!.value.isInitialized)) {
      return;
    }

    _captureBusy = true;
    final settings = ref.read(settingsControllerProvider);
    final reduceMotion = JotlookMotion.reduceMotion(context);
    final isVi = AppL10n.of(context, settings.language).isVi;

    // 0–65 ms: Immediate visual & haptic response (shutter 92%, mother max 2.5% compress)
    _hapticLight();
    if (settings.enableSoundEffects) {
      TactileSfxService.instance.playShutter();
    }
    if (mounted) {
      setState(() => _shutterPressed = true);
      Future.delayed(const Duration(milliseconds: 65), () {
        if (mounted) setState(() => _shutterPressed = false);
      });
    }
    if (!reduceMotion) {
      _motherRecoilCtrl.forward(from: 0.0);
    }

    // Screen-flash pre-illumination when using front camera or flashless rear
    final useScreenFlash = _usingScreenFlash && _flashMode != FlashMode.off;
    if (useScreenFlash) {
      setState(() => _screenFlashActive = true);
      await Future<void>.delayed(const Duration(milliseconds: 180));
      if (!mounted || _isDisposed) {
        _captureBusy = false;
        return;
      }
    }

    // Lock timestamp, timezone offset, ID, space, orientation, mirror, seed at exact tap!
    final capturedAt = DateTime.now();
    final tzOffsetMinutes = capturedAt.timeZoneOffset.inMinutes;
    final pinnedSpaceId = settings.activeSpaceId;
    final capturedIsFront = _isFrontCamera;
    final mirrorHorizontal = capturedIsFront && settings.mirrorFrontCamera;
    final capturedZoom = _zoomNotifier.value;
    final capturedFlash = _flashMode.name;
    final localDate = widget.targetLocalDate ?? formatLocalDate(capturedAt);
    final capturedBlob = _currentBlobSpec();
    final momentId = const Uuid().v4();

    // Silent RAM-bounded Rolling Live capture (~1.1s pre + ~0.9s post) — zero mic!
    if (_useNativeAndroidCamera &&
        settings.livePhotoEnabled &&
        _rollingLiveActive &&
        widget.ghostOverlayMoment == null) {
      final relVideoPath = 'videos/$momentId.mp4';
      _pendingLiveRelPaths[momentId] = relVideoPath;
      unawaited(
        MediaStorageService.instance.ensureDirectories().then((_) async {
          final absVideoPath = await MediaStorageService.instance
              .resolveAbsolutePath(relVideoPath);
          final accepted =
              await NativeCameraService.instance.commitRollingLivePhoto(
            momentId: momentId,
            outputPath: absVideoPath,
            preMs: 1100,
            postMs: 900,
          );
          if (!accepted) {
            _pendingLiveRelPaths.remove(momentId);
          }
        }).catchError((Object e) {
          _pendingLiveRelPaths.remove(momentId);
          debugPrint('[JotlookLive] commit error: $e');
        }),
      );
    }

    // Grab instant preview snapshot (~8ms) so the 540ms liquid pinch starts immediately!
    Uint8List? snap;
    if (_useNativeAndroidCamera) {
      snap = await NativeCameraService.instance.capturePreviewSnapshot();
    }

    // Launch independent 540ms liquid pinch-off overlay immediately!
    if (mounted && !_isDisposed) {
      _spawnPinchDropFlight(
        momentId: momentId,
        blobSpec: capturedBlob,
        previewBytes: snap,
        mirrorHorizontal: mirrorHorizontal,
        reduceMotion: reduceMotion,
      );
    }

    try {
      String? tempPath;
      if (_useNativeAndroidCamera) {
        tempPath = await NativeCameraService.instance.takePicture();
      } else {
        final xfile = await _iosController!.takePicture();
        tempPath = xfile.path;
      }

      if (useScreenFlash && mounted) {
        setState(() => _screenFlashActive = false);
      }
      _captureBusy = false;

      if (!mounted || _isDisposed || tempPath == null || tempPath.isEmpty) {
        _showNotice(isVi ? 'Chụp ảnh thất bại, thử lại.' : 'Capture failed.');
        return;
      }

      // Immediately update bottom 29 dp thumbnail preview while atomic write commits
      setState(() {
        _pendingThumbBytes = snap;
        _pendingThumbFilePath = tempPath;
        _pendingThumbMirror = mirrorHorizontal;
      });

      final payload = CaptureJobPayload(
        momentId: momentId,
        sourceTempPath: tempPath,
        targetSpaceId: pinnedSpaceId,
        localDate: localDate,
        capturedAtUtcMs: capturedAt.toUtc().millisecondsSinceEpoch,
        blobSpecJson: capturedBlob.toJsonString(),
        targetChainId: widget.targetChainId,
        isFront: capturedIsFront,
        mirrorHorizontal: mirrorHorizontal,
        zoomRatio: capturedZoom,
        flashMode: capturedFlash,
        fixedSensorRotationDegrees:
            _useNativeAndroidCamera ? _nativeSensorRotationDegrees : null,
        photoQualityPixelSize: settings.photoQuality.pixelSize,
        photoQualityJpegQuality: settings.photoQuality.jpegQuality,
        filmLookKey: 'original',
        saveCopyToGallery: settings.saveCopyToGallery,
        autoGpsTag: false,
        relativeVideoPath: _completedLiveRelPaths[momentId],
        tzOffsetMinutes: tzOffsetMinutes,
        source: 'camera',
      );

      unawaited(_persistCaptureInBackground(payload));
    } catch (e) {
      _captureBusy = false;
      if (useScreenFlash && mounted) {
        setState(() => _screenFlashActive = false);
      }
      debugPrint('[JotlookCapture] takePicture error: $e');
      _showNotice(isVi ? 'Không thể chụp ảnh.' : 'Could not take photo.');
    }
  }

  /// Spawns an isolated 540ms liquid pinch-off flight (or 100ms crossfade in
  /// Reduce Motion). Rapid-fire taps shorten older flights cleanly without
  /// blocking capture or dropping any save job.
  void _spawnPinchDropFlight({
    required String momentId,
    required OrganicBlobSpec blobSpec,
    Uint8List? previewBytes,
    String? tempFilePath,
    required bool mirrorHorizontal,
    required bool reduceMotion,
  }) {
    // Shorten any prior still-running flight cleanly on rapid-fire
    for (final prior in _activeFlights) {
      if (prior.controller.isAnimating && prior.controller.value < 0.78) {
        prior.controller.animateTo(
          1.0,
          duration: const Duration(milliseconds: 90),
          curve: Curves.easeOut,
        );
      }
    }

    final stageBox =
        _stageKey.currentContext?.findRenderObject() as RenderBox?;
    final vfBox =
        _viewfinderKey.currentContext?.findRenderObject() as RenderBox?;
    final thumbBox =
        _memoriesThumbKey.currentContext?.findRenderObject() as RenderBox?;
    final screen = MediaQuery.sizeOf(context);

    Offset previewCenter = Offset(screen.width / 2, screen.height * 0.40);
    double previewDiameter = screen.width * 0.86;
    Offset thumbCenter = Offset(screen.width * 0.42, screen.height - 44);

    if (stageBox != null && vfBox != null) {
      final vfOrigin =
          stageBox.globalToLocal(vfBox.localToGlobal(Offset.zero));
      previewDiameter = vfBox.size.shortestSide;
      previewCenter = Offset(
        vfOrigin.dx + vfBox.size.width / 2,
        vfOrigin.dy + vfBox.size.height / 2,
      );
    }
    if (stageBox != null && thumbBox != null) {
      final tOrigin =
          stageBox.globalToLocal(thumbBox.localToGlobal(Offset.zero));
      thumbCenter = Offset(
        tOrigin.dx + thumbBox.size.width / 2,
        tOrigin.dy + thumbBox.size.height / 2,
      );
    }

    final ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: reduceMotion ? 100 : 540),
    );
    final flight = V5PinchFlight(
      id: '${++_flightSeq}_$momentId',
      controller: ctrl,
      blobSpec: blobSpec,
      previewCenter: previewCenter,
      previewDiameter: previewDiameter,
      targetThumbCenter: thumbCenter,
      targetThumbDiameter: 29.0,
      previewBytes: previewBytes,
      tempFilePath: tempFilePath,
      mirrorHorizontal: mirrorHorizontal,
      reduceMotion: reduceMotion,
    );

    var pulsed = false;
    ctrl.addListener(() {
      if (!pulsed && !reduceMotion && ctrl.value >= V5PinchFlight.tArrive) {
        pulsed = true;
        _thumbPulseCtrl.forward(from: 0.0);
        // Morph mother frame elastically to a guaranteed distinct silhouette
        final current = _currentBlobSpec();
        _fromBlob = current;
        _toBlob = OrganicBlobSpec.nextDistinct(current);
        _blobMorphCtrl.forward(from: 0.0);
      }
    });

    ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        if (reduceMotion) {
          final current = _currentBlobSpec();
          _fromBlob = current;
          _toBlob = OrganicBlobSpec.nextDistinct(current);
          _blobMorphCtrl.value = 1.0;
        }
        if (mounted) {
          setState(() {
            _activeFlights.remove(flight);
          });
        }
        ctrl.dispose();
      }
    });

    setState(() {
      _activeFlights.add(flight);
    });
    ctrl.forward(from: 0.0);
  }

  Future<void> _persistCaptureInBackground(CaptureJobPayload payload) async {
    final momentsNotifier = ref.read(momentsControllerProvider.notifier);
    final momentRepo = ref.read(momentRepositoryProvider);
    final chainRepo = ref.read(chainFusionRepositoryProvider);
    final extrasRepo = ref.read(v5ExtrasRepositoryProvider);
    final ghostAnchor = widget.ghostOverlayMoment;

    final result = await CapturePersistenceService.instance.enqueueCapture(
      payload: payload,
      momentRepo: momentRepo,
      chainRepo: chainRepo,
      onCommitted: (committed, pinnedSpace) async {
        // Respect deletion guard — never resurrect a deleted moment
        if (CapturePersistenceService.instance.isMarkedDeleted(committed.id)) {
          return;
        }
        final readyLive = _completedLiveRelPaths[committed.id];
        var finalMoment = committed;
        if (readyLive != null && !committed.hasVideo) {
          finalMoment = committed.copyWith(
            videoPath: readyLive,
            updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
          );
          await momentRepo.updateMoment(finalMoment);
        }
        // Save Then & Now pair link cleanly when launched from ghost overlay!
        if (ghostAnchor != null) {
          await extrasRepo.upsertThenNowPair(
            ThenNowPair(
              id: const Uuid().v4(),
              thenMomentId: ghostAnchor.id,
              nowMomentId: finalMoment.id,
              createdAt: DateTime.now().toUtc().millisecondsSinceEpoch,
            ),
          );
        }
        await momentsNotifier.onCommittedMoment(
          finalMoment,
          targetSpaceId: pinnedSpace,
        );
        if (ghostAnchor != null && mounted && !_isDisposed) {
          Navigator.of(context).pop<Moment>(finalMoment);
        }
      },
    );

    if (mounted && !_isDisposed && result.status == CaptureSaveStatus.failed) {
      final isVi = AppL10n.of(
        context,
        ref.read(settingsControllerProvider).language,
      ).isVi;
      _showNotice(
        isVi
            ? 'Lưu ảnh chưa xong — chạm ảnh nhỏ để thử lại'
            : 'Save failed — tap thumbnail to retry',
      );
    }
  }

  Future<void> _handleRollingLivePhotoReady(
    NativeRollingLiveResult result,
  ) async {
    final relPath = _pendingLiveRelPaths.remove(result.momentId);
    if (!result.success || relPath == null || relPath.isEmpty) {
      if (mounted && !_isDisposed && relPath != null) {
        final isVi = AppL10n.of(
          context,
          ref.read(settingsControllerProvider).language,
        ).isVi;
        _showNotice(
          isVi
              ? 'Đã lưu ảnh tĩnh (Live chưa kịp hoàn tất)'
              : 'Saved still photo (Live clip skipped)',
        );
      }
      return;
    }

    if (CapturePersistenceService.instance.isMarkedDeleted(result.momentId)) {
      return;
    }
    _completedLiveRelPaths[result.momentId] = relPath;

    final repo = ref.read(momentRepositoryProvider);
    final existing = await repo.getById(result.momentId);
    if (existing != null &&
        !existing.isDeleted &&
        !existing.hasVideo &&
        mounted &&
        !_isDisposed) {
      await ref.read(momentsControllerProvider.notifier).updateMoment(
            existing.copyWith(
              videoPath: relPath,
              updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
            ),
          );
    }
  }

  Future<void> _retryFailedCaptures() async {
    final failed = CapturePersistenceService.instance.failedRecords;
    if (failed.isEmpty) return;
    final momentRepo = ref.read(momentRepositoryProvider);
    final chainRepo = ref.read(chainFusionRepositoryProvider);
    final momentsNotifier = ref.read(momentsControllerProvider.notifier);
    for (final rec in failed) {
      await CapturePersistenceService.instance.retryFailed(
        momentId: rec.momentId,
        momentRepo: momentRepo,
        chainRepo: chainRepo,
        onCommitted: (committed, pinned) => momentsNotifier.onCommittedMoment(
          committed,
          targetSpaceId: pinned,
        ),
      );
    }
  }

  Future<void> _openSettings() async {
    _hapticSelect();
    await _pauseCameraForRoute();
    if (!mounted) return;
    await Navigator.of(context).push(
      JotlookPageRoute(
        direction: JotlookSlideDirection.fromRight,
        builder: (_) => const SettingsScreen(),
      ),
    );
    if (!mounted || _isDisposed) return;
    _resumeCameraAfterRoute();
  }

  void _openCalendar() {
    _hapticSelect();
    if (widget.onOpenCalendar != null) {
      widget.onOpenCalendar!();
    } else if (widget.onOpenMemories != null) {
      widget.onOpenMemories!();
    } else if (!widget.isRootTab) {
      Navigator.of(context).pop();
    }
  }

  void _openMemories() {
    _hapticSelect();
    if (CapturePersistenceService.instance.failedRecords.isNotEmpty) {
      unawaited(_retryFailedCaptures());
    }
    if (widget.onOpenMemories != null) {
      widget.onOpenMemories!();
    } else if (!widget.isRootTab) {
      Navigator.of(context).pop();
    }
  }

  // ---- Build ----

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final settings = ref.watch(settingsControllerProvider);
    final l10n = AppL10n.of(context, settings.language);
    final isVi = l10n.isVi;
    final allMoments = ref.watch(momentsControllerProvider).value ?? const [];
    final visibleMoments = MemoryAccessPolicy.filterVisible(
      allMoments,
      MemoryAccessContext(isAppLocked: false),
    );
    final latestMoment = visibleMoments.isNotEmpty ? visibleMoments.first : null;

    if (_previewDraft != null) {
      return _buildCompatibilityDraftView(tokens, isVi);
    }

    return Scaffold(
      backgroundColor: tokens.background,
      resizeToAvoidBottomInset: false,
      body: Listener(
        onPointerDown: (_) => _activePointers++,
        onPointerUp: (_) {
          if (_activePointers > 0) _activePointers--;
        },
        onPointerCancel: (_) {
          if (_activePointers > 0) _activePointers--;
        },
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragUpdate: _onScreenVerticalDragUpdate,
          onVerticalDragEnd: _onScreenVerticalDragEnd,
          child: SafeArea(
            child: Stack(
              key: _stageKey,
              fit: StackFit.expand,
              children: [
            // 0. Whisper-soft darkroom ambiance from the latest real photo's color
            PhotoAmbientAura(
              dominantColorArgb: latestMoment?.dominantColor,
              alignment: const Alignment(0, -0.06),
              radius: 0.92,
              intensity: 0.65,
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                final maxW = constraints.maxWidth;
                final maxH = constraints.maxHeight;
                final isGhostMode = widget.ghostOverlayMoment != null;
                final topBarH = 56.0;
                final bottomBarH = isGhostMode ? 76.0 : 62.0;
                final controlsH = maxH < 600 ? 94.0 : 108.0;
                final availForVf = math.max(
                  150.0,
                  maxH - topBarH - controlsH - bottomBarH - 18.0,
                );

                // V5 spec: commanding near-circular frame up to 92% W / 60% H
                final vfSize = math
                    .min(maxW * 0.92, math.min(maxH * 0.60, availForVf))
                    .clamp(150.0, 520.0);

                return Column(
                  children: [
                    // 1. TOP BAR: Calendar date (left) | Jotlook + brand dot (center) | Settings (right)
                    SizedBox(
                      height: topBarH,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: isGhostMode
                                  ? StrokeIconButton(
                                      icon: LucideIcons.x,
                                      tooltip: isVi ? 'Hủy' : 'Cancel',
                                      onTap: () => Navigator.of(context).pop(),
                                    )
                                  : _TodayCalendarIconButton(
                                      day: DateTime.now().day,
                                      color: tokens.textPrimary,
                                      tooltip: isVi ? 'Lịch' : 'Calendar',
                                      onTap: _openCalendar,
                                    ),
                            ),
                            Center(
                              child: isGhostMode
                                  ? Text(
                                      isVi
                                          ? 'Ngày ấy và bây giờ'
                                          : 'Then & Now',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: JotlookTypography.title(
                                        tokens.textPrimary,
                                      ),
                                    )
                                  : Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 52,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              'Jotlook',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: JotlookTypography.wordmark(
                                                tokens.textPrimary,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Container(
                                            width: 6,
                                            height: 6,
                                            margin:
                                                const EdgeInsets.only(top: 6),
                                            decoration: const BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: Color(0xFFF57E76),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                            ),
                            if (!isGhostMode)
                              Align(
                                alignment: Alignment.centerRight,
                                child: StrokeIconButton(
                                  icon: LucideIcons.settings,
                                  size: 23,
                                  tooltip: isVi ? 'Cài đặt' : 'Settings',
                                  onTap: _openSettings,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),

                    const Spacer(flex: 2),

                    // 2. CENTER ORGANIC VIEWFINDER (optical sweet spot)
                    Center(
                      child: _buildOrganicViewfinder(
                        size: vfSize,
                        tokens: tokens,
                        isVi: isVi,
                        ambientColor: PhotoAmbientAura.resolveAmbientColor(
                          latestMoment?.dominantColor,
                          isDark: tokens.isDark,
                        ),
                      ),
                    ),

                    const Spacer(flex: 3),

                    // Optional Then & Now ghost opacity slider
                    if (isGhostMode)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: Row(
                          children: [
                            Text(
                              isVi ? 'Độ mờ' : 'Opacity',
                              style: JotlookTypography.caption(
                                tokens.textSecondary,
                              ),
                            ),
                            Expanded(
                              child: Slider(
                                value: _ghostOpacity,
                                min: 0.15,
                                max: 0.65,
                                activeColor: tokens.textPrimary,
                                inactiveColor: tokens.hairline,
                                onChanged: (v) =>
                                    setState(() => _ghostOpacity = v),
                              ),
                            ),
                            Text(
                              '${(_ghostOpacity * 100).round()}%',
                              style: JotlookTypography.numeric(
                                tokens.textSecondary,
                                size: 13,
                              ),
                            ),
                          ],
                        ),
                      ),

                    // 3. BOTTOM CAMERA CONTROLS: Flash | 84 dp Tactile Shutter | Flip
                    SizedBox(
                      height: controlsH,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 40),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Left: Flash with quiet active state indicator dot
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                StrokeIconButton(
                                  icon: _flashIcon(),
                                  size: 24,
                                  color: _flashMode == FlashMode.off
                                      ? tokens.textSecondary
                                      : tokens.textPrimary,
                                  tooltip: _flashTooltip(isVi),
                                  onTap: _toggleFlash,
                                ),
                                AnimatedOpacity(
                                  opacity:
                                      _flashMode == FlashMode.off ? 0.0 : 1.0,
                                  duration: const Duration(milliseconds: 180),
                                  child: Container(
                                    width: 4,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: tokens.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            // Center: Crisp 84 dp tactile shutter (5 dp gap, compresses to 92%)
                            Semantics(
                              button: true,
                              label: isVi ? 'Chụp ảnh' : 'Take photo',
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTapDown: (_) =>
                                    setState(() => _shutterPressed = true),
                                onTapUp: (_) =>
                                    setState(() => _shutterPressed = false),
                                onTapCancel: () =>
                                    setState(() => _shutterPressed = false),
                                onTap: _capturePhoto,
                                child: AnimatedScale(
                                  scale: _shutterPressed ? 0.92 : 1.0,
                                  duration: const Duration(milliseconds: 65),
                                  curve: Curves.easeOut,
                                  child: SizedBox(
                                    width: 84,
                                    height: 84,
                                    child: CustomPaint(
                                      painter: BubbleShutterPainter(
                                        tokens: tokens,
                                        pressFactor:
                                            _shutterPressed ? 1.0 : 0.0,
                                        recordProgress: 0.0,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // Right: Flip camera
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: AnimatedRotation(
                                turns: _flipSpinTurns,
                                duration: JotlookMotion.resolve(
                                  context,
                                  const Duration(milliseconds: 280),
                                ),
                                curve: kEditorialCurve,
                                child: StrokeIconButton(
                                  icon: LucideIcons.refreshCw,
                                  size: 24,
                                  color: _canSwitchCamera
                                      ? tokens.textPrimary
                                      : tokens.textMuted,
                                  tooltip: isVi ? 'Lật máy ảnh' : 'Flip camera',
                                  onTap: _canSwitchCamera ? _switchCamera : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // 4. BOTTOM EDGE: Living "Kỷ niệm" dock with 29 dp organic stack thumb
                    if (!isGhostMode)
                      _buildMemoriesBottomHandle(
                        tokens: tokens,
                        isVi: isVi,
                        latestMoment: latestMoment,
                        previousMoment: visibleMoments.length > 1
                            ? visibleMoments[1]
                            : null,
                        totalCount: visibleMoments.length,
                      )
                    else
                      const SizedBox(height: 16),
                  ],
                );
              },
            ),

            // 5. RepaintBoundary-isolated 540ms liquid pinch-off flight overlay
            V5PinchDropOverlay(flights: _activeFlights),

            // 6. Quiet transient notice (e.g. screen flash / Live fallback / save error)
            if (_transientNotice != null)
              Positioned(
                top: 64,
                left: 24,
                right: 24,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.surfaceElevated.withValues(alpha: 0.92),
                        borderRadius: JotlookRadius.brFull,
                      ),
                      child: Text(
                        _transientNotice!,
                        style: JotlookTypography.caption(tokens.textPrimary),
                      ),
                    ),
                  ),
                ),
              ),

            // 7. Front/flashless screen flash overlay
            if (_screenFlashActive)
              const Positioned.fill(
                child: IgnorePointer(
                  child: ColoredBox(color: Color(0xFFFBFBFA)),
                ),
              ),
          ],
        ),
          ),
        ),
      ),
    );
  }

  Widget _buildOrganicViewfinder({
    required double size,
    required JotlookThemeTokens tokens,
    required bool isVi,
    Color? ambientColor,
  }) {
    final ghost = widget.ghostOverlayMoment;
    final listenables = <Listenable>[
      _blobMorphCtrl,
      _motherRecoilCtrl,
      for (final f in _activeFlights) f.controller,
    ];
    return AnimatedBuilder(
      animation: Listenable.merge(listenables),
      builder: (context, child) {
        final spec = _currentBlobSpec();
        // Mother frame compresses max 2.5% during shutter press (0..65ms) and settles smoothly
        final rT = _motherRecoilCtrl.value;
        final compress = (rT > 0 && rT < 1.0)
            ? 0.025 * math.sin(rT * math.pi)
            : 0.0;
        final scale = 1.0 - compress;

        // Live downward liquid bulge impulses during 65–180ms budding stage
        final impulses = <PreviewPinchImpulse>[];
        for (final f in _activeFlights) {
          if (f.reduceMotion) continue;
          final raw = f.controller.value;
          if (raw >= V5PinchFlight.tPressEnd && raw < 0.82) {
            final normalized = ((raw - V5PinchFlight.tPressEnd) /
                    (0.82 - V5PinchFlight.tPressEnd))
                .clamp(0.0, 1.0);
            impulses.add(
              PreviewPinchImpulse(
                id: f.id.hashCode,
                thetaRad: math.pi / 2.0,
                progress: normalized,
                maxPull: 14.0,
              ),
            );
          }
        }
        final half = size / 2.0;

        return Transform.scale(
          scale: scale,
          child: SizedBox(
            key: _viewfinderKey,
            width: size,
            height: size,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: _permissionGranted
                  ? (d) => _onTapToFocus(d, size)
                  : null,
              onDoubleTap: _permissionGranted ? _switchCamera : null,
              onScaleStart: _onViewfinderScaleStart,
              onScaleUpdate: _onViewfinderScaleUpdate,
              onScaleEnd: _onViewfinderScaleEnd,
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  // Sculptural ambient shadow lifting the aperture off canvas
                  IgnorePointer(
                    child: CustomPaint(
                      painter: OrganicBlobShadowPainter(
                        spec: spec,
                        isDark: tokens.isDark,
                        ambientTint: ambientColor,
                        elevation: 1.05,
                      ),
                    ),
                  ),
                  ClipPath(
                    clipper: impulses.isEmpty
                        ? OrganicBlobClipper(spec)
                        : DeformablePreviewClipper(
                            spec: spec,
                            blobHalf: half,
                            impulses: impulses,
                          ),
                    child: child!,
                  ),
                  if (ghost != null)
                    IgnorePointer(
                      child: ClipPath(
                        clipper: OrganicBlobClipper(spec),
                        child: Opacity(
                          opacity: _ghostOpacity,
                          child: RelativeImage(
                            relativePath: ghost.imagePath,
                            cacheWidth: 900,
                          ),
                        ),
                      ),
                    ),
                  // Razor-fine optical lens edge (1px directional light catch)
                  IgnorePointer(
                    child: CustomPaint(
                      painter: impulses.isEmpty
                          ? LivingBubbleOverlayPainter(
                              path: OrganicBlobPathGenerator.buildPath(
                                Size.square(size),
                                spec,
                              ),
                              tokens: tokens,
                              intensity: 0.9,
                            )
                          : DeformableLivingBubbleRimPainter(
                              spec: spec,
                              blobHalf: half,
                              impulses: impulses,
                              tokens: tokens,
                            ),
                    ),
                  ),
                  // Transient zoom HUD ONLY while pinching
                  ValueListenableBuilder<bool>(
                    valueListenable: _showZoomHud,
                    builder: (_, show, _) {
                      if (!show) return const SizedBox.shrink();
                      return Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 18),
                          child: ValueListenableBuilder<double>(
                            valueListenable: _zoomNotifier,
                            builder: (_, z, _) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.56),
                                borderRadius: JotlookRadius.brFull,
                              ),
                              child: Text(
                                '${z.toStringAsFixed(1)}×',
                                style: JotlookTypography.numeric(
                                  const Color(0xFFFBFBFA),
                                  size: 13,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  // Crisp tap-to-focus reticle
                  if (_focusPoint != null)
                    Positioned(
                      left: (_focusPoint!.dx - 26).clamp(8.0, size - 60),
                      top: (_focusPoint!.dy - 26).clamp(8.0, size - 60),
                      child: IgnorePointer(
                        child: TweenAnimationBuilder<double>(
                          key: ValueKey(_focusSeq),
                          tween: Tween(begin: 1.25, end: 1.0),
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          builder: (_, s, _) => Transform.scale(
                            scale: s,
                            child: Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFFFBFBFA),
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
      child: _buildCameraFeedSurface(tokens, isVi),
    );
  }

  Widget _buildCameraFeedSurface(JotlookThemeTokens tokens, bool isVi) {
    if (_permissionDenied) {
      return ColoredBox(
        color: tokens.surface,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                LucideIcons.cameraOff,
                size: 30,
                color: tokens.textSecondary,
              ),
              const SizedBox(height: 14),
              Text(
                isVi
                    ? 'Cần quyền máy ảnh để chụp khoảnh khắc'
                    : 'Camera permission is needed to shoot',
                textAlign: TextAlign.center,
                style: JotlookTypography.body(tokens.textSecondary),
              ),
              const SizedBox(height: 18),
              JotlookButton(
                label: isVi ? 'Cấp quyền máy ảnh' : 'Allow Camera',
                size: JotlookButtonSize.md,
                onPressed: _requestCameraPermissionAgain,
              ),
            ],
          ),
        ),
      );
    }

    if (_useNativeAndroidCamera) {
      return Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: tokens.surface),
          IgnorePointer(
            child: AndroidView(
              key: _nativeAndroidViewKey,
              viewType: 'com.phd.jotlook/native_camera_view',
              onPlatformViewCreated: (_) {
                if (!_nativeViewCreated.isCompleted) {
                  _nativeViewCreated.complete();
                }
                if (_permissionGranted &&
                    !_isAppPaused &&
                    !_routeCovered &&
                    !_nativeCameraBound) {
                  unawaited(_ensureCameraBound(freezeFrame: false));
                }
              },
            ),
          ),
        ],
      );
    }

    final ctrl = _iosController;
    if (ctrl == null || !ctrl.value.isInitialized) {
      return ColoredBox(color: tokens.surface);
    }
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: ctrl.value.previewSize?.height ?? 300,
        height: ctrl.value.previewSize?.width ?? 400,
        child: CameraPreview(ctrl),
      ),
    );
  }

  Widget _buildMemoriesBottomHandle({
    required JotlookThemeTokens tokens,
    required bool isVi,
    required Moment? latestMoment,
    required Moment? previousMoment,
    required int totalCount,
  }) {
    return ValueListenableBuilder<Map<String, CaptureSaveRecord>>(
      valueListenable: CapturePersistenceService.instance.statusMap,
      builder: (context, statusMap, _) {
        final hasFailed =
            statusMap.values.any((r) => r.status == CaptureSaveStatus.failed);
        final hasSaving =
            statusMap.values.any((r) => r.status == CaptureSaveStatus.saving);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _openMemories,
          onVerticalDragUpdate: widget.onVerticalDragUpdate != null
              ? (d) => widget.onVerticalDragUpdate!(d.delta.dy)
              : null,
          onVerticalDragEnd: widget.onVerticalDragEnd != null
              ? (d) => widget.onVerticalDragEnd!(d.velocity.pixelsPerSecond.dy)
              : null,
          child: Semantics(
            button: true,
            label: isVi ? 'Mở Kỷ niệm' : 'Open Memories',
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56, minWidth: 180),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // 29 dp organic latest thumbnail with subtle stacked deck depth & +8% landing pulse
                        AnimatedBuilder(
                          animation: _thumbPulseCtrl,
                          builder: (_, child) {
                            final pT = _thumbPulseCtrl.value;
                            final pulse = (pT > 0 && pT < 1.0)
                                ? 0.08 * math.sin(pT * math.pi)
                                : 0.0;
                            return Transform.scale(
                              scale: 1.0 + pulse,
                              child: child,
                            );
                          },
                          child: SizedBox(
                            key: _memoriesThumbKey,
                            width: 34,
                            height: 30,
                            child: Stack(
                              clipBehavior: Clip.none,
                              alignment: Alignment.center,
                              children: [
                                if (previousMoment != null && !hasFailed)
                                  Positioned(
                                    left: 0,
                                    top: 1,
                                    width: 24,
                                    height: 24,
                                    child: Transform.rotate(
                                      angle: -0.14,
                                      child: Opacity(
                                        opacity: 0.45,
                                        child: ClipPath(
                                          clipper: OrganicBlobClipper(
                                            previousMoment.effectiveBlobSpec,
                                          ),
                                          child: RelativeImage(
                                            relativePath:
                                                previousMoment.thumbPath,
                                            cacheWidth: 72,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  right: 0,
                                  width: 29,
                                  height: 29,
                                  child: _buildLatestThumb29(
                                    tokens: tokens,
                                    latestMoment: latestMoment,
                                    hasFailed: hasFailed,
                                    hasSaving: hasSaving,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            hasFailed
                                ? (isVi ? 'Thử lại lưu' : 'Retry save')
                                : (isVi ? 'Kỷ niệm' : 'Memories'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: JotlookTypography.label(
                              hasFailed ? tokens.error : tokens.textPrimary,
                              weight: FontWeight.w500,
                            ),
                          ),
                        ),
                        if (!hasFailed && totalCount > 0) ...[
                          const SizedBox(width: 5),
                          Text(
                            '$totalCount',
                            style: JotlookTypography.numeric(
                              tokens.textMuted,
                              size: 13,
                              weight: FontWeight.w500,
                            ),
                          ),
                        ],
                        const SizedBox(width: 4),
                        Icon(
                          LucideIcons.chevronUp,
                          size: 16,
                          color: tokens.textSecondary,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLatestThumb29({
    required JotlookThemeTokens tokens,
    required Moment? latestMoment,
    required bool hasFailed,
    required bool hasSaving,
  }) {
    if (hasFailed) {
      return Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: tokens.error.withValues(alpha: 0.16),
        ),
        alignment: Alignment.center,
        child: Icon(
          LucideIcons.rotateCw,
          size: 15,
          color: tokens.error,
        ),
      );
    }

    // Show immediate temp snapshot while saving slowly
    if (hasSaving &&
        (_pendingThumbBytes != null ||
            (_pendingThumbFilePath != null &&
                File(_pendingThumbFilePath!).existsSync()))) {
      Widget img;
      if (_pendingThumbBytes != null) {
        img = Image.memory(_pendingThumbBytes!, fit: BoxFit.cover);
      } else {
        final raw = Image.file(
          File(_pendingThumbFilePath!),
          fit: BoxFit.cover,
          cacheWidth: 96,
        );
        img = _pendingThumbMirror ? Transform.flip(flipX: true, child: raw) : raw;
      }
      return ClipOval(child: img);
    }

    if (latestMoment != null) {
      return ClipPath(
        clipper: OrganicBlobClipper(latestMoment.effectiveBlobSpec),
        child: RelativeImage(
          relativePath: latestMoment.thumbPath,
          cacheWidth: 96,
        ),
      );
    }

    return Icon(
      LucideIcons.image,
      size: 22,
      color: tokens.textSecondary,
    );
  }

  IconData _flashIcon() {
    switch (_flashMode) {
      case FlashMode.always:
        return LucideIcons.zap;
      case FlashMode.auto:
        return LucideIcons.sparkles;
      default:
        return LucideIcons.zapOff;
    }
  }

  String _flashTooltip(bool isVi) {
    if (_usingScreenFlash) {
      return _flashMode == FlashMode.off
          ? (isVi ? 'Flash màn hình: Tắt' : 'Screen flash: Off')
          : (isVi ? 'Flash màn hình: Bật' : 'Screen flash: On');
    }
    return switch (_flashMode) {
      FlashMode.always => isVi ? 'Đèn flash: Bật' : 'Flash: On',
      FlashMode.auto => isVi ? 'Đèn flash: Tự động' : 'Flash: Auto',
      _ => isVi ? 'Đèn flash: Tắt' : 'Flash: Off',
    };
  }

  /// Kept strictly for `initialPreviewDraft` compatibility & automated tests.
  Widget _buildCompatibilityDraftView(JotlookThemeTokens tokens, bool isVi) {
    final draft = _previewDraft!;
    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              JotlookTopBar(
                left: StrokeIconButton(
                  icon: LucideIcons.x,
                  tooltip: isVi ? 'Đóng' : 'Close',
                  onTap: () => setState(() => _previewDraft = null),
                ),
                center: Text(
                  'Jotlook',
                  style: JotlookTypography.wordmark(tokens.textPrimary),
                ),
              ),
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 1.0,
                    child: ClipPath(
                      clipper: OrganicBlobClipper(draft.blobSpec),
                      child: draft.previewBytes != null
                          ? Image.memory(draft.previewBytes!, fit: BoxFit.cover)
                          : (File(draft.tempPhotoPath).existsSync()
                              ? Image.file(
                                  File(draft.tempPhotoPath),
                                  fit: BoxFit.cover,
                                )
                              : ColoredBox(color: tokens.surface)),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              JotlookTextField(
                controller: _draftCaptionCtrl,
                hintText: isVi ? 'Viết vài điều...' : 'Write a note...',
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: JotlookButton(
                      label: isVi ? 'Chụp lại' : 'Retake',
                      variant: JotlookButtonVariant.outline,
                      onPressed: () => setState(() => _previewDraft = null),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: JotlookButton(
                      label: isVi ? 'Lưu' : 'Save',
                      loading: _draftSaving,
                      onPressed: _draftSaving
                          ? null
                          : () async {
                              setState(() => _draftSaving = true);
                              final payload = CaptureJobPayload(
                                momentId: draft.momentId,
                                sourceTempPath: draft.tempPhotoPath,
                                targetSpaceId: draft.pinnedSpaceId,
                                localDate: draft.localDate,
                                capturedAtUtcMs: draft.capturedAt
                                    .toUtc()
                                    .millisecondsSinceEpoch,
                                blobSpecJson: draft.blobSpec.toJsonString(),
                                isFront: draft.isFront,
                                mirrorHorizontal: draft.mirrorHorizontal,
                                zoomRatio: draft.zoomRatio,
                                flashMode: draft.flashMode,
                                caption: _draftCaptionCtrl.text.trim(),
                              );
                              await _persistCaptureInBackground(payload);
                              if (mounted) {
                                setState(() {
                                  _draftSaving = false;
                                  _previewDraft = null;
                                });
                              }
                            },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Crisp borderless Calendar glyph displaying today's real day number (`1..31`),
/// with accessible >= 48 dp touch target.
class _TodayCalendarIconButton extends StatelessWidget {
  const _TodayCalendarIconButton({
    required this.day,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  final int day;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$tooltip $day',
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: CustomPaint(
                size: const Size(24, 24),
                painter: _CalendarDateGlyphPainter(color: color),
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 5.5),
                    child: Center(
                      child: Text(
                        '$day',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          color: color,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          height: 1.0,
                          fontFeatures: JotlookTypography.tabular,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CalendarDateGlyphPainter extends CustomPainter {
  const _CalendarDateGlyphPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(2.2, 4.2, size.width - 4.4, size.height - 6.0),
      const Radius.circular(5.0),
    );
    canvas.drawRRect(body, stroke);
    // Top pins
    canvas.drawLine(
      Offset(size.width * 0.32, 1.8),
      Offset(size.width * 0.32, 5.2),
      stroke,
    );
    canvas.drawLine(
      Offset(size.width * 0.68, 1.8),
      Offset(size.width * 0.68, 5.2),
      stroke,
    );
    // Header separator
    canvas.drawLine(
      Offset(2.5, 8.8),
      Offset(size.width - 2.5, 8.8),
      Paint()
        ..color = color.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant _CalendarDateGlyphPainter oldDelegate) =>
      oldDelegate.color != color;
}
