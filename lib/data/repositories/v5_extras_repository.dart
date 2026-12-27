import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/jotlook_space.dart';

/// V5 Time Capsule Letter attached to an existing photo.
///
/// The original photo stays visible in the user's library; only the letter's
/// [message] remains sealed until [unlockAt] arrives. Clearly distinguishes
/// pending letters (`isPending`), due-to-open letters (`isReadyToOpen`), and
/// opened letters (`isOpened`).
@immutable
class TimeCapsuleLetter {
  const TimeCapsuleLetter({
    required this.id,
    required this.momentId,
    required this.spaceId,
    required this.message,
    required this.unlockAt,
    this.notifyEnabled = false,
    this.openedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String momentId;
  final String spaceId;
  final String message;
  final int unlockAt;
  final bool notifyEnabled;
  final int? openedAt;
  final int createdAt;
  final int updatedAt;

  bool get isOpened => openedAt != null;

  bool isPendingAt(DateTime nowUtc) =>
      !isOpened && unlockAt > nowUtc.millisecondsSinceEpoch;

  bool isReadyAt(DateTime nowUtc) =>
      !isOpened && unlockAt <= nowUtc.millisecondsSinceEpoch;

  bool get isPending => isPendingAt(DateTime.now().toUtc());

  bool get isReadyToOpen => isReadyAt(DateTime.now().toUtc());

  DateTime get unlockLocalDateTime =>
      DateTime.fromMillisecondsSinceEpoch(unlockAt, isUtc: true).toLocal();

  Map<String, dynamic> toMap() => {
        'id': id,
        'moment_id': momentId,
        'space_id': spaceId,
        'message': message,
        'unlock_at': unlockAt,
        'notify_enabled': notifyEnabled ? 1 : 0,
        'opened_at': openedAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory TimeCapsuleLetter.fromMap(Map<String, dynamic> map) =>
      TimeCapsuleLetter(
        id: map['id'] as String,
        momentId: map['moment_id'] as String,
        spaceId: (map['space_id'] as String?) ?? JotlookSpace.defaultSpaceId,
        message: (map['message'] as String?) ?? '',
        unlockAt: (map['unlock_at'] as num).toInt(),
        notifyEnabled: ((map['notify_enabled'] as num?)?.toInt() ?? 0) == 1,
        openedAt: (map['opened_at'] as num?)?.toInt(),
        createdAt: (map['created_at'] as num).toInt(),
        updatedAt: (map['updated_at'] as num).toInt(),
      );

  TimeCapsuleLetter copyWith({
    String? message,
    int? unlockAt,
    bool? notifyEnabled,
    int? openedAt,
    bool clearOpenedAt = false,
    int? updatedAt,
  }) {
    return TimeCapsuleLetter(
      id: id,
      momentId: momentId,
      spaceId: spaceId,
      message: message ?? this.message,
      unlockAt: unlockAt ?? this.unlockAt,
      notifyEnabled: notifyEnabled ?? this.notifyEnabled,
      openedAt: clearOpenedAt ? null : (openedAt ?? this.openedAt),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Persistent link between an earlier photo and a reshoot photo ("Ngày ấy và
/// bây giờ"). Stored without cascade delete so removing either photo NEVER
/// removes the other photo.
@immutable
class ThenNowPair {
  const ThenNowPair({
    required this.id,
    required this.thenMomentId,
    required this.nowMomentId,
    required this.createdAt,
  });

  final String id;
  final String thenMomentId;
  final String nowMomentId;
  final int createdAt;

  Map<String, dynamic> toMap() => {
        'id': id,
        'then_moment_id': thenMomentId,
        'now_moment_id': nowMomentId,
        'created_at': createdAt,
      };

  factory ThenNowPair.fromMap(Map<String, dynamic> map) => ThenNowPair(
        id: map['id'] as String,
        thenMomentId: map['then_moment_id'] as String,
        nowMomentId: map['now_moment_id'] as String,
        createdAt: (map['created_at'] as num).toInt(),
      );
}

class V5ExtrasRepository {
  V5ExtrasRepository(this._db);

  final Database _db;

  Future<void> upsertCapsule(TimeCapsuleLetter letter) async {
    await _db.insert(
      'time_capsules',
      letter.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<TimeCapsuleLetter>> getAllCapsules({String? spaceId}) async {
    final rows = spaceId != null
        ? await _db.query(
            'time_capsules',
            where: 'space_id = ?',
            whereArgs: [spaceId],
            orderBy: 'unlock_at ASC',
          )
        : await _db.query('time_capsules', orderBy: 'unlock_at ASC');
    return rows.map(TimeCapsuleLetter.fromMap).toList();
  }

  Future<void> markCapsuleOpened(String id, {int? openedAtMs}) async {
    final now = openedAtMs ?? DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.update(
      'time_capsules',
      {'opened_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteCapsule(String id) async {
    await _db.delete('time_capsules', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> upsertThenNowPair(ThenNowPair pair) async {
    await _db.insert(
      'then_now_pairs',
      pair.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<ThenNowPair>> getAllThenNowPairs() async {
    final rows = await _db.query(
      'then_now_pairs',
      orderBy: 'created_at DESC',
    );
    return rows.map(ThenNowPair.fromMap).toList();
  }

  Future<List<ThenNowPair>> getPairsForMoment(String momentId) async {
    final rows = await _db.query(
      'then_now_pairs',
      where: 'then_moment_id = ? OR now_moment_id = ?',
      whereArgs: [momentId, momentId],
      orderBy: 'created_at DESC',
    );
    return rows.map(ThenNowPair.fromMap).toList();
  }

  Future<void> deleteThenNowPair(String id) async {
    await _db.delete('then_now_pairs', where: 'id = ?', whereArgs: [id]);
  }
}
