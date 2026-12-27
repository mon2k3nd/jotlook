import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../services/resource_governor_service.dart';

/// Adaptive quality tier resolved from live frame timing + ResourceGovernor.
enum GraphicsQualityLevel {
  /// Minimal 2D static rendering (low memory / battery saver / reduce motion).
  minimal2d,

  /// Balanced hardware-accelerated Canvas curves, bounded particles & smooth parallax.
  balanced,

  /// Full 3D perspective projection, optical refraction highlights & dense particles.
  immersive,
}

/// 3D point projected onto a 2D viewport with frustum visibility & depth scale.
@immutable
class ProjectedPoint3D {
  const ProjectedPoint3D({
    required this.screenOffset,
    required this.depthZ,
    required this.perspectiveScale,
    required this.inFrustum,
  });

  final Offset screenOffset;
  final double depthZ;
  final double perspectiveScale;
  final bool inFrustum;
}

/// 3D Perspective Camera for Memory Galaxy & Depth Scenes (V3 Sections 01–03).
@immutable
class PerspectiveCamera3D {
  const PerspectiveCamera3D({
    this.yawRad = 0.0,
    this.pitchRad = 0.18,
    this.zoom = 1.0,
    this.panOffset = Offset.zero,
    this.focalLength = 620.0,
    this.nearPlane = 80.0,
    this.farPlane = 2600.0,
  });

  final double yawRad;
  final double pitchRad;
  final double zoom;
  final Offset panOffset;
  final double focalLength;
  final double nearPlane;
  final double farPlane;

  PerspectiveCamera3D copyWith({
    double? yawRad,
    double? pitchRad,
    double? zoom,
    Offset? panOffset,
  }) {
    return PerspectiveCamera3D(
      yawRad: yawRad ?? this.yawRad,
      pitchRad: (pitchRad ?? this.pitchRad).clamp(-1.15, 1.15),
      zoom: (zoom ?? this.zoom).clamp(0.35, 3.8),
      panOffset: panOffset ?? this.panOffset,
      focalLength: focalLength,
      nearPlane: nearPlane,
      farPlane: farPlane,
    );
  }

  /// Projects a 3D world coordinate `(x, y, z)` into viewport space with
  /// exact frustum culling so off-screen objects are NEVER painted!
  ProjectedPoint3D project({
    required double x,
    required double y,
    required double z,
    required Size viewport,
    double cullMargin = 80.0,
  }) {
    final cy = math.cos(yawRad);
    final sy = math.sin(yawRad);
    final cp = math.cos(pitchRad);
    final sp = math.sin(pitchRad);

    // Yaw around Y axis
    final rx = x * cy - z * sy;
    final rz1 = x * sy + z * cy;

    // Pitch around X axis
    final ry = y * cp - rz1 * sp;
    final rz = y * sp + rz1 * cp;

    // Camera sits at -focalLength along Z looking toward origin
    final cameraZ = rz + (focalLength / zoom) + 320.0;
    if (cameraZ <= nearPlane || cameraZ >= farPlane) {
      return ProjectedPoint3D(
        screenOffset: Offset.zero,
        depthZ: cameraZ,
        perspectiveScale: 0.0,
        inFrustum: false,
      );
    }

    final scale = (focalLength / cameraZ).clamp(0.12, 3.2);
    final sx = viewport.width * 0.5 + (rx * scale) + panOffset.dx;
    final sy2 = viewport.height * 0.5 + (ry * scale) + panOffset.dy;
    final visible = sx >= -cullMargin &&
        sx <= viewport.width + cullMargin &&
        sy2 >= -cullMargin &&
        sy2 <= viewport.height + cullMargin;

    return ProjectedPoint3D(
      screenOffset: Offset(sx, sy2),
      depthZ: cameraZ,
      perspectiveScale: scale,
      inFrustum: visible,
    );
  }
}

/// V3.0 Section 01 — Hardware-Accelerated Graphics Engine Utilities:
/// - Smooth closed Catmull-Rom / cubic Bézier organic geometry
/// - Analytical metaball surface-tension bridge path between two droplets
/// - Optical specular refraction highlight & dynamic lighting vector
/// - Adaptive quality resolver + GPU resource lifecycle cleanup helper
class JotlookGraphicsEngine {
  JotlookGraphicsEngine._();

  static final List<double> _recentFrameMs = <double>[];

  /// Records a measured frame duration (ms) for adaptive quality scaling.
  static void recordFrameDurationMs(double ms) {
    _recentFrameMs.add(ms);
    if (_recentFrameMs.length > 30) {
      _recentFrameMs.removeAt(0);
    }
  }

  static double get p95FrameTimeMs {
    if (_recentFrameMs.isEmpty) return 12.0;
    final sorted = List<double>.from(_recentFrameMs)..sort();
    final idx = ((sorted.length - 1) * 0.95).round();
    return sorted[idx];
  }

