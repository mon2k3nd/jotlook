import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/graphics/living_bubble_painter.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/film_looks.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_widgets.dart';

/// Honest persistence status rendered on each floating memory bubble.
enum CaptureBubbleSaveState {
  saving,
  saved,
  failed,
}

/// Unified WYSIWYG image renderer for a photo bubble across all phases:
/// 1. Persisted final square thumbnail (`relativeThumbPath`)
/// 2. Raw captured JPEG (`tempFilePath`) with automatic front-cam mirror fix
/// 3. Instant 0ms live preview bitmap snapshot (`previewBytes`)
class BubblePhotoImage extends StatelessWidget {
  const BubblePhotoImage({
    super.key,
    required this.tempFilePath,
    required this.tokens,
    this.relativeThumbPath,
    this.relativeImagePath,
    this.previewBytes,
    this.mirrorTempPreview = false,
    this.filmLook = JotlookFilmLook.original,
    this.unbakedQuarterTurns = 0,
    this.rotationEpoch = 0,
    this.alignment = Alignment.center,
    this.cacheWidth = 200,
  });

  final String tempFilePath;
  final String? relativeThumbPath;
  final String? relativeImagePath;
  final Uint8List? previewBytes;
  final bool mirrorTempPreview;
  final JotlookFilmLook filmLook;
  final int unbakedQuarterTurns;
  final int rotationEpoch;
  final AlignmentGeometry alignment;
  final int cacheWidth;
  final JotlookThemeTokens tokens;

  @override
  Widget build(BuildContext context) {
    Widget photo;
    final filter = filmLook.colorFilter;
    final hiResPath =
        (cacheWidth > 240 && relativeImagePath != null)
            ? relativeImagePath
            : relativeThumbPath;
    if (hiResPath != null) {
      // Keep the instant hot 200px thumb or memory preview directly beneath
      // while a larger hero decode (e.g. 720px composer) completes so the
      // bubble NEVER flashes blank/grey during morph transitions!
      final primary = RelativeImage(
        key: ValueKey('${hiResPath}_${cacheWidth}_$rotationEpoch'),
        relativePath: hiResPath,
        alignment: alignment,
        cacheWidth: cacheWidth,
        fit: BoxFit.cover,
        fadeIn: cacheWidth > 240,
      );
      if (cacheWidth > 240 &&
          (relativeThumbPath != null ||
              (previewBytes != null && previewBytes!.isNotEmpty))) {
        photo = Stack(
          fit: StackFit.expand,
          children: [
            if (previewBytes != null && previewBytes!.isNotEmpty)
              _fallbackMemoryOrSlot()
            else
              Container(color: tokens.slotEmpty),
            if (relativeThumbPath != null)
              RelativeImage(
                key: ValueKey('base_${relativeThumbPath}_$rotationEpoch'),
                relativePath: relativeThumbPath!,
                alignment: alignment,
                cacheWidth: 200,
                fit: BoxFit.cover,
                fadeIn: false,
              ),
            primary,
          ],
        );
      } else {
        photo = primary;
      }
    } else if (tempFilePath.isNotEmpty) {
      final raw = Image.file(
        File(tempFilePath),
        fit: BoxFit.cover,
        alignment: alignment,
        cacheWidth: cacheWidth,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _fallbackMemoryOrSlot(),
      );
      photo = mirrorTempPreview ? Transform.flip(flipX: true, child: raw) : raw;
      if (filter != null) {
        photo = ColorFiltered(colorFilter: filter, child: photo);
      }
    } else {
      photo = _fallbackMemoryOrSlot();
      if (filter != null) {
        photo = ColorFiltered(colorFilter: filter, child: photo);
      }
    }

    if (unbakedQuarterTurns == 0 && rotationEpoch == 0) {
      return photo;
    }
    return AnimatedRotation(
      key: ValueKey('rot_epoch_$rotationEpoch'),
      turns: unbakedQuarterTurns * 0.25,
      duration: const Duration(milliseconds: 260),
      curve: kEditorialCurve,
      child: photo,
    );
  }

  Widget _fallbackMemoryOrSlot() {
    if (previewBytes != null && previewBytes!.isNotEmpty) {
      return Image.memory(
        previewBytes!,
        fit: BoxFit.cover,
        alignment: alignment,
        cacheWidth: cacheWidth,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => Container(color: tokens.slotEmpty),
      );
    }
    return Container(color: tokens.slotEmpty);
  }
}

/// Deterministic single-source-of-truth geometry for the Camera screen so the
/// header icons never shift, the deformable preview has bleed headroom for
/// outward liquid pinches, and the 5 bubbles sit at an exact tight gap along
/// the preview's upper organic contour on every phone aspect ratio.
class CameraStageGeometry {
  const CameraStageGeometry({
    required this.bodySize,
    required this.previewCenter,
    required this.previewDiameter,
    required this.calendarCenter,
  });

  static const double headerHeight = 56.0;
  static const double headerButtonSlot = 48.0;
  static const double headerHorizontalPadding = 14.0;
  static const double tagBandHeight = 0.0;
  static const double shutterHeight = 96.0;
  static const double bottomStripHeight = 46.0;

  /// Extra symmetric headroom around the resting preview box so outward liquid
  /// cusps during pinch-off are never clipped while keeping AndroidView strictly
  /// inside positive display bounds (`left >= 0`, `width <= bodySize.width`).
  static const double previewBleed = 20.0;

  final Size bodySize;
  final Offset previewCenter;
  final double previewDiameter;
  final Offset calendarCenter;

  double get blobHalf => previewDiameter / 2.0;
  double get previewBoxSize => previewDiameter + previewBleed * 2.0;

  factory CameraStageGeometry.fromBodySize(Size bodySize) {
    final stageTop = headerHeight;
    final bottomControlsTotal = shutterHeight + bottomStripHeight;
    final stageHeight = math.max(
      210.0,
      bodySize.height - headerHeight - bottomControlsTotal,
    );

    // Reserve an airy floating sky zone above the preview so 1-3 floating
    // memory bubbles drift naturally without covering the viewfinder or shutter.
    final bubbleSky = (stageHeight * 0.215).clamp(78.0, 128.0);
    final safeMaxWidth = math.max(160.0, bodySize.width - previewBleed * 2.0);
    final maxByWidth =
        math.min(bodySize.width * 0.89, safeMaxWidth).clamp(160.0, 420.0);
    final maxByHeight =
        (stageHeight - bubbleSky - previewBleed).clamp(160.0, 420.0);
    final previewDiameter = math.min(maxByWidth, maxByHeight);
    final blobHalf = previewDiameter / 2.0;

    final groupHeight = bubbleSky + previewDiameter;
    final extraV = math.max(0.0, stageHeight - groupHeight);
    final previewTop = stageTop + bubbleSky + extraV * 0.44;
    final previewCenter = Offset(bodySize.width / 2.0, previewTop + blobHalf);

    // Bottom-left Latest Memory Thumbnail target for magnetic tuck-to-Memories
    final calendarCenter = Offset(
      52.0,
      bodySize.height - bottomStripHeight - shutterHeight * 0.5,
    );

    return CameraStageGeometry(
      bodySize: bodySize,
      previewCenter: previewCenter,
      previewDiameter: previewDiameter,
      calendarCenter: calendarCenter,
    );
  }

  /// Smooth superellipse reference radius of the camera preview at polar angle
  /// [theta] (`-pi/2` = 12 o'clock).
  double smoothRimRadius(double theta) {
    final cosT = math.cos(theta).abs();
    final sinT = math.sin(theta).abs();
    const p = 3.2;
    final squircleNorm = math.pow(
      math.pow(cosT, p) + math.pow(sinT, p),
      -1.0 / p,
    );
    return blobHalf * 0.96 * (0.65 + 0.35 * squircleNorm) * 0.955;
  }

  /// Exact resting contour point on the camera preview at polar angle [theta].
  Offset previewRimPoint({
    required double theta,
    OrganicBlobSpec? spec,
  }) {
    if (spec != null) {
      return OrganicBlobPathGenerator.pointAtAngle(
        center: previewCenter,
        half: blobHalf,
        spec: spec,
        theta: theta,
      );
    }
    final r = smoothRimRadius(theta);
    return Offset(
      previewCenter.dx + r * math.cos(theta),
      previewCenter.dy + r * math.sin(theta),
    );
  }
}

/// Sympathetic air/surface-tension shockwave radiated when a neighboring
/// droplet pinches off or pops, causing nearby droplets to subtly nudge and
/// quiver with realistic liquid inertia.
class BubbleShockwaveImpulse {
  const BubbleShockwaveImpulse({
    required this.id,
    required this.origin,
    required this.strength,
    required this.animation,
    this.ignoreMomentId,
  });

  final int id;
  final Offset origin;
  final double strength;
  final Animation<double> animation;
  final String? ignoreMomentId;
}

/// Represents a freshly captured photo soap bubble that pinches out of the
/// organic camera preview and drifts freely across the open sky above it with
/// its own persistent random size and organic air-current physics.
class CapturedPhotoBubble {
  const CapturedPhotoBubble({
    required this.momentId,
    required this.tempFilePath,
    required this.blobSpec,
    required this.spawnPreviewSpec,
    required this.createdAt,
    required this.phase,
    required this.budThetaRad,
    required this.burstSeed,
    required this.pinchAnimation,
    required this.maxPull,
    this.diameter = 48.0,
    this.initialCenter,
    this.previewBytes,
    this.mirrorTempPreview = false,
    this.filmLook = JotlookFilmLook.original,
    this.quarterTurns = 0,
    this.bakedQuarterTurns = 0,
    this.relativeThumbPath,
    this.relativeImagePath,
    this.journeyId,
    this.hasAudio = false,
    this.hasVideo = false,
    this.isTimeLocked = false,
    this.saveState = CaptureBubbleSaveState.saved,
  });

