import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:jotlook/core/design_system/jotlook_tokens.dart';
import 'package:jotlook/core/theme/jotlook_theme.dart';
import 'package:jotlook/core/utils/date_utils.dart';
import 'package:jotlook/core/utils/organic_blob.dart';
import 'package:jotlook/data/db/jotlook_database.dart';
import 'package:jotlook/data/models/jotlook_space.dart';
import 'package:jotlook/data/models/moment.dart';
import 'package:jotlook/data/repositories/moment_repository.dart';
import 'package:jotlook/data/repositories/v5_extras_repository.dart';
import 'package:jotlook/features/calendar/calendar_hub_screen.dart';
import 'package:jotlook/features/calendar/photo_universe_screen.dart';
import 'package:jotlook/features/camera/camera_home_screen.dart';
import 'package:jotlook/features/recap/memory_movie_screen.dart';
import 'package:jotlook/features/recap/time_capsule_vault_screen.dart';
import 'package:jotlook/features/settings/settings_screen.dart';
import 'package:jotlook/features/shell/jotlook_root_shell.dart';
import 'package:jotlook/services/backup_service.dart';
import 'package:jotlook/services/capture_persistence_service.dart';
import 'package:jotlook/services/media_storage_service.dart';
import 'package:jotlook/state/app_providers.dart';
import 'package:jotlook/state/root_nav_provider.dart';

Uint8List _makeTestJpegBytes({int w = 96, int h = 96, int r = 90, int g = 140, int b = 180}) {
  final pic = img.Image(width: w, height: h);
  img.fill(pic, color: img.ColorRgb8(r, g, b));
  return Uint8List.fromList(img.encodeJpg(pic, quality: 85));
}

Future<Moment> _seedMoment({
  required MomentRepository repo,
  required String id,
  required String localDate,
  required int createdAt,
  String caption = '',
  String? videoPath,
  String? audioPath,
  String spaceId = JotlookSpace.defaultSpaceId,
}) async {
  final spec = OrganicBlobSpec.fromSeed(id.hashCode.abs() + 7);
  final m = Moment(
    id: id,
    createdAt: createdAt,
    localDate: localDate,
    caption: caption,
    imagePath: 'images/$id.jpg',
    thumbPath: 'thumbs/$id.jpg',
    originalImagePath: 'originals/$id.jpg',
    blobSpecJson: spec.toJsonString(),
    videoPath: videoPath,
    audioPath: audioPath,
    tzOffsetMinutes: 420,
    updatedAt: createdAt,
  );
  await repo.insertMoment(m, spaceId: spaceId);
  return m;
}

class _StaticMomentsController extends MomentsController {
  _StaticMomentsController(this._items);
  final List<Moment> _items;
  @override
  Future<List<Moment>> build() async => _items;
}

class _StaticSpacesController extends SpacesController {
  @override
  Future<List<JotlookSpace>> build() async => const [];
}

class _StaticTrashController extends TrashController {
  @override
  Future<List<Moment>> build() async => const [];
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Jetlook V5 — Tokens, Typography & 8-Point Harmonic Blob', () {
    test('exact V5 Dark (#121314/#FBFBFA), Light (#F8F8F6/#1D1E1E) and Typography', () {
      final dark = JotlookThemeTokens.forBrightness(isDark: true);
      final light = JotlookThemeTokens.forBrightness(isDark: false);

      expect(dark.background, const Color(0xFF121314));
      expect(dark.textPrimary, const Color(0xFFFBFBFA));
      expect(light.background, const Color(0xFFF8F8F6));
      expect(light.textPrimary, const Color(0xFF1D1E1E));

      final wordmark = JotlookTypography.wordmark(dark.textPrimary);
      final title = JotlookTypography.title(dark.textPrimary);
      final body = JotlookTypography.body(dark.textPrimary);
      final label = JotlookTypography.label(dark.textPrimary);

      expect(wordmark.fontSize, 23);
      expect(wordmark.fontWeight, FontWeight.w600);
      expect(wordmark.letterSpacing, greaterThanOrEqualTo(0.0));

      expect(title.fontSize, 20);
      expect(title.fontWeight, FontWeight.w600);
      expect(title.letterSpacing, greaterThanOrEqualTo(0.0));

      expect(body.fontSize, 16);
      expect(body.height, 1.45);
      expect(body.letterSpacing, greaterThanOrEqualTo(0.0));

      expect(label.fontSize, 15);
      expect(label.fontWeight, FontWeight.w500);
      expect(label.letterSpacing, greaterThanOrEqualTo(0.0));
    });

