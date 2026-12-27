import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/date_utils.dart';

/// Strictly local, zero-PII, zero-network product quality & value diagnostics
/// (Section 14). Never stores photos, captions, coordinates, names, or IDs.
///
/// Primary North Star metric: distinct **operation days** in the last 7 days
/// with at least one successfully saved memory (importing 300 old photos in
/// one session counts as **1** active day, NOT 300!).
class LocalMetricsService {
  LocalMetricsService._();
  static final LocalMetricsService instance = LocalMetricsService._();

  static const _kMetricsJson = 'jotlook_local_metrics_v1';

  Future<Map<String, dynamic>> _read(SharedPreferences? override) async {
    final prefs = override ?? await SharedPreferences.getInstance();
    final raw = prefs.getString(_kMetricsJson);
    if (raw == null || raw.isEmpty) return _emptyPayload();
    try {
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) return map;
    } catch (_) {}
    return _emptyPayload();
  }

  Map<String, dynamic> _emptyPayload() => {
        'firstOpenAtMs': null,
        'firstSaveAtMs': null,
        'capturesStarted': 0,
        'capturesSucceeded': 0,
        'capturesFailed': 0,
        'importsSucceeded': 0,
        'reviewsCount': 0,
        'cardsCreated': 0,
        'exportsCompleted': 0,
        'verifiedBackups': 0,
        'activeCaptureDays': <String>[],
      };

  Future<void> _write(
    Map<String, dynamic> map,
    SharedPreferences? override,
  ) async {
    final prefs = override ?? await SharedPreferences.getInstance();
    await prefs.setString(_kMetricsJson, jsonEncode(map));
  }

  Future<void> recordFirstOpen({
    DateTime? now,
    SharedPreferences? prefsOverride,
  }) async {
    final map = await _read(prefsOverride);
    if (map['firstOpenAtMs'] == null) {
      map['firstOpenAtMs'] =
          (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
      await _write(map, prefsOverride);
    }
  }

  Future<void> recordSaveEvent({
    required bool isImport,
    required bool success,
    DateTime? operationDate,
    SharedPreferences? prefsOverride,
  }) async {
    final map = await _read(prefsOverride);
    final opDt = operationDate ?? DateTime.now();
    if (success) {
      if (isImport) {
        map['importsSucceeded'] = ((map['importsSucceeded'] as num?)?.toInt() ?? 0) + 1;
      } else {
        map['capturesSucceeded'] =
            ((map['capturesSucceeded'] as num?)?.toInt() ?? 0) + 1;
      }
      map['firstSaveAtMs'] ??= opDt.toUtc().millisecondsSinceEpoch;
      final days = ((map['activeCaptureDays'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toSet();
      days.add(formatLocalDate(opDt));
      final sorted = days.toList()..sort();
      // Keep last 90 distinct operation days only
      map['activeCaptureDays'] =
          sorted.length > 90 ? sorted.sublist(sorted.length - 90) : sorted;
    } else {
      map['capturesFailed'] =
          ((map['capturesFailed'] as num?)?.toInt() ?? 0) + 1;
    }
    await _write(map, prefsOverride);
  }

  Future<void> recordSimpleCounter(
    String key, {
    SharedPreferences? prefsOverride,
  }) async {
    final map = await _read(prefsOverride);
    map[key] = ((map[key] as num?)?.toInt() ?? 0) + 1;
    await _write(map, prefsOverride);
  }

  /// Computes North Star metric: distinct operation days with >= 1 saved
  /// memory inside the 7-day window ending on [now].
  Future<int> activeDaysLast7Days({
    DateTime? now,
    SharedPreferences? prefsOverride,
  }) async {
    final map = await _read(prefsOverride);
    final days = ((map['activeCaptureDays'] as List<dynamic>?) ?? const [])
        .map((e) => e.toString())
        .toSet();
    final ref = (now ?? DateTime.now()).toLocal();
    var count = 0;
    for (var i = 0; i < 7; i++) {
      final ymd = formatLocalDate(
        DateTime(ref.year, ref.month, ref.day).subtract(Duration(days: i)),
      );
      if (days.contains(ymd)) count++;
    }
    return count;
  }

  Future<String> exportDiagnosticsJson({
    SharedPreferences? prefsOverride,
  }) async {
    final map = await _read(prefsOverride);
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  Future<void> clearAll({SharedPreferences? prefsOverride}) async {
    final prefs = overrideOrNull(prefsOverride) ??
        await SharedPreferences.getInstance();
    await prefs.remove(_kMetricsJson);
  }

  SharedPreferences? overrideOrNull(SharedPreferences? p) => p;
}