  final String momentId;
  final String tempFilePath;
  final Uint8List? previewBytes;
  final bool mirrorTempPreview;
  final JotlookFilmLook filmLook;
  final int quarterTurns;
  final int bakedQuarterTurns;
  final String? relativeThumbPath;
  final String? relativeImagePath;
  final OrganicBlobSpec blobSpec;

  /// Exact preview contour spec frozen at the moment this bubble budded,
  /// ensuring zero jump on the liquid neck root even during rapid-fire shots.
  final OrganicBlobSpec spawnPreviewSpec;
  final String? journeyId;
  final bool hasAudio;
  final bool hasVideo;
  final bool isTimeLocked;
  final CaptureBubbleSaveState saveState;
  final DateTime createdAt;
  final double phase;

  /// Persistent random diameter (36..62dp) assigned uniquely at birth.
  final double diameter;

  /// Optional initial sky position (used for restored drafts or unit tests).
  final Offset? initialCenter;

  /// Polar angle around [CameraStageGeometry.previewCenter] (`-pi/2` = top)
  /// where this droplet physically pinches out of the live camera preview.
  final double budThetaRad;
  final int burstSeed;

  /// Shared VSync animation driving BOTH the preview's localized liquid cusp
  /// deformation AND this droplet's unified metaball neck pinch-off.
  final Animation<double> pinchAnimation;

  /// Peak outward displacement (logical px) pulled on the preview rim.
  final double maxPull;

  int get unbakedQuarterTurns => quarterTurns - bakedQuarterTurns;

  CapturedPhotoBubble copyWith({
    String? tempFilePath,
    String? relativeThumbPath,
    String? relativeImagePath,
    Animation<double>? pinchAnimation,
    int? quarterTurns,
    int? bakedQuarterTurns,
    String? journeyId,
    bool clearJourneyId = false,
    bool? hasAudio,
    bool? hasVideo,
    bool? isTimeLocked,
    CaptureBubbleSaveState? saveState,
  }) {
    return CapturedPhotoBubble(
      momentId: momentId,
      tempFilePath: tempFilePath ?? this.tempFilePath,
      previewBytes: previewBytes,
      mirrorTempPreview: mirrorTempPreview,
      filmLook: filmLook,
      quarterTurns: quarterTurns ?? this.quarterTurns,
      bakedQuarterTurns: bakedQuarterTurns ?? this.bakedQuarterTurns,
      relativeThumbPath: relativeThumbPath ?? this.relativeThumbPath,
      relativeImagePath: relativeImagePath ?? this.relativeImagePath,
      blobSpec: blobSpec,
      spawnPreviewSpec: spawnPreviewSpec,
      journeyId: clearJourneyId ? null : (journeyId ?? this.journeyId),
      hasAudio: hasAudio ?? this.hasAudio,
      hasVideo: hasVideo ?? this.hasVideo,
      isTimeLocked: isTimeLocked ?? this.isTimeLocked,
      saveState: saveState ?? this.saveState,
      createdAt: createdAt,
      phase: phase,
      diameter: diameter,
      initialCenter: initialCenter,
      budThetaRad: budThetaRad,
      burstSeed: burstSeed,
      pinchAnimation: pinchAnimation ?? this.pinchAnimation,
      maxPull: maxPull,
    );
  }
}

/// Snapshot of a bubble's live position/size for composer launch, overflow pop,
/// or waterfall calendar stash.
class BubbleArcSlot {
  const BubbleArcSlot({
    required this.center,
    required this.size,
    required this.depth,
    required this.tiltRad,
    required this.angleRad,
    required this.thetaRad,
  });

  /// Center position relative to the Camera body Stack (`SafeArea` origin).
  final Offset center;
  final double size;
  final double depth;
  final double tiltRad;
  final double angleRad;
  final double thetaRad;
}

/// Spawn parameters sampled randomly when a new photo soap bubble is born.
class SoapBubbleSpawnPlan {
  const SoapBubbleSpawnPlan({
    required this.diameter,
    required this.budThetaRad,
    required this.initialCenter,
    required this.maxPull,
    required this.phase,
  });

  final double diameter;
  final double budThetaRad;
  final Offset initialCenter;
  final double maxPull;
  final double phase;
}

/// Live physics body for a single drifting soap bubble.
class SoapBubbleBody {
  SoapBubbleBody({
    required this.momentId,
    required this.pos,
    required this.vel,
    required this.radius,
    required this.seed,
    required this.attachedToPinch,
  });

  final String momentId;
  Offset pos;
  Offset vel;
  double radius;
  final double seed;
  bool attachedToPinch;
  bool isDragging = false;
  double age = 0.0;
  double wobbleAmp = 0.0;
  double wobbleAxisRad = -math.pi / 2.0;
  double wobblePhase = 0.0;
}

/// Real-time 2D soap-bubble physics engine:
/// - Each bubble is born with a unique random size (36..62dp) and random
///   pinch-off spot along the curved organic preview rim.
/// - Once snapped free, bubbles drift organically on multi-harmonic indoor air
///   currents, gently float with phone tilt, cushion elastically off each other
///   with quadrupole jelly squish, bounce softly off the organic preview rim &
///   screen edges, and scatter gracefully when a bubble is dragged or popped.
class SoapBubbleSimulation extends ChangeNotifier {
  final Map<String, SoapBubbleBody> _bodies = {};
  double _idleSeconds = 0.0;

  Iterable<SoapBubbleBody> get bodies => _bodies.values;

  SoapBubbleBody? bodyOf(String momentId) => _bodies[momentId];

  void wakeUp() {
    _idleSeconds = 0.0;
  }

  /// Picks a genuinely random diameter (contrasting with existing bubbles) and
  /// an organic non-crowded pinch angle + initial sky point.
  SoapBubbleSpawnPlan pickRandomSpawn({
    required CameraStageGeometry stage,
    required OrganicBlobSpec previewSpec,
    required math.Random rng,
    bool startFloatingInSky = false,
  }) {
    final widthScale = (stage.bodySize.width / 390.0).clamp(0.86, 1.06);
    final minDia = 36.0 * widthScale;
    final maxDia = 61.0 * widthScale;

    // Sample 5 random diameters & favor variety vs existing active bubbles
    var chosenDia = minDia + rng.nextDouble() * (maxDia - minDia);
    if (_bodies.isNotEmpty) {
      var bestScore = -1.0;
      for (var k = 0; k < 5; k++) {
        final cand = minDia + rng.nextDouble() * (maxDia - minDia);
        var nearestDiff = double.infinity;
        for (final b in _bodies.values) {
          final diff = (cand - b.radius * 2.0).abs();
          if (diff < nearestDiff) nearestDiff = diff;
        }
        final score = nearestDiff + rng.nextDouble() * 8.0;
        if (score > bestScore) {
          bestScore = score;
          chosenDia = cand;
        }
      }
    }
    final r = chosenDia * 0.5;
    final maxPull = (chosenDia * 0.36).clamp(15.0, 21.0);

    // Monte Carlo random sampling across the entire upper sky zone to find an
    // organic, unpredictable spot with breathing room from existing bubbles.
    final minX = r + 14.0;
    final maxX = math.max(minX + 1.0, stage.bodySize.width - r - 14.0);
    final minY = CameraStageGeometry.headerHeight + r + 8.0;

    var bestCenter = Offset(
      stage.previewCenter.dx + (rng.nextDouble() - 0.5) * stage.blobHalf * 1.1,
      minY + 18.0,
    );
    var bestTheta = -math.pi / 2.0 + (rng.nextDouble() - 0.5) * 1.15;
    var bestScore = -1e9;

    for (var k = 0; k < 22; k++) {
      final angleRad = (rng.nextDouble() * 2.0 - 1.0) * 0.68; // ~±39°
      final theta = -math.pi / 2.0 + angleRad;
      final rimPt = stage.previewRimPoint(theta: theta, spec: previewSpec);
      final lowY = rimPt.dy - r - 12.0;
      final effectiveLowY = math.max(minY, lowY);
      final skyY = effectiveLowY <= minY
          ? minY
          : ui.lerpDouble(minY, effectiveLowY, rng.nextDouble())!;

      final spreadX = stage.previewCenter.dx +
          (stage.blobHalf + 18.0 + rng.nextDouble() * 30.0) *
              math.sin(angleRad) +
          (rng.nextDouble() - 0.5) * 24.0;
      final cx = spreadX.clamp(minX, maxX).toDouble();
      var pt = Offset(cx, skyY);

      // Push strictly outside the curved organic preview rim
      final vec = pt - stage.previewCenter;
      final actualTheta = math.atan2(vec.dy, vec.dx);
      final actualRimR = OrganicBlobPathGenerator.radiusAtAngle(
        theta: actualTheta,
        half: stage.blobHalf,
        spec: previewSpec,
      );
      final minDistRim = actualRimR + r + 11.0;
      if (vec.distance < minDistRim && vec.distance > 1.0) {
        pt = stage.previewCenter + (vec / vec.distance) * minDistRim;
        pt = Offset(
          pt.dx.clamp(minX, maxX).toDouble(),
          math.max(pt.dy, minY),
        );
      }

      var minNeighborClearance = 140.0;
      for (final b in _bodies.values) {
        final clear = (pt - b.pos).distance - (r + b.radius);
        if (clear < minNeighborClearance) minNeighborClearance = clear;
      }
      // Random perturbation ensures two sessions never pick the exact same spot
      final score = minNeighborClearance.clamp(-80.0, 42.0) +
          rng.nextDouble() * 22.0;
      if (score > bestScore) {
        bestScore = score;
        bestCenter = pt;
        bestTheta = theta;
      }
    }

    final outDir = Offset(math.cos(bestTheta), math.sin(bestTheta));
    final snapRim = stage.previewRimPoint(theta: bestTheta, spec: previewSpec);
    final spawnCenter = startFloatingInSky
        ? bestCenter
        : snapRim + outDir * (maxPull + r + 8.0);

    return SoapBubbleSpawnPlan(
      diameter: chosenDia,
      budThetaRad: bestTheta,
      initialCenter: spawnCenter,
      maxPull: maxPull,
      phase: rng.nextDouble() * math.pi * 2.0,
    );
  }

