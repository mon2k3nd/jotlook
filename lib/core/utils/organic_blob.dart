import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';

/// Wraps any angle in radians into [-pi, pi].
double wrapAngleRad(double angle) {
  var a = (angle + math.pi) % (2.0 * math.pi);
  if (a < 0) a += 2.0 * math.pi;
  return a - math.pi;
}

/// Parameters describing an organic near-circular droplet silhouette.
///
/// V5 specification: 8 anchor points with continuous cubic Bézier tangents
/// whose radius oscillates by 5–12% via frequency-2 and frequency-3 waves
/// anchored to a deterministic integer [seed], normalized to prevent clipping
/// or self-intersection and persisted in SQLite so the moment keeps its exact
/// captured shape on replay.
class OrganicBlobSpec {
  const OrganicBlobSpec({
    required this.radialScales,
    required this.rotationRadians,
    required this.cornerRoundness,
    this.seed,
  });

  /// 8 (V5) to 10 (legacy) radial multipliers normalized inside [0.84, 0.97].
  final List<double> radialScales;

  /// Subtle rotation offset in radians.
  final double rotationRadians;

  /// Legacy squircle exponent influence (0.18..0.32); 0.0 for pure V5 8-point.
  final double cornerRoundness;

  /// Deterministic V5 seed persisted in `blob_spec_json`.
  final int? seed;

  /// Generates a deterministic V5 8-point harmonic blob with guaranteed
  /// 7.5–11.0% radial oscillation from frequency 2 & 3 waves, normalized
  /// cleanly inside `[0.845, 0.955]` with zero kinks or self-intersection.
  factory OrganicBlobSpec.fromSeed(int seed) {
    final rng = math.Random(seed);
    const count = 8;
    final targetSpan = 0.075 + rng.nextDouble() * 0.035; // exact 7.5% .. 11.0%
    final split = 0.54 + rng.nextDouble() * 0.16; // freq-2 dominant pebble flow
    final a2 = split;
    final a3 = 1.0 - split;
    final phi2 = rng.nextDouble() * math.pi * 2.0;
    final phi3 = rng.nextDouble() * math.pi * 2.0;
    final rotation = (rng.nextDouble() - 0.5) * 0.36;

    final raw = List<double>.generate(count, (i) {
      final theta = (2.0 * math.pi * i / count) + rotation;
      return a2 * math.cos(2.0 * theta + phi2) +
          a3 * math.cos(3.0 * theta + phi3);
    });

    final maxVal = raw.reduce(math.max);
    final minVal = raw.reduce(math.min);
    final rawRange = maxVal - minVal;
    const maxRadius = 0.955;
    final minRadius = (maxRadius - targetSpan).clamp(0.84, 0.89);

    final scales = List<double>.generate(count, (i) {
      final norm = rawRange > 1e-4 ? (raw[i] - minVal) / rawRange : 0.5;
      return (minRadius + norm * (maxRadius - minRadius)).clamp(0.84, 0.96);
    }, growable: false);

    return OrganicBlobSpec(
      radialScales: scales,
      rotationRadians: rotation,
      cornerRoundness: 0.0,
      seed: seed,
    );
  }

  factory OrganicBlobSpec.random([int? seed]) {
    final resolvedSeed = seed ??
        (DateTime.now().microsecondsSinceEpoch ^
            math.Random().nextInt(0x7fffffff));
    return OrganicBlobSpec.fromSeed(resolvedSeed);
  }

  /// Picks a fresh V5 seed guaranteed to differ noticeably from [previous]
  /// so the mother viewfinder morphs into a new silhouette after each capture.
  static OrganicBlobSpec nextDistinct(OrganicBlobSpec previous) {
    final baseRng = math.Random();
    for (var attempt = 0; attempt < 8; attempt++) {
      final candidateSeed =
          (DateTime.now().microsecondsSinceEpoch + attempt * 7919) ^
              baseRng.nextInt(0x7fffffff);
      if (candidateSeed == previous.seed) continue;
      final candidate = OrganicBlobSpec.fromSeed(candidateSeed);
      if (candidate.radialScales.length == previous.radialScales.length) {
        var diff = 0.0;
        for (var i = 0; i < candidate.radialScales.length; i++) {
          diff += (candidate.radialScales[i] - previous.radialScales[i]).abs();
        }
        if (diff >= 0.14) return candidate;
      } else {
        return candidate;
      }
    }
    return OrganicBlobSpec.fromSeed(
      (previous.seed ?? 1337) + 104729,
    );
  }

  /// Compact JSON serialization for SQLite & JPEG embedded metadata.
  String toJsonString() {
    return jsonEncode({
      if (seed != null) 'seed': seed,
      's': radialScales.map((v) => double.parse(v.toStringAsFixed(4))).toList(),
      'r': double.parse(rotationRadians.toStringAsFixed(4)),
      'c': double.parse(cornerRoundness.toStringAsFixed(4)),
    });
  }

