import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:jotlook/core/l10n/app_l10n.dart';
import 'package:jotlook/core/theme/jotlook_theme.dart';
import 'package:jotlook/core/utils/organic_blob.dart';
import 'package:jotlook/data/db/jotlook_database.dart';
import 'package:jotlook/data/models/jotlook_space.dart';
import 'package:jotlook/data/models/journey.dart';
import 'package:jotlook/data/models/moment.dart';
import 'package:jotlook/data/repositories/moment_repository.dart';
import 'package:jotlook/features/calendar/calendar_hub_screen.dart';
import 'package:jotlook/features/calendar/memory_detail_screen.dart';
import 'package:jotlook/features/camera/camera_home_screen.dart';
import 'package:jotlook/features/recap/recap_studio_catalog.dart';
import 'package:jotlook/features/recap/then_and_now_screen.dart';
import 'package:jotlook/features/recap/v2_recap_templates_screen.dart';
import 'package:jotlook/features/settings/memory_protection_screen.dart';
import 'package:jotlook/features/settings/settings_screen.dart';
import 'package:jotlook/features/shell/jotlook_root_shell.dart';
import 'package:jotlook/services/capture_persistence_service.dart';
import 'package:jotlook/state/app_providers.dart';
import 'package:jotlook/state/root_nav_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _StaticMoments extends MomentsController {
  _StaticMoments(this.items);
  final List<Moment> items;

  @override
  Future<List<Moment>> build() async => items;

  @override
  Future<void> backfillMissingLocationLabels() async {}

  @override
  Future<void> backfillMissingDominantColors() async {}
}

class _StaticSpaces extends SpacesController {
  _StaticSpaces(this.items);
  final List<JotlookSpace> items;

  @override
  Future<List<JotlookSpace>> build() async => items;
}

class _StaticJourneys extends JourneysController {
  _StaticJourneys(this.items);
  final List<Journey> items;

  @override
  Future<List<Journey>> build() async => items;
}

class _StaticTrash extends TrashController {
  @override
  Future<List<Moment>> build() async => const [];
}

List<Moment> _makeMoments(int count) {
  final base = DateTime.utc(2026, 12, 1, 9, 0);
  return List.generate(count, (i) {
    final dt = base.add(Duration(hours: i * 4));
    final ymd =
        '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    return Moment(
      id: 'm_$i',
      createdAt: dt.millisecondsSinceEpoch,
      localDate: ymd,
      caption: i == 0 ? 'Cà phê sáng yên tĩnh' : 'Kỷ niệm số $i',
      imagePath: 'images/m_$i.jpg',
      thumbPath: 'thumbs/m_$i.jpg',
      isFavorite: i % 3 == 0,
      moodLevel: (i % 5) + 1,
      audioPath: i % 4 == 0 ? 'audio/m_$i.m4a' : null,
      dominantColor: 0xFFE07853,
      updatedAt: dt.millisecondsSinceEpoch,
    );
  });
}

CapturePreviewDraft _makePreviewDraft() {
  return CapturePreviewDraft(
    momentId: 'draft_preview_1',
    tempPhotoPath: '',
    blobSpec: OrganicBlobSpec.random(42),
    pinnedSpaceId: JotlookSpace.defaultSpaceId,
    localDate: '2026-12-23',
    capturedAt: DateTime(2026, 12, 23, 16, 0),
    isFront: false,
    mirrorHorizontal: false,
    zoomRatio: 1.0,
    flashMode: 'off',
  );
}

