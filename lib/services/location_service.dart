import 'dart:async';
import 'dart:math';
import 'package:geolocator/geolocator.dart';

/// GPS location service for browser (Web Geolocation API via geolocator).
class LocationService {
  StreamSubscription<Position>? _subscription;
  final _controller = StreamController<DriverLocation>.broadcast();

  Stream<DriverLocation> get positionStream => _controller.stream;

  DriverLocation? _lastKnown;
  DriverLocation? get lastKnown => _lastKnown;

  Future<bool> init() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        final result = await Geolocator.requestPermission();
        if (result == LocationPermission.denied ||
            result == LocationPermission.deniedForever) {
          return false;
        }
      }
      if (permission == LocationPermission.deniedForever) return false;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> startTracking() async {
    final ok = await init();
    if (!ok) return;

    // Get initial position
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      _emit(pos);
    } catch (_) {}

    // Stream updates – low distanceFilter for walking test
    _subscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 3, // meters – walking test needs frequent updates
      ),
    ).listen(
      _emit,
      onError: (_) {},
    );
  }

  void _emit(Position pos) {
    final loc = DriverLocation(
      lat: pos.latitude,
      lng: pos.longitude,
      accuracy: pos.accuracy,
      timestamp: DateTime.now(),
    );
    _lastKnown = loc;
    _controller.add(loc);
  }

  void stop() {
    _subscription?.cancel();
    _subscription = null;
  }

  void dispose() {
    stop();
    _controller.close();
  }

  /// Calculate distance in meters between two GPS points (Haversine).
  static double distanceMeters(
      double lat1, double lng1, double lat2, double lng2) {
    const R = 6371000.0; // Earth radius in meters
    final dLat = _toRad(lat2 - lat1);
    final dLng = _toRad(lng2 - lng1);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRad(lat1)) * cos(_toRad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return R * c;
  }

  static double _toRad(double deg) => deg * pi / 180;

  /// Format distance nicely: "150 m" or "1.2 km"
  static String formatDistance(double meters) {
    if (meters < 1000) return '${meters.round()} m';
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }
}

class DriverLocation {
  final double lat;
  final double lng;
  final double accuracy;
  final DateTime timestamp;

  const DriverLocation({
    required this.lat,
    required this.lng,
    required this.accuracy,
    required this.timestamp,
  });
}