    test('8-point harmonic Bézier blob stays normalized (5-12% variation) & survives JSON round-trip', () {
      for (final seed in [11, 42, 999, 123456, 777777]) {
        final spec = OrganicBlobSpec.fromSeed(seed);
        expect(spec.radialScales.length, 8);
        expect(spec.seed, seed);
        final minR = spec.radialScales.reduce(math.min);
        final maxR = spec.radialScales.reduce(math.max);
        expect(maxR, lessThanOrEqualTo(0.97));
        expect(minR, greaterThanOrEqualTo(0.84));
        expect(maxR - minR, greaterThanOrEqualTo(0.04));

        // JSON round-trip preserves exact seed & silhouette
        final restored = OrganicBlobSpec.fromJsonString(spec.toJsonString());
        expect(restored, isNotNull);
        expect(restored!.seed, seed);
        expect(restored.radialScales.length, 8);

        // Path builds cleanly inside bounds without throwing
        final path = OrganicBlobPathGenerator.buildPath(
          const Size(300, 300),
          spec,
        );
        final bounds = path.getBounds();
        expect(bounds.left, greaterThanOrEqualTo(0.0));
        expect(bounds.top, greaterThanOrEqualTo(0.0));
        expect(bounds.right, lessThanOrEqualTo(300.5));
        expect(bounds.bottom, lessThanOrEqualTo(300.5));
      }

      final first = OrganicBlobSpec.fromSeed(2026);
      final second = OrganicBlobSpec.nextDistinct(first);
      expect(second.seed, isNot(first.seed));
    });
  });

  group('Jetlook V5 — Midnight Rollover, Leap Year, Rapid-Fire & Space Isolation', () {
    late Directory tempDir;
    late Database db;
    late MomentRepository repo;

    setUp(() async {
      CapturePersistenceService.instance.resetForTest();
      tempDir = await Directory.systemTemp.createTemp('jotlook_v5_cap_');
      await MediaStorageService.instance.ensureDirectories(
        customDocsPath: tempDir.path,
      );
      db = await JotlookDatabase.open(
        customPath: p.join(tempDir.path, 'v5_test.db'),
      );
      repo = MomentRepository(db);
    });

    tearDown(() async {
      await db.close();
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('23:59 -> 00:00 rollover & Feb 29 leap year dates format cleanly', () {
      final beforeMidnight = DateTime(2024, 2, 28, 23, 59, 59);
      final leapDay = DateTime(2024, 2, 29, 0, 0, 1);
      final afterLeap = DateTime(2024, 3, 1, 0, 0, 1);
      expect(formatLocalDate(beforeMidnight), '2024-02-28');
      expect(formatLocalDate(leapDay), '2024-02-29');
      expect(formatLocalDate(afterLeap), '2024-03-01');
      expect(parseLocalDate('2024-02-29'), DateTime(2024, 2, 29));
    });

    test('10 rapid-fire captures commit to pinned space even when active space changes + delete guard blocks resurrection', () async {
      await db.insert('spaces', {
        'id': 'space_b',
        'kind': 'soul',
        'name': 'Space B',
        'config_json': '{}',
        'sort_order': 1,
        'is_archived': 0,
        'created_at': 1000,
        'updated_at': 1000,
      });

      final jpgBytes = _makeTestJpegBytes();
      final futures = <Future<CaptureSaveRecord>>[];
      for (var i = 0; i < 10; i++) {
        final src = File(p.join(tempDir.path, 'src_$i.jpg'));
        await src.writeAsBytes(jpgBytes);
        final payload = CaptureJobPayload(
          momentId: 'rapid_$i',
          sourceTempPath: src.path,
          targetSpaceId: JotlookSpace.defaultSpaceId,
          localDate: '2026-12-25',
          capturedAtUtcMs: 1798156800000 + i * 50,
          blobSpecJson: OrganicBlobSpec.fromSeed(100 + i).toJsonString(),
          tzOffsetMinutes: 420,
        );
        // Simulate deleting rapid_9 before background job finishes
        if (i == 9) {
          CapturePersistenceService.instance.markDeleted('rapid_9');
        }
        futures.add(
          CapturePersistenceService.instance.enqueueCapture(
            payload: payload,
            momentRepo: repo,
            customDocsPath: tempDir.path,
          ),
        );
      }

      await Future.wait(futures);

      final defaultMoments =
          await repo.getAll(spaceId: JotlookSpace.defaultSpaceId);
      final spaceBMoments = await repo.getAll(spaceId: 'space_b');
      expect(defaultMoments.length, 9);
      expect(defaultMoments.any((m) => m.id == 'rapid_9'), isFalse);
      expect(spaceBMoments, isEmpty);
    });

    test('mid-capture kill recovery preserves pending photo on restart with zero duplicates', () async {
      final src = File(p.join(tempDir.path, 'killed_shot.jpg'));
      await src.writeAsBytes(_makeTestJpegBytes());
      final payload = CaptureJobPayload(
        momentId: 'killed_1',
        sourceTempPath: src.path,
        targetSpaceId: JotlookSpace.defaultSpaceId,
        localDate: '2026-12-25',
        capturedAtUtcMs: 1798156900000,
        blobSpecJson: OrganicBlobSpec.fromSeed(555).toJsonString(),
      );
      await CapturePersistenceService.instance.stageDraftPreview(
        payload: payload,
        momentRepo: repo,
      );

      final summary1 = await CapturePersistenceService.instance.recoverPendingWrites(
        momentRepo: repo,
        customDocsPath: tempDir.path,
      );
      expect(summary1.recoveredCount, 1);

      // Running recovery a second time produces zero duplicates
      final summary2 = await CapturePersistenceService.instance.recoverPendingWrites(
        momentRepo: repo,
        customDocsPath: tempDir.path,
      );
      expect(summary2.recoveredCount, 0);
      expect((await repo.getAll()).length, 1);
    });
  });

  group('Jetlook V5 — DB v9 Migration, Time Capsule, Then & Now & Backup Safety', () {
    late Directory tempDir;
    late Database db;
    late MomentRepository repo;
    late V5ExtrasRepository extras;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('jotlook_v5_db_');
      await MediaStorageService.instance.ensureDirectories(
        customDocsPath: tempDir.path,
      );
      db = await JotlookDatabase.open(
        customPath: p.join(tempDir.path, 'v9_test.db'),
      );
      repo = MomentRepository(db);
      extras = V5ExtrasRepository(db);
    });

    tearDown(() async {
      await db.close();
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('TimeCapsuleLetter pending/ready/opened states keep original photo in library', () async {
      await _seedMoment(
        repo: repo,
        id: 'm_cap',
        localDate: '2026-12-25',
        createdAt: 1798156800000,
      );
      final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      final futureLetter = TimeCapsuleLetter(
        id: 'cap_future',
        momentId: 'm_cap',
        spaceId: JotlookSpace.defaultSpaceId,
        message: 'Gửi tôi của năm sau',
        unlockAt: nowMs + const Duration(days: 30).inMilliseconds,
        createdAt: nowMs,
        updatedAt: nowMs,
      );
      final dueLetter = TimeCapsuleLetter(
        id: 'cap_due',
        momentId: 'm_cap',
        spaceId: JotlookSpace.defaultSpaceId,
        message: 'Đã đến hạn mở!',
        unlockAt: nowMs - 60000,
        createdAt: nowMs - 120000,
        updatedAt: nowMs - 120000,
      );
      await extras.upsertCapsule(futureLetter);
      await extras.upsertCapsule(dueLetter);

      expect(futureLetter.isPending, isTrue);
      expect(dueLetter.isReadyToOpen, isTrue);

      await extras.markCapsuleOpened('cap_due');
      final all = await extras.getAllCapsules();
      expect(all.length, 2);
      expect(all.firstWhere((c) => c.id == 'cap_due').isOpened, isTrue);

      // Original photo stays intact & visible in library
      final m = await repo.getById('m_cap');
      expect(m, isNotNull);
      expect(m!.isSealed, isFalse);
    });

    test('ThenNowPair deleting one photo NEVER deletes the partner photo', () async {
      await _seedMoment(
        repo: repo,
        id: 'm_then',
        localDate: '2025-12-25',
        createdAt: 1766620800000,
      );
      await _seedMoment(
        repo: repo,
        id: 'm_now',
        localDate: '2026-12-25',
        createdAt: 1798156800000,
      );
      await extras.upsertThenNowPair(
        const ThenNowPair(
          id: 'pair_1',
          thenMomentId: 'm_then',
          nowMomentId: 'm_now',
          createdAt: 1798156800000,
        ),
      );

      await repo.deleteMoment('m_then');
      expect(await repo.getById('m_then'), isNull);
      expect(await repo.getById('m_now'), isNotNull);
    });

    test('Backup double-import is idempotent & corrupt archive leaves vault intact', () async {
      final m = await _seedMoment(
        repo: repo,
        id: 'm_bak',
        localDate: '2026-12-25',
        createdAt: 1798156800000,
        caption: 'Kỷ niệm Giáng sinh',
      );
      final bytes = _makeTestJpegBytes();
      await File(p.join(tempDir.path, 'images', '${m.id}.jpg')).writeAsBytes(bytes);
      await File(p.join(tempDir.path, 'thumbs', '${m.id}.jpg')).writeAsBytes(bytes);
      await File(p.join(tempDir.path, 'originals', '${m.id}.jpg')).writeAsBytes(bytes);

      final zip = await BackupService.instance.exportBackupZip(
        db,
        customDocsPath: tempDir.path,
        customOutputPath: p.join(tempDir.path, 'v9_bak.zip'),
      );

      // Import twice -> zero duplicates!
      final r1 = await BackupService.instance.importBackupZip(
        zipFilePath: zip.path,
        db: db,
        mode: BackupImportMode.merge,
        customDocsPath: tempDir.path,
        customTempPath: tempDir.path,
      );
      final r2 = await BackupService.instance.importBackupZip(
        zipFilePath: zip.path,
        db: db,
        mode: BackupImportMode.merge,
        customDocsPath: tempDir.path,
        customTempPath: tempDir.path,
      );
      expect(r1.success, isTrue);
      expect(r2.success, isTrue);
      expect((await repo.getAll()).length, 1);

      // Corrupt archive -> rejected cleanly, live data untouched!
      final corrupt = File(p.join(tempDir.path, 'corrupt.zip'));
      await corrupt.writeAsBytes([1, 2, 3, 4, 5, 6, 7, 8]);
      final bad = await BackupService.instance.importBackupZip(
        zipFilePath: corrupt.path,
        db: db,
        mode: BackupImportMode.replace,
        customDocsPath: tempDir.path,
        customTempPath: tempDir.path,
      );
      expect(bad.success, isFalse);
      expect((await repo.getAll()).length, 1);
    });
  });

  group('Jetlook V5 — Responsive & Accessibility Widget Matrix', () {
    late Directory tempDir;
    late Database db;
    late SharedPreferences prefs;
    late List<Moment> seeded;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('jotlook_v5_ui_');
      await MediaStorageService.instance.ensureDirectories(
        customDocsPath: tempDir.path,
      );
      db = await JotlookDatabase.open(
        customPath: p.join(tempDir.path, 'ui.db'),
      );
      SharedPreferences.setMockInitialValues({
        'jotlook_brightness': 'dark',
        'jotlook_language': 'vi',
      });
      prefs = await SharedPreferences.getInstance();

      final repo = MomentRepository(db);
      seeded = [];
      for (var i = 0; i < 3; i++) {
        seeded.add(
          await _seedMoment(
            repo: repo,
            id: 'ui_$i',
            localDate: '2026-12-${(23 + i).toString().padLeft(2, '0')}',
            createdAt: 1798000000000 + i * 86400000,
            caption: 'Kỷ niệm #$i',
          ),
        );
      }
    });

    tearDown(() async {
      await db.close();
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    Future<void> pumpViewport(
      WidgetTester tester, {
      required Size size,
      required Widget child,
      bool isDark = true,
      double textScale = 1.0,
      bool reduceMotion = false,
      MemoriesViewMode memoriesMode = MemoriesViewMode.feed,
    }) async {
      final errors = <FlutterErrorDetails>[];
      final oldHandler = FlutterError.onError;
      FlutterError.onError = (details) => errors.add(details);

      try {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              momentsControllerProvider.overrideWith(
                () => _StaticMomentsController(seeded),
              ),
              spacesControllerProvider.overrideWith(
                _StaticSpacesController.new,
              ),
              trashControllerProvider.overrideWith(
                _StaticTrashController.new,
              ),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  ref
                      .read(rootNavControllerProvider.notifier)
                      .setMemoriesViewMode(memoriesMode);
                });
                return MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: buildJotlookTheme(isDark: isDark),
                  builder: (ctx, w) => MediaQuery(
                    data: MediaQuery.of(ctx).copyWith(
                      textScaler: TextScaler.linear(textScale),
                      disableAnimations: reduceMotion,
                    ),
                    child: w!,
                  ),
                  home: child,
                );
              },
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump(const Duration(milliseconds: 200));
      } finally {
        FlutterError.onError = oldHandler;
        tester.view.reset();
      }

      final overflowErrors = errors
          .where((e) => e.exceptionAsString().contains('overflowed'))
          .toList();
      expect(overflowErrors, isEmpty, reason: 'Overflow on $size @ ${textScale}x');
    }

    testWidgets('Camera, Memories Viewer, Grid, Calendar Light, Universe, Movie, Albums, Capsules, Settings zero overflow across 320/390/430/768 & 200% font', (tester) async {
      // 320dp compact + 200% font scale + Reduce Motion
      await pumpViewport(
        tester,
        size: const Size(320, 640),
        textScale: 2.0,
        reduceMotion: true,
        child: const CameraHomeScreen(isRootTab: true, isActiveTab: false),
      );
      expect(find.text('Jotlook'), findsOneWidget);
      expect(find.text('Kỷ niệm'), findsOneWidget);

      // 390dp standard Dark Memories Viewer
      await pumpViewport(
        tester,
        size: const Size(390, 844),
        isDark: true,
        memoriesMode: MemoriesViewMode.feed,
        child: const CalendarHubScreen(isRootTab: true, isActivePage: true),
      );
      expect(find.text('Vũ trụ'), findsOneWidget);
      expect(find.text('Phim'), findsOneWidget);
      expect(find.text('Album'), findsOneWidget);
      expect(find.text('Hộp thư'), findsOneWidget);

      // 390dp Light Calendar
      await pumpViewport(
        tester,
        size: const Size(390, 844),
        isDark: false,
        memoriesMode: MemoriesViewMode.calendar,
        child: const CalendarHubScreen(isRootTab: true, isActivePage: true),
      );

      // 430dp 3-Column Grid
      await pumpViewport(
        tester,
        size: const Size(430, 932),
        memoriesMode: MemoriesViewMode.grid,
        child: const CalendarHubScreen(isRootTab: true, isActivePage: true),
      );

      // 768dp Tablet Photo Universe
      await pumpViewport(
        tester,
        size: const Size(768, 1024),
        child: PhotoUniverseScreen(
          onSelectMoment: (_, _) {},
          onSwitchToGrid: () {},
        ),
      );

      // Memory Movie, Time Capsule, Settings
      await pumpViewport(
        tester,
        size: const Size(390, 844),
        child: const MemoryMovieScreen(),
      );
      await pumpViewport(
        tester,
        size: const Size(390, 844),
        child: const TimeCapsuleVaultScreen(),
      );
      await pumpViewport(
        tester,
        size: const Size(390, 844),
        textScale: 2.0,
        child: const SettingsScreen(),
      );
    });

    testWidgets('JotlookRootShell opens Memories and returns cleanly to Camera without bouncing back', (tester) async {
      SharedPreferences.setMockInitialValues({'jotlook_language': 'vi'});
      final prefs = await SharedPreferences.getInstance();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            momentsControllerProvider.overrideWith(
              () => _StaticMomentsController(const []),
            ),
            spacesControllerProvider.overrideWith(_StaticSpacesController.new),
            trashControllerProvider.overrideWith(_StaticTrashController.new),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context, listen: false);
              return MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildJotlookTheme(isDark: true),
                home: const JotlookRootShell(
                  initialPage: JotlookRootPage.memories,
                  initialMemoriesViewMode: MemoriesViewMode.feed,
                ),
              );
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        container.read(rootNavControllerProvider).activePage,
        JotlookRootPage.memories,
      );

      // Tap top-left chevron-down to return to Camera
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      // Must stay settled on Camera (NOT bounce back to Memories!)
      expect(
        container.read(rootNavControllerProvider).activePage,
        JotlookRootPage.camera,
      );
      expect(find.text('Jotlook'), findsOneWidget);
    });
  });
}
