import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/models.dart';

/// Local database using Hive for persistent offline storage.
class LocalDbDataSource {
  static const String _driverBox = 'driver_box';
  static const String _tripsBox = 'trips_box';
  static const String _messagesBox = 'messages_box';
  static const String _announcementsBox = 'announcements_box';
  static const String _settingsBox = 'settings_box';

  Future<void> init() async {
    await Hive.initFlutter();
    await Hive.openBox(_driverBox);
    await Hive.openBox(_tripsBox);
    await Hive.openBox(_messagesBox);
    await Hive.openBox(_announcementsBox);
    await Hive.openBox(_settingsBox);
  }

  // ── Driver ──────────────────────────────────────────────

  Future<void> saveDriver(DriverProfile driver) async {
    final box = Hive.box(_driverBox);
    await box.put('current', jsonEncode(driver.toJson()));
  }

  DriverProfile? getDriver() {
    final box = Hive.box(_driverBox);
    final raw = box.get('current') as String?;
    if (raw == null) return null;
    return DriverProfile.fromJson(jsonDecode(raw));
  }

  Future<void> clearDriver() async {
    final box = Hive.box(_driverBox);
    await box.delete('current');
  }

  // ── Trips ───────────────────────────────────────────────

  Future<void> saveTrips(List<Trip> trips) async {
    final box = Hive.box(_tripsBox);
    final encoded = trips.map((t) => jsonEncode(t.toJson())).toList();
    await box.put('trips', encoded);
  }

  List<Trip> getTrips() {
    final box = Hive.box(_tripsBox);
    final raw = box.get('trips') as List?;
    if (raw == null) return [];
    return raw
        .map((e) => Trip.fromJson(jsonDecode(e as String)))
        .toList();
  }

  // ── Messages ────────────────────────────────────────────

  Future<void> saveMessages(List<DispatchMessage> messages) async {
    final box = Hive.box(_messagesBox);
    final encoded = messages.map((m) => jsonEncode(m.toJson())).toList();
    await box.put('messages', encoded);
  }

  List<DispatchMessage> getMessages() {
    final box = Hive.box(_messagesBox);
    final raw = box.get('messages') as List?;
    if (raw == null) return [];
    return raw
        .map((e) => DispatchMessage.fromJson(jsonDecode(e as String)))
        .toList();
  }

  // ── Announcements ───────────────────────────────────────

  Future<void> saveAnnouncements(List<PassengerAnnouncement> items) async {
    final box = Hive.box(_announcementsBox);
    final encoded = items.map((a) => jsonEncode(a.toJson())).toList();
    await box.put('announcements', encoded);
  }

  List<PassengerAnnouncement> getAnnouncements() {
    final box = Hive.box(_announcementsBox);
    final raw = box.get('announcements') as List?;
    if (raw == null) return [];
    return raw
        .map((e) => PassengerAnnouncement.fromJson(jsonDecode(e as String)))
        .toList();
  }

  // ── Settings ────────────────────────────────────────────

  Future<void> saveSetting(String key, dynamic value) async {
    final box = Hive.box(_settingsBox);
    await box.put(key, value);
  }

  T? getSetting<T>(String key) {
    final box = Hive.box(_settingsBox);
    return box.get(key) as T?;
  }

  // ── Last sync time ─────────────────────────────────────

  Future<void> saveLastSync(DateTime time) async {
    await saveSetting('lastSync', time.toIso8601String());
  }

  DateTime? getLastSync() {
    final raw = getSetting<String>('lastSync');
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }
}