  /// Syncs physics bodies with the active list of [CapturedPhotoBubble]s.
  void syncBubbles(
    List<CapturedPhotoBubble> bubbles,
    CameraStageGeometry stage,
    OrganicBlobSpec previewSpec,
  ) {
    final activeIds = <String>{};
    for (final b in bubbles) {
      activeIds.add(b.momentId);
      final existing = _bodies[b.momentId];
      if (existing == null) {
        final r = b.diameter * 0.5;
        final outDir = Offset(math.cos(b.budThetaRad), math.sin(b.budThetaRad));
        final rim = stage.previewRimPoint(
          theta: b.budThetaRad,
          spec: b.spawnPreviewSpec,
        );
        final snapPos = rim + outDir * (b.maxPull + r + 8.0);
        final attached = b.pinchAnimation.value < PreviewPinchImpulse.snapT;
        final startPos = attached ? snapPos : (b.initialCenter ?? snapPos);
        final rng = math.Random(b.burstSeed);
        final initVel = attached
            ? Offset.zero
            : Offset(
                (rng.nextDouble() - 0.5) * 22.0,
                -(8.0 + rng.nextDouble() * 14.0),
              );
        _bodies[b.momentId] = SoapBubbleBody(
          momentId: b.momentId,
          pos: startPos,
          vel: initVel,
          radius: r,
          seed: b.phase + (b.burstSeed % 97) * 0.17,
          attachedToPinch: attached,
        );
      } else {
        existing.radius = b.diameter * 0.5;
      }
    }
    _bodies.removeWhere((id, _) => !activeIds.contains(id));
  }

  /// Returns a [BubbleArcSlot] representing the bubble's live position & size.
  BubbleArcSlot liveSlotFor(
    CapturedPhotoBubble bubble, {
    required CameraStageGeometry stage,
  }) {
    final body = _bodies[bubble.momentId];
    final pos = body?.pos ??
        bubble.initialCenter ??
        Offset(
          stage.previewCenter.dx,
          CameraStageGeometry.headerHeight + bubble.diameter * 0.5 + 24.0,
        );
    final vec = pos - stage.previewCenter;
    final theta = vec.distance > 1.0
        ? math.atan2(vec.dy, vec.dx)
        : bubble.budThetaRad;
    final angleRad = theta + math.pi / 2.0;
    final sizeNorm = ((bubble.diameter - 36.0) / 25.0).clamp(0.0, 1.0);
    return BubbleArcSlot(
      center: pos,
      size: bubble.diameter,
      depth: ui.lerpDouble(0.78, 1.0, sizeNorm)!,
      tiltRad: (body?.vel.dx ?? 0.0).clamp(-40.0, 40.0) * 0.0022,
      angleRad: angleRad,
      thetaRad: theta,
    );
  }

  /// Direct finger tracking while dragging a bubble (transfers real momentum!).
  void updateDraggedBubble(String momentId, Offset worldCenter, double dt) {
    _idleSeconds = 0.0;
    final body = _bodies[momentId];
    if (body == null) return;
    body.isDragging = true;
    final safeDt = dt.clamp(0.008, 0.05);
    final newVel = (worldCenter - body.pos) / safeDt;
    body.vel = Offset.lerp(body.vel, newVel, 0.50)!;
    body.pos = worldCenter;
  }

  /// Releases drag back to free-floating air physics with real tactile toss momentum!
  void releaseDraggedBubble(String momentId, {Offset releaseVelocity = Offset.zero}) {
    _idleSeconds = 0.0;
    final body = _bodies[momentId];
    if (body == null) return;
    body.isDragging = false;
    body.vel = Offset(
      releaseVelocity.dx.clamp(-220.0, 220.0),
      releaseVelocity.dy.clamp(-220.0, 220.0),
    );
    final tossSpeed = body.vel.distance;
    body.wobbleAmp = (body.wobbleAmp + 0.06 + (tossSpeed / 1800.0)).clamp(0.0, 0.14);
    if (tossSpeed > 4.0) {
      body.wobbleAxisRad = math.atan2(body.vel.dy, body.vel.dx);
    }
  }

  /// Radiates a realistic air puff when a bubble pops, scattering nearby bubbles!
  void applyPopBlast(Offset origin, {double strength = 1.0}) {
    _idleSeconds = 0.0;
    for (final b in _bodies.values) {
      if (b.attachedToPinch || b.isDragging) continue;
      final delta = b.pos - origin;
      final dist = delta.distance;
      if (dist < 1.0 || dist > 220.0) continue;
      final prox = math.pow(1.0 - dist / 220.0, 1.3).toDouble();
      final dir = delta / dist;
      b.vel += dir * (115.0 * strength * prox);
      b.wobbleAmp = (b.wobbleAmp + 0.11 * prox * strength).clamp(0.0, 0.16);
      b.wobbleAxisRad = math.atan2(dir.dy, dir.dx);
    }
  }

  /// Advances the live soap-bubble physics by [dtSeconds] and notifies listeners.
  void step(
    double dtSeconds, {
    required List<CapturedPhotoBubble> bubbles,
    required CameraStageGeometry stage,
    required OrganicBlobSpec previewSpec,
    Offset tilt = Offset.zero,
  }) {
    syncBubbles(bubbles, stage, previewSpec);
    if (_bodies.isEmpty) return;

    final dt = dtSeconds.clamp(0.001, 0.033);
    if (tilt.distance > 0.18) {
      _idleSeconds = (_idleSeconds - dt * 2.0).clamp(0.0, 30.0);
    } else {
      _idleSeconds = (_idleSeconds + dt).clamp(0.0, 30.0);
    }
    // Gentle Idle Calm after 14s of stillness so resting bubbles stay serene
    final calmFrac = ((_idleSeconds - 14.0) / 4.0).clamp(0.0, 1.0);
    final airEnergy = ui.lerpDouble(1.0, 0.42, calmFrac)!;

    final bubbleById = {for (final b in bubbles) b.momentId: b};
    final list = _bodies.values.toList(growable: false);

    // 1. Pinch-release handoff + organic air currents + buoyancy + phone tilt
    for (final body in list) {
      final b = bubbleById[body.momentId];
      if (b == null) continue;
      body.age += dt;
      body.wobblePhase += dt * 7.8;
      body.wobbleAmp *= math.exp(-4.0 * dt);
      if (body.wobbleAmp < 0.001) body.wobbleAmp = 0.0;

      final rawT = b.pinchAnimation.value.clamp(0.0, 1.0);
      final outDir = Offset(math.cos(b.budThetaRad), math.sin(b.budThetaRad));
      if (rawT < PreviewPinchImpulse.snapT) {
        final rim = stage.previewRimPoint(
          theta: b.budThetaRad,
          spec: b.spawnPreviewSpec,
        );
        body.pos = rim + outDir * (b.maxPull + body.radius + 8.0);
        body.vel = Offset.zero;
        body.attachedToPinch = true;
        continue;
      }

      if (body.attachedToPinch) {
        // Just snapped free! Launch buoyantly upward into the sky with gentle
        // organic sideways drift + initial post-snap wobble!
        body.attachedToPinch = false;
        final rng = math.Random(b.burstSeed + 19);
        final tangent = Offset(-outDir.dy, outDir.dx);
        final sideDrift = (rng.nextDouble() - 0.5) * 48.0;
        final liftBoost = 54.0 + rng.nextDouble() * 38.0;
        body.vel = outDir * liftBoost + tangent * sideDrift;
        body.wobbleAmp = 0.13;
        body.wobbleAxisRad = b.budThetaRad;
      }

      if (body.isDragging) continue;

      // Multi-harmonic indoor air draft (calms softly after 14s idle)
      final s = body.seed;
      final t = body.age;
      final airX = (math.sin(t * 0.76 + s * 3.1) * 26.0 +
              math.cos(t * 1.48 + s * 6.7) * 15.0) *
          airEnergy;
      final airY = (math.cos(t * 0.64 + s * 4.3) * 21.0 +
              math.sin(t * 1.29 + s * 2.5) * 12.0) *
          airEnergy;

      // Smaller/lighter bubbles feel gently higher upward thermal buoyancy
      final sizeFrac = ((body.radius * 2.0 - 36.0) / 26.0).clamp(0.0, 1.0);
      final buoyancyY = ui.lerpDouble(-10.5, -2.0, sizeFrac)! * airEnergy;

      // Gentle phone-tilt air-column drift
      final tiltX = tilt.dx * 36.0;
      final tiltY = tilt.dy * 22.0;

      body.vel = Offset(
        body.vel.dx + (airX + tiltX) * dt,
        body.vel.dy + (airY + buoyancyY + tiltY) * dt,
      );

      // Soap-bubble air drag (smooth, feathery deceleration)
      final drag = math.exp(-1.55 * dt);
      body.vel = body.vel * drag;

      // Clamp speed so tossed soap bubbles glide briskly then settle dreamily
      final speed = body.vel.distance;
      const maxSpeed = 230.0;
      if (speed > maxSpeed) {
        body.vel = body.vel * (maxSpeed / speed);
      }

      body.pos += body.vel * dt;
    }

    // 2. Soft elastic soap-bubble-to-bubble collisions (2 passes for crisp zero-overlap)
    for (var pass = 0; pass < 2; pass++) {
      for (var i = 0; i < list.length; i++) {
        final a = list[i];
        if (a.attachedToPinch) continue;
        for (var j = i + 1; j < list.length; j++) {
          final b = list[j];
          if (b.attachedToPinch) continue;
          final delta = b.pos - a.pos;
          final dist = delta.distance;
          final minDist = a.radius + b.radius + 7.5;
          if (dist < minDist) {
            final normal = dist > 0.01
                ? delta / dist
                : Offset(math.cos(i + j * 1.7), math.sin(i + j * 1.7));
            final overlap = minDist - dist;
            final invMassA = a.isDragging ? 0.0 : 1.0 / (a.radius * a.radius);
            final invMassB = b.isDragging ? 0.0 : 1.0 / (b.radius * b.radius);
            final invSum = invMassA + invMassB;
            if (invSum > 0.0) {
              a.pos -= normal * (overlap * (invMassA / invSum));
              b.pos += normal * (overlap * (invMassB / invSum));

              if (pass == 0) {
                final relVel = b.vel - a.vel;
                final approaching = relVel.dx * normal.dx + relVel.dy * normal.dy;
                if (approaching < 0.0) {
                  const restitution = 0.44;
                  final impulseMag = -(1.0 + restitution) * approaching / invSum;
                  final impulse = normal * impulseMag;
                  a.vel -= impulse * invMassA;
                  b.vel += impulse * invMassB;

                  // Subtle jelly squish on soap-bubble kiss!
                  final squish = (approaching.abs() * 0.0018).clamp(0.0, 0.09);
                  if (squish > 0.012) {
                    final axis = math.atan2(normal.dy, normal.dx);
                    a.wobbleAmp = (a.wobbleAmp + squish).clamp(0.0, 0.13);
                    a.wobbleAxisRad = axis;
                    b.wobbleAmp = (b.wobbleAmp + squish).clamp(0.0, 0.13);
                    b.wobbleAxisRad = axis;
                  }
                }
              }
            }
          }
        }
      }

      // 3. Soft boundaries: Header ceiling, side walls, organic preview rim & sky floor
      for (final body in list) {
        if (body.attachedToPinch || body.isDragging) continue;
        final r = body.radius;
        final minX = r + 13.0;
        final maxX = math.max(minX, stage.bodySize.width - r - 13.0);
        final minY = CameraStageGeometry.headerHeight + r + 8.0;
        final maxSkyY = stage.previewCenter.dy - stage.blobHalf * 0.28;

        // Curved organic camera preview cushion
        final vec = body.pos - stage.previewCenter;
        final dist = vec.distance;
        final theta = dist > 0.01 ? math.atan2(vec.dy, vec.dx) : -math.pi / 2.0;
        final rimR = OrganicBlobPathGenerator.radiusAtAngle(
          theta: theta,
          half: stage.blobHalf,
          spec: previewSpec,
        );
        final minOrbitR = rimR + r + 9.5;
        if (dist < minOrbitR) {
          final normal = dist > 0.01 ? vec / dist : const Offset(0, -1);
          body.pos = stage.previewCenter + normal * minOrbitR;
          final vn = body.vel.dx * normal.dx + body.vel.dy * normal.dy;
          if (vn < 0.0 && pass == 0) {
            body.vel -= normal * (1.42 * vn);
            final squish = (vn.abs() * 0.0016).clamp(0.0, 0.08);
            if (squish > 0.012) {
              body.wobbleAmp = (body.wobbleAmp + squish).clamp(0.0, 0.13);
              body.wobbleAxisRad = theta;
            }
          }
        }

        // Left / right soft screen-edge cushions
        if (body.pos.dx < minX) {
          body.pos = Offset(minX, body.pos.dy);
          if (body.vel.dx < 0.0) {
            body.vel = Offset(-body.vel.dx * 0.42, body.vel.dy);
          }
        } else if (body.pos.dx > maxX) {
          body.pos = Offset(maxX, body.pos.dy);
          if (body.vel.dx > 0.0) {
            body.vel = Offset(-body.vel.dx * 0.42, body.vel.dy);
          }
        }

        // Top header ceiling cushion (never overlaps Calendar / Timer / Settings)
        if (body.pos.dy < minY) {
          body.pos = Offset(body.pos.dx, minY);
          if (body.vel.dy < 0.0) {
            body.vel = Offset(body.vel.dx, -body.vel.dy * 0.42);
          }
        }

        // Keep bubbles in the upper floating sky above the preview equator
        if (body.pos.dy > maxSkyY) {
          body.pos = Offset(body.pos.dx, maxSkyY);
          if (body.vel.dy > 0.0) {
            body.vel = Offset(body.vel.dx, -body.vel.dy * 0.45);
          }
        }
      }
    }

    notifyListeners();
  }
}

