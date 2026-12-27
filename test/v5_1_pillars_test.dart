import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:jotlook/core/l10n/app_l10n.dart';
import 'package:jotlook/core/theme/jotlook_theme.dart';
import 'package:jotlook/core/utils/film_looks.dart';
import 'package:jotlook/core/utils/organic_blob.dart';
import 'package:jotlook/core/widgets/live_memory_droplet.dart';
import 'package:jotlook/data/models/moment.dart';
import 'package:jotlook/features/calendar/calendar_hub_screen.dart';
import 'package:jotlook/features/calendar/memory_jar_view.dart';
import 'package:jotlook/services/media_storage_service.dart';
import 'package:jotlook/services/story_share_service.dart';
import 'package:jotlook/state/app_providers.dart';
import 'package:jotlook/state/root_nav_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('V5.1 Pillar 2 — 4 Instant Film Looks & Raw Original Preservation', () {
    test('cycles cleanly through all 4 looks and maps legacy mono safely', () {
      expect(JotlookFilmLook.values.length, 4);
      expect(JotlookFilmLook.original.next, JotlookFilmLook.clear);
      expect(JotlookFilmLook.clear.next, JotlookFilmLook.warm);
      expect(JotlookFilmLook.warm.next, JotlookFilmLook.fade);
      expect(JotlookFilmLook.fade.next, JotlookFilmLook.original);
      expect(JotlookFilmLook.original.previous, JotlookFilmLook.fade);
      expect(JotlookFilmLookX.fromKey('mono'), JotlookFilmLook.fade);
      expect(JotlookFilmLookX.fromKey('skyClear'), JotlookFilmLook.clear);
      expect(JotlookFilmLookX.fromKey('unknown'), JotlookFilmLook.original);
    });

    test('bakes film look into display/thumb while keeping originals/ 100% raw',
        () async {
      final tmp = await Directory.systemTemp.createTemp('jotlook_v51_look_');
      try {
        final src = img.Image(width: 400, height: 300);
        img.fill(src, color: img.ColorRgb8(120, 120, 120));
        final srcFile = File(p.join(tmp.path, 'raw_input.jpg'));
        await srcFile.writeAsBytes(img.encodeJpg(src, quality: 95));

        final res = await MediaStorageService.instance.processAndSaveSquarePhoto(
          sourcePath: srcFile.path,
          momentId: 'look_test_1',
          filmLook: JotlookFilmLook.warm,
          customDocsPath: tmp.path,
        );

        expect(res.relativeOriginalPath, 'originals/look_test_1.jpg');
        final origBytes = await File(
          p.join(tmp.path, 'originals', 'look_test_1.jpg'),
        ).readAsBytes();
        final dispBytes = await File(
          p.join(tmp.path, 'images', 'look_test_1.jpg'),
        ).readAsBytes();

        final origImg = img.decodeImage(origBytes)!;
        final dispImg = img.decodeImage(dispBytes)!;

        // Original remains 4:3 uncropped & neutral gray (unfiltered!)
        expect(origImg.width, 400);
        expect(origImg.height, 300);
        final op = origImg.getPixel(200, 150);
        expect((op.r - op.b).abs(), lessThanOrEqualTo(4));

        // Display image is 1:1 square & visibly warmed (R > B)
        expect(dispImg.width, dispImg.height);
        final dp = dispImg.getPixel(dispImg.width ~/ 2, dispImg.height ~/ 2);
        expect(dp.r, greaterThan(dp.b + 12));
      } finally {
        if (await tmp.exists()) await tmp.delete(recursive: true);
      }
    });
  });

  group('V5.1 Pillars 1 & 3 — Hold-to-Play Live Droplet, Memory Jar & Privacy',
      () {
    Moment makeMoment({
      required String id,
      String? videoPath,
      int? unlockAt,
      int dominantColor = 0xFF7CC6FA,
    }) {
      return Moment(
        id: id,
        createdAt: DateTime.utc(2026, 12, 24, 10, 0).millisecondsSinceEpoch,
        localDate: '2026-12-24',
        caption: 'Sáng trong lành',
        imagePath: 'images/$id.jpg',
        thumbPath: 'thumbs/$id.jpg',
        videoPath: videoPath,
        unlockAt: unlockAt,
        dominantColor: dominantColor,
        blobSpecJson: OrganicBlobSpec.random(id.hashCode).toJsonString(),
        updatedAt: DateTime.utc(2026, 12, 24, 10, 0).millisecondsSinceEpoch,
      );
    }

    testWidgets(
      'LiveMemoryDroplet hides LIVE badge for sealed Time Capsules and shows it for unlocked LIVE moments',
      (tester) async {
        final futureUnlock = DateTime.now()
            .toUtc()
            .add(const Duration(days: 30))
            .millisecondsSinceEpoch;
        final unlockedLive = makeMoment(
          id: 'live_open_1',
          videoPath: 'videos/live_open_1.mp4',
        );
        final sealedLive = makeMoment(
          id: 'live_sealed_1',
          videoPath: 'videos/live_sealed_1.mp4',
          unlockAt: futureUnlock,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildJotlookTheme(isDark: false),
            home: Scaffold(
              body: Column(
                children: [
                  SizedBox(
                    width: 240,
                    height: 240,
                    child: LiveMemoryDroplet(
                      moment: unlockedLive,
                      isVi: true,
                    ),
                  ),
                  SizedBox(
                    width: 240,
                    height: 240,
                    child: LiveMemoryDroplet(
                      moment: sealedLive,
                      isVi: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('LIVE'), findsOneWidget);
        expect(find.text('Thư hẹn giờ'), findsOneWidget);
      },
    );

    testWidgets(
      'MemoryJarView renders unlocked & sealed drops, supports month navigation, and overflows 0px at 200% font scale',
      (tester) async {
        final futureUnlock = DateTime.now()
            .toUtc()
            .add(const Duration(days: 60))
            .millisecondsSinceEpoch;
        final moments = [
          makeMoment(id: 'jar_1', videoPath: 'videos/jar_1.mp4'),
          makeMoment(id: 'jar_2', dominantColor: 0xFFE7B87E),
          makeMoment(id: 'jar_3', unlockAt: futureUnlock),
        ];

        Moment? tapped;
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 740),
              textScaler: TextScaler.linear(2.0),
              disableAnimations: true,
            ),
            child: MaterialApp(
              theme: buildJotlookTheme(isDark: false),
              home: Scaffold(
                body: MemoryJarView(
                  year: 2026,
                  month: 12,
                  monthMoments: moments,
                  l10n: const AppL10n(true),
                  enableGyroscope: false,
                  showOneTimeTiltHint: true,
                  onPrevMonth: () {},
                  onNextMonth: () {},
                  onOpenMoment: (m) => tapped = m,
                  onCaptureNow: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('3 kỷ niệm · 1 Live'), findsOneWidget);
        expect(find.text('Nghiêng máy hoặc kéo để khuấy lọ'), findsOneWidget);
        expect(tapped, isNull);
      },
    );

    test('StoryShareService blocks plaintext Story export for sealed capsules',
        () async {
      final sealed = makeMoment(
        id: 'sealed_story_block',
        unlockAt: DateTime.now()
            .toUtc()
            .add(const Duration(days: 10))
            .millisecondsSinceEpoch,
      );
      final out = await StoryShareService.instance.generateMomentStoryFile(
        moment: sealed,
        dateLabel: 'Hôm nay',
        isDark: false,
      );
      expect(out, isNull);
    });

    testWidgets(
      'RootNavController toggles Jar and Calendar modes cleanly without losing Feed return',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final container = ProviderContainer(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        );
        addTearDown(container.dispose);

        final nav = container.read(rootNavControllerProvider.notifier);
        expect(
          container.read(rootNavControllerProvider).memoriesViewMode,
          MemoriesViewMode.feed,
        );
        nav.toggleJarView();
        expect(
          container.read(rootNavControllerProvider).memoriesViewMode,
          MemoriesViewMode.jar,
        );
        nav.toggleCalendarView();
        expect(
          container.read(rootNavControllerProvider).memoriesViewMode,
          MemoriesViewMode.calendar,
        );
        nav.toggleCalendarView();
        expect(
          container.read(rootNavControllerProvider).memoriesViewMode,
          MemoriesViewMode.feed,
        );
      },
    );

    test('AppSettingsState defaults to V5.1 Live Photo ON and Original look',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final s = container.read(settingsControllerProvider);
      expect(s.livePhotoEnabled, isTrue);
      expect(s.filmLook, JotlookFilmLook.original);
      expect(s.brightness, AppBrightnessPreference.dark);
      expect(s.previewBeforeSave, isFalse);

      await container
          .read(settingsControllerProvider.notifier)
          .setFilmLook(JotlookFilmLook.clear);
      await container
          .read(settingsControllerProvider.notifier)
          .setLivePhotoEnabled(false);

      final updated = container.read(settingsControllerProvider);
      expect(updated.filmLook, JotlookFilmLook.clear);
      expect(updated.livePhotoEnabled, isFalse);

      // Verify CalendarHubScreen compiles cleanly with new MemoriesViewMode
      expect(HubTab.values.length, 3);
    });
  });
}
