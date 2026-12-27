import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:jotlook/core/security/memory_access_policy.dart';
import 'package:jotlook/core/security/recap_scope_guard.dart';
import 'package:jotlook/core/utils/mp4_audio_sanitizer.dart';
import 'package:jotlook/data/db/jotlook_database.dart';
import 'package:jotlook/data/models/jotlook_space.dart';
import 'package:jotlook/data/models/moment.dart';
import 'package:jotlook/data/repositories/chain_fusion_repository.dart';
import 'package:jotlook/data/repositories/moment_repository.dart';
import 'package:jotlook/data/repositories/space_repository.dart';
import 'package:jotlook/features/settings/memory_protection_screen.dart';
import 'package:jotlook/services/backup_service.dart';
import 'package:jotlook/services/capture_persistence_service.dart';
import 'package:jotlook/services/jotlook_capsule_service.dart';
import 'package:jotlook/services/media_storage_service.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Uint8List _mp4Box(String type, Uint8List payload) {
  final len = 8 + payload.length;
  final out = Uint8List(len);
  final bd = ByteData.view(out.buffer);
  bd.setUint32(0, len, Endian.big);
  for (var i = 0; i < 4; i++) {
    out[4 + i] = type.codeUnitAt(i);
  }
  out.setRange(8, len, payload);
  return out;
}

Uint8List _concat(List<Uint8List> parts) {
  final bb = BytesBuilder(copy: false);
  for (final part in parts) {
    bb.add(part);
  }
  return bb.toBytes();
}

/// Builds a synthetic valid ISO-BMFF MP4 with `vide` + `soun` tracks & sample tables.
Uint8List buildSyntheticVoicedMp4({bool fragmented = false}) {
  final ftyp =
      _mp4Box('ftyp', Uint8List.fromList(utf8.encode('isom\x00\x00\x02\x00isommp41')));
  final videoPayload = Uint8List.fromList(utf8.encode('VIDEO_FRAME_KEEP_1234567890'));
  final audioPayload = Uint8List.fromList(utf8.encode('AUDIO_SECRET_DO_NOT_LEAK_99'));
  final mdat = _mp4Box('mdat', _concat([videoPayload, audioPayload]));

  final videoOffset = ftyp.length + 8;
  final audioOffset = videoOffset + videoPayload.length;

  Uint8List makeHdlr(String handlerType) {
    final b = Uint8List(24);
    for (var i = 0; i < 4; i++) {
      b[8 + i] = handlerType.codeUnitAt(i);
    }
    return _mp4Box('hdlr', b);
  }

  Uint8List makeStsc() {
    final b = Uint8List(20);
    final bd = ByteData.view(b.buffer);
    bd.setUint32(4, 1, Endian.big);
    bd.setUint32(8, 1, Endian.big);
    bd.setUint32(12, 1, Endian.big);
    bd.setUint32(16, 1, Endian.big);
    return _mp4Box('stsc', b);
  }

  Uint8List makeStsz(int sampleSize) {
    final b = Uint8List(12);
    final bd = ByteData.view(b.buffer);
    bd.setUint32(4, sampleSize, Endian.big);
    bd.setUint32(8, 1, Endian.big);
    return _mp4Box('stsz', b);
  }

  Uint8List makeStco(int offset) {
    final b = Uint8List(12);
    final bd = ByteData.view(b.buffer);
    bd.setUint32(4, 1, Endian.big);
    bd.setUint32(8, offset, Endian.big);
    return _mp4Box('stco', b);
  }

  Uint8List makeTrak(String handler, int offset, int sampleSize) {
    final stbl = _mp4Box(
      'stbl',
      _concat([makeStsc(), makeStsz(sampleSize), makeStco(offset)]),
    );
    final minf = _mp4Box('minf', stbl);
    final mdia = _mp4Box('mdia', _concat([makeHdlr(handler), minf]));
    return _mp4Box('trak', mdia);
  }

  final moovChildren = <Uint8List>[
    makeTrak('vide', videoOffset, videoPayload.length),
    makeTrak('soun', audioOffset, audioPayload.length),
    if (fragmented) _mp4Box('mvex', Uint8List(8)),
  ];
  final moov = _mp4Box('moov', _concat(moovChildren));
  return _concat([ftyp, mdat, moov]);
}

