import 'package:uuid/uuid.dart';
import '../models/models.dart';
import '../services/local_asset_datasource.dart';
import '../services/local_db_datasource.dart';

class DispatchRepository {
  final LocalAssetDataSource _assetDs;
  final LocalDbDataSource _dbDs;
  final _uuid = const Uuid();

  DispatchRepository(this._assetDs, this._dbDs);

  /// Load messages from local DB (no test-data seeding).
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

  /// Create a new outgoing message.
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

  /// Simulate encounter / sync: deliver outbox → sent, pull new inbox messages.
  Future<List<DispatchMessage>> simulateSync() async {
    final all = _dbDs.getMessages();

    // Move outbox → sent
    for (final msg in all) {
      if (msg.state == MessageState.outbox) {
        msg.state = MessageState.sent;
      }
    }

    // Add a simulated incoming dispatch message
    all.add(DispatchMessage(
      id: _uuid.v4(),
      category: MessageCategory.other,
      body:
          'Sync complete. Dispatch acknowledges your reports. Continue with current crisis schedule.',
      createdAt: DateTime.now(),
      state: MessageState.inbox,
      priority: false,
      senderName: 'Dispatch Central',
    ));

    await _dbDs.saveMessages(all);
    await _dbDs.saveLastSync(DateTime.now());
    return all;
  }
}
