import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/organic_blob.dart';

/// Immutable record for a single independent V5 540ms liquid pinch-off flight.
///
/// Timeline (per Jetlook V5 Section 4):
/// - `0–65 ms` (`0.000..0.120`): shutter 92%, mother compresses max 2.5%.
/// - `65–180 ms` (`0.120..0.333`): bottom rim of preview bulges toward the
///   `Kỷ niệm` thumbnail; captured photo buds out inside a true C1-smooth
///   continuous hourglass liquid neck (`MetaballPinchGeometry`) carrying the
///   actual captured photo image seamlessly from mother into child.
/// - `180–320 ms` (`0.333..0.593`): neck detaches cleanly; child droplet
///   shrinks to `34%` and flies along a curved Bézier trajectory down to the
///   29 dp thumbnail while the live camera runs beneath.
/// - `320–540 ms` (`0.593..1.000`): droplet converges into the thumbnail center
///   (triggering max +8% thumb pulse) while the mother frame rebounds into a
///   fresh distinct silhouette.
class V5PinchFlight {
  V5PinchFlight({
    required this.id,
    required this.controller,
    required this.blobSpec,
    required this.previewCenter,
    required this.previewDiameter,
    required this.targetThumbCenter,
    required this.targetThumbDiameter,
    this.previewBytes,
    this.tempFilePath,
    this.mirrorHorizontal = false,
    this.reduceMotion = false,
  });

  final String id;
  final AnimationController controller;
  final OrganicBlobSpec blobSpec;
  final Offset previewCenter;
  final double previewDiameter;
  final Offset targetThumbCenter;
  final double targetThumbDiameter;
  final Uint8List? previewBytes;
  final String? tempFilePath;
  final bool mirrorHorizontal;
  final bool reduceMotion;

  static const double tPressEnd = 65.0 / 540.0; // ~0.1204
  static const double tNeckSnap = 180.0 / 540.0; // ~0.3333
  static const double tArrive = 320.0 / 540.0; // ~0.5926
}

/// RepaintBoundary-isolated overlay rendering all active V5 liquid pinch-off
/// flights concurrently without repainting the live native CameraX preview.
class V5PinchDropOverlay extends StatelessWidget {
  const V5PinchDropOverlay({
    super.key,
    required this.flights,
  });

  final List<V5PinchFlight> flights;

  @override
  Widget build(BuildContext context) {
    if (flights.isEmpty) return const SizedBox.shrink();
    final tokens = context.tokens;
    return IgnorePointer(
      child: RepaintBoundary(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final f in flights)
              _SinglePinchFlightWidget(
                key: ValueKey('v5_flight_${f.id}'),
                flight: f,
                tokens: tokens,
              ),
          ],
        ),
      ),
    );
  }
}

class _SinglePinchFlightWidget extends StatelessWidget {
  const _SinglePinchFlightWidget({
    super.key,
    required this.flight,
    required this.tokens,
  });

