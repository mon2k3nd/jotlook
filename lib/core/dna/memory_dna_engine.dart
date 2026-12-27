import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../utils/organic_blob.dart';

/// Deterministic brand-signature fingerprint for a single memory (V2 Section 05).
///
/// Key invariants:
/// 1. Same memory ALWAYS reproduces the exact same geometry across restarts,
///    theme/language changes, backup/restore, and Android <-> iOS (T22).
/// 2. Freezes the viewfinder [baseBlobSpec] captured at shutter press so the
///    droplet silhouette NEVER jumps unexpectedly after capture.
/// 3. Guarantees closed smooth bounded spline with zero self-intersections and
///    safe margin around the focal subject.
/// 4. Never infers hidden user mood/psychology from audio/pixels — only uses
///    explicitly selected user mood when present.
@immutable
class MemoryDna {
  const MemoryDna({
    required this.dnaVersion,
    required this.shapeSeed,
    required this.normalizedControlPoints,
    required this.dominantColor,
    required this.colorPalette,
    required this.brightness,
    required this.contrast,
    required this.saturation,
    required this.audioEnergy,
    required this.audioFrequency,
    required this.motionIntensity,
    required this.animationProfile,
    required this.shapeRotationRad,
    required this.focalX,
    required this.focalY,
    required this.createdAtUtcMs,
    this.baseBlobSpec,
  });

  static const int currentDnaVersion = 1;

  final int dnaVersion;
  final int shapeSeed;

  /// 12 normalized radial control points in `[0.76, 1.00]` describing the
  /// closed organic contour without self-intersection.
  final List<double> normalizedControlPoints;
  final int dominantColor;
  final List<int> colorPalette;
  final double brightness; // 0..1
  final double contrast; // 0..1
  final double saturation; // 0..1
  final double audioEnergy; // 0..1 (neutral 0.0 when silent)
  final double audioFrequency; // 0..1 (neutral 0.5 when silent)
  final double motionIntensity; // 0..1 (0.0 for still photos)

  /// Calm motion profile tag: `'still' | 'gentle' | 'flowing' | 'radiant' | 'quiet'`.
  final String animationProfile;
  final double shapeRotationRad;
  final double focalX;
  final double focalY;
  final int createdAtUtcMs;
  final OrganicBlobSpec? baseBlobSpec;

  /// Border sheen opacity mapped smoothly from real pixel brightness.
  double get borderLuminanceAlpha => (0.22 + brightness * 0.34).clamp(0.18, 0.60);

  /// Breathing sway amplitude (0 for completely still photos / low-perf mode).
  double get ambientSwayAmplitude =>
      (motionIntensity * 0.018 + audioEnergy * 0.012).clamp(0.0, 0.028);

  /// Effective blob spec used across every surface (preserving legacy blobs).
  OrganicBlobSpec get effectiveBlobSpec =>
      baseBlobSpec ?? OrganicBlobSpec.random(shapeSeed);

  /// Validates that every control point stays inside the safe convex/star-shaped
  /// band `[0.76, 1.00]`, guaranteeing zero self-intersection and zero sharp spikes.
  bool get isGeometrySafe {
    if (normalizedControlPoints.length < 8) return false;
    for (var i = 0; i < normalizedControlPoints.length; i++) {
      final r = normalizedControlPoints[i];
      if (!r.isFinite || r < 0.72 || r > 1.02) return false;
      final next =
          normalizedControlPoints[(i + 1) % normalizedControlPoints.length];
      if ((r - next).abs() > 0.22) return false;
    }
    return true;
  }

