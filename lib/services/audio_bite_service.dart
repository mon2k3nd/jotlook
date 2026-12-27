import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';

import 'media_storage_service.dart';

/// Manages tiny ~28 KB offline 4–5 second ambient sound bites attached to
/// Jotlook photo moments (zero third-party native audio bloat).
class AudioBiteService {
  AudioBiteService._() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onPlaybackCompleted') {
        playingMomentId.value = null;
      }
    });
  }

  static final AudioBiteService instance = AudioBiteService._();
  static const MethodChannel _channel = MethodChannel('com.phd.jotlook/audio');

  /// Standard ambient sound-bite capture duration (V2 Section 17: 5.0 seconds;
  /// legacy 4.5s clips remain fully playable and restorable).
  static const Duration defaultCaptureDuration = Duration(seconds: 5);

  /// Currently playing moment ID (`null` when silent).
  final ValueNotifier<String?> playingMomentId = ValueNotifier<String?>(null);

  /// True while actively recording an ambient sound bite.
  final ValueNotifier<bool> isRecording = ValueNotifier<bool>(false);

  /// Live smoothed normalized microphone amplitude (`0.0..1.0`) while recording.
  final ValueNotifier<double> recordingAmplitude = ValueNotifier<double>(0.0);

  String? _activeRecordingRelativePath;
  Timer? _amplitudePollTimer;

  bool get isSupported => Platform.isAndroid || Platform.isIOS;

  void _startAmplitudePolling() {
    _amplitudePollTimer?.cancel();
    recordingAmplitude.value = 0.0;
    _amplitudePollTimer = Timer.periodic(
      const Duration(milliseconds: 65),
      (_) async {
        if (!isRecording.value) {
          _stopAmplitudePolling();
          return;
        }
        try {
          final raw =
              await _channel.invokeMethod<double>('getAmplitude') ?? 0.0;
          if (!isRecording.value) return;
          final clamped = raw.clamp(0.0, 1.0);
          // Smooth fast-attack / gentle-release envelope for organic breathing
          final prev = recordingAmplitude.value;
          recordingAmplitude.value = clamped > prev
              ? prev + (clamped - prev) * 0.62
              : prev + (clamped - prev) * 0.28;
        } catch (_) {}
      },
    );
  }

  void _stopAmplitudePolling() {
    _amplitudePollTimer?.cancel();
    _amplitudePollTimer = null;
    if (recordingAmplitude.value != 0.0) {
      recordingAmplitude.value = 0.0;
    }
  }

  Future<bool> ensureMicPermission({bool requestIfDenied = true}) async {
    if (!isSupported) return false;
    var status = await Permission.microphone.status;
    if (status.isGranted) return true;
    if (!requestIfDenied) return false;
    status = await Permission.microphone.request();
    return status.isGranted;
  }

  /// Starts recording an AAC `.m4a` ambient sound bite for [momentId].
  /// Returns the relative path (`audio/<momentId>.m4a`) if recording started.
  Future<String?> startRecording(String momentId) async {
    if (!isSupported) return null;
    final granted = await ensureMicPermission(requestIfDenied: true);
    if (!granted) return null;

    await stopPlayback();
    await MediaStorageService.instance.ensureDirectories();
    final docs = await MediaStorageService.instance.getDocsDir();
    final relPath = 'audio/$momentId.m4a';
    final absPath = p.join(docs.path, 'audio', '$momentId.m4a');

    try {
      final ok = await _channel.invokeMethod<bool>(
        'startRecording',
        {'outputPath': absPath},
      );
      if (ok == true) {
        _activeRecordingRelativePath = relPath;
        isRecording.value = true;
        _startAmplitudePolling();
        return relPath;
      }
    } catch (_) {}
    return null;
  }

  /// Stops active recording and returns the saved relative audio path if valid.
  Future<String?> stopRecording() async {
    if (!isRecording.value) return null;
    final rel = _activeRecordingRelativePath;
    _activeRecordingRelativePath = null;
    isRecording.value = false;
    _stopAmplitudePolling();
    try {
      final savedAbs = await _channel.invokeMethod<String>('stopRecording');
      if (savedAbs != null && savedAbs.isNotEmpty) {
        return rel;
      }
    } catch (_) {}
    return null;
  }

  /// Toggles playback for a moment's ambient sound bite.
  Future<void> togglePlayback({
    required String momentId,
    required String relativeAudioPath,
  }) async {
    if (!isSupported) return;
    if (playingMomentId.value == momentId) {
      await stopPlayback();
      return;
    }
    await stopPlayback();
    try {
      final absPath = await MediaStorageService.instance
          .resolveAbsolutePath(relativeAudioPath);
      if (!await File(absPath).exists()) return;
      final ok = await _channel.invokeMethod<bool>(
        'playFile',
        {'filePath': absPath},
      );
      if (ok == true) {
        playingMomentId.value = momentId;
      }
    } catch (_) {
      playingMomentId.value = null;
    }
  }

  Future<void> stopPlayback() async {
    if (playingMomentId.value != null) {
      playingMomentId.value = null;
    }
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('stopPlayback');
    } catch (_) {}
  }
}
