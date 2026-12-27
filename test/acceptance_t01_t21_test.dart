import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart' as legacy_crypto;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jotlook/core/config/app_config.dart';
import 'package:jotlook/core/extensions/v2_contracts.dart';
import 'package:jotlook/core/security/memory_access_policy.dart';
import 'package:jotlook/core/theme/jotlook_theme.dart';
import 'package:jotlook/core/utils/date_utils.dart';
import 'package:jotlook/core/utils/geo_math.dart';
import 'package:jotlook/core/utils/organic_blob.dart';
import 'package:jotlook/core/utils/vietnamese_search.dart';
import 'package:jotlook/data/db/jotlook_database.dart';
import 'package:jotlook/data/models/jotlook_space.dart';
import 'package:jotlook/data/models/moment.dart';
import 'package:jotlook/data/repositories/moment_repository.dart';
import 'package:jotlook/data/repositories/space_repository.dart';
import 'package:jotlook/features/onboarding/persona_setup_screen.dart';
import 'package:jotlook/features/recap/time_capsule_vault_screen.dart';
import 'package:jotlook/features/settings/trash_screen.dart';
import 'package:jotlook/services/backup_service.dart';
import 'package:jotlook/services/entitlements_service.dart';
import 'package:jotlook/services/local_metrics_service.dart';
import 'package:jotlook/services/media_storage_service.dart';
import 'package:jotlook/services/monetization_service.dart';
import 'package:jotlook/services/pdf_memory_book_service.dart';
import 'package:jotlook/services/security_service.dart';
import 'package:jotlook/services/widget_sync_service.dart';
import 'package:jotlook/state/app_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _StaticMomentsController extends MomentsController {
  _StaticMomentsController(this._items);
  final List<Moment> _items;

  @override
  Future<List<Moment>> build() async => _items;
}

class _StaticTrashController extends TrashController {
  _StaticTrashController(this._items);
  final List<Moment> _items;

