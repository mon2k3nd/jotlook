import 'package:sqflite/sqflite.dart';

import '../models/jotlook_space.dart';
import '../models/moment.dart';

/// Repository managing multiple independent Spaces and many-to-many
/// Space <-> Moment links (Section 03 & Section 07).
class SpaceRepository {
  SpaceRepository(this._db);

  final Database _db;

  Future<List<JotlookSpace>> getAll({bool includeArchived = false}) async {
    final rows = await _db.query(
      'spaces',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'sort_order ASC, created_at ASC',
    );
    return rows.map(JotlookSpace.fromMap).toList();
  }

  Future<JotlookSpace?> getById(String id) async {
    final rows = await _db.query(
      'spaces',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return JotlookSpace.fromMap(rows.first);
  }

  Future<void> upsertSpace(JotlookSpace space) async {
    await _db.transaction((txn) async {
      final map = space.toMap();
      final updated = await txn.update(
        'spaces',
        map,
        where: 'id = ?',
        whereArgs: [space.id],
      );
      if (updated == 0) {
        await txn.insert('spaces', map);
      }
    });
  }

  Future<void> setArchived(String id, bool archived) async {
    await _db.update(
      'spaces',
      {
        'is_archived': archived ? 1 : 0,
        'updated_at': DateTime.now().toUtc().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteSpace(String id) async {
    if (id == JotlookSpace.defaultSpaceId) return;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      // Re-link any moments exclusively belonging to [id] to the default space
      // so deleting a Space NEVER leaves orphaned unlinked moments.
      final exclusive = await txn.rawQuery(
        '''
        SELECT sm.moment_id, sm.is_day_cover
        FROM space_moments sm
        WHERE sm.space_id = ?
          AND NOT EXISTS (
            SELECT 1 FROM space_moments other
            WHERE other.moment_id = sm.moment_id AND other.space_id != ?
          )
        ''',
        [id, id],
      );
      for (final row in exclusive) {
        await txn.insert(
          'space_moments',
          {
            'space_id': JotlookSpace.defaultSpaceId,
            'moment_id': row['moment_id'],
            'is_day_cover': row['is_day_cover'] ?? 0,
            'added_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await txn.delete('spaces', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> reorderSpaces(List<JotlookSpace> ordered) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      for (var i = 0; i < ordered.length; i++) {
        await txn.update(
          'spaces',
          {'sort_order': i, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [ordered[i].id],
        );
      }
    });
  }

  Future<void> linkMoment({
    required String spaceId,
    required String momentId,
    bool isDayCover = false,
  }) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.insert(
      'space_moments',
      {
        'space_id': spaceId,
        'moment_id': momentId,
        'is_day_cover': isDayCover ? 1 : 0,
        'added_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<void> unlinkMoment({
    required String spaceId,
    required String momentId,
  }) async {
    await _db.delete(
      'space_moments',
      where: 'space_id = ? AND moment_id = ?',
      whereArgs: [spaceId, momentId],
    );
  }

  Future<List<String>> getSpaceIdsForMoment(String momentId) async {
    final rows = await _db.query(
      'space_moments',
      columns: ['space_id'],
      where: 'moment_id = ?',
      whereArgs: [momentId],
    );
    return rows.map((r) => r['space_id'] as String).toList();
  }

  Future<Set<String>> getMomentIdsForSpace(String spaceId) async {
    final rows = await _db.query(
      'space_moments',
      columns: ['moment_id'],
      where: 'space_id = ?',
      whereArgs: [spaceId],
    );
    return rows.map((r) => r['moment_id'] as String).toSet();
  }

  Future<int> countActiveMomentsInSpace(String spaceId) async {
    final res = await _db.rawQuery(
      '''
      SELECT COUNT(DISTINCT m.id) AS cnt
      FROM space_moments sm
      INNER JOIN moments m ON m.id = sm.moment_id
      WHERE sm.space_id = ? AND m.deleted_at IS NULL
      ''',
      [spaceId],
    );
    return (res.first['cnt'] as num?)?.toInt() ?? 0;
  }

  /// Deterministic trip sequence numbering (`#01, #02, ...`) sorted stably by
  /// `(localDate, createdAt, id)` so inserting past photos or identical
  /// timestamps ALWAYS yields consistent numbering across devices.
  static Map<String, int> computeTripSequenceNumbers(List<Moment> spaceMoments) {
    final sorted = List<Moment>.from(spaceMoments)
      ..sort((a, b) {
        final dCmp = a.localDate.compareTo(b.localDate);
        if (dCmp != 0) return dCmp;
        final tCmp = a.createdAt.compareTo(b.createdAt);
        if (tCmp != 0) return tCmp;
        return a.id.compareTo(b.id);
      });
    return {
      for (var i = 0; i < sorted.length; i++) sorted[i].id: i + 1,
    };
  }
}
