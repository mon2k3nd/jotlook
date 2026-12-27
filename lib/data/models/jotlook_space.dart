import 'dart:convert';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/date_utils.dart';
import '../../core/utils/jotlook_persona.dart';

/// Supported independent Space archetypes (supports multiple babies, pets,
/// trips, quiet spaces, and user-defined custom spaces in parallel).
enum JotlookSpaceKind {
  soul,
  baby,
  pet,
  travel,
  custom,
}

extension JotlookSpaceKindX on JotlookSpaceKind {
  static JotlookSpaceKind fromKey(String? key) {
    for (final item in JotlookSpaceKind.values) {
      if (item.name == key) return item;
    }
    return JotlookSpaceKind.soul;
  }

  JotlookPersona toPersona() => switch (this) {
        JotlookSpaceKind.soul => JotlookPersona.soul,
        JotlookSpaceKind.baby => JotlookPersona.baby,
        JotlookSpaceKind.pet => JotlookPersona.pet,
        JotlookSpaceKind.travel => JotlookPersona.travel,
        JotlookSpaceKind.custom => JotlookPersona.soul,
      };

  static JotlookSpaceKind fromPersona(JotlookPersona persona) => switch (persona) {
        JotlookPersona.soul => JotlookSpaceKind.soul,
        JotlookPersona.baby => JotlookSpaceKind.baby,
        JotlookPersona.pet => JotlookSpaceKind.pet,
        JotlookPersona.travel => JotlookSpaceKind.travel,
      };

  IconData get icon => switch (this) {
        JotlookSpaceKind.soul => LucideIcons.moonStar,
        JotlookSpaceKind.baby => LucideIcons.baby,
        JotlookSpaceKind.pet => LucideIcons.pawPrint,
        JotlookSpaceKind.travel => LucideIcons.compass,
        JotlookSpaceKind.custom => LucideIcons.folderHeart,
      };

  String label(bool isVi) => switch (this) {
        JotlookSpaceKind.soul => isVi ? 'Góc Lặng' : 'Quiet Self',
        JotlookSpaceKind.baby => isVi ? 'Bé yêu' : 'Baby',
        JotlookSpaceKind.pet => isVi ? 'Thú cưng' : 'Pet',
        JotlookSpaceKind.travel => isVi ? 'Xê dịch' : 'Travel',
        JotlookSpaceKind.custom => isVi ? 'Tùy chỉnh' : 'Custom',
      };
}

/// First-class independent Space entity persisted in SQLite `spaces`.
///
/// Civil-calendar date policy (Section 07):
/// - All age and day-count math operates strictly on UTC civil dates
///   (`DateTime.utc(y, m, d)`) so DST shifts NEVER cause +/- 1 day drift.
/// - Leap-day policy (`Feb 29`): in non-leap years, a `Feb 29` birthday or
///   anniversary is observed on **Feb 28** (last valid day of February).
/// - Dates before [anchorDate] NEVER yield negative ages or negative days.
@immutable
class JotlookSpace {
  const JotlookSpace({
    required this.id,
    required this.kind,
    required this.name,
    this.coverPath,
    this.anchorDateYmd,
    this.secondaryDateYmd,
    this.timezoneId,
    this.configJson = '{}',
    this.sortOrder = 0,
    this.isArchived = false,
    required this.createdAt,
    required this.updatedAt,
  });

  static const String defaultSpaceId = 'space_default';

  final String id;
  final JotlookSpaceKind kind;
  final String name;
  final String? coverPath;

  /// Primary civil date (`YYYY-MM-DD`): Baby birthday, Pet birthday, Trip start.
  final String? anchorDateYmd;

  /// Secondary civil date (`YYYY-MM-DD`): Pet adoption / Gotcha Day (distinct
  /// from birthday), or Trip end date.
  final String? secondaryDateYmd;

  final String? timezoneId;
  final String configJson;
  final int sortOrder;
  final bool isArchived;
  final int createdAt;
  final int updatedAt;

  DateTime? get anchorCivilDate => _parseCivilUtc(anchorDateYmd);
  DateTime? get secondaryCivilDate => _parseCivilUtc(secondaryDateYmd);