/// 4:3 image (400x300) with 4 distinct high-contrast colored corners:
/// TL=Red, TR=Green, BL=Blue, BR=Yellow.
Uint8List buildFourCorner4x3Jpeg({int width = 400, int height = 300}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(120, 120, 120));
  for (var y = 0; y < 30; y++) {
    for (var x = 0; x < 30; x++) {
      image.setPixelRgba(x, y, 240, 20, 20, 255); // TL Red
      image.setPixelRgba(width - 1 - x, y, 20, 230, 20, 255); // TR Green
      image.setPixelRgba(x, height - 1 - y, 20, 40, 240, 255); // BL Blue
      image.setPixelRgba(width - 1 - x, height - 1 - y, 240, 230, 20, 255); // BR Yellow
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('V4.0 Section A1 — Crash-Safe Capture, Pinned Space & Recovery', () {
    test('pins targetSpaceId across Space switch, commits before gallery sync, and clears pending_writes', () async {
      CapturePersistenceService.instance.resetForTest();
      final tmp = Directory.systemTemp.createTempSync('jotlook_a1_pin_');
      final db = await JotlookDatabase.open(customPath: p.join(tmp.path, 'a1.db'));
      try {
        final docsPath = p.join(tmp.path, 'docs');
        final spaceRepo = SpaceRepository(db);
        final momentRepo = MomentRepository(db);
        final now = DateTime.now().toUtc().millisecondsSinceEpoch;
        await spaceRepo.upsertSpace(
          JotlookSpace(
            id: 'sp_baby',
            kind: JotlookSpaceKind.baby,
            name: 'Baby',
            createdAt: now,
            updatedAt: now,
          ),
        );
        await spaceRepo.upsertSpace(
          JotlookSpace(
            id: 'sp_travel',
            kind: JotlookSpaceKind.travel,
            name: 'Travel',
            createdAt: now,
            updatedAt: now,
          ),
        );

        final src = File(p.join(tmp.path, 'cap1.jpg'))
          ..writeAsBytesSync(buildFourCorner4x3Jpeg());

        final timeline = <String>[];
        var gallerySyncSawCommittedRow = false;

        final rec = await CapturePersistenceService.instance.enqueueCapture(
          payload: CaptureJobPayload(
            momentId: 'mom_pinned_1',
            sourceTempPath: src.path,
            targetSpaceId: 'sp_baby',
            localDate: '2026-12-23',
            capturedAtUtcMs: now,
            blobSpecJson: '{}',
            saveCopyToGallery: true,
          ),
          momentRepo: momentRepo,
          customDocsPath: docsPath,
          syncToDeviceGallery: (committed, _) async {
            timeline.add('gallery_sync');
            final inDb = await momentRepo.getById(committed.id);
            gallerySyncSawCommittedRow = inDb != null;
            return 'content://media/external/images/media/999';
          },
          onCommitted: (committed, pinnedSpace) async {
            timeline.add('on_committed:$pinnedSpace');
          },
        );

        expect(rec.status, CaptureSaveStatus.saved);
        expect(gallerySyncSawCommittedRow, isTrue,
            reason: 'Gallery sync MUST occur strictly AFTER private SQLite commit!');
        expect(timeline, ['gallery_sync', 'on_committed:sp_baby']);

        final babyMoments = await momentRepo.getAll(spaceId: 'sp_baby');
        final travelMoments = await momentRepo.getAll(spaceId: 'sp_travel');
        expect(babyMoments.map((m) => m.id), contains('mom_pinned_1'));
        expect(travelMoments, isEmpty);
        expect(await momentRepo.getAllPendingWrites(), isEmpty);
        expect(src.existsSync(), isFalse, reason: 'Temp capture cleaned after commit');
      } finally {
        await db.close();
        tmp.deleteSync(recursive: true);
      }
    });

    test('process restart recovers pending_writes older than 10 minutes instead of deleting them', () async {
      CapturePersistenceService.instance.resetForTest();
      final tmp = Directory.systemTemp.createTempSync('jotlook_a1_recover_');
      final db = await JotlookDatabase.open(customPath: p.join(tmp.path, 'rec.db'));
      try {
        final docsPath = p.join(tmp.path, 'docs');
        final spaceRepo = SpaceRepository(db);
        final momentRepo = MomentRepository(db);
        final twoHoursAgo = DateTime.now()
            .toUtc()
            .subtract(const Duration(hours: 2))
            .millisecondsSinceEpoch;
        await spaceRepo.upsertSpace(
          JotlookSpace(
            id: 'sp_pet',
            kind: JotlookSpaceKind.pet,
            name: 'Pet',
            createdAt: twoHoursAgo,
            updatedAt: twoHoursAgo,
          ),
        );

        final strandedTemp = File(p.join(tmp.path, 'stranded_old_cap.jpg'))
          ..writeAsBytesSync(buildFourCorner4x3Jpeg());
        final payload = CaptureJobPayload(
          momentId: 'mom_stranded_1',
          sourceTempPath: strandedTemp.path,
          targetSpaceId: 'sp_pet',
          localDate: '2026-12-22',
          capturedAtUtcMs: twoHoursAgo,
          blobSpecJson: '{}',
        );
        await momentRepo.upsertPendingWrite(
          PendingWriteEntry(
            momentId: 'mom_stranded_1',
            stage: 'staged',
            tempPath: strandedTemp.path,
            payloadJson: jsonEncode(payload.toJson()),
            createdAt: twoHoursAgo,
            updatedAt: twoHoursAgo,
          ),
        );

        final summary = await CapturePersistenceService.instance.recoverPendingWrites(
          momentRepo: momentRepo,
          customDocsPath: docsPath,
        );
        expect(summary.recoveredCount, 1);
        final petList = await momentRepo.getAll(spaceId: 'sp_pet');
        expect(petList.map((m) => m.id), ['mom_stranded_1']);
        expect(petList.first.hasUncroppedOriginal, isTrue);
        expect(await momentRepo.getAllPendingWrites(), isEmpty);
      } finally {
        await db.close();
        tmp.deleteSync(recursive: true);
      }
    });

    test('corrupt capture surfaces explicit failed status and idempotent retry produces zero duplicates', () async {
      CapturePersistenceService.instance.resetForTest();
      final tmp = Directory.systemTemp.createTempSync('jotlook_a1_retry_');
      final db = await JotlookDatabase.open(customPath: p.join(tmp.path, 'retry.db'));
      try {
        final docsPath = p.join(tmp.path, 'docs');
        final momentRepo = MomentRepository(db);
        final now = DateTime.now().toUtc().millisecondsSinceEpoch;
        final badFile = File(p.join(tmp.path, 'bad.jpg'))
          ..writeAsBytesSync(Uint8List.fromList([0x00, 0x01, 0x02, 0x03]));

        final failRec = await CapturePersistenceService.instance.enqueueCapture(
          payload: CaptureJobPayload(
            momentId: 'mom_retry_1',
            sourceTempPath: badFile.path,
            targetSpaceId: JotlookSpace.defaultSpaceId,
            localDate: '2026-12-23',
            capturedAtUtcMs: now,
            blobSpecJson: '{}',
          ),
          momentRepo: momentRepo,
          customDocsPath: docsPath,
        );
        expect(failRec.status, CaptureSaveStatus.failed);
        expect(failRec.errorMessage, isNotEmpty);
        expect(await momentRepo.getById('mom_retry_1'), isNull);
        expect((await momentRepo.getAllPendingWrites()).length, 1);

        // Replace with valid image and retry TWICE -> must commit once with zero duplicate rows!
        badFile.writeAsBytesSync(buildFourCorner4x3Jpeg());
        final retry1 = await CapturePersistenceService.instance.retryFailed(
          momentId: 'mom_retry_1',
          momentRepo: momentRepo,
          customDocsPath: docsPath,
        );
        final retry2 = await CapturePersistenceService.instance.retryFailed(
          momentId: 'mom_retry_1',
          momentRepo: momentRepo,
          customDocsPath: docsPath,
        );
        expect(retry1?.status, CaptureSaveStatus.saved);
        expect(retry2?.status, CaptureSaveStatus.saved);
        final all = await momentRepo.getAll();
        expect(all.where((m) => m.id == 'mom_retry_1').length, 1);
      } finally {
        await db.close();
        tmp.deleteSync(recursive: true);
      }
    });
  });

  group('V4.0 Section A2 — Original Full-Frame Preservation & Migration', () {
    test('4:3 four-corner markers, landscape, mirrored selfie, EXIF orientation, corrupt reject, rotation & backup', () async {
      final tmp = Directory.systemTemp.createTempSync('jotlook_a2_orig_');
      try {
        final docsPath = p.join(tmp.path, 'docs');

        // 1. 4:3 with 4 colored corners
        final src4x3 = File(p.join(tmp.path, 'corner_4x3.jpg'))
          ..writeAsBytesSync(buildFourCorner4x3Jpeg(width: 400, height: 300));
        final res4x3 = await MediaStorageService.instance.processAndSaveSquarePhoto(
          sourcePath: src4x3.path,
          momentId: 'm4x3',
          customDocsPath: docsPath,
        );
        expect(res4x3.relativeOriginalPath, 'originals/m4x3.jpg');
        final orig4x3 = img.decodeImage(
          File(p.join(docsPath, 'originals', 'm4x3.jpg')).readAsBytesSync(),
        )!;
        final sq4x3 = img.decodeImage(
          File(p.join(docsPath, 'images', 'm4x3.jpg')).readAsBytesSync(),
        )!;
        expect(orig4x3.width, 400);
        expect(orig4x3.height, 300);
        expect(sq4x3.width, sq4x3.height);
        // Verify all 4 corner markers survived in original (TL Red, TR Green, BL Blue, BR Yellow)
        final tl = orig4x3.getPixel(5, 5);
        final tr = orig4x3.getPixel(394, 5);
        final bl = orig4x3.getPixel(5, 294);
        final br = orig4x3.getPixel(394, 294);
        expect(tl.r > 180 && tl.g < 80, isTrue, reason: 'Top-left Red corner lost');
        expect(tr.g > 180 && tr.r < 80, isTrue, reason: 'Top-right Green corner lost');
        expect(bl.b > 180 && bl.r < 80, isTrue, reason: 'Bottom-left Blue corner lost');
        expect(br.r > 180 && br.g > 180 && br.b < 80, isTrue, reason: 'Bottom-right Yellow corner lost');

        // 2. Mirrored front selfie (left Red flips to right side in full-frame original!)
        final resSelfie = await MediaStorageService.instance.processAndSaveSquarePhoto(
          sourcePath: src4x3.path,
          momentId: 'mselfie',
          mirrorHorizontal: true,
          customDocsPath: docsPath,
        );
        final origSelfie = img.decodeImage(
          File(p.join(docsPath, resSelfie.relativeOriginalPath!)).readAsBytesSync(),
        )!;
        expect(origSelfie.width, 400);
        expect(origSelfie.height, 300);
        expect(origSelfie.getPixel(394, 5).r > 180, isTrue,
            reason: 'Mirrored selfie must flip TL Red marker to TR in full-frame original');

        // 3. EXIF orientation 6 (90° CW) -> baked upright (300x400) uncropped
        final rawLandscape = img.Image(width: 400, height: 300);
        img.fill(rawLandscape, color: img.ColorRgb8(80, 120, 200));
        rawLandscape.exif.imageIfd.orientation = 6;
        final exifFile = File(p.join(tmp.path, 'exif6.jpg'))
          ..writeAsBytesSync(img.encodeJpg(rawLandscape, quality: 92));
        final resExif = await MediaStorageService.instance.processAndSaveSquarePhoto(
          sourcePath: exifFile.path,
          momentId: 'mexif',
          customDocsPath: docsPath,
        );
        final origExif = img.decodeImage(
          File(p.join(docsPath, resExif.relativeOriginalPath!)).readAsBytesSync(),
        )!;
        expect(origExif.width, 300);
        expect(origExif.height, 400);

        // 4. Rotation updates original + square preview + thumb in lockstep
        await MediaStorageService.instance.rotateSavedSquarePhoto(
          relativeImagePath: res4x3.relativeImagePath,
          relativeThumbPath: res4x3.relativeThumbPath,
          relativeOriginalPath: res4x3.relativeOriginalPath,
          quarterTurns: 1,
          customDocsPath: docsPath,
        );
        final rotOrig = img.decodeImage(
          File(p.join(docsPath, 'originals', 'm4x3.jpg')).readAsBytesSync(),
        )!;
        expect(rotOrig.width, 300);
        expect(rotOrig.height, 400);

        // 5. Corrupt file throws cleanly and writes ZERO output files
        final corrupt = File(p.join(tmp.path, 'corrupt.jpg'))
          ..writeAsBytesSync(utf8.encode('NOT_AN_IMAGE'));
        await expectLater(
          MediaStorageService.instance.processAndSaveSquarePhoto(
            sourcePath: corrupt.path,
            momentId: 'mcorrupt',
            customDocsPath: docsPath,
          ),
          throwsA(isA<FormatException>()),
        );
        expect(File(p.join(docsPath, 'originals', 'mcorrupt.jpg')).existsSync(), isFalse);
        expect(File(p.join(docsPath, 'images', 'mcorrupt.jpg')).existsSync(), isFalse);

        // 6. Legacy v7 -> v8 migration: legacy square-only row MUST NOT claim original
        final dbPath = p.join(tmp.path, 'mig.db');
        final db = await JotlookDatabase.open(customPath: dbPath);
        try {
          final repo = MomentRepository(db);
          final now = DateTime.now().toUtc().millisecondsSinceEpoch;
          await repo.insertMoment(
            Moment(
              id: 'legacy_sq',
              createdAt: now,
              localDate: '2025-05-01',
              caption: 'Old square photo',
              imagePath: 'images/m4x3.jpg',
              thumbPath: 'thumbs/m4x3.jpg',
              updatedAt: now,
            ),
          );
          await repo.insertMoment(
            Moment(
              id: 'new_full',
              createdAt: now + 1,
              localDate: '2026-12-23',
              caption: 'New full-frame photo',
              imagePath: 'images/m4x3.jpg',
              thumbPath: 'thumbs/m4x3.jpg',
              originalImagePath: 'originals/m4x3.jpg',
              updatedAt: now + 1,
            ),
          );
          final legacyLoaded = await repo.getById('legacy_sq');
          final newLoaded = await repo.getById('new_full');
          expect(legacyLoaded!.hasUncroppedOriginal, isFalse);
          expect(newLoaded!.hasUncroppedOriginal, isTrue);

          // Backup & restore preserves originals/ cleanly!
          final zip = await BackupService.instance.exportBackupZip(
            db,
            customDocsPath: docsPath,
            customOutputPath: p.join(tmp.path, 'bak_orig.zip'),
          );
          final restoreDocs = p.join(tmp.path, 'restored_docs');
          final restoreDb = await JotlookDatabase.open(
            customPath: p.join(tmp.path, 'restored.db'),
          );
          try {
            final imp = await BackupService.instance.importBackupZip(
              zipFilePath: zip.path,
              db: restoreDb,
              mode: BackupImportMode.replace,
              customDocsPath: restoreDocs,
              customTempPath: tmp.path,
            );
            expect(imp.success, isTrue);
            expect(
              File(p.join(restoreDocs, 'originals', 'm4x3.jpg')).existsSync(),
              isTrue,
            );
          } finally {
            await restoreDb.close();
          }
        } finally {
          await db.close();
        }
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });
  });

  group('V4.0 Section A3 — Capsule MP4 Audio Privacy & Missing Media Integrity', () {
    test('includeAudio=false strips separate audio + MP4 soun track + payload without mutating source, and received file imports cleanly', () async {
      final tmp = Directory.systemTemp.createTempSync('jotlook_a3_full_');
      try {
        final docsDir = Directory(p.join(tmp.path, 'docs'))..createSync(recursive: true);
        for (final sub in ['images', 'thumbs', 'videos', 'audio']) {
          Directory(p.join(docsDir.path, sub)).createSync(recursive: true);
        }

        final jpg = buildFourCorner4x3Jpeg();
        File(p.join(docsDir.path, 'images', 'm1.jpg')).writeAsBytesSync(jpg);
        File(p.join(docsDir.path, 'thumbs', 'm1.jpg')).writeAsBytesSync(jpg);
        File(p.join(docsDir.path, 'audio', 'm1.m4a')).writeAsBytesSync(utf8.encode('FAKE_M4A'));
        final voicedMp4 = buildSyntheticVoicedMp4();
        final srcMp4File = File(p.join(docsDir.path, 'videos', 'm1.mp4'))
          ..writeAsBytesSync(voicedMp4);

        final now = DateTime.now().toUtc().millisecondsSinceEpoch;
        final moment = Moment(
          id: 'm1',
          createdAt: now,
          localDate: '2026-12-23',
          caption: 'Morning coffee',
          imagePath: 'images/m1.jpg',
          thumbPath: 'thumbs/m1.jpg',
          audioPath: 'audio/m1.m4a',
          videoPath: 'videos/m1.mp4',
          lat: 10.77,
          lng: 106.70,
          locationLabel: 'Saigon',
          updatedAt: now,
        );

        final outPath = p.join(tmp.path, 'silent.jotlook');
        await JotlookCapsuleService.instance.exportCapsule(
          title: 'SilentTest',
          selectedMoments: [moment],
          accessContext: MemoryAccessContext(isAppLocked: false),
          redaction: const ShareRedactionOptions(
            includeAudio: false,
            includeLocation: false,
            includeCaption: true,
          ),
          customDocsPath: docsDir.path,
          customOutputPath: outPath,
          customTempPath: tmp.path,
        );

        // Source file on disk MUST remain completely untouched!
        expect(srcMp4File.readAsBytesSync(), equals(voicedMp4));

        // Open received capsule on a fresh receiver DB & verify every property!
        final recvDocs = p.join(tmp.path, 'recv_docs');
        final recvDb = await JotlookDatabase.open(customPath: p.join(tmp.path, 'recv.db'));
        try {
          final imp = await JotlookCapsuleService.instance.importCapsule(
            filePath: outPath,
            db: recvDb,
            customDocsPath: recvDocs,
          );
          expect(imp.success, isTrue);
          expect(imp.importedCount, 1);

          final recvMoment = await MomentRepository(recvDb).getById('m1');
          expect(recvMoment, isNotNull);
          expect(recvMoment!.caption, 'Morning coffee');
          expect(recvMoment.lat, isNull);
          expect(recvMoment.lng, isNull);
          expect(recvMoment.locationLabel, isNull);
          expect(recvMoment.hasAudio, isFalse);
          expect(recvMoment.hasVideo, isTrue);

          final recvThumb = File(p.joinAll([recvDocs, ...recvMoment.thumbPath.split('/')]));
          expect(recvThumb.existsSync(), isTrue);
          expect(img.decodeImage(recvThumb.readAsBytesSync()), isNotNull);

          final recvMp4Bytes = File(
            p.joinAll([recvDocs, ...recvMoment.videoPath!.split('/')]),
          ).readAsBytesSync();
          final inspect = Mp4AudioSanitizer.inspectMp4Bytes(recvMp4Bytes);
          expect(inspect.isValidMp4, isTrue);
          expect(inspect.hasVideoTrack, isTrue);
          expect(inspect.hasAudioTrack, isFalse);
          expect(latin1.decode(recvMp4Bytes).contains('AUDIO_SECRET'), isFalse);
          expect(latin1.decode(recvMp4Bytes).contains('VIDEO_FRAME_KEEP'), isTrue);
        } finally {
          await recvDb.close();
        }
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });

    test('unstrippable fragmented MP4 blocks by default and falls back to static photo when user approves', () async {
      final tmp = Directory.systemTemp.createTempSync('jotlook_a3_frag_');
      try {
        final docsDir = Directory(p.join(tmp.path, 'docs'))..createSync(recursive: true);
        for (final sub in ['images', 'thumbs', 'videos']) {
          Directory(p.join(docsDir.path, sub)).createSync(recursive: true);
        }
        final jpg = buildFourCorner4x3Jpeg();
        File(p.join(docsDir.path, 'images', 'f1.jpg')).writeAsBytesSync(jpg);
        File(p.join(docsDir.path, 'thumbs', 'f1.jpg')).writeAsBytesSync(jpg);
        File(p.join(docsDir.path, 'videos', 'f1.mp4'))
            .writeAsBytesSync(buildSyntheticVoicedMp4(fragmented: true));

        final now = DateTime.now().toUtc().millisecondsSinceEpoch;
        final moment = Moment(
          id: 'f1',
          createdAt: now,
          localDate: '2026-12-23',
          caption: 'Fragmented clip',
          imagePath: 'images/f1.jpg',
          thumbPath: 'thumbs/f1.jpg',
          videoPath: 'videos/f1.mp4',
          updatedAt: now,
        );

        await expectLater(
          JotlookCapsuleService.instance.exportCapsule(
            title: 'FragBlock',
            selectedMoments: [moment],
            accessContext: MemoryAccessContext(isAppLocked: false),
            redaction: const ShareRedactionOptions(includeAudio: false),
            customDocsPath: docsDir.path,
            customOutputPath: p.join(tmp.path, 'frag_block.jotlook'),
            customTempPath: tmp.path,
          ),
          throwsA(isA<CapsuleUnsupportedVideoAudioException>()),
        );

        final staticOut = await JotlookCapsuleService.instance.exportCapsule(
          title: 'FragStatic',
          selectedMoments: [moment],
          accessContext: MemoryAccessContext(isAppLocked: false),
          redaction: const ShareRedactionOptions(includeAudio: false),
          unsupportedVideoPolicy:
              CapsuleUnsupportedVideoPolicy.fallbackToStaticImage,
          customDocsPath: docsDir.path,
          customOutputPath: p.join(tmp.path, 'frag_static.jotlook'),
          customTempPath: tmp.path,
        );
        final arc = ZipDecoder().decodeBytes(staticOut.readAsBytesSync());
        expect(arc.files.any((f) => f.name.endsWith('.mp4')), isFalse);
        expect(arc.files.any((f) => f.name == 'images/f1.jpg'), isTrue);
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });

    test('missing required media file throws CapsuleMissingMediaException', () async {
      final tmp = Directory.systemTemp.createTempSync('jotlook_a3_missing_');
      try {
        final docsDir = Directory(p.join(tmp.path, 'docs'))..createSync(recursive: true);
        final now = DateTime.now().toUtc().millisecondsSinceEpoch;
        final moment = Moment(
          id: 'missing',
          createdAt: now,
          localDate: '2026-12-23',
          caption: 'Missing',
          imagePath: 'images/missing.jpg',
          thumbPath: 'thumbs/missing.jpg',
          updatedAt: now,
        );
        await expectLater(
          JotlookCapsuleService.instance.exportCapsule(
            title: 'Missing',
            selectedMoments: [moment],
            accessContext: MemoryAccessContext(isAppLocked: false),
            customDocsPath: docsDir.path,
            customOutputPath: p.join(tmp.path, 'missing.jotlook'),
            customTempPath: tmp.path,
          ),
          throwsA(isA<CapsuleMissingMediaException>()),
        );
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });
  });

  group('V4.0 Section A4 — Recap Selected-ID Scope & Mid-Render Policy Gate', () {
    test('preserves selected IDs and blocks moments sealed/locked mid-render', () async {
      final tmp = Directory.systemTemp.createTempSync('jotlook_a4_recap_');
      final db = await JotlookDatabase.open(customPath: p.join(tmp.path, 'a4.db'));
      try {
        final repo = MomentRepository(db);
        final now = DateTime.now().toUtc().millisecondsSinceEpoch;
        final m1 = Moment(
          id: 'r1',
          createdAt: now,
          localDate: '2026-12-01',
          caption: 'Selected 1',
          imagePath: 'images/r1.jpg',
          thumbPath: 'thumbs/r1.jpg',
          updatedAt: now,
        );
        final m2 = Moment(
          id: 'r2',
          createdAt: now + 1000,
          localDate: '2026-12-02',
          caption: 'Selected 2',
          imagePath: 'images/r2.jpg',
          thumbPath: 'thumbs/r2.jpg',
          updatedAt: now + 1000,
        );
        final m3 = Moment(
          id: 'r3',
          createdAt: now + 2000,
          localDate: '2026-12-03',
          caption: 'Unselected 3',
          imagePath: 'images/r3.jpg',
          thumbPath: 'thumbs/r3.jpg',
          updatedAt: now + 2000,
        );
        await repo.insertMoment(m1);
        await repo.insertMoment(m2);
        await repo.insertMoment(m3);

        final scoped = RecapScopeGuard.resolveScopedMoments(
          sourceMoments: [m1, m2, m3],
          selectedMomentIds: const ['r1', 'r2'],
          accessContext: MemoryAccessContext(isAppLocked: false),
        );
        expect(scoped.map((m) => m.id), ['r1', 'r2']);

        // User seals r2 mid-render -> pre-share revalidation MUST catch & block r2!
        final futureUnlock = now + const Duration(days: 30).inMilliseconds;
        await repo.updateMoment(m2.copyWith(unlockAt: futureUnlock));

        final reval = await RecapScopeGuard.revalidateFreshFromRepo(
          momentIds: const ['r1', 'r2'],
          repo: repo,
          accessContext: MemoryAccessContext(isAppLocked: false),
        );
        expect(reval.allowedMoments.map((m) => m.id), ['r1']);
        expect(reval.blockedMomentIds, ['r2']);
      } finally {
        await db.close();
        tmp.deleteSync(recursive: true);
      }
    });
  });

  group('V4.0 Section A5 — Honest Backup Status, Scope & Corrupt Re-Read', () {
    test('separates Created vs Transferred vs VerifiedReadable and detects missing base / corrupt re-read', () async {
      final tmp = Directory.systemTemp.createTempSync('jotlook_a5_bak_');
      final db = await JotlookDatabase.open(customPath: p.join(tmp.path, 'a5.db'));
      try {
        final now = DateTime.now().toUtc().millisecondsSinceEpoch;
        final m1 = Moment(
          id: 'b1',
          createdAt: now - 5000,
          localDate: '2026-12-20',
          caption: 'Vault item',
          imagePath: 'images/b1.jpg',
          thumbPath: 'thumbs/b1.jpg',
          updatedAt: now - 5000,
        );

        // 1. Share cancelled -> createdOnly (NOT protected!)
        final createdRec = BackupHistoryRecord(
          id: 'bak_1',
          kind: 'full',
          fileName: 'bak_1.jlbak',
          momentCount: 1,
          checksumSha256: 'abc',
          encrypted: true,
          verified: false,
          locationHint: 'share_cancelled',
          createdAt: now,
        );
        expect(createdRec.stage, BackupVerificationStage.created);
        expect(
          MemoryProtectionEvaluator.evaluate(
            allVaultMoments: [m1],
            history: [createdRec],
          ),
          MemoryProtectionStatus.createdOnly,
        );

        // 2. OS Share Sheet returned success -> transferredUnverified (STILL NOT protected!)
        final transferredRec = BackupHistoryRecord(
          id: 'bak_2',
          kind: 'full',
          fileName: 'bak_2.jlbak',
          momentCount: 1,
          checksumSha256: 'def',
          encrypted: true,
          verified: false,
          locationHint: 'exported_via_share',
          createdAt: now,
        );
        expect(transferredRec.stage, BackupVerificationStage.transferred);
        expect(
          MemoryProtectionEvaluator.evaluate(
            allVaultMoments: [m1],
            history: [transferredRec],
          ),
          MemoryProtectionStatus.transferredUnverified,
        );

        // 3. Explicit external re-read verification -> verifiedProtected!
        final verifiedRec = BackupHistoryRecord(
          id: 'bak_2',
          kind: 'full',
          fileName: 'bak_2.jlbak',
          momentCount: 1,
          checksumSha256: 'def',
          encrypted: true,
          verified: true,
          locationHint: 'verified_re_read',
          createdAt: now,
        );
        expect(verifiedRec.stage, BackupVerificationStage.verifiedReadable);
        expect(
          MemoryProtectionEvaluator.evaluate(
            allVaultMoments: [m1],
            history: [verifiedRec],
          ),
          MemoryProtectionStatus.verifiedProtected,
        );

        // 4. Corrupt archive re-read fails inspectBackup cleanly
        final corruptPath = p.join(tmp.path, 'corrupt.jlbak');
        File(corruptPath).writeAsBytesSync(utf8.encode('JLBAK002_TAMPERED_BYTES_000000000000000000000000000000000000'));
        final inspectCorrupt = await BackupService.instance.inspectBackup(
          filePath: corruptPath,
          db: db,
          password: 'password123',
          customTempPath: tmp.path,
        );
        expect(inspectCorrupt.valid, isFalse);

        // 5. Incremental restore with missing base backup fails safely
        final docsPath = p.join(tmp.path, 'docs');
        Directory(p.join(docsPath, 'images')).createSync(recursive: true);
        Directory(p.join(docsPath, 'thumbs')).createSync(recursive: true);
        final jpg = buildFourCorner4x3Jpeg();
        File(p.join(docsPath, 'images', 'b1.jpg')).writeAsBytesSync(jpg);
        File(p.join(docsPath, 'thumbs', 'b1.jpg')).writeAsBytesSync(jpg);
        await MomentRepository(db).insertMoment(m1);

        final incFile = await BackupService.instance.exportIncrementalBackup(
          db,
          baseBackupId: 'missing_base_id',
          sinceUtcMs: 0,
          backupId: 'inc_1',
          password: 'password123',
          customDocsPath: docsPath,
          customOutputPath: p.join(tmp.path, 'inc_orphan.jlbak'),
          customTempPath: tmp.path,
        );
        final chainRes = await BackupService.instance.restoreBackupChain(
          orderedArchivePaths: [incFile.path],
          db: db,
          password: 'password123',
          customDocsPath: docsPath,
          customTempPath: tmp.path,
        );
        expect(chainRes.success, isFalse);
      } finally {
        await db.close();
        tmp.deleteSync(recursive: true);
      }
    });
  });
}
