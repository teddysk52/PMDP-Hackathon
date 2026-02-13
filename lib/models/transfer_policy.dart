class PriorityConnection {
  final String hubStopId;
  final String hubStopName;
  final String feederLine;
  final String feederDirection;
  final String feederArrival;
  final String connectingLine;
  final String connectingDirection;
  final String connectingDeparture;
  final int priority; // 1=high, 2=medium, 3=low

  const PriorityConnection({
    required this.hubStopId,
    required this.hubStopName,
    required this.feederLine,
    required this.feederDirection,
    required this.feederArrival,
    required this.connectingLine,
    required this.connectingDirection,
    required this.connectingDeparture,
    required this.priority,
  });

  factory PriorityConnection.fromJson(Map<String, dynamic> json) {
    return PriorityConnection(
      hubStopId: json['hubStopId'] as String,
      hubStopName: json['hubStopName'] as String,
      feederLine: json['feederLine'] as String,
      feederDirection: json['feederDirection'] as String,
      feederArrival: json['feederArrival'] as String,
      connectingLine: json['connectingLine'] as String,
      connectingDirection: json['connectingDirection'] as String,
      connectingDeparture: json['connectingDeparture'] as String,
      priority: json['priority'] as int? ?? 2,
    );
  }

  Map<String, dynamic> toJson() => {
        'hubStopId': hubStopId,
        'hubStopName': hubStopName,
        'feederLine': feederLine,
        'feederDirection': feederDirection,
        'feederArrival': feederArrival,
        'connectingLine': connectingLine,
        'connectingDirection': connectingDirection,
        'connectingDeparture': connectingDeparture,
        'priority': priority,
      };
}

class TransferPolicy {
  int maxHoldMinutes;
  final List<PriorityConnection> priorityConnections;

  TransferPolicy({
    required this.maxHoldMinutes,
    required this.priorityConnections,
  });
}

enum HoldDecision { hold, doNotHold, askDispatch }

class TransferResult {
  final HoldDecision decision;
  final String reason;
  final int? recommendedHoldMinutes;

  const TransferResult({
    required this.decision,
    required this.reason,
    this.recommendedHoldMinutes,
  });

  String get decisionLabel {
    switch (decision) {
      case HoldDecision.hold:
        return 'ČEKAT';
      case HoldDecision.doNotHold:
        return 'NEČEKAT';
      case HoldDecision.askDispatch:
        return 'DOTAZ DISPEČINK';
    }
  }
}
