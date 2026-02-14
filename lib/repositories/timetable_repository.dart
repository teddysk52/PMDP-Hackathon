import 'dart:convert';
import 'package:hive/hive.dart';
import '../models/models.dart';
import '../services/local_asset_datasource.dart';
import '../services/local_db_datasource.dart';

class TimetableRepository {
  final LocalAssetDataSource _assetDs;
  final LocalDbDataSource _dbDs;

  TimetableRepository(this._assetDs, this._dbDs);

  /// Load trips — prioritizes synced timetable from server (timetable_jobs),
  /// then falls back to local DB (trips), then to bundled assets.
  Future<List<Trip>> loadTrips() async {
    // 1. Try synced timetable from server (highest priority)
    final syncedTrips = _loadSyncedTrips();
    if (syncedTrips.isNotEmpty) {
      // Also save to local DB for consistency
      await _dbDs.saveTrips(syncedTrips);
      return syncedTrips;
    }

    // 2. Try local DB
    var trips = _dbDs.getTrips();
    if (trips.isNotEmpty) return trips;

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
    await _dbDs.saveTrips(trips);
    return trips;
  }

  /// Reset to original timetable.
  Future<List<Trip>> resetTrips() async {
    final trips = await _assetDs.loadTripsToday();
    await _dbDs.saveTrips(trips);
    return trips;
  }

  /// Load GTFS stops (710 real Plzeň stops with GPS coordinates).
  Future<List<Stop>> loadStops() async {
    return await _assetDs.loadGtfsStops();
  }
}