  static OrganicBlobSpec? fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final seedVal = (decoded['seed'] as num?)?.toInt();
      final scalesRaw = decoded['s'];
      if (scalesRaw is! List || scalesRaw.length < 3) {
        return seedVal != null ? OrganicBlobSpec.fromSeed(seedVal) : null;
      }
      final scales = scalesRaw
          .map((e) => (e as num).toDouble().clamp(0.84, 1.02))
          .toList();
      final rot = (decoded['r'] as num?)?.toDouble() ?? 0.0;
      final round = (decoded['c'] as num?)?.toDouble() ?? 0.25;
      return OrganicBlobSpec(
        radialScales: scales,
        rotationRadians: rot,
        cornerRoundness: round,
        seed: seedVal,
      );
    } catch (_) {
      return null;
    }
  }

  static OrganicBlobSpec lerp(
    OrganicBlobSpec a,
    OrganicBlobSpec b,
    double t,
  ) {
    final count = math.min(a.radialScales.length, b.radialScales.length);
    final scales = List<double>.generate(
      count,
      (i) => a.radialScales[i] + (b.radialScales[i] - a.radialScales[i]) * t,
    );
    return OrganicBlobSpec(
      radialScales: scales,
      rotationRadians:
          a.rotationRadians + (b.rotationRadians - a.rotationRadians) * t,
      cornerRoundness:
          a.cornerRoundness + (b.cornerRoundness - a.cornerRoundness) * t,
      seed: t < 0.5 ? a.seed : b.seed,
    );
  }
}

/// Pure path builder converting radial squircle control points into a
/// smooth closed Catmull-Rom -> Cubic Bezier path, plus continuous polar
/// evaluators and deformable liquid droplet contours.
class OrganicBlobPathGenerator {
  const OrganicBlobPathGenerator._();

  /// Evaluates the continuous C1-smooth resting radius of [spec] at polar angle
  /// [theta] (0 = +X right, -pi/2 = -Y straight up) for a bounding half-size
  /// [half].
  ///
  /// Setting [dropletSoftness] in `[0, 1]` softly rounds squircle corners
  /// toward a surface-tension-balanced liquid droplet while preserving each
  /// moment's unique organic asymmetry.
  static double radiusAtAngle({
    required double theta,
    required double half,
    required OrganicBlobSpec spec,
    double dropletSoftness = 0.0,
  }) {
    final n = spec.radialScales.length;
    if (n < 3) return half * 0.90;

    final soft = dropletSoftness.clamp(0.0, 1.0);
    final cosT = math.cos(theta).abs();
    final sinT = math.sin(theta).abs();
    // Superellipse power: 3.2 (organic squircle) -> 2.12 (soft liquid droplet)
    final p = ui.lerpDouble(3.2, 2.12, soft)!;
    final squircleNorm = math.pow(
      math.pow(cosT, p) + math.pow(sinT, p),
      -1.0 / p,
    );
    final squircleWeight = ui.lerpDouble(0.35, 0.14, soft)!;
    final baseRadius =
        half * 0.96 * ((1.0 - squircleWeight) + squircleWeight * squircleNorm);

    // Periodic Catmull-Rom spline through spec.radialScales
    var rel = (theta - spec.rotationRadians) % (2.0 * math.pi);
    if (rel < 0) rel += 2.0 * math.pi;
    final scaled = rel * n / (2.0 * math.pi);
    final i1 = scaled.floor() % n;
    final u = scaled - scaled.floor();

    final s0 = spec.radialScales[(i1 - 1 + n) % n].clamp(0.84, 1.02);
    final s1 = spec.radialScales[i1].clamp(0.84, 1.02);
    final s2 = spec.radialScales[(i1 + 1) % n].clamp(0.84, 1.02);
    final s3 = spec.radialScales[(i1 + 2) % n].clamp(0.84, 1.02);

    final u2 = u * u;
    final u3 = u2 * u;
    final interpScale = 0.5 *
        ((2.0 * s1) +
            (-s0 + s2) * u +
            (2.0 * s0 - 5.0 * s1 + 4.0 * s2 - s3) * u2 +
            (-s0 + 3.0 * s1 - 3.0 * s2 + s3) * u3);

    // Soften radial variance slightly for surface-tension liquid droplets
    final balancedScale =
        ui.lerpDouble(interpScale, 0.92 + (interpScale - 0.92) * 0.62, soft)!;

    return baseRadius * balancedScale.clamp(0.83, 1.03);
  }

  /// Evaluates a point on the resting organic blob contour at polar angle
  /// [theta] relative to [center] and [half].
  static Offset pointAtAngle({
    required Offset center,
    required double half,
    required OrganicBlobSpec spec,
    required double theta,
    double dropletSoftness = 0.0,
  }) {
    final r = radiusAtAngle(
      theta: theta,
      half: half,
      spec: spec,
      dropletSoftness: dropletSoftness,
    );
    return Offset(center.dx + r * math.cos(theta), center.dy + r * math.sin(theta));
  }

  /// Evaluates the outward unit surface normal of the resting organic blob
  /// contour at polar angle [theta] via central finite difference.
  static Offset outwardNormalAtAngle({
    required double half,
    required OrganicBlobSpec spec,
    required double theta,
    double dropletSoftness = 0.0,
  }) {
    const eps = 0.015;
    final pMinus = pointAtAngle(
      center: Offset.zero,
      half: half,
      spec: spec,
      theta: theta - eps,
      dropletSoftness: dropletSoftness,
    );
    final pPlus = pointAtAngle(
      center: Offset.zero,
      half: half,
      spec: spec,
      theta: theta + eps,
      dropletSoftness: dropletSoftness,
    );
    final tangent = pPlus - pMinus;
    // In screen coords (Y down), increasing theta sweeps clockwise, so
    // outward normal is (tangent.dy, -tangent.dx).
    final raw = Offset(tangent.dy, -tangent.dx);
    final len = raw.distance;
    if (len < 1e-6) {
      return Offset(math.cos(theta), math.sin(theta));
    }
    return raw / len;
  }