  final V5PinchFlight flight;
  final JotlookThemeTokens tokens;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: flight.controller,
      builder: (context, child) {
        final t = flight.controller.value.clamp(0.0, 1.0);
        if (t >= 1.0) return const SizedBox.shrink();

        // Reduce motion: clean 100ms crossfade directly at the Kỷ niệm thumbnail
        if (flight.reduceMotion) {
          final opacity = (1.0 - t).clamp(0.0, 1.0);
          final d = flight.targetThumbDiameter;
          return Positioned(
            left: flight.targetThumbCenter.dx - d / 2,
            top: flight.targetThumbCenter.dy - d / 2,
            width: d,
            height: d,
            child: Opacity(
              opacity: opacity,
              child: ClipPath(
                clipper: OrganicBlobClipper(flight.blobSpec),
                child: child!,
              ),
            ),
          );
        }

        // Wait until press confirmation finishes (0..65ms) before budding out
        if (t < V5PinchFlight.tPressEnd) {
          return const SizedBox.shrink();
        }

        final motherHalf = flight.previewDiameter / 2.0;
        final motherBottomAnchor = Offset(
          flight.previewCenter.dx,
          flight.previewCenter.dy + motherHalf * 0.88,
        );
        final target = flight.targetThumbCenter;
        final child34 = flight.previewDiameter * 0.34;
        final thumbD = flight.targetThumbDiameter;

        // Lateral curve control point so the flight arcs naturally toward thumb
        final mid = Offset.lerp(motherBottomAnchor, target, 0.5)!;
        final curveSign = target.dx <= motherBottomAnchor.dx ? -1.0 : 1.0;
        final controlPt = Offset(
          mid.dx + curveSign * (flight.previewDiameter * 0.14),
          mid.dy - 14.0,
        );

        // STAGE 2 (65–180 ms): Continuous C1-smooth hourglass metaball bud
        // carrying the REAL captured photo image through both neck & droplet!
        if (t < V5PinchFlight.tNeckSnap) {
          final u = ((t - V5PinchFlight.tPressEnd) /
                  (V5PinchFlight.tNeckSnap - V5PinchFlight.tPressEnd))
              .clamp(0.0, 1.0);
          final eased = Curves.easeOutCubic.transform(u);
          final diameter = ui.lerpDouble(
            flight.previewDiameter * 0.28,
            child34 * 1.05,
            eased,
          )!;
          final childCenter = Offset(
            ui.lerpDouble(motherBottomAnchor.dx, controlPt.dx, 0.22 * eased)!,
            motherBottomAnchor.dy + diameter * (0.28 + 0.44 * eased),
          );
          final geo = MetaballPinchPathBuilder.build(
            motherRoot: motherBottomAnchor - const Offset(0, 6),
            childCenter: childCenter,
            childRadius: diameter / 2.0,
            spec: flight.blobSpec,
            connectProgress: u,
          );
          final bounds = geo.fillPath.getBounds().inflate(6.0);
          final localPath = geo.fillPath.shift(-bounds.topLeft);
          final localRim = geo.rimPath.shift(-bounds.topLeft);

          return Positioned(
            left: bounds.left,
            top: bounds.top,
            width: math.max(1.0, bounds.width),
            height: math.max(1.0, bounds.height),
            child: Opacity(
              opacity: (0.45 + 0.55 * eased).clamp(0.0, 1.0),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipPath(
                    clipper: _DirectPathClipper(localPath),
                    child: child!,
                  ),
                  CustomPaint(
                    painter: _MetaballRimPainter(
                      rimPath: localRim,
                      isDark: tokens.isDark,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        // STAGE 3 (180–320 ms) & STAGE 4 (320–540 ms):
        // Detached organic droplet arcs along Bézier curve and merges into 29 dp thumb
        final startPt = Offset(
          ui.lerpDouble(motherBottomAnchor.dx, controlPt.dx, 0.22)!,
          motherBottomAnchor.dy + (child34 * 1.05) * 0.72,
        );
        final preLandPt = Offset.lerp(startPt, target, 0.84)!;

        late Offset center;
        late double diameter;
        late double opacity;
        double stretchY = 1.0;
        double flightAngle = 0.0;

        if (t < V5PinchFlight.tArrive) {
          final u = ((t - V5PinchFlight.tNeckSnap) /
                  (V5PinchFlight.tArrive - V5PinchFlight.tNeckSnap))
              .clamp(0.0, 1.0);
          final eased = Curves.easeInOutCubic.transform(u);
          center = _quadBezier(startPt, controlPt, preLandPt, eased);
          // Subtle droplet velocity elongation along flight tangent
          final nextPt = _quadBezier(
            startPt,
            controlPt,
            preLandPt,
            (eased + 0.04).clamp(0.0, 1.0),
          );
          final dir = nextPt - center;
          if (dir.distance > 0.5) {
            flightAngle = math.atan2(dir.dy, dir.dx) - math.pi / 2.0;
          }
          stretchY = 1.0 + 0.10 * math.sin(u * math.pi);
          diameter = ui.lerpDouble(child34 * 1.05, child34 * 0.66, eased)!;
          opacity = 1.0;
        } else {
          final u = ((t - V5PinchFlight.tArrive) /
                  (1.0 - V5PinchFlight.tArrive))
              .clamp(0.0, 1.0);
          final eased = Curves.easeOutCubic.transform(u);
          center = Offset.lerp(preLandPt, target, eased)!;
          diameter = ui.lerpDouble(child34 * 0.66, thumbD, eased)!;
          opacity =
              (u > 0.72) ? (1.0 - (u - 0.72) / 0.28).clamp(0.0, 1.0) : 1.0;
        }

        return Positioned(
          left: center.dx - diameter / 2.0,
          top: center.dy - diameter / 2.0,
          width: diameter,
          height: diameter,
          child: Opacity(
            opacity: opacity,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..rotateZ(flightAngle * 0.35)
                ..scaleByDouble(1.0 / math.sqrt(stretchY), stretchY, 1.0, 1.0),
              child: ClipPath(
                clipper: OrganicBlobClipper(flight.blobSpec),
                child: child!,
              ),
            ),
          ),
        );
      },
      child: _buildSnapshotWidget(),
    );
  }

  Widget _buildSnapshotWidget() {
    Widget img;
    if (flight.previewBytes != null && flight.previewBytes!.isNotEmpty) {
      img = Image.memory(
        flight.previewBytes!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
      );
    } else if (flight.tempFilePath != null &&
        flight.tempFilePath!.isNotEmpty &&
        File(flight.tempFilePath!).existsSync()) {
      final raw = Image.file(
        File(flight.tempFilePath!),
        fit: BoxFit.cover,
        cacheWidth: 240,
        gaplessPlayback: true,
      );
      img = flight.mirrorHorizontal
          ? Transform.flip(flipX: true, child: raw)
          : raw;
    } else {
      img = ColoredBox(color: tokens.surfaceElevated);
    }
    return img;
  }

  static Offset _quadBezier(Offset p0, Offset p1, Offset p2, double t) {
    final inv = 1.0 - t;
    return Offset(
      inv * inv * p0.dx + 2 * inv * t * p1.dx + t * t * p2.dx,
      inv * inv * p0.dy + 2 * inv * t * p1.dy + t * t * p2.dy,
    );
  }
}

class _DirectPathClipper extends CustomClipper<Path> {
  const _DirectPathClipper(this.path);
  final Path path;

  @override
  Path getClip(Size size) => path;

  @override
  bool shouldReclip(covariant _DirectPathClipper oldClipper) => true;
}

class _MetaballRimPainter extends CustomPainter {
  const _MetaballRimPainter({
    required this.rimPath,
    required this.isDark,
  });

  final Path rimPath;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      rimPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round
        ..color = (isDark ? const Color(0xFFFBFBFA) : const Color(0xFF1D1E1E))
            .withValues(alpha: isDark ? 0.18 : 0.12),
    );
  }

  @override
  bool shouldRepaint(covariant _MetaballRimPainter oldDelegate) => true;
}
