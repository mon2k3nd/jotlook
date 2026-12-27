import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Synthesized tactile mechanical foley sounds on Android (shutter click,
/// reel stop clunk, wax-seal crack, paper tap). Respects device silent mode.
class TactileSfxService {
  TactileSfxService._();
  static final TactileSfxService instance = TactileSfxService._();

  static const MethodChannel _ch = MethodChannel('com.phd.jotlook/sfx');

  void playShutter() => _play('shutter');
  void playReelStop() => _play('reelStop');
  void playWaxCrack() => _play('waxCrack');
  void playPaperTap() => _play('paperTap');

  void _play(String kind) {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    unawaited(
      _ch.invokeMethod<void>('play', {'kind': kind}).catchError((_) {}),
    );
  }
}
