import 'dart:math' as math;
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:jotlook/core/utils/film_looks.dart';
import 'package:jotlook/core/utils/organic_blob.dart';
import 'package:jotlook/features/camera/organic_photo_bubbles.dart';
import 'package:jotlook/services/media_storage_service.dart';
import 'package:jotlook/services/notification_service.dart';

void main() {
  group('OrganicBlobPathGenerator', () {
    test('random spec keeps radial scales in safe bounds and builds non-empty path', () {
      const size = Size(320, 320);
      for (var seed = 0; seed < 20; seed++) {
        final spec = OrganicBlobSpec.random(seed);
        expect(spec.radialScales.length, inInclusiveRange(8, 10));
        for (final s in spec.radialScales) {
          expect(s, inInclusiveRange(0.84, 1.02));
        }

        final pts = OrganicBlobPathGenerator.computeControlPoints(size, spec);
        expect(pts.length, spec.radialScales.length);
        for (final p in pts) {
          final dx = p.dx - 160;
          final dy = p.dy - 160;
          final dist = math.sqrt(dx * dx + dy * dy);
          expect(dist, greaterThan(60));
          expect(dist, lessThanOrEqualTo(160 * 1.02));
        }

        final path = OrganicBlobPathGenerator.buildPath(size, spec);
        final bounds = path.getBounds();
        expect(bounds.isEmpty, isFalse);
        expect(bounds.width, greaterThan(180));
        expect(bounds.height, greaterThan(180));
      }
    });

    test('droplet path builds valid deformed contour across wobble & pull states', () {
      final spec = OrganicBlobSpec.random(7);
      final path = OrganicBlobPathGenerator.buildDropletPath(
        size: const Size(52, 52),
        spec: spec,
        axisAngleRad: -math.pi / 2,
        quadrupoleAmp: 0.12,
        tailPullAmp: 0.18,
        wobblePhase: 1.3,
        wobbleAmp: 0.015,
      );
      final bounds = path.getBounds();
      expect(bounds.isEmpty, isFalse);
      expect(bounds.width, greaterThan(28));
      expect(bounds.height, greaterThan(34));
    });
  });

  group('Liquid pinch-off physics & metaball bridge', () {
    test('PreviewPinchImpulse pulls outward at apex, pinches shoulders, and transitions smoothly across snap', () {
      const theta = -math.pi / 2;
      const maxPull = 19.0;

      const midPull = PreviewPinchImpulse(
        id: 1,
        thetaRad: theta,
        progress: 0.30,
        maxPull: maxPull,
      );
      expect(midPull.displacementAt(theta), greaterThan(10.0));
      // Flanking shoulders pinch slightly inward for realistic volume conservation
      expect(midPull.displacementAt(theta + 0.44), lessThan(0.0));
      expect(midPull.displacementAt(theta - 0.44), lessThan(0.0));

      // C0 continuity right across snapT
      const justBefore = PreviewPinchImpulse(
        id: 1,
        thetaRad: theta,
        progress: PreviewPinchImpulse.snapT - 0.0005,
        maxPull: maxPull,
      );
      const justAfter = PreviewPinchImpulse(
        id: 1,
        thetaRad: theta,
        progress: PreviewPinchImpulse.snapT + 0.0005,
        maxPull: maxPull,
      );
      expect(
        (justBefore.displacementAt(theta) - justAfter.displacementAt(theta)).abs(),
        lessThan(0.8),
      );

      // Post-snap recoil creates concave dimple before settling back to 0
      const dimple = PreviewPinchImpulse(
        id: 1,
        thetaRad: theta,
        progress: PreviewPinchImpulse.snapT + 0.17,
        maxPull: maxPull,
      );
      expect(dimple.displacementAt(theta), lessThan(-2.0));

      const settled = PreviewPinchImpulse(
        id: 1,
        thetaRad: theta,
        progress: 1.0,
        maxPull: maxPull,
      );
      expect(settled.displacementAt(theta), closeTo(0.0, 1e-6));
    });

    test('MetaballPinchPathBuilder narrows hourglass waist monotonically across u=0..1', () {
      final spec = OrganicBlobSpec.random(12);
      final gStart = MetaballPinchPathBuilder.build(
        motherRoot: const Offset(100, 120),
        childCenter: const Offset(100, 108),
        childRadius: 15,
        spec: spec,
        connectProgress: 0.05,
      );
      final gMid = MetaballPinchPathBuilder.build(
        motherRoot: const Offset(100, 120),
        childCenter: const Offset(100, 88),
        childRadius: 22,
        spec: spec,
        connectProgress: 0.55,
      );
      final gEnd = MetaballPinchPathBuilder.build(
        motherRoot: const Offset(100, 120),
        childCenter: const Offset(100, 74),
        childRadius: 24,
        spec: spec,
        connectProgress: 0.96,
      );

      expect(gStart.fillPath.getBounds().isEmpty, isFalse);
      expect(gMid.fillPath.getBounds().isEmpty, isFalse);
      expect(gEnd.fillPath.getBounds().isEmpty, isFalse);
      expect(gStart.waistHalfWidth, greaterThan(gMid.waistHalfWidth));
      expect(gMid.waistHalfWidth, greaterThan(gEnd.waistHalfWidth));
      expect(gEnd.waistHalfWidth, lessThan(3.0));
    });

    test('PreviewMagnetAttraction pulls rim outward and DeformablePreviewClipper caches idle clips', () {
      const theta = -math.pi / 2 + 0.3;
      const magnet = PreviewMagnetAttraction(thetaRad: theta, strength: 0.85);
      expect(magnet.displacementAt(theta), greaterThan(9.0));
      expect(magnet.displacementAt(theta + 0.54), lessThan(0.0));

      final spec = OrganicBlobSpec.random(3);
      final idleA = DeformablePreviewClipper(
        spec: spec,
        blobHalf: 180,
        impulses: const [],
      );
      final idleB = DeformablePreviewClipper(
        spec: spec,
        blobHalf: 180,
        impulses: const [],
      );
      expect(idleA.shouldReclip(idleB), isFalse);

      final attracted = DeformablePreviewClipper(
        spec: spec,
        blobHalf: 180,
        impulses: const [],
        magnet: magnet,
      );
      expect(attracted.shouldReclip(idleA), isTrue);
    });
  });

  group('CameraStageGeometry & SoapBubbleSimulation', () {
    test('spawns truly random varied soap bubbles that drift organically with zero collisions', () {
      final sizes = [
        const Size(360, 660),
        const Size(390, 760),
        const Size(412, 860),
      ];
      final spec = OrganicBlobSpec.random(5);

      for (final bodySize in sizes) {
        final stage = CameraStageGeometry.fromBodySize(bodySize);
        final sim = SoapBubbleSimulation();
        final rng = math.Random(42);
        final bubbles = <CapturedPhotoBubble>[];

        for (var i = 0; i < 5; i++) {
          final plan = sim.pickRandomSpawn(
            stage: stage,
            previewSpec: spec,
            rng: rng,
            startFloatingInSky: true,
          );
          bubbles.add(
            CapturedPhotoBubble(
              momentId: 'b_$i',
              tempFilePath: '',
              blobSpec: spec,
              spawnPreviewSpec: spec,
              createdAt: DateTime(2026, 12, 21, 12, i),
              phase: plan.phase,
              diameter: plan.diameter,
              initialCenter: plan.initialCenter,
              budThetaRad: plan.budThetaRad,
              burstSeed: i * 37 + 11,
              pinchAnimation: kAlwaysCompleteAnimation,
              maxPull: plan.maxPull,
            ),
          );
          sim.syncBubbles(bubbles, stage, spec);
        }

        // Run 120 physics frames (~2.0s of organic air-current drift & elastic settling)
        final initialPositions = [
          for (final b in bubbles) sim.bodyOf(b.momentId)!.pos,
        ];
        for (var f = 0; f < 120; f++) {
          sim.step(
            1.0 / 60.0,
            bubbles: bubbles,
            stage: stage,
            previewSpec: spec,
          );
        }

        final settledSlots = [
          for (final b in bubbles) sim.liveSlotFor(b, stage: stage),
        ];

        // Bubbles genuinely move & wander on air currents (not frozen in place!)
        var movedCount = 0;
        for (var i = 0; i < bubbles.length; i++) {
          if ((settledSlots[i].center - initialPositions[i]).distance > 3.0) {
            movedCount++;
          }
        }
        expect(movedCount, greaterThanOrEqualTo(4));

        // Varied random diameters (not 5 identical fixed circles)
        final diameters = settledSlots.map((s) => s.size).toList();
        expect(
          diameters.reduce(math.max) - diameters.reduce(math.min),
          greaterThanOrEqualTo(10.0),
        );

        for (final s in settledSlots) {
          // Strict clearance below fixed top header bar
          expect(
            s.center.dy - s.size / 2,
            greaterThanOrEqualTo(CameraStageGeometry.headerHeight + 6.0),
          );
          // Strict clearance outside curved organic preview rim
          final rimPt = stage.previewRimPoint(theta: s.thetaRad, spec: spec);
          final edgeGap = (s.center - rimPt).distance - s.size / 2;
          expect(edgeGap, greaterThanOrEqualTo(8.0));
        }

        // Zero pairwise overlap across ALL 10 pairs after elastic cushion settling
        for (var i = 0; i < settledSlots.length; i++) {
          for (var j = i + 1; j < settledSlots.length; j++) {
            final a = settledSlots[i];
            final b = settledSlots[j];
            final dist = (a.center - b.center).distance;
            expect(dist, greaterThan((a.size + b.size) / 2 + 5.0));
          }
        }

        sim.dispose();
      }
    });
  });

  group('Chassis-locked OEM HAL-immune 1:1 sensor rotation', () {
    test('always rotates raw landscape sensor buffer by fixed chassis mounting angle', () {
      // Rear camera mounted at 90° CW -> landscape sensor buffer (4000x3000) always rotates 90°
      expect(
        MediaStorageService.resolveChassisLockedRotation(
          rawWidth: 4000,
          rawHeight: 3000,
          fixedSensorRotationDegrees: 90,
        ),
        90,
      );
      // Front camera mounted at 270° CW -> landscape sensor buffer always rotates 270°
      expect(
        MediaStorageService.resolveChassisLockedRotation(
          rawWidth: 4000,
          rawHeight: 3000,
          fixedSensorRotationDegrees: 270,
        ),
        270,
      );
      // Pre-rotated portrait buffer (3000x4000) stays locked at 0° without double rotating
      expect(
        MediaStorageService.resolveChassisLockedRotation(
          rawWidth: 3000,
          rawHeight: 4000,
          fixedSensorRotationDegrees: 90,
        ),
        0,
      );
      // Gallery imports (null fixed sensor rotation) defer cleanly to EXIF bakeOrientation
      expect(
        MediaStorageService.resolveChassisLockedRotation(
          rawWidth: 4000,
          rawHeight: 3000,
          fixedSensorRotationDegrees: null,
        ),
        isNull,
      );
    });
  });

  group('Notification local timezone & Instant Film Looks', () {
    test('NotificationService resolves UTC+7 and UTC+9 offsets cleanly (never UTC+0)', () {
      tz.initializeTimeZones();
      final ref = DateTime.utc(2026, 12, 21, 12, 0);

      final vn = NotificationService.resolveLocationForOffset(
        const Duration(hours: 7),
        referenceUtc: ref,
      );
      expect(
        vn.timeZone(ref.millisecondsSinceEpoch).offset,
        const Duration(hours: 7),
      );
      expect(vn.name, 'Asia/Ho_Chi_Minh');

      final jp = NotificationService.resolveLocationForOffset(
        const Duration(hours: 9),
        referenceUtc: ref,
      );
      expect(
        jp.timeZone(ref.millisecondsSinceEpoch).offset,
        const Duration(hours: 9),
      );
    });

    test('JotlookFilmLook transforms match expected mono, warm, fade, and original behavior', () {
      // Original leaves pixels untouched
      final origImg = img.Image(width: 2, height: 2);
      origImg.setPixelRgb(0, 0, 200, 100, 50);
      JotlookFilmLook.original.applyToImage(origImg);
      expect(origImg.getPixel(0, 0).r, 200);
      expect(origImg.getPixel(0, 0).g, 100);
      expect(origImg.getPixel(0, 0).b, 50);

      // Clear Sky lifts crisp airy daylight with subtle sky-blue clarity
      final clearImg = img.Image(width: 2, height: 2);
      clearImg.setPixelRgb(0, 0, 120, 120, 120);
      JotlookFilmLook.clear.applyToImage(clearImg);
      final cp = clearImg.getPixel(0, 0);
      expect(cp.b, greaterThan(cp.r));
      expect(cp.g, greaterThan(120));

      // Warm lifts red relative to blue
      final warmImg = img.Image(width: 2, height: 2);
      warmImg.setPixelRgb(0, 0, 120, 120, 120);
      JotlookFilmLook.warm.applyToImage(warmImg);
      final wp = warmImg.getPixel(0, 0);
      expect(wp.r, greaterThan(wp.b));

      // Fade lifts pure black into soft matte shadow
      final fadeImg = img.Image(width: 2, height: 2);
      fadeImg.setPixelRgb(0, 0, 0, 0, 0);
      JotlookFilmLook.fade.applyToImage(fadeImg);
      final fp = fadeImg.getPixel(0, 0);
      expect(fp.r, greaterThanOrEqualTo(15));
      expect(fp.b, greaterThanOrEqualTo(18));

      // Smooth GPU color-matrix cross-dissolve endpoints & midpoint
      expect(
        JotlookFilmLookX.lerpColorFilter(
          JotlookFilmLook.original,
          JotlookFilmLook.original,
          0.5,
        ),
        isNull,
      );
      expect(
        JotlookFilmLookX.lerpColorFilter(
          JotlookFilmLook.original,
          JotlookFilmLook.clear,
          0.0,
        ),
        isNull,
      );
      expect(
        JotlookFilmLookX.lerpColorFilter(
          JotlookFilmLook.original,
          JotlookFilmLook.clear,
          0.5,
        ),
        isNotNull,
      );
      expect(
        JotlookFilmLookX.lerpColorFilter(
          JotlookFilmLook.original,
          JotlookFilmLook.clear,
          1.0,
        ),
        isNotNull,
      );
    });
  });
}
