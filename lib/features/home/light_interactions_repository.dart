import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/models/light_interactions.dart';

/// Failure classes the UI needs to tell apart. A rate-limited "想你了" or an
/// already-unlocked question must not look like a generic network error.
enum LightInteractionFailureKind {
  rateLimited,
  answersLocked,
  notMember,
  partnerNotJoined,
  dateOutOfWindow,
  questionNotFound,
  spaceNotReady,
  unknown,
}

class LightInteractionException implements Exception {
  const LightInteractionException(this.kind, {this.cause});

  final LightInteractionFailureKind kind;
  final Object? cause;

  bool get isRetryable => kind == LightInteractionFailureKind.unknown;

  @override
  String toString() => 'LightInteractionException($kind, $cause)';
}

/// Maps the server-raised SQL messages onto UI-level outcomes. The rules live
/// in the RPCs, never in the client, so this only interprets what came back.
LightInteractionException lightInteractionFailure(Object error) {
  if (error is LightInteractionException) return error;
  if (error is PostgrestException) {
    final message = error.message;
    if (message.contains('miss_rate_limited')) {
      return LightInteractionException(
        LightInteractionFailureKind.rateLimited,
        cause: error,
      );
    }
    if (message.contains('answers_already_unlocked')) {
      return LightInteractionException(
        LightInteractionFailureKind.answersLocked,
        cause: error,
      );
    }
    if (message.contains('space_not_ready')) {
      return LightInteractionException(
        LightInteractionFailureKind.spaceNotReady,
        cause: error,
      );
    }
    if (message.contains('question_not_found')) {
      return LightInteractionException(
        LightInteractionFailureKind.questionNotFound,
        cause: error,
      );
    }
    if (message.contains('partner_not_joined')) {
      return LightInteractionException(
        LightInteractionFailureKind.partnerNotJoined,
        cause: error,
      );
    }
    if (message.contains('not an active couple member') ||
        error.code == '42501') {
      return LightInteractionException(
        LightInteractionFailureKind.notMember,
        cause: error,
      );
    }
    if (message.contains('_out_of_window')) {
      return LightInteractionException(
        LightInteractionFailureKind.dateOutOfWindow,
        cause: error,
      );
    }
  }
  if (error is AuthException) {
    return LightInteractionException(
      LightInteractionFailureKind.notMember,
      cause: error,
    );
  }
  return LightInteractionException(
    LightInteractionFailureKind.unknown,
    cause: error,
  );
}

abstract class LightInteractionsRepository {
  Future<TodayTogether> fetchTodayTogether(String coupleSpaceId);

  Future<CoupleMiss> sendMiss({
    required String coupleSpaceId,
    required String clientRequestId,
    String? note,
  });

  Future<int> markMissesSeen(String coupleSpaceId);

  Future<CoupleMood> setMood({
    required String coupleSpaceId,
    required DateTime moodDate,
    required CoupleMoodKey moodKey,
    CoupleMoodVisibility visibility = CoupleMoodVisibility.shared,
    String? note,
  });

  Future<bool> withdrawMood({
    required String coupleSpaceId,
    required DateTime moodDate,
  });

  Future<DailyQuestion> fetchDailyQuestion(
    String coupleSpaceId, {
    DateTime? onDate,
  });

  Future<DailyAnswerResult> submitAnswer({
    required String coupleSpaceId,
    required DateTime questionDate,
    required String answer,
  });

  Future<List<DailyQuestion>> fetchHistory(
    String coupleSpaceId, {
    int limit = 20,
  });

  /// Cursor-based history. The server owns the page boundaries, so the client
  /// can never skip or duplicate a day.
  Future<DailyQaHistoryPage> fetchHistoryPage(
    String coupleSpaceId, {
    DateTime? beforeDate,
    int limit = 20,
    bool pendingOnly = false,
  }) async {
    throw UnsupportedError('fetchHistoryPage is not implemented');
  }

  /// Single-day detail (past days included) plus comment availability.
  Future<DailyQaDay> fetchDay(String coupleSpaceId, DateTime date) async {
    throw UnsupportedError('fetchDay is not implemented');
  }

  /// Month overview for the date browser.
  Future<DailyQaMonth> fetchMonth(
    String coupleSpaceId, {
    DateTime? monthStart,
  }) async {
    throw UnsupportedError('fetchMonth is not implemented');
  }
}

