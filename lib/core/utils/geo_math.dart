import 'dart:math' as math;

class GeoPointSimple {
  const GeoPointSimple(this.lat, this.lng);

  final double lat;
  final double lng;
}

class GeoStats {
  const GeoStats({
    required this.totalDistanceKm,
    required this.uniquePlacesCount,
  });

  final double totalDistanceKm;
  final int uniquePlacesCount;
}

/// Pure-Dart Haversine distance in kilometers between two coordinates.
double haversineDistanceKm(
  double lat1,
  double lng1,
  double lat2,
  double lng2,
) {
  const earthRadiusKm = 6371.0;
  final dLat = _degToRad(lat2 - lat1);
  final dLng = _degToRad(lng2 - lng1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_degToRad(lat1)) *
          math.cos(_degToRad(lat2)) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return earthRadiusKm * c;
}

double _degToRad(double deg) => deg * (math.pi / 180.0);

/// Computes total chronological route distance (km) and unique places
/// clustered within [clusterRadiusMeters] (default 100m), 100% offline.
GeoStats computeGeoStats(
  List<GeoPointSimple> chronologicalPoints, {
  double clusterRadiusMeters = 100.0,
}) {
  if (chronologicalPoints.isEmpty) {
    return const GeoStats(totalDistanceKm: 0.0, uniquePlacesCount: 0);
  }

  var totalKm = 0.0;
  for (var i = 1; i < chronologicalPoints.length; i++) {
    final prev = chronologicalPoints[i - 1];
    final curr = chronologicalPoints[i];
    totalKm += haversineDistanceKm(prev.lat, prev.lng, curr.lat, curr.lng);
  }

  final clusterRadiusKm = clusterRadiusMeters / 1000.0;
  final clusters = <GeoPointSimple>[];

  for (final pt in chronologicalPoints) {
    var matched = false;
    for (final center in clusters) {
      if (haversineDistanceKm(pt.lat, pt.lng, center.lat, center.lng) <=
          clusterRadiusKm) {
        matched = true;
        break;
      }
    }
    if (!matched) {
      clusters.add(pt);
    }
  }

  return GeoStats(
    totalDistanceKm: totalKm,
    uniquePlacesCount: clusters.length,
  );
}
