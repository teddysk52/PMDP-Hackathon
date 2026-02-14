import 'dart:convert';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import '../models/models.dart';
import '../services/local_asset_datasource.dart';
import '../services/local_db_datasource.dart';

class DispatchRepository {
  final LocalAssetDataSource _assetDs;
  final LocalDbDataSource _dbDs;
  final _uuid = const Uuid();
  static const String _settingsBox = 'settings_box';

  DispatchRepository(this._assetDs, this._dbDs);

  String? get _serverIp => Hive.box(_settingsBox).get('server_ip');
  int get _serverPort => Hive.box(_settingsBox).get('server_port', defaultValue: 8080);
  String? get _driverId => Hive.box(_settingsBox).get('driver_id');
  bool get _hasServer => _serverIp != null && _serverIp!.isNotEmpty;

  Future<List<DispatchMessage>> loadMessages() async {
    return _dbDs.getMessages();
  }

  List<DispatchMessage> getInbox(List<DispatchMessage> all) =>
      all.where((m) => m.state == MessageState.inbox).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<DispatchMessage> getOutbox(List<DispatchMessage> all) =>
      all.where((m) => m.state == MessageState.outbox).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<DispatchMessage> getSent(List<DispatchMessage> all) =>
      all.where((m) => m.state == MessageState.sent).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  Future<DispatchMessage> composeMessage({
    required MessageCategory category,
    required String body,
    String? tripId,
    String? stopId,
    String? stopName,
    String senderName = 'Driver',
  }) async {
    final msg = DispatchMessage(
      id: _uuid.v4(),
      category: category,
      body: body,
      createdAt: DateTime.now(),
      tripId: tripId,
      stopId: stopId,
      stopName: stopName,
      state: MessageState.outbox,
      senderName: senderName,
    );
    final all = _dbDs.getMessages();
    all.add(msg);
    await _dbDs.saveMessages(all);
    return msg;
  }

  /// Sync messages with the PMDP server:
  /// 1) POST all outbox messages → server, mark as sent
  /// 2) GET new dispatch messages → store as inbox
  Future<List<DispatchMessage>> syncWithServer() async {
    final all = _dbDs.getMessages();

    if (!_hasServer) {
      return all;
    }

    final baseUrl = 'http://$_serverIp:$_serverPort';

    // 1) Send outbox messages to dispatch
    final outbox = all.where((m) => m.state == MessageState.outbox).toList();
    for (final msg in outbox) {
      try {
        await http.post(
          Uri.parse('$baseUrl/api/messages'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'id': msg.id,
            'driverId': _driverId ?? 'unknown',
            'driverName': msg.senderName,
            'vehicleId': _driverId ?? 'unknown',
            'category': msg.category.name,
            'categoryEmoji': msg.categoryEmoji,
            'body': msg.body,
            'createdAt': msg.createdAt.toIso8601String(),
            'tripId': msg.tripId,
            'stopId': msg.stopId,
            'stopName': msg.stopName,
            'priority': msg.priority,
          }),
        ).timeout(const Duration(seconds: 5));
        msg.state = MessageState.sent;
      } catch (_) {}
    }

    // 2) Poll for dispatch → driver messages
    if (_driverId != null) {
      try {
        final existingIds = all.map((m) => m.id).toSet();
        final resp = await http.get(
          Uri.parse('$baseUrl/api/messages/$_driverId'),
        ).timeout(const Duration(seconds: 5));
        if (resp.statusCode == 200) {
          final data = json.decode(resp.body) as Map<String, dynamic>;
          final serverMsgs = data['messages'] as List<dynamic>? ?? [];
          for (final raw in serverMsgs) {
            final m = raw as Map<String, dynamic>;
            final id = m['id'] as String? ?? _uuid.v4();
            if (existingIds.contains(id)) continue;
            all.add(DispatchMessage(
              id: id,
              category: MessageCategory.other,
              body: m['body'] as String? ?? '',
              createdAt: DateTime.tryParse(m['createdAt'] as String? ?? '') ?? DateTime.now(),
              state: MessageState.inbox,
              senderName: m['senderName'] as String? ?? 'Dispečink',
              priority: false,
            ));
          }
        }
      } catch (_) {}
    }

    await _dbDs.saveMessages(all);
    await _dbDs.saveLastSync(DateTime.now());
    return all;
  }

  @Deprecated('Use syncWithServer() for real communication')
  Future<List<DispatchMessage>> simulateSync() => syncWithServer();
}
