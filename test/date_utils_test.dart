import 'package:flutter_test/flutter_test.dart';
import 'package:jotlook/core/utils/date_utils.dart';

void main() {
  group('Date utils: streak & On This Day', () {
    test('computes consecutive day streak ending today', () {
      final now = DateTime(2026, 12, 20);
      final streak = computeCurrentStreak(
        {'2026-12-20', '2026-12-19', '2026-12-18', '2026-12-15'},
        now: now,
      );
      expect(streak, 3);
    });

    test('finds past-year On This Day memories sorted by most recent year', () {
      final now = DateTime(2026, 12, 20);
      final matches = findOnThisDayDates(
        ['2026-12-20', '2025-12-20', '2023-12-20', '2025-11-20'],
        now: now,
      );
      expect(matches.length, 2);
      expect(matches.first.localDate, '2025-12-20');
      expect(matches.first.yearsAgo, 1);
      expect(matches.last.localDate, '2023-12-20');
      expect(matches.last.yearsAgo, 3);
    });
  });
}
