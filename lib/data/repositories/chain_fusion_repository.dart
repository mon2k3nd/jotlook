import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

/// Named journey linking multiple memories in M:N fashion (V2 Section 09 & T26).
/// Deleting a chain NEVER deletes original memory rows or media files.
@immutable
class MemoryChain {
  const MemoryChain({
    required this.id,
    required this.name,
    this.description = '',
    this.coverMomentId,
    this.spaceId,
    this.colorHex = '#FF2D22',
    this.startDateYmd,
    this.endDateYmd,
    this.sortOrder = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String description;
  final String? coverMomentId;
  final String? spaceId;
  final String colorHex;
  final String? startDateYmd;
  final String? endDateYmd;
  final int sortOrder;
  final int createdAt;
  final int updatedAt;

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'description': description,
        'cover_moment_id': coverMomentId,
        'space_id': spaceId,
        'color_hex': colorHex,
        'start_date_ymd': startDateYmd,
        'end_date_ymd': endDateYmd,
        'sort_order': sortOrder,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory MemoryChain.fromMap(Map<String, dynamic> map) => MemoryChain(
        id: map['id'] as String,
        name: map['name'] as String,
        description: (map['description'] as String?) ?? '',
        coverMomentId: map['cover_moment_id'] as String?,
        spaceId: map['space_id'] as String?,
        colorHex: (map['color_hex'] as String?) ?? '#FF2D22',
        startDateYmd: map['start_date_ymd'] as String?,
        endDateYmd: map['end_date_ymd'] as String?,
        sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
        createdAt: (map['created_at'] as num).toInt(),
        updatedAt: (map['updated_at'] as num).toInt(),
      );

  MemoryChain copyWith({
    String? name,
    String? description,
    String? coverMomentId,
    String? spaceId,
    String? colorHex,
    String? startDateYmd,
    String? endDateYmd,
    int? sortOrder,
    int? updatedAt,
  }) =>
      MemoryChain(
        id: id,
        name: name ?? this.name,
        description: description ?? this.description,
        coverMomentId: coverMomentId ?? this.coverMomentId,
        spaceId: spaceId ?? this.spaceId,
        colorHex: colorHex ?? this.colorHex,
        startDateYmd: startDateYmd ?? this.startDateYmd,
        endDateYmd: endDateYmd ?? this.endDateYmd,
        sortOrder: sortOrder ?? this.sortOrder,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}

@immutable
class MemoryChainItem {
  const MemoryChainItem({
    required this.chainId,
    required this.momentId,
    this.sortOrder = 0,
    this.isMilestone = false,
    required this.addedAt,
  });

  final String chainId;
  final String momentId;
  final int sortOrder;
  final bool isMilestone;
  final int addedAt;

  Map<String, dynamic> toMap() => {
        'chain_id': chainId,
        'moment_id': momentId,
        'sort_order': sortOrder,
        'is_milestone': isMilestone ? 1 : 0,
        'added_at': addedAt,
      };

  factory MemoryChainItem.fromMap(Map<String, dynamic> map) => MemoryChainItem(
        chainId: map['chain_id'] as String,
        momentId: map['moment_id'] as String,
        sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
        isMilestone: ((map['is_milestone'] as num?)?.toInt() ?? 0) == 1,
        addedAt: (map['added_at'] as num).toInt(),
      );
}

/// Reversible Memory Fusion record (V2 Section 10 & T27).
/// Merging droplets NEVER mutates or deletes source media and can always be
/// split/undone to restore original state.
@immutable
class MemoryFusionRecord {
  const MemoryFusionRecord({
    required this.id,
    required this.kind,
    required this.title,
    required this.momentIds,
    this.linkedChainId,
    required this.createdAt,
    this.undoneAt,
  });

  final String id;

  /// `'chain' | 'mini_album' | 'comparison' | 'capsule' | 'recap' | 'signature_card'`
  final String kind;
  final String title;
  final List<String> momentIds;
  final String? linkedChainId;
  final int createdAt;
  final int? undoneAt;

  bool get isActive => undoneAt == null;

  Map<String, dynamic> toMap() => {
        'id': id,
        'kind': kind,
        'title': title,
        'moment_ids_json': jsonEncode(momentIds),
        'linked_chain_id': linkedChainId,
        'created_at': createdAt,
        'undone_at': undoneAt,
      };

  factory MemoryFusionRecord.fromMap(Map<String, dynamic> map) {
    final raw = map['moment_ids_json'] as String? ?? '[]';
    var decoded = <String>[];
    try {
      final parsed = jsonDecode(raw);
      if (parsed is List) {
        decoded = parsed.map((e) => e.toString()).toList();
      }
    } catch (_) {
      decoded = const <String>[];
    }
    return MemoryFusionRecord(
      id: map['id'] as String,
      kind: map['kind'] as String,
      title: map['title'] as String,
      momentIds: decoded,
      linkedChainId: map['linked_chain_id'] as String?,
      createdAt: (map['created_at'] as num).toInt(),
      undoneAt: (map['undone_at'] as num?)?.toInt(),
    );
  }
}

/// Separate dated reflection appended later (e.g. Sound Before Sight, Section 11).
/// NEVER overwrites the original `moment.caption`!
@immutable
class MemoryReflection {
  const MemoryReflection({
    required this.id,
    required this.momentId,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String momentId;
  final String body;
  final int createdAt;

  Map<String, dynamic> toMap() => {
        'id': id,
        'moment_id': momentId,
        'body': body,
        'created_at': createdAt,
      };

  factory MemoryReflection.fromMap(Map<String, dynamic> map) => MemoryReflection(
        id: map['id'] as String,
        momentId: map['moment_id'] as String,
        body: map['body'] as String,
        createdAt: (map['created_at'] as num).toInt(),
      );
}

/// Three explicit, honest protection stages (V4.0 Section A5):
/// OS Share Sheet returning `success` ONLY reaches [transferred] — NEVER
/// [verifiedReadable]! Only an explicit re-read & checksum inspection of the
/// external archive promotes a backup to [verifiedReadable].
enum BackupVerificationStage {
  created,
  transferred,
  verifiedReadable,
}

/// Verified backup history record for Memory Protection & Incremental Backup
/// lineage (V2 Section 16, T34 & V4.0 Section A5).
@immutable
class BackupHistoryRecord {
  const BackupHistoryRecord({
    required this.id,
    required this.kind,
    this.baseBackupId,
    required this.fileName,
    required this.momentCount,
    required this.checksumSha256,
    required this.encrypted,
    required this.verified,
    this.locationHint = 'created_only',
    required this.createdAt,
  });

  final String id;

  /// `'full' | 'incremental' | 'capsule'`
  final String kind;
  final String? baseBackupId;
  final String fileName;
  final int momentCount;
  final String checksumSha256;
  final bool encrypted;
  final bool verified;
  final String locationHint;
  final int createdAt;

  BackupVerificationStage get stage {
    if (verified || locationHint == 'verified_re_read') {
      return BackupVerificationStage.verifiedReadable;
    }
    if (locationHint == 'exported_via_share') {
      return BackupVerificationStage.transferred;
    }
    return BackupVerificationStage.created;
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'kind': kind,
        'base_backup_id': baseBackupId,
        'file_name': fileName,
        'moment_count': momentCount,
        'checksum_sha256': checksumSha256,
        'encrypted': encrypted ? 1 : 0,
        'verified': verified ? 1 : 0,
        'location_hint': locationHint,
        'created_at': createdAt,
      };

  factory BackupHistoryRecord.fromMap(Map<String, dynamic> map) =>
      BackupHistoryRecord(
        id: map['id'] as String,
        kind: map['kind'] as String,
        baseBackupId: map['base_backup_id'] as String?,
        fileName: map['file_name'] as String,
        momentCount: (map['moment_count'] as num?)?.toInt() ?? 0,
        checksumSha256: map['checksum_sha256'] as String,
        encrypted: ((map['encrypted'] as num?)?.toInt() ?? 0) == 1,
        verified: ((map['verified'] as num?)?.toInt() ?? 0) == 1,
        locationHint: (map['location_hint'] as String?) ?? 'device',
        createdAt: (map['created_at'] as num).toInt(),
      );
}

class ChainFusionRepository {
  ChainFusionRepository(this._db);

  final Database _db;

  // ---- Memory Chains ----

  Future<List<MemoryChain>> getAllChains() async {
    final rows = await _db.query(
      'memory_chains',
      orderBy: 'sort_order ASC, updated_at DESC',
    );
    return rows.map(MemoryChain.fromMap).toList();
  }

  Future<void> upsertChain(MemoryChain chain) async {
    await _db.transaction((txn) async {
      final map = chain.toMap();
      final updated = await txn.update(
        'memory_chains',
        map,
        where: 'id = ?',
        whereArgs: [chain.id],
      );
      if (updated == 0) {
        await txn.insert('memory_chains', map);
      }
    });
  }

  /// Deletes the chain link metadata ONLY — never deletes original memories or media!
  Future<void> deleteChain(String chainId) async {
    await _db.delete(
      'memory_chains',
      where: 'id = ?',
      whereArgs: [chainId],
    );
  }

  Future<void> addMomentToChain({
    required String chainId,
    required String momentId,
    int? sortOrder,
    bool? isMilestone,
  }) async {
    await _db.transaction((txn) async {
      final existingRow = await txn.query(
        'memory_chain_items',
        where: 'chain_id = ? AND moment_id = ?',
        whereArgs: [chainId, momentId],
        limit: 1,
      );
      if (existingRow.isNotEmpty) {
        final patch = <String, Object?>{};
        if (sortOrder != null) patch['sort_order'] = sortOrder;
        if (isMilestone != null) patch['is_milestone'] = isMilestone ? 1 : 0;
        if (patch.isNotEmpty) {
          await txn.update(
            'memory_chain_items',
            patch,
            where: 'chain_id = ? AND moment_id = ?',
            whereArgs: [chainId, momentId],
          );
        }
        return;
      }
      final countRows = await txn.rawQuery(
        'SELECT COUNT(*) AS cnt FROM memory_chain_items WHERE chain_id = ?',
        [chainId],
      );
      final existingCount = (countRows.first['cnt'] as num?)?.toInt() ?? 0;
      await txn.insert(
        'memory_chain_items',
        MemoryChainItem(
          chainId: chainId,
          momentId: momentId,
          sortOrder: sortOrder ?? existingCount,
          isMilestone: isMilestone ?? false,
          addedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
        ).toMap(),
      );
    });
  }

  Future<void> removeMomentFromChain({
    required String chainId,
    required String momentId,
  }) async {
    await _db.delete(
      'memory_chain_items',
      where: 'chain_id = ? AND moment_id = ?',
      whereArgs: [chainId, momentId],
    );
  }

  Future<void> reorderChainItems(
    String chainId,
    List<String> orderedMomentIds,
  ) async {
    await _db.transaction((txn) async {
      for (var i = 0; i < orderedMomentIds.length; i++) {
        await txn.update(
          'memory_chain_items',
          {'sort_order': i},
          where: 'chain_id = ? AND moment_id = ?',
          whereArgs: [chainId, orderedMomentIds[i]],
        );
      }
    });
  }

  Future<void> setChainMilestone({
    required String chainId,
    required String momentId,
    required bool isMilestone,
  }) async {
    await _db.update(
      'memory_chain_items',
      {'is_milestone': isMilestone ? 1 : 0},
      where: 'chain_id = ? AND moment_id = ?',
      whereArgs: [chainId, momentId],
    );
  }

  Future<List<MemoryChainItem>> getItemsForChain(String chainId) async {
    final rows = await _db.query(
      'memory_chain_items',
      where: 'chain_id = ?',
      whereArgs: [chainId],
      orderBy: 'sort_order ASC, added_at ASC',
    );
    return rows.map(MemoryChainItem.fromMap).toList();
  }

  Future<List<String>> getChainIdsForMoment(String momentId) async {
    final rows = await _db.query(
      'memory_chain_items',
      columns: ['chain_id'],
      where: 'moment_id = ?',
      whereArgs: [momentId],
    );
    return rows.map((r) => r['chain_id'] as String).toList();
  }

  // ---- Reversible Memory Fusions ----

  Future<void> recordFusion(MemoryFusionRecord fusion) async {
    await _db.insert(
      'memory_fusions',
      fusion.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<MemoryFusionRecord>> getActiveFusions() async {
    final rows = await _db.query(
      'memory_fusions',
      where: 'undone_at IS NULL',
      orderBy: 'created_at DESC',
    );
    return rows.map(MemoryFusionRecord.fromMap).toList();
  }

  /// Splits/undoes a Fusion cleanly without ever modifying original moments!
  Future<void> undoFusion(String fusionId) async {
    final rows = await _db.query(
      'memory_fusions',
      where: 'id = ?',
      whereArgs: [fusionId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final rec = MemoryFusionRecord.fromMap(rows.first);
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      await txn.update(
        'memory_fusions',
        {'undone_at': now},
        where: 'id = ?',
        whereArgs: [fusionId],
      );
      if (rec.linkedChainId != null) {
        await txn.delete(
          'memory_chains',
          where: 'id = ?',
          whereArgs: [rec.linkedChainId],
        );
      }
    });
  }

  // ---- Separate Dated Reflections (Sound Before Sight) ----

  Future<void> addReflection(MemoryReflection reflection) async {
    await _db.insert(
      'memory_reflections',
      reflection.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<MemoryReflection>> getReflectionsForMoment(
    String momentId,
  ) async {
    final rows = await _db.query(
      'memory_reflections',
      where: 'moment_id = ?',
      whereArgs: [momentId],
      orderBy: 'created_at DESC',
    );
    return rows.map(MemoryReflection.fromMap).toList();
  }

  // ---- Backup History & Incremental Lineage ----

  Future<void> insertBackupRecord(BackupHistoryRecord record) async {
    await _db.insert(
      'backup_records',
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<BackupHistoryRecord>> getBackupHistory() async {
    final rows = await _db.query(
      'backup_records',
      orderBy: 'created_at DESC',
    );
    return rows.map(BackupHistoryRecord.fromMap).toList();
  }

  /// Protects base backups while dependent incremental backups still reference them (V2 Section 16).
  Future<bool> hasDependentIncrementals(String baseBackupId) async {
    final rows = await _db.query(
      'backup_records',
      columns: ['id'],
      where: 'base_backup_id = ?',
      whereArgs: [baseBackupId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<bool> deleteBackupRecordSafe(String id) async {
    if (await hasDependentIncrementals(id)) {
      return false;
    }
    await _db.delete('backup_records', where: 'id = ?', whereArgs: [id]);
    return true;
  }

  /// Marks an existing backup record as genuinely verified ONLY after an
  /// external archive re-read & SHA-256 verification succeeds (V4.0 A5).
  Future<void> markBackupVerified({
    required String id,
    String locationHint = 'verified_re_read',
  }) async {
    await _db.update(
      'backup_records',
      {
        'verified': 1,
        'location_hint': locationHint,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
