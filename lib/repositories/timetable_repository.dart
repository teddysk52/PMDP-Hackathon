import '../models/models.dart';
import '../services/local_asset_datasource.dart';
import '../services/local_db_datasource.dart';

class TimetableRepository {
  final LocalAssetDataSource _assetDs;
  final LocalDbDataSource _dbDs;

  TimetableRepository(this._assetDs, this._dbDs);

  /// Load trips – auto-seeds from GTFS assets on first launch.
  Future<List<Trip>> loadTrips() async {
    var trips = _dbDs.getTrips();
    if (trips.isEmpty) {
      trips = await _assetDs.loadTripsToday();
      await _dbDs.saveTrips(trips);
    }
    return trips;
  }

  /// Simulate receiving an updated crisis timetable.
  Future<List<Trip>> updateTrips() async {
    final trips = await _assetDs.loadTripsUpdate();
    await _dbDs.saveTrips(trips);
    await _dbDs.saveLastSync(DateTime.now());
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
