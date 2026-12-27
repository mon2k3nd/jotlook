import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../security/memory_access_policy.dart';
import '../../services/media_storage_service.dart';
import 'jotlook_widgets.dart';

/// Hardware-decoded center-crop local video player backed by
/// [JotlookNativeVideoView] (`TextureView` + `MediaPlayer`).
///
/// Renders [coverRelativePath] underneath so there is never a black frame
/// while the hardware decoder primes its first frame.
class LivingVideoPlayer extends StatefulWidget {
  const LivingVideoPlayer({
    super.key,
    required this.relativeVideoPath,
    required this.coverRelativePath,
    this.muted = true,
    this.looping = true,
    this.playing = true,
    this.onCompleted,
    this.onReady,
  });

  final String relativeVideoPath;
  final String coverRelativePath;
  final bool muted;
  final bool looping;
  final bool playing;
  final VoidCallback? onCompleted;
  final VoidCallback? onReady;

  @override
  State<LivingVideoPlayer> createState() => _LivingVideoPlayerState();
}

class _LivingVideoPlayerState extends State<LivingVideoPlayer>
    with WidgetsBindingObserver {
  MethodChannel? _channel;
  String? _resolvedAbsPath;
  bool _videoReady = false;
  bool _hasError = false;

  bool get _shouldPlayNow =>
      widget.playing && !appPrivacySuspendedNotifier.value;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    appPrivacySuspendedNotifier.addListener(_syncPlaybackGuard);
    _resolvePath();
  }

  void _syncPlaybackGuard() {
    final ch = _channel;
    if (ch == null) return;
    unawaited(
      ch
          .invokeMethod<void>(_shouldPlayNow ? 'play' : 'pause')
          .catchError((_) {}),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      unawaited(
        _channel?.invokeMethod<void>('pause').catchError((_) {}),
      );
    } else if (state == AppLifecycleState.resumed) {
      _syncPlaybackGuard();
    }
  }

  Future<void> _resolvePath() async {
    final abs = await MediaStorageService.instance
        .resolveAbsolutePath(widget.relativeVideoPath);
    if (!mounted) return;
    if (abs.isEmpty || !File(abs).existsSync()) {
      setState(() {
        _resolvedAbsPath = null;
        _hasError = true;
      });
      return;
    }
    setState(() {
      _resolvedAbsPath = abs;
      _hasError = false;
    });
  }

  @override
  void didUpdateWidget(covariant LivingVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.relativeVideoPath != widget.relativeVideoPath) {
      setState(() {
        _videoReady = false;
        _hasError = false;
      });
      unawaited(_reloadNewVideo());
      return;
    }
    if (oldWidget.muted != widget.muted) {
      unawaited(
        _channel
            ?.invokeMethod<void>('setMuted', {'muted': widget.muted})
            .catchError((_) {}),
      );
    }
    if (oldWidget.playing != widget.playing) {
      _syncPlaybackGuard();
    }
  }

  Future<void> _reloadNewVideo() async {
    final abs = await MediaStorageService.instance
        .resolveAbsolutePath(widget.relativeVideoPath);
    if (!mounted) return;
    if (abs.isEmpty || !File(abs).existsSync()) {
      setState(() {
        _resolvedAbsPath = null;
        _hasError = true;
      });
      return;
    }
    if (_channel != null) {
      _resolvedAbsPath = abs;
      unawaited(
        _channel!.invokeMethod<void>('loadFile', {
          'filePath': abs,
          'muted': widget.muted,
          'looping': widget.looping,
          'autoPlay': _shouldPlayNow,
        }).catchError((_) {}),
      );
    } else {
      setState(() {
        _resolvedAbsPath = abs;
        _hasError = false;
      });
    }
  }

  void _onPlatformViewCreated(int viewId) {
    final ch = MethodChannel('com.phd.jotlook/native_video_view_$viewId');
    _channel = ch;
    ch.setMethodCallHandler((call) async {
      if (!mounted) return;
      if (call.method == 'onReady') {
        if (!_videoReady) {
          setState(() => _videoReady = true);
        }
        widget.onReady?.call();
      } else if (call.method == 'onCompleted') {
        widget.onCompleted?.call();
      } else if (call.method == 'onError') {
        if (!_hasError) {
          setState(() {
            _hasError = true;
            _videoReady = false;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    appPrivacySuspendedNotifier.removeListener(_syncPlaybackGuard);
    WidgetsBinding.instance.removeObserver(this);
    _channel?.setMethodCallHandler(null);
    _channel = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final abs = _resolvedAbsPath;
    final canMountNative =
        Platform.isAndroid && abs != null && !_hasError;

    return Stack(
      fit: StackFit.expand,
      children: [
        RelativeImage(
          relativePath: widget.coverRelativePath,
          fit: BoxFit.cover,
        ),
        if (canMountNative)
          AnimatedOpacity(
            duration: const Duration(milliseconds: 160),
            opacity: _videoReady ? 1.0 : 0.0,
            child: IgnorePointer(
              child: AndroidView(
                viewType: 'com.phd.jotlook/native_video_view',
                creationParams: {
                  'filePath': abs,
                  'muted': widget.muted,
                  'looping': widget.looping,
                  'autoPlay': _shouldPlayNow,
                },
                creationParamsCodec: const StandardMessageCodec(),
                onPlatformViewCreated: _onPlatformViewCreated,
              ),
            ),
          ),
      ],
    );
  }
}