/// Renders up to 5 real-time drifting soap-bubble photo droplets with
/// unified metaball pinch-off directly from the deformable camera preview,
/// random persistent sizes, live 120fps air-current floating, elastic
/// bubble-to-bubble collisions, phone-tilt buoyancy, and drag-to-calendar stash!
class OrganicPhotoBubblesOverlay extends StatefulWidget {
  const OrganicPhotoBubblesOverlay({
    super.key,
    required this.stage,
    required this.previewSpec,
    required this.simulation,
    required this.bubbles,
    this.shockwaves = const [],
    this.tiltListenable,
    this.enableDrift = true,
    this.advancedReflections = true,
    required this.hiddenBubbleId,
    required this.bouncingBubbleId,
    required this.onTapBubble,
    required this.onPopBubble,
    this.onStashToCalendar,
    this.onBubbleDragChanged,
  });

  final CameraStageGeometry stage;
  final OrganicBlobSpec previewSpec;
  final SoapBubbleSimulation simulation;
  final List<CapturedPhotoBubble> bubbles;
  final List<BubbleShockwaveImpulse> shockwaves;
  final ValueListenable<Offset>? tiltListenable;
  final bool enableDrift;
  final bool advancedReflections;
  final String? hiddenBubbleId;
  final String? bouncingBubbleId;

  final void Function(CapturedPhotoBubble bubble, BubbleArcSlot slot)
      onTapBubble;
  final void Function(CapturedPhotoBubble bubble, Offset popCenter, double size)
      onPopBubble;
  final void Function(
    CapturedPhotoBubble bubble,
    Offset releasePos,
    double size,
  )? onStashToCalendar;
  final void Function(Offset? worldCenter, double bubbleRadius)?
      onBubbleDragChanged;

  @override
  State<OrganicPhotoBubblesOverlay> createState() =>
      _OrganicPhotoBubblesOverlayState();
}

class _OrganicPhotoBubblesOverlayState extends State<OrganicPhotoBubblesOverlay>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;
  double _elapsedSec = 0.0;

  @override
  void initState() {
    super.initState();
    widget.simulation.syncBubbles(
      widget.bubbles,
      widget.stage,
      widget.previewSpec,
    );
    _ticker = createTicker(_onTick);
    if (widget.bubbles.isNotEmpty) {
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(covariant OrganicPhotoBubblesOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    widget.simulation.syncBubbles(
      widget.bubbles,
      widget.stage,
      widget.previewSpec,
    );
    if (widget.bubbles.isNotEmpty && !_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    } else if (widget.bubbles.isEmpty && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    if (!mounted || widget.bubbles.isEmpty) return;
    final dt = _lastTick == Duration.zero
        ? (1.0 / 60.0)
        : (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    _elapsedSec += dt.clamp(0.0, 0.033);

    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final allowDrift = widget.enableDrift && !reduceMotion;
    widget.simulation.step(
      allowDrift ? dt : (dt * 0.05),
      bubbles: widget.bubbles,
      stage: widget.stage,
      previewSpec: widget.previewSpec,
      tilt: allowDrift
          ? (widget.tiltListenable?.value ?? Offset.zero)
          : Offset.zero,
    );
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.bubbles.isEmpty) return const SizedBox.shrink();

    // Paint smaller background bubbles first, larger foreground bubbles on top
    final sorted = List<CapturedPhotoBubble>.from(widget.bubbles)
      ..sort((a, b) => a.diameter.compareTo(b.diameter));

    return Positioned.fill(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final b in sorted)
            _LiveSoapBubbleItem(
              key: ValueKey(b.momentId),
              stage: widget.stage,
              simulation: widget.simulation,
              bubble: b,
              tiltListenable: widget.tiltListenable,
              advancedReflections: widget.advancedReflections,
              elapsedProvider: () => _elapsedSec,
              hidden: widget.hiddenBubbleId == b.momentId,
              shouldBounce: widget.bouncingBubbleId == b.momentId,
              onTap: () => widget.onTapBubble(
                b,
                widget.simulation.liveSlotFor(b, stage: widget.stage),
              ),
              onFlickPop: (popPos) => widget.onPopBubble(
                b,
                popPos,
                b.diameter,
              ),
              onStashToCalendar: widget.onStashToCalendar == null
                  ? null
                  : (pos) => widget.onStashToCalendar!(b, pos, b.diameter),
              onDragPositionChanged: (worldPos) {
                widget.onBubbleDragChanged?.call(worldPos, b.diameter * 0.5);
              },
            ),
        ],
      ),
    );
  }
}

class _LiveSoapBubbleItem extends StatefulWidget {
  const _LiveSoapBubbleItem({
    super.key,
    required this.stage,
    required this.simulation,
    required this.bubble,
    this.tiltListenable,
    this.advancedReflections = true,
    required this.elapsedProvider,
    required this.hidden,
    required this.shouldBounce,
    required this.onTap,
    required this.onFlickPop,
    this.onStashToCalendar,
    this.onDragPositionChanged,
  });

  final CameraStageGeometry stage;
  final SoapBubbleSimulation simulation;
  final CapturedPhotoBubble bubble;
  final ValueListenable<Offset>? tiltListenable;
  final bool advancedReflections;
  final double Function() elapsedProvider;
  final bool hidden;
  final bool shouldBounce;
  final VoidCallback onTap;
  final ValueChanged<Offset> onFlickPop;
  final ValueChanged<Offset>? onStashToCalendar;
  final ValueChanged<Offset?>? onDragPositionChanged;

  @override
  State<_LiveSoapBubbleItem> createState() => _LiveSoapBubbleItemState();
}