  static List<Offset> computeControlPoints(Size size, OrganicBlobSpec spec) {
    final cx = size.width / 2.0;
    final cy = size.height / 2.0;
    final half = math.min(size.width, size.height) / 2.0;
    final n = spec.radialScales.length;
    final points = <Offset>[];
    final isPureV5Circle = spec.cornerRoundness <= 0.01 && n == 8;

    for (var i = 0; i < n; i++) {
      final theta = (2 * math.pi * i / n) + spec.rotationRadians;
      final double baseRadius;
      if (isPureV5Circle) {
        // Near-circular V5 organic frame (8 anchor points + continuous Bézier tangents)
        baseRadius = half * 0.985;
      } else {
        final cosT = math.cos(theta).abs();
        final sinT = math.sin(theta).abs();
        const p = 3.2;
        final squircleNorm = math.pow(
          math.pow(cosT, p) + math.pow(sinT, p),
          -1.0 / p,
        );
        baseRadius = half * 0.96 * (0.65 + 0.35 * squircleNorm);
      }
      final r = baseRadius * spec.radialScales[i].clamp(0.84, 1.00);
      points.add(Offset(cx + r * math.cos(theta), cy + r * math.sin(theta)));
    }
    return points;
  }

  static Path buildClosedCatmullRom(List<Offset> pts) {
    final n = pts.length;
    if (n < 3) return Path();

    final path = Path()..moveTo(pts[0].dx, pts[0].dy);
    const tension = 1.0 / 6.0;

    for (var i = 0; i < n; i++) {
      final p0 = pts[(i - 1 + n) % n];
      final p1 = pts[i];
      final p2 = pts[(i + 1) % n];
      final p3 = pts[(i + 2) % n];

      final cp1 = Offset(
        p1.dx + (p2.dx - p0.dx) * tension,
        p1.dy + (p2.dy - p0.dy) * tension,
      );
      final cp2 = Offset(
        p2.dx - (p3.dx - p1.dx) * tension,
        p2.dy - (p3.dy - p1.dy) * tension,
      );

      path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, p2.dx, p2.dy);
    }

    path.close();
    return path;
  }

  static Path buildPath(Size size, OrganicBlobSpec spec) {
    final pts = computeControlPoints(size, spec);
    return buildClosedCatmullRom(pts);
  }

  /// Builds a smooth surface-tension liquid droplet path for a floating photo
  /// bubble, with optional:
  /// - [axisAngleRad]: direction of pull / motion / drag
  /// - [quadrupoleAmp]: 2nd-mode stretch along [axisAngleRad] (+ elongates, - squashes flat)
  /// - [tailPullAmp]: asymmetric teardrop pull toward `axisAngleRad + pi` (+ pulls back tail, - dimples back pole)
  /// - [wobblePhase] & [wobbleAmp]: subtle living surface-tension harmonic breathing
  static Path buildDropletPath({
    required Size size,
    required OrganicBlobSpec spec,
    double dropletSoftness = 0.56,
    double axisAngleRad = -math.pi / 2,
    double quadrupoleAmp = 0.0,
    double tailPullAmp = 0.0,
    double wobblePhase = 0.0,
    double wobbleAmp = 0.0,
    int sampleCount = 44,
  }) {
    final cx = size.width / 2.0;
    final cy = size.height / 2.0;
    final half = math.min(size.width, size.height) / 2.0;
    final pts = <Offset>[];

    for (var i = 0; i < sampleCount; i++) {
      final theta = (2.0 * math.pi * i) / sampleCount;
      var r = radiusAtAngle(
        theta: theta,
        half: half,
        spec: spec,
        dropletSoftness: dropletSoftness,
      );

      final rel = theta - axisAngleRad;
      // Pull-axis quadrupole squash-and-stretch (volume-conserving!)
      if (quadrupoleAmp.abs() > 1e-4) {
        r *= (1.0 + quadrupoleAmp * math.cos(2.0 * rel));
      }
      // Asymmetric teardrop tail or post-snap flat back recoil
      if (tailPullAmp.abs() > 1e-4) {
        final backAlign = math.max(0.0, -math.cos(rel));
        final backLobe = backAlign * backAlign * backAlign;
        r *= (1.0 + tailPullAmp * backLobe);
      }
      // Living multi-harmonic liquid surface breathing
      if (wobbleAmp > 1e-4) {
        final h2 = math.cos(2.0 * theta + wobblePhase);
        final h3 = math.sin(3.0 * theta - wobblePhase * 1.35);
        r *= (1.0 + wobbleAmp * (0.65 * h2 + 0.35 * h3));
      }

      pts.add(Offset(cx + r * math.cos(theta), cy + r * math.sin(theta)));
    }

    return buildClosedCatmullRom(pts);
  }
}

/// Active localized pinch-out & capillary-recoil impulse on the live camera
/// preview contour when a child bubble buds and detaches from the preview.
class PreviewPinchImpulse {
  const PreviewPinchImpulse({
    required this.id,
    required this.thetaRad,
    required this.progress,
    required this.maxPull,
  });

