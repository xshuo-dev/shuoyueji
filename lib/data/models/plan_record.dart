class PlanRecord {
  const PlanRecord({
    required this.id,
    required this.coupleSpaceId,
    required this.createdBy,
    required this.title,
    this.body,
    required this.status,
    this.scheduledEventId,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String coupleSpaceId;
  final String createdBy;
  final String title;
  final String? body;
  final String status;
  final String? scheduledEventId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  factory PlanRecord.fromJson(Map<String, dynamic> json) {
    return PlanRecord(
      id: json['id'] as String,
      coupleSpaceId: json['couple_space_id'] as String,
      createdBy: json['created_by'] as String,
      title: json['title'] as String,
      body: json['body'] as String?,
      status: json['status'] as String,
      scheduledEventId: json['scheduled_event_id'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      deletedAt: json['deleted_at'] != null
          ? DateTime.parse(json['deleted_at'] as String)
          : null,
    );
  }

  /// Round-trips through [PlanRecord.fromJson]; used by the device-local
  /// snapshot cache only.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'couple_space_id': coupleSpaceId,
      'created_by': createdBy,
      'title': title,
      'body': body,
      'status': status,
      'scheduled_event_id': scheduledEventId,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'deleted_at': deletedAt?.toIso8601String(),
    };
  }
}