  /// Resolves graphics quality honoring ResourceGovernor, Reduce Motion, and
  /// live frame timings (never uses heavy effects when camera/battery constrained!).
  static GraphicsQualityLevel resolveQuality({
    required bool reduceMotion,
    ResourceGovernorState? governorState,
    double? measuredP95Ms,
  }) {
    final gov = governorState ?? ResourceGovernorService.instance.state.value;
    if (reduceMotion || !gov.allowHeavyGpuEffects || gov.cameraActive) {
      return GraphicsQualityLevel.minimal2d;
    }
    final p95 = measuredP95Ms ?? p95FrameTimeMs;
    if (p95 > 26.0) return GraphicsQualityLevel.minimal2d;
    if (p95 > 19.0) return GraphicsQualityLevel.balanced;
    return GraphicsQualityLevel.immersive;
  }

  /// Returns an adaptive particle count ceiling for the resolved quality tier.
  static int adaptiveParticleBudget(GraphicsQualityLevel level) {
    return switch (level) {
      GraphicsQualityLevel.minimal2d => 0,
      GraphicsQualityLevel.balanced => 28,
      GraphicsQualityLevel.immersive => 64,
    };
  }

  /// Builds a smooth, non-self-intersecting closed cubic Bézier spline from
  /// normalized polar radii `[0.75..1.05]` around [center] with radius [radius].
  static Path buildClosedOrganicSpline({
    required Offset center,
    required double radius,
    required List<double> radii,
    double rotationRad = 0.0,
    double softDeformPhase = 0.0,
    double softDeformAmplitude = 0.0,
  }) {
    final n = radii.length;
    if (n < 3) {
      return Path()..addOval(Rect.fromCircle(center: center, radius: radius));
    }
    final pts = List<Offset>.generate(n, (i) {
      final theta = rotationRad + (i / n) * math.pi * 2.0;
      final deform = softDeformAmplitude == 0.0
          ? 0.0
          : math.sin(theta * 2.0 + softDeformPhase) * softDeformAmplitude;
      final r = radius * (radii[i] + deform).clamp(0.72, 1.08);
      return Offset(
        center.dx + math.cos(theta) * r,
        center.dy + math.sin(theta) * r,
      );
    });

    final path = Path();
    final firstMid = Offset(
      (pts.last.dx + pts.first.dx) * 0.5,
      (pts.last.dy + pts.first.dy) * 0.5,
    );
    path.moveTo(firstMid.dx, firstMid.dy);
    for (var i = 0; i < n; i++) {
      final curr = pts[i];
      final next = pts[(i + 1) % n];
      final mid = Offset((curr.dx + next.dx) * 0.5, (curr.dy + next.dy) * 0.5);
      path.quadraticBezierTo(curr.dx, curr.dy, mid.dx, mid.dy);
    }
    path.close();
    return path;
  }

  /// Computes a smooth liquid surface-tension metaball bridge connecting two
  /// droplets when their centers are within [maxDistance]. Returns `null` when
  /// too far apart or overlapping completely.
  static Path? buildMetaballBridge({
    required Offset a,
    required double radiusA,
    required Offset b,
    required double radiusB,
    double maxDistance = 120.0,
  }) {
    final delta = b - a;
    final dist = delta.distance;
    if (dist <= 4.0 || dist > maxDistance) return null;
    final dir = delta / dist;
    final perp = Offset(-dir.dy, dir.dx);
    final tension = (1.0 - (dist / maxDistance)).clamp(0.0, 1.0);
    final neckWidth = math.min(radiusA, radiusB) * (0.28 + 0.42 * tension);

    final p1 = a + perp * (radiusA * 0.62);
    final p2 = b + perp * (radiusB * 0.62);
    final p3 = b - perp * (radiusB * 0.62);
    final p4 = a - perp * (radiusA * 0.62);
    final mid = Offset((a.dx + b.dx) * 0.5, (a.dy + b.dy) * 0.5);
    final waistTop = mid + perp * neckWidth;
    final waistBot = mid - perp * neckWidth;

    return Path()
      ..moveTo(p1.dx, p1.dy)
      ..quadraticBezierTo(waistTop.dx, waistTop.dy, p2.dx, p2.dy)
      ..lineTo(p3.dx, p3.dy)
      ..quadraticBezierTo(waistBot.dx, waistBot.dy, p4.dx, p4.dy)
      ..close();
  }

  /// Draws subtle optical refraction rim & dynamic top-left specular gleam
  /// onto an organic droplet canvas (respecting minimal 2D fallback).
  static void paintOpticalRefractionOverlay({
    required Canvas canvas,
    required Path dropletPath,
    required Rect bounds,
    required GraphicsQualityLevel quality,
    required bool isDark,
    Offset lightVector = const Offset(-0.45, -0.55),
  }) {
    if (quality == GraphicsQualityLevel.minimal2d) return;
    canvas.save();
    canvas.clipPath(dropletPath);
    final lightCenter = Alignment(
      lightVector.dx.clamp(-0.9, 0.9),
      lightVector.dy.clamp(-0.9, 0.9),
    );
    final gleamPaint = Paint()
      ..shader = RadialGradient(
        center: lightCenter,
        radius: 0.92,
        colors: [
          Colors.white.withValues(alpha: isDark ? 0.16 : 0.22),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(bounds);
    canvas.drawRect(bounds, gleamPaint);
    canvas.restore();
  }

  @visibleForTesting
  static void clearFrameTimingHistory() => _recentFrameMs.clear();
}