  /// Exact normalized progress when the liquid filament snaps apart.
  static const double snapT = 0.47;

  final int id;

  /// Polar angle around preview center (-pi/2 = straight up 12 o'clock).
  final double thetaRad;

  /// Normalized animation progress in [0.0, 1.0].
  final double progress;

  /// Maximum outward liquid cusp displacement in logical pixels.
  final double maxPull;

  bool get isConnected => progress < snapT;

  /// Evaluates the radial displacement at any polar angle [theta] around the
  /// preview contour:
  /// - `0.0 .. snapT`: Mexican-hat liquid cusp pulling outward + inward
  ///   area-conserving shoulder pinch on both flanks.
  /// - `snapT .. 1.0`: C0-continuous violent snap-back into a concave dimple
  ///   + damped travelling capillary surface wave rippling left & right!
  double displacementAt(double theta) {
    final t = progress.clamp(0.0, 1.0);
    if (t <= 0.0 || t >= 1.0 || maxPull <= 0.0) return 0.0;

    final dTheta = wrapAngleRad(theta - thetaRad);

    if (t < snapT) {
      final u = (t / snapT).clamp(0.0, 1.0);
      return _pullDisplacement(dTheta, u, maxPull);
    }

    final v = ((t - snapT) / (1.0 - snapT)).clamp(0.0, 1.0);
    final endAmp = maxPull * math.sin(0.56 * math.pi);
    final decay = math.exp(-4.6 * v) * (1.0 - v * v * v);
    final envSigma = 0.155 + 0.38 * Curves.easeOut.transform(v);
    final spatialEnv =
        math.exp(-(dTheta * dTheta) / (2.0 * envSigma * envSigma));
    final wavePhase = v * math.pi * 3.15 - (dTheta.abs() * 4.3 * (0.24 + 0.76 * v));
    final waveVal = endAmp * decay * spatialEnv * math.cos(wavePhase);

    if (v < 0.08) {
      final endVal = _pullDisplacement(dTheta, 1.0, maxPull);
      final k = v / 0.08;
      final smooth = k * k * (3.0 - 2.0 * k);
      return endVal * (1.0 - smooth) + waveVal * smooth;
    }
    return waveVal;
  }

  static double _pullDisplacement(double dTheta, double u, double maxPull) {
    final easedU = Curves.easeInOut.transform(u);
    final s = math.pow(u, 0.72).toDouble();
    final amp = maxPull * math.sin(s * math.pi * 0.56);
    final sigma = 0.28 - 0.13 * easedU;
    final shoulderRatio = 0.16 + 0.15 * easedU;

    final peak = math.exp(-(dTheta * dTheta) / (2.0 * sigma * sigma));
    final shDist = dTheta.abs() - sigma * 1.98;
    final shSigma = sigma * 0.88;
    final shoulder = math.exp(-(shDist * shDist) / (2.0 * shSigma * shSigma));
    // Subtle area-conserving inward pull across the rest of the droplet mass
    final massRelief = -0.045 * amp * (1.0 - peak);
    return amp * (peak - shoulderRatio * shoulder) + massRelief;
  }

  /// Half-angular width (radians) of the open liquid junction while connected,
  /// used to smoothly fade the preview's hairline stroke right where the neck
  /// fuses into the live camera feed.
  double openJunctionHalfAngle() {
    if (!isConnected) return 0.0;
    final u = (progress / snapT).clamp(0.0, 1.0);
    final fadeOut = u > 0.88 ? ((1.0 - u) / 0.12).clamp(0.0, 1.0) : 1.0;
    return ui.lerpDouble(0.24, 0.085, Curves.easeInOut.transform(u))! * fadeOut;
  }
}

/// Evaluates and builds the high-resolution deformable camera preview contour
/// supporting any number of simultaneous pinch-out & capillary-wave impulses.
/// Live magnetic liquid attraction exerted on the camera preview contour when
/// the user drags a floating photo bubble close to the preview rim (like two
/// drops of mercury gently reaching toward each other).
class PreviewMagnetAttraction {
  const PreviewMagnetAttraction({
    required this.thetaRad,
    required this.strength, // 0.0 -> 1.0
    this.maxBulge = 15.0,
  });

  final double thetaRad;
  final double strength;
  final double maxBulge;

  double displacementAt(double theta) {
    final s = strength.clamp(0.0, 1.0);
    if (s <= 0.005 || maxBulge <= 0.0) return 0.0;
    final dTheta = wrapAngleRad(theta - thetaRad);
    const sigma = 0.27;
    final peak = math.exp(-(dTheta * dTheta) / (2.0 * sigma * sigma));
    final shDist = dTheta.abs() - sigma * 2.0;
    final shoulder =
        math.exp(-(shDist * shDist) / (2.0 * (sigma * 0.9) * (sigma * 0.9)));
    return maxBulge * s * (peak - 0.14 * shoulder);
  }
}

class DeformablePreviewContour {
  const DeformablePreviewContour._();

  static bool specsClose(OrganicBlobSpec a, OrganicBlobSpec b) {
    if ((a.rotationRadians - b.rotationRadians).abs() > 1e-4) return false;
    if ((a.cornerRoundness - b.cornerRoundness).abs() > 1e-4) return false;
    if (a.radialScales.length != b.radialScales.length) return false;
    for (var i = 0; i < a.radialScales.length; i++) {
      if ((a.radialScales[i] - b.radialScales[i]).abs() > 1e-4) return false;
    }
    return true;
  }