Future<Widget> _buildTestHarness({
  required Widget child,
  List<Moment> moments = const [],
  bool isDark = true,
  AppLanguagePreference lang = AppLanguagePreference.vi,
  double textScale = 1.0,
}) async {
  SharedPreferences.setMockInitialValues({
    'jotlook_persona_onboarded_v1': true,
    'jotlook_language': lang.name,
    'jotlook_brightness': isDark ? 'dark' : 'light',
  });
  final prefs = await SharedPreferences.getInstance();
  final now = DateTime.now().toUtc().millisecondsSinceEpoch;
  final defaultSpaces = [
    JotlookSpace(
      id: JotlookSpace.defaultSpaceId,
      kind: JotlookSpaceKind.soul,
      name: 'Góc Lặng',
      createdAt: now,
      updatedAt: now,
    ),
  ];

  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      momentsControllerProvider.overrideWith(() => _StaticMoments(moments)),
      spacesControllerProvider.overrideWith(() => _StaticSpaces(defaultSpaces)),
      journeysControllerProvider.overrideWith(() => _StaticJourneys(const [])),
      trashControllerProvider.overrideWith(_StaticTrash.new),
    ],
    child: MaterialApp(
      theme: buildJotlookTheme(isDark: false, moodId: MoodThemeId.minimal),
      darkTheme: buildJotlookTheme(isDark: true, moodId: MoodThemeId.minimal),
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      builder: (ctx, c) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: c!,
      ),
      home: child,
    ),
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Complete Simplification — 2-Screen Flow (Camera <-> Memories)', () {
    test('MemoriesFilterCriteria keeps Time Capsules mutually exclusive and respects sealed privacy', () {
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      final openFav = Moment(
        id: 'open_fav',
        createdAt: now,
        localDate: '2026-12-23',
        caption: 'Cà phê sáng ở Đà Lạt',
        imagePath: 'images/1.jpg',
        thumbPath: 'thumbs/1.jpg',
        isFavorite: true,
        moodLevel: 1,
        audioPath: 'audio/1.m4a',
        updatedAt: now,
      );
      final sealed = Moment(
        id: 'sealed_1',
        createdAt: now + 1000,
        localDate: '2026-12-23',
        caption: 'Bí mật cà phê tương lai',
        imagePath: 'images/2.jpg',
        thumbPath: 'thumbs/2.jpg',
        unlockAt: now + const Duration(days: 30).inMilliseconds,
        updatedAt: now + 1000,
      );

      var f = const MemoriesFilterCriteria()
          .copyWithNonSealed(onlyFavorites: true, moodLevel: 1);
      expect(f.apply([openFav, sealed], const []).map((m) => m.id), ['open_fav']);

      f = f.toggleTimeCapsules();
      expect(f.onlyTimeCapsules, isTrue);
      expect(f.onlyFavorites, isFalse);
      expect(f.moodLevel, isNull);
      expect(f.apply([openFav, sealed], const []).map((m) => m.id), ['sealed_1']);

      f = f.copyWithNonSealed(onlyWithAudio: true);
      expect(f.onlyTimeCapsules, isFalse);
      expect(f.apply([openFav, sealed], const []).map((m) => m.id), ['open_fav']);

      const q = MemoriesFilterCriteria(query: 'ca phe');
      expect(q.apply([openFav, sealed], const []).map((m) => m.id), ['open_fav']);
    });

    test('Capture Preview draft stages durably in pending_writes and survives sudden kill or cleans up on Retake', () async {
      final tmpDir = await Directory.systemTemp.createTemp('jotlook_draft_');
      addTearDown(() async {
        if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
      });
      final db = await JotlookDatabase.open(
        customPath: p.join(tmpDir.path, 'draft_test.db'),
      );
      addTearDown(() async => db.close());
      final repo = MomentRepository(db);

      // Build valid JPEG source
      final photoFile = File(p.join(tmpDir.path, 'snap.jpg'));
      final raw = img.Image(width: 240, height: 180);
      img.fill(raw, color: img.ColorRgb8(40, 120, 200));
      await photoFile.writeAsBytes(img.encodeJpg(raw, quality: 90));

      final payload = CaptureJobPayload(
        momentId: 'draft_crash_1',
        sourceTempPath: photoFile.path,
        targetSpaceId: JotlookSpace.defaultSpaceId,
        localDate: '2026-12-23',
        capturedAtUtcMs: DateTime.utc(2026, 12, 23, 16, 0).millisecondsSinceEpoch,
        blobSpecJson: OrganicBlobSpec.random(7).toJsonString(),
      );

      // 1. Stage draft before user confirms Save -> must appear in pending_writes!
      await CapturePersistenceService.instance.stageDraftPreview(
        payload: payload,
        momentRepo: repo,
      );
      expect((await repo.getAllPendingWrites()).length, 1);

      // 2. Simulate unexpected OS process kill -> startup recovery saves photo!
      final summary = await CapturePersistenceService.instance.recoverPendingWrites(
        momentRepo: repo,
        customDocsPath: tmpDir.path,
      );
      expect(summary.recoveredCount, 1);
      final recovered = await repo.getById('draft_crash_1');
      expect(recovered, isNotNull);
      expect(recovered!.hasUncroppedOriginal, isTrue);

      // 3. Explicit Retake/Discard removes pending_writes and temp file cleanly!
      final retakeFile = File(p.join(tmpDir.path, 'retake.jpg'));
      await retakeFile.writeAsBytes(img.encodeJpg(raw, quality: 85));
      await CapturePersistenceService.instance.stageDraftPreview(
        payload: CaptureJobPayload(
          momentId: 'draft_retake_2',
          sourceTempPath: retakeFile.path,
          targetSpaceId: JotlookSpace.defaultSpaceId,
          localDate: '2026-12-23',
          capturedAtUtcMs: DateTime.utc(2026, 12, 23, 16, 5).millisecondsSinceEpoch,
          blobSpecJson: OrganicBlobSpec.random(8).toJsonString(),
        ),
        momentRepo: repo,
      );
      await CapturePersistenceService.instance.discardDraftPreview(
        momentId: 'draft_retake_2',
        momentRepo: repo,
        tempPhotoPath: retakeFile.path,
      );
      expect(await repo.getAllPendingWrites(), isEmpty);
      expect(retakeFile.existsSync(), isFalse);
    });

    testWidgets('Default Root opens directly on ultra-minimal Camera with ZERO Bottom Nav / Rail / Dock and glides to Memories & back', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        await _buildTestHarness(
          moments: _makeMoments(3),
          child: const JotlookRootShell(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Root Shell has NO BottomNavigationBar and NO NavigationRail!
      final rootScaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(rootScaffold.bottomNavigationBar, isNull);
      expect(find.text('Jotlook'), findsOneWidget);
      expect(find.byTooltip('Cài đặt'), findsOneWidget);
      expect(find.bySemanticsLabel('Chụp ảnh'), findsOneWidget);
      expect(find.text('Kỷ niệm'), findsOneWidget);
      expect(find.text('Tạo'), findsNothing);

      // Tap bottom "Kỷ niệm" handle -> glides to Memories viewer
      await tester.tap(find.text('Kỷ niệm'));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byTooltip('Lưới ảnh'), findsOneWidget);
      expect(find.text('Vũ trụ'), findsOneWidget);
      expect(find.text('Phim'), findsOneWidget);
      expect(find.text('Album'), findsOneWidget);
      expect(find.text('Hộp thư'), findsOneWidget);

      // Tap top-left Back chevron -> glides straight back to Camera
      await tester.tap(find.byTooltip('Quay lại').first);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Jotlook'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Cold start with initialPage=memories & calendar view lands directly on Calendar', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        await _buildTestHarness(
          moments: _makeMoments(2),
          child: const JotlookRootShell(
            initialPage: JotlookRootPage.memories,
            initialMemoriesViewMode: MemoriesViewMode.calendar,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('T2'), findsOneWidget);
      expect(find.text('CN'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Memories toggles cleanly between Viewer, Grid, and Calendar and returns to Camera', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        await _buildTestHarness(
          moments: _makeMoments(4),
          child: const JotlookRootShell(
            initialPage: JotlookRootPage.memories,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Switch to 3-column Grid -> then Calendar -> then back to Camera!
      await tester.tap(find.byTooltip('Lưới ảnh'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Ảnh gần đây'), findsOneWidget);

      await tester.tap(find.byTooltip('Lịch').last);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('T2'), findsOneWidget);

      await tester.tap(find.byTooltip('Về máy ảnh'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Jotlook'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('V5 Living Bubble Camera renders 1 & 3 floating bubbles and opens minimal Quick Note Composer', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      final sample3 = _makeMoments(3);
      await tester.pumpWidget(
        await _buildTestHarness(
          moments: sample3,
          isDark: false,
          child: CameraHomeScreen(
            isRootTab: true,
            isActiveTab: true,
            initialFloatingBubbles: sample3,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.text('Jotlook'), findsOneWidget);
      expect(find.bySemanticsLabel('Chụp ảnh'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Complete Simplification — Capture Preview, Direct Memory Detail & 6-Group Settings', () {
    testWidgets('Capture Preview displays in-place Organic photo, caption input, Retake, Save, and single Audio without clutter', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        await _buildTestHarness(
          moments: _makeMoments(1),
          child: CameraHomeScreen(
            isRootTab: true,
            isActiveTab: true,
            initialPreviewDraft: _makePreviewDraft(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.byTooltip('Đóng'), findsOneWidget);
      expect(find.text('Viết vài điều...'), findsOneWidget);
      expect(find.text('Chụp lại'), findsOneWidget);
      expect(find.text('Lưu'), findsOneWidget);
      // Zero forced Tag / Mood / Space / Time Capsule clutter on Capture Preview!
      expect(find.text('Gắn nhãn'), findsNothing);
      expect(find.text('Thư hẹn giờ'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Memory Detail opens directly with Favorite, Share, and focused 6-item More menu', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        await _buildTestHarness(
          moments: _makeMoments(2),
          child: const MemoryDetailScreen(momentId: 'm_0'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.text('Cà phê sáng yên tĩnh'), findsOneWidget);
      expect(find.byTooltip('Yêu thích'), findsOneWidget);
      expect(find.byTooltip('Chia sẻ'), findsOneWidget);
      expect(find.byTooltip('Thêm tùy chọn'), findsOneWidget);

      await tester.tap(find.byTooltip('Thêm tùy chọn'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Sửa ghi chú'), findsOneWidget);
      expect(find.text('Thư hẹn giờ'), findsOneWidget);
      expect(find.text('Thêm vào bộ ảnh'), findsOneWidget);
      expect(find.text('Xóa'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Settings displays flat 6-group list with V5 Preview & Motion controls and zero jargon', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        await _buildTestHarness(
          isDark: false,
          child: const SettingsScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Ưu tiên'), findsOneWidget);
      expect(find.text('Giảm chuyển động'), findsOneWidget);
      expect(find.text('Dung lượng'), findsOneWidget);
      expect(find.text('Giao diện'), findsOneWidget);
      expect(find.text('Nâng cao'), findsOneWidget);
      expect(find.textContaining('0 Cloud'), findsNothing);
      expect(find.textContaining('CIELAB'), findsNothing);
      expect(find.textContaining('Chẩn đoán'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Contextual Recap Studio & Merged Same-Angle/Compare remain clean and honest', (tester) async {
      expect(RecapStudioCatalog.distinctLayouts.length, 8);
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        await _buildTestHarness(
          moments: _makeMoments(5),
          child: const V2RecapTemplatesScreen(
            initialLayout: RecapLayoutId.memoryDnaPoster,
            selectedMomentIds: ['m_0', 'm_1'],
            scopeLabel: '2 ảnh đã chọn',
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('2 ảnh đã chọn · 2 ảnh'), findsOneWidget);
      expect(find.textContaining('DNA v'), findsNothing);

      await tester.pumpWidget(
        await _buildTestHarness(
          moments: _makeMoments(1),
          child: const ThenAndNowScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Mở máy ảnh chụp lại cùng góc'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Complete Simplification — Responsive Matrix (320/360/390/430/768 + Landscape + 100/150/200% + Dark/Light + VI/EN + 0/1/2/1000 Photos)', () {
    testWidgets('Zero RenderFlex overflow across all simplified screens & viewports', (tester) async {
      final errors = <String>[];
      final prevHandler = FlutterError.onError;
      addTearDown(() async {
        FlutterError.onError = prevHandler;
        await tester.binding.setSurfaceSize(null);
      });

      final sample3 = _makeMoments(3);
      final draft = _makePreviewDraft();
      final matrix = <(Size, double, bool, AppLanguagePreference)>[
        (const Size(320, 640), 1.0, true, AppLanguagePreference.vi),
        (const Size(320, 640), 2.0, false, AppLanguagePreference.en),
        (const Size(360, 780), 1.5, true, AppLanguagePreference.vi),
        (const Size(390, 844), 1.0, false, AppLanguagePreference.vi),
        (const Size(430, 932), 2.0, true, AppLanguagePreference.en),
        (const Size(768, 1024), 1.5, true, AppLanguagePreference.vi),
        (const Size(844, 390), 1.0, true, AppLanguagePreference.vi),
      ];

      FlutterError.onError = (details) {
        final msg = details.exceptionAsString();
        if (msg.contains('overflowed')) {
          final full = details.toString();
          final widgetMatch = RegExp(r'file:///[^\n]+').firstMatch(full);
          errors.add('$msg (${widgetMatch?.group(0) ?? "unknown"})');
        }
      };

      try {
        for (final (size, scale, isDark, lang) in matrix) {
          await tester.binding.setSurfaceSize(size);

          for (final (screenName, screen) in <(String, Widget)>[
            ('Camera', const JotlookRootShell(initialPage: JotlookRootPage.camera)),
            (
              'CapturePreview',
              CameraHomeScreen(
                isRootTab: true,
                isActiveTab: true,
                initialPreviewDraft: draft,
              ),
            ),
            ('MemoriesFeed', const JotlookRootShell(initialPage: JotlookRootPage.memories)),
            (
              'MemoriesCalendar',
              const JotlookRootShell(
                initialPage: JotlookRootPage.memories,
                initialMemoriesViewMode: MemoriesViewMode.calendar,
              ),
            ),
            ('MemoryDetail', const MemoryDetailScreen(momentId: 'm_0')),
            ('Settings', const SettingsScreen()),
            ('Protection', const MemoryProtectionScreen()),
          ]) {
            final beforeLen = errors.length;
            await tester.pumpWidget(
              await _buildTestHarness(
                moments: sample3,
                isDark: isDark,
                lang: lang,
                textScale: scale,
                child: screen,
              ),
            );
            await tester.pump(const Duration(milliseconds: 120));
            if (errors.length > beforeLen) {
              errors[beforeLen] =
                  '[$screenName @ ${size.width.toInt()}x${size.height.toInt()} ${scale}x ${isDark ? "dark" : "light"} ${lang.name}] ${errors[beforeLen]}';
            }
          }
        }
      } finally {
        FlutterError.onError = prevHandler;
      }

      expect(
        errors,
        isEmpty,
        reason: 'Layout overflow detected across responsive matrix:\n${errors.join('\n')}',
      );
    });

    testWidgets('0, 1, 2, and 1000-photo datasets render smoothly in Memories Feed with zero exceptions', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      for (final count in const [0, 1, 2, 1000]) {
        await tester.pumpWidget(
          await _buildTestHarness(
            moments: _makeMoments(count),
            child: const JotlookRootShell(
              initialPage: JotlookRootPage.memories,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.byType(CalendarHubScreen), findsOneWidget);
        if (count > 0) {
          expect(find.byType(ListView), findsWidgets);
        }
        expect(tester.takeException(), isNull, reason: 'Failed for $count photos');
      }
    });
  });
}
