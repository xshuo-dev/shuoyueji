import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../data/comment_retry_id_store.dart';
import '../../data/models/entry_comment.dart';
import '../../data/models/light_interactions.dart';

/// Daily-question comments deliberately use the existing [entry_comments]
/// table. This repository only adds the date-scoped queries and writes; the
/// row shape, tombstones, replies and Realtime table stay shared with plans
/// and notes.
abstract class DailyQaCommentsRepository {
  Future<List<EntryComment>> fetch({
    required String spaceId,
    required DateTime questionDate,
    required String questionId,
    int limit = 60,
    int offset = 0,
  });

  Future<void> create({
    required String spaceId,
    required DateTime questionDate,
    required String questionId,
    required String authorId,
    required String body,
    String? parentCommentId,
    String? replyToProfileId,
  });

  Future<void> archive(String commentId);

  Stream<List<EntryComment>> watch({
    required String spaceId,
    required DateTime questionDate,
    required String questionId,
  });
}

class SupabaseDailyQaCommentsRepository implements DailyQaCommentsRepository {
  SupabaseDailyQaCommentsRepository({this.client, CommentRetryIdStore? retryIds})
    : _retryIds = retryIds ?? PrefsCommentRetryIdStore();

  final SupabaseClient? client;

  /// Persisted so a retry after a process kill reuses the original primary key
  /// instead of minting a second comment.
  final CommentRetryIdStore _retryIds;

  SupabaseClient get _supabase => client ?? Supabase.instance.client;

  String _dateKey(DateTime date) => lightInteractionDateKey(date);

  @override
  Future<List<EntryComment>> fetch({
    required String spaceId,
    required DateTime questionDate,
    required String questionId,
    int limit = 60,
    int offset = 0,
  }) async {
    final rows = await _supabase
        .from('entry_comments')
        .select()
        .eq('couple_space_id', spaceId)
        .eq('entry_type', 'daily_question')
        .eq('entry_id', questionId)
        .eq('question_date', _dateKey(questionDate))
        .order('created_at', ascending: true)
        .range(offset, offset + limit - 1);
    return _parse(rows);
  }

  /// Comment ids minted for a write that has not been confirmed yet.
  ///
  /// Persisted, not memory-only: a comment whose response was lost is retried
  /// with the same primary key, so the server either inserts once or answers
  /// `23505` and the retry is treated as success. Keeping this in a Map lost
  /// that guarantee as soon as the process was killed.
  ///
  /// Sending byte-identical text twice still works: the entry is dropped from
  /// the store as soon as the write is confirmed.

  @override
  Future<void> create({
    required String spaceId,
    required DateTime questionDate,
    required String questionId,
    required String authorId,
    required String body,
    String? parentCommentId,
    String? replyToProfileId,
  }) async {
    final retryKey =
        '$spaceId|${_dateKey(questionDate)}|$questionId|$authorId'
        '|${parentCommentId ?? ''}|${replyToProfileId ?? ''}|${body.trim()}';
    final existing = await _retryIds.lookup(retryKey);
    final commentId = existing ?? const Uuid().v4();
    if (existing == null) {
      // Remember *before* sending: a kill between the insert and its response
      // must still find the same id on the retry.
      await _retryIds.remember(retryKey, commentId);
    }
    final payload = <String, dynamic>{
      'id': commentId,
      'couple_space_id': spaceId,
      'entry_type': 'daily_question',
      'entry_id': questionId,
      'question_date': _dateKey(questionDate),
      'author_profile_id': authorId,
      'body': body.trim(),
    };
    if (parentCommentId != null) {
      payload['parent_comment_id'] = parentCommentId;
    }
    if (replyToProfileId != null) {
      payload['reply_to_profile_id'] = replyToProfileId;
    }
    try {
      await _supabase.from('entry_comments').insert(payload);
      await _retryIds.forget(retryKey);
    } on PostgrestException catch (error) {
      if (error.code == '23505') {
        // Already landed under this id: the retry is a no-op.
        await _retryIds.forget(retryKey);
        return;
      }
      rethrow;
    }
  }

  @override
  Future<void> archive(String commentId) async {
    await _supabase
        .from('entry_comments')
        .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', commentId);
  }

  @override
  Stream<List<EntryComment>> watch({
    required String spaceId,
    required DateTime questionDate,
    required String questionId,
  }) {
    final dateKey = _dateKey(questionDate);
    return _supabase
        .from('entry_comments')
        .stream(primaryKey: ['id'])
        .eq('couple_space_id', spaceId)
        .map(
          (rows) => _parse(
            rows
                .where(
                  (row) =>
                      row['entry_type'] == 'daily_question' &&
                      row['entry_id'] == questionId &&
                      row['question_date'] == dateKey,
                )
                .toList(),
          ),
        );
  }
}

List<EntryComment> _parse(List<dynamic> rows) {
  final parsed = rows
      .whereType<Map<String, dynamic>>()
      .map(EntryComment.fromJson)
      .toList();
  parsed.sort((a, b) => a.createdAt.compareTo(b.createdAt));
  return parsed;
}