  /// Total radial displacement at [theta] summed across all active [impulses]
  /// plus optional live magnetic [magnet] attraction.
  static double totalDisplacementAt(
    double theta,
    List<PreviewPinchImpulse> impulses, {
    PreviewMagnetAttraction? magnet,
  }) {
    var sum = 0.0;
    for (final imp in impulses) {
      sum += imp.displacementAt(theta);
    }
    if (magnet != null) {
      sum += magnet.displacementAt(theta);
    }
    return sum;
  }

  /// Evaluates a deformed contour point at polar angle [theta] given preview
  /// blob [center] and base [blobHalf].
  static Offset deformedPointAt({
    required Offset center,
    required double blobHalf,
    required OrganicBlobSpec spec,
    required double theta,
    required List<PreviewPinchImpulse> impulses,
    PreviewMagnetAttraction? magnet,
  }) {
    final baseR = OrganicBlobPathGenerator.radiusAtAngle(
      theta: theta,
      half: blobHalf,
      spec: spec,
    );
    final disp = totalDisplacementAt(theta, impulses, magnet: magnet);
    final r = (baseR + disp).clamp(blobHalf * 0.50, blobHalf * 1.45);
    return Offset(center.dx + r * math.cos(theta), center.dy + r * math.sin(theta));
  }

  /// Builds the high-resolution smooth closed deformed preview path
  /// centered at [center] inside a container of any size (allowing symmetric
  /// bleed headroom above the resting contour so pulled liquid peaks are NEVER
  /// cropped by a tight bounding box!).
  static Path buildPath({
    required Offset center,
    required double blobHalf,
    required OrganicBlobSpec spec,
    required List<PreviewPinchImpulse> impulses,
    PreviewMagnetAttraction? magnet,
    int sampleCount = 48,
  }) {
    // When completely resting (no liquid pinch or drag magnet), use the crisp
    // 9-control-point organic path (8x lighter stencil mesh for CameraX!).
    if (impulses.isEmpty && magnet == null) {
      final diameter = blobHalf * 2.0;
      return OrganicBlobPathGenerator.buildPath(
        Size(diameter, diameter),
        spec,
      ).shift(Offset(center.dx - blobHalf, center.dy - blobHalf));
    }

    final pts = <Offset>[];
    for (var i = 0; i < sampleCount; i++) {
      final theta = (2.0 * math.pi * i) / sampleCount;
      pts.add(
        deformedPointAt(
          center: center,
          blobHalf: blobHalf,
          spec: spec,
          theta: theta,
          impulses: impulses,
          magnet: magnet,
        ),
      );
    }
    return OrganicBlobPathGenerator.buildClosedCatmullRom(pts);
  }
}

/// Pair of paths for a connected liquid metaball pinch-off:
/// - [fillPath]: closed path covering the deformed child bubble + concave
///   hourglass catenoid neck + flared root buried slightly in the preview cusp.
/// - [rimPath]: open outer contour tracing left flare -> left waist -> full
///   bubble perimeter -> right waist -> right flare (never crossing the buried
///   base so there is zero visible seam on the live preview!).
class MetaballPinchGeometry {
  const MetaballPinchGeometry({
    required this.fillPath,
    required this.rimPath,
    required this.waistCenter,
    required this.waistHalfWidth,
    required this.pullDir,
    required this.perpDir,
  });

  final Path fillPath;
  final Path rimPath;
  final Offset waistCenter;
  final double waistHalfWidth;
  final Offset pullDir;
  final Offset perpDir;
}

/// Builds a mathematically C1-smooth unified metaball bridge joining the live
/// camera preview's pulled cusp to an emerging child photo droplet.
class MetaballPinchPathBuilder {
  const MetaballPinchPathBuilder._();

