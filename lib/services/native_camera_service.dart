import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

class NativeCameraBindResult {
  const NativeCameraBindResult({
    required this.minZoom,
    required this.maxZoom,
    required this.appliedZoom,
    required this.hasFlash,
    required this.canSwitchCamera,
    required this.sensorRotationDegrees,
    required this.minEv,
    required this.maxEv,
    this.rollingLiveActive = false,
  });

  final double minZoom;
  final double maxZoom;
  final double appliedZoom;
  final bool hasFlash;
  final bool canSwitchCamera;
  final int sensorRotationDegrees;
  final int minEv;
  final int maxEv;
  final bool rollingLiveActive;

  bool get supportsExposure => maxEv > minEv;
}

class NativeRollingLiveResult {
  const NativeRollingLiveResult({
    required this.momentId,
    required this.outputPath,
    required this.durationMs,
    required this.success,
  });

  final String momentId;
  final String outputPath;
  final int durationMs;
  final bool success;
}

class NativeVideoClipResult {
  const NativeVideoClipResult({
    required this.outputPath,
    required this.coverPath,
    required this.hasError,
    required this.durationMs,
  });

  final String outputPath;
  final String? coverPath;
  final bool hasError;
  final int durationMs;
}

/// Direct Kotlin CameraX bridge so preview initialization, focus, VSync zoom,
/// rapid-fire photo capture, and 1-tap 3s Live Clips run natively.
class NativeCameraService {
  NativeCameraService._();
  static final NativeCameraService instance = NativeCameraService._();

  static const MethodChannel _ch =
      MethodChannel('com.phd.jotlook/native_camera');

  void Function(double zoom)? onNativeZoomChanged;
  void Function(double minZoom, double maxZoom)? onZoomRangeChanged;
  void Function(double tx, double ty)? onTiltChanged;
  void Function()? onVolumeShutterPressed;
  void Function()? onVideoClipStarted;
  void Function(NativeVideoClipResult result)? onVideoClipFinalized;
  void Function(NativeRollingLiveResult result)? onRollingLivePhotoReady;
  bool _handlerRegistered = false;

  bool _zoomInFlight = false;
  double? _pendingZoom;
  double? _lastSentZoom;
  int _zoomGen = 0;

  void _resetZoom([double? applied]) {
    _zoomGen++;
    _zoomInFlight = false;
    _pendingZoom = null;
    _lastSentZoom = applied;
  }