class _LiveSoapBubbleItemState extends State<_LiveSoapBubbleItem>
    with SingleTickerProviderStateMixin {
  static const double _kVisualPad = 72.0;
  static const double _kEdgePopDragThreshold = 92.0;
  static const double _kFlickPopVelocity = 760.0;
  static const double _kCalendarMagneticRadius = 92.0;

  late final AnimationController _bounceController;

  Offset _dragAnchorWorld = Offset.zero;
  Offset _dragAccum = Offset.zero;
  DateTime _lastPanUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  bool _pressed = false;
  bool _crossedPopThreshold = false;
  bool _insideCalendarMagnet = false;

  @override
  void initState() {
    super.initState();
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  void didUpdateWidget(covariant _LiveSoapBubbleItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shouldBounce && !oldWidget.shouldBounce) {
      _bounceController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _bounceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final b = widget.bubble;
    final size = b.diameter;
    final boxExtent = size + _kVisualPad * 2.0;

    return AnimatedBuilder(
      animation: Listenable.merge([
        widget.simulation,
        b.pinchAnimation,
        _bounceController,
        if (widget.tiltListenable != null) widget.tiltListenable!,
      ]),
      builder: (context, _) {
        final body = widget.simulation.bodyOf(b.momentId);
        final liveSlot = widget.simulation.liveSlotFor(b, stage: widget.stage);
        final worldCenter = liveSlot.center;
        final rawT = b.pinchAnimation.value.clamp(0.0, 1.0);
        final snapT = PreviewPinchImpulse.snapT;
        final localCenter = Offset(boxExtent / 2.0, boxExtent / 2.0);
        final restRadius = size / 2.0;

        final rimRestWorld = widget.stage.previewRimPoint(
          theta: b.budThetaRad,
          spec: b.spawnPreviewSpec,
        );
        final outDir = Offset(
          math.cos(b.budThetaRad),
          math.sin(b.budThetaRad),
        );
        final rimRestLocal = localCenter + (rimRestWorld - worldCenter);

        Widget content;

        // Phase 1 (0.0 .. snapT): UNIFIED METABALL LIQUID PINCH-OFF!
        if (rawT < snapT) {
          final u = (rawT / snapT).clamp(0.0, 1.0);
          final impulse = PreviewPinchImpulse(
            id: b.burstSeed,
            thetaRad: b.budThetaRad,
            progress: rawT,
            maxPull: b.maxPull,
          );
          final cuspDisp = impulse.displacementAt(b.budThetaRad);
          const viscousPullCurve = Cubic(0.35, 0.05, 0.28, 1.0);
          final childRadius = restRadius *
              ui.lerpDouble(0.54, 0.96, Curves.easeOut.transform(u))!;
          final motherRoot =
              rimRestLocal + outDir * (cuspDisp - childRadius * 0.16);
          final startLocal = rimRestLocal + outDir * (childRadius * 0.30);
          final snapTargetLocal =
              rimRestLocal + outDir * (b.maxPull + restRadius + 8.0);
          final childCenter = Offset.lerp(
            startLocal,
            snapTargetLocal,
            viscousPullCurve.transform(u),
          )!;

          final geom = MetaballPinchPathBuilder.build(
            motherRoot: motherRoot,
            childCenter: childCenter,
            childRadius: childRadius,
            spec: b.blobSpec,
            connectProgress: u,
          );

          content = Stack(
            clipBehavior: Clip.none,
            children: [
              IgnorePointer(
                child: _ConnectedMetaballPinchVisual(
                  canvasSize: Size(boxExtent, boxExtent),
                  geometry: geom,
                  motherRoot: motherRoot,
                  childCenter: childCenter,
                  childRadius: childRadius,
                  connectProgress: u,
                  bubble: b,
                  tokens: tokens,
                ),
              ),
              _buildCenteredHitTarget(size),
            ],
          );
        } else {
          // Phase 2 (snapT .. 1.0) & Free-Floating Real Soap Bubble!
          final postT = ((rawT - snapT) / (1.0 - snapT)).clamp(0.0, 1.0);

          double quadAmp = 0.0;
          double tailAmp = 0.0;
          double axisAngle = body?.wobbleAxisRad ?? b.budThetaRad;
          double scaleBoost = 1.0;

          if (rawT < 1.0) {
            final decay = math.exp(-4.8 * postT) * (1.0 - postT * postT);
            quadAmp = 0.145 * decay * math.cos(postT * math.pi * 3.4);
            tailAmp = (0.20 * math.exp(-13.0 * postT) -
                    0.15 *
                        math.exp(-6.2 * postT) *
                        math.sin(postT * math.pi * 2.2)) *
                (1.0 - postT);
            axisAngle = b.budThetaRad;
            scaleBoost =
                ui.lerpDouble(0.96, 1.0, Curves.easeOut.transform(postT))!;
          }

          // Live collision / blast-wave jelly oscillation from physics body
          if (body != null && body.wobbleAmp > 0.002) {
            quadAmp += body.wobbleAmp * math.cos(body.wobblePhase);
          }

          // Return-from-composer bounce wobble
          final bt = _bounceController.value;
          if (bt > 0.0 && bt < 1.0) {
            final bDecay = math.exp(-4.5 * bt) * (1.0 - bt);
            quadAmp += -0.13 * bDecay * math.sin(bt * math.pi * 3.0);
            scaleBoost *= (1.0 + 0.06 * bDecay * math.cos(bt * math.pi * 2.2));
          }

          // Elongate gently along drag vector when pulled
          final dragDist = _dragAccum.distance;
          if (dragDist > 2.0) {
            axisAngle = math.atan2(_dragAccum.dy, _dragAccum.dx);
            final dragStretch = (dragDist / 92.0).clamp(0.0, 0.22);
            quadAmp += dragStretch * 0.68;
            tailAmp += dragStretch * 0.52;
          }

          // Gentle organic breathing membrane wobble as the soap bubble floats
          final elapsed = widget.elapsedProvider();
          final breathPhase = elapsed * 1.65 + b.phase;
          final breathAmp = dragDist < 1.0 ? 0.022 : 0.0;

          final tilt = widget.tiltListenable?.value ?? Offset.zero;
          final pressScale = _pressed ? 0.91 : 1.0;
          final dragFade = _insideCalendarMagnet
              ? 0.96
              : (1.0 - (dragDist / 135.0)).clamp(0.50, 1.0);

          final showSnapSatellite = rawT < 1.0 && postT < 0.62;
          final snapWaistLocal =
              rimRestLocal + outDir * (b.maxPull * 0.68 + 5.5);

          content = Stack(
            clipBehavior: Clip.none,
            children: [
              if (showSnapSatellite)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _PinchSnapSatellitePainter(
                        progress: (postT / 0.62).clamp(0.0, 1.0),
                        origin: snapWaistLocal,
                        pullDir: outDir,
                        seed: b.burstSeed,
                        isDark: tokens.isDark,
                        inkColor: tokens.textPrimary,
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: _kVisualPad,
                top: _kVisualPad,
                width: size,
                height: size,
                child: IgnorePointer(
                  child: Transform.rotate(
                    angle: liveSlot.tiltRad,
                    child: Transform.scale(
                      scale: scaleBoost * pressScale,
                      child: Opacity(
                        opacity: dragFade,
                        child: OrganicDepthBubbleVisual(
                          bubble: b,
                          depth: liveSlot.depth,
                          tokens: tokens,
                          axisAngleRad: axisAngle,
                          quadrupoleAmp: quadAmp,
                          tailPullAmp: tailAmp,
                          wobblePhase: breathPhase,
                          wobbleAmp: breathAmp,
                          lightShift: tilt,
                          iridescentPhase: elapsed * 0.7 + b.phase,
                          advancedReflections: widget.advancedReflections,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _buildCenteredHitTarget(size),
            ],
          );
        }

        return Positioned(
          left: worldCenter.dx - boxExtent / 2.0,
          top: worldCenter.dy - boxExtent / 2.0,
          width: boxExtent,
          height: boxExtent,
          child: IgnorePointer(
            ignoring: widget.hidden,
            child: Opacity(
              opacity: widget.hidden ? 0.0 : 1.0,
              child: content,
            ),
          ),
        );
      },
    );
  }

  Widget _buildCenteredHitTarget(double size) {
    const pad = 5.0;
    return Positioned(
      left: _kVisualPad - pad,
      top: _kVisualPad - pad,
      width: size + pad * 2,
      height: size + pad * 2,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        onPanStart: (_) {
          final currentPos = widget.simulation
              .liveSlotFor(widget.bubble, stage: widget.stage)
              .center;
          _dragAnchorWorld = currentPos;
          _dragAccum = Offset.zero;
          _lastPanUpdate = DateTime.now();
          setState(() {
            _pressed = true;
            _crossedPopThreshold = false;
            _insideCalendarMagnet = false;
          });
          widget.simulation.updateDraggedBubble(
            widget.bubble.momentId,
            currentPos,
            0.016,
          );
          widget.onDragPositionChanged?.call(currentPos);
        },
        onPanUpdate: (d) {
          final now = DateTime.now();
          final dt = now.difference(_lastPanUpdate).inMicroseconds / 1e6;
          _lastPanUpdate = now;

          _dragAccum += d.delta;
          final worldCenter = _dragAnchorWorld + _dragAccum;
          widget.simulation.updateDraggedBubble(
            widget.bubble.momentId,
            worldCenter,
            dt,
          );

          final inCalMagnet = widget.onStashToCalendar != null &&
              (worldCenter - widget.stage.calendarCenter).distance <
                  _kCalendarMagneticRadius;
          final nearPopEdge = worldCenter.dy <
                  CameraStageGeometry.headerHeight + 6.0 ||
              worldCenter.dx < 18.0 ||
              worldCenter.dx > widget.stage.bodySize.width - 18.0;
          final crossedPop = !inCalMagnet &&
              (nearPopEdge || _dragAccum.distance > _kEdgePopDragThreshold);

          if (inCalMagnet && !_insideCalendarMagnet) {
            HapticFeedback.lightImpact();
          } else if (crossedPop && !_crossedPopThreshold) {
            HapticFeedback.selectionClick();
          }

          setState(() {
            _insideCalendarMagnet = inCalMagnet;
            _crossedPopThreshold = crossedPop;
          });
          widget.onDragPositionChanged?.call(worldCenter);
        },
        onPanEnd: (d) {
          final v = d.velocity.pixelsPerSecond;
          final releasePos = _dragAnchorWorld + _dragAccum;
          final inCalMagnet = widget.onStashToCalendar != null &&
              (releasePos - widget.stage.calendarCenter).distance <
                  _kCalendarMagneticRadius;
          final distFromPreview =
              (releasePos - widget.stage.previewCenter).distance;
          final isHoveringPreviewRim =
              distFromPreview < widget.stage.blobHalf + size * 0.45;
          final nearPopEdge = releasePos.dy <
                  CameraStageGeometry.headerHeight + 6.0 ||
              releasePos.dx < 18.0 ||
              releasePos.dx > widget.stage.bodySize.width - 18.0;
          // Distinct gestures:
          // - Gentle drag/toss inside sky -> bounces & plays with real momentum!
          // - Brisk flick (>760px/s) OR pulling past outer edge -> 880ms rupture pop!
          final shouldPop = !inCalMagnet &&
              !isHoveringPreviewRim &&
              (nearPopEdge ||
                  _dragAccum.distance > _kEdgePopDragThreshold ||
                  v.distance > _kFlickPopVelocity);
          final hadDrag = _dragAccum.distance > 4.0;

          _dragAccum = Offset.zero;
          setState(() {
            _pressed = false;
            _crossedPopThreshold = false;
            _insideCalendarMagnet = false;
          });
          widget.simulation.releaseDraggedBubble(
            widget.bubble.momentId,
            releaseVelocity: v * 0.42,
          );
          widget.onDragPositionChanged?.call(null);

          if (inCalMagnet) {
            widget.onStashToCalendar!(releasePos);
          } else if (shouldPop) {
            widget.onFlickPop(releasePos);
          } else if (hadDrag) {
            _bounceController.forward(from: 0.0);
          }
        },
        onPanCancel: () {
          final hadDrag = _dragAccum.distance > 4.0;
          _dragAccum = Offset.zero;
          setState(() {
            _pressed = false;
            _crossedPopThreshold = false;
            _insideCalendarMagnet = false;
          });
          widget.simulation.releaseDraggedBubble(widget.bubble.momentId);
          widget.onDragPositionChanged?.call(null);
          if (hadDrag) {
            _bounceController.forward(from: 0.0);
          }
        },
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// Renders the unified photo-filled metaball silhouette during the connected
/// pinch-off phase (`0 .. snapT`):
/// 1. Soft shadow beneath the emerging head & neck.
/// 2. The ACTUAL captured photo clipped to `geometry.fillPath`, with its lower
///    buried root softly feathered (`BlendMode.dstIn`) so it melts seamlessly
///    into the live camera preview's pulled liquid cusp!
/// 3. Subtle optical Fresnel shading + neck tension sheen + seamless outer rim
///    along `geometry.rimPath` (open at the root so no line crosses the merge!).
class _ConnectedMetaballPinchVisual extends StatelessWidget {
  const _ConnectedMetaballPinchVisual({
    required this.canvasSize,
    required this.geometry,
    required this.motherRoot,
    required this.childCenter,
    required this.childRadius,
    required this.connectProgress,
    required this.bubble,
    required this.tokens,
  });

  final Size canvasSize;
  final MetaballPinchGeometry geometry;
  final Offset motherRoot;
  final Offset childCenter;
  final double childRadius;
  final double connectProgress;
  final CapturedPhotoBubble bubble;
  final JotlookThemeTokens tokens;

  @override
  Widget build(BuildContext context) {
    final bounds = geometry.fillPath.getBounds().inflate(6.0);
    final imgLeft = bounds.left;
    final imgTop = bounds.top;
    final imgW = math.max(bounds.width, childRadius * 2.2);
    final imgH = math.max(bounds.height, childRadius * 2.2);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Subtle diffused shadow under the emerging droplet (pure vector, zero GPU blur stall)
        Positioned.fill(
          child: CustomPaint(
            painter: _PathShadowPainter(
              path: geometry.fillPath,
              color: Colors.black.withValues(
                alpha: (tokens.isDark ? 0.22 : 0.10) *
                    (0.35 + 0.65 * connectProgress),
              ),
              blurSigma: 0.0,
              offsetY: 2.0 + 2.5 * connectProgress,
            ),
          ),
        ),

        // Photo-filled liquid metaball (pure clip — zero ShaderMask overhead)
        Positioned.fill(
          child: ClipPath(
            clipper: _DirectPathClipper(geometry.fillPath),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: imgLeft,
                  top: imgTop,
                  width: imgW,
                  height: imgH,
                  child: _buildPhoto(),
                ),
                Positioned.fill(
                  child: CustomPaint(
                    painter: _MetaballOpticalOverlayPainter(
                      geometry: geometry,
                      childCenter: childCenter,
                      childRadius: childRadius,
                      connectProgress: connectProgress,
                      isDark: tokens.isDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Open outer surface-tension Fresnel rim (pure vector — zero stroked shader)
        Positioned.fill(
          child: CustomPaint(
            painter: _MetaballOpenRimPainter(
              geometry: geometry,
              motherRoot: motherRoot,
              connectProgress: connectProgress,
              hairlineColor: tokens.bubbleSky,
              isDark: tokens.isDark,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPhoto() {
    // Align near top edge of the captured frame at budding start (matching the
    // upper camera preview rim!) and glide smoothly to center as the drop forms.
    final alignY =
        ui.lerpDouble(-0.78, 0.0, Curves.easeOut.transform(connectProgress))!;
    return BubblePhotoImage(
      tempFilePath: bubble.tempFilePath,
      relativeThumbPath: bubble.relativeThumbPath,
      previewBytes: bubble.previewBytes,
      mirrorTempPreview: bubble.mirrorTempPreview,
      filmLook: bubble.filmLook,
      alignment: Alignment(0.0, alignY),
      cacheWidth: 200,
      tokens: tokens,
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

class _PathShadowPainter extends CustomPainter {
  const _PathShadowPainter({
    required this.path,
    required this.color,
    required this.blurSigma,
    required this.offsetY,
  });

  final Path path;
  final Color color;
  final double blurSigma;
  final double offsetY;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      path.shift(Offset(0, offsetY)),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _PathShadowPainter oldDelegate) => true;
}

class _MetaballOpticalOverlayPainter extends CustomPainter {
  const _MetaballOpticalOverlayPainter({
    required this.geometry,
    required this.childCenter,
    required this.childRadius,
    required this.connectProgress,
    required this.isDark,
  });

  final MetaballPinchGeometry geometry;
  final Offset childCenter;
  final double childRadius;
  final double connectProgress;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    // Pure vector pearl specular glint on the swelling droplet head
    final glintCenter =
        childCenter + Offset(-childRadius * 0.32, -childRadius * 0.34);
    canvas.drawCircle(
      glintCenter,
      childRadius * 0.20,
      Paint()..color = Colors.white.withValues(alpha: isDark ? 0.16 : 0.24),
    );

    final tensionGlow = math.sin(connectProgress * math.pi).clamp(0.0, 1.0);
    final waistR = (geometry.waistHalfWidth * 1.4).clamp(3.0, 12.0);
    canvas.drawCircle(
      geometry.waistCenter,
      waistR,
      Paint()..color = Colors.white.withValues(alpha: 0.20 * tensionGlow),
    );
  }

  @override
  bool shouldRepaint(covariant _MetaballOpticalOverlayPainter oldDelegate) =>
      true;
}

class _MetaballOpenRimPainter extends CustomPainter {
  const _MetaballOpenRimPainter({
    required this.geometry,
    required this.motherRoot,
    required this.connectProgress,
    required this.hairlineColor,
    required this.isDark,
  });

  final MetaballPinchGeometry geometry;
  final Offset motherRoot;
  final double connectProgress;
  final Color hairlineColor;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      geometry.rimPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = hairlineColor.withValues(alpha: isDark ? 0.58 : 0.78),
    );
    canvas.drawPath(
      geometry.rimPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white.withValues(alpha: isDark ? 0.52 : 0.80),
    );
  }

  @override
  bool shouldRepaint(covariant _MetaballOpenRimPainter oldDelegate) => true;
}

/// Paints the physically realistic Plateau-Rayleigh satellite micro-droplet
/// and 2-3 whisper-fine translucent droplets that appear right at the pinched
/// neck immediately after snap-off.
class _PinchSnapSatellitePainter extends CustomPainter {
  const _PinchSnapSatellitePainter({
    required this.progress,
    required this.origin,
    required this.pullDir,
    required this.seed,
    required this.isDark,
    required this.inkColor,
  });

  final double progress;
  final Offset origin;
  final Offset pullDir;
  final int seed;
  final bool isDark;
  final Color inkColor;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.clamp(0.0, 1.0);
    if (t <= 0.0 || t >= 1.0) return;

    final fade = math.pow(1.0 - t, 1.5).toDouble();
    final perp = Offset(-pullDir.dy, pullDir.dx);
    final rng = math.Random(seed + 41);

    // Primary Plateau-Rayleigh satellite bead right at the break waist,
    // briefly elongated along pullDir then rounding & dissolving cleanly
    final satDrift = pullDir * (2.5 * Curves.easeOut.transform(t));
    final satPos = origin + satDrift;
    final satBaseR = (2.8 * (1.0 - 0.58 * t)).clamp(0.4, 3.0);
    final satStretch = 1.0 + 0.55 * math.exp(-7.0 * t);

    canvas.save();
    canvas.translate(satPos.dx, satPos.dy);
    canvas.rotate(math.atan2(pullDir.dy, pullDir.dx));
    final ovalRect = Rect.fromCenter(
      center: Offset.zero,
      width: satBaseR * 2.0 * satStretch,
      height: satBaseR * 2.0 / math.sqrt(satStretch),
    );
    canvas.drawOval(
      ovalRect,
      Paint()
        ..color = (isDark ? Colors.white : inkColor)
            .withValues(alpha: (isDark ? 0.52 : 0.34) * fade),
    );
    canvas.drawOval(
      ovalRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.65
        ..color = Colors.white.withValues(alpha: 0.62 * fade),
    );
    canvas.restore();

    // 3 ultra-fine translucent micro-beads drifting sideways from the snap
    for (var i = 0; i < 3; i++) {
      final side = (i % 2 == 0 ? 1.0 : -1.0);
      final lat = (5.0 + rng.nextDouble() * 9.0) * Curves.easeOutCubic.transform(t);
      final along = (rng.nextDouble() - 0.45) * 8.0 * t;
      final pt = origin + perp * (side * lat) + pullDir * along;
      final r = (0.9 + rng.nextDouble() * 0.9) * (1.0 - 0.65 * t);
      canvas.drawCircle(
        pt,
        r,
        Paint()
          ..color = (isDark ? Colors.white : inkColor)
              .withValues(alpha: (isDark ? 0.44 : 0.28) * fade),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PinchSnapSatellitePainter oldDelegate) =>
      (oldDelegate.progress - progress).abs() > 0.008;
}

/// Tactile liquid-droplet photo visual with organic surface-tension contour,
/// dual-layer grounded shadow, crisp photo clarity (zero muddy haze!), subtle
/// optical Fresnel rim lighting, and bottom-right glass caustics bounce.
class OrganicDepthBubbleVisual extends StatelessWidget {
  const OrganicDepthBubbleVisual({
    super.key,
    required this.bubble,
    required this.depth,
    required this.tokens,
    this.cacheWidth = 200,
    this.dropletSoftness = 0.36,
    this.axisAngleRad = -math.pi / 2,
    this.quadrupoleAmp = 0.0,
    this.tailPullAmp = 0.0,
    this.wobblePhase = 0.0,
    this.wobbleAmp = 0.0,
    this.lightShift = Offset.zero,
    this.iridescentPhase = 0.0,
    this.advancedReflections = true,
  });

  final CapturedPhotoBubble bubble;
  final double depth;
  final JotlookThemeTokens tokens;
  final int cacheWidth;
  final double dropletSoftness;
  final double axisAngleRad;
  final double quadrupoleAmp;
  final double tailPullAmp;
  final double wobblePhase;
  final double wobbleAmp;
  final Offset lightShift;
  final double iridescentPhase;
  final bool advancedReflections;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        // Adaptive tessellation: 30 smooth samples for 41-53dp floating drops
        // (120fps friendly!) and 44 samples for large hero preview in Composer.
        final samples = size.shortestSide > 75.0 ? 44 : 30;
        final path = OrganicBlobPathGenerator.buildDropletPath(
          size: size,
          spec: bubble.blobSpec,
          dropletSoftness: dropletSoftness,
          axisAngleRad: axisAngleRad,
          quadrupoleAmp: quadrupoleAmp,
          tailPullAmp: tailPullAmp,
          wobblePhase: wobblePhase,
          wobbleAmp: wobbleAmp,
          sampleCount: samples,
        );

        final ambientBlur = 5.0 + 7.5 * depth;
        final ambientOffsetY = 2.0 + 4.5 * depth;
        final ambientAlpha =
            tokens.isDark ? (0.34 + 0.24 * depth) : (0.10 + 0.12 * depth);
        final contactAlpha =
            tokens.isDark ? (0.28 + 0.18 * depth) : (0.08 + 0.08 * depth);

        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            // Dual-layer realistic drop shadow (soft ambient + crisp close shadow)
            CustomPaint(
              painter: _DropletDualShadowPainter(
                path: path,
                ambientColor: Colors.black.withValues(alpha: ambientAlpha),
                contactColor: Colors.black.withValues(alpha: contactAlpha),
                ambientBlur: ambientBlur,
                ambientOffsetY: ambientOffsetY,
              ),
            ),

            // Crisp photo clipped to the living liquid droplet contour.
            // Sealed Time Capsules NEVER render underlying pixels at ANY size!
            ClipPath(
              clipper: _DirectPathClipper(path),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (bubble.isTimeLocked)
                    Container(
                      color: tokens.isDark
                          ? const Color(0xFF1A2939)
                          : const Color(0xFFFBF8F1),
                      alignment: Alignment.center,
                      child: Icon(
                        LucideIcons.lock,
                        size: (size.shortestSide * 0.28).clamp(11.0, 22.0),
                        color: tokens.brandAccent,
                      ),
                    )
                  else ...[
                    BubblePhotoImage(
                      tempFilePath: bubble.tempFilePath,
                      relativeThumbPath: bubble.relativeThumbPath,
                      relativeImagePath: bubble.relativeImagePath,
                      previewBytes: bubble.previewBytes,
                      mirrorTempPreview: bubble.mirrorTempPreview,
                      filmLook: bubble.filmLook,
                      unbakedQuarterTurns: bubble.unbakedQuarterTurns,
                      rotationEpoch: bubble.bakedQuarterTurns,
                      cacheWidth: cacheWidth,
                      tokens: tokens,
                    ),
                    // Subtle optical corner dome reflection (keeps center 100% pure!)
                    if (advancedReflections)
                      IgnorePointer(
                        child: CustomPaint(
                          painter: _DropletOpticalBodyPainter(
                            depth: depth,
                            isDark: tokens.isDark,
                            lightShift: lightShift,
                          ),
                        ),
                      ),
                    if (size.shortestSide <= 90.0 && bubble.hasVideo)
                      IgnorePointer(
                        child: Align(
                          alignment: const Alignment(0.0, 0.74),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5.0,
                              vertical: 2.0,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.46),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 4.5,
                                  height: 4.5,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: tokens.brandPrimary,
                                  ),
                                ),
                                const SizedBox(width: 3),
                                const Icon(
                                  LucideIcons.play,
                                  size: 7.5,
                                  color: Colors.white,
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                  else if (size.shortestSide <= 90.0 && bubble.hasAudio)
                    IgnorePointer(
                      child: Align(
                        alignment: const Alignment(0.0, 0.74),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4.5,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.42),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              for (final h in const [3.5, 6.5, 4.5])
                                Container(
                                  width: 1.5,
                                  height: h,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 0.7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.94),
                                    borderRadius: BorderRadius.circular(1.0),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // V5.0 Living Soap-Bubble Fresnel Rim (Sky / Lavender / Mint specular arc)
            IgnorePointer(
              child: CustomPaint(
                painter: LivingBubbleOverlayPainter(
                  path: path,
                  tokens: tokens,
                  lightShift: lightShift,
                  shimmerPhase: iridescentPhase,
                  rimThickness: 1.35 + 0.35 * depth,
                  intensity: 0.82 + 0.18 * depth,
                  advancedReflections: advancedReflections,
                ),
              ),
            ),

            // Honest save-state badge (retry on failure, quiet spinner ring while saving)
            if (bubble.saveState == CaptureBubbleSaveState.failed)
              IgnorePointer(
                child: Align(
                  alignment: Alignment.topRight,
                  child: Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tokens.error,
                    ),
                    child: const Icon(
                      LucideIcons.refreshCw,
                      size: 11,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _DropletDualShadowPainter extends CustomPainter {
  const _DropletDualShadowPainter({
    required this.path,
    required this.ambientColor,
    required this.contactColor,
    required this.ambientBlur,
    required this.ambientOffsetY,
  });

  final Path path;
  final Color ambientColor;
  final Color contactColor;
  final double ambientBlur;
  final double ambientOffsetY;

  @override
  void paint(Canvas canvas, Size size) {
    // Soft two-step grounded shadow without MaskFilter.blur overhead
    canvas.drawPath(
      path.shift(Offset(0, ambientOffsetY * 0.75)),
      Paint()..color = ambientColor.withValues(alpha: ambientColor.a * 0.35),
    );
    canvas.drawPath(
      path.shift(const Offset(0, 1.8)),
      Paint()..color = contactColor.withValues(alpha: contactColor.a * 0.42),
    );
  }

  @override
  bool shouldRepaint(covariant _DropletDualShadowPainter oldDelegate) => true;
}

class _DropletOpticalBodyPainter extends CustomPainter {
  const _DropletOpticalBodyPainter({
    required this.depth,
    required this.isDark,
    this.lightShift = Offset.zero,
  });

  final double depth;
  final bool isDark;
  final Offset lightShift;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide * 0.5;
    final sx = (lightShift.dx * 0.22).clamp(-0.22, 0.22);
    final sy = (lightShift.dy * 0.18).clamp(-0.18, 0.18);

    // Pure vector top-left pearl soap-bubble specular highlight (keeps center pure!)
    canvas.save();
    canvas.translate(
      size.width * (0.29 + sx * 0.24),
      size.height * (0.23 + sy * 0.24),
    );
    canvas.rotate(-0.55 + sx * 0.40);
    final glintRect = Rect.fromCenter(
      center: Offset.zero,
      width: r * 0.52,
      height: r * 0.20,
    );
    canvas.drawOval(
      glintRect,
      Paint()
        ..color =
            Colors.white.withValues(alpha: (isDark ? 0.22 : 0.32) * depth),
    );
    canvas.restore();

    // Delicate opposite-edge secondary bounce bead
    final causticCenter = Offset(
      size.width * (0.72 - sx * 0.20),
      size.height * (0.74 - sy * 0.20),
    );
    canvas.drawCircle(
      causticCenter,
      r * 0.11,
      Paint()
        ..color =
            Colors.white.withValues(alpha: (isDark ? 0.12 : 0.18) * depth),
    );
  }

  @override
  bool shouldRepaint(covariant _DropletOpticalBodyPainter oldDelegate) =>
      (oldDelegate.depth - depth).abs() > 0.02 ||
      oldDelegate.isDark != isDark ||
      (oldDelegate.lightShift - lightShift).distance > 0.015;
}

/// Realistic liquid-film rupture burst (used on >5 overflow, flick-pop, or delete):
/// brief surface-tension swell + rapid film retraction + elongated fine liquid
/// spray streaks rounding into micro-droplets with air drag & gravity.
class BubblePopBurstEffect {
  const BubblePopBurstEffect({
    required this.id,
    required this.center,
    required this.size,
    required this.blobSpec,
    required this.tempFilePath,
    required this.seed,
    required this.controller,
    this.previewBytes,
    this.mirrorTempPreview = false,
    this.filmLook = JotlookFilmLook.original,
    this.unbakedQuarterTurns = 0,
    this.rotationEpoch = 0,
    this.relativeThumbPath,
  });

  final int id;
  final Offset center;
  final double size;
  final OrganicBlobSpec blobSpec;
  final String tempFilePath;
  final Uint8List? previewBytes;
  final bool mirrorTempPreview;
  final JotlookFilmLook filmLook;
  final int unbakedQuarterTurns;
  final int rotationEpoch;
  final String? relativeThumbPath;
  final int seed;
  final AnimationController controller;
}

class BubblePopBurstWidget extends StatelessWidget {
  const BubblePopBurstWidget({
    super.key,
    required this.burst,
    required this.tokens,
  });

  final BubblePopBurstEffect burst;
  final JotlookThemeTokens tokens;

  @override
  Widget build(BuildContext context) {
    final canvasSize = burst.size * 3.6;

    return Positioned(
      left: burst.center.dx - canvasSize / 2.0,
      top: burst.center.dy - canvasSize / 2.0,
      width: canvasSize,
      height: canvasSize,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: burst.controller,
          builder: (context, _) {
            final t = burst.controller.value.clamp(0.0, 1.0);
            // Cinematic 880ms slow-motion liquid membrane rupture:
            // - 0.00..0.22 (~195ms): tangible tension swell (1.0 -> 1.19) + glossy tremor
            // - 0.22..0.46 (~210ms): real directional tear-open across the bubble film!
            // - 0.24..1.00 (~670ms): double mist wave + 18 glossy drifting micro-droplets
            final showFilm = t < 0.46;
            double scale = 1.0;
            double alpha = 1.0;
            double quiver = 0.0;
            double tearProgress = 0.0;

            if (t < 0.22) {
              final u = t / 0.22;
              scale = 1.0 + 0.19 * Curves.easeOutCubic.transform(u);
              alpha = 1.0;
              quiver = 0.055 * math.sin(u * math.pi * 3.0);
            } else if (t < 0.46) {
              final u = (t - 0.22) / 0.24;
              tearProgress = Curves.easeInCubic.transform(u);
              scale = 1.19 * (1.0 + 0.04 * u);
              alpha = (1.0 - math.pow(u, 2.2)).clamp(0.0, 1.0).toDouble();
              quiver = -0.06 * u;
            }
            final sprayT = ((t - 0.20) / 0.80).clamp(0.0, 1.0);
            final tearAngle = (burst.seed % 360) * math.pi / 180.0;

            return Stack(
              alignment: Alignment.center,
              children: [
                if (showFilm)
                  Transform.scale(
                    scale: scale,
                    child: Opacity(
                      opacity: alpha,
                      child: SizedBox(
                        width: burst.size,
                        height: burst.size,
                        child: LayoutBuilder(
                          builder: (_, constraints) {
                            final sz = Size(
                              constraints.maxWidth,
                              constraints.maxHeight,
                            );
                            final basePath =
                                OrganicBlobPathGenerator.buildDropletPath(
                              size: sz,
                              spec: burst.blobSpec,
                              dropletSoftness: 0.36,
                              quadrupoleAmp: quiver,
                            );
                            Path clippedPath = basePath;
                            if (tearProgress > 0.005) {
                              final c = Offset(sz.width / 2, sz.height / 2);
                              final r = sz.shortestSide * 0.5;
                              final holeOrigin = c +
                                  Offset(
                                    math.cos(tearAngle) * r * 0.72,
                                    math.sin(tearAngle) * r * 0.72,
                                  );
                              final holeR = r * 2.55 * tearProgress;
                              final holePath = Path()
                                ..addOval(
                                  Rect.fromCircle(
                                    center: holeOrigin,
                                    radius: holeR,
                                  ),
                                );
                              clippedPath = Path.combine(
                                PathOperation.difference,
                                basePath,
                                holePath,
                              );
                            }

                            final swellHighlight = t < 0.22
                                ? Curves.easeOut.transform(t / 0.22)
                                : (1.0 - tearProgress);

                            return Stack(
                              fit: StackFit.expand,
                              children: [
                                ClipPath(
                                  clipper: _DirectPathClipper(clippedPath),
                                  child: BubblePhotoImage(
                                    tempFilePath: burst.tempFilePath,
                                    relativeThumbPath: burst.relativeThumbPath,
                                    previewBytes: burst.previewBytes,
                                    mirrorTempPreview: burst.mirrorTempPreview,
                                    filmLook: burst.filmLook,
                                    unbakedQuarterTurns:
                                        burst.unbakedQuarterTurns,
                                    rotationEpoch: burst.rotationEpoch,
                                    cacheWidth: 160,
                                    tokens: tokens,
                                  ),
                                ),
                                CustomPaint(
                                  painter: _BubbleTearRimPainter(
                                    path: clippedPath,
                                    glow: swellHighlight,
                                    isDark: tokens.isDark,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                if (sprayT > 0.0)
                  CustomPaint(
                    size: Size(canvasSize, canvasSize),
                    painter: _LiquidFilmRupturePainter(
                      progress: sprayT,
                      baseRadius: burst.size * 0.54,
                      seed: burst.seed,
                      isDark: tokens.isDark,
                      inkColor: tokens.textPrimary,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BubbleTearRimPainter extends CustomPainter {
  const _BubbleTearRimPainter({
    required this.path,
    required this.glow,
    required this.isDark,
  });

  final Path path;
  final double glow;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final g = glow.clamp(0.0, 1.0);
    if (g <= 0.01) return;
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4 + 1.1 * g
        ..color = Colors.white.withValues(alpha: (isDark ? 0.65 : 0.80) * g),
    );
  }

  @override
  bool shouldRepaint(covariant _BubbleTearRimPainter oldDelegate) => true;
}

class _LiquidFilmRupturePainter extends CustomPainter {
  const _LiquidFilmRupturePainter({
    required this.progress,
    required this.baseRadius,
    required this.seed,
    required this.isDark,
    required this.inkColor,
  });

  final double progress;
  final double baseRadius;
  final int seed;
  final bool isDark;
  final Color inkColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final t = progress.clamp(0.0, 1.0);
    final eased = Curves.easeOutQuart.transform(t);
    final fade = math.pow(1.0 - t, 1.25).toDouble();
    final rng = math.Random(seed);

    // 1. Primary + secondary translucent mist waves expanding calmly
    if (t < 0.78) {
      final w1 = t / 0.78;
      final ringFade = math.pow(1.0 - w1, 1.65).toDouble();
      final ringR = baseRadius * (0.98 + 1.18 * Curves.easeOutCubic.transform(w1));
      canvas.drawCircle(
        center,
        ringR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (2.2 * ringFade).clamp(0.4, 2.2)
          ..color = (isDark ? Colors.white : inkColor)
              .withValues(alpha: (isDark ? 0.34 : 0.22) * ringFade),
      );
    }
    if (t > 0.08 && t < 0.65) {
      final w2 = (t - 0.08) / 0.57;
      final f2 = math.pow(1.0 - w2, 1.8).toDouble();
      final r2 = baseRadius * (0.85 + 0.78 * Curves.easeOut.transform(w2));
      canvas.drawCircle(
        center,
        r2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (1.3 * f2).clamp(0.3, 1.3)
          ..color = Colors.white.withValues(alpha: (isDark ? 0.22 : 0.16) * f2),
      );
    }

    // 2. 18 varied-size glossy micro-droplets: radial filaments rounding into
    // translucent glass beads drifting outward with air drag & gentle gravity!
    const dropletCount = 18;
    final baseColor = isDark ? Colors.white : inkColor;
    for (var i = 0; i < dropletCount; i++) {
      final angle = (math.pi * 2.0 * i / dropletCount) +
          (rng.nextDouble() - 0.5) * 0.38;
      final isHeroDrop = i % 3 == 0;
      final speed = (isHeroDrop ? 0.72 : 0.50) + rng.nextDouble() * 0.92;
      final dist = baseRadius * (0.65 + 1.55 * eased * speed);
      final dropR = ((isHeroDrop ? 1.85 : 0.95) + rng.nextDouble() * 1.45) *
          (1.0 - 0.45 * t);
      final gravityY = (isHeroDrop ? 24.0 : 15.0) * t * t;

      final pos = Offset(
        center.dx + math.cos(angle) * dist,
        center.dy + math.sin(angle) * dist + gravityY,
      );

      final stretch = 1.0 + 1.4 * math.exp(-4.5 * t) * speed;
      final beadAlpha =
          (isDark ? 0.62 : 0.38) * fade * (isHeroDrop ? 1.0 : 0.72);

      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(angle);
      final rect = Rect.fromCenter(
        center: Offset.zero,
        width: dropR * 2.0 * stretch,
        height: dropR * 2.0 / math.sqrt(stretch),
      );
      canvas.drawOval(
        rect,
        Paint()..color = baseColor.withValues(alpha: beadAlpha),
      );
      if (dropR > 1.35) {
        canvas.drawOval(
          rect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.65
            ..color = Colors.white.withValues(alpha: 0.65 * fade),
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidFilmRupturePainter oldDelegate) =>
      (oldDelegate.progress - progress).abs() > 0.004;
}
