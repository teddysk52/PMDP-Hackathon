import 'dart:convert';
import 'package:hive/hive.dart';
import '../models/models.dart';
import '../services/local_asset_datasource.dart';
import '../services/local_db_datasource.dart';

class TimetableRepository {
  final LocalAssetDataSource _assetDs;
  final LocalDbDataSource _dbDs;
  Map<String, Stop>? _gtfsStopsCache;

  TimetableRepository(this._assetDs, this._dbDs);

  /// Load GTFS stops index for coordinate enrichment.
  Future<Map<String, Stop>> _getGtfsStopsIndex() async {
    if (_gtfsStopsCache != null) return _gtfsStopsCache!;
    final stops = await _assetDs.loadGtfsStops();
    _gtfsStopsCache = {for (final s in stops) s.id: s};
    return _gtfsStopsCache!;
  }

  /// Enrich trip stops with GPS coordinates from GTFS data if missing.
  Future<List<Trip>> _enrichWithCoordinates(List<Trip> trips) async {
    final index = await _getGtfsStopsIndex();
    // Also build a name-based lookup as fallback
    final byName = <String, Stop>{};
    for (final s in index.values) {
      byName[s.name.toLowerCase()] = s;
    }
    for (final trip in trips) {
      for (int i = 0; i < trip.stops.length; i++) {
        final ts = trip.stops[i];
        if (ts.lat == null || ts.lng == null) {
          // Try by stopId first, then by name
          final match = index[ts.stopId] ?? byName[ts.name.toLowerCase()];
          if (match != null) {
            trip.stops[i] = TripStop(
              stopId: ts.stopId,
              name: ts.name,
              arrivalTime: ts.arrivalTime,
              departureTime: ts.departureTime,
              isTerminus: ts.isTerminus,
              transfers: ts.transfers,
              lat: match.lat,
              lng: match.lng,
            );
          }
        }
      }
    }
    return trips;
  }

  /// Load trips — prioritizes synced timetable from server (timetable_jobs),
  /// then falls back to local DB (trips), then to bundled assets.
  Future<List<Trip>> loadTrips() async {
    // 1. Try synced timetable from server (highest priority)
    final syncedTrips = _loadSyncedTrips();
    if (syncedTrips.isNotEmpty) {
      final enriched = await _enrichWithCoordinates(syncedTrips);
      await _dbDs.saveTrips(enriched);
      return enriched;
    }

    // 2. Try local DB
    var trips = _dbDs.getTrips();
    if (trips.isNotEmpty) {
      return await _enrichWithCoordinates(trips);
    }

    // 3. Fallback to bundled assets
    trips = await _assetDs.loadTripsToday();
    await _dbDs.saveTrips(trips);
    return trips;
  }

  /// Load trips specifically from synced timetable_jobs (from server)
  List<Trip> _loadSyncedTrips() {
    try {
      final tripsBox = Hive.box('trips_box');
      final rawJobs = tripsBox.get('timetable_jobs');
      if (rawJobs == null || rawJobs is! List || rawJobs.isEmpty) return [];

      final trips = <Trip>[];
      for (final job in rawJobs) {
        try {
          if (job is Map) {
            trips.add(Trip.fromJson(Map<String, dynamic>.from(job)));
          } else if (job is String) {
            trips.add(Trip.fromJson(jsonDecode(job) as Map<String, dynamic>));
          }
        } catch (_) {
          // Skip malformed entries
        }
      }
      return trips;
    } catch (_) {
      return [];
    }
  }

  /// Simulate receiving an updated crisis timetable.
  Future<List<Trip>> updateTrips() async {
    final trips = await _assetDs.loadTripsUpdate();
    final enriched = await _enrichWithCoordinates(trips);
    await _dbDs.saveTrips(enriched);
    return enriched;
  }

  /// Reset to original timetable.
  Future<List<Trip>> resetTrips() async {
    final trips = await _assetDs.loadTripsToday();
    final enriched = await _enrichWithCoordinates(trips);
    await _dbDs.saveTrips(enriched);
    return enriched;
  }

  /// Load GTFS stops (710 real Plzeň stops with GPS coordinates).
  Future<List<Stop>> loadStops() async {
    return await _assetDs.loadGtfsStops();
  }
}