  Map<String, dynamic> get configMap {
    try {
      final decoded = jsonDecode(configJson);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return const {};
  }

  /// Resolves an anniversary date in [targetYear] using Jotlook's explicit
  /// Feb-29 civil policy: clamps day to the last day of `month` (Feb 28 in
  /// non-leap years, Feb 29 in leap years).
  static DateTime resolveCivilAnniversary({
    required int targetYear,
    required int month,
    required int day,
  }) {
    final maxDay = DateTime.utc(targetYear, month + 1, 0).day;
    final safeDay = day > maxDay ? maxDay : day;
    return DateTime.utc(targetYear, month, safeDay);
  }

  /// Exact DST-safe civil calendar day difference (`target - start`).
  static int civilDaysBetween(DateTime start, DateTime target) {
    final a = DateTime.utc(start.year, start.month, start.day);
    final b = DateTime.utc(target.year, target.month, target.day);
    return b.difference(a).inDays;
  }

  /// Exact civil-calendar `(years, months, days)` between [birth] and [target].
  /// Returns `null` if [target] is strictly before [birth] (never negative!).
  static ({int years, int months, int days, int totalDays})? civilAgeBetween(
    DateTime birth,
    DateTime target,
  ) {
    final b = DateTime.utc(birth.year, birth.month, birth.day);
    final t = DateTime.utc(target.year, target.month, target.day);
    if (t.isBefore(b)) return null;

    final totalDays = t.difference(b).inDays;
    var years = t.year - b.year;
    var months = t.month - b.month;
    var days = t.day - b.day;

    // Leap-day policy: Feb 29 birthday completes a full year on Feb 28 in non-leap years
    final isFeb29Birth = b.month == 2 && b.day == 29;
    final targetIsLeap = DateTime.utc(t.year, 3, 0).day == 29;
    if (isFeb29Birth && !targetIsLeap && t.month == 2 && t.day == 28) {
      days = 0;
    }

    if (days < 0) {
      months--;
      final prevMonthLastDay = DateTime.utc(t.year, t.month, 0).day;
      final clampedBirthDay =
          b.day > prevMonthLastDay ? prevMonthLastDay : b.day;
      days = (prevMonthLastDay - clampedBirthDay) + t.day;
    }
    if (months < 0) {
      years--;
      months += 12;
    }
    return (years: years, months: months, days: days, totalDays: totalDays);
  }

  /// Formats milestone badge for a civil moment date (`YYYY-MM-DD`).
  /// Never produces negative ages or negative trip days!
  String? formatMilestoneForLocalDate(
    String localDateYmd, {
    required bool isVi,
    bool compact = false,
  }) {
    final target = _parseCivilUtc(localDateYmd);
    if (target == null) return null;

    switch (kind) {
      case JotlookSpaceKind.soul:
      case JotlookSpaceKind.custom:
        final anchor = anchorCivilDate;
        if (anchor == null) return null;
        final diff = civilDaysBetween(anchor, target);
        if (diff < 0) return null;
        final dayNum = diff + 1;
        return compact
            ? (isVi ? 'NGÀY $dayNum' : 'DAY $dayNum')
            : (isVi ? 'Ngày $dayNum' : 'Day $dayNum');

      case JotlookSpaceKind.baby:
        final birth = anchorCivilDate;
        if (birth == null) return null;
        final age = civilAgeBetween(birth, target);
        if (age == null) return null;
        if (age.totalDays < 30) {
          return compact
              ? (isVi ? '${age.totalDays}N TUỔI' : '${age.totalDays}D OLD')
              : (isVi ? '${age.totalDays} ngày tuổi' : '${age.totalDays} days old');
        }
        if (age.years == 0) {
          if (compact) return isVi ? '${age.months} THÁNG' : '${age.months} MO';
          if (age.days == 0) {
            return isVi ? '${age.months} tháng tròn' : '${age.months} mo old';
          }
          return isVi
              ? '${age.months} tháng ${age.days} ngày'
              : '${age.months} mo ${age.days}d';
        }
        if (compact) {
          return age.months == 0
              ? (isVi ? '${age.years} TUỔI' : '${age.years}Y OLD')
              : (isVi
                  ? '${age.years}T ${age.months}TH'
                  : '${age.years}Y ${age.months}M');
        }
        if (age.months == 0) {
          return isVi ? '${age.years} tuổi tròn' : '${age.years} yrs old';
        }
        return isVi
            ? '${age.years} tuổi ${age.months} tháng'
            : '${age.years} yr ${age.months} mo';

      case JotlookSpaceKind.pet:
        // Distinguish birthday (`anchorDateYmd`) vs Gotcha Day (`secondaryDateYmd`)!
        final gotcha = secondaryCivilDate;
        final birth = anchorCivilDate;
        if (gotcha != null) {
          final diff = civilDaysBetween(gotcha, target);
          if (diff >= 0) {
            final days = diff + 1;
            if (compact) return isVi ? 'NGÀY $days' : 'DAY $days';
            return name.trim().isNotEmpty
                ? (isVi
                    ? 'Ngày thứ $days đón $name'
                    : 'Day $days with $name')
                : (isVi ? 'Ngày thứ $days bên nhau' : 'Day $days together');
          }
        }
        if (birth != null) {
          final age = civilAgeBetween(birth, target);
          if (age == null) return null;
          final days = age.totalDays + 1;
          if (compact) return isVi ? 'NGÀY $days' : 'DAY $days';
          return name.trim().isNotEmpty
              ? (isVi ? 'Ngày thứ $days cùng $name' : 'Day $days with $name')
              : (isVi ? 'Ngày thứ $days bên nhau' : 'Day $days together');
        }
        return null;

      case JotlookSpaceKind.travel:
        final start = anchorCivilDate;
        if (start == null) return null;
        final diff = civilDaysBetween(start, target);
        if (diff < 0) return null;
        final dayNum = diff + 1;
        return compact
            ? (isVi ? 'NGÀY $dayNum' : 'DAY $dayNum')
            : (isVi ? 'Ngày $dayNum hành trình' : 'Trip Day $dayNum');
    }
  }

  /// Generates Time-Lock presets honoring the leap-day civil policy.
  List<TimeLockPreset> timeLockPresets(DateTime now, {required bool isVi}) {
    if (kind == JotlookSpaceKind.baby && anchorCivilDate != null) {
      final b = anchorCivilDate!;
      final upcoming = <TimeLockPreset>[];
      for (final age in const [1, 3, 5, 10, 15, 18]) {
        final anniv = resolveCivilAnniversary(
          targetYear: b.year + age,
          month: b.month,
          day: b.day,
        );
        final localDt = DateTime(anniv.year, anniv.month, anniv.day, 9, 0);
        if (localDt.isAfter(now)) {
          String enOrdinal(int n) {
            final mod100 = n % 100;
            if (mod100 >= 11 && mod100 <= 13) return '${n}th';
            return switch (n % 10) {
              1 => '${n}st',
              2 => '${n}nd',
              3 => '${n}rd',
              _ => '${n}th',
            };
          }

          upcoming.add(
            TimeLockPreset(
              shortLabel: isVi ? 'SN ${age}T' : '${age}Y BDAY',
              longLabel: isVi
                  ? 'Sinh nhật $age tuổi (${anniv.day.toString().padLeft(2, '0')}/${anniv.month.toString().padLeft(2, '0')}/${anniv.year})'
                  : '${enOrdinal(age)} birthday (${anniv.year}-${anniv.month.toString().padLeft(2, '0')}-${anniv.day.toString().padLeft(2, '0')})',
              unlockDateLocal: localDt,
            ),
          );
        }
      }
      if (upcoming.length >= 3) {
        final first = upcoming.first;
        final last = upcoming.last;
        final mid = upcoming[upcoming.length ~/ 2];
        if (mid.shortLabel != first.shortLabel &&
            mid.shortLabel != last.shortLabel) {
          return [first, mid, last];
        }
        return upcoming.take(3).toList();
      }
      if (upcoming.isNotEmpty) return upcoming;
    }

    return toPersonaProfile().timeLockPresets(now, isVi: isVi);
  }

  PersonaProfile toPersonaProfile() {
    return PersonaProfile(
      persona: kind.toPersona(),
      onboarded: true,
      subjectName: name,
      anchorDateYmd: anchorDateYmd ?? secondaryDateYmd,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'kind': kind.name,
      'name': name,
      'cover_path': coverPath,
      'anchor_date': anchorDateYmd,
      'secondary_date': secondaryDateYmd,
      'timezone_id': timezoneId,
      'config_json': configJson,
      'sort_order': sortOrder,
      'is_archived': isArchived ? 1 : 0,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory JotlookSpace.fromMap(Map<String, dynamic> map) {
    return JotlookSpace(
      id: map['id'] as String,
      kind: JotlookSpaceKindX.fromKey(map['kind'] as String?),
      name: (map['name'] as String?) ?? '',
      coverPath: map['cover_path'] as String?,
      anchorDateYmd: map['anchor_date'] as String?,
      secondaryDateYmd: map['secondary_date'] as String?,
      timezoneId: map['timezone_id'] as String?,
      configJson: (map['config_json'] as String?) ?? '{}',
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      isArchived: ((map['is_archived'] as num?)?.toInt() ?? 0) == 1,
      createdAt: (map['created_at'] as num?)?.toInt() ?? 0,
      updatedAt: (map['updated_at'] as num?)?.toInt() ?? 0,
    );
  }

  JotlookSpace copyWith({
    String? id,
    JotlookSpaceKind? kind,
    String? name,
    String? coverPath,
    bool clearCoverPath = false,
    String? anchorDateYmd,
    bool clearAnchorDate = false,
    String? secondaryDateYmd,
    bool clearSecondaryDate = false,
    String? timezoneId,
    String? configJson,
    int? sortOrder,
    bool? isArchived,
    int? createdAt,
    int? updatedAt,
  }) {
    return JotlookSpace(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      name: name ?? this.name,
      coverPath: clearCoverPath ? null : (coverPath ?? this.coverPath),
      anchorDateYmd:
          clearAnchorDate ? null : (anchorDateYmd ?? this.anchorDateYmd),
      secondaryDateYmd: clearSecondaryDate
          ? null
          : (secondaryDateYmd ?? this.secondaryDateYmd),
      timezoneId: timezoneId ?? this.timezoneId,
      configJson: configJson ?? this.configJson,
      sortOrder: sortOrder ?? this.sortOrder,
      isArchived: isArchived ?? this.isArchived,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  static DateTime? _parseCivilUtc(String? ymd) {
    final raw = ymd?.trim();
    if (raw == null || raw.length < 10) return null;
    try {
      final local = parseLocalDate(raw);
      return DateTime.utc(local.year, local.month, local.day);
    } catch (_) {
      return null;
    }
  }
}
