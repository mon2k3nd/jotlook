import 'package:sqflite/sqflite.dart';

import '../models/jotlook_space.dart';
import '../models/moment.dart';

class PendingWriteEntry {
  const PendingWriteEntry({
    required this.momentId,
    required this.stage,
    this.tempPath,
    required this.payloadJson,
    required this.createdAt,
    required this.updatedAt,
  });

  final String momentId;
  final String stage;
  final String? tempPath;
  final String payloadJson;
  final int createdAt;
  final int updatedAt;

  Map<String, dynamic> toMap() => {
        'moment_id': momentId,
        'stage': stage,
        'temp_path': tempPath,
        'payload_json': payloadJson,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory PendingWriteEntry.fromMap(Map<String, dynamic> map) =>
      PendingWriteEntry(
        momentId: map['moment_id'] as String,
        stage: map['stage'] as String,
        tempPath: map['temp_path'] as String?,
        payloadJson: map['payload_json'] as String,
        createdAt: (map['created_at'] as num).toInt(),
        updatedAt: (map['updated_at'] as num).toInt(),
      );
}

enum SpaceRemovalOutcome {
  unlinkedFromSpaceOnly,
  movedToTrashEverywhere,
}

class MomentRepository {
  MomentRepository(this._db);

  final Database _db;