  static MetaballPinchGeometry build({
    required Offset motherRoot,
    required Offset childCenter,
    required double childRadius,
    required OrganicBlobSpec spec,
    required double connectProgress, // 0.0 (budding) -> 1.0 (just before snap)
  }) {
    final u = connectProgress.clamp(0.0, 1.0);
    final vec = childCenter - motherRoot;
    final dist = vec.distance;
    final pullDir = dist > 1e-4 ? vec / dist : const Offset(0, -1);
    final pullAngle = math.atan2(pullDir.dy, pullDir.dx);
    // Clockwise +90 deg in screen coordinates (Y down)
    final perpDir = Offset(-pullDir.dy, pullDir.dx);

    // Back-pole opening half-angle on the child droplet (shrinks as neck thins)
    final easedU = Curves.easeInOut.transform(u);
    final beta = ui.lerpDouble(1.06, 0.32, easedU)!;
    final startAngle = pullAngle - (math.pi - beta);
    final endAngle = pullAngle + (math.pi - beta);

    // Subtle droplet elongation along pull axis during stretching
    final stretch = 0.095 * math.sin(u * math.pi);

    const arcSteps = 34;
    final arcPts = <Offset>[];
    for (var i = 0; i <= arcSteps; i++) {
      final frac = i / arcSteps;
      final theta = startAngle + (endAngle - startAngle) * frac;
      var r = OrganicBlobPathGenerator.radiusAtAngle(
        theta: theta,
        half: childRadius,
        spec: spec,
        dropletSoftness: 0.56,
      );
      final rel = theta - pullAngle;
      r *= (1.0 + stretch * math.cos(2.0 * rel));
      // Gently pull the rear shoulders backward toward the stretching neck
      final backAlign = math.max(0.0, -math.cos(rel));
      r *= (1.0 + 0.14 * easedU * backAlign * backAlign);
      arcPts.add(
        Offset(
          childCenter.dx + r * math.cos(theta),
          childCenter.dy + r * math.sin(theta),
        ),
      );
    }

    final cLeft = arcPts.first;
    final cRight = arcPts.last;

    // Exact tangent directions leaving the child droplet backward toward preview
    Offset unitVec(Offset v, Offset fallback) {
      final d = v.distance;
      return d > 1e-4 ? v / d : fallback;
    }

    final leftExitTan = unitVec(arcPts[0] - arcPts[1], -pullDir);
    final rightExitTan =
        unitVec(arcPts[arcSteps] - arcPts[arcSteps - 1], -pullDir);

    // Flared base root tucked smoothly into the pulled camera preview cusp.
    // Ensure the root is ALWAYS strictly behind the child opening so there is
    // zero self-intersection even on the very first budding frames (u ≈ 0).
    final avgBack = Offset.lerp(cLeft, cRight, 0.5)!;
    final rawBackProj = (avgBack - motherRoot).dx * pullDir.dx +
        (avgBack - motherRoot).dy * pullDir.dy;
    final minNeckSpan = childRadius * 0.26;
    final effectiveRoot = rawBackProj < minNeckSpan
        ? motherRoot - pullDir * (minNeckSpan - rawBackProj)
        : motherRoot;

    final flareHalf =
        childRadius * ui.lerpDouble(1.32, 0.56, Curves.easeIn.transform(u))!;
    final mLeft = effectiveRoot - perpDir * flareHalf;
    final mRight = effectiveRoot + perpDir * flareHalf;

    // Concave hourglass waist strictly midway between root and bubble back exits
    final backProj = ((avgBack - effectiveRoot).dx * pullDir.dx +
            (avgBack - effectiveRoot).dy * pullDir.dy)
        .clamp(minNeckSpan, dist + childRadius * 1.2);
    final waistProj = backProj * (0.45 + 0.09 * u);
    final waistCenter = effectiveRoot + pullDir * waistProj;

    final childOpeningHalf =
        ((cRight - cLeft).distance * 0.5).clamp(2.0, childRadius);
    final maxAllowedWaist = math.min(flareHalf, childOpeningHalf) * 0.94;
    final rawWaist = childRadius *
        (0.88 * math.pow(1.0 - u, 1.52).toDouble()).clamp(0.0, 1.0);
    final waistHalf =
        rawWaist.clamp(1.1, math.max(1.15, maxAllowedWaist)).toDouble();

    final wLeft = waistCenter - perpDir * waistHalf;
    final wRight = waistCenter + perpDir * waistHalf;

    // Control arm lengths scaled smoothly by segment distance
    final topArmL = (cLeft - wLeft).distance * 0.42;
    final botArmL = (wLeft - mLeft).distance * 0.48;
    final topArmR = (cRight - wRight).distance * 0.42;
    final botArmR = (wRight - mRight).distance * 0.48;

    // Build open outer rim path: mLeft -> wLeft -> cLeft -> [bubble arc] -> cRight -> wRight -> mRight
    final rimPath = Path()..moveTo(mLeft.dx, mLeft.dy);
    // Left lower flank (sweeps smoothly along preview meniscus fillet -> narrows to waist)
    rimPath.cubicTo(
      mLeft.dx + (perpDir.dx * 0.58 + pullDir.dx * 0.42) * botArmL,
      mLeft.dy + (perpDir.dy * 0.58 + pullDir.dy * 0.42) * botArmL,
      wLeft.dx - pullDir.dx * (botArmL * 0.72),
      wLeft.dy - pullDir.dy * (botArmL * 0.72),
      wLeft.dx,
      wLeft.dy,
    );
    // Left upper flank (waist -> C1 smooth into bubble arc at cLeft)
    rimPath.cubicTo(
      wLeft.dx + pullDir.dx * (topArmL * 0.78),
      wLeft.dy + pullDir.dy * (topArmL * 0.78),
      cLeft.dx + leftExitTan.dx * (topArmL * 0.72),
      cLeft.dy + leftExitTan.dy * (topArmL * 0.72),
      cLeft.dx,
      cLeft.dy,
    );

    // Smooth bubble arc from cLeft around apex to cRight
    const tension = 1.0 / 6.0;
    for (var i = 0; i < arcSteps; i++) {
      final p0 = arcPts[math.max(0, i - 1)];
      final p1 = arcPts[i];
      final p2 = arcPts[i + 1];
      final p3 = arcPts[math.min(arcSteps, i + 2)];
      final cp1 = Offset(
        p1.dx + (p2.dx - p0.dx) * tension,
        p1.dy + (p2.dy - p0.dy) * tension,
      );
      final cp2 = Offset(
        p2.dx - (p3.dx - p1.dx) * tension,
        p2.dy - (p3.dy - p1.dy) * tension,
      );
      rimPath.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, p2.dx, p2.dy);
    }

