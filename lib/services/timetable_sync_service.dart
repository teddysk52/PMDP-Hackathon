import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:hive/hive.dart';

/// Service for syncing timetables from PMDP server
class TimetableSyncService {
  static const String _boxName = 'settings_box';
  static const String _tripsBoxName = 'trips_box';
  static const Duration _pollInterval = Duration(seconds: 10);

  Timer? _pollTimer;
  bool _isPolling = false;
  String? _serverIp;
  int _serverPort = 8080;
  String? _driverId;
  DateTime? _lastSyncTime;
  bool _hasTimetable = false;

  bool get isPolling => _isPolling;
  bool get hasTimetable => _hasTimetable;
  DateTime? get lastSyncTime => _lastSyncTime;
  String? get serverUrl => _serverIp != null ? 'http://$_serverIp:$_serverPort' : null;

  /// Initialize service and load settings
  Future<void> initialize() async {
    await _loadSettings();
    await _checkExistingTimetable();
  }

  Future<void> _loadSettings() async {
    final box = Hive.box(_boxName);
    _serverIp = box.get('server_ip');
    _serverPort = box.get('server_port', defaultValue: 8080);
    _driverId = box.get('driver_id');
  }

  Future<void> _checkExistingTimetable() async {
    final tripsBox = Hive.box(_tripsBoxName);
    final trips = tripsBox.get('timetable_jobs');
    _hasTimetable = trips != null && trips is List && trips.isNotEmpty;
  }

  /// Set server connection details
  Future<void> setServerConnection({
    required String serverIp,
    required int serverPort,
    required String driverId,
  }) async {
    _serverIp = serverIp.trim();
    _serverPort = serverPort;
    _driverId = driverId.trim();

    final box = Hive.box(_boxName);
    await box.put('server_ip', _serverIp);
    await box.put('server_port', _serverPort);
    await box.put('driver_id', _driverId);
  }

  /// Get driver ID from settings
  String? getDriverId() => _driverId;

  /// Get server IP from settings
  String? getServerIp() => _serverIp;

  /// Get server port from settings
  int getServerPort() => _serverPort;

  /// Check if configuration is complete
  bool isConfigured() {
    return _serverIp != null && 
           _serverIp!.isNotEmpty && 
           _driverId != null && 
           _driverId!.isNotEmpty;
  }

  /// Start polling for timetable
  void startPolling() {
    if (_isPolling || !isConfigured()) return;

    _isPolling = true;
    _pollTimer?.cancel();

    // Poll immediately, then every 10 seconds
    _pollTimetable();
    _pollTimer = Timer.periodic(_pollInterval, (_) => _pollTimetable());
  }

  /// Stop polling
  void stopPolling() {
    _isPolling = false;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// Poll for timetable from server
  Future<TimetableSyncResult> _pollTimetable() async {
    if (!isConfigured()) {
      return TimetableSyncResult(
        success: false,
        error: 'Server not configured',
      );
    }

    try {
      final url = 'http://$_serverIp:$_serverPort/api/timetable/$_driverId';
      final response = await http.get(Uri.parse(url)).timeout(
        const Duration(seconds: 5),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final timetableJobs = data['timetable'] as List<dynamic>;

        // Save to local storage
        final tripsBox = Hive.box(_tripsBoxName);
        await tripsBox.put('timetable_jobs', timetableJobs);
        await tripsBox.put('assigned_at', data['assigned_at']);
        await tripsBox.put('driver_id', data['driver_id']);

        _lastSyncTime = DateTime.now();
        _hasTimetable = timetableJobs.isNotEmpty;

        // Stop polling once we have the timetable
        if (_hasTimetable) {
          stopPolling();
        }

        return TimetableSyncResult(
          success: true,
          hasTimetable: _hasTimetable,
        );
      } else if (response.statusCode == 404) {
        // No timetable assigned yet - this is expected, continue polling
        return TimetableSyncResult(
          success: true,
          hasTimetable: false,
        );
      } else {
        return TimetableSyncResult(
          success: false,
          error: 'Server error: ${response.statusCode}',
        );
      }
    } on TimeoutException {
      return TimetableSyncResult(
        success: false,
        error: 'Connection timeout',
      );
    } catch (e) {
      return TimetableSyncResult(
        success: false,
        error: 'Connection error: $e',
      );
    }
  }

  /// Manually sync timetable (force poll)
  Future<TimetableSyncResult> syncNow() async {
    return await _pollTimetable();
  }

  /// Test server connection
  Future<bool> testConnection() async {
    if (_serverIp == null || _serverIp!.isEmpty) {
      return false;
    }

    try {
      final url = 'http://$_serverIp:$_serverPort/health';
      final response = await http.get(Uri.parse(url)).timeout(
        const Duration(seconds: 3),
      );
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  /// Clear all data
  Future<void> clearAll() async {
    stopPolling();
    final tripsBox = Hive.box(_tripsBoxName);
    await tripsBox.delete('timetable_jobs');
    await tripsBox.delete('assigned_at');
    await tripsBox.delete('driver_id');
    _hasTimetable = false;
    _lastSyncTime = null;
  }

  /// Dispose service
  void dispose() {
    stopPolling();
  }
}

/// Result of timetable sync operation
class TimetableSyncResult {
  final bool success;
  final bool hasTimetable;
  final String? error;

  TimetableSyncResult({
    required this.success,
    this.hasTimetable = false,
    this.error,
  });
}
