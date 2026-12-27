import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/geo_math.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../core/widgets/tag_icon_widget.dart';
import '../../data/models/journey.dart';
import '../../data/models/moment.dart';
import '../../services/audio_bite_service.dart';
import '../../services/location_service.dart';
import '../calendar/day_timeline_screen.dart';

enum MapRangeFilter { month, year, all }

class PhotoMapView extends StatefulWidget {
  const PhotoMapView({
    super.key,
    required this.moments,
    required this.journeys,
    required this.selectedYear,
    required this.selectedMonth,
    required this.l10n,
    this.offlineOnly = false,
  });

  final List<Moment> moments;
  final List<Journey> journeys;
  final int selectedYear;
  final int selectedMonth;
  final AppL10n l10n;
  final bool offlineOnly;

  @override
  State<PhotoMapView> createState() => _PhotoMapViewState();
}

class _PhotoMapViewState extends State<PhotoMapView>
    with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  MapRangeFilter _range = MapRangeFilter.month;
  String? _journeyFilter;
  double _currentZoom = 13.0;
  bool _mapReady = false;
  bool _locationPermissionGranted = true;
  String _lastAutoFitKey = '';

  // Animated Route Replay state (speed selector + Reduce Motion support)
  bool _replaying = false;
  int _replayIndex = 0;
  double _replaySpeed = 1.0; // 0.5x, 1.0x, 2.0x
  bool _showListFallback = false;
  List<Moment> _replayStops = const [];
  Timer? _replayTimer;
  late final AnimationController _flightCtrl;
  late final AnimationController _pulseCtrl;
  LatLng? _flightFrom;
  LatLng? _flightTo;
  double _flightFromZoom = 14.0;
  double _flightToZoom = 14.5;

  Uint8List? _fallbackDarkTile;
  Uint8List? _fallbackLightTile;

  // Desaturated warm-paper filter for Light mode OSM tiles
  static const ColorFilter _lightMapFilter = ColorFilter.matrix(<double>[
    0.58, 0.32, 0.10, 0, 12,
    0.26, 0.62, 0.12, 0, 10,
    0.22, 0.30, 0.46, 0, 6,
    0,    0,    0,    1, 0,
  ]);

  // Calibrated Obsidian Darkroom monochrome filter for Dark mode OSM tiles
  // (rich #0F1014 ground matching #08080A canvas with crisp silver labels).
  static const ColorFilter _darkMapFilter = ColorFilter.matrix(<double>[
    -0.52, -0.30, -0.10, 0, 238,
    -0.28, -0.54, -0.10, 0, 238,
    -0.22, -0.28, -0.42, 0, 244,
    0,      0,     0,    1, 0,
  ]);

  @override
  void initState() {
    super.initState();
    _flightCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 920),
    )..addListener(_onFlightTick);
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _prepareFallbackTiles();
    _refreshLocationPermissionState();
  }

  @override
  void dispose() {
    _replayTimer?.cancel();
    unawaited(AudioBiteService.instance.stopPlayback());
    _flightCtrl.removeListener(_onFlightTick);
    _flightCtrl.dispose();
    _pulseCtrl.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _onFlightTick() {
    if (!_mapReady || _flightFrom == null || _flightTo == null) return;
    final t = kEditorialCurve.transform(_flightCtrl.value);
    final lat = ui.lerpDouble(_flightFrom!.latitude, _flightTo!.latitude, t)!;
    final lng = ui.lerpDouble(_flightFrom!.longitude, _flightTo!.longitude, t)!;
    final zoom = ui.lerpDouble(_flightFromZoom, _flightToZoom, t)!;
    _mapController.move(LatLng(lat, lng), zoom);
  }

  void _animateCameraTo(LatLng target, double targetZoom) {
    if (!_mapReady) return;
    if (JotlookMotion.reduceMotion(context)) {
      _mapController.move(target, targetZoom);
      return;
    }
    _flightFrom = _mapController.camera.center;
    _flightTo = target;
    _flightFromZoom = _mapController.camera.zoom;
    _flightToZoom = targetZoom;
    _flightCtrl.forward(from: 0.0);
  }

  void _playStopAudioIfAny(Moment stop) {
    unawaited(AudioBiteService.instance.stopPlayback());
    if (stop.hasAudio) {
      unawaited(
        AudioBiteService.instance.togglePlayback(
          momentId: stop.id,
          relativeAudioPath: stop.audioPath!,
        ),
      );
    }
  }

  void _startRouteReplay(List<Moment> stops) {
    if (stops.length < 2 || !_mapReady) return;
    _replayTimer?.cancel();
    HapticFeedback.mediumImpact();
    setState(() {
      _replaying = true;
      _replayStops = List<Moment>.from(stops);
      _replayIndex = 0;
    });
    _pulseCtrl.repeat(reverse: true);
    final targetZoom = _currentZoom.clamp(13.8, 15.6);
    final first = _replayStops[0];
    _animateCameraTo(LatLng(first.lat!, first.lng!), targetZoom);
    _playStopAudioIfAny(first);
    _scheduleNextReplayStep(targetZoom, dwellMs: first.hasAudio ? 3400 : 2050);
  }

  void _scheduleNextReplayStep(double targetZoom, {int dwellMs = 2050}) {
    _replayTimer?.cancel();
    final adjustedMs = (dwellMs / _replaySpeed).round().clamp(650, 7000);
    _replayTimer = Timer(Duration(milliseconds: adjustedMs), () {
      if (!mounted || !_replaying) return;
      final nextIdx = _replayIndex + 1;
      if (nextIdx >= _replayStops.length) {
        _stopRouteReplay(fitAfter: true);
        return;
      }
      HapticFeedback.selectionClick();
      setState(() => _replayIndex = nextIdx);
      final stop = _replayStops[nextIdx];
      _animateCameraTo(LatLng(stop.lat!, stop.lng!), targetZoom);
      _playStopAudioIfAny(stop);
      _scheduleNextReplayStep(
        targetZoom,
        dwellMs: stop.hasAudio ? 3400 : 2050,
      );
    });
  }

  void _stopRouteReplay({bool fitAfter = false}) {
    _replayTimer?.cancel();
    _replayTimer = null;
    _flightCtrl.stop();
    _pulseCtrl.stop();
    unawaited(AudioBiteService.instance.stopPlayback());
    if (_replaying && mounted) {
      setState(() => _replaying = false);
    }
    if (fitAfter && mounted) {
      _fitCameraToMoments(_filteredGeoMoments());
    }
  }

  @override
  void didUpdateWidget(covariant PhotoMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleAutoFitIfNeeded();
  }

  Future<void> _refreshLocationPermissionState() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      final perm = await Geolocator.checkPermission();
      final ok = serviceEnabled &&
          (perm == LocationPermission.whileInUse ||
              perm == LocationPermission.always);
      if (mounted && ok != _locationPermissionGranted) {
        setState(() => _locationPermissionGranted = ok);
      }
    } catch (_) {}
  }

  Future<void> _requestLocationAccess() async {
    HapticFeedback.lightImpact();
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        await Geolocator.openLocationSettings();
        return;
      }
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.deniedForever) {
        await Geolocator.openAppSettings();
        return;
      }
      final granted = await LocationService.instance.ensureForegroundPermission(
        requestIfDenied: true,
      );
      if (granted) {
        unawaited(
          LocationService.instance.warmUpForegroundLocation(
            requestPermission: false,
          ),
        );
      }
      await _refreshLocationPermissionState();
    } catch (_) {}
  }

  void _fitCameraToMoments(List<Moment> geoMoments) {
    if (!_mapReady || geoMoments.isEmpty) return;
    if (geoMoments.length == 1) {
      final m = geoMoments.first;
      _mapController.move(LatLng(m.lat!, m.lng!), 14.5);
      return;
    }
    var minLat = geoMoments.first.lat!;
    var maxLat = minLat;
    var minLng = geoMoments.first.lng!;
    var maxLng = minLng;
    for (final m in geoMoments) {
      if (m.lat! < minLat) minLat = m.lat!;
      if (m.lat! > maxLat) maxLat = m.lat!;
      if (m.lng! < minLng) minLng = m.lng!;
      if (m.lng! > maxLng) maxLng = m.lng!;
    }
    if ((maxLat - minLat).abs() < 0.0008 && (maxLng - minLng).abs() < 0.0008) {
      _mapController.move(LatLng(maxLat, maxLng), 15.0);
      return;
    }
    final bounds = LatLngBounds(
      LatLng(minLat, minLng),
      LatLng(maxLat, maxLng),
    );
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: const EdgeInsets.fromLTRB(56, 92, 56, 160),
        maxZoom: 15.5,
      ),
    );
  }

  void _scheduleAutoFitIfNeeded() {
    final geoMoments = _filteredGeoMoments();
    final key =
        '${_range.name}|$_journeyFilter|${geoMoments.length}|${geoMoments.isNotEmpty ? geoMoments.last.id : ''}';
    if (key == _lastAutoFitKey) return;
    _lastAutoFitKey = key;
    if (geoMoments.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _mapReady) {
        _fitCameraToMoments(geoMoments);
      }
    });
  }

  Future<void> _prepareFallbackTiles() async {
    _fallbackDarkTile = await _buildGridTilePng(
      bg: const Color(0xFF111D2B),
      grid: const Color(0xFF23394D),
    );
    _fallbackLightTile = await _buildGridTilePng(
      bg: const Color(0xFFF5F9FC),
      grid: const Color(0xFFDCE8F2),
    );
    if (mounted) setState(() {});
  }

  Future<Uint8List> _buildGridTilePng({
    required Color bg,
    required Color grid,
  }) async {
    const size = 256.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, size, size));
    canvas.drawRect(const Rect.fromLTWH(0, 0, size, size), Paint()..color = bg);
    final linePaint = Paint()
      ..color = grid
      ..strokeWidth = 0.8;
    for (var i = 0.0; i <= size; i += 64.0) {
      canvas.drawLine(Offset(i, 0), Offset(i, size), linePaint);
      canvas.drawLine(Offset(0, i), Offset(size, i), linePaint);
    }
    final pic = recorder.endRecording();
    final img = await pic.toImage(256, 256);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  }

  List<Moment> _filteredGeoMoments() {
    final monthPrefix =
        '${widget.selectedYear.toString().padLeft(4, '0')}-${widget.selectedMonth.toString().padLeft(2, '0')}-';
    final yearPrefix = '${widget.selectedYear.toString().padLeft(4, '0')}-';

    return widget.moments.where((m) {
      if (!m.hasVisibleCoordinates || m.isSealed) return false;
      if (_journeyFilter != null && m.journeyId != _journeyFilter) return false;
      switch (_range) {
        case MapRangeFilter.month:
          return m.localDate.startsWith(monthPrefix);
        case MapRangeFilter.year:
          return m.localDate.startsWith(yearPrefix);
        case MapRangeFilter.all:
          return true;
      }
    }).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  List<List<Moment>> _clusterMoments(List<Moment> sorted, double zoom) {
    if (sorted.isEmpty) return const [];
    final cellDeg = 12.0 / math.pow(2.0, zoom.clamp(2.0, 18.0));
    final buckets = <String, List<Moment>>{};
    for (final m in sorted) {
      final gx = (m.lat! / cellDeg).floor();
      final gy = (m.lng! / cellDeg).floor();
      buckets.putIfAbsent('$gx:$gy', () => []).add(m);
    }
    return buckets.values.toList();
  }

  Future<void> _openFilterSheet() async {
    _stopRouteReplay();
    final tokens = context.tokens;
    await showJotlookFrostedSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const JotlookSheetHandle(),
                Text(
                  widget.l10n.isVi ? 'Khoảng thời gian' : 'Time range',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 10),
                JotlookSlidingSegment<MapRangeFilter>(
                  value: _range,
                  height: 38,
                  borderRadius: 11,
                  options: [
                    (MapRangeFilter.month, widget.l10n.mapFilterMonth),
                    (MapRangeFilter.year, widget.l10n.mapFilterYear),
                    (MapRangeFilter.all, widget.l10n.mapFilterAll),
                  ],
                  onChanged: (mode) {
                    setState(() => _range = mode);
                    setSheetState(() {});
                    _scheduleAutoFitIfNeeded();
                  },
                ),
                if (widget.journeys.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text(
                    widget.l10n.isVi ? 'Lọc theo Tag' : 'Filter by Tag',
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _sheetTagOption(
                        tokens: tokens,
                        selected: _journeyFilter == null,
                        label: widget.l10n.isVi ? 'Tất cả' : 'All',
                        onTap: () {
                          setState(() => _journeyFilter = null);
                          setSheetState(() {});
                        },
                      ),
                      for (final j in widget.journeys)
                        _sheetTagOption(
                          tokens: tokens,
                          selected: _journeyFilter == j.id,
                          iconName: j.iconName,
                          label: j.name,
                          onTap: () {
                            setState(() {
                              _journeyFilter =
                                  _journeyFilter == j.id ? null : j.id;
                            });
                            setSheetState(() {});
                          },
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sheetTagOption({
    required JotlookThemeTokens tokens,
    required bool selected,
    String? iconName,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? tokens.textPrimary : tokens.slotEmpty,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (iconName != null) ...[
              TagIconGlyph(
                iconName: iconName,
                size: 13,
                color: selected ? tokens.background : tokens.textMuted,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? tokens.background : tokens.textPrimary,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showClusterSheet(
    List<Moment> items,
    Map<String, Journey> journeyById,
  ) async {
    final tokens = context.tokens;
    await showJotlookFrostedSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const JotlookSheetHandle(bottomMargin: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 16,
                    thickness: 0.5,
                    color: tokens.hairline,
                  ),
                  itemBuilder: (_, idx) {
                    final m = items[idx];
                    final j =
                        m.journeyId != null ? journeyById[m.journeyId!] : null;
                    final blob = m.effectiveBlobSpec;
                    return JotlookTapScale(
                      scaleDown: 0.985,
                      onTap: () {
                        Navigator.pop(ctx);
                        Navigator.of(context).push(
                          JotlookPageRoute(
                            direction: JotlookSlideDirection.fromRight,
                            builder: (_) => DayTimelineScreen(
                              initialLocalDate: m.localDate,
                            ),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 48,
                              height: 48,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  ClipPath(
                                    clipper: OrganicBlobClipper(blob),
                                    child: RelativeImage(
                                      relativePath: m.thumbPath,
                                      cacheWidth: 160,
                                    ),
                                  ),
                                  IgnorePointer(
                                    child: CustomPaint(
                                      painter: OrganicBlobBorderPainter(
                                        spec: blob,
                                        color: tokens.hairline,
                                        strokeWidth: 0.85,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      if (j != null) ...[
                                        TagIconGlyph(
                                          iconName: j.iconName,
                                          size: 13,
                                          color: tokens.textPrimary,
                                        ),
                                        const SizedBox(width: 5),
                                      ],
                                      Expanded(
                                        child: Text(
                                          m.caption.isEmpty
                                              ? m.localDate
                                              : m.caption,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: tokens.textPrimary,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${m.localDate} · ${formatTimeHm(m.createdDateTime)}'
                                    '${(m.locationLabel ?? '').isNotEmpty ? ' · ${m.locationLabel}' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: jotlookNumericStyle(
                                      color: tokens.textMuted,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (m.hasAudio) ...[
                              const SizedBox(width: 8),
                              JotlookAudioWavePill(
                                momentId: m.id,
                                relativeAudioPath: m.audioPath!,
                                isVi: widget.l10n.isVi,
                                compact: true,
                              ),
                            ],
                            const SizedBox(width: 4),
                            Icon(
                              LucideIcons.chevronRight,
                              size: 16,
                              color: tokens.textMuted,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    unawaited(AudioBiteService.instance.stopPlayback());
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final geoMoments = _filteredGeoMoments();
    final totalGeoAllTime = widget.moments
        .where((m) => m.hasVisibleCoordinates && !m.isSealed)
        .length;
    final journeyById = {for (final j in widget.journeys) j.id: j};
    final geoStats = computeGeoStats(
      geoMoments.map((m) => GeoPointSimple(m.lat!, m.lng!)).toList(),
    );

    final center = geoMoments.isNotEmpty
        ? LatLng(geoMoments.last.lat!, geoMoments.last.lng!)
        : const LatLng(21.0285, 105.8542);

    _scheduleAutoFitIfNeeded();

    final clusters = _clusterMoments(geoMoments, _currentZoom);
    final polylinePoints =
        geoMoments.map((m) => LatLng(m.lat!, m.lng!)).toList();
    final activeReplayMoment = _replaying &&
            _replayIndex >= 0 &&
            _replayIndex < _replayStops.length
        ? _replayStops[_replayIndex]
        : null;
    final replayProgressPoints = _replaying
        ? _replayStops
            .take(_replayIndex + 1)
            .map((m) => LatLng(m.lat!, m.lng!))
            .toList()
        : const <LatLng>[];

    final fallback = tokens.isDark ? _fallbackDarkTile : _fallbackLightTile;
    final activeTag = _journeyFilter != null ? journeyById[_journeyFilter!] : null;
    final rangeLabel = switch (_range) {
      MapRangeFilter.month => widget.l10n.mapFilterMonth,
      MapRangeFilter.year => widget.l10n.mapFilterYear,
      MapRangeFilter.all => widget.l10n.mapFilterAll,
    };

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: center,
            initialZoom: geoMoments.isEmpty ? 11.5 : 14.2,
            onTap: (_, _) {
              if (_replaying) _stopRouteReplay();
            },
            onMapEvent: (event) {
              if (!_replaying) return;
              if (event.source == MapEventSource.dragStart ||
                  event.source == MapEventSource.onDrag ||
                  event.source == MapEventSource.multiFingerGestureStart ||
                  event.source == MapEventSource.onMultiFinger) {
                _stopRouteReplay();
              }
            },
            onMapReady: () {
              _mapReady = true;
              final current = _filteredGeoMoments();
              if (current.isNotEmpty) {
                _fitCameraToMoments(current);
              }
            },
            onPositionChanged: (camera, _) {
              if ((camera.zoom - _currentZoom).abs() > 0.4) {
                setState(() => _currentZoom = camera.zoom);
              }
            },
          ),
          children: [
            // 100% Keyless OpenStreetMap tiles (strictly skips network when offlineOnly = true!)
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.phd.jotlook',
              tileProvider: _LocalOsmTileProvider(
                fallbackTileBytes: fallback,
                offlineOnly: widget.offlineOnly,
              ),
              tileBuilder: (context, tileWidget, tile) => ColorFiltered(
                colorFilter: tokens.isDark ? _darkMapFilter : _lightMapFilter,
                child: tileWidget,
              ),
            ),
            if (polylinePoints.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: polylinePoints,
                    strokeWidth: _replaying ? 1.5 : 2.0,
                    color: tokens.textPrimary.withValues(
                      alpha: _replaying ? 0.24 : 0.78,
                    ),
                  ),
                  if (replayProgressPoints.length >= 2)
                    Polyline(
                      points: replayProgressPoints,
                      strokeWidth: 2.8,
                      color: tokens.brandAccent,
                    ),
                ],
              ),
            MarkerLayer(
              markers: [
                for (final cluster in clusters)
                  () {
                    final latest = cluster.last;
                    final isReplayActive = activeReplayMoment != null &&
                        cluster.any((m) => m.id == activeReplayMoment.id);
                    final displayMoment =
                        isReplayActive ? activeReplayMoment : latest;
                    final blob = displayMoment.effectiveBlobSpec;
                    return Marker(
                      point: LatLng(displayMoment.lat!, displayMoment.lng!),
                      width: 66,
                      height: 66,
                      child: JotlookLiquidTap(
                        scaleDown: 0.90,
                        wobbleIntensity: 0.06,
                        onTap: () {
                          if (_replaying) _stopRouteReplay();
                          _showClusterSheet(cluster, journeyById);
                        },
                        child: AnimatedScale(
                          scale: isReplayActive ? 1.18 : 1.0,
                          duration: const Duration(milliseconds: 300),
                          curve: kEditorialCurve,
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              if (isReplayActive)
                                AnimatedBuilder(
                                  animation: _pulseCtrl,
                                  builder: (_, _) {
                                    final p = _pulseCtrl.value;
                                    return Container(
                                      width: 52 + 12 * p,
                                      height: 52 + 12 * p,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: tokens.brandAccent.withValues(
                                            alpha: 0.65 * (1.0 - p * 0.65),
                                          ),
                                          width: 1.8,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              SizedBox(
                                width: 48,
                                height: 48,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    CustomPaint(
                                      painter: _MapOrganicPinShadowPainter(
                                        spec: blob,
                                        shadowColor: Colors.black.withValues(
                                          alpha: tokens.isDark ? 0.52 : 0.24,
                                        ),
                                      ),
                                    ),
                                    ClipPath(
                                      clipper: OrganicBlobClipper(blob),
                                      child: RelativeImage(
                                        relativePath: displayMoment.thumbPath,
                                        cacheWidth: 140,
                                      ),
                                    ),
                                    IgnorePointer(
                                      child: CustomPaint(
                                        painter: OrganicBlobBorderPainter(
                                          spec: blob,
                                          color: isReplayActive
                                              ? tokens.brandAccent
                                              : tokens.textPrimary,
                                          strokeWidth:
                                              isReplayActive ? 2.4 : 1.75,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (cluster.length > 1)
                                Positioned(
                                  right: 4,
                                  top: 4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5.5,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tokens.brandAccentAccessible,
                                      borderRadius: JotlookRadius.brFull,
                                    ),
                                    child: Text(
                                      '${cluster.length}',
                                      style: JotlookTypography.numeric(
                                        Colors.white,
                                        size: 9.5,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }(),
              ],
            ),
          ],
        ),

        // Offline-safe Place List overlay (Section 11 & T16) — placed BELOW top-right
        // controls in Stack Z-order so the Map/List toggle button stays accessible!
        if (_showListFallback && geoMoments.isNotEmpty)
          Positioned.fill(
            child: ColoredBox(
              color: tokens.background,
              child: JotlookResponsiveBody(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 72, 16, 130),
                  itemCount: geoMoments.length,
                  itemBuilder: (_, idx) {
                    final m = geoMoments[geoMoments.length - 1 - idx];
                    return JotlookSurfaceCard(
                      margin: const EdgeInsets.only(bottom: JotlookSpacing.s8),
                      padding: const EdgeInsets.all(JotlookSpacing.s12),
                      child: InkWell(
                        onTap: () => Navigator.of(context).push(
                          JotlookPageRoute(
                            direction: JotlookSlideDirection.fromRight,
                            builder: (_) =>
                                DayTimelineScreen(initialLocalDate: m.localDate),
                          ),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: JotlookRadius.brSm,
                              child: SizedBox(
                                width: 44,
                                height: 44,
                                child: RelativeImage(
                                  relativePath: m.thumbPath,
                                  cacheWidth: 120,
                                ),
                              ),
                            ),
                            const SizedBox(width: JotlookSpacing.s12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (m.locationLabel ?? '').isNotEmpty
                                        ? m.locationLabel!
                                        : '${m.lat!.toStringAsFixed(4)}, ${m.lng!.toStringAsFixed(4)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: JotlookTypography.body(
                                      tokens.textPrimary,
                                    ).copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  Text(
                                    '${m.localDate} · ${formatTimeHm(m.createdDateTime)}',
                                    style: JotlookTypography.numeric(
                                      tokens.textSecondary,
                                      size: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              LucideIcons.chevronRight,
                              size: 16,
                              color: tokens.textMuted,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),

        // Subtle top atmospheric edge dissolve into the Top Bar (zero hard cut)
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 28,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    tokens.background.withValues(alpha: 0.78),
                    tokens.background.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
        ),

        // Single clean Frosted Glass Filter capsule + Recenter + optional Replay
        Positioned(
          top: 14,
          right: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              JotlookTapScale(
                onTap: _openFilterSheet,
                child: JotlookFrostedPill(
                  borderRadius: 20,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.slidersHorizontal,
                        size: 13,
                        color: tokens.textPrimary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        activeTag != null
                            ? '$rangeLabel · ${activeTag.name}'
                            : rangeLabel,
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (geoMoments.isNotEmpty) ...[
                const SizedBox(height: 8),
                Semantics(
                  button: true,
                  label: widget.l10n.isVi ? 'Căn giữa bản đồ' : 'Recenter map',
                  child: JotlookTapScale(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _stopRouteReplay();
                      _fitCameraToMoments(geoMoments);
                    },
                    child: JotlookFrostedPill(
                      borderRadius: 18,
                      padding: const EdgeInsets.all(11),
                      child: Icon(
                        LucideIcons.crosshair,
                        size: 16,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
              if (geoMoments.length >= 2) ...[
                const SizedBox(height: 8),
                Semantics(
                  button: true,
                  label: _replaying
                      ? (widget.l10n.isVi
                          ? 'Dừng phát lại lộ trình'
                          : 'Stop route replay')
                      : (widget.l10n.isVi
                          ? 'Phát lại lộ trình'
                          : 'Play route replay'),
                  child: JotlookTapScale(
                    onTap: () {
                      if (_replaying) {
                        HapticFeedback.selectionClick();
                        _stopRouteReplay(fitAfter: true);
                      } else {
                        _startRouteReplay(geoMoments);
                      }
                    },
                    child: JotlookFrostedPill(
                      borderRadius: 18,
                      padding: const EdgeInsets.all(11),
                      child: Icon(
                        _replaying ? LucideIcons.square : LucideIcons.play,
                        size: 15,
                        color: _replaying
                            ? tokens.brandAccent
                            : tokens.textPrimary,
                      ),
                    ),
                  ),
                ),
                if (_replaying) ...[
                  const SizedBox(height: 8),
                  JotlookTapScale(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _replaySpeed = _replaySpeed == 1.0
                            ? 2.0
                            : (_replaySpeed == 2.0 ? 0.5 : 1.0);
                      });
                    },
                    child: JotlookFrostedPill(
                      borderRadius: 16,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      child: Text(
                        '${_replaySpeed == 0.5 ? '0.5' : _replaySpeed.toStringAsFixed(0)}×',
                        style: JotlookTypography.numeric(
                          tokens.brandAccent,
                          size: 11.5,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
              if (geoMoments.isNotEmpty) ...[
                const SizedBox(height: 8),
                Semantics(
                  button: true,
                  label: widget.l10n.isVi
                      ? 'Danh sách địa danh ngoại tuyến'
                      : 'Offline place list',
                  child: JotlookTapScale(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _showListFallback = !_showListFallback);
                    },
                    child: JotlookFrostedPill(
                      borderRadius: 18,
                      padding: const EdgeInsets.all(11),
                      child: Icon(
                        _showListFallback ? LucideIcons.map : LucideIcons.list,
                        size: 15,
                        color: _showListFallback
                            ? tokens.brandAccent
                            : tokens.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),

        if (geoMoments.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: JotlookFrostedPill(
                borderRadius: 18,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.l10n.mapNoCoords,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: tokens.textMuted,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                    if (totalGeoAllTime > 0 && _range != MapRangeFilter.all) ...[
                      const SizedBox(height: JotlookSpacing.s12),
                      JotlookButton(
                        label: widget.l10n.isVi
                            ? 'Xem tất cả ($totalGeoAllTime ảnh)'
                            : 'Show all ($totalGeoAllTime photos)',
                        variant: JotlookButtonVariant.primary,
                        size: JotlookButtonSize.sm,
                        onPressed: () {
                          setState(() {
                            _range = MapRangeFilter.all;
                            _journeyFilter = null;
                          });
                          _scheduleAutoFitIfNeeded();
                        },
                      ),
                    ] else if (!_locationPermissionGranted) ...[
                      const SizedBox(height: JotlookSpacing.s12),
                      JotlookButton(
                        label: widget.l10n.isVi
                            ? 'Bật quyền vị trí'
                            : 'Enable location',
                        icon: LucideIcons.mapPin,
                        variant: JotlookButtonVariant.primary,
                        size: JotlookButtonSize.sm,
                        onPressed: _requestLocationAccess,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

        // Quiet frosted story pill floating smoothly ONLY during Route Replay
        if (activeReplayMoment != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: MediaQuery.of(context).padding.bottom + 126,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              switchInCurve: kEditorialCurve,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.14),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              child: JotlookTapScale(
                key: ValueKey('replay_${activeReplayMoment.id}'),
                scaleDown: 0.98,
                onTap: () {
                  _stopRouteReplay();
                  Navigator.of(context).push(
                    JotlookPageRoute(
                      direction: JotlookSlideDirection.fromRight,
                      builder: (_) => DayTimelineScreen(
                        initialLocalDate: activeReplayMoment.localDate,
                      ),
                    ),
                  );
                },
                child: JotlookFrostedPill(
                  borderRadius: 18,
                  padding: const EdgeInsets.fromLTRB(9, 8, 13, 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 36,
                        height: 36,
                        child: ClipPath(
                          clipper: OrganicBlobClipper(
                            activeReplayMoment.effectiveBlobSpec,
                          ),
                          child: RelativeImage(
                            relativePath: activeReplayMoment.thumbPath,
                            cacheWidth: 120,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              activeReplayMoment.caption.trim().isNotEmpty
                                  ? activeReplayMoment.caption.trim()
                                  : ((activeReplayMoment.locationLabel ?? '')
                                          .isNotEmpty
                                      ? activeReplayMoment.locationLabel!
                                      : activeReplayMoment.localDate),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 1.5),
                            Text(
                              '${activeReplayMoment.localDate} · ${formatTimeHm(activeReplayMoment.createdDateTime)}'
                              '${(activeReplayMoment.locationLabel ?? '').isNotEmpty ? ' · ${activeReplayMoment.locationLabel}' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: jotlookNumericStyle(
                                color: tokens.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (activeReplayMoment.hasAudio) ...[
                        const SizedBox(width: 8),
                        JotlookAudioWavePill(
                          momentId: activeReplayMoment.id,
                          relativeAudioPath: activeReplayMoment.audioPath!,
                          isVi: widget.l10n.isVi,
                          compact: true,
                        ),
                      ],
                      const SizedBox(width: 8),
                      Text(
                        '${_replayIndex + 1}/${_replayStops.length}',
                        style: jotlookNumericStyle(
                          color: tokens.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

        // Frosted Summary capsule with explicit Haversine estimate disclosure
        Positioned(
          left: 16,
          right: 16,
          bottom: MediaQuery.of(context).padding.bottom + 84,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: JotlookFrostedPill(
                  borderRadius: 16,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  child: Text(
                    geoMoments.length < 2
                        ? (widget.l10n.isVi
                            ? '${geoStats.uniquePlacesCount} địa danh${widget.offlineOnly ? ' · Ngoại tuyến' : ''}'
                            : '${geoStats.uniquePlacesCount} place${widget.offlineOnly ? ' · Offline' : ''}')
                        : '${widget.l10n.mapSummary(geoStats.uniquePlacesCount, geoStats.totalDistanceKm)} (${widget.l10n.isVi ? 'ước tính' : 'est.'})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: jotlookNumericStyle(
                      color: tokens.textPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '© OpenStreetMap contributors',
                style: TextStyle(
                  color: tokens.textMuted.withValues(alpha: 0.8),
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LocalOsmTileProvider extends TileProvider {
  _LocalOsmTileProvider({
    required this.fallbackTileBytes,
    this.offlineOnly = false,
  });

  final Uint8List? fallbackTileBytes;
  final bool offlineOnly;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final url = getTileUrl(coordinates, options);
    return _OsmCachedTileImage(
      url: url,
      cacheKey: 'osm_${coordinates.z}_${coordinates.x}_${coordinates.y}',
      fallbackBytes: fallbackTileBytes,
      offlineOnly: offlineOnly,
    );
  }
}

class _OsmCachedTileImage extends ImageProvider<_OsmCachedTileImage> {
  const _OsmCachedTileImage({
    required this.url,
    required this.cacheKey,
    required this.fallbackBytes,
    this.offlineOnly = false,
  });

  // Shared pooled HttpClient honoring OSM Tile Usage Policy (max 2 conns/host).
  static final HttpClient _sharedClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 5)
    ..maxConnectionsPerHost = 2;

  final String url;
  final String cacheKey;
  final Uint8List? fallbackBytes;
  final bool offlineOnly;

  @override
  Future<_OsmCachedTileImage> obtainKey(ImageConfiguration configuration) {
    return Future.value(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _OsmCachedTileImage key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(decode),
      scale: 1.0,
    );
  }

  Future<ui.Codec> _loadAsync(ImageDecoderCallback decode) async {
    try {
      final cacheDir = await getTemporaryDirectory();
      final tileFile =
          File(p.join(cacheDir.path, 'osm_tiles', '$cacheKey.png'));
      if (await tileFile.exists()) {
        final bytes = await tileFile.readAsBytes();
        if (bytes.length > 100) {
          return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
        }
      }

      if (offlineOnly) {
        final fb = fallbackBytes ?? Uint8List(0);
        if (fb.isNotEmpty) {
          return await decode(await ui.ImmutableBuffer.fromUint8List(fb));
        }
      }

      final req = await _sharedClient.getUrl(Uri.parse(url));
      req.headers.set('User-Agent', 'Jotlook/2.0 (com.phd.jotlook)');
      final resp = await req.close().timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final bytes = await resp.fold<List<int>>(
          <int>[],
          (prev, chunk) => prev..addAll(chunk),
        );
        if (bytes.length > 100) {
          final u8 = Uint8List.fromList(bytes);
          await tileFile.parent.create(recursive: true);
          await tileFile.writeAsBytes(u8, flush: false);
          return await decode(await ui.ImmutableBuffer.fromUint8List(u8));
        }
      }
    } catch (_) {}

    final fb = fallbackBytes ?? Uint8List(0);
    if (fb.isNotEmpty) {
      return decode(await ui.ImmutableBuffer.fromUint8List(fb));
    }
    throw StateError('Tile unavailable');
  }

  @override
  bool operator ==(Object other) =>
      other is _OsmCachedTileImage &&
      other.cacheKey == cacheKey &&
      other.offlineOnly == offlineOnly &&
      identical(other.fallbackBytes, fallbackBytes);

  @override
  int get hashCode =>
      Object.hash(cacheKey, offlineOnly, identityHashCode(fallbackBytes));
}

class _MapOrganicPinShadowPainter extends CustomPainter {
  const _MapOrganicPinShadowPainter({
    required this.spec,
    required this.shadowColor,
  });

  final OrganicBlobSpec spec;
  final Color shadowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final path = OrganicBlobPathGenerator.buildPath(size, spec)
        .shift(const Offset(0, 3.5));
    canvas.drawPath(
      path,
      Paint()
        ..color = shadowColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7.0),
    );
  }

  @override
  bool shouldRepaint(covariant _MapOrganicPinShadowPainter oldDelegate) =>
      oldDelegate.spec != spec || oldDelegate.shadowColor != shadowColor;
}
