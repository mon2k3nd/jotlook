import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design_system/jotlook_tokens.dart';
import '../theme/jotlook_theme.dart';
import '../utils/organic_blob.dart';

/// Soft, darkroom-grade radial ambient wash extracted purely from a real
/// photo's dominant color (`Moment.dominantColor`).
///
/// Honors V5's core rule ("Chỉ dùng màu của ảnh làm điểm nhấn") — zero artificial
/// neon or pastel chrome; only the real light of the user's memory softly
/// illuminating the surrounding Charcoal (`#121314`) or Warm Paper (`#F8F8F6`)
/// canvas.
class PhotoAmbientAura extends StatelessWidget {
  const PhotoAmbientAura({
    super.key,
    required this.dominantColorArgb,
    this.alignment = const Alignment(0, -0.14),
    this.radius = 0.88,
    this.intensity = 1.0,
    this.duration = const Duration(milliseconds: 480),
  });

  final int? dominantColorArgb;
  final Alignment alignment;
  final double radius;
  final double intensity;
  final Duration duration;

  static Color? resolveAmbientColor(int? argb, {required bool isDark}) {
    if (argb == null) return null;
    final raw = Color(argb);
    final hsl = HSLColor.fromColor(raw);
    // Gently normalize muddy blacks or washed-out whites so darkroom ambience
    // always feels warm, optical, and balanced without neon oversaturation.
    final sat = hsl.saturation.clamp(0.14, 0.58);
    final light = isDark
        ? hsl.lightness.clamp(0.30, 0.56)
        : hsl.lightness.clamp(0.45, 0.72);
    return HSLColor.fromAHSL(1.0, hsl.hue, sat, light).toColor();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final base = resolveAmbientColor(dominantColorArgb, isDark: tokens.isDark);
    final centerAlpha = base == null
        ? 0.0
        : ((tokens.isDark ? 0.24 : 0.11) * intensity).clamp(0.0, 0.32);
    final midAlpha = centerAlpha * 0.42;
    final tint = base ?? tokens.background;
    final effectiveDur = JotlookMotion.resolve(context, duration);

    return IgnorePointer(
      child: AnimatedContainer(
        duration: effectiveDur,
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: alignment,
            radius: radius,
            colors: [
              tint.withValues(alpha: centerAlpha),
              tint.withValues(alpha: midAlpha),
              tokens.background.withValues(alpha: 0.0),
            ],
            stops: const [0.0, 0.46, 1.0],
          ),
        ),
      ),
    );
  }
}

/// Sculptural soft elevation shadow following an exact organic blob silhouette,
/// lifting photos subtly off Charcoal or Warm Paper surfaces like archival prints.
class OrganicBlobShadowPainter extends CustomPainter {
  const OrganicBlobShadowPainter({
    required this.spec,
    required this.isDark,
    this.ambientTint,
    this.elevation = 1.0,
  });

  final OrganicBlobSpec spec;
  final bool isDark;
  final Color? ambientTint;
  final double elevation;

  @override
  void paint(Canvas canvas, Size size) {
    final path = OrganicBlobPathGenerator.buildPath(size, spec);
    final k = elevation.clamp(0.2, 1.6);

    // 1. Soft directional ambient lift
    canvas.save();
    canvas.translate(0, 10.0 * k);
    canvas.drawPath(
      path,
      Paint()
        ..color = (isDark ? Colors.black : const Color(0xFF1A1B1E))
            .withValues(alpha: (isDark ? 0.42 : 0.13) * k)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 22.0 * k),
    );
    canvas.restore();

    // 2. Whisper-soft photo-color contact glow behind darkroom print
    if (isDark && ambientTint != null) {
      canvas.drawPath(
        path,
        Paint()
          ..color = ambientTint!.withValues(alpha: 0.16 * k)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 26.0 * k),
      );
    }
  }

  @override
  bool shouldRepaint(covariant OrganicBlobShadowPainter oldDelegate) =>
      oldDelegate.spec != spec ||
      oldDelegate.isDark != isDark ||
      oldDelegate.ambientTint != ambientTint ||
      (oldDelegate.elevation - elevation).abs() > 0.02;
}

/// Precision optical aperture rim painter:
/// Zero rainbow/pastel/glass sheen — only a razor-thin directional light catch
/// (`1.0 px`) so the organic photo edge reads like machined studio glass rather
/// than a raw aliased clip.
class LivingBubbleOverlayPainter extends CustomPainter {
  const LivingBubbleOverlayPainter({
    required this.path,
    required this.tokens,
    this.lightShift = Offset.zero,
    this.shimmerPhase = 0.0,
    this.rimThickness = 1.0,
    this.intensity = 1.0,
    this.advancedReflections = false,
    this.drawOuterHalo = false,
  });

  final Path path;
  final JotlookThemeTokens tokens;
  final Offset lightShift;
  final double shimmerPhase;
  final double rimThickness;
  final double intensity;
  final bool advancedReflections;
  final bool drawOuterHalo;

  @override
  void paint(Canvas canvas, Size size) {
    final k = intensity.clamp(0.0, 1.0);
    if (k <= 0.01) return;
    final rect = Offset.zero & size;
    final hiAlpha = (tokens.isDark ? 0.16 : 0.11) * k;
    final loAlpha = (tokens.isDark ? 0.03 : 0.04) * k;
    final hiColor = (tokens.isDark ? const Color(0xFFFBFBFA) : const Color(0xFF1D1E1E))
        .withValues(alpha: hiAlpha);
    final loColor = (tokens.isDark ? const Color(0xFFFBFBFA) : const Color(0xFF1D1E1E))
        .withValues(alpha: loAlpha);

    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = rimThickness.clamp(0.75, 1.25)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [hiColor, loColor, hiColor.withValues(alpha: hiAlpha * 0.45)],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant LivingBubbleOverlayPainter oldDelegate) =>
      oldDelegate.path != path ||
      oldDelegate.tokens.isDark != tokens.isDark ||
      (oldDelegate.intensity - intensity).abs() > 0.02;
}

