enum MessageCategory { incident, delay, blocked, medical, other }

enum MessageState { inbox, outbox, sent }

class DispatchMessage {
  final String id;
  final MessageCategory category;
  final String body;
  final DateTime createdAt;
  final String? tripId;
  final String? stopId;
  final String? stopName;
  MessageState state;
  final bool priority;
  final String senderName;

  DispatchMessage({
    required this.id,
    required this.category,
    required this.body,
    required this.createdAt,
    this.tripId,
    this.stopId,
    this.stopName,
    required this.state,
    this.priority = false,
    this.senderName = 'Driver',
  });

  factory DispatchMessage.fromJson(Map<String, dynamic> json) {
    return DispatchMessage(
      id: json['id'] as String,
      category: MessageCategory.values.firstWhere(
        (e) => e.name == json['category'],
        orElse: () => MessageCategory.other,
      ),
      body: json['body'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      tripId: json['tripId'] as String?,
      stopId: json['stopId'] as String?,
      stopName: json['stopName'] as String?,
      state: MessageState.values.firstWhere(
        (e) => e.name == json['state'],
        orElse: () => MessageState.inbox,
      ),
      priority: json['priority'] as bool? ?? false,
      senderName: json['senderName'] as String? ?? 'Dispatch',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category.name,
        'body': body,
        'createdAt': createdAt.toIso8601String(),
        'tripId': tripId,
        'stopId': stopId,
        'stopName': stopName,
        'state': state.name,
        'priority': priority,
        'senderName': senderName,
      };

  String get categoryLabel {
    switch (category) {
      case MessageCategory.incident:
        return 'Incident';
      case MessageCategory.delay:
        return 'Delay';
      case MessageCategory.blocked:
        return 'Route Blocked';
      case MessageCategory.medical:
        return 'Medical';
      case MessageCategory.other:
        return 'Other';
    }
  }

  String get categoryEmoji {
    switch (category) {
      case MessageCategory.incident:
        return '⚠️';
      case MessageCategory.delay:
        return '⏱️';
      case MessageCategory.blocked:
        return '🚧';
      case MessageCategory.medical:
        return '🏥';
      case MessageCategory.other:
        return '📋';
    }
  }
}
