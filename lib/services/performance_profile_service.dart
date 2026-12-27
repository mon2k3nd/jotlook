import 'package:material_ui/material_ui.dart';

/// Adaptive performance configuration (V2 Section 26 & T41).
/// Scales physics, bubbles, blur, thumbnail resolution, and background analysis
/// gracefully across budget phones, mid-range devices, and flagships.
enum PerformanceTierMode {
  automatic,
  low,
  balanced,
  high,
  batterySaver,
}

@immutable
class PerformanceBudget {
  const PerformanceBudget({
    required this.effectiveTier,
    required this.maxCameraBubbles,
    required this.oceanVisibleDropCap,
    required this.enableBubblePhysics,
    required this.enableBlurEffects,
    required this.enableGyroscope,
    required this.thumbnailCacheWidth,
    required this.allowBackgroundAnalysis,
    required this.allow4kVideoExport,
  });

  final PerformanceTierMode effectiveTier;
  final int maxCameraBubbles;
  final int oceanVisibleDropCap;
  final bool enableBubblePhysics;
  final bool enableBlurEffects;
  final bool enableGyroscope;
  final int thumbnailCacheWidth;
  final bool allowBackgroundAnalysis;
  final bool allow4kVideoExport;
}

class PerformanceProfileService {
  const PerformanceProfileService._();

  /// Computes runtime [PerformanceBudget] based on user preference, system
  /// Reduce Motion, thermal/frame-time telemetry, and memory budget.
  static PerformanceBudget resolve({
    required PerformanceTierMode mode,
    bool reduceMotion = false,
    bool thermalThrottled = false,
    double p95FrameTimeMs = 16.0,
    int? userBubbleCap,
  }) {
    PerformanceTierMode resolved = mode;
    if (mode == PerformanceTierMode.automatic) {
      if (thermalThrottled || p95FrameTimeMs > 28.0) {
        resolved = PerformanceTierMode.low;
      } else if (p95FrameTimeMs > 19.0) {
        resolved = PerformanceTierMode.balanced;
      } else {
        resolved = PerformanceTierMode.high;
      }
    }

    if (reduceMotion && resolved == PerformanceTierMode.high) {
      resolved = PerformanceTierMode.balanced;
    }

    return switch (resolved) {
      PerformanceTierMode.batterySaver => PerformanceBudget(
          effectiveTier: resolved,
          maxCameraBubbles: (userBubbleCap ?? 2).clamp(1, 2),
          oceanVisibleDropCap: 24,
          enableBubblePhysics: false,
          enableBlurEffects: false,
          enableGyroscope: false,
          thumbnailCacheWidth: 240,
          allowBackgroundAnalysis: false,
          allow4kVideoExport: false,
        ),
      PerformanceTierMode.low => PerformanceBudget(
          effectiveTier: resolved,
          maxCameraBubbles: (userBubbleCap ?? 2).clamp(1, 3),
          oceanVisibleDropCap: 36,
          enableBubblePhysics: !reduceMotion,
          enableBlurEffects: false,
          enableGyroscope: false,
          thumbnailCacheWidth: 320,
          allowBackgroundAnalysis: false,
          allow4kVideoExport: false,
        ),
      PerformanceTierMode.balanced => PerformanceBudget(
          effectiveTier: resolved,
          maxCameraBubbles: (userBubbleCap ?? 3).clamp(1, 4),
          oceanVisibleDropCap: 64,
          enableBubblePhysics: !reduceMotion,
          enableBlurEffects: true,
          enableGyroscope: !reduceMotion,
          thumbnailCacheWidth: 420,
          allowBackgroundAnalysis: true,
          allow4kVideoExport: false,
        ),
      PerformanceTierMode.high || PerformanceTierMode.automatic => PerformanceBudget(
          effectiveTier: PerformanceTierMode.high,
          maxCameraBubbles: (userBubbleCap ?? 3).clamp(1, 5),
          oceanVisibleDropCap: 96,
          enableBubblePhysics: !reduceMotion,
          enableBlurEffects: true,
          enableGyroscope: !reduceMotion,
          thumbnailCacheWidth: 540,
          allowBackgroundAnalysis: true,
          allow4kVideoExport: true,
        ),
    };
  }
}
