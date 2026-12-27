import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:jotlook/core/config/app_config.dart';
import 'package:jotlook/core/security/memory_access_policy.dart';
import 'package:jotlook/core/utils/jotlook_jpeg_metadata.dart';
import 'package:jotlook/data/db/jotlook_database.dart';
import 'package:jotlook/data/models/jotlook_space.dart';
import 'package:jotlook/data/models/journey.dart';
import 'package:jotlook/data/models/moment.dart';
import 'package:jotlook/data/repositories/chain_fusion_repository.dart';
import 'package:jotlook/data/repositories/journey_repository.dart';
import 'package:jotlook/data/repositories/moment_repository.dart';
import 'package:jotlook/data/repositories/space_repository.dart';
import 'package:jotlook/services/backup_service.dart';
import 'package:jotlook/services/jotlook_capsule_service.dart';
import 'package:jotlook/services/media_storage_service.dart';
import 'package:jotlook/services/monetization_service.dart';
import 'package:jotlook/services/widget_sync_service.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Uint8List _makeValidJpeg() {
  final image = img.Image(width: 24, height: 24);
  for (var y = 0; y < 24; y++) {
    for (var x = 0; x < 24; x++) {
      image.setPixelRgba(x, y, 220, 45, 34, 255);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Audit P0 Regression — SQLite CASCADE & Space Orphan Protection', () {
    test(
      'upsertSpace, upsertChain, upsertJourney, and insertMoment NEVER cascade-wipe children',
      () async {
        final tmp = Directory.systemTemp.createTempSync('jotlook_audit_db_');
        final db = await JotlookDatabase.open(
          customPath: p.join(tmp.path, 'audit.db'),
        );
        try {
          final spaceRepo = SpaceRepository(db);
          final journeyRepo = JourneyRepository(db);
          final momentRepo = MomentRepository(db);
          final chainRepo = ChainFusionRepository(db);
          final now = DateTime.now().toUtc().millisecondsSinceEpoch;

          final babySpace = JotlookSpace(
            id: 'sp_baby',
            kind: JotlookSpaceKind.baby,
            name: 'Baby A',
            createdAt: now,
            updatedAt: now,
          );
          await spaceRepo.upsertSpace(babySpace);

          final tag = Journey(
            id: 'tag_1',
            name: 'First Steps',
            iconName: 'lucide:baby',
            colorHex: '#FF2D22',
            sortOrder: 0,
            createdAt: now,
          );
          await journeyRepo.upsertJourney(tag);

          final m = Moment(
            id: 'mom_1',
            createdAt: now,
            localDate: '2026-12-23',
            caption: 'Initial note',
            imagePath: 'images/mom_1.jpg',
            thumbPath: 'thumbs/mom_1.jpg',
            journeyId: 'tag_1',
            updatedAt: now,
          );
          await momentRepo.insertMoment(m, spaceId: 'sp_baby');

          final chain = MemoryChain(
            id: 'ch_1',
            name: 'Year 1',
            createdAt: now,
            updatedAt: now,
          );
          await chainRepo.upsertChain(chain);
          await chainRepo.addMomentToChain(
            chainId: 'ch_1',
            momentId: 'mom_1',
            isMilestone: true,
          );
          await chainRepo.addReflection(
            MemoryReflection(
              id: 'ref_1',
              momentId: 'mom_1',
              body: 'Looking back fondly',
              createdAt: now,
            ),
          );

          // Now UPDATE every parent entity via upsert/insertMoment:
          await spaceRepo.upsertSpace(babySpace.copyWith(name: 'Baby Renamed'));
          await journeyRepo.upsertJourney(
            Journey(
              id: 'tag_1',
              name: 'First Steps Renamed',
              iconName: 'lucide:baby',
              colorHex: '#FF2D22',
              sortOrder: 0,
              createdAt: now,
            ),
          );
          await chainRepo.upsertChain(chain.copyWith(name: 'Year 1 Renamed'));
          await momentRepo.insertMoment(
            m.copyWith(caption: 'Updated note', updatedAt: now + 1000),
            spaceId: 'sp_baby',
          );

          // Verify ZERO child links / reflections / tags were cascade-deleted!
          expect(await spaceRepo.getSpaceIdsForMoment('mom_1'), contains('sp_baby'));
          expect((await chainRepo.getItemsForChain('ch_1')).length, 1);
          expect((await chainRepo.getItemsForChain('ch_1')).first.isMilestone, isTrue);
          expect((await chainRepo.getReflectionsForMoment('mom_1')).length, 1);
          expect((await momentRepo.getById('mom_1'))?.journeyId, 'tag_1');

          // Re-adding existing moment to chain preserves milestone flag
          await chainRepo.addMomentToChain(chainId: 'ch_1', momentId: 'mom_1');
          expect((await chainRepo.getItemsForChain('ch_1')).first.isMilestone, isTrue);

          // Deleting non-default Space re-links exclusive moment to space_default!
          await spaceRepo.deleteSpace('sp_baby');
          final remainingSpaces = await spaceRepo.getSpaceIdsForMoment('mom_1');
          expect(remainingSpaces, contains(JotlookSpace.defaultSpaceId));
        } finally {
          await db.close();
          tmp.deleteSync(recursive: true);
        }
      },
    );
  });

  group('Audit P0 Regression — EXIF Stripping, Share Redaction & Capsule Safety', () {
    test(
      'stripAllMetadata strips raw GPS EXIF & JOTLOOK_META_V1 and Capsule import resists unknown FK + path clobber',
      () async {
        final rawJpg = _makeValidJpeg();
        final meta = JotlookEmbeddedMeta(
          id: 'geo_1',
          createdAt: DateTime.utc(2026, 5, 1, 9, 0).millisecondsSinceEpoch,
          localDate: '2026-05-01',
          caption: 'Secret home address',
          lat: 10.7769,
          lng: 106.7009,
          locationLabel: 'My Home',
          hideLocation: false,
        );
        final embedded = JotlookJpegMetadataCodec.embedMetadata(rawJpg, meta);
        expect(JotlookJpegMetadataCodec.extractMetadata(embedded), isNotNull);

        final stripped = JotlookJpegMetadataCodec.stripAllMetadata(embedded);
        expect(JotlookJpegMetadataCodec.extractMetadata(stripped), isNull);
        expect(img.decodeImage(stripped), isNotNull); // Still valid JPEG!

        // hideLocation == true MUST omit GPS from JotlookEmbeddedMeta.toJson()
        final hiddenJson = JotlookEmbeddedMeta(
          id: 'geo_2',
          createdAt: meta.createdAt,
          localDate: '2026-05-01',
          caption: 'Hidden place',
          lat: 10.7769,
          lng: 106.7009,
          locationLabel: 'Private Home',
          hideLocation: true,
        ).toJson();
        expect(hiddenJson.containsKey('lat'), isFalse);
        expect(hiddenJson.containsKey('lng'), isFalse);
        expect(hiddenJson.containsKey('locationLabel'), isFalse);

        // redactForShare MUST honor moment.hideLocation even when includeLocation=true
        final redacted = MemoryAccessPolicy.redactForShare(
          Moment(
            id: 'r1',
            createdAt: meta.createdAt,
            localDate: '2026-05-01',
            caption: 'Hi',
            imagePath: 'images/r1.jpg',
            thumbPath: 'thumbs/r1.jpg',
            lat: 10.77,
            lng: 106.7,
            locationLabel: 'Home',
            hideLocation: true,
            deviceGalleryUri: 'content://media/1',
            ocrText: 'Bank PIN 9999',
            rating: 5,
            cost: 120.0,
            metricValue: 42.0,
            updatedAt: meta.createdAt,
          ),
          options: const ShareRedactionOptions(includeLocation: true),
        );
        expect(redacted.lat, isNull);
        expect(redacted.locationLabel, isNull);
        expect(redacted.deviceGalleryUri, isNull);
        expect(redacted.ocrText, isNull);
        expect(redacted.rating, isNull);
        expect(redacted.cost, isNull);
        expect(redacted.metricValue, isNull);

        // Cross-device Capsule export strips EXIF/COM & receiver import does not crash on unknown journeyId
        final tmp = Directory.systemTemp.createTempSync('jotlook_audit_cap_');
        final srcDocs = Directory(p.join(tmp.path, 'src_docs'))..createSync();
        final dstDocs = Directory(p.join(tmp.path, 'dst_docs'))..createSync();
        Directory(p.join(srcDocs.path, 'images')).createSync(recursive: true);
        Directory(p.join(srcDocs.path, 'thumbs')).createSync(recursive: true);
        Directory(p.join(dstDocs.path, 'images')).createSync(recursive: true);
        Directory(p.join(dstDocs.path, 'thumbs')).createSync(recursive: true);

        File(p.join(srcDocs.path, 'images', 'c1.jpg')).writeAsBytesSync(embedded);
        File(p.join(srcDocs.path, 'thumbs', 'c1.jpg')).writeAsBytesSync(embedded);
        // Existing local file on receiver with SAME filename 'images/c1.jpg'
        final receiverExisting = File(p.join(dstDocs.path, 'images', 'c1.jpg'))
          ..writeAsBytesSync(Uint8List.fromList([1, 2, 3, 4]));

        final mSrc = Moment(
          id: 'cap_m_1',
          createdAt: meta.createdAt,
          localDate: '2026-05-01',
          caption: 'Trip memory',
          imagePath: 'images/c1.jpg',
          thumbPath: 'thumbs/c1.jpg',
          journeyId: 'sender_only_journey_xyz',
          lat: 10.77,
          lng: 106.7,
          locationLabel: 'Saigon',
          updatedAt: meta.createdAt,
        );
        final capFile = await JotlookCapsuleService.instance.exportCapsule(
          title: 'Safe Trip',
          selectedMoments: [mSrc],
          accessContext: MemoryAccessContext(isAppLocked: false),
          customDocsPath: srcDocs.path,
          customTempPath: tmp.path,
        );

        // Inspect archive JPEG inside capsule — must have ZERO embedded EXIF/COM!
        final archive = ZipDecoder().decodeBytes(capFile.readAsBytesSync());
        final archivedImg =
            archive.files.firstWhere((f) => f.name == 'images/c1.jpg');
        expect(
          JotlookJpegMetadataCodec.extractMetadata(
            Uint8List.fromList(archivedImg.content as List<int>),
          ),
          isNull,
        );

        final dstDb = await JotlookDatabase.open(
          customPath: p.join(tmp.path, 'dst.db'),
        );
        try {
          final res = await JotlookCapsuleService.instance.importCapsule(
            filePath: capFile.path,
            db: dstDb,
            customDocsPath: dstDocs.path,
          );
          expect(res.success, isTrue, reason: res.errorMessage);
          expect(res.importedCount, 1);
          // Receiver's pre-existing images/c1.jpg MUST remain untouched!
          expect(receiverExisting.readAsBytesSync(), [1, 2, 3, 4]);
          final imported = await MomentRepository(dstDb).getById('cap_m_1');
          expect(imported, isNotNull);
          expect(imported!.journeyId, isNull); // Unknown FK safely cleared!
          expect(imported.imagePath, isNot('images/c1.jpg')); // Fresh receiver-owned path!
        } finally {
          await dstDb.close();
          tmp.deleteSync(recursive: true);
        }
      },
    );
  });

  group('Audit P0/P1 Regression — Plaintext ZIP, Widget Lock, Civil Age, Atomic Write & Platform Config', () {
    test('Plaintext ZIP omits sealed/trashed rows & marks encrypted=false', () async {
      final tmp = Directory.systemTemp.createTempSync('jotlook_audit_zip_');
      final docs = Directory(p.join(tmp.path, 'docs'))..createSync();
      Directory(p.join(docs.path, 'images')).createSync(recursive: true);
      Directory(p.join(docs.path, 'thumbs')).createSync(recursive: true);
      File(p.join(docs.path, 'images', 'open.jpg')).writeAsBytesSync(_makeValidJpeg());
      File(p.join(docs.path, 'thumbs', 'open.jpg')).writeAsBytesSync(_makeValidJpeg());

      final db = await JotlookDatabase.open(
        customPath: p.join(tmp.path, 'zip.db'),
      );
      try {
        final repo = MomentRepository(db);
        final now = DateTime.now().toUtc().millisecondsSinceEpoch;
        await repo.insertMoment(
          Moment(
            id: 'open_1',
            createdAt: now,
            localDate: '2026-12-23',
            caption: 'Open note',
            imagePath: 'images/open.jpg',
            thumbPath: 'thumbs/open.jpg',
            updatedAt: now,
          ),
        );
        await repo.insertMoment(
          Moment(
            id: 'sealed_1',
            createdAt: now,
            localDate: '2026-12-23',
            caption: 'TOP SECRET CAPSULE',
            imagePath: 'images/open.jpg',
            thumbPath: 'thumbs/open.jpg',
            unlockAt: now + const Duration(days: 30).inMilliseconds,
            updatedAt: now,
          ),
        );
        await repo.insertMoment(
          Moment(
            id: 'trash_1',
            createdAt: now,
            localDate: '2026-12-23',
            caption: 'Deleted trash item',
            imagePath: 'images/open.jpg',
            thumbPath: 'thumbs/open.jpg',
            deletedAt: now,
            updatedAt: now,
          ),
        );

        final zip = await BackupService.instance.exportBackupZip(
          db,
          customDocsPath: docs.path,
          customOutputPath: p.join(tmp.path, 'plain.zip'),
          includeSealedMedia: false,
        );
        final preview = await BackupService.instance.inspectBackup(
          filePath: zip.path,
          db: db,
          customTempPath: tmp.path,
        );
        expect(preview.valid, isTrue);
        expect(preview.totalMoments, 1); // ONLY open_1!
        expect(preview.sealedCount, 0);
        expect(preview.manifest?.encrypted, isFalse);
      } finally {
        await db.close();
        tmp.deleteSync(recursive: true);
      }
    });

    test('Widget countdown hides when locked; civilAgeBetween never negative; ThemePack != Pro; atomic write', () async {
      final now = DateTime.utc(2026, 12, 23, 12, 0);
      final soonUnlock = now.add(const Duration(days: 2)).millisecondsSinceEpoch;
      final moments = [
        Moment(
          id: 'cap',
          createdAt: now.millisecondsSinceEpoch,
          localDate: '2026-12-23',
          caption: '',
          imagePath: 'images/a.jpg',
          thumbPath: 'thumbs/a.jpg',
          unlockAt: soonUnlock,
          updatedAt: now.millisecondsSinceEpoch,
        ),
      ];
      expect(
        WidgetSyncService.nearestUpcomingCapsuleDays(moments, now, isAppLocked: true),
        isNull,
      );
      expect(
        WidgetSyncService.nearestUpcomingCapsuleDays(moments, now, isAppLocked: false),
        2,
      );

      // Dec 31 -> Mar 1 must NEVER produce negative days!
      final age = JotlookSpace.civilAgeBetween(
        DateTime.utc(2024, 12, 31),
        DateTime.utc(2025, 3, 1),
      );
      expect(age, isNotNull);
      expect(age!.days, greaterThanOrEqualTo(0));

      // Theme pack must NOT unlock full Pro!
      var proFlag = false;
      final billing = LocalProPreviewService(
        readLocalPro: () async => proFlag,
        writeLocalPro: (v) async => proFlag = v,
        releaseModeOverride: false,
      );
      final outcome = await billing.purchaseWithOutcome(AppConfig.themePackId);
      expect(outcome, PurchaseOutcome.purchased);
      expect(proFlag, isFalse);

      // Atomic overwrite leaves zero .tmp/.bak leftovers
      final tmp = Directory.systemTemp.createTempSync('jotlook_atomic_');
      try {
        final target = p.join(tmp.path, 'photo.jpg');
        MediaStorageService.writeFileAtomicallySync(target, Uint8List.fromList([1, 2, 3]));
        MediaStorageService.writeFileAtomicallySync(target, Uint8List.fromList([4, 5, 6, 7]));
        expect(File(target).readAsBytesSync(), [4, 5, 6, 7]);
        expect(File('$target.tmp').existsSync(), isFalse);
        expect(File('$target.bak').existsSync(), isFalse);
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });

    test('Android & iOS compliance config guards (Manifest, pbxproj, Info.plist)', () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest.contains('READ_MEDIA_IMAGES'), isFalse);
      expect(manifest.contains('android:dataExtractionRules'), isTrue);
      expect(manifest.contains('android:fullBackupContent'), isTrue);
      expect(manifest.contains('android.hardware.camera.any'), isTrue);
      expect(
        File('android/app/src/main/res/xml/data_extraction_rules.xml').existsSync(),
        isTrue,
      );

      final pbx =
          File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
      expect(pbx.contains('JotlookAudioBridge.swift in Sources'), isTrue);
      expect(pbx.contains('PrivacyInfo.xcprivacy in Resources'), isTrue);

      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist.contains('LSSupportsOpeningDocumentsInPlace'), isTrue);
      expect(plist.contains('ITSAppUsesNonExemptEncryption'), isTrue);
    });
  });
}
