import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/models.dart';
import '../providers/providers.dart';
import '../services/caching_tile_provider.dart';
import '../services/location_service.dart';
import '../theme.dart';

/// Map screen - dark CartoDB, driver position, active route, OFFLINE tile cache.
class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  final MapController _mapController = MapController();
  static const _plzenCenter = LatLng(49.7475, 13.3776);
  bool _downloading = false;
  String? _downloadStatus;

  @override
  Widget build(BuildContext context) {
    final stopsAsync = ref.watch(stopsProvider);
    final locationAsync = ref.watch(driverLocationProvider);
    final tripsAsync = ref.watch(tripsProvider);
    final tripIdx = ref.watch(activeTripIndexProvider);
    final stopIdx = ref.watch(currentStopIndexProvider);

    Trip? activeTrip;
    tripsAsync.whenData((trips) {
      if (trips.isNotEmpty) {
        activeTrip = tripIdx < trips.length ? trips[tripIdx] : trips.first;
      }
    });

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Mapa'),
        backgroundColor: const Color(0xFF111111),
        elevation: 0,
        actions: [          // Download offline tiles button
          IconButton(
            icon: _downloading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.download_rounded, size: 20),
            onPressed: _downloading ? null : _downloadOfflineTiles,
            tooltip: 'Stáhnout offline mapu',
          ),          IconButton(
            icon: const Icon(Icons.my_location_rounded, size: 20),
            onPressed: () {
              final loc = ref.read(locationServiceProvider).lastKnown;
              if (loc != null) {
                _mapController.move(LatLng(loc.lat, loc.lng), 15);
              }
            },
            tooltip: 'Moje poloha',
          ),
          IconButton(
            icon: const Icon(Icons.center_focus_strong_rounded, size: 20),
            onPressed: () => _mapController.move(_plzenCenter, 13),
            tooltip: 'Plze\u0148',
          ),
        ],
      ),
      body: Stack(
        children: [
          stopsAsync.when(
            data: (stops) =>
                _buildMap(stops, locationAsync, activeTrip, stopIdx),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Chyba: $e')),
          ),
          if (_downloadStatus != null)
            Positioned(
              bottom: 16,
              left: 16,
              right: 16,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E1E1E),
                  borderRadius: BorderRadius.circular(8),
                  border:
                      Border.all(color: const Color(0xFF3B82F6), width: 1),
                ),
                child: Text(
                  _downloadStatus!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Color(0xFFE5E7EB), fontSize: 13),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _downloadOfflineTiles() async {
    setState(() {
      _downloading = true;
      _downloadStatus = 'Stahuji mapové dlaždice Plzně...';
    });

    try {
      await CachingTileProvider.preCachePlzen(
        onProgress: (done, total) {
          if (mounted) {
            setState(() {
              _downloadStatus = 'Staženo $done / $total dlaždic';
            });
          }
        },
      );

      final size = await CachingTileProvider.getCacheSizeText();
      if (mounted) {
        setState(() {
          _downloadStatus = 'Offline mapa stažena ($size)';
          _downloading = false;
        });
        Future.delayed(const Duration(seconds: 3), () {
          if (mounted) setState(() => _downloadStatus = null);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _downloadStatus = 'Chyba stahování: $e';
          _downloading = false;
        });
      }
    }
  }

  Widget _buildMap(
    List<Stop> stops,
    AsyncValue<DriverLocation> locAsync,
    Trip? activeTrip,
    int currentStopIdx,
  ) {
    final markers = <Marker>[];

    locAsync.whenData((loc) {
      markers.add(Marker(
        point: LatLng(loc.lat, loc.lng),
        width: 36,
        height: 36,
        child: const _DriverMarker(),
      ));
    });

    final List<LatLng> routePoints = [];
    if (activeTrip != null) {
      for (int i = 0; i < activeTrip.stops.length; i++) {
        final ts = activeTrip.stops[i];
        final lat = ts.lat;
        final lng = ts.lng;
        if (lat != null && lng != null) {
          routePoints.add(LatLng(lat, lng));
          final isPassed = i < currentStopIdx;
          final isCurrent = i == currentStopIdx;
          markers.add(Marker(
            point: LatLng(lat, lng),
            width: isCurrent ? 40 : 28,
            height: isCurrent ? 40 : 28,
            child: _RouteStopMarker(
              name: ts.name,
              isPassed: isPassed,
              isCurrent: isCurrent,
            ),
          ));
        }
      }
    }

    final tripStopIds =
        activeTrip?.stops.map((s) => s.stopId).toSet() ?? {};
    for (final stop in stops) {
      if (tripStopIds.contains(stop.id)) continue;
      markers.add(Marker(
        point: LatLng(stop.lat, stop.lng),
        width: 14,
        height: 14,
        child: _SmallStopDot(name: stop.name),
      ));
    }

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: _plzenCenter,
        initialZoom: 13,
        minZoom: 11,
        maxZoom: 18,
        backgroundColor: const Color(0xFF0D1117),
      ),
      children: [
        TileLayer(
          urlTemplate:
              'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png',
          subdomains: const ['a', 'b', 'c', 'd'],
          retinaMode: true,
          userAgentPackageName: 'cz.pmdp.crisis',
          tileProvider: CachingTileProvider(),
        ),
        if (routePoints.length > 1)
          PolylineLayer(
            polylines: [
              Polyline(
                points: routePoints,
                color: AppTheme.primary.withValues(alpha: 0.6),
                strokeWidth: 3,
              ),
              if (currentStopIdx > 0 &&
                  currentStopIdx < routePoints.length)
                Polyline(
                  points:
                      routePoints.sublist(0, currentStopIdx + 1),
                  color: AppTheme.success.withValues(alpha: 0.8),
                  strokeWidth: 4,
                ),
            ],
          ),
        MarkerLayer(markers: markers),
      ],
    );
  }
}

class _DriverMarker extends StatelessWidget {
  const _DriverMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppTheme.primary,
        border: Border.all(color: Colors.white, width: 2),
      ),
    );
  }
}

class _RouteStopMarker extends StatelessWidget {
  final String name;
  final bool isPassed;
  final bool isCurrent;

  const _RouteStopMarker({
    required this.name,
    required this.isPassed,
    required this.isCurrent,
  });

  @override
  Widget build(BuildContext context) {
    final color = isPassed
        ? AppTheme.success
        : isCurrent
            ? AppTheme.accent
            : Colors.white;

    return Tooltip(
      message: name,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          border: Border.all(color: Colors.white, width: isCurrent ? 3 : 2),
        ),
      ),
    );
  }
}

class _SmallStopDot extends StatelessWidget {
  final String name;
  const _SmallStopDot({required this.name});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: name,
      child: Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.2),
        ),
      ),
    );
  }
}
