import 'package:flutter_test/flutter_test.dart';
import 'package:jotlook/core/theme/jotlook_theme.dart';
import 'package:jotlook/data/db/jotlook_database.dart';
import 'package:jotlook/data/models/moment.dart';
import 'package:jotlook/data/repositories/journey_repository.dart';
import 'package:jotlook/data/repositories/moment_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('MomentRepository & JourneyRepository (SQLite FFI)', () {
    late Database db;
    late MomentRepository momentRepo;
    late JourneyRepository journeyRepo;

    setUp(() async {
      db = await JotlookDatabase.open(customPath: inMemoryDatabasePath);
      momentRepo = MomentRepository(db);
      journeyRepo = JourneyRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('seeds 4 default journeys with tailored 3D icons on creation', () async {
      final journeys = await journeyRepo.getAll();
      expect(journeys.length, 4);
      expect(journeys.first.iconName, '3d:🍜');
      expect(journeys[1].iconName, '3d:✈️');
      expect(journeys[2].iconName, '3d:🏋️');
      expect(journeys[3].iconName, '3d:🫶');
    });

    test('reorders journeys and persists sort_order', () async {
      final initial = await journeyRepo.getAll();
      final reversed = initial.reversed.toList();
      await journeyRepo.reorderJourneys(reversed);
      final reloaded = await journeyRepo.getAll();
      expect(reloaded.first.id, initial.last.id);
      expect(reloaded.last.id, initial.first.id);
    });

    test('CRUD, day cover selection, and month grouping', () async {
      final m1 = Moment(
        id: 'm1',
        createdAt: 1000,
        localDate: '2026-12-20',
        caption: 'Morning coffee',
        imagePath: 'images/m1.jpg',
        thumbPath: 'thumbs/m1.jpg',
        moodId: MoodThemeId.calm,
        journeyId: 'journey_food',
        updatedAt: 1000,
      );
      final m2 = Moment(
        id: 'm2',
        createdAt: 2000,
        localDate: '2026-12-20',
        caption: 'Evening walk',
        imagePath: 'images/m2.jpg',
        thumbPath: 'thumbs/m2.jpg',
        updatedAt: 2000,
      );
      final m3 = Moment(
        id: 'm3',
        createdAt: 3000,
        localDate: '2026-11-15',
        caption: 'Last month',
        imagePath: 'images/m3.jpg',
        thumbPath: 'thumbs/m3.jpg',
        updatedAt: 3000,
      );

      await momentRepo.insertMoment(m1);
      await momentRepo.insertMoment(m2);
      await momentRepo.insertMoment(m3);

      final dec = await momentRepo.getByMonth(2026, 12);
      expect(dec.length, 2);

      // Default cover picks latest (m2) when none flagged
      expect(MomentRepository.pickDayCover(dec)?.id, 'm2');

      // Explicit day cover switches to m1
      await momentRepo.setDayCover(localDate: '2026-12-20', momentId: 'm1');
      final day = await momentRepo.getByDate('2026-12-20');
      expect(MomentRepository.pickDayCover(day)?.id, 'm1');

      final grouped = MomentRepository.groupByLocalDate(await momentRepo.getAll());
      expect(grouped.keys, containsAll(['2026-12-20', '2026-11-15']));
      expect(grouped['2026-12-20']?.length, 2);

      await momentRepo.deleteMoment('m3');
      expect((await momentRepo.getAll()).length, 2);
    });
  });
}