  Future<void> insertMoment(
    Moment moment, {
    String? spaceId,
  }) async {
    final targetSpace = spaceId ?? JotlookSpace.defaultSpaceId;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      final map = moment.toMap();
      final updated = await txn.update(
        'moments',
        map,
        where: 'id = ?',
        whereArgs: [moment.id],
      );
      if (updated == 0) {
        await txn.insert('moments', map);
      }
      await txn.insert(
        'space_moments',
        {
          'space_id': targetSpace,
          'moment_id': moment.id,
          'is_day_cover': moment.isDayCover ? 1 : 0,
          'added_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    });
  }

  Future<void> updateMoment(Moment moment) async {
    await _db.update(
      'moments',
      moment.toMap(),
      where: 'id = ?',
      whereArgs: [moment.id],
    );
  }

  /// Soft-deletes a moment into 30-day Trash (preserves all Space links,
  /// audio/video assets, day cover, and Time-Lock seal for lossless restore).
  Future<void> softDeleteMoment(String id, {int? deletedAtMs}) async {
    final now = deletedAtMs ?? DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.update(
      'moments',
      {'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Restores a trashed moment intact (links, audio, video, seal preserved).
  Future<void> restoreMomentFromTrash(String id) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.update(
      'moments',
      {'deleted_at': null, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Distinguishes "Remove from this Space only" vs "Move to Trash everywhere"
  /// (Section 04 & T05). If a moment only belonged to [spaceId], moves it to
  /// Trash rather than leaving an orphaned unlinked moment!
  Future<SpaceRemovalOutcome> removeFromSpaceOrTrash({
    required String momentId,
    required String spaceId,
    required bool moveToTrashEverywhere,
  }) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    return _db.transaction((txn) async {
      if (moveToTrashEverywhere) {
        await txn.update(
          'moments',
          {'deleted_at': now, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [momentId],
        );
        return SpaceRemovalOutcome.movedToTrashEverywhere;
      }

      final links = await txn.query(
        'space_moments',
        columns: ['space_id'],
        where: 'moment_id = ?',
        whereArgs: [momentId],
      );
      final spaceIds = links.map((r) => r['space_id'] as String).toSet();
      if (spaceIds.length > 1 && spaceIds.contains(spaceId)) {
        await txn.delete(
          'space_moments',
          where: 'space_id = ? AND moment_id = ?',
          whereArgs: [spaceId, momentId],
        );
        return SpaceRemovalOutcome.unlinkedFromSpaceOnly;
      }
      await txn.update(
        'moments',
        {'deleted_at': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [momentId],
      );
      return SpaceRemovalOutcome.movedToTrashEverywhere;
    });
  }

  /// Hard-deletes expired Trash records older than [retention] (default 30d)
  /// and returns the purged moments so caller can clean unreferenced media.
  Future<List<Moment>> purgeExpiredTrash({
    Duration retention = const Duration(days: 30),
    DateTime? now,
  }) async {
    final cutoffMs = (now ?? DateTime.now())
        .toUtc()
        .subtract(retention)
        .millisecondsSinceEpoch;
    final rows = await _db.query(
      'moments',
      where: 'deleted_at IS NOT NULL AND deleted_at <= ?',
      whereArgs: [cutoffMs],
    );
    if (rows.isEmpty) return const [];
    final purged = rows.map(Moment.fromMap).toList();
    await _db.transaction((txn) async {
      for (final m in purged) {
        await txn.delete('moments', where: 'id = ?', whereArgs: [m.id]);
      }
    });
    return purged;
  }

  Future<void> deleteMoment(String id) async {
    await _db.delete(
      'moments',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteAllMoments() async {
    await _db.delete('moments');
  }

  Future<Moment?> getById(String id) async {
    final rows = await _db.query(
      'moments',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Moment.fromMap(rows.first);
  }

  Future<List<Moment>> getAll({
    bool ascending = false,
    bool includeDeleted = false,
    String? spaceId,
  }) async {
    final order = ascending ? 'ASC' : 'DESC';
    if (spaceId != null) {
      final delClause = includeDeleted ? '' : 'AND m.deleted_at IS NULL';
      final rows = await _db.rawQuery(
        '''
        SELECT DISTINCT m.*
        FROM moments m
        INNER JOIN space_moments sm ON sm.moment_id = m.id
        WHERE sm.space_id = ? $delClause
        ORDER BY m.created_at $order
        ''',
        [spaceId],
      );
      return rows.map(Moment.fromMap).toList();
    }
    final rows = await _db.query(
      'moments',
      where: includeDeleted ? null : 'deleted_at IS NULL',
      orderBy: 'created_at $order',
    );
    return rows.map(Moment.fromMap).toList();
  }

  Future<List<Moment>> getTrash() async {
    final rows = await _db.query(
      'moments',
      where: 'deleted_at IS NOT NULL',
      orderBy: 'deleted_at DESC',
    );
    return rows.map(Moment.fromMap).toList();
  }

  /// Paginated query for high-volume (10,000–50,000+ record) Library scrolling
  /// without loading all metadata into memory at once (V2 Section 26 & T18).
  ///
  /// Supports both `offset` pagination and O(log N) keyset cursor pagination
  /// via [beforeCreatedAt] (and optional [beforeId] tie-breaker for identical
  /// timestamps) backed by `idx_moments_active_created`.
  Future<List<Moment>> getPage({
    required int limit,
    int offset = 0,
    int? beforeCreatedAt,
    String? beforeId,
    String? spaceId,
    String? journeyId,
    bool onlyFavorites = false,
    int? moodLevel,
  }) async {
    final whereParts = <String>['m.deleted_at IS NULL'];
    final args = <Object?>[];
    final joinSql = spaceId != null
        ? 'INNER JOIN space_moments sm ON sm.moment_id = m.id'
        : '';
    final selectHead = spaceId != null ? 'SELECT DISTINCT m.*' : 'SELECT m.*';
    if (beforeCreatedAt != null) {
      if (beforeId != null && beforeId.isNotEmpty) {
        whereParts.add('(m.created_at < ? OR (m.created_at = ? AND m.id < ?))');
        args.add(beforeCreatedAt);
        args.add(beforeCreatedAt);
        args.add(beforeId);
      } else {
        whereParts.add('m.created_at < ?');
        args.add(beforeCreatedAt);
      }
    }
    if (spaceId != null) {
      whereParts.add('sm.space_id = ?');
      args.add(spaceId);
    }
    if (journeyId != null) {
      whereParts.add('m.journey_id = ?');
      args.add(journeyId);
    }
    if (onlyFavorites) {
      whereParts.add('m.is_favorite = 1');
    }
    if (moodLevel != null) {
      whereParts.add('m.mood_level = ?');
      args.add(moodLevel);
    }
    final offsetClause =
        (beforeCreatedAt == null && offset > 0) ? 'OFFSET ?' : '';
    args.add(limit);
    if (offsetClause.isNotEmpty) args.add(offset);
    final rows = await _db.rawQuery(
      '''
      $selectHead
      FROM moments m
      $joinSql
      WHERE ${whereParts.join(' AND ')}
      ORDER BY m.created_at DESC, m.id DESC
      LIMIT ? $offsetClause
      ''',
      args,
    );
    return rows.map(Moment.fromMap).toList();
  }

  Future<List<Moment>> getByDate(String localDate) async {
    final rows = await _db.query(
      'moments',
      where: 'local_date = ? AND deleted_at IS NULL',
      whereArgs: [localDate],
      orderBy: 'created_at ASC',
    );
    return rows.map(Moment.fromMap).toList();
  }

  Future<List<Moment>> getByMonth(int year, int month) async {
    final prefix =
        '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-%';
    final rows = await _db.query(
      'moments',
      where: 'local_date LIKE ? AND deleted_at IS NULL',
      whereArgs: [prefix],
      orderBy: 'created_at ASC',
    );
    return rows.map(Moment.fromMap).toList();
  }

  Future<List<Moment>> getByYear(int year) async {
    final prefix = '${year.toString().padLeft(4, '0')}-%';
    final rows = await _db.query(
      'moments',
      where: 'local_date LIKE ? AND deleted_at IS NULL',
      whereArgs: [prefix],
      orderBy: 'created_at ASC',
    );
    return rows.map(Moment.fromMap).toList();
  }

  Future<List<Moment>> getByJourney(String journeyId) async {
    final rows = await _db.query(
      'moments',
      where: 'journey_id = ? AND deleted_at IS NULL',
      whereArgs: [journeyId],
      orderBy: 'created_at DESC',
    );
    return rows.map(Moment.fromMap).toList();
  }

  Future<Moment?> getLatestForJourney(String journeyId) async {
    final rows = await _db.query(
      'moments',
      where: 'journey_id = ? AND deleted_at IS NULL',
      whereArgs: [journeyId],
      orderBy: 'created_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Moment.fromMap(rows.first);
  }

  Future<void> setDayCover({
    required String localDate,
    required String momentId,
  }) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      await txn.update(
        'moments',
        {'is_day_cover': 0, 'updated_at': now},
        where: 'local_date = ?',
        whereArgs: [localDate],
      );
      await txn.update(
        'moments',
        {'is_day_cover': 1, 'updated_at': now},
        where: 'id = ? AND local_date = ?',
        whereArgs: [momentId, localDate],
      );
      await txn.rawUpdate(
        '''
        UPDATE space_moments
        SET is_day_cover = CASE WHEN moment_id = ? THEN 1 ELSE 0 END
        WHERE moment_id IN (SELECT id FROM moments WHERE local_date = ?)
        ''',
        [momentId, localDate],
      );
    });
  }

  /// Authoritative SQLite query returning every media relative path referenced
  /// by active moments, trashed moments, Space covers, or pending writes.
  Future<Set<String>> getAllReferencedMediaPaths() async {
    final paths = <String>{};
    final rows = await _db.query(
      'moments',
      columns: [
        'image_path',
        'thumb_path',
        'original_image_path',
        'audio_path',
        'video_path',
      ],
    );
    for (final row in rows) {
      for (final key in const [
        'image_path',
        'thumb_path',
        'original_image_path',
        'audio_path',
        'video_path',
      ]) {
        final v = (row[key] as String?)?.trim() ?? '';
        if (v.isNotEmpty) paths.add(v.replaceAll('\\', '/'));
      }
    }
    final spaceRows = await _db.query('spaces', columns: ['cover_path']);
    for (final row in spaceRows) {
      final v = (row['cover_path'] as String?)?.trim() ?? '';
      if (v.isNotEmpty) paths.add(v.replaceAll('\\', '/'));
    }
    final pendingRows =
        await _db.query('pending_writes', columns: ['temp_path']);
    for (final row in pendingRows) {
      final v = (row['temp_path'] as String?)?.trim() ?? '';
      if (v.isNotEmpty) paths.add(v.replaceAll('\\', '/'));
    }
    return paths;
  }

  /// Counts how many rows in `moments` still reference [relativePath], preventing
  /// accidental deletion of shared media files during Trash purge.
  Future<int> countMediaReferences(String relativePath) async {
    final normalized = relativePath.trim().replaceAll('\\', '/');
    if (normalized.isEmpty) return 0;
    final rows = await _db.rawQuery(
      '''
      SELECT COUNT(*) AS cnt FROM moments
      WHERE image_path = ? OR thumb_path = ? OR original_image_path = ?
         OR audio_path = ? OR video_path = ?
      ''',
      [normalized, normalized, normalized, normalized, normalized],
    );
    return (rows.first['cnt'] as num?)?.toInt() ?? 0;
  }

  // ---- Crash-Safe Pending Write Recovery Journal (Section 04 & T03) ----

  Future<void> upsertPendingWrite(PendingWriteEntry entry) async {
    await _db.insert(
      'pending_writes',
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<PendingWriteEntry>> getAllPendingWrites() async {
    final rows = await _db.query(
      'pending_writes',
      orderBy: 'created_at ASC',
    );
    return rows.map(PendingWriteEntry.fromMap).toList();
  }

  Future<void> deletePendingWrite(String momentId) async {
    await _db.delete(
      'pending_writes',
      where: 'moment_id = ?',
      whereArgs: [momentId],
    );
  }

  /// Groups moments by `localDate` (YYYY-MM-DD) preserving order.
  static Map<String, List<Moment>> groupByLocalDate(List<Moment> moments) {
    final map = <String, List<Moment>>{};
    for (final m in moments) {
      map.putIfAbsent(m.localDate, () => []).add(m);
    }
    return map;
  }

  /// Selects the cover moment for a day: explicit `isDayCover`, else latest.
  static Moment? pickDayCover(List<Moment> dayMoments) {
    if (dayMoments.isEmpty) return null;
    for (final m in dayMoments) {
      if (m.isDayCover) return m;
    }
    return dayMoments.reduce(
      (a, b) => a.createdAt >= b.createdAt ? a : b,
    );
  }
}
