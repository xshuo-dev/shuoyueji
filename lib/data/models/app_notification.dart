/// A persisted in-app notification for the current couple space.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.coupleSpaceId,
    required this.recipientProfileId,
    required this.type,
    required this.targetType,
    required this.title,
    required this.body,
    required this.createdAt,
    this.actorProfileId,
    this.targetId,
    this.targetCommentId,
    this.targetDate,
    this.readAt,
  });

  final String id;
  final String coupleSpaceId;
  final String recipientProfileId;
  final String? actorProfileId;
  final String type;
  final String targetType;
  final String? targetId;
  final String? targetCommentId;

  /// Exact daily-question date for `target_type = 'daily_question'`.
  final DateTime? targetDate;
  final String title;
  final String body;
  final DateTime createdAt;
  final DateTime? readAt;

  bool get isUnread => readAt == null;
  bool get isComment => type == 'comment' || type == 'reply';
  bool get isPlan => targetType == 'plan';
  bool get isNote => targetType == 'note';
  bool get isAnniversary => targetType == 'anniversary';
  bool get isDailyQuestion => targetType == 'daily_question';

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] as String,
      coupleSpaceId: json['couple_space_id'] as String,
      recipientProfileId: json['recipient_profile_id'] as String,
      actorProfileId: json['actor_profile_id'] as String?,
      type: (json['type'] as String?) ?? 'unknown',
      targetType: (json['target_type'] as String?) ?? 'plan',
      targetId: json['target_id'] as String?,
      targetCommentId: json['target_comment_id'] as String?,
      targetDate: json['target_date'] == null
          ? null
          : DateTime.tryParse(json['target_date'] as String),
      title: (json['title'] as String?) ?? '',
      body: (json['body'] as String?) ?? '',
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now(),
      readAt: json['read_at'] == null
          ? null
          : DateTime.tryParse(json['read_at'] as String),
    );
  }

  AppNotification copyWith({DateTime? readAt}) {
    return AppNotification(
      id: id,
      coupleSpaceId: coupleSpaceId,
      recipientProfileId: recipientProfileId,
      actorProfileId: actorProfileId,
      type: type,
      targetType: targetType,
      targetId: targetId,
      targetCommentId: targetCommentId,
      targetDate: targetDate,
      title: title,
      body: body,
      createdAt: createdAt,
      readAt: readAt ?? this.readAt,
    );
  }
}

/// Per-profile notification switches. Push delivery is only attempted when
/// the matching switch and [pushEnabled] are both true.
class NotificationPreferences {
  const NotificationPreferences({
    this.pushEnabled = true,
    this.commentsEnabled = true,
    this.repliesEnabled = true,
    this.plansEnabled = true,
    this.anniversariesEnabled = true,
  });

  final bool pushEnabled;
  final bool commentsEnabled;
  final bool repliesEnabled;
  final bool plansEnabled;
  final bool anniversariesEnabled;

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) {
    bool read(String key) => (json[key] as bool?) ?? true;
    return NotificationPreferences(
      pushEnabled: read('push_enabled'),
      commentsEnabled: read('comments_enabled'),
      repliesEnabled: read('replies_enabled'),
      plansEnabled: read('plans_enabled'),
      anniversariesEnabled: read('anniversaries_enabled'),
    );
  }

  Map<String, dynamic> toJson(String profileId) => {
    'profile_id': profileId,
    'push_enabled': pushEnabled,
    'comments_enabled': commentsEnabled,
    'replies_enabled': repliesEnabled,
    'plans_enabled': plansEnabled,
    'anniversaries_enabled': anniversariesEnabled,
  };
}
