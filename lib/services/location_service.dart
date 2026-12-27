import 'dart:async';
import 'dart:io';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class ResolvedLocation {
  const ResolvedLocation({
    required this.lat,
    required this.lng,
    this.label,
  });

  final double lat;
  final double lng;
  final String? label;
}

class LocationService {
  LocationService._();
  static final LocationService instance = LocationService._();

  Position? _cachedPosition;
  DateTime? _cachedAt;
  Future<LocationPermission>? _pendingPermissionFuture;
  Future<Position?>? _pendingFetchFuture;

  /// Returns a recently fetched position synchronously (valid for 3 minutes)
  /// so rapid-fire captures attach accurate GPS coordinates in 0ms!
  Position? get recentCachedPosition {
    final pos = _cachedPosition;
    final at = _cachedAt;
    if (pos == null || at == null) return null;
    if (DateTime.now().difference(at) > const Duration(minutes: 3)) {
      return null;
    }
    return pos;
  }

  /// Serialized permission check/request so rapid parallel captures NEVER
  /// collide with `PermissionRequestInProgressException`.
  Future<bool> ensureForegroundPermission({
    bool requestIfDenied = true,
  }) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return false;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && requestIfDenied) {
        _pendingPermissionFuture ??= Geolocator.requestPermission();
        try {
          permission = await _pendingPermissionFuture!;
        } finally {
          _pendingPermissionFuture = null;
        }
      }
      return permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
    } catch (_) {
      return false;
    }
  }

  /// Warms up foreground location cache cleanly on camera open so the first
  /// photo captured indoors already has a fast network/fused GPS fix ready.
  Future<Position?> warmUpForegroundLocation({
    bool requestPermission = false,
  }) {
    return getQuickForegroundPosition(requestPermission: requestPermission);
  }

  /// Foreground-only location fetch (never requests background permission).
  /// Uses a 3-tier indoor-resilient strategy:
  /// 1. Instant 0ms recent in-memory cache (<3 min)
  /// 2. Fused low/medium network+GPS fix (works indoors in <1s on Android)
  /// 3. OS last-known position / native Android LocationManager network fallback
  Future<Position?> getQuickForegroundPosition({
    bool requestPermission = true,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final cached = recentCachedPosition;
      if (cached != null) return cached;
    }

    // Deduplicate concurrent fetches from rapid-fire shots
    final existing = _pendingFetchFuture;
    if (existing != null) return existing;

    final future = _fetchPositionInternal(requestPermission: requestPermission);
    _pendingFetchFuture = future;
    try {
      final result = await future;
      if (result != null) {
        _cachedPosition = result;
        _cachedAt = DateTime.now();
      }
      return result;
    } finally {
      if (identical(_pendingFetchFuture, future)) {
        _pendingFetchFuture = null;
      }
    }
  }

  Future<Position?> _fetchPositionInternal({
    required bool requestPermission,
  }) async {
    try {
      final allowed = await ensureForegroundPermission(
        requestIfDenied: requestPermission,
      );
      if (!allowed) return null;

      Position? lastKnown;
      try {
        lastKnown = await Geolocator.getLastKnownPosition();
      } catch (_) {}

      // If OS already has a fresh fix (< 2 min old), return immediately!
      if (lastKnown != null) {
        final age = DateTime.now().difference(lastKnown.timestamp);
        if (age.abs() < const Duration(minutes: 2)) {
          return lastKnown;
        }
      }

      // Tier 1: Balanced/low-power fused fix (Wi-Fi + Cell + GPS -> works indoors!)
      try {
        final settings = Platform.isAndroid
            ? AndroidSettings(
                accuracy: LocationAccuracy.low,
                timeLimit: const Duration(seconds: 7),
              )
            : const LocationSettings(
                accuracy: LocationAccuracy.medium,
                timeLimit: Duration(seconds: 7),
              );
        return await Geolocator.getCurrentPosition(locationSettings: settings);
      } catch (_) {}

      // Tier 2 (Android): Fallback to built-in LocationManager (works without GMS!)
      if (Platform.isAndroid) {
        try {
          return await Geolocator.getCurrentPosition(
            locationSettings: AndroidSettings(
              accuracy: LocationAccuracy.low,
              forceLocationManager: true,
              timeLimit: const Duration(seconds: 6),
            ),
          );
        } catch (_) {}
      }

      // Tier 3: Fall back to last known OS position (better than losing the pin!)
      return lastKnown;
    } catch (_) {
      return null;
    }
  }

  /// Uses OS native geocoder once at capture/import time.
  /// Never throws; returns null when offline or unavailable.
  Future<String?> reverseGeocodeConcise(double lat, double lng) async {
    try {
      final placemarks = await Geocoding()
          .placemarkFromCoordinates(lat, lng)
          .timeout(const Duration(seconds: 5));
      if (placemarks.isEmpty) return null;
      final p = placemarks.first;

      final parts = <String>[];
      final local = (p.subAdministrativeArea?.trim().isNotEmpty ?? false)
          ? p.subAdministrativeArea!.trim()
          : (p.locality?.trim().isNotEmpty ?? false)
              ? p.locality!.trim()
              : (p.subLocality?.trim() ?? '');
      final admin = p.administrativeArea?.trim() ?? '';

      if (local.isNotEmpty) parts.add(local);
      if (admin.isNotEmpty && admin != local) parts.add(admin);
      if (parts.isEmpty && (p.country?.trim().isNotEmpty ?? false)) {
        parts.add(p.country!.trim());
      }
      return parts.isEmpty ? null : parts.join(', ');
    } catch (_) {
      return null;
    }
  }
}