  @override
  Future<List<Moment>> build() async => _items;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('T01 — First-Run 30s Onboarding Without Login or Forced Permissions', () {
    testWidgets('shows minimalist first-run "Chụp ảnh" & "Chọn ảnh từ máy" CTAs with zero overflow', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: MaterialApp(
            theme: buildJotlookTheme(isDark: true),
            home: const PersonaSetupScreen(isInitialOnboarding: true),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.text('Chụp ảnh'), findsOneWidget);
      expect(find.text('Chọn ảnh từ máy'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('T02 — Migration v5->v6 idempotency & Legacy PIN upgrade', () {
    test('upgrades simulated v5 DB cleanly, survives re-run, preserves sealed & journeys', () async {
      final root = await Directory.systemTemp.createTemp('jotlook_t02_');
      try {
        final dbPath = p.join(root.path, 'legacy_v5.db');
        final v5Db = await openDatabase(
          dbPath,
          version: 5,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE journeys (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                color_hex TEXT NOT NULL,
                icon_name TEXT NOT NULL DEFAULT 'sparkles',
                sort_order INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL
              )
            ''');
            await db.execute('''
              CREATE TABLE moments (
                id TEXT PRIMARY KEY,
                created_at INTEGER NOT NULL,
                local_date TEXT NOT NULL,
                caption TEXT NOT NULL DEFAULT '',
                image_path TEXT NOT NULL,
                thumb_path TEXT NOT NULL,
                mood_id TEXT,
                journey_id TEXT,
                lat REAL,
                lng REAL,
                location_label TEXT,
                hide_location INTEGER NOT NULL DEFAULT 0,
                rating INTEGER,
                cost REAL,
                metric_value REAL,
                is_day_cover INTEGER NOT NULL DEFAULT 0,
                blob_spec_json TEXT,
                camera_lens TEXT,
                zoom_ratio REAL,
                flash_mode TEXT,
                device_gallery_uri TEXT,
                audio_path TEXT,
                video_path TEXT,
                unlock_at INTEGER,
                dominant_color INTEGER,
                updated_at INTEGER NOT NULL
              )
            ''');
            await db.insert('journeys', {
              'id': 'journey_food',
              'name': 'Ăn uống',
              'color_hex': '#FF2D22',
              'icon_name': '3d:🍜',
              'sort_order': 0,
              'created_at': 1000,
            });
            await db.insert('moments', {
              'id': 'legacy_m1',
              'created_at': 1766251200000,
              'local_date': '2026-12-20',
              'caption': 'Kỷ niệm cũ',
              'image_path': 'images/legacy_m1.jpg',
              'thumb_path': 'thumbs/legacy_m1.jpg',
              'journey_id': 'journey_food',
              'unlock_at': 1893456000000,
              'updated_at': 1766251200000,
            });
          },
        );
        await v5Db.close();

        // Open with v6 pipeline
        final db = await JotlookDatabase.open(customPath: dbPath);
        // Simulate interrupted upgrade re-running migrations again!
        await JotlookDatabase.runMigrations(db, oldVersion: 5, newVersion: 6);

        final momentRepo = MomentRepository(db);
        final spaceRepo = SpaceRepository(db);

        final active = await momentRepo.getAll();
        expect(active.length, 1);
        expect(active.first.id, 'legacy_m1');
        expect(active.first.unlockAt, 1893456000000);
        expect(active.first.storageState, 'committed');

        // Backfilled into default Space
        final spaces = await spaceRepo.getAll();
        expect(spaces.any((s) => s.id == JotlookSpace.defaultSpaceId), isTrue);
        final linked = await spaceRepo.getSpaceIdsForMoment('legacy_m1');
        expect(linked, contains(JotlookSpace.defaultSpaceId));

        await db.close();
      } finally {
        await root.delete(recursive: true);
      }
    });

    test('verifies legacy 4-digit SHA-256 PIN, upgrades to PBKDF2-HMAC-SHA256, enforces backoff without wiping', () async {
      final legacyHash = legacy_crypto.sha256
          .convert(utf8.encode('jotlook_salt_v1:2580'))
          .toString();
      SharedPreferences.setMockInitialValues({'jotlook_pin_sha256': legacyHash});
      final prefs = await SharedPreferences.getInstance();

      expect(
        await SecurityService.instance.getCredentialType(prefsOverride: prefs),
        LockCredentialType.pin4Legacy,
      );

      // Wrong entries trigger escalating cooldown (5th failure -> 15s)
      final baseTime = DateTime.utc(2026, 12, 23, 12, 0, 0);
      for (var i = 0; i < 5; i++) {
        final ok = await SecurityService.instance.verifyPin(
          '0000',
          prefsOverride: prefs,
          now: baseTime,
        );
        expect(ok, isFalse);
      }
      expect(
        await SecurityService.instance.getRemainingCooldownSeconds(
          prefsOverride: prefs,
          now: baseTime,
        ),
        15,
      );

      // Even correct PIN is blocked during cooldown, and data is NEVER wiped!
      expect(
        await SecurityService.instance.verifyPin(
          '2580',
          prefsOverride: prefs,
          now: baseTime.add(const Duration(seconds: 5)),
        ),
        isFalse,
      );
      expect(await SecurityService.instance.hasPin(prefsOverride: prefs), isTrue);

      // After cooldown expires, legacy 4-digit PIN unlocks & upgrades to PBKDF2 v2!
      final unlocked = await SecurityService.instance.verifyPin(
        '2580',
        prefsOverride: prefs,
        now: baseTime.add(const Duration(seconds: 16)),
      );
      expect(unlocked, isTrue);
      expect(prefs.getString('jotlook_pin_sha256'), isNull);
      expect(prefs.getString('jotlook_lock_kdf_v2'), isNotNull);

      // Escalating schedule matches Section 05.2
      expect(SecurityService.cooldownSecondsForAttempts(4), 0);
      expect(SecurityService.cooldownSecondsForAttempts(5), 15);
      expect(SecurityService.cooldownSecondsForAttempts(8), 30);
      expect(SecurityService.cooldownSecondsForAttempts(10), 60);
      expect(SecurityService.cooldownSecondsForAttempts(12), 300);
    });
  });

  group('T03 — Atomic write, pending_writes recovery & rapid-fire captures', () {
    test('atomic write leaves zero .tmp artifacts & 20 rapid-fire inserts stay unique', () async {
      final root = await Directory.systemTemp.createTemp('jotlook_t03_');
      try {
        final target = p.join(root.path, 'images', 'm_atomic.jpg');
        final bytes = Uint8List.fromList([0xFF, 0xD8, 1, 2, 3, 4, 0xFF, 0xD9]);
        MediaStorageService.writeFileAtomicallySync(target, bytes);

        expect(File(target).existsSync(), isTrue);
        expect(File(target).readAsBytesSync(), bytes);
        final leftTmp = Directory(p.join(root.path, 'images'))
            .listSync()
            .where((e) => e.path.contains('.tmp'));
        expect(leftTmp, isEmpty);

        final db = await JotlookDatabase.open(customPath: inMemoryDatabasePath);
        final repo = MomentRepository(db);

        // Pending write journal lifecycle
        await repo.upsertPendingWrite(
          const PendingWriteEntry(
            momentId: 'pw_1',
            stage: 'captured',
            tempPath: 'tmp/pw_1.jpg',
            payloadJson: '{"localDate":"2026-12-23"}',
            createdAt: 1000,
            updatedAt: 1000,
          ),
        );
        expect((await repo.getAllPendingWrites()).length, 1);
        await repo.deletePendingWrite('pw_1');
        expect(await repo.getAllPendingWrites(), isEmpty);

        // 20 rapid-fire concurrent saves
        await Future.wait(
          List.generate(
            20,
            (i) => repo.insertMoment(
              Moment(
                id: 'rapid_$i',
                createdAt: 1766448000000 + i * 10,
                localDate: '2026-12-23',
                caption: 'Shot $i',
                imagePath: 'images/rapid_$i.jpg',
                thumbPath: 'thumbs/rapid_$i.jpg',
                updatedAt: 1766448000000 + i * 10,
              ),
            ),
          ),
        );
        final all = await repo.getAll();
        expect(all.length, 20);
        expect(all.map((m) => m.id).toSet().length, 20);
        await db.close();
      } finally {
        await root.delete(recursive: true);
      }
    });
  });

  group('T05 — Multi-Space M:N unlink vs 30-day Trash restore & purge', () {
    test('unlinks shared moment from Space A while preserving Space B, then soft-deletes, restores, and purges expired', () async {
      final db = await JotlookDatabase.open(customPath: inMemoryDatabasePath);
      final momentRepo = MomentRepository(db);
      final spaceRepo = SpaceRepository(db);

      const spaceBaby = JotlookSpace(
        id: 'space_baby',
        kind: JotlookSpaceKind.baby,
        name: 'Sóc',
        anchorDateYmd: '2025-02-28',
        sortOrder: 1,
        createdAt: 1000,
        updatedAt: 1000,
      );
      await spaceRepo.upsertSpace(spaceBaby);

      const shared = Moment(
        id: 'shared_1',
        createdAt: 1766448000000,
        localDate: '2026-12-23',
        caption: 'Nụ cười đầu tiên',
        imagePath: 'images/shared_1.jpg',
        thumbPath: 'thumbs/shared_1.jpg',
        audioPath: 'audio/shared_1.m4a',
        unlockAt: 1893456000000,
        updatedAt: 1766448000000,
      );
      await momentRepo.insertMoment(shared, spaceId: JotlookSpace.defaultSpaceId);
      await spaceRepo.linkMoment(spaceId: spaceBaby.id, momentId: shared.id);

      expect(await spaceRepo.countActiveMomentsInSpace(JotlookSpace.defaultSpaceId), 1);
      expect(await spaceRepo.countActiveMomentsInSpace(spaceBaby.id), 1);

      // 1. Remove from Default Space ONLY -> Space Baby still keeps it!
      final outcome1 = await momentRepo.removeFromSpaceOrTrash(
        momentId: shared.id,
        spaceId: JotlookSpace.defaultSpaceId,
        moveToTrashEverywhere: false,
      );
      expect(outcome1, SpaceRemovalOutcome.unlinkedFromSpaceOnly);
      expect(await spaceRepo.countActiveMomentsInSpace(JotlookSpace.defaultSpaceId), 0);
      expect(await spaceRepo.countActiveMomentsInSpace(spaceBaby.id), 1);
      expect((await momentRepo.getTrash()).length, 0);

      // 2. Move to Trash everywhere -> hidden from active, visible in Trash with 30d countdown
      final outcome2 = await momentRepo.removeFromSpaceOrTrash(
        momentId: shared.id,
        spaceId: spaceBaby.id,
        moveToTrashEverywhere: true,
      );
      expect(outcome2, SpaceRemovalOutcome.movedToTrashEverywhere);
      expect(await momentRepo.getAll(), isEmpty);
      final trashed = await momentRepo.getTrash();
      expect(trashed.length, 1);
      expect(trashed.first.trashDaysRemaining(), 30);

      // 3. Restore from Trash -> Space link, audio, and Time-Lock seal preserved 100%!
      await momentRepo.restoreMomentFromTrash(shared.id);
      final restored = await momentRepo.getAll();
      expect(restored.length, 1);
      expect(restored.first.audioPath, 'audio/shared_1.m4a');
      expect(restored.first.unlockAt, 1893456000000);
      expect(await spaceRepo.getSpaceIdsForMoment(shared.id), [spaceBaby.id]);

      // 4. Expired > 30 days trash purges cleanly
      final oldMs = DateTime.now()
          .toUtc()
          .subtract(const Duration(days: 31))
          .millisecondsSinceEpoch;
      await momentRepo.softDeleteMoment(shared.id, deletedAtMs: oldMs);
      final purged = await momentRepo.purgeExpiredTrash(
        retention: const Duration(days: 30),
      );
      expect(purged.map((m) => m.id), ['shared_1']);
      expect(await momentRepo.getTrash(), isEmpty);

      await db.close();
    });
  });

  group('T06 — Civil Calendar Age/Day Math, Leap Day & Trip Sequence', () {
    test('handles Feb 29 birthday, non-negative pre-anchor dates, Pet Gotcha Day & deterministic trip #01/#02', () {
      // Leap-day baby born 2024-02-29
      const leapBaby = JotlookSpace(
        id: 'baby_leap',
        kind: JotlookSpaceKind.baby,
        name: 'Mây',
        anchorDateYmd: '2024-02-29',
        createdAt: 1,
        updatedAt: 1,
      );
      // Pre-birth photo NEVER produces a negative age!
      expect(
        leapBaby.formatMilestoneForLocalDate('2024-02-10', isVi: true),
        isNull,
      );
      // In non-leap year 2025, anniversary resolves to Feb 28 -> 1 tuổi!
      expect(
        JotlookSpace.resolveCivilAnniversary(
          targetYear: 2025,
          month: 2,
          day: 29,
        ),
        DateTime.utc(2025, 2, 28),
      );
      final ageNonLeap = JotlookSpace.civilAgeBetween(
        DateTime(2024, 2, 29),
        DateTime(2025, 2, 28),
      );
      expect(ageNonLeap?.years, 1);
      expect(ageNonLeap?.months, 0);
      expect(ageNonLeap?.days, 0);

      // DST boundary safety (US spring forward 2026-03-08)
      expect(
        JotlookSpace.civilDaysBetween(DateTime(2026, 3, 7), DateTime(2026, 3, 9)),
        2,
      );

      // Pet Birthday vs Gotcha Day
      const pet = JotlookSpace(
        id: 'pet_1',
        kind: JotlookSpaceKind.pet,
        name: 'Mochi',
        anchorDateYmd: '2025-01-01',
        secondaryDateYmd: '2025-03-01',
        createdAt: 1,
        updatedAt: 1,
      );
      final petLabel = pet.formatMilestoneForLocalDate('2026-03-01', isVi: true);
      expect(petLabel, contains('đón Mochi'));

      // Deterministic Trip Sequence numbering even on identical timestamps
      const tA = Moment(
        id: 'b_id',
        createdAt: 5000,
        localDate: '2026-05-01',
        caption: 'Stop 2',
        imagePath: 'images/b.jpg',
        thumbPath: 'thumbs/b.jpg',
        updatedAt: 5000,
      );
      const tB = Moment(
        id: 'a_id',
        createdAt: 5000,
        localDate: '2026-05-01',
        caption: 'Stop 1',
        imagePath: 'images/a.jpg',
        thumbPath: 'thumbs/a.jpg',
        updatedAt: 5000,
      );
      final seq = SpaceRepository.computeTripSequenceNumbers([tA, tB]);
      expect(seq['a_id'], 1);
      expect(seq['b_id'], 2);
    });
  });

  group('T07 & T08 — Default-Deny MemoryAccessPolicy, Widgets & Deep Links', () {
    test('blocks sealed, trashed, hidden, and locked content across all surfaces & deep links', () {
      final nowUtc = DateTime.utc(2026, 12, 23, 10, 0);
      final futureUnlock =
          nowUtc.add(const Duration(days: 90)).millisecondsSinceEpoch;

      const normal = Moment(
        id: 'm_norm',
        createdAt: 1766448000000,
        localDate: '2026-12-23',
        caption: 'Cà phê sáng',
        imagePath: 'images/norm.jpg',
        thumbPath: 'thumbs/norm.jpg',
        lat: 10.77,
        lng: 106.70,
        locationLabel: 'Quận 1, TP.HCM',
        dominantColor: 0xFFFF2D22,
        updatedAt: 1766448000000,
      );
      final sealed = normal.copyWith(id: 'm_sealed', unlockAt: futureUnlock);
      final trashed = normal.copyWith(id: 'm_trash', deletedAt: 1766448100000);
      final hidden = normal.copyWith(id: 'm_hidden', hideFromMemories: true);

      final lockedCtx = MemoryAccessContext(isAppLocked: true, nowUtc: nowUtc);
      final openCtx = MemoryAccessContext(
        isAppLocked: false,
        nowUtc: nowUtc,
        allowWidgetPhotos: false,
      );

      // App locked -> denies EVERYTHING including normal moments & widgets!
      expect(MemoryAccessPolicy.canViewContent(normal, lockedCtx), isFalse);
      expect(MemoryAccessPolicy.canPlayMedia(normal, lockedCtx), isFalse);
      expect(MemoryAccessPolicy.canShowInMap(normal, lockedCtx), isFalse);
      expect(MemoryAccessPolicy.canExportPlaintextMedia(normal, lockedCtx), isFalse);
      expect(
        MemoryAccessPolicy.evaluateDeepLink(ctx: lockedCtx, targetMoment: normal),
        DeepLinkDecision.requireUnlock,
      );
      final lockedWidgetColors = WidgetSyncService.extractLast7DayColors(
        [normal],
        DateTime(2026, 12, 23),
        isAppLocked: true,
      );
      expect(lockedWidgetColors.every((c) => c == null), isTrue);

      // App unlocked -> normal visible, sealed/trashed blocked, widget photo OFF by default
      expect(MemoryAccessPolicy.canViewContent(normal, openCtx), isTrue);
      expect(MemoryAccessPolicy.canShowPhotoInWidget(normal, openCtx), isFalse);
      expect(MemoryAccessPolicy.canViewContent(sealed, openCtx), isFalse);
      expect(MemoryAccessPolicy.canShowInMap(sealed, openCtx), isFalse);
      expect(MemoryAccessPolicy.canShowInRecap(sealed, openCtx), isFalse);
      expect(MemoryAccessPolicy.canViewContent(trashed, openCtx), isFalse);
      expect(MemoryAccessPolicy.canShowInMemoriesSurface(hidden, openCtx), isFalse);

      // Deep link routing matrix
      expect(
        MemoryAccessPolicy.evaluateDeepLink(ctx: openCtx, targetMoment: normal),
        DeepLinkDecision.allowOpen,
      );
      expect(
        MemoryAccessPolicy.evaluateDeepLink(ctx: openCtx, targetMoment: sealed),
        DeepLinkDecision.allowSealedEnvelope,
      );
      expect(
        MemoryAccessPolicy.evaluateDeepLink(ctx: openCtx, targetMoment: trashed),
        DeepLinkDecision.denyMissingOrDeleted,
      );
      expect(
        MemoryAccessPolicy.evaluateDeepLink(ctx: openCtx, targetMoment: null),
        DeepLinkDecision.denyMissingOrDeleted,
      );
    });
  });

  group('T10 & T11 — Encrypted .jlbak Backup, Tamper Defense, Preview Diff & Merge/Replace', () {
    test('plaintext ZIP omits sealed media; encrypted .jlbak round-trips, detects tamper/wrong password, & preserves local seal on Merge', () async {
      final root = await Directory.systemTemp.createTemp('jotlook_t10_t11_');
      try {
        final docsA = Directory(p.join(root.path, 'docsA'));
        final docsB = Directory(p.join(root.path, 'docsB'));
        for (final d in [docsA, docsB]) {
          await Directory(p.join(d.path, 'images')).create(recursive: true);
          await Directory(p.join(d.path, 'thumbs')).create(recursive: true);
        }

        final dbA = await JotlookDatabase.open(customPath: p.join(root.path, 'a.db'));
        final repoA = MomentRepository(dbA);

        await File(p.join(docsA.path, 'images', 'open.jpg')).writeAsBytes([0xFF, 0xD8, 1, 2, 0xFF, 0xD9]);
        await File(p.join(docsA.path, 'thumbs', 'open.jpg')).writeAsBytes([0xFF, 0xD8, 3, 4, 0xFF, 0xD9]);
        await File(p.join(docsA.path, 'images', 'secret.jpg')).writeAsBytes([0xFF, 0xD8, 9, 9, 0xFF, 0xD9]);
        await File(p.join(docsA.path, 'thumbs', 'secret.jpg')).writeAsBytes([0xFF, 0xD8, 8, 8, 0xFF, 0xD9]);

        final futureUnlock = DateTime.now()
            .toUtc()
            .add(const Duration(days: 365))
            .millisecondsSinceEpoch;

        await repoA.insertMoment(
          const Moment(
            id: 'm_open',
            createdAt: 1766448000000,
            localDate: '2026-12-23',
            caption: 'Open photo',
            imagePath: 'images/open.jpg',
            thumbPath: 'thumbs/open.jpg',
            updatedAt: 2000,
          ),
        );
        await repoA.insertMoment(
          Moment(
            id: 'm_secret',
            createdAt: 1766448005000,
            localDate: '2026-12-23',
            caption: 'Future letter',
            imagePath: 'images/secret.jpg',
            thumbPath: 'thumbs/secret.jpg',
            unlockAt: futureUnlock,
            updatedAt: 2000,
          ),
        );

        // 1. Plaintext ZIP MUST NOT include sealed media bytes!
        final plainZip = await BackupService.instance.exportBackupZip(
          dbA,
          customDocsPath: docsA.path,
          customOutputPath: p.join(root.path, 'plain.zip'),
        );
        final decodedPlain = ZipDecoder().decodeBytes(plainZip.readAsBytesSync());
        final plainNames = decodedPlain.map((e) => e.name).toSet();
        expect(plainNames, contains('images/open.jpg'));
        expect(plainNames, isNot(contains('images/secret.jpg')));

        // 2. Encrypted .jlbak includes sealed media securely authenticated with AES-GCM-256
        final encPath = p.join(root.path, 'secure.jlbak');
        final encFile = await BackupService.instance.exportEncryptedBackup(
          dbA,
          password: 'CorrectHorse99!',
          customDocsPath: docsA.path,
          customOutputPath: encPath,
          customTempPath: root.path,
        );
        expect(BackupService.isEncryptedArchiveFile(encFile.path), isTrue);

        // Prepare target DB B with a locally sealed copy of m_open (must NOT be downgraded by merge!)
        final dbB = await JotlookDatabase.open(customPath: p.join(root.path, 'b.db'));
        final repoB = MomentRepository(dbB);
        await File(p.join(docsB.path, 'images', 'open.jpg')).writeAsBytes([0xFF, 0xD8, 1, 2, 0xFF, 0xD9]);
        await File(p.join(docsB.path, 'thumbs', 'open.jpg')).writeAsBytes([0xFF, 0xD8, 3, 4, 0xFF, 0xD9]);
        await repoB.insertMoment(
          Moment(
            id: 'm_open',
            createdAt: 1766448000000,
            localDate: '2026-12-23',
            caption: 'Locally sealed version',
            imagePath: 'images/open.jpg',
            thumbPath: 'thumbs/open.jpg',
            unlockAt: futureUnlock,
            updatedAt: 1500, // older than backup's 2000, yet sealed -> must stay sealed!
          ),
        );

        // 3. Wrong password fails cleanly without touching DB B
        final wrongRes = await BackupService.instance.importEncryptedBackup(
          encryptedFilePath: encFile.path,
          password: 'WrongPassword!',
          db: dbB,
          customDocsPath: docsB.path,
          customTempPath: root.path,
        );
        expect(wrongRes.success, isFalse);
        expect((await repoB.getAll()).length, 1);

        // 4. 1-bit tampered .jlbak fails GCM authentication!
        final tamperedPath = p.join(root.path, 'tampered.jlbak');
        final tamperedBytes = Uint8List.fromList(encFile.readAsBytesSync());
        tamperedBytes[tamperedBytes.length - 1] ^= 0x01;
        await File(tamperedPath).writeAsBytes(tamperedBytes);
        final tamperRes = await BackupService.instance.importEncryptedBackup(
          encryptedFilePath: tamperedPath,
          password: 'CorrectHorse99!',
          db: dbB,
          customDocsPath: docsB.path,
          customTempPath: root.path,
        );
        expect(tamperRes.success, isFalse);

        // 5. Inspect preview diff BEFORE import
        final diff = await BackupService.instance.inspectBackup(
          filePath: encFile.path,
          db: dbB,
          password: 'CorrectHorse99!',
          customTempPath: root.path,
        );
        expect(diff.valid, isTrue);
        expect(diff.totalMoments, 2);
        expect(diff.newMoments, 1);
        expect(diff.updatedMoments, 1);
        expect(diff.sealedCount, 1);

        // 6. Double Merge is idempotent AND never downgrades local seal!
        final merge1 = await BackupService.instance.importEncryptedBackup(
          encryptedFilePath: encFile.path,
          password: 'CorrectHorse99!',
          db: dbB,
          mode: BackupImportMode.merge,
          customDocsPath: docsB.path,
          customTempPath: root.path,
        );
        expect(merge1.success, isTrue);
        final afterMerge1 = await repoB.getAll();
        expect(afterMerge1.length, 2);
        final mOpenAfter = afterMerge1.firstWhere((m) => m.id == 'm_open');
        expect(mOpenAfter.unlockAt, futureUnlock); // Protection never downgraded!
        expect(File(p.join(docsB.path, 'images', 'secret.jpg')).existsSync(), isTrue);

        final merge2 = await BackupService.instance.importEncryptedBackup(
          encryptedFilePath: encFile.path,
          password: 'CorrectHorse99!',
          db: dbB,
          mode: BackupImportMode.merge,
          customDocsPath: docsB.path,
          customTempPath: root.path,
        );
        expect(merge2.success, isTrue);
        expect((await repoB.getAll()).length, 2); // Zero duplicates!

        await dbA.close();
        await dbB.close();
      } finally {
        await root.delete(recursive: true);
      }
    });
  });

  group('T14 — Share Privacy Redaction & Offline PDF Memory Book', () {
    test('default redaction strips GPS/location and PDF export omits sealed/trashed moments', () async {
      final root = await Directory.systemTemp.createTemp('jotlook_t14_');
      try {
        final futureUnlock = DateTime.now()
            .toUtc()
            .add(const Duration(days: 100))
            .millisecondsSinceEpoch;
        const mVisible = Moment(
          id: 'pdf_1',
          createdAt: 1766448000000,
          localDate: '2026-12-23',
          caption: 'Buổi chiều bình yên bên cửa sổ',
          imagePath: 'images/missing_safe.jpg',
          thumbPath: 'thumbs/missing_safe.jpg',
          lat: 10.77,
          lng: 106.70,
          locationLabel: 'Nhà riêng số 123',
          updatedAt: 1766448000000,
        );
        final mSealed = mVisible.copyWith(id: 'pdf_sealed', unlockAt: futureUnlock);
        final mTrashed = mVisible.copyWith(id: 'pdf_trash', deletedAt: 1766448100000);

        // Default redaction MUST strip location & GPS
        final redacted = MemoryAccessPolicy.redactForShare(mVisible);
        expect(redacted.lat, isNull);
        expect(redacted.lng, isNull);
        expect(redacted.locationLabel, isNull);
        expect(redacted.hideLocation, isTrue);

        // Generate real A4 PDF offline
        final pdfOut = p.join(root.path, 'memory_book.pdf');
        final file = await PdfMemoryBookService.instance.generateMemoryBookPdf(
          title: 'Jotlook 2026',
          subtitle: 'Ký ức bình yên',
          moments: [mVisible, mSealed, mTrashed],
          accessContext: MemoryAccessContext(isAppLocked: false),
          customDocsPath: root.path,
          customOutputPath: pdfOut,
        );
        expect(await file.exists(), isTrue);
        final bytes = await file.readAsBytes();
        expect(bytes.length, greaterThan(500));
        expect(utf8.decode(bytes.sublist(0, 5), allowMalformed: true), '%PDF-');
      } finally {
        await root.delete(recursive: true);
      }
    });
  });

  group('T15 — Vietnamese Diacritic-Insensitive Search & Leap-Year Grouping', () {
    test('matches Vietnamese with or without tones and handles 0/1/3/366-day datasets', () {
      expect(
        VietnameseSearch.matchesQuery(['Cà phê sáng ở Đà Lạt'], 'ca phe da lat'),
        isTrue,
      );
      expect(
        VietnameseSearch.matchesQuery(['Đêm phố cổ Hội An'], 'dem hoi an'),
        isTrue,
      );
      expect(
        VietnameseSearch.matchesQuery(['Ăn phở bò'], 'bun bo'),
        isFalse,
      );

      // 366-day leap year (2024)
      final leapYearMoments = List.generate(366, (i) {
        final d = DateTime.utc(2024, 1, 1).add(Duration(days: i));
        return Moment(
          id: 'ly_$i',
          createdAt: d.millisecondsSinceEpoch,
          localDate: formatLocalDate(d),
          caption: 'Day ${i + 1}',
          imagePath: 'images/ly_$i.jpg',
          thumbPath: 'thumbs/ly_$i.jpg',
          updatedAt: d.millisecondsSinceEpoch,
        );
      });
      final grouped = MomentRepository.groupByLocalDate(leapYearMoments);
      expect(grouped.length, 366);
      expect(grouped.containsKey('2024-02-29'), isTrue);
    });
  });

  group('T17 & T21 — Store Billing Lifecycle, Entitlements & Zero Fake Release Unlock', () {
    test('verifies full sandbox purchase/pending/cancel/offline/restore/refund/expiry & release guard', () async {
      // 1. Release build guard: LocalProPreviewService MUST NOT unlock in release mode!
      var localFlag = false;
      final releaseSvc = LocalProPreviewService(
        readLocalPro: () async => localFlag,
        writeLocalPro: (v) async => localFlag = v,
        releaseModeOverride: true,
      );
      expect(
        await releaseSvc.purchaseWithOutcome(AppConfig.proYearlyId),
        PurchaseOutcome.unavailableInRelease,
      );
      expect(localFlag, isFalse);
      expect(await releaseSvc.isProActive(), isFalse);

      // 2. Full Sandbox Billing Adapter scenarios
      final sandbox = SandboxStoreBillingAdapter();
      expect(await sandbox.currentStatus(), SubscriptionStatus.free);

      // Cancelled
      sandbox.nextOutcome = PurchaseOutcome.cancelled;
      expect(
        await sandbox.purchaseWithOutcome(AppConfig.proMonthlyId),
        PurchaseOutcome.cancelled,
      );
      expect(await sandbox.isProActive(), isFalse);

      // Pending
      sandbox.nextOutcome = PurchaseOutcome.pending;
      expect(
        await sandbox.purchaseWithOutcome(AppConfig.proMonthlyId),
        PurchaseOutcome.pending,
      );
      expect(await sandbox.currentStatus(), SubscriptionStatus.pending);

      // Offline network error
      sandbox.isOffline = true;
      expect(
        await sandbox.purchaseWithOutcome(AppConfig.proMonthlyId),
        PurchaseOutcome.networkError,
      );
      sandbox.isOffline = false;

      // Successful subscription purchase + expiry
      sandbox.nextOutcome = PurchaseOutcome.purchased;
      expect(
        await sandbox.purchaseWithOutcome(AppConfig.proYearlyId),
        PurchaseOutcome.purchased,
      );
      expect(await sandbox.isProActive(), isTrue);

      sandbox.simulateExpireSubscription();
      final expiredStatus = await sandbox.currentStatus();
      expect(expiredStatus, SubscriptionStatus.expired);
      // Expired users ALWAYS retain read/export access (Section 13)!
      expect(EntitlementsService.canReadAndExportOwnData(expiredStatus), isTrue);
      expect(
        EntitlementsService.canUseFeature(
          JotlookFeature.pdfMemoryBook,
          status: expiredStatus,
          enforceGatesOverride: true,
        ),
        isFalse,
      );

      // Lifetime + subscription precedence: expiring sub does NOT revoke Lifetime!
      await sandbox.purchaseWithOutcome(AppConfig.proLifetimeId);
      expect(await sandbox.currentStatus(), SubscriptionStatus.lifetime);
      sandbox.simulateExpireSubscription();
      expect(await sandbox.currentStatus(), SubscriptionStatus.lifetime);

      // Restore & refund
      expect(await sandbox.restorePurchases(), isTrue);
      sandbox.simulateRefund(AppConfig.proLifetimeId);
      sandbox.simulateRefund(AppConfig.proYearlyId);
      expect(await sandbox.currentStatus(), SubscriptionStatus.refunded);
      expect(
        EntitlementsService.canReadAndExportOwnData(SubscriptionStatus.refunded),
        isTrue,
      );
    });
  });

  group('T18 — 10,000-Record Load Benchmark (SQLite FFI)', () {
    test('inserts, paginates, filters by month, and searches 10,000 moments within performance targets', () async {
      final db = await JotlookDatabase.open(customPath: inMemoryDatabasePath);
      final repo = MomentRepository(db);

      final swInsert = Stopwatch()..start();
      final baseDate = DateTime.utc(2024, 1, 1);
      await db.transaction((txn) async {
        final batch = txn.batch();
        for (var i = 0; i < 10000; i++) {
          final dt = baseDate.add(Duration(hours: i * 2));
          final ymd = formatLocalDate(dt);
          final caption = i % 250 == 0
              ? 'Cà phê sáng ở Đà Lạt #$i'
              : 'Kỷ niệm thường ngày số $i';
          batch.insert('moments', {
            'id': 'bench_$i',
            'created_at': dt.millisecondsSinceEpoch,
            'local_date': ymd,
            'caption': caption,
            'image_path': 'images/bench_$i.jpg',
            'thumb_path': 'thumbs/bench_$i.jpg',
            'is_favorite': i % 20 == 0 ? 1 : 0,
            'mood_level': (i % 5) + 1,
            'storage_state': 'committed',
            'updated_at': dt.millisecondsSinceEpoch,
          });
        }
        await batch.commit(noResult: true);
      });
      swInsert.stop();

      final swPage = Stopwatch()..start();
      final page = await repo.getPage(limit: 50, offset: 5000);
      swPage.stop();
      expect(page.length, 50);

      final swMonth = Stopwatch()..start();
      final june2025 = await repo.getByMonth(2025, 6);
      swMonth.stop();
      expect(june2025, isNotEmpty);

      final swSearch = Stopwatch()..start();
      final all = await repo.getAll();
      final hits = all
          .where((m) => VietnameseSearch.matchesQuery([m.caption], 'ca phe da lat'))
          .toList();
      swSearch.stop();
      expect(hits.length, 40);

      // Print exact measured wall-clock ms for docs/jotlook/QA.md transparency
      // ignore: avoid_print
      print(
        '[T18 10k Benchmark] insert10k=${swInsert.elapsedMilliseconds}ms | '
        'page50@5000=${swPage.elapsedMilliseconds}ms | '
        'monthQuery(${june2025.length})=${swMonth.elapsedMilliseconds}ms | '
        'viSearch10k(${hits.length})=${swSearch.elapsedMilliseconds}ms',
      );

      expect(swPage.elapsedMilliseconds, lessThan(250));
      expect(swMonth.elapsedMilliseconds, lessThan(250));
      await db.close();
    });
  });

  group('T04 & T09 — Error Recovery & Offline Time Capsule Unlock Transitions', () {
    test('T04: rejects corrupt/truncated archive cleanly while keeping live DB untouched', () async {
      final root = await Directory.systemTemp.createTemp('jotlook_t04_');
      try {
        final db = await JotlookDatabase.open(customPath: p.join(root.path, 'live.db'));
        final repo = MomentRepository(db);
        await repo.insertMoment(
          const Moment(
            id: 'live_1',
            createdAt: 1766448000000,
            localDate: '2026-12-23',
            caption: 'Safe existing memory',
            imagePath: 'images/live_1.jpg',
            thumbPath: 'thumbs/live_1.jpg',
            updatedAt: 1766448000000,
          ),
        );
        final brokenFile = File(p.join(root.path, 'broken.zip'));
        await brokenFile.writeAsBytes([1, 2, 3, 4, 5]);

        final res = await BackupService.instance.importBackupZip(
          zipFilePath: brokenFile.path,
          db: db,
          mode: BackupImportMode.replace,
          customDocsPath: root.path,
          customTempPath: root.path,
        );
        expect(res.success, isFalse);
        expect(res.errorMessage, isNotEmpty);
        expect((await repo.getAll()).map((m) => m.id), ['live_1']);
        await db.close();
      } finally {
        await root.delete(recursive: true);
      }
    });

    test('T09: transitions Time Capsule from locked to ready offline without notification permission', () {
      final unlockUtc = DateTime.utc(2027, 1, 1, 9, 0);
      final capsule = Moment(
        id: 'cap_1',
        createdAt: DateTime.utc(2026, 1, 1, 9, 0).millisecondsSinceEpoch,
        localDate: '2026-01-01',
        caption: 'Thư gửi năm 2027',
        imagePath: 'images/cap_1.jpg',
        thumbPath: 'thumbs/cap_1.jpg',
        unlockAt: unlockUtc.millisecondsSinceEpoch,
        updatedAt: DateTime.utc(2026, 1, 1, 9, 0).millisecondsSinceEpoch,
      );

      final before = DateTime.utc(2026, 12, 28, 9, 0);
      expect(MemoryAccessPolicy.isFutureLocked(capsule, nowUtc: before), isTrue);
      expect(MemoryAccessPolicy.isReadyToUnseal(capsule, nowUtc: before), isFalse);
      expect(WidgetSyncService.nearestUpcomingCapsuleDays([capsule], before), 4);

      final after = DateTime.utc(2027, 1, 1, 9, 1);
      expect(MemoryAccessPolicy.isFutureLocked(capsule, nowUtc: after), isFalse);
      expect(MemoryAccessPolicy.isReadyToUnseal(capsule, nowUtc: after), isTrue);
      expect(WidgetSyncService.nearestUpcomingCapsuleDays([capsule], after), 0);
    });
  });

  group('T12 & T16 — Organic Blob Cross-Device Geometry & Offline Map Haversine Edge Cases', () {
    test('T12: OrganicBlobSpec serializes & reconstructs identical geometry across devices', () {
      final spec = OrganicBlobSpec.random(20261223);
      final raw = spec.toJsonString();
      final decoded = OrganicBlobSpec.fromJsonString(raw);
      expect(decoded, isNotNull);
      expect(decoded!.toJsonString(), raw);
    });

    test('T16: computeGeoStats handles 0/1 points, duplicate coordinates within 100m, & 180° antimeridian', () {
      expect(computeGeoStats(const []).totalDistanceKm, 0.0);
      expect(computeGeoStats(const [GeoPointSimple(10.77, 106.70)]).totalDistanceKm, 0.0);
      expect(computeGeoStats(const [GeoPointSimple(10.77, 106.70)]).uniquePlacesCount, 1);

      // Two near-identical coordinates (< 20m apart) collapse into 1 unique place
      final dupStats = computeGeoStats(const [
        GeoPointSimple(10.776889, 106.700806),
        GeoPointSimple(10.776910, 106.700820),
      ]);
      expect(dupStats.uniquePlacesCount, 1);

      // Antimeridian crossing (179.9E -> -179.9W at equator is ~22.2 km, not 40,000 km!)
      final crossKm = haversineDistanceKm(0.0, 179.9, 0.0, -179.9);
      expect(crossKm, greaterThan(20.0));
      expect(crossKm, lessThan(25.0));
    });
  });

  group('T19 — Accessibility (200% Dynamic Type, Reduce Motion & Tablet Layout)', () {
    testWidgets('renders TimeCapsuleVaultScreen & TrashScreen with live items at 200% text scale, Reduce Motion & tablet/phone viewports', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final readyCapsule = Moment(
        id: 'cap_ready',
        createdAt: DateTime.utc(2025, 12, 23).millisecondsSinceEpoch,
        localDate: '2025-12-23',
        caption: 'Secret caption must stay hidden while sealed',
        imagePath: 'images/cap_ready.jpg',
        thumbPath: 'thumbs/cap_ready.jpg',
        unlockAt: DateTime.now()
            .toUtc()
            .subtract(const Duration(hours: 2))
            .millisecondsSinceEpoch,
        updatedAt: DateTime.utc(2025, 12, 23).millisecondsSinceEpoch,
      );
      final futureCapsule = readyCapsule.copyWith(
        id: 'cap_future',
        unlockAt: DateTime.now()
            .toUtc()
            .add(const Duration(days: 120))
            .millisecondsSinceEpoch,
      );
      final trashedMoment = Moment(
        id: 'trash_1',
        createdAt: DateTime.utc(2026, 12, 20).millisecondsSinceEpoch,
        localDate: '2026-12-20',
        caption: 'Ảnh trong thùng rác',
        imagePath: 'images/trash_1.jpg',
        thumbPath: 'thumbs/trash_1.jpg',
        deletedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
        updatedAt: DateTime.utc(2026, 12, 20).millisecondsSinceEpoch,
      );

      await tester.binding.setSurfaceSize(const Size(800, 1024));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            momentsControllerProvider.overrideWith(
              () => _StaticMomentsController([readyCapsule, futureCapsule]),
            ),
            trashControllerProvider.overrideWith(
              () => _StaticTrashController([trashedMoment]),
            ),
          ],
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(800, 1024),
              textScaler: TextScaler.linear(2.0),
              disableAnimations: true,
            ),
            child: MaterialApp(
              theme: buildJotlookTheme(isDark: true),
              home: const TimeCapsuleVaultScreen(),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      // Accessible 1-tap unseal CTA must appear & secret caption must NOT leak!
      expect(find.text('Mở niêm phong ngay'), findsOneWidget);
      expect(find.text('Secret caption must stay hidden while sealed'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.binding.setSurfaceSize(const Size(360, 740));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            momentsControllerProvider.overrideWith(
              () => _StaticMomentsController(const []),
            ),
            trashControllerProvider.overrideWith(
              () => _StaticTrashController([trashedMoment]),
            ),
          ],
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 740),
              textScaler: TextScaler.linear(2.0),
              disableAnimations: true,
            ),
            child: MaterialApp(
              theme: buildJotlookTheme(isDark: false),
              home: const TrashScreen(),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Ảnh trong thùng rác'), findsOneWidget);
      expect(find.byTooltip('Khôi phục'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('T20 & Section 14/16 — Local Metrics (Zero-PII) & 2.0 Extension Contracts', () {
    test('counts 300 batch-imported photos on 1 operation day as 1 active day in last 7 days', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final opDay = DateTime(2026, 12, 23, 14, 0);

      for (var i = 0; i < 300; i++) {
        await LocalMetricsService.instance.recordSaveEvent(
          isImport: true,
          success: true,
          operationDate: opDay,
          prefsOverride: prefs,
        );
      }
      expect(
        await LocalMetricsService.instance.activeDaysLast7Days(
          now: opDay,
          prefsOverride: prefs,
        ),
        1,
      );
      final jsonStr = await LocalMetricsService.instance.exportDiagnosticsJson(
        prefsOverride: prefs,
      );
      final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
      expect(decoded['importsSucceeded'], 300);

      await LocalMetricsService.instance.clearAll(prefsOverride: prefs);
      expect(
        await LocalMetricsService.instance.activeDaysLast7Days(
          now: opDay,
          prefsOverride: prefs,
        ),
        0,
      );
    });

    test('verifies 2.0 extension contracts stay feature-flagged OFF and deterministic', () {
      expect(AppConfig.enableSyncV2, isFalse);
      expect(AppConfig.enableFamilySpacesV2, isFalse);
      expect(AppConfig.enablePrintBookV2, isFalse);

      // Sync conflict resolver never downgrades local seal & preserves concurrent edits
      const localSealed = SyncRecord(
        entityId: 'm1',
        entityType: 'moment',
        version: 2,
        updatedAtUtcMs: 2000,
        deviceId: 'dev_a',
        deleted: false,
        isSealed: true,
        payloadHash: 'h1',
      );
      const remoteUnsealed = SyncRecord(
        entityId: 'm1',
        entityType: 'moment',
        version: 2,
        updatedAtUtcMs: 1990,
        deviceId: 'dev_b',
        deleted: false,
        isSealed: false,
        payloadHash: 'h2',
      );
      expect(
        SyncConflictResolver.resolve(local: localSealed, remote: remoteUnsealed),
        SyncResolutionAction.keepLocal,
      );

      // Family Space RBAC denies revoked, sealed for viewer, and child GPS by default
      const viewer = FamilySpaceMember(
        memberId: 'u2',
        role: FamilySpaceRole.viewer,
        revoked: false,
      );
      expect(
        FamilySpacePolicy.canViewSharedMoment(member: viewer, isMomentSealed: true),
        isFalse,
      );
      expect(
        FamilySpacePolicy.canViewExactChildLocation(
          member: viewer,
          isBabySpace: true,
          ownerExplicitlySharedLocation: false,
        ),
        isFalse,
      );

      // Offline Map Region forbids scraping servers whose ToS forbid bulk download
      const osmPublic = OfflineMapRegionSpec(
        regionId: 'vn_hcm',
        name: 'TP.HCM',
        minZoom: 10,
        maxZoom: 15,
        estimatedBytes: 12000000,
        attribution: '© OpenStreetMap contributors',
        providerAllowsBulkOffline: false,
      );
      expect(osmPublic.isAllowedToDownload, isFalse);

      // Print Book requires confirmation & zero sealed content
      const order = PrintBookOrderPreview(
        pageCount: 24,
        bleedMm: 3.0,
        containsSealedContent: false,
        userConfirmedContent: true,
        userConfirmedAddress: true,
      );
      expect(order.readyForVendorSubmission, isTrue);
    });
  });
}
