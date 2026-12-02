import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:between_us/data/models/light_interactions.dart';
import 'package:between_us/features/home/light_interactions_controller.dart';
import 'package:between_us/features/home/light_interactions_repository.dart';

void main() {
  group('light interaction models', () {
    test('parses a shared mood row', () {
      final mood = CoupleMood.fromJson({
        'id': 'mood-1',
        'couple_space_id': 'space-1',
        'author_profile_id': 'alice',
        'mood_date': '2026-10-24',
        'mood_key': 'grateful',
        'visibility': 'shared',
        'note': '今天的风很温柔',
        'created_at': '2026-10-24T06:00:00.000+00:00',
        'updated_at': '2026-10-24T06:00:00.000+00:00',
      });
      expect(mood.moodKey, CoupleMoodKey.grateful);
      expect(mood.visibility, CoupleMoodVisibility.shared);
      expect(mood.isPrivate, isFalse);
      expect(mood.moodDate, DateTime(2026, 10, 24));
      expect(mood.note, '今天的风很温柔');
    });

    test('private mood is private and unknown keys fall back safely', () {
      final mood = CoupleMood.fromJson({
        'id': 'mood-2',
        'couple_space_id': 'space-1',
        'author_profile_id': 'alice',
        'mood_date': '2026-10-24',
        'mood_key': 'future-key',
        'visibility': 'private',
        'created_at': '2026-10-24T06:00:00.000+00:00',
        'updated_at': '2026-10-24T06:00:00.000+00:00',
      });
      expect(mood.isPrivate, isTrue);
      expect(mood.moodKey, CoupleMoodKey.calm);
    });

    test('parses a miss with and without seen_at', () {
      final unseen = CoupleMiss.fromJson({
        'id': 'miss-1',
        'couple_space_id': 'space-1',
        'sender_profile_id': 'alice',
        'recipient_profile_id': 'bob',
        'note': null,
        'created_at': '2026-10-24T06:00:00.000+00:00',
        'seen_at': null,
      });
      expect(unseen.isSeen, isFalse);
      final seen = CoupleMiss.fromJson({
        'id': 'miss-1',
        'couple_space_id': 'space-1',
        'sender_profile_id': 'alice',
        'recipient_profile_id': 'bob',
        'created_at': '2026-10-24T06:00:00.000+00:00',
        'seen_at': '2026-10-24T06:05:00.000+00:00',
      });
      expect(seen.isSeen, isTrue);
      expect(seen.seenAt, isNotNull);
    });

    test('parses a locked daily question without a partner answer', () {
      final question = DailyQuestion.fromJson({
        'question_date': '2026-10-24',
        'question_id': 'q-1',
        'prompt': '今天最想对我说的一句话是什么？',
        'my_answer': '想你了',
        'partner_answer': null,
        'unlocked': false,
        'answered_count': 1,
      });
      expect(question.hasAnswered, isTrue);
      expect(question.unlocked, isFalse);
      expect(question.partnerAnswer, isNull);
    });

    test('parses an unlocked daily question', () {
      final question = DailyQuestion.fromJson({
        'question_date': '2026-10-24',
        'question_id': 'q-1',
        'prompt': '今天最想对我说的一句话是什么？',
        'my_answer': '想你了',
        'partner_answer': '我也是',
        'unlocked': true,
        'answered_count': 2,
      });
      expect(question.unlocked, isTrue);
      expect(question.partnerAnswer, '我也是');
    });

    test('history rows derive unlock from the server-filtered answer', () {
      final locked = DailyQuestion.fromHistoryJson({
        'question_date': '2026-10-23',
        'prompt': '问题',
        'my_answer': '我的答案',
        'partner_answer': null,
      });
      expect(locked.unlocked, isFalse);
      expect(locked.answeredCount, 1);
      final unlocked = DailyQuestion.fromHistoryJson({
        'question_date': '2026-10-22',
        'prompt': '问题',
        'my_answer': '我的答案',
        'partner_answer': '对方答案',
      });
      expect(unlocked.unlocked, isTrue);
      expect(unlocked.answeredCount, 2);
    });

    test('today summary tolerates withdrawn moods and missing questions', () {
      final empty = TodayTogether.fromJson({
        'date': '2026-10-24',
        'unread_misses': 0,
        'misses_sent_last_day': 0,
        'my_mood': null,
        'partner_mood': null,
        'daily_question': null,
      });
      expect(empty.hasUnreadMiss, isFalse);
      expect(empty.myMood, isNull);
      expect(empty.dailyQuestion, isNull);

      final filled = TodayTogether.fromJson({
        'date': '2026-10-24',
        'unread_misses': 2,
        'misses_sent_last_day': 1,
        'my_mood': {
          'id': 'mood-me',
          'couple_space_id': 'space-1',
          'author_profile_id': 'alice',
          'mood_date': '2026-10-24',
          'mood_key': 'missing',
          'visibility': 'shared',
          'created_at': '2026-10-24T06:00:00.000+00:00',
          'updated_at': '2026-10-24T06:00:00.000+00:00',
        },
        'partner_mood': {
          'id': 'mood-partner',
          'couple_space_id': 'space-1',
          'author_profile_id': 'bob',
          'mood_date': '2026-10-24',
          'mood_key': 'happy',
          'visibility': 'shared',
          'created_at': '2026-10-24T06:00:00.000+00:00',
          'updated_at': '2026-10-24T06:00:00.000+00:00',
        },
      });
      expect(filled.hasUnreadMiss, isTrue);
      expect(filled.myMood?.moodKey, CoupleMoodKey.missing);
      expect(filled.partnerMood?.moodKey, CoupleMoodKey.happy);
      expect(filled.hasAnsweredToday, isFalse);
    });

    test('date keys are zero padded local dates', () {
      expect(lightInteractionDateKey(DateTime(2026, 1, 5)), '2026-01-05');
      expect(lightInteractionDateKey(DateTime(2026, 12, 31)), '2026-12-31');
    });

    test('Shanghai day boundary is 16:00 UTC', () {
      expect(
        LightInteractionsController.nextShanghaiMidnight(
          DateTime.utc(2026, 10, 27, 15, 59, 59),
        ),
        DateTime.utc(2026, 10, 27, 16),
      );
      expect(
        LightInteractionsController.nextShanghaiMidnight(
          DateTime.utc(2026, 10, 27, 16),
        ),
        DateTime.utc(2026, 10, 28, 16),
      );
      expect(
        LightInteractionsController.nextShanghaiMidnight(
          DateTime.utc(2026, 10, 27, 16, 0, 1),
        ),
        DateTime.utc(2026, 10, 28, 16),
      );
    });
  });

  group('light interaction failure mapping', () {
    test('rate limiting is its own outcome', () {
      final failure = lightInteractionFailure(
        const PostgrestException(message: 'miss_rate_limited', code: 'P0001'),
      );
      expect(failure.kind, LightInteractionFailureKind.rateLimited);
      expect(failure.isRetryable, isFalse);
    });

    test('locked answers are not a retryable network error', () {
      final failure = lightInteractionFailure(
        const PostgrestException(
          message: 'answers_already_unlocked',
          code: 'P0001',
        ),
      );
      expect(failure.kind, LightInteractionFailureKind.answersLocked);
      expect(failure.isRetryable, isFalse);
    });

    test('membership failures map to notMember', () {
      expect(
        lightInteractionFailure(
          const PostgrestException(
            message: 'not an active couple member',
            code: '42501',
          ),
        ).kind,
        LightInteractionFailureKind.notMember,
      );
      expect(
        lightInteractionFailure(const AuthException('jwt expired')).kind,
        LightInteractionFailureKind.notMember,
      );
    });

    test('partner not joined and out-of-window dates are distinct', () {
      expect(
        lightInteractionFailure(
          const PostgrestException(
            message: 'partner_not_joined',
            code: 'P0001',
          ),
        ).kind,
        LightInteractionFailureKind.partnerNotJoined,
      );
      expect(
        lightInteractionFailure(
          const PostgrestException(
            message: 'answer_date_out_of_window',
            code: '22023',
          ),
        ).kind,
        LightInteractionFailureKind.dateOutOfWindow,
      );
    });

    test('unknown errors stay retryable', () {
      final failure = lightInteractionFailure(Exception('socket closed'));
      expect(failure.kind, LightInteractionFailureKind.unknown);
      expect(failure.isRetryable, isTrue);
    });
  });
}
