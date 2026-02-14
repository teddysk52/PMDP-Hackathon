import 'dart:async';
import 'dart:math';
import 'package:geolocator/geolocator.dart';

/// GPS location service with robust error handling and retry.
class LocationService {
  StreamSubscription<Position>? _subscription;
  final _controller = StreamController<DriverLocation>.broadcast();
  Timer? _retryTimer;
  int _retryCount = 0;
  static const int _maxRetries = 10;
  String _statusMessage = 'Inicializace GPS...';
  bool _isTracking = false;

  Stream<DriverLocation> get positionStream => _controller.stream;

  DriverLocation? _lastKnown;
  DriverLocation? get lastKnown => _lastKnown;
  String get statusMessage => _statusMessage;
  bool get isTracking => _isTracking;

  Future<bool> init() async {
    try {
      // 1. Check if location services are enabled
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _statusMessage = 'GPS vypnuto — zapněte Polohu v nastavení';
        // Try opening location settings
        await Geolocator.openLocationSettings();
        // Re-check after user returns
        await Future.delayed(const Duration(seconds: 2));
        final nowEnabled = await Geolocator.isLocationServiceEnabled();
        if (!nowEnabled) return false;
      }

      // 2. Check and request permissions
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        _statusMessage = 'Povolte přístup k poloze...';
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _statusMessage = 'Přístup k GPS zamítnut';
          return false;
        }
      }
      if (permission == LocationPermission.deniedForever) {
        _statusMessage = 'GPS trvale zamítnuto — povolte v nastavení';
        await Geolocator.openAppSettings();
        return false;
      }

      _statusMessage = 'GPS povoleno, hledám polohu...';
      return true;
    } catch (e) {
      _statusMessage = 'Chyba GPS: $e';
      return false;
    }
  }

  Future<void> startTracking() async {
    if (_isTracking) return;
    
    final ok = await init();
    if (!ok) {
      // Emit error so UI can display status message
      _controller.addError(Exception(_statusMessage));
      // Schedule retry
      _scheduleRetry();
      return;
    }

    _isTracking = true;
    _retryCount = 0;

    // Get initial position with timeout
    try {
      _statusMessage = 'Získávám aktuální polohu...';
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      ).timeout(
        const Duration(seconds: 20),
        onTimeout: () {
          throw TimeoutException('GPS timeout - zkontrolujte, zda máte povolenou polohu');
        },
      );
      _statusMessage = 'GPS aktivní';
      _emit(pos);
    } catch (e) {
      _statusMessage = 'Čekám na GPS fix... ($e)';
      _controller.addError(Exception(_statusMessage));
    }

    // Stream updates – low distanceFilter for walking test
    _subscription?.cancel();
    _subscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 3, // meters – walking test needs frequent updates
      ),
    ).listen(
      (pos) {
        _isTracking = true;
        _emit(pos);
      },
      onError: (e) {
        _statusMessage = 'GPS chyba: $e';
        _isTracking = false;
        _scheduleRetry();
      },
    );
  }

  void _scheduleRetry() {
    if (_retryCount >= _maxRetries) {
      _statusMessage = 'GPS nedostupné po $_maxRetries pokusech';
      return;
    }
    _retryCount++;
    final delay = Duration(seconds: _retryCount * 3); // backoff
    _statusMessage = 'Opakuji za ${delay.inSeconds}s (pokus $_retryCount/$_maxRetries)...';
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      startTracking();
    });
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
    _retryTimer?.cancel();
    _isTracking = false;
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
