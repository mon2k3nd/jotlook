import 'package:flutter_test/flutter_test.dart';
import 'package:jotlook/core/utils/geo_math.dart';
import 'package:jotlook/data/models/moment.dart';

void main() {
  group('Haversine & 100m place clustering', () {
    test('zero distance for identical coordinates', () {
      final km = haversineDistanceKm(21.0285, 105.8542, 21.0285, 105.8542);
      expect(km, closeTo(0.0, 1e-6));
    });

    test('computes realistic distance between Hanoi and Ho Chi Minh City', () {
      final km = haversineDistanceKm(21.0285, 105.8542, 10.8231, 106.6297);
      expect(km, inInclusiveRange(1100.0, 1200.0));
    });

    test('clusters points within 100m into 1 unique place', () {
      final stats = computeGeoStats(const [
        GeoPointSimple(21.02850, 105.85420),
        GeoPointSimple(21.02875, 105.85435), // ~30m away
        GeoPointSimple(21.04500, 105.85420), // ~1.8km away
      ]);
      expect(stats.uniquePlacesCount, 2);
      expect(stats.totalDistanceKm, greaterThan(1.5));
    });

    test('handles empty coordinate list', () {
      final stats = computeGeoStats(const []);
      expect(stats.uniquePlacesCount, 0);
      expect(stats.totalDistanceKm, 0.0);
    });

    test('clearing locationLabel preserves GPS coordinates for Map pins', () {
      const m = Moment(
        id: 'm1',
        createdAt: 1700000000000,
        localDate: '2026-12-21',
        caption: 'Cafe',
        imagePath: 'images/m1.jpg',
        thumbPath: 'thumbs/m1.jpg',
        lat: 21.0285,
        lng: 105.8542,
        locationLabel: 'Hoàn Kiếm, Hà Nội',
        updatedAt: 1700000000000,
      );
      final edited = m.copyWith(
        caption: 'Cafe mới',
        locationLabel: null,
        clearLocationLabel: true,
      );
      expect(edited.locationLabel, isNull);
      expect(edited.lat, 21.0285);
      expect(edited.lng, 105.8542);
      expect(edited.hasVisibleCoordinates, isTrue);
    });
  });
}