/// Tactile precision monochrome mechanical shutter button painter:
/// - Outer ring 80–86 dp (`#FBFBFA` on dark `#121314`, `#1D1E1E` on light `#F8F8F6`)
/// - Exact 5 dp breathing gap between outer ring and solid core
/// - Subtle machined inner shading on press for Leica/iPhone-Pro tactility
class BubbleShutterPainter extends CustomPainter {
  const BubbleShutterPainter({
    required this.tokens,
    required this.pressFactor,
    required this.recordProgress,
    this.isRecording = false,
    this.shimmerPhase = 0.0,
    this.advancedReflections = false,
  });

  final JotlookThemeTokens tokens;
  final double pressFactor;
  final double recordProgress;
  final bool isRecording;
  final double shimmerPhase;
  final bool advancedReflections;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    const ringStroke = 2.8;
    const gapToCore = 5.0;
    final outerR = (size.shortestSide / 2.0) - (ringStroke / 2.0);
    final ink = tokens.textPrimary;
    final p = pressFactor.clamp(0.0, 1.0);

    // 1. Subtle resting ambient separation beneath shutter
    if (tokens.isDark) {
      canvas.drawCircle(
        center + const Offset(0, 3),
        outerR,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.36)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );
    }

    // 2. Crisp machined outer ring
    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringStroke
        ..color = ink.withValues(alpha: 0.94 - 0.08 * p),
    );

    // 3. Solid core separated by exact 5 dp gap; compresses cleanly on press
    final coreBaseR =
        (outerR - (ringStroke / 2.0) - gapToCore).clamp(16.0, outerR);
    final coreR = coreBaseR * (1.0 - 0.075 * p);

    if (isRecording) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: center,
            width: coreR * 0.84,
            height: coreR * 0.84,
          ),
          const Radius.circular(8.0),
        ),
        Paint()..color = tokens.error,
      );
    } else {
      final coreRect = Rect.fromCircle(center: center, radius: coreR);
      final topTone = tokens.isDark
          ? const Color(0xFFFFFFFF)
          : const Color(0xFF282A2C);
      final botTone = tokens.isDark
          ? const Color(0xFFECECE8)
          : const Color(0xFF141516);
      canvas.drawCircle(
        center,
        coreR,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [topTone, botTone],
          ).createShader(coreRect),
      );
      // Ultra-subtle tactile inner micro-chamfer
      canvas.drawCircle(
        center,
        coreR - 1.0,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = (tokens.isDark ? Colors.white : Colors.black)
              .withValues(alpha: tokens.isDark ? 0.35 : 0.12),
      );
    }

    // 4. Optional progress arc when recording
    if (recordProgress > 0.005) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: outerR),
        -math.pi / 2.0,
        2.0 * math.pi * recordProgress.clamp(0.0, 1.0),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round
          ..color = ink,
      );
    }
  }

  @override
  bool shouldRepaint(covariant BubbleShutterPainter oldDelegate) =>
      oldDelegate.tokens.isDark != tokens.isDark ||
      (oldDelegate.pressFactor - pressFactor).abs() > 0.005 ||
      (oldDelegate.recordProgress - recordProgress).abs() > 0.005 ||
      oldDelegate.isRecording != isRecording;
}

/// Precision deformable preview rim painter: razor-thin optical edge opening
/// cleanly right at the active connected liquid pinch neck.
class DeformableLivingBubbleRimPainter extends CustomPainter {
  const DeformableLivingBubbleRimPainter({
    required this.spec,
    required this.blobHalf,
    required this.impulses,
    required this.tokens,
    this.magnet,
    this.lightShift = Offset.zero,
    this.shimmerPhase = 0.0,
    this.advancedReflections = false,
  });

  final OrganicBlobSpec spec;
  final double blobHalf;
  final List<PreviewPinchImpulse> impulses;
  final JotlookThemeTokens tokens;
  final PreviewMagnetAttraction? magnet;
  final Offset lightShift;
  final double shimmerPhase;
  final bool advancedReflections;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final path = DeformablePreviewContour.buildPath(
      center: center,
      blobHalf: blobHalf,
      spec: spec,
      impulses: impulses,
      magnet: magnet,
    );
    final rect = Offset.zero & size;
    final hiAlpha = tokens.isDark ? 0.16 : 0.10;
    final loAlpha = tokens.isDark ? 0.03 : 0.04;
    final ink = tokens.isDark ? const Color(0xFFFBFBFA) : const Color(0xFF1D1E1E);

    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            ink.withValues(alpha: hiAlpha),
            ink.withValues(alpha: loAlpha),
            ink.withValues(alpha: hiAlpha * 0.45),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant DeformableLivingBubbleRimPainter oldDelegate) {
    if (impulses.isNotEmpty || oldDelegate.impulses.isNotEmpty) return true;
    if (magnet != null || oldDelegate.magnet != null) return true;
    if ((blobHalf - oldDelegate.blobHalf).abs() > 0.1) return true;
    if (tokens.isDark != oldDelegate.tokens.isDark) return true;
    return !DeformablePreviewContour.specsClose(spec, oldDelegate.spec);
  }
}
