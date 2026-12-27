import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:jotlook/core/utils/daily_prompts.dart';
import 'package:jotlook/core/utils/jotlook_jpeg_metadata.dart';
import 'package:jotlook/data/db/jotlook_database.dart';
import 'package:jotlook/data/models/moment.dart';
import 'package:jotlook/data/repositories/moment_repository.dart';
import 'package:jotlook/services/device_gallery_sync_service.dart';
import 'package:jotlook/services/media_storage_service.dart';
import 'package:jotlook/services/notification_service.dart';
import 'package:jotlook/services/widget_sync_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Sensory Time Capsule & Year-in-Real-Color features', () {
    test('extractDominantColor detects real warm sunset, ocean blue, and neutral tones', () {
      final sunset = img.Image(width: 48, height: 48);
      img.fill(sunset, color: img.ColorRgb8(215, 118, 66));
      final sunsetArgb = MediaStorageService.extractDominantColor(sunset);
      final sr = (sunsetArgb >> 16) & 0xFF;
      final sg = (sunsetArgb >> 8) & 0xFF;
      final sb = sunsetArgb & 0xFF;
      expect(sr, greaterThan(180));
      expect(sr, greaterThan(sg));
      expect(sg, greaterThan(sb));

      final ocean = img.Image(width: 48, height: 48);
      img.fill(ocean, color: img.ColorRgb8(52, 132, 198));
      final oceanArgb = MediaStorageService.extractDominantColor(ocean);
      final or = (oceanArgb >> 16) & 0xFF;
      final ob = oceanArgb & 0xFF;
      expect(ob, greaterThan(170));
      expect(ob, greaterThan(or));

      final mono = img.Image(width: 48, height: 48);
      img.fill(mono, color: img.ColorRgb8(128, 128, 128));
      final monoArgb = MediaStorageService.extractDominantColor(mono);
      expect(monoArgb & 0xFF000000, 0xFF000000);
    });

    test('DailyWhisperPrompts returns deterministic bilingual prompts and rotates cleanly', () {
      final d = DateTime(2026, 12, 22);
      final vi0 = DailyWhisperPrompts.forDate(d, isVi: true);
      final vi0Again = DailyWhisperPrompts.forDate(d, isVi: true);
      final viNext = DailyWhisperPrompts.forDate(d, isVi: true, shuffleOffset: 1);
      final en0 = DailyWhisperPrompts.forDate(d, isVi: false);

      expect(vi0, isNotEmpty);
      expect(vi0, vi0Again);
      expect(viNext, isNot(vi0));
      expect(en0, isNotEmpty);
      expect(en0, isNot(vi0));
    });

    test('SQLite v4 & JotlookEmbeddedMeta persist audioPath, unlockAt, and dominantColor', () async {
      final db = await JotlookDatabase.open(customPath: inMemoryDatabasePath);
      final repo = MomentRepository(db);
      final futureUnlock = DateTime.now()
          .toUtc()
          .add(const Duration(days: 30))
          .millisecondsSinceEpoch;
      final pastUnlock = DateTime.now()
          .toUtc()
          .subtract(const Duration(hours: 2))
          .millisecondsSinceEpoch;

      final sealed = Moment(
        id: 'capsule-1',
        createdAt: 1766251200000,
        localDate: '2026-12-22',
        caption: 'Gửi bản thân 1 tháng sau',
        imagePath: 'images/capsule-1.jpg',
        thumbPath: 'thumbs/capsule-1.jpg',
        audioPath: 'audio/capsule-1.m4a',
        unlockAt: futureUnlock,
        dominantColor: 0xFFD77642,
        updatedAt: 1766251200000,
      );
      final ready = sealed.copyWith(id: 'capsule-2', unlockAt: pastUnlock);

      await repo.insertMoment(sealed);
      await repo.insertMoment(ready);

      final loaded = await repo.getAll();
      final m1 = loaded.firstWhere((m) => m.id == 'capsule-1');
      final m2 = loaded.firstWhere((m) => m.id == 'capsule-2');

      expect(m1.hasAudio, isTrue);
      expect(m1.audioPath, 'audio/capsule-1.m4a');
      expect(m1.isTimeLocked, isTrue);
      expect(m1.isReadyToUnseal, isFalse);
      expect(m1.dominantColor, 0xFFD77642);

      expect(m2.isTimeLocked, isFalse);
      expect(m2.isReadyToUnseal, isTrue);

      // Verify JPEG metadata preserves unlockAt & dominantColor losslessly
      final minimalJpeg = Uint8List.fromList([
        0xFF, 0xD8,
        0xFF, 0xE0, 0x00, 0x06, 0x4A, 0x46, 0x49, 0x46,
        0xFF, 0xDA, 0x00, 0x04, 0x01, 0x02,
        0xAA, 0xBB,
        0xFF, 0xD9,
      ]);
      final embedded = JotlookJpegMetadataCodec.embedMetadata(
        minimalJpeg,
        JotlookEmbeddedMeta.fromMoment(m1),
      );
      final extracted = JotlookJpegMetadataCodec.extractMetadata(embedded);
      expect(extracted?.unlockAt, futureUnlock);
      expect(extracted?.dominantColor, 0xFFD77642);

      await db.close();
    });

    test('WidgetSyncService.extractLast7DayColors excludes sealed capsules and preserves real colors', () {
      final today = DateTime(2026, 12, 22);
      final futureUnlock = DateTime.now()
          .toUtc()
          .add(const Duration(days: 60))
          .millisecondsSinceEpoch;
      final moments = [
        const Moment(
          id: 'd-today',
          createdAt: 1766337600000,
          localDate: '2026-12-22',
          caption: '',
          imagePath: 'images/a.jpg',
          thumbPath: 'thumbs/a.jpg',
          dominantColor: 0xFFE07A5F,
          updatedAt: 1766337600000,
        ),
        Moment(
          id: 'd-locked-yesterday',
          createdAt: 1766251200000,
          localDate: '2026-12-21',
          caption: 'Secret',
          imagePath: 'images/b.jpg',
          thumbPath: 'thumbs/b.jpg',
          unlockAt: futureUnlock,
          dominantColor: 0xFF3D5A80,
          updatedAt: 1766251200000,
        ),
        const Moment(
          id: 'd-3days-ago',
          createdAt: 1766078400000,
          localDate: '2026-12-19',
          caption: '',
          imagePath: 'images/c.jpg',
          thumbPath: 'thumbs/c.jpg',
          dominantColor: 0xFF81B29A,
          updatedAt: 1766078400000,
        ),
      ];

      final strip = WidgetSyncService.extractLast7DayColors(moments, today);
      expect(strip.length, 7);
      expect(strip[6], 0xFFE07A5F); // 2026-12-22 (today)
      expect(strip[5], isNull); // 2026-12-21 was Time-Locked -> never leaks!
      expect(strip[3], 0xFF81B29A); // 2026-12-19
      expect(strip[0], isNull);

      final soonCapsule = moments.first.copyWith(
        id: 'soon-3d',
        unlockAt: today
            .add(const Duration(days: 3))
            .toUtc()
            .millisecondsSinceEpoch,
      );
      final farCapsule = moments.first.copyWith(
        id: 'far-30d',
        unlockAt: today
            .add(const Duration(days: 30))
            .toUtc()
            .millisecondsSinceEpoch,
      );
      final readyCapsule = moments.first.copyWith(
        id: 'ready-now',
        unlockAt: today
            .subtract(const Duration(hours: 2))
            .toUtc()
            .millisecondsSinceEpoch,
      );
      expect(
        WidgetSyncService.nearestUpcomingCapsuleDays([farCapsule], today),
        isNull,
      );
      expect(
        WidgetSyncService.nearestUpcomingCapsuleDays(
          [farCapsule, soonCapsule],
          today,
        ),
        3,
      );
      expect(
        WidgetSyncService.nearestUpcomingCapsuleDays(
          [soonCapsule, readyCapsule],
          today,
        ),
        0,
      );
    });

    test('Time Capsule notification payloads and gallery privacy guard behave strictly', () {
      final payload = NotificationService.capsulePayloadForDate('2026-12-22');
      expect(payload, 'capsule:2026-12-22');
      expect(NotificationService.parseCapsuleDatePayload(payload), '2026-12-22');
      expect(NotificationService.parseCapsuleDatePayload('other:2026-12-22'), isNull);
      expect(NotificationService.parseCapsuleDatePayload('capsule:invalid'), isNull);
      expect(NotificationService.parseCapsuleDatePayload(null), isNull);

      final futureUnlock = DateTime.now()
          .toUtc()
          .add(const Duration(days: 90))
          .millisecondsSinceEpoch;
      final pastUnlock = DateTime.now()
          .toUtc()
          .subtract(const Duration(hours: 1))
          .millisecondsSinceEpoch;
      final sealed = Moment(
        id: 'priv-1',
        createdAt: 1766337600000,
        localDate: '2026-12-22',
        caption: '',
        imagePath: 'images/priv-1.jpg',
        thumbPath: 'thumbs/priv-1.jpg',
        unlockAt: futureUnlock,
        updatedAt: 1766337600000,
      );
      final readyButUnopened = sealed.copyWith(
        id: 'priv-ready',
        unlockAt: pastUnlock,
      );
      final open = sealed.copyWith(clearUnlockAt: true);

      expect(sealed.isSealed, isTrue);
      expect(readyButUnopened.isReadyToUnseal, isTrue);
      expect(readyButUnopened.isSealed, isTrue);
      expect(open.isSealed, isFalse);

      expect(
        DeviceGallerySyncService.shouldExposeToDeviceGallery(
          moment: sealed,
          saveToDeviceGallery: true,
        ),
        isFalse,
      );
      // Even after unlock date passes, keep it sealed from public gallery until user unseals!
      expect(
        DeviceGallerySyncService.shouldExposeToDeviceGallery(
          moment: readyButUnopened,
          saveToDeviceGallery: true,
        ),
        isFalse,
      );
      expect(
        DeviceGallerySyncService.shouldExposeToDeviceGallery(
          moment: open,
          saveToDeviceGallery: true,
        ),
        isTrue,
      );
      expect(
        DeviceGallerySyncService.shouldExposeToDeviceGallery(
          moment: open,
          saveToDeviceGallery: false,
        ),
        isFalse,
      );
    });

    test('SQLite v5 persists 3s Live Clip videoPath and Moment.hasVideo/clearVideo cleanly', () async {
      final db = await JotlookDatabase.open(customPath: inMemoryDatabasePath);
      final repo = MomentRepository(db);

      const liveMoment = Moment(
        id: 'live-clip-1',
        createdAt: 1766337600000,
        localDate: '2026-12-22',
        caption: 'Chiều mưa Sài Gòn',
        imagePath: 'images/live-clip-1.jpg',
        thumbPath: 'thumbs/live-clip-1.jpg',
        videoPath: 'videos/live-clip-1.mp4',
        dominantColor: 0xFF4A6FA5,
        updatedAt: 1766337600000,
      );

      expect(liveMoment.hasVideo, isTrue);
      expect(liveMoment.videoPath, 'videos/live-clip-1.mp4');

      await repo.insertMoment(liveMoment);
      final loaded = await repo.getAll();
      final fetched = loaded.firstWhere((m) => m.id == 'live-clip-1');
      expect(fetched.hasVideo, isTrue);
      expect(fetched.videoPath, 'videos/live-clip-1.mp4');

      final cleared = fetched.copyWith(clearVideo: true);
      expect(cleared.hasVideo, isFalse);
      expect(cleared.videoPath, isNull);

      await repo.updateMoment(cleared);
      final reloaded = (await repo.getAll()).firstWhere((m) => m.id == 'live-clip-1');
      expect(reloaded.hasVideo, isFalse);
      expect(reloaded.videoPath, isNull);

      await db.close();
    });
  });
}
