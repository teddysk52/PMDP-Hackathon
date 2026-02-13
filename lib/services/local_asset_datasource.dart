import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import '../models/models.dart';

/// Reads JSON data bundled in /assets.
class LocalAssetDataSource {
  Future<String> _loadAsset(String path) async {
    return await rootBundle.loadString(path);
  }

  Future<List<DriverProfile>> loadDrivers() async {
    final raw = await _loadAsset('assets/drivers.json');
    final list = jsonDecode(raw) as List;
    return list.map((e) => DriverProfile.fromJson(e)).toList();
  }

  /// Load 710 real GTFS stops with GPS coordinates.
  Future<List<Stop>> loadGtfsStops() async {
    final raw = await _loadAsset('assets/gtfs_stops.json');
    final list = jsonDecode(raw) as List;
    return list.map((e) => Stop.fromJson(e)).toList();
  }

  /// Legacy stops loader (delegates to GTFS).
  Future<List<Stop>> loadStops() async => loadGtfsStops();

  Future<List<Trip>> loadTripsToday() async {
    final raw = await _loadAsset('assets/trips_today.json');
    final list = jsonDecode(raw) as List;
    return list.map((e) => Trip.fromJson(e)).toList();
  }

  Future<List<Trip>> loadTripsUpdate() async {
    final raw = await _loadAsset('assets/trips_update.json');
    final list = jsonDecode(raw) as List;
    return list.map((e) => Trip.fromJson(e)).toList();
  }

  Future<List<DispatchMessage>> loadDispatchInboxSeed() async {
    final raw = await _loadAsset('assets/dispatch_inbox_seed.json');
    final list = jsonDecode(raw) as List;
    return list.map((e) => DispatchMessage.fromJson(e)).toList();
  }

  Future<List<PriorityConnection>> loadPriorityConnections() async {
    final raw = await _loadAsset('assets/priority_connections.json');
    final list = jsonDecode(raw) as List;
    return list.map((e) => PriorityConnection.fromJson(e)).toList();
  }
}