    // Right upper flank (C1 smooth off bubble arc at cRight -> waist)
    rimPath.cubicTo(
      cRight.dx + rightExitTan.dx * (topArmR * 0.72),
      cRight.dy + rightExitTan.dy * (topArmR * 0.72),
      wRight.dx + pullDir.dx * (topArmR * 0.78),
      wRight.dy + pullDir.dy * (topArmR * 0.78),
      wRight.dx,
      wRight.dy,
    );
    // Right lower flank (waist -> sweeps smoothly outward along preview meniscus fillet at mRight)
    rimPath.cubicTo(
      wRight.dx - pullDir.dx * (botArmR * 0.72),
      wRight.dy - pullDir.dy * (botArmR * 0.72),
      mRight.dx + (-perpDir.dx * 0.58 + pullDir.dx * 0.42) * botArmR,
      mRight.dy + (-perpDir.dy * 0.58 + pullDir.dy * 0.42) * botArmR,
      mRight.dx,
      mRight.dy,
    );

    // Fill path = rimPath + gentle buried root arc closing inside the preview cusp
    final fillPath = Path.from(rimPath);
    final buriedBase = effectiveRoot - pullDir * (childRadius * 0.34);
    fillPath.quadraticBezierTo(
      buriedBase.dx,
      buriedBase.dy,
      mLeft.dx,
      mLeft.dy,
    );
    fillPath.close();

    return MetaballPinchGeometry(
      fillPath: fillPath,
      rimPath: rimPath,
      waistCenter: waistCenter,
      waistHalfWidth: waistHalf,
      pullDir: pullDir,
      perpDir: perpDir,
    );
  }
}

class OrganicBlobClipper extends CustomClipper<Path> {
  const OrganicBlobClipper(this.spec);

  final OrganicBlobSpec spec;

  @override
  Path getClip(Size size) => OrganicBlobPathGenerator.buildPath(size, spec);

  @override
  bool shouldReclip(covariant OrganicBlobClipper oldClipper) {
    if (oldClipper.spec.rotationRadians != spec.rotationRadians) return true;
    if (oldClipper.spec.radialScales.length != spec.radialScales.length) {
      return true;
    }
    for (var i = 0; i < spec.radialScales.length; i++) {
      if ((oldClipper.spec.radialScales[i] - spec.radialScales[i]).abs() >
          1e-4) {
        return true;
      }
    }
    return false;
  }
}

class OrganicBlobBorderPainter extends CustomPainter {
  const OrganicBlobBorderPainter({
    required this.spec,
    required this.color,
    this.strokeWidth = 1.0,
  });

  final OrganicBlobSpec spec;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final path = OrganicBlobPathGenerator.buildPath(size, spec);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant OrganicBlobBorderPainter oldDelegate) =>
      oldDelegate.spec != spec ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// Real-time deformable clipper for the live camera preview supporting
/// symmetric bleed headroom, concurrent liquid pinch/ripple impulses, magnetic
/// attraction, and zero-cost resting clip caching when idle.
class DeformablePreviewClipper extends CustomClipper<Path> {
  const DeformablePreviewClipper({
    required this.spec,
    required this.blobHalf,
    required this.impulses,
    this.magnet,
  });

  final OrganicBlobSpec spec;
  final double blobHalf;
  final List<PreviewPinchImpulse> impulses;
  final PreviewMagnetAttraction? magnet;

  @override
  Path getClip(Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    return DeformablePreviewContour.buildPath(
      center: center,
      blobHalf: blobHalf,
      spec: spec,
      impulses: impulses,
      magnet: magnet,
    );
  }

  @override
  bool shouldReclip(covariant DeformablePreviewClipper oldClipper) {
    if (impulses.isNotEmpty || oldClipper.impulses.isNotEmpty) return true;
    if (magnet != null || oldClipper.magnet != null) return true;
    if ((blobHalf - oldClipper.blobHalf).abs() > 0.1) return true;
    return !DeformablePreviewContour.specsClose(spec, oldClipper.spec);
  }
}

/// Paints the ultra-quiet organic hairline border around the deformable live
/// camera preview, smoothly opening/fading the hairline right at any active
/// connected liquid neck junction so preview + budding bubble read as ONE
/// continuous unbroken liquid surface!
class DeformablePreviewBorderPainter extends CustomPainter {
  const DeformablePreviewBorderPainter({
    required this.spec,
    required this.blobHalf,
    required this.impulses,
    required this.color,
    this.magnet,
    this.strokeWidth = 1.0,
  });

  final OrganicBlobSpec spec;
  final double blobHalf;
  final List<PreviewPinchImpulse> impulses;
  final PreviewMagnetAttraction? magnet;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final hasConnected = impulses.any((i) => i.isConnected);

    if (!hasConnected) {
      final path = DeformablePreviewContour.buildPath(
        center: center,
        blobHalf: blobHalf,
        spec: spec,
        impulses: impulses,
        magnet: magnet,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth,
      );
      return;
    }

