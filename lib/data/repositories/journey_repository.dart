import 'package:sqflite/sqflite.dart';
import '../models/journey.dart';

class JourneyRepository {
  JourneyRepository(this._db);

  final Database _db;

  Future<List<Journey>> getAll() async {
    final rows = await _db.query(
      'journeys',
      orderBy: 'sort_order ASC, created_at ASC',
    );
    return rows.map(Journey.fromMap).toList();
  }

  Future<void> upsertJourney(Journey journey) async {
    await _db.transaction((txn) async {
      final map = journey.toMap();
      final updated = await txn.update(
        'journeys',
        map,
        where: 'id = ?',
        whereArgs: [journey.id],
      );
      if (updated == 0) {
        await txn.insert('journeys', map);
      }
    });
  }

  Future<void> deleteJourney(String id) async {
    await _db.delete(
      'journeys',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteAllJourneys() async {
    await _db.delete('journeys');
  }

  Future<void> reorderJourneys(List<Journey> ordered) async {
    await _db.transaction((txn) async {
      for (var i = 0; i < ordered.length; i++) {
        await txn.update(
          'journeys',
          {'sort_order': i},
          where: 'id = ?',
          whereArgs: [ordered[i].id],
        );
      }
    });
  }
}