  void ensureHandlerRegistered() {
    if (_handlerRegistered || !Platform.isAndroid) return;
    _handlerRegistered = true;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'onNativeZoomChanged') {
        final z = call.arguments;
        if (z is num) onNativeZoomChanged?.call(z.toDouble());
      } else if (call.method == 'onZoomRangeChanged') {
        final args = call.arguments;
        if (args is Map) {
          final minZ = (args['minZoom'] as num?)?.toDouble();
          final maxZ = (args['maxZoom'] as num?)?.toDouble();
          if (minZ != null && maxZ != null && minZ > 0) {
            onZoomRangeChanged?.call(minZ, maxZ);
          }
        }
      } else if (call.method == 'onTiltChanged') {
        final args = call.arguments;
        if (args is Map) {
          final tx = (args['tx'] as num?)?.toDouble();
          final ty = (args['ty'] as num?)?.toDouble();
          if (tx != null && ty != null) {
            onTiltChanged?.call(tx, ty);
          }
        }
      } else if (call.method == 'onVolumeShutterPressed') {
        onVolumeShutterPressed?.call();
      } else if (call.method == 'onVideoClipStarted') {
        onVideoClipStarted?.call();
      } else if (call.method == 'onVideoClipFinalized') {
        final args = call.arguments;
        if (args is Map) {
          onVideoClipFinalized?.call(
            NativeVideoClipResult(
              outputPath: args['outputPath'] as String? ?? '',
              coverPath: args['coverPath'] as String?,
              hasError: args['hasError'] as bool? ?? true,
              durationMs: (args['durationMs'] as num?)?.toInt() ?? 0,
            ),
          );
        }
      } else if (call.method == 'onRollingLivePhotoReady') {
        final args = call.arguments;
        if (args is Map) {
          onRollingLivePhotoReady?.call(
            NativeRollingLiveResult(
              momentId: args['momentId'] as String? ?? '',
              outputPath: args['outputPath'] as String? ?? '',
              durationMs: (args['durationMs'] as num?)?.toInt() ?? 0,
              success: args['success'] as bool? ?? false,
            ),
          );
        }
      }
    });
  }

  Future<NativeCameraBindResult?> bindCamera({
    required bool isFront,
    double initialZoom = 1.0,
    String flashMode = 'off',
    bool freezeFrame = false,
    bool enableVideoMode = false,
    bool enableRollingLive = false,
    bool mirrorFront = true,
    String filmLookKey = 'original',
  }) async {
    ensureHandlerRegistered();
    _resetZoom();
    final raw = await _ch.invokeMapMethod<String, dynamic>('bindCamera', {
      'isFront': isFront,
      'initialZoom': initialZoom,
      'flashMode': flashMode,
      'freezeFrame': freezeFrame,
      'enableVideoMode': enableVideoMode,
      'enableRollingLive': enableRollingLive,
      'mirrorFront': mirrorFront,
      'filmLookKey': filmLookKey,
    });
    if (raw == null) return null;
    final res = NativeCameraBindResult(
      minZoom: (raw['minZoom'] as num?)?.toDouble() ?? 1.0,
      maxZoom: (raw['maxZoom'] as num?)?.toDouble() ?? 4.0,
      appliedZoom: (raw['appliedZoom'] as num?)?.toDouble() ?? 1.0,
      hasFlash: raw['hasFlash'] as bool? ?? false,
      canSwitchCamera: raw['canSwitchCamera'] as bool? ?? true,
      sensorRotationDegrees:
          (raw['sensorRotationDegrees'] as num?)?.toInt() ?? 90,
      minEv: (raw['minEv'] as num?)?.toInt() ?? 0,
      maxEv: (raw['maxEv'] as num?)?.toInt() ?? 0,
      rollingLiveActive: raw['rollingLiveActive'] as bool? ?? false,
    );
    _resetZoom(res.appliedZoom);
    return res;
  }

  Future<void> setLiveCaptureConfig({
    required bool mirrorFront,
    required String filmLookKey,
  }) async {
    try {
      await _ch.invokeMethod<void>('setLiveCaptureConfig', {
        'mirrorFront': mirrorFront,
        'filmLookKey': filmLookKey,
      });
    } catch (_) {}
  }

  Future<bool> commitRollingLivePhoto({
    required String momentId,
    required String outputPath,
    int preMs = 1400,
    int postMs = 1000,
  }) async {
    try {
      final ok = await _ch.invokeMethod<bool>('commitRollingLivePhoto', {
        'momentId': momentId,
        'outputPath': outputPath,
        'preMs': preMs,
        'postMs': postMs,
      });
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  void setZoomRatio(double zoom) {
    if (!zoom.isFinite) return;
    if (!_zoomInFlight &&
        _lastSentZoom != null &&
        (zoom - _lastSentZoom!).abs() < 0.0005) {
      return;
    }
    if (_zoomInFlight) {
      _pendingZoom = zoom;
      return;
    }
    _dispatchZoom(zoom);
  }

  void _dispatchZoom(double zoom) {
    final gen = _zoomGen;
    _zoomInFlight = true;
    _lastSentZoom = zoom;
    unawaited(
      _ch.invokeMethod<void>('setZoomRatio', {'zoom': zoom}).then(
        (_) => _onZoomDone(gen),
        onError: (_) => _onZoomDone(gen),
      ),
    );
  }

  void _onZoomDone(int gen) {
    if (gen != _zoomGen) return;
    _zoomInFlight = false;
    final next = _pendingZoom;
    _pendingZoom = null;
    if (next != null &&
        (_lastSentZoom == null || (next - _lastSentZoom!).abs() >= 0.0005)) {
      _dispatchZoom(next);
    }
  }

  void animateZoomTo(double zoom, {int durationMs = 200}) {
    if (!zoom.isFinite) return;
    _pendingZoom = null;
    _lastSentZoom = null;
    unawaited(
      _ch.invokeMethod<void>('animateZoomTo', {
        'zoom': zoom,
        'durationMs': durationMs,
      }).catchError((_) {}),
    );
  }

  Future<void> setFlashMode(String mode) async {
    try {
      await _ch.invokeMethod<void>('setFlashMode', {'mode': mode});
    } catch (_) {}
  }

  Future<void> setFocusPoint(double nx, double ny) async {
    try {
      await _ch.invokeMethod<void>('setFocusPoint', {'nx': nx, 'ny': ny});
    } catch (_) {}
  }

  /// Sets normalized exposure compensation in [-1.0, 1.0].
  void setExposureNormalized(double ev) {
    if (!ev.isFinite) return;
    unawaited(
      _ch.invokeMethod<void>(
        'setExposureNormalized',
        {'ev': ev.clamp(-1.0, 1.0)},
      ).catchError((_) {}),
    );
  }

  Future<void> setVolumeShutterEnabled(bool enabled) async {
    try {
      await _ch.invokeMethod<void>(
        'setVolumeShutterEnabled',
        {'enabled': enabled},
      );
    } catch (_) {}
  }

  /// Grabs an instant (~10ms) 1:1 square JPEG thumbnail directly from the live
  /// TextureView bitmap so liquid pinch-off starts with 0ms perceived latency!
  Future<Uint8List?> capturePreviewSnapshot() async {
    try {
      return await _ch.invokeMethod<Uint8List>('capturePreviewSnapshot');
    } catch (_) {
      return null;
    }
  }

  Future<String?> takePicture() => _ch.invokeMethod<String>('takePicture');

  Future<bool> startVideoClip({
    required String outputPath,
    bool withAudio = true,
  }) async {
    try {
      final ok = await _ch.invokeMethod<bool>('startVideoClip', {
        'outputPath': outputPath,
        'withAudio': withAudio,
      });
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> stopVideoClip() async {
    try {
      final ok = await _ch.invokeMethod<bool>('stopVideoClip');
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> unbindAll() async {
    _resetZoom();
    try {
      await _ch.invokeMethod<void>('unbindAll');
    } catch (_) {}
  }
}