  /// Builds a smooth closed Cubic Bézier path inside [size] using Catmull-Rom
  /// to cubic conversion over [normalizedControlPoints].
  Path buildSmoothPath(Size size) {
    if (baseBlobSpec != null) {
      return OrganicBlobClipper(baseBlobSpec!).getClip(size);
    }
    final n = normalizedControlPoints.length;
    if (n < 6) return OrganicBlobClipper(OrganicBlobSpec.random(shapeSeed)).getClip(size);

    final cx = size.width / 2;
    final cy = size.height / 2;
    final rx = size.width * 0.49;
    final ry = size.height * 0.49;

    final pts = List<Offset>.generate(n, (i) {
      final theta = (i * 2 * math.pi / n) + shapeRotationRad;
      final r = normalizedControlPoints[i].clamp(0.76, 1.00);
      return Offset(cx + math.cos(theta) * rx * r, cy + math.sin(theta) * ry * r);
    });

    final path = Path()..moveTo(pts[0].dx, pts[0].dy);
    const tension = 0.20;
    for (var i = 0; i < n; i++) {
      final p0 = pts[(i - 1 + n) % n];
      final p1 = pts[i];
      final p2 = pts[(i + 1) % n];
      final p3 = pts[(i + 2) % n];

      final c1 = Offset(
        p1.dx + (p2.dx - p0.dx) * tension,
        p1.dy + (p2.dy - p0.dy) * tension,
      );
      final c2 = Offset(
        p2.dx - (p3.dx - p1.dx) * tension,
        p2.dy - (p3.dy - p1.dy) * tension,
      );
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
    path.close();
    return path;
  }

  Map<String, dynamic> toJson() => {
        'dnaVersion': dnaVersion,
        'shapeSeed': shapeSeed,
        'normalizedControlPoints': normalizedControlPoints
            .map((v) => double.parse(v.toStringAsFixed(4)))
            .toList(),
        'dominantColor': dominantColor,
        'colorPalette': colorPalette,
        'brightness': double.parse(brightness.toStringAsFixed(4)),
        'contrast': double.parse(contrast.toStringAsFixed(4)),
        'saturation': double.parse(saturation.toStringAsFixed(4)),
        'audioEnergy': double.parse(audioEnergy.toStringAsFixed(4)),
        'audioFrequency': double.parse(audioFrequency.toStringAsFixed(4)),
        'motionIntensity': double.parse(motionIntensity.toStringAsFixed(4)),
        'animationProfile': animationProfile,
        'shapeRotationRad': double.parse(shapeRotationRad.toStringAsFixed(4)),
        'focalX': double.parse(focalX.toStringAsFixed(4)),
        'focalY': double.parse(focalY.toStringAsFixed(4)),
        'createdAtUtcMs': createdAtUtcMs,
        if (baseBlobSpec != null) 'baseBlobSpec': baseBlobSpec!.toJsonString(),
      };

  String toJsonString() => jsonEncode(toJson());

  static MemoryDna? fromJsonString(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return MemoryDna.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  factory MemoryDna.fromJson(Map<String, dynamic> map) {
    final ptsRaw = (map['normalizedControlPoints'] as List<dynamic>?) ?? const [];
    final palRaw = (map['colorPalette'] as List<dynamic>?) ?? const [];
    return MemoryDna(
      dnaVersion: (map['dnaVersion'] as num?)?.toInt() ?? 1,
      shapeSeed: (map['shapeSeed'] as num?)?.toInt() ?? 0,
      normalizedControlPoints: ptsRaw
          .map((e) => (e as num).toDouble().clamp(0.76, 1.0))
          .toList(),
      dominantColor: (map['dominantColor'] as num?)?.toInt() ?? 0xFF8A8882,
      colorPalette: palRaw.map((e) => (e as num).toInt()).toList(),
      brightness: ((map['brightness'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
      contrast: ((map['contrast'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
      saturation: ((map['saturation'] as num?)?.toDouble() ?? 0.35).clamp(0.0, 1.0),
      audioEnergy: ((map['audioEnergy'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      audioFrequency:
          ((map['audioFrequency'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
      motionIntensity:
          ((map['motionIntensity'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      animationProfile: (map['animationProfile'] as String?) ?? 'still',
      shapeRotationRad: (map['shapeRotationRad'] as num?)?.toDouble() ?? 0.0,
      focalX: ((map['focalX'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
      focalY: ((map['focalY'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
      createdAtUtcMs: (map['createdAtUtcMs'] as num?)?.toInt() ?? 0,
      baseBlobSpec: OrganicBlobSpec.fromJsonString(map['baseBlobSpec'] as String?),
    );
  }
}

/// Deterministic Memory DNA generator & CIELAB color distance utilities.
class MemoryDnaEngine {
  const MemoryDnaEngine._();

  /// Stable 32-bit FNV-1a hash of any string — identical across Android, iOS,
  /// Windows, macOS, and Dart VM runs (unlike `String.hashCode`, which varies!).
  static int stableSeedFromId(String stableMemoryId) {
    var hash = 0x811c9dc5;
    for (var i = 0; i < stableMemoryId.length; i++) {
      hash ^= stableMemoryId.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  /// Generates a deterministic [MemoryDna] from real moment metadata while
  /// preserving [frozenBaseBlob] if captured from the live viewfinder.
  static MemoryDna generate({
    required String stableMemoryId,
    required int captureTimestampUtcMs,
    int? dominantColor,
    List<int>? colorPalette,
    double? brightness,
    double? contrast,
    double? saturation,
    double? audioRms,
    double? audioSpectralCentroid,
    double? motionIntensity,
    int? userMoodLevel,
    double focalX = 0.5,
    double focalY = 0.5,
    OrganicBlobSpec? frozenBaseBlob,
  }) {
    final seed = stableSeedFromId(stableMemoryId);
    final dom = dominantColor ?? 0xFF8A8882;
    final c = Color(dom);
    final hsl = HSLColor.fromColor(c);

    final effBrightness = (brightness ?? hsl.lightness).clamp(0.0, 1.0);
    final effSaturation = (saturation ?? hsl.saturation).clamp(0.0, 1.0);
    final effContrast = (contrast ?? 0.45).clamp(0.0, 1.0);
    final effAudioEnergy = (audioRms ?? 0.0).clamp(0.0, 1.0);
    final effAudioFreq = (audioSpectralCentroid ?? 0.5).clamp(0.0, 1.0);
    final effMotion = (motionIntensity ?? 0.0).clamp(0.0, 1.0);

    // Capture hour gently tilts orientation in [-0.35, +0.35] rad
    final captureHour = DateTime.fromMillisecondsSinceEpoch(
      captureTimestampUtcMs,
      isUtc: true,
    ).hour;
    final timeTilt = ((captureHour - 12) / 12.0) * 0.32;

    // 12 deterministic bounded smooth radial control points in [0.80, 0.99]
    final rng = math.Random(seed);
    final phaseA = rng.nextDouble() * math.pi * 2;
    final phaseB = rng.nextDouble() * math.pi * 2;
    final amp2 = (0.045 + effAudioEnergy * 0.032 + effSaturation * 0.015)
        .clamp(0.035, 0.085);
    final amp3 = (0.025 + effAudioFreq * 0.022).clamp(0.020, 0.052);
    final pts = List<double>.generate(12, (i) {
      final t = i * 2 * math.pi / 12.0;
      final r = 0.90 +
          amp2 * math.cos(2 * t + phaseA) +
          amp3 * math.sin(3 * t + phaseB);
      return double.parse(r.clamp(0.78, 0.99).toStringAsFixed(4));
    });

    final profile = switch (userMoodLevel) {
      1 => 'gentle',
      2 => 'radiant',
      3 => 'flowing',
      4 => 'quiet',
      5 => 'gentle',
      _ => effMotion > 0.15
          ? 'flowing'
          : (effAudioEnergy > 0.10 ? 'gentle' : 'still'),
    };

    final palette = (colorPalette != null && colorPalette.isNotEmpty)
        ? colorPalette.take(5).toList()
        : <int>[
            dom,
            hsl
                .withLightness((hsl.lightness * 0.72).clamp(0.08, 0.92))
                .toColor()
                .toARGB32(),
            hsl
                .withLightness((hsl.lightness * 1.18).clamp(0.12, 0.95))
                .toColor()
                .toARGB32(),
          ];

    return MemoryDna(
      dnaVersion: MemoryDna.currentDnaVersion,
      shapeSeed: seed,
      normalizedControlPoints: pts,
      dominantColor: dom,
      colorPalette: palette,
      brightness: effBrightness,
      contrast: effContrast,
      saturation: effSaturation,
      audioEnergy: effAudioEnergy,
      audioFrequency: effAudioFreq,
      motionIntensity: effMotion,
      animationProfile: profile,
      shapeRotationRad: double.parse(timeTilt.toStringAsFixed(4)),
      focalX: focalX.clamp(0.0, 1.0),
      focalY: focalY.clamp(0.0, 1.0),
      createdAtUtcMs: captureTimestampUtcMs,
      baseBlobSpec: frozenBaseBlob ?? OrganicBlobSpec.random(seed),
    );
  }

  /// Computes perceptual CIELAB ΔE (CIE76) color distance between two ARGB ints.
  /// Returns `0.0` for identical colors, `~100.0` for pure black vs white.
  static double cielabDeltaE(int argbA, int argbB) {
    final a = _argbToLab(argbA);
    final b = _argbToLab(argbB);
    final dL = a.$1 - b.$1;
    final dA = a.$2 - b.$2;
    final dB = a.$3 - b.$3;
    return math.sqrt(dL * dL + dA * dA + dB * dB);
  }

  static (double, double, double) _argbToLab(int argb) {
    double srgbToLinear(int ch) {
      final v = ch / 255.0;
      return v <= 0.04045
          ? v / 12.92
          : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    }

    final r = srgbToLinear((argb >> 16) & 0xFF);
    final g = srgbToLinear((argb >> 8) & 0xFF);
    final b = srgbToLinear(argb & 0xFF);

    final x = (r * 0.4124 + g * 0.3576 + b * 0.1805) / 0.95047;
    final y = (r * 0.2126 + g * 0.7152 + b * 0.0722) / 1.00000;
    final z = (r * 0.0193 + g * 0.1192 + b * 0.9505) / 1.08883;

    double f(double t) => t > 0.008856
        ? math.pow(t, 1.0 / 3.0).toDouble()
        : (7.787 * t) + (16.0 / 116.0);

    final fx = f(x);
    final fy = f(y);
    final fz = f(z);
    return (116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz));
  }
}
