import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:jotlook/core/config/app_config.dart';
import 'package:jotlook/core/dna/memory_dna_engine.dart';
import 'package:jotlook/core/security/memory_access_policy.dart';
import 'package:jotlook/core/theme/jotlook_theme.dart';
import 'package:jotlook/core/utils/organic_blob.dart';
import 'package:jotlook/data/db/jotlook_database.dart';
import 'package:jotlook/data/models/moment.dart';
import 'package:jotlook/data/repositories/chain_fusion_repository.dart';
import 'package:jotlook/data/repositories/moment_repository.dart';
import 'package:jotlook/features/camera/time_window_screen.dart';
import 'package:jotlook/features/echo/memory_echo_screen.dart';
import 'package:jotlook/features/intelligence/local_intelligence_screen.dart';
import 'package:jotlook/features/museum/life_museum_screen.dart';
import 'package:jotlook/features/ocean/memory_ocean_screen.dart';
import 'package:jotlook/features/recap/living_wallpaper_screen.dart';
import 'package:jotlook/features/recap/recap_studio_catalog.dart';
import 'package:jotlook/features/recap/sound_before_sight_screen.dart';
import 'package:jotlook/features/recap/v2_recap_templates_screen.dart';
import 'package:jotlook/services/backup_service.dart';
import 'package:jotlook/services/entitlements_service.dart';
import 'package:jotlook/services/jotlook_capsule_service.dart';
import 'package:jotlook/services/local_intelligence_service.dart';
import 'package:jotlook/services/memory_echo_service.dart';
import 'package:jotlook/services/monetization_service.dart';
import 'package:jotlook/services/pdf_memory_book_service.dart';
import 'package:jotlook/services/performance_profile_service.dart';
import 'package:jotlook/state/app_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _StaticMoments extends MomentsController {
  _StaticMoments(this._items);
  final List<Moment> _items;
  @override
  Future<List<Moment>> build() async => _items;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('T22 — Memory DNA Stability, Safety & Legacy Preservation', () {
    test('generates identical bounded non-self-intersecting DNA across calls & JSON round-trips', () {
      final frozen = OrganicBlobSpec.random(777);
      final dna1 = MemoryDnaEngine.generate(
        stableMemoryId: 'mem-stable-uuid-001',
        captureTimestampUtcMs: 1766448000000,
        dominantColor: 0xFFE07853,
        audioRms: 0.42,
        audioSpectralCentroid: 0.61,
        motionIntensity: 0.25,
        userMoodLevel: 1,
        frozenBaseBlob: frozen,
      );
      final dna2 = MemoryDnaEngine.generate(
        stableMemoryId: 'mem-stable-uuid-001',
        captureTimestampUtcMs: 1766448000000,
        dominantColor: 0xFFE07853,
        audioRms: 0.42,
        audioSpectralCentroid: 0.61,
        motionIntensity: 0.25,
        userMoodLevel: 1,
        frozenBaseBlob: frozen,
      );

      expect(dna1.isGeometrySafe, isTrue);
      expect(dna1.toJsonString(), dna2.toJsonString());
      expect(dna1.effectiveBlobSpec.toJsonString(), frozen.toJsonString());

      final restored = MemoryDna.fromJsonString(dna1.toJsonString());
      expect(restored, isNotNull);
      expect(restored!.toJsonString(), dna1.toJsonString());

      // CIELAB perceptual distance sanity
      expect(MemoryDnaEngine.cielabDeltaE(0xFFFF2D22, 0xFFFF2D22), 0.0);
      expect(
        MemoryDnaEngine.cielabDeltaE(0xFF000000, 0xFFFFFFFF),
        greaterThan(95.0),
      );
    });
  });

  group('T24 — Memory Echo Privacy, Accuracy Ceiling & Multi-Signal Ranking', () {
    test('excludes locked, trashed, hidden & muted items; respects 150m radius + accuracy guard', () {
      final nowLocal = DateTime(2026, 12, 23, 9, 0);
      final futureUnlock = nowLocal
          .add(const Duration(days: 60))
          .toUtc()
          .millisecondsSinceEpoch;

      final anniversaryMem = Moment(
        id: 'echo_anniv',
        createdAt: DateTime(2025, 12, 23, 9, 10).toUtc().millisecondsSinceEpoch,
        localDate: '2025-12-23',
        caption: 'Năm ngoái cũng giờ này',
        imagePath: 'images/a.jpg',
        thumbPath: 'thumbs/a.jpg',
        lat: 10.7769,
        lng: 106.7009,
        dominantColor: 0xFFFF2D22,
        audioPath: 'audio/a.m4a',
        audioRms: 0.35,
        audioCentroid: 0.50,
        moodLevel: 1,
        updatedAt: 1000,
      );
      final sealedMem = anniversaryMem.copyWith(
        id: 'echo_sealed',
        unlockAt: futureUnlock,
      );
      final trashedMem = anniversaryMem.copyWith(
        id: 'echo_trash',
        deletedAt: 2000,
      );
      final hiddenMem = anniversaryMem.copyWith(
        id: 'echo_hidden',
        hideFromMemories: true,
      );

      final res = MemoryEchoService.findEchoes(
        candidates: [anniversaryMem, sealedMem, trashedMem, hiddenMem],
        accessContext: MemoryAccessContext(isAppLocked: false),
        nowLocal: nowLocal,
        currentLat: 10.7770,
        currentLng: 106.7009,
        locationAccuracyMeters: 15.0,
        referenceColorArgb: 0xFFFF3025,
        referenceAudioRms: 0.36,
        referenceAudioCentroid: 0.52,
        referenceMoodLevel: 1,
      );

      expect(res.map((e) => e.moment.id).toList(), ['echo_anniv']);
      expect(res.first.daysAgo, 365);
      expect(res.first.score, greaterThan(0.7));

      // Low GPS accuracy (> 120m) MUST suppress Location Echo
      final lowAccOnlyLoc = MemoryEchoService.findEchoes(
        candidates: [anniversaryMem],
        accessContext: MemoryAccessContext(isAppLocked: false),
        nowLocal: DateTime(2026, 6, 15, 22, 0),
        prefs: const MemoryEchoPreferences(
          enableLocation: true,
          enableTime: false,
          enableColor: false,
          enableSound: false,
          enableMood: false,
          enableAnniversary: false,
        ),
        currentLat: 10.7770,
        currentLng: 106.7009,
        locationAccuracyMeters: 500.0,
      );
      expect(lowAccOnlyLoc, isEmpty);

      // Muted moment never reappears
      final muted = MemoryEchoService.findEchoes(
        candidates: [anniversaryMem],
        accessContext: MemoryAccessContext(isAppLocked: false),
        nowLocal: nowLocal,
        prefs: const MemoryEchoPreferences(mutedMomentIds: {'echo_anniv'}),
      );
      expect(muted, isEmpty);
    });
  });

  group('T26, T27 & T28 — Memory Chains M:N, Reversible Fusion & Reflections', () {
    test('deleting a Chain or undoing a Fusion NEVER deletes original moments; Reflections never overwrite captions', () async {
      final db = await JotlookDatabase.open(customPath: inMemoryDatabasePath);
      final momentRepo = MomentRepository(db);
      final cfRepo = ChainFusionRepository(db);

      const m1 = Moment(
        id: 'cf_m1',
        createdAt: 1000,
        localDate: '2026-12-20',
        caption: 'Ghi chú gốc bất biến',
        imagePath: 'images/cf_m1.jpg',
        thumbPath: 'thumbs/cf_m1.jpg',
        updatedAt: 1000,
      );
      const m2 = Moment(
        id: 'cf_m2',
        createdAt: 2000,
        localDate: '2026-12-21',
        caption: 'Khoảnh khắc thứ hai',
        imagePath: 'images/cf_m2.jpg',
        thumbPath: 'thumbs/cf_m2.jpg',
        updatedAt: 2000,
      );
      await momentRepo.insertMoment(m1);
      await momentRepo.insertMoment(m2);

      // T26: Link m1 into 2 chains -> delete chain 1 -> chain 2 & m1 stay intact!
      await cfRepo.upsertChain(
        const MemoryChain(id: 'ch1', name: 'Chain 1', createdAt: 1, updatedAt: 1),
      );
      await cfRepo.upsertChain(
        const MemoryChain(id: 'ch2', name: 'Chain 2', createdAt: 2, updatedAt: 2),
      );
      await cfRepo.addMomentToChain(chainId: 'ch1', momentId: 'cf_m1', isMilestone: true);
      await cfRepo.addMomentToChain(chainId: 'ch2', momentId: 'cf_m1');
      await cfRepo.addMomentToChain(chainId: 'ch2', momentId: 'cf_m2');

      await cfRepo.deleteChain('ch1');
      expect((await momentRepo.getAll()).length, 2);
      expect(await cfRepo.getChainIdsForMoment('cf_m1'), ['ch2']);

      // T27: Reversible Fusion create & undo
      await cfRepo.upsertChain(
        const MemoryChain(id: 'ch_fus', name: 'Fused', createdAt: 3, updatedAt: 3),
      );
      await cfRepo.recordFusion(
        const MemoryFusionRecord(
          id: 'fus1',
          kind: 'chain',
          title: 'Fused',
          momentIds: ['cf_m1', 'cf_m2'],
          linkedChainId: 'ch_fus',
          createdAt: 3,
        ),
      );
      expect((await cfRepo.getActiveFusions()).length, 1);
      await cfRepo.undoFusion('fus1');
      expect(await cfRepo.getActiveFusions(), isEmpty);
      expect((await momentRepo.getAll()).length, 2);

      // T28: Sound Before Sight separate dated Reflection keeps original caption intact!
      await cfRepo.addReflection(
        const MemoryReflection(
          id: 'ref1',
          momentId: 'cf_m1',
          body: 'Một năm sau nghe lại vẫn thấy ấm áp.',
          createdAt: 5000,
        ),
      );
      final refs = await cfRepo.getReflectionsForMoment('cf_m1');
      expect(refs.length, 1);
      final reloadedM1 = (await momentRepo.getAll()).firstWhere((m) => m.id == 'cf_m1');
      expect(reloadedM1.caption, 'Ghi chú gốc bất biến');

      await db.close();
    });
  });

  group('T30 & T31 — .jotlook Capsule Cross-Platform Export, Encryption & Failure Guards', () {
    test('exports GPS-stripped AES-256 .jotlook capsule, blocks wrong password/tamper, skips duplicates', () async {
      final root = await Directory.systemTemp.createTemp('jotlook_t30_');
      try {
        final docsA = Directory(p.join(root.path, 'docsA'));
        final docsB = Directory(p.join(root.path, 'docsB'));
        for (final d in [docsA, docsB]) {
          await Directory(p.join(d.path, 'images')).create(recursive: true);
          await Directory(p.join(d.path, 'thumbs')).create(recursive: true);
        }
        await File(p.join(docsA.path, 'images', 'c1.jpg')).writeAsBytes([0xFF, 0xD8, 1, 2, 0xFF, 0xD9]);
        await File(p.join(docsA.path, 'thumbs', 'c1.jpg')).writeAsBytes([0xFF, 0xD8, 3, 4, 0xFF, 0xD9]);

        final futureUnlock = DateTime.now()
            .toUtc()
            .add(const Duration(days: 90))
            .millisecondsSinceEpoch;
        final dna = MemoryDnaEngine.generate(
          stableMemoryId: 'cap_m1',
          captureTimestampUtcMs: 1766448000000,
          dominantColor: 0xFFFF2D22,
        );
        final mOpen = Moment(
          id: 'cap_m1',
          createdAt: 1766448000000,
          localDate: '2026-12-23',
          caption: 'Chuyến đi Đà Lạt',
          imagePath: 'images/c1.jpg',
          thumbPath: 'thumbs/c1.jpg',
          lat: 11.9404,
          lng: 108.4583,
          locationLabel: 'Đà Lạt',
          dnaJson: dna.toJsonString(),
          updatedAt: 1766448000000,
        );
        final mSealed = mOpen.copyWith(id: 'cap_sealed', unlockAt: futureUnlock);

        final capFile = await JotlookCapsuleService.instance.exportCapsule(
          title: 'Our_First_Trip',
          description: 'Gửi tặng bạn',
          selectedMoments: [mOpen, mSealed],
          accessContext: MemoryAccessContext(isAppLocked: false),
          password: 'TripSecret2026',
          customDocsPath: docsA.path,
          customTempPath: root.path,
        );
        expect(capFile.path.endsWith('.jotlook'), isTrue);
        expect(JotlookCapsuleService.isEncryptedCapsuleFile(capFile.path), isTrue);

        final dbB = await JotlookDatabase.open(customPath: p.join(root.path, 'b.db'));
        final repoB = MomentRepository(dbB);

        // Wrong password MUST fail safely
        final wrong = await JotlookCapsuleService.instance.previewCapsule(
          filePath: capFile.path,
          db: dbB,
          password: 'WrongPassword',
        );
        expect(wrong.valid, isFalse);

        // Corrupt file MUST fail safely
        final badFile = File(p.join(root.path, 'bad.jotlook'));
        await badFile.writeAsBytes([0, 1, 2, 3, 4]);
        final badPreview = await JotlookCapsuleService.instance.previewCapsule(
          filePath: badFile.path,
          db: dbB,
        );
        expect(badPreview.valid, isFalse);

        // Valid import: only mOpen (mSealed excluded!), GPS stripped, DNA preserved!
        final imp1 = await JotlookCapsuleService.instance.importCapsule(
          filePath: capFile.path,
          db: dbB,
          password: 'TripSecret2026',
          customDocsPath: docsB.path,
        );
        expect(imp1.success, isTrue);
        expect(imp1.importedCount, 1);
        final imported = (await repoB.getAll()).single;
        expect(imported.id, 'cap_m1');
        expect(imported.lat, isNull);
        expect(imported.locationLabel, isNull);
        expect(imported.effectiveMemoryDna.toJsonString(), dna.toJsonString());

        // Re-importing same capsule detects duplicate & skips it cleanly!
        final imp2 = await JotlookCapsuleService.instance.importCapsule(
          filePath: capFile.path,
          db: dbB,
          password: 'TripSecret2026',
          customDocsPath: docsB.path,
        );
        expect(imp2.success, isTrue);
        expect(imp2.importedCount, 0);
        expect(imp2.skippedDuplicates, 1);

        await dbB.close();
      } finally {
        await root.delete(recursive: true);
      }
    });
  });

  group('T33 — On-Device Intelligence (Blur, dHash Duplicates, Smart Cover & Smart Recap)', () {
    test('detects sharp vs blurry frames, clusters near-duplicates, & respects manual day covers offline', () {
      // Sharp high-contrast checkerboard
      final sharpImg = img.Image(width: 128, height: 128);
      for (var y = 0; y < 128; y++) {
        for (var x = 0; x < 128; x++) {
          final v = ((x ~/ 8 + y ~/ 8) % 2 == 0) ? 240 : 15;
          sharpImg.setPixelRgb(x, y, v, v, v);
        }
      }
      // Flat blurry frame
      final blurryImg = img.Image(width: 128, height: 128);
      img.fill(blurryImg, color: img.ColorRgb8(120, 120, 120));

      final sharpA = LocalIntelligenceService.analyzeImage(sharpImg);
      final blurryA = LocalIntelligenceService.analyzeImage(blurryImg);

      expect(sharpA.isLikelyBlurry, isFalse);
      expect(blurryA.isLikelyBlurry, isTrue);
      expect(sharpA.blurVariance, greaterThan(blurryA.blurVariance));
      expect(
        LocalIntelligenceService.hammingDistance(
          sharpA.perceptualHash64,
          sharpA.perceptualHash64,
        ),
        0,
      );

      final ctx = MemoryAccessContext(isAppLocked: false);
      final mSharp = Moment(
        id: 'm_sharp',
        createdAt: 1000,
        localDate: '2026-12-23',
        caption: 'Sharp',
        imagePath: 'images/s.jpg',
        thumbPath: 'thumbs/s.jpg',
        blurScore: sharpA.blurVariance,
        perceptualHash: sharpA.perceptualHash64,
        updatedAt: 1000,
      );
      final mDupBlurry = mSharp.copyWith(
        id: 'm_blur',
        createdAt: 1001,
        blurScore: blurryA.blurVariance,
      );
      final clusters = LocalIntelligenceService.findDuplicateClusters(
        moments: [mSharp, mDupBlurry],
        accessContext: ctx,
      );
      expect(clusters.length, 1);
      expect(clusters.first.recommendedKeeperId, 'm_sharp');

      // Manual day cover MUST NOT be overwritten by Smart Cover!
      final mManualCover = mDupBlurry.copyWith(isDayCover: true);
      expect(
        LocalIntelligenceService.pickSmartCover(
          [mSharp, mManualCover],
          accessContext: ctx,
        )?.id,
        'm_blur',
      );

      // Smart Recap curates diverse time-spread subset
      final curated = LocalIntelligenceService.curateSmartRecap(
        candidates: [mSharp, mDupBlurry],
        accessContext: ctx,
        targetCount: 1,
      );
      expect(curated.length, 1);
    });
  });

  group('T34 & T35 — Incremental Backup Lineage, Broken-Chain Safety & v7 Cross-Platform Restore', () {
    test('protects base backup lineage, rejects missing base, and restores Full + Incremental chain cleanly', () async {
      final root = await Directory.systemTemp.createTemp('jotlook_t34_');
      try {
        final docsA = Directory(p.join(root.path, 'docsA'));
        final docsB = Directory(p.join(root.path, 'docsB'));
        for (final d in [docsA, docsB]) {
          await Directory(p.join(d.path, 'images')).create(recursive: true);
          await Directory(p.join(d.path, 'thumbs')).create(recursive: true);
        }
        await File(p.join(docsA.path, 'images', 'f1.jpg')).writeAsBytes([0xFF, 0xD8, 1, 0xFF, 0xD9]);
        await File(p.join(docsA.path, 'thumbs', 'f1.jpg')).writeAsBytes([0xFF, 0xD8, 2, 0xFF, 0xD9]);
        await File(p.join(docsA.path, 'images', 'i2.jpg')).writeAsBytes([0xFF, 0xD8, 3, 0xFF, 0xD9]);
        await File(p.join(docsA.path, 'thumbs', 'i2.jpg')).writeAsBytes([0xFF, 0xD8, 4, 0xFF, 0xD9]);

        final dbA = await JotlookDatabase.open(customPath: p.join(root.path, 'a.db'));
        final repoA = MomentRepository(dbA);
        final cfA = ChainFusionRepository(dbA);

        await repoA.insertMoment(
          const Moment(
            id: 'base_1',
            createdAt: 1000,
            localDate: '2026-12-20',
            caption: 'Base photo',
            imagePath: 'images/f1.jpg',
            thumbPath: 'thumbs/f1.jpg',
            updatedAt: 1000,
          ),
        );
        final fullBak = await BackupService.instance.exportEncryptedBackup(
          dbA,
          password: 'ChainPassword9!',
          backupId: 'full_001',
          customDocsPath: docsA.path,
          customOutputPath: p.join(root.path, 'full_001.jlbak'),
          customTempPath: root.path,
        );
        await cfA.insertBackupRecord(
          const BackupHistoryRecord(
            id: 'full_001',
            kind: 'full',
            fileName: 'full_001.jlbak',
            momentCount: 1,
            checksumSha256: 'abc',
            encrypted: true,
            verified: true,
            createdAt: 1500,
          ),
        );

        // Add moment 2 + chain + reflection after base
        await repoA.insertMoment(
          const Moment(
            id: 'inc_2',
            createdAt: 2000,
            localDate: '2026-12-22',
            caption: 'New delta photo',
            imagePath: 'images/i2.jpg',
            thumbPath: 'thumbs/i2.jpg',
            updatedAt: 2000,
          ),
        );
        await cfA.upsertChain(
          const MemoryChain(id: 'ch_v7', name: 'Trip', createdAt: 2000, updatedAt: 2000),
        );
        await cfA.addMomentToChain(chainId: 'ch_v7', momentId: 'inc_2');
        await cfA.addReflection(
          const MemoryReflection(
            id: 'ref_v7',
            momentId: 'inc_2',
            body: 'Nhớ chuyến đi này!',
            createdAt: 2100,
          ),
        );

        final incBak = await BackupService.instance.exportIncrementalBackup(
          dbA,
          baseBackupId: 'full_001',
          sinceUtcMs: 1500,
          backupId: 'inc_002',
          password: 'ChainPassword9!',
          customDocsPath: docsA.path,
          customOutputPath: p.join(root.path, 'inc_002.jlbak'),
          customTempPath: root.path,
        );
        await cfA.insertBackupRecord(
          const BackupHistoryRecord(
            id: 'inc_002',
            kind: 'incremental',
            baseBackupId: 'full_001',
            fileName: 'inc_002.jlbak',
            momentCount: 1,
            checksumSha256: 'def',
            encrypted: true,
            verified: true,
            createdAt: 2200,
          ),
        );

        // Deleting base while incremental depends on it MUST be blocked!
        expect(await cfA.deleteBackupRecordSafe('full_001'), isFalse);

        final dbB = await JotlookDatabase.open(customPath: p.join(root.path, 'b.db'));
        // Restoring incremental alone without full base MUST fail safely!
        final broken = await BackupService.instance.restoreBackupChain(
          orderedArchivePaths: [incBak.path],
          db: dbB,
          password: 'ChainPassword9!',
          customDocsPath: docsB.path,
          customTempPath: root.path,
        );
        expect(broken.success, isFalse);

        // Restoring [full, inc] restores moments, chains, and reflections!
        final restored = await BackupService.instance.restoreBackupChain(
          orderedArchivePaths: [fullBak.path, incBak.path],
          db: dbB,
          password: 'ChainPassword9!',
          customDocsPath: docsB.path,
          customTempPath: root.path,
        );
        expect(restored.success, isTrue);
        final bMoments = await MomentRepository(dbB).getAll();
        expect(bMoments.map((m) => m.id).toSet(), {'base_1', 'inc_2'});
        final bChains = await ChainFusionRepository(dbB).getAllChains();
        expect(bChains.map((c) => c.id), ['ch_v7']);
        final bRefs = await ChainFusionRepository(dbB).getReflectionsForMoment('inc_2');
        expect(bRefs.length, 1);

        await dbA.close();
        await dbB.close();
      } finally {
        await root.delete(recursive: true);
      }
    });
  });

  group('T36, T40, T41, T44 & T45 — Zero Backend Audit, Lifetime Billing, Performance Tier, v5->v7 Migration & 20 Layouts', () {
    test('T36 & T45: zero forbidden backend/ad/tracking SDKs in pubspec.yaml & clean release defaults', () {
      final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
      for (final forbidden in [
        'firebase_',
        'supabase',
        'amplify',
        'google_mobile_ads',
        'onesignal',
        'sentry',
        'mixpanel',
        'amplitude',
        'openai',
      ]) {
        expect(pubspec.contains(forbidden), isFalse, reason: 'Forbidden SDK: $forbidden');
      }
      expect(AppConfig.enableAds, isFalse);
      expect(AppConfig.enableIap, isFalse);
      expect(AppConfig.enforcePlusGates, isFalse);
      expect(AppConfig.enableGoogleDriveSync, isFalse);
      expect(AppConfig.enableSyncV2, isFalse);
      expect(RecapStudioCatalog.all20.length, 20);
      expect(MemoryBookTheme.values.length, 8);
    });

    test('T40 & T41: Pro Lifetime purchase & Adaptive Performance budgets', () async {
      final sandbox = SandboxStoreBillingAdapter();
      expect(
        await sandbox.purchaseWithOutcome(AppConfig.proLifetimeEarlyId),
        PurchaseOutcome.purchased,
      );
      expect(await sandbox.currentStatus(), SubscriptionStatus.lifetime);

      final low = PerformanceProfileService.resolve(
        mode: PerformanceTierMode.automatic,
        thermalThrottled: true,
      );
      expect(low.effectiveTier, PerformanceTierMode.low);
      expect(low.enableBlurEffects, isFalse);
      expect(low.allow4kVideoExport, isFalse);

      final saver = PerformanceProfileService.resolve(
        mode: PerformanceTierMode.batterySaver,
      );
      expect(saver.enableBubblePhysics, isFalse);
      expect(saver.allowBackgroundAnalysis, isFalse);

      final high = PerformanceProfileService.resolve(
        mode: PerformanceTierMode.high,
      );
      expect(high.allow4kVideoExport, isTrue);
    });

    test('T44: upgrades simulated v5 DB directly to v7 idempotently preserving 4.5s audio & sealed capsule', () async {
      final root = await Directory.systemTemp.createTemp('jotlook_t44_');
      try {
        final dbPath = p.join(root.path, 'v5_to_v7.db');
        final oldDb = await openDatabase(
          dbPath,
          version: 5,
          onCreate: (db, version) async {
            await db.execute(
              'CREATE TABLE journeys (id TEXT PRIMARY KEY, name TEXT NOT NULL, color_hex TEXT NOT NULL, icon_name TEXT NOT NULL DEFAULT "sparkles", sort_order INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL)',
            );
            await db.execute(
              'CREATE TABLE moments (id TEXT PRIMARY KEY, created_at INTEGER NOT NULL, local_date TEXT NOT NULL, caption TEXT NOT NULL DEFAULT "", image_path TEXT NOT NULL, thumb_path TEXT NOT NULL, mood_id TEXT, journey_id TEXT, lat REAL, lng REAL, location_label TEXT, hide_location INTEGER NOT NULL DEFAULT 0, rating INTEGER, cost REAL, metric_value REAL, is_day_cover INTEGER NOT NULL DEFAULT 0, blob_spec_json TEXT, camera_lens TEXT, zoom_ratio REAL, flash_mode TEXT, device_gallery_uri TEXT, audio_path TEXT, video_path TEXT, unlock_at INTEGER, dominant_color INTEGER, updated_at INTEGER NOT NULL)',
            );
            await db.insert('moments', {
              'id': 'v5_audio_1',
              'created_at': 1766448000000,
              'local_date': '2026-12-20',
              'caption': 'Giọng nói 4.5s cũ',
              'image_path': 'images/v5.jpg',
              'thumb_path': 'thumbs/v5.jpg',
              'audio_path': 'audio/v5_45s.m4a',
              'unlock_at': 1893456000000,
              'updated_at': 1766448000000,
            });
          },
        );
        await oldDb.close();

        final db = await JotlookDatabase.open(customPath: dbPath);
        await JotlookDatabase.runMigrations(db, oldVersion: 5, newVersion: 7);
        final m = (await MomentRepository(db).getAll()).single;
        expect(m.audioPath, 'audio/v5_45s.m4a');
        expect(m.unlockAt, 1893456000000);
        expect(m.effectiveMemoryDna.isGeometrySafe, isTrue);
        await db.close();
      } finally {
        await root.delete(recursive: true);
      }
    });
  });

  group('T23, T25, T28, T29, T32, T42 & 50k Metadata Scale — V2 Full Screen Accessibility & Scale', () {
    test('50,000 synthetic metadata rows paginate cleanly under 250ms (V2 Section 26)', () async {
      final db = await JotlookDatabase.open(customPath: inMemoryDatabasePath);
      final repo = MomentRepository(db);
      final swInsert = Stopwatch()..start();
      await db.transaction((txn) async {
        final batch = txn.batch();
        for (var i = 0; i < 50000; i++) {
          final ts = 1700000000000 + i * 60000;
          batch.insert('moments', {
            'id': 'm50k_$i',
            'created_at': ts,
            'local_date': '2026-12-${((i % 28) + 1).toString().padLeft(2, '0')}',
            'caption': 'Note #$i',
            'image_path': 'images/m50k_$i.jpg',
            'thumb_path': 'thumbs/m50k_$i.jpg',
            'storage_state': 'committed',
            'updated_at': ts,
          });
        }
        await batch.commit(noResult: true);
      });
      swInsert.stop();

      final swTailPage = Stopwatch()..start();
      final tailPage = await repo.getPage(limit: 50, offset: 49900);
      swTailPage.stop();
      expect(tailPage.length, 50);

      final swCursorPage = Stopwatch()..start();
      final cursorPage = await repo.getPage(
        limit: 50,
        beforeCreatedAt: tailPage.last.createdAt,
      );
      swCursorPage.stop();
      expect(cursorPage.length, 50);

      // ignore: avoid_print
      print(
        '[V2 50k Metadata Benchmark] insert50k=${swInsert.elapsedMilliseconds}ms | '
        'offsetPage50@49900=${swTailPage.elapsedMilliseconds}ms | '
        'keysetCursorPage50=${swCursorPage.elapsedMilliseconds}ms',
      );
      expect(swTailPage.elapsedMilliseconds, lessThan(250));
      expect(swCursorPage.elapsedMilliseconds, lessThan(25));
      await db.close();
    });

    testWidgets('pumps Ocean, Museum, Sound Before Sight, Time Window, Wallpaper, Echo, Intelligence & 20-Layout Studio with zero overflow & zero sealed leaks', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final futureUnlock = DateTime.now()
          .toUtc()
          .add(const Duration(days: 60))
          .millisecondsSinceEpoch;
      const mOpen = Moment(
        id: 'ui_1',
        createdAt: 1766448000000,
        localDate: '2026-12-23',
        caption: 'Bình minh',
        imagePath: 'images/missing_1.jpg',
        thumbPath: 'thumbs/missing_1.jpg',
        audioPath: 'audio/a1.m4a',
        dominantColor: 0xFFFF2D22,
        updatedAt: 1766448000000,
      );
      final mSealed = mOpen.copyWith(
        id: 'ui_sealed',
        caption: 'TOP_SECRET_SEALED_TEXT',
        unlockAt: futureUnlock,
      );

      await tester.binding.setSurfaceSize(const Size(412, 892));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      for (final screen in const <Widget>[
        MemoryOceanScreen(),
        LifeMuseumScreen(),
        SoundBeforeSightScreen(),
        TimeWindowScreen(),
        LivingWallpaperScreen(),
        MemoryEchoScreen(),
        LocalIntelligenceScreen(),
        V2RecapTemplatesScreen(),
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              momentsControllerProvider.overrideWith(
                () => _StaticMoments([mOpen, mSealed]),
              ),
            ],
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(412, 892),
                textScaler: TextScaler.linear(1.6),
                disableAnimations: true,
              ),
              child: MaterialApp(
                theme: buildJotlookTheme(isDark: true),
                home: screen,
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.text('TOP_SECRET_SEALED_TEXT'), findsNothing);
        final err = tester.takeException();
        expect(err, isNull, reason: '${screen.runtimeType} threw: $err');
      }
    });
  });
}
