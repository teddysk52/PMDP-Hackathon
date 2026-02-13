import '../models/models.dart';
import '../services/local_asset_datasource.dart';

class TransferRepository {
  final LocalAssetDataSource _assetDs;

  TransferRepository(this._assetDs);

  Future<List<PriorityConnection>> loadConnections() async {
    return await _assetDs.loadPriorityConnections();
  }

  /// Get unique hub stops from priority connections.
  Future<List<String>> getHubStops() async {
    final connections = await loadConnections();
    return connections.map((c) => c.hubStopName).toSet().toList();
  }

  /// Get connections for a specific hub.
  Future<List<PriorityConnection>> getConnectionsForHub(
      String hubStopName) async {
    final connections = await loadConnections();
    return connections.where((c) => c.hubStopName == hubStopName).toList();
  }

  /// Rule-based transfer decision engine.
  /// [feederDelayMinutes] – how late the feeder is (reported by driver).
  /// [maxHoldMinutes] – policy maximum hold time.
  TransferResult computeHoldDecision({
    required PriorityConnection connection,
    required int feederDelayMinutes,
    required int maxHoldMinutes,
  }) {
    // Parse times
    final feederArr = _parseTime(connection.feederArrival);
    final connDep = _parseTime(connection.connectingDeparture);

    // How many minutes between planned feeder arrival and connecting departure
    final bufferMinutes = connDep.difference(feederArr).inMinutes;

    // Actual expected arrival = planned + delay
    final actualArrivalDiff = bufferMinutes - feederDelayMinutes;

    // Decision logic
    if (actualArrivalDiff >= 2) {
      // Feeder arrives with enough buffer, no need to hold
      return TransferResult(
        decision: HoldDecision.hold,
        reason:
            'Feeder arrives with ${actualArrivalDiff}min buffer. Connection is safe.',
        recommendedHoldMinutes: 0,
      );
    } else if (feederDelayMinutes <= maxHoldMinutes) {
      // We can hold within policy
      final holdTime = feederDelayMinutes - bufferMinutes + 2; // +2 min safety
      final clampedHold = holdTime.clamp(1, maxHoldMinutes);
      return TransferResult(
        decision: HoldDecision.hold,
        reason:
            'Hold connecting service ${clampedHold}min. Feeder delayed ${feederDelayMinutes}min, within policy (max ${maxHoldMinutes}min).',
        recommendedHoldMinutes: clampedHold,
      );
    } else if (feederDelayMinutes <= maxHoldMinutes + 3) {
      // Borderline — ask dispatch
      return TransferResult(
        decision: HoldDecision.askDispatch,
        reason:
            'Feeder delayed ${feederDelayMinutes}min, exceeds hold policy by ${feederDelayMinutes - maxHoldMinutes}min. Recommend asking dispatch.',
      );
    } else {
      // Too late, do not hold
      return TransferResult(
        decision: HoldDecision.doNotHold,
        reason:
            'Feeder delayed ${feederDelayMinutes}min, significantly exceeds max hold of ${maxHoldMinutes}min. Do not hold.',
      );
    }
  }

  DateTime _parseTime(String timeStr) {
    final parts = timeStr.split(':');
    final now = DateTime.now();
    return DateTime(
        now.year, now.month, now.day, int.parse(parts[0]), int.parse(parts[1]));
  }
}