    // Draw contour in fine smooth segments, fading alpha cleanly to 0 across
    // any active connected liquid neck junction!
    const segCount = 72;
    final pts = <Offset>[
      for (var i = 0; i < segCount; i++)
        DeformablePreviewContour.deformedPointAt(
          center: center,
          blobHalf: blobHalf,
          spec: spec,
          theta: (2.0 * math.pi * i) / segCount,
          impulses: impulses,
          magnet: magnet,
        ),
    ];

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < segCount; i++) {
      final thetaMid = (2.0 * math.pi * (i + 0.5)) / segCount;
      var alphaMul = 1.0;
      for (final imp in impulses) {
        final halfOpen = imp.openJunctionHalfAngle();
        if (halfOpen <= 0.001) continue;
        final d = wrapAngleRad(thetaMid - imp.thetaRad).abs();
        if (d < halfOpen) {
          alphaMul = 0.0;
          break;
        } else if (d < halfOpen + 0.14) {
          final f = ((d - halfOpen) / 0.14).clamp(0.0, 1.0);
          alphaMul = math.min(alphaMul, f * f);
        }
      }
      if (alphaMul <= 0.02) continue;

      paint.color = color.withValues(alpha: color.a * alphaMul);
      canvas.drawLine(pts[i], pts[(i + 1) % segCount], paint);
    }
  }

  @override
  bool shouldRepaint(covariant DeformablePreviewBorderPainter oldDelegate) {
    if (impulses.isNotEmpty || oldDelegate.impulses.isNotEmpty) return true;
    if (magnet != null || oldDelegate.magnet != null) return true;
    if ((blobHalf - oldDelegate.blobHalf).abs() > 0.1) return true;
    if (color != oldDelegate.color || strokeWidth != oldDelegate.strokeWidth) {
      return true;
    }
    return !DeformablePreviewContour.specsClose(spec, oldDelegate.spec);
  }
}

/// Paints subtle interior optical surface-tension cues directly inside the
/// clipped deformable camera preview while a liquid pinch, magnetic drag pull,
/// or capillary recoil is active.
class DeformablePreviewTensionPainter extends CustomPainter {
  const DeformablePreviewTensionPainter({
    required this.spec,
    required this.blobHalf,
    required this.impulses,
    this.magnet,
  });

  final OrganicBlobSpec spec;
  final double blobHalf;
  final List<PreviewPinchImpulse> impulses;
  final PreviewMagnetAttraction? magnet;

  @override
  void paint(Canvas canvas, Size size) {
    if (impulses.isEmpty && magnet == null) return;
    final center = Offset(size.width / 2.0, size.height / 2.0);

    if (magnet != null && magnet!.strength > 0.02) {
      final m = magnet!;
      final outDir = Offset(math.cos(m.thetaRad), math.sin(m.thetaRad));
      final baseR = OrganicBlobPathGenerator.radiusAtAngle(
        theta: m.thetaRad,
        half: blobHalf,
        spec: spec,
      );
      final disp = m.displacementAt(m.thetaRad);
      final sheenPt = center + outDir * (baseR + disp - 5.0);
      canvas.drawCircle(
        sheenPt,
        16.0,
        Paint()..color = Colors.white.withValues(alpha: 0.14 * m.strength),
      );
    }

    for (final imp in impulses) {
      final t = imp.progress.clamp(0.0, 1.0);
      if (t <= 0.005 || t >= 0.995) continue;

      final outDir = Offset(math.cos(imp.thetaRad), math.sin(imp.thetaRad));
      final baseR = OrganicBlobPathGenerator.radiusAtAngle(
        theta: imp.thetaRad,
        half: blobHalf,
        spec: spec,
      );
      final disp = imp.displacementAt(imp.thetaRad);
      final rimPt = center + outDir * (baseR + disp);

      if (imp.isConnected) {
        final u = (t / PreviewPinchImpulse.snapT).clamp(0.0, 1.0);
        final intensity = math.sin(u * math.pi).clamp(0.0, 1.0);
        final sheenCenter = rimPt - outDir * 6.0;
        final sheenR = ui.lerpDouble(20.0, 12.0, u)!;
        canvas.drawCircle(
          sheenCenter,
          sheenR,
          Paint()..color = Colors.white.withValues(alpha: 0.14 * intensity),
        );
      } else {
        final postT =
            ((t - PreviewPinchImpulse.snapT) / (1.0 - PreviewPinchImpulse.snapT))
                .clamp(0.0, 1.0);
        if (postT < 0.68) {
          final waveT = (postT / 0.68).clamp(0.0, 1.0);
          final fade = math.pow(1.0 - waveT, 1.75).toDouble();
          final eased = Curves.easeOutCubic.transform(waveT);
          final origin = center + outDir * (baseR - 3.0);

          final r1 = 10.0 + 44.0 * eased;
          canvas.drawCircle(
            origin,
            r1,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = (2.0 * fade).clamp(0.4, 2.0)
              ..color = Colors.white.withValues(alpha: 0.24 * fade),
          );

          if (waveT > 0.14) {
            final w2 = ((waveT - 0.14) / 0.86).clamp(0.0, 1.0);
            final f2 = math.pow(1.0 - w2, 1.9).toDouble();
            final r2 = 6.0 + 28.0 * Curves.easeOutCubic.transform(w2);
            canvas.drawCircle(
              origin,
              r2,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = (1.3 * f2).clamp(0.3, 1.3)
                ..color = Colors.white.withValues(alpha: 0.15 * f2),
            );
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant DeformablePreviewTensionPainter oldDelegate) =>
      impulses.isNotEmpty ||
      oldDelegate.impulses.isNotEmpty ||
      magnet != null ||
      oldDelegate.magnet != null;
}
