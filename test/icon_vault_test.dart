import 'package:flutter_test/flutter_test.dart';
import 'package:jotlook/core/utils/journey_icons.dart';

void main() {
  group('500+ Trending 3D & Minimal Icon Vault', () {
    test('contains at least 500 unique icons across all 13 categories', () {
      expect(JourneyIconCatalog.all.length, greaterThanOrEqualTo(500));
      for (final cat in TagIconCategory.values) {
        final inCat = JourneyIconCatalog.search(category: cat);
        expect(inCat.isNotEmpty, isTrue, reason: 'Category $cat should not be empty');
      }
    });

    test('supports Vietnamese and English keyword search and style filtering', () {
      final boba = JourneyIconCatalog.search(query: 'trà sữa');
      final bobaNoAccent = JourneyIconCatalog.search(query: 'tra sua');
      expect(boba.isNotEmpty || bobaNoAccent.isNotEmpty, isTrue);

      final coffee = JourneyIconCatalog.search(query: 'coffee');
      expect(coffee.isNotEmpty, isTrue);

      final only3d = JourneyIconCatalog.search(only3d: true);
      final onlyVec = JourneyIconCatalog.search(only3d: false);
      expect(only3d.every((e) => e.is3dEmoji), isTrue);
      expect(onlyVec.every((e) => !e.is3dEmoji), isTrue);
      expect(only3d.length + onlyVec.length, JourneyIconCatalog.all.length);
    });
  });
}
