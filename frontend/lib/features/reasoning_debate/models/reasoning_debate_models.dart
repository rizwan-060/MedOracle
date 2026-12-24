class ReasoningSessionSummary {
  const ReasoningSessionSummary({
    required this.sessionId,
    required this.status,
    this.primaryCondition,
    this.createdAt,
  });

  final String sessionId;
  final String status;
  final String? primaryCondition;
  final String? createdAt;

  factory ReasoningSessionSummary.fromJson(Map<String, dynamic> json) {
    return ReasoningSessionSummary(
      sessionId: (json['session_id'] ?? '').toString(),
      status: (json['status'] ?? 'unknown').toString(),
      primaryCondition: json['primary_condition']?.toString(),
      createdAt: json['created_at']?.toString(),
    );
  }
}

class ReasoningDebateEvent {
  const ReasoningDebateEvent({
    required this.sequenceNumber,
    required this.eventType,
    required this.payload,
    this.agentRole,
    this.timestamp,
  });

  final int sequenceNumber;
  final String eventType;
  final Map<String, dynamic> payload;
  final String? agentRole;
  final String? timestamp;

  factory ReasoningDebateEvent.fromSse({
    required String id,
    required String eventName,
    required Map<String, dynamic> json,
  }) {
    return ReasoningDebateEvent(
      sequenceNumber:
          (json['sequence_number'] as num?)?.toInt() ?? int.tryParse(id) ?? 0,
      eventType: (json['event_type'] ?? eventName).toString(),
      payload: json['payload'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(json['payload'] as Map<String, dynamic>)
          : const <String, dynamic>{},
      agentRole: json['agent_role']?.toString(),
      timestamp: json['timestamp']?.toString(),
    );
  }
}
