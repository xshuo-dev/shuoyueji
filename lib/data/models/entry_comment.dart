/// A comment from one partner on a shared plan, note or daily question.
class EntryComment {
  const EntryComment({
    required this.id,
    required this.coupleSpaceId,
    required this.entryType,
    required this.entryId,
    required this.authorProfileId,
    required this.body,
    required this.createdAt,
    this.deletedAt,
    this.parentCommentId,
    this.replyToProfileId,
    this.questionDate,
  });

  final String id;
  final String coupleSpaceId;
  final String entryType;
  final String entryId;
  final String authorProfileId;
  final String body;
  final DateTime createdAt;
  final DateTime? deletedAt;

  /// Root comment id when this row is a flat reply; null for a root comment.
  final String? parentCommentId;

  /// Profile this reply addresses (usually the parent comment's author).
  final String? replyToProfileId;

  /// Daily-question date for `entry_type = 'daily_question'`; null for plans
  /// and notes. Together with [entryId] this is the exact question identity.
  final DateTime? questionDate;

  bool get isReply => parentCommentId != null;
  bool get isDeleted => deletedAt != null;

  /// Local optimistic tombstone. The server is still authoritative; this keeps
  /// the old text off-screen even if the follow-up reload fails offline.
  EntryComment markDeleted(DateTime at) {
    return EntryComment(
      id: id,
      coupleSpaceId: coupleSpaceId,
      entryType: entryType,
      entryId: entryId,
      authorProfileId: authorProfileId,
      body: '[deleted]',
      createdAt: createdAt,
      deletedAt: at,
      parentCommentId: parentCommentId,
      replyToProfileId: replyToProfileId,
      questionDate: questionDate,
    );
  }

  factory EntryComment.fromJson(Map<String, dynamic> json) {
    return EntryComment(
      id: json['id'] as String,
      coupleSpaceId: json['couple_space_id'] as String,
      entryType: json['entry_type'] as String,
      entryId: json['entry_id'] as String,
      authorProfileId: json['author_profile_id'] as String,
      body: (json['body'] as String?) ?? '',
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now(),
      deletedAt: json['deleted_at'] == null
          ? null
          : DateTime.tryParse(json['deleted_at'] as String),
      parentCommentId: json['parent_comment_id'] as String?,
      replyToProfileId: json['reply_to_profile_id'] as String?,
      questionDate: json['question_date'] == null
          ? null
          : DateTime.tryParse(json['question_date'] as String),
    );
  }
}
