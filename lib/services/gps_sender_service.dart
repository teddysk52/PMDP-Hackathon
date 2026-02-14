import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:hive/hive.dart';
import 'location_service.dart';

/// Sends the driver's GPS position to the PMDP server every 5 seconds.
class GpsSenderService {
  static const String _settingsBox = 'settings_box';
  static const Duration _sendInterval = Duration(seconds: 5);

  Timer? _timer;
  String? _serverIp;
  int _serverPort = 8080;
  String? _driverId;
  String? _driverName;
  String? _vehicleId;
  String? _lineNumber;

  // Rich trip context updated from HomeScreen
  String? _direction;
  String? _currentStopName;
  String? _nextStopName;
  int _currentStopIndex = 0;
  int _totalStops = 0;
  int _delayMinutes = 0;
  String? _scheduledArrival;

  final LocationService _locationService;
  bool _isSending = false;
  DateTime? _lastSentAt;
  String? _lastError;

  bool get isSending => _isSending;
  DateTime? get lastSentAt => _lastSentAt;
  String? get lastError => _lastError;

  GpsSenderService(this._locationService);

  /// Load server connection from Hive settings.
  void _loadSettings() {
    final box = Hive.box(_settingsBox);
    _serverIp = box.get('server_ip');
    _serverPort = box.get('server_port', defaultValue: 8080);
    _driverId = box.get('driver_id');
  }

  /// Set driver name (call once after login / on startup).
  void setDriverName(String? name) => _driverName = name;

  /// Update the active vehicle/line info (call when trip changes).
  void setActiveVehicle({String? vehicleId, String? lineNumber}) {
    _vehicleId = vehicleId;
    _lineNumber = lineNumber;
  }

  /// Update rich trip context (call from HomeScreen on every build/GPS tick).
  void updateTripContext({
    String? direction,
    String? currentStopName,
    String? nextStopName,
    int currentStopIndex = 0,
    int totalStops = 0,
    int delayMinutes = 0,
    String? scheduledArrival,
  }) {
    _direction = direction;
    _currentStopName = currentStopName;
    _nextStopName = nextStopName;
    _currentStopIndex = currentStopIndex;
    _totalStops = totalStops;
    _delayMinutes = delayMinutes;
    _scheduledArrival = scheduledArrival;
  }

  /// Start sending GPS positions every 5 seconds.
  void start() {
    if (_isSending) return;
    _loadSettings();
    if (_serverIp == null || _serverIp!.isEmpty) return;

    _isSending = true;
    _lastError = null;

    // Send immediately, then every 5s.
    _sendPosition();
    _timer = Timer.periodic(_sendInterval, (_) => _sendPosition());
  }

  /// Stop sending.
  void stop() {
    _timer?.cancel();
    _timer = null;
    _isSending = false;
  }

  /// Dispose service.
  void dispose() {
    stop();
  }

  Future<void> _sendPosition() async {
    final loc = _locationService.lastKnown;
    if (loc == null) return; // No GPS fix yet
    if (_serverIp == null || _serverIp!.isEmpty) return;

    final body = {
      'driverId': _driverId ?? 'unknown',
      'driverName': _driverName ?? '',
      'vehicleId': _vehicleId ?? 'unknown',
      'lineNumber': _lineNumber ?? '',
      'lat': loc.lat,
      'lng': loc.lng,
      'accuracy': loc.accuracy,
      'timestamp': loc.timestamp.toIso8601String(),
      // Rich trip context
      'direction': _direction ?? '',
      'currentStopName': _currentStopName ?? '',
      'nextStopName': _nextStopName ?? '',
      'currentStopIndex': _currentStopIndex,
      'totalStops': _totalStops,
      'delayMinutes': _delayMinutes,
      'scheduledArrival': _scheduledArrival ?? '',
    };

    try {
      final url = 'http://$_serverIp:$_serverPort/api/position';
      await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(body),
      ).timeout(const Duration(seconds: 4));
      _lastSentAt = DateTime.now();
      _lastError = null;
    } catch (e) {
      _lastError = e.toString();
    }
  }
}
