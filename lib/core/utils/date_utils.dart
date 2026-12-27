String formatLocalDate(DateTime dt) {
  final local = dt.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime parseLocalDate(String ymd) {
  final parts = ymd.split('-');
  if (parts.length != 3) return DateTime.now();
  final y = int.tryParse(parts[0]) ?? DateTime.now().year;
  final m = int.tryParse(parts[1]) ?? 1;
  final d = int.tryParse(parts[2]) ?? 1;
  return DateTime(y, m, d);
}

String formatTimeHm(DateTime dt) {
  final local = dt.toLocal();
  final h = local.hour.toString().padLeft(2, '0');
  final m = local.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

int daysInMonth(int year, int month) {
  return DateTime(year, month + 1, 0).day;
}

/// Monday = 1 .. Sunday = 7 -> 0-based offset for Mon-Sun calendar grid.
int firstWeekdayOffsetMon(int year, int month) {
  return DateTime(year, month, 1).weekday - 1;
}

/// Computes current consecutive-day streak ending today or yesterday.
int computeCurrentStreak(Set<String> populatedLocalDates, {DateTime? now}) {
  if (populatedLocalDates.isEmpty) return 0;
  final ref = (now ?? DateTime.now()).toLocal();
  var cursor = DateTime(ref.year, ref.month, ref.day);
  if (!populatedLocalDates.contains(formatLocalDate(cursor))) {
    cursor = cursor.subtract(const Duration(days: 1));
    if (!populatedLocalDates.contains(formatLocalDate(cursor))) {
      return 0;
    }
  }
  var streak = 0;
  while (populatedLocalDates.contains(formatLocalDate(cursor))) {
    streak++;
    cursor = cursor.subtract(const Duration(days: 1));
  }
  return streak;
}

class OnThisDayMatch {
  const OnThisDayMatch({
    required this.localDate,
    required this.yearsAgo,
  });

  final String localDate;
  final int yearsAgo;
}

/// Finds past dates matching today's MM-DD from prior years (sorted most recent first).
List<OnThisDayMatch> findOnThisDayDates(
  Iterable<String> localDates, {
  DateTime? now,
}) {
  final ref = (now ?? DateTime.now()).toLocal();
  final suffix =
      '-${ref.month.toString().padLeft(2, '0')}-${ref.day.toString().padLeft(2, '0')}';
  final matches = <String, int>{};
  for (final ymd in localDates) {
    if (!ymd.endsWith(suffix) || ymd.length != 10) continue;
    final y = int.tryParse(ymd.substring(0, 4));
    if (y != null && y < ref.year) {
      matches[ymd] = ref.year - y;
    }
  }
  final list = matches.entries
      .map((e) => OnThisDayMatch(localDate: e.key, yearsAgo: e.value))
      .toList()
    ..sort((a, b) => a.yearsAgo.compareTo(b.yearsAgo));
  return list;
}