class SupabaseLightInteractionsRepository
    implements LightInteractionsRepository {
  SupabaseClient get _client => Supabase.instance.client;

  @override
  Future<TodayTogether> fetchTodayTogether(String coupleSpaceId) async {
    try {
      final data = await _client.rpc<dynamic>(
        'get_today_together',
        params: {'p_couple_space_id': coupleSpaceId},
      );
      return TodayTogether.fromJson(_asMap(data));
    } catch (error) {
      throw lightInteractionFailure(error);
    }
  }

  @override
  Future<CoupleMiss> sendMiss({
    required String coupleSpaceId,
    required String clientRequestId,
    String? note,
  }) async {
    try {
      final data = await _client.rpc<dynamic>(
        'send_couple_miss',
        params: {
          'p_couple_space_id': coupleSpaceId,
          'p_client_request_id': clientRequestId,
          'p_note': note,
        },
      );
      return CoupleMiss.fromJson(_asMap(data));
    } catch (error) {
      throw lightInteractionFailure(error);
    }
  }

  @override
  Future<int> markMissesSeen(String coupleSpaceId) async {
    try {
      final data = await _client.rpc<dynamic>(
        'mark_couple_misses_seen',
        params: {'p_couple_space_id': coupleSpaceId},
      );
      return (data as num?)?.toInt() ?? 0;
    } catch (error) {
      throw lightInteractionFailure(error);
    }
  }

  @override
  Future<CoupleMood> setMood({
    required String coupleSpaceId,
    required DateTime moodDate,
    required CoupleMoodKey moodKey,
    CoupleMoodVisibility visibility = CoupleMoodVisibility.shared,
    String? note,
  }) async {
    try {
      final data = await _client.rpc<dynamic>(
        'set_couple_mood',
        params: {
          'p_couple_space_id': coupleSpaceId,
          'p_mood_date': lightInteractionDateKey(moodDate),
          'p_mood_key': moodKey.name,
          'p_note': note,
          'p_visibility': visibility.name,
        },
      );
      return CoupleMood.fromJson(_asMap(data));
    } catch (error) {
      throw lightInteractionFailure(error);
    }
  }

  @override
  Future<bool> withdrawMood({
    required String coupleSpaceId,
    required DateTime moodDate,
  }) async {
    try {
      final data = await _client.rpc<dynamic>(
        'withdraw_couple_mood',
        params: {
          'p_couple_space_id': coupleSpaceId,
          'p_mood_date': lightInteractionDateKey(moodDate),
        },
      );
      return data == true;
    } catch (error) {
      throw lightInteractionFailure(error);
    }
  }

  @override
  Future<DailyQuestion> fetchDailyQuestion(
    String coupleSpaceId, {
    DateTime? onDate,
  }) async {
    try {
      final data = await _client.rpc<dynamic>(
        'get_daily_question',
        params: {
          'p_couple_space_id': coupleSpaceId,
          if (onDate != null)
            'p_question_date': lightInteractionDateKey(onDate),
        },
      );
      return DailyQuestion.fromJson(_asMap(data));
    } catch (error) {
      throw lightInteractionFailure(error);
    }
  }

  @override
  Future<DailyAnswerResult> submitAnswer({
    required String coupleSpaceId,
    required DateTime questionDate,
    required String answer,
  }) async {
    try {
      final data = await _client.rpc<dynamic>(
        'submit_daily_answer',
        params: {
          'p_couple_space_id': coupleSpaceId,
          'p_question_date': lightInteractionDateKey(questionDate),
          'p_answer': answer,
        },
      );
      return DailyAnswerResult.fromJson(_asMap(data));
    } catch (error) {
      throw lightInteractionFailure(error);
    }
  }

  @override
  Future<List<DailyQuestion>> fetchHistory(
    String coupleSpaceId, {
    int limit = 20,
  }) async {
    try {
      final data = await _client.rpc<dynamic>(
        'list_daily_qa_history',
        params: {'p_couple_space_id': coupleSpaceId, 'p_limit': limit},
      );
      if (data is! List) return const <DailyQuestion>[];
      return data
          .whereType<Map<String, dynamic>>()
          .map(DailyQuestion.fromHistoryJson)
          .toList(growable: false);
    } catch (error) {
      throw lightInteractionFailure(error);
    }
  }

  @override
  Future<DailyQaHistoryPage> fetchHistoryPage(
    String coupleSpaceId, {
    DateTime? beforeDate,
    int limit = 20,
    bool pendingOnly = false,
  }) async {
    try {
      final data = await _client.rpc<dynamic>(
        'list_daily_qa_history_page',
        params: {
          'p_couple_space_id': coupleSpaceId,
          'p_before_date':
              beforeDate == null ? null : lightInteractionDateKey(beforeDate),
          'p_limit': limit,
          'p_pending_only': pendingOnly,
        },
      );
      return DailyQaHistoryPage.fromJson(_asMap(data));
    } catch (error) {
      throw lightInteractionFailure(error);
    }
  }

  @override
  Future<DailyQaDay> fetchDay(String coupleSpaceId, DateTime date) async {
    try {
      final data = await _client.rpc<dynamic>(
        'get_daily_qa_day',
        params: {
          'p_couple_space_id': coupleSpaceId,
          'p_question_date': lightInteractionDateKey(date),
        },
      );
      return DailyQaDay.fromJson(_asMap(data));
    } catch (error) {
      throw lightInteractionFailure(error);
    }
  }

  @override
  Future<DailyQaMonth> fetchMonth(
    String coupleSpaceId, {
    DateTime? monthStart,
  }) async {
    try {
      final data = await _client.rpc<dynamic>(
        'list_daily_qa_month',
        params: {
          'p_couple_space_id': coupleSpaceId,
          'p_month_start':
              monthStart == null ? null : lightInteractionDateKey(monthStart),
        },
      );
      return DailyQaMonth.fromJson(_asMap(data));
    } catch (error) {
      throw lightInteractionFailure(error);
    }
  }
}

Map<String, dynamic> _asMap(dynamic data) {
  if (data is Map<String, dynamic>) return data;
  if (data is Map) return Map<String, dynamic>.from(data);
  throw const FormatException('expected a JSON object from the RPC');
}
