import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/data/models/light_interactions.dart';
import 'package:between_us/features/home/light_interactions_controller.dart';
import 'package:between_us/features/home/light_interactions_repository.dart';

class _MemoryPendingMissStore implements PendingMissStore {
  final Map<String, List<PendingMiss>> _items = {};

  @override
  Future<List<PendingMiss>?> read(String coupleSpaceId) async =>
      List<PendingMiss>.from(_items[coupleSpaceId] ?? const <PendingMiss>[]);

  @override
  Future<void> write(String coupleSpaceId, List<PendingMiss> items) async {
    _items[coupleSpaceId] = List<PendingMiss>.from(items);
  }
}

/// Records every RPC the controller makes so the tests can assert request
/// counts instead of trusting static reasoning.
class _RecordingRepository implements LightInteractionsRepository {
  final String spaceId = 'space-1';
  final DateTime serverDay = DateTime(2026, 10, 28);

  int todayCalls = 0;
  int questionCalls = 0;
  int submitCalls = 0;
  int historyPageCalls = 0;
  int dayCalls = 0;
  int monthCalls = 0;

  TodayTogether? today;
  DailyQuestion question = DailyQuestion(
    questionDate: DateTime(2026, 10, 28),
    questionId: 'q-today',
    prompt: '今天最想对我说的一句话是什么？',
    myAnswer: null,
    partnerAnswer: null,
    unlocked: false,
    answeredCount: 0,
    serverToday: DateTime(2026, 10, 28),
    isToday: true,
    canAnswer: true,
  );
  DailyAnswerResult Function(String answer)? answerResult;
  List<DailyQaHistoryPage> pages = const <DailyQaHistoryPage>[];
  Completer<TodayTogether>? pendingToday;

  @override
  Future<TodayTogether> fetchTodayTogether(String coupleSpaceId) async {
    todayCalls++;
    final pending = pendingToday;
    if (pending != null) {
      pendingToday = null;
      return pending.future;
    }
    return today ?? _defaultToday();
  }

  TodayTogether _defaultToday() => TodayTogether(
    date: serverDay,
    unreadMisses: 0,
    missesSentLastDay: 0,
    dailyQuestion: question,
    serverToday: serverDay,
  );

  @override
  Future<CoupleMiss> sendMiss({
    required String coupleSpaceId,
    required String clientRequestId,
    String? note,
  }) async => CoupleMiss(
    id: 'miss-1',
    coupleSpaceId: coupleSpaceId,
    senderProfileId: 'me',
    recipientProfileId: 'you',
    note: note,
    createdAt: DateTime(2026, 10, 28, 9),
    seenAt: null,
  );

  @override
  Future<int> markMissesSeen(String coupleSpaceId) async => 0;

  @override
  Future<CoupleMood> setMood({
    required String coupleSpaceId,
    required DateTime moodDate,
    required CoupleMoodKey moodKey,
    CoupleMoodVisibility visibility = CoupleMoodVisibility.shared,
    String? note,
  }) async => CoupleMood(
    id: 'mood-1',
    coupleSpaceId: coupleSpaceId,
    authorProfileId: 'me',
    moodDate: moodDate,
    moodKey: moodKey,
    visibility: visibility,
    note: note,
    createdAt: DateTime(2026, 10, 28, 9),
    updatedAt: DateTime(2026, 10, 28, 9),
  );

  @override
  Future<bool> withdrawMood({
    required String coupleSpaceId,
    required DateTime moodDate,
  }) async => true;

  @override
  Future<DailyQuestion> fetchDailyQuestion(
    String coupleSpaceId, {
    DateTime? onDate,
  }) async {
    questionCalls++;
    return question;
  }

  @override
  Future<DailyAnswerResult> submitAnswer({
    required String coupleSpaceId,
    required DateTime questionDate,
    required String answer,
  }) async {
    submitCalls++;
    final custom = answerResult;
    if (custom != null) return custom(answer);
    return DailyAnswerResult(
      questionDate: questionDate,
      answeredCount: 1,
      unlocked: false,
      serverToday: serverDay,
    );
  }

  @override
  Future<List<DailyQuestion>> fetchHistory(
    String coupleSpaceId, {
    int limit = 20,
  }) async => pages.isEmpty ? const <DailyQuestion>[] : pages.first.items;

  @override
  Future<DailyQaHistoryPage> fetchHistoryPage(
    String coupleSpaceId, {
    DateTime? beforeDate,
    int limit = 20,
    bool pendingOnly = false,
  }) async {
    final index = historyPageCalls;
    historyPageCalls++;
    if (index < pages.length) return pages[index];
    return DailyQaHistoryPage(items: const [], hasMore: false);
  }

  @override
  Future<DailyQaDay> fetchDay(String coupleSpaceId, DateTime date) async {
    dayCalls++;
    return DailyQaDay(
      questionDate: date,
      question: question,
      hasQuestion: true,
      isToday: false,
      canAnswer: false,
      commentCount: 2,
      hasComments: true,
      serverToday: serverDay,
    );
  }

  @override
  Future<DailyQaMonth> fetchMonth(
    String coupleSpaceId, {
    DateTime? monthStart,
  }) async {
    monthCalls++;
    final start = monthStart ?? DateTime(2026, 10, 1);
    return DailyQaMonth(
      monthStart: start,
      monthEnd: DateTime(start.year, start.month + 1, 0),
      days: <DailyQaMonthDay>[
        DailyQaMonthDay(
          date: DateTime(start.year, start.month, 1),
          answeredCount: 2,
          unlocked: true,
          myAnswered: true,
        ),
      ],
      serverToday: serverDay,
    );
  }
}

LightInteractionsController _controller(_RecordingRepository repository) {
  return LightInteractionsController(
    repository,
    pendingStore: _MemoryPendingMissStore(),
    realtimeEnabled: false,
    dayBoundaryEnabled: false,
  );
}

DailyQuestion _questionAt(
  DateTime date, {
  String? myAnswer,
  String? partnerAnswer,
  bool unlocked = false,
  int answeredCount = 0,
}) {
  return DailyQuestion(
    questionDate: date,
    questionId: 'q-${date.day}',
    prompt: '第 ${date.day} 天的问题',
    myAnswer: myAnswer,
    partnerAnswer: partnerAnswer,
    unlocked: unlocked,
    answeredCount: answeredCount,
    serverToday: DateTime(2026, 10, 28),
  );
}

void main() {
  group('v2 models', () {
    test('daily question parses server_today and answer flags', () {
      final question = DailyQuestion.fromJson({
        'question_date': '2026-10-28',
        'question_id': 'q-1',
        'prompt': '今天最想对我说的一句话是什么？',
        'my_answer': null,
        'partner_answer': null,
        'unlocked': false,
        'answered_count': 0,
        'server_today': '2026-10-28',
        'is_today': true,
        'can_answer': true,
        'comment_count': 0,
        'has_comments': false,
      });
      expect(question.serverToday, DateTime(2026, 10, 28));
      expect(question.isToday, isTrue);
      expect(question.canAnswer, isTrue);
      expect(question.dateKey, '2026-10-28');
    });

    test('partnerAnswered only when the partner wrote and I did not', () {
      DailyQuestion question({String? myAnswer, required int answeredCount}) {
        return DailyQuestion(
          questionDate: DateTime(2026, 11, 9),
          questionId: 'q-late',
          prompt: '补写的问题',
          myAnswer: myAnswer,
          unlocked: false,
          answeredCount: answeredCount,
          serverToday: DateTime(2026, 11, 11),
          isToday: false,
          canAnswer: true,
        );
      }

      expect(question(myAnswer: null, answeredCount: 1).partnerAnswered, isTrue);
      expect(
        question(myAnswer: '我先写了', answeredCount: 2).partnerAnswered,
        isFalse,
      );
      expect(question(myAnswer: null, answeredCount: 0).partnerAnswered, isFalse);
    });

    test('history page and day/month payloads parse', () {
      final page = DailyQaHistoryPage.fromJson({
        'server_today': '2026-10-28',
        'items': [
          {
            'question_date': '2026-10-27',
            'question_id': 'q-2',
            'prompt': '昨天的问题',
            'my_answer': 'A',
            'partner_answer': 'B',
            'unlocked': true,
            'answered_count': 2,
            'comment_count': 3,
            'has_comments': true,
          },
        ],
        'has_more': true,
        'next_cursor': '2026-10-27',
        'page_size': 20,
      });
      expect(page.items, hasLength(1));
      expect(page.items.first.unlocked, isTrue);
      expect(page.items.first.commentCount, 3);
      expect(page.hasMore, isTrue);
      expect(page.nextCursor, DateTime(2026, 10, 27));
      expect(page.serverToday, DateTime(2026, 10, 28));

      final day = DailyQaDay.fromJson({
        'question_date': '2026-10-26',
        'has_question': true,
        'question_id': 'q-3',
        'prompt': '前天的问题',
        'my_answer': 'A',
        'partner_answer': null,
        'unlocked': false,
        'answered_count': 1,
        'is_today': false,
        'can_answer': false,
        'comment_count': 0,
        'has_comments': false,
        'server_today': '2026-10-28',
      });
      expect(day.hasQuestion, isTrue);
      expect(day.unlocked, isFalse);
      expect(day.question?.myAnswer, 'A');

      final month = DailyQaMonth.fromJson({
        'server_today': '2026-10-28',
        'month_start': '2026-10-01',
        'month_end': '2026-10-31',
        'days': [
          {
            'question_date': '2026-10-01',
            'answered_count': 2,
            'unlocked': true,
            'my_answered': true,
            'comment_count': 0,
            'has_comments': false,
          },
        ],
      });
      expect(month.days.single.unlocked, isTrue);
      expect(month.days.single.hasActivity, isTrue);
      expect(month.serverToday, DateTime(2026, 10, 28));
    });

    test('answer result carries server_today and date_stale', () {
      final result = DailyAnswerResult.fromJson({
        'question_date': '2026-10-27',
        'answered_count': 2,
        'unlocked': true,
        'server_today': '2026-10-28',
        'date_stale': true,
      });
      expect(result.serverToday, DateTime(2026, 10, 28));
      expect(result.dateStale, isTrue);
      expect(result.unlocked, isTrue);
    });
  });

  group('controller request economy', () {
    test('submitting a first answer does not re-fetch the question', () async {
      final repository = _RecordingRepository();
      final controller = _controller(repository);
      await controller.load(repository.spaceId);
      await controller.fetchQuestion();
      final questionCallsBefore = repository.questionCalls;
      final todayCallsBefore = repository.todayCalls;

      final outcome = await controller.submitAnswer('想你了');

      expect(outcome, AnswerSubmitOutcome.submitted);
      expect(repository.questionCalls, questionCallsBefore);
      expect(repository.todayCalls, todayCallsBefore);
      expect(controller.question?.myAnswer, '想你了');
      expect(controller.question?.unlocked, isFalse);
      controller.dispose();
    });

    test('the unlock moment refreshes exactly once', () async {
      final repository = _RecordingRepository();
      repository.answerResult = (answer) => DailyAnswerResult(
        questionDate: DateTime(2026, 10, 28),
        answeredCount: 2,
        unlocked: true,
        serverToday: DateTime(2026, 10, 28),
      );
      final controller = _controller(repository);
      await controller.load(repository.spaceId);
      await controller.fetchQuestion();
      final questionCallsBefore = repository.questionCalls;
      repository.question = _questionAt(
        DateTime(2026, 10, 28),
        myAnswer: '想你了',
        partnerAnswer: '我也是',
        unlocked: true,
        answeredCount: 2,
      );

      final outcome = await controller.submitAnswer('想你了');

      expect(outcome, AnswerSubmitOutcome.unlocked);
      expect(repository.questionCalls, questionCallsBefore + 1);
      expect(controller.question?.partnerAnswer, '我也是');
      controller.dispose();
    });

    test('a stale submit triggers one background refresh', () async {
      final repository = _RecordingRepository();
      repository.answerResult = (answer) => DailyAnswerResult(
        questionDate: DateTime(2026, 10, 27),
        answeredCount: 1,
        unlocked: false,
        serverToday: DateTime(2026, 10, 28),
        dateStale: true,
      );
      final controller = _controller(repository);
      await controller.load(repository.spaceId);
      await controller.fetchQuestion();
      final todayCallsBefore = repository.todayCalls;

      await controller.submitAnswer('昨天的话');
      await Future<void>.delayed(Duration.zero);

      expect(repository.todayCalls, todayCallsBefore + 1);
      expect(controller.serverToday, DateTime(2026, 10, 28));
      controller.dispose();
    });

    test('a slow earlier load cannot overwrite a newer one', () async {
      final repository = _RecordingRepository();
      final controller = _controller(repository);
      final gate = Completer<TodayTogether>();
      repository.pendingToday = gate;

      final slowLoad = controller.load(repository.spaceId);
      await controller.load(repository.spaceId, force: true);
      final freshDate = controller.today?.date;

      gate.complete(
        TodayTogether(
          date: DateTime(2026, 10, 20),
          unreadMisses: 9,
          missesSentLastDay: 9,
          dailyQuestion: null,
          serverToday: DateTime(2026, 10, 28),
        ),
      );
      await slowLoad;

      expect(controller.today?.date, freshDate);
      expect(controller.today?.unreadMisses, isNot(9));
      controller.dispose();
    });
  });

  group('controller history paging', () {
    Future<void> prime(_RecordingRepository repository) async {
      repository.pages = [
        DailyQaHistoryPage(
          items: [_questionAt(DateTime(2026, 10, 27)), _questionAt(DateTime(2026, 10, 26))],
          hasMore: true,
          nextCursor: DateTime(2026, 10, 26),
          serverToday: DateTime(2026, 10, 28),
        ),
        DailyQaHistoryPage(
          items: [_questionAt(DateTime(2026, 10, 26)), _questionAt(DateTime(2026, 10, 25))],
          hasMore: false,
          nextCursor: DateTime(2026, 10, 25),
          serverToday: DateTime(2026, 10, 28),
        ),
      ];
    }

    test('next page appends without duplicating a day', () async {
      final repository = _RecordingRepository();
      await prime(repository);
      final controller = _controller(repository);
      await controller.load(repository.spaceId);

      final first = await controller.loadHistoryPage();
      expect(first?.items, hasLength(2));
      expect(controller.historyHasMore, isTrue);

      final second = await controller.loadHistoryPage(
        before: first?.nextCursor,
      );
      expect(second?.items.map((item) => item.dateKey).toList(), [
        '2026-10-27',
        '2026-10-26',
        '2026-10-25',
      ]);
      expect(controller.historyHasMore, isFalse);
      expect(controller.history, hasLength(3));
      controller.dispose();
    });

    test('first page resets the merged list', () async {
      final repository = _RecordingRepository();
      await prime(repository);
      final controller = _controller(repository);
      await controller.load(repository.spaceId);

      await controller.loadHistoryPage();
      expect(controller.history, hasLength(2));

      repository.historyPageCalls = 0;
      repository.pages = [
        DailyQaHistoryPage(
          items: [_questionAt(DateTime(2026, 10, 27))],
          hasMore: false,
          serverToday: DateTime(2026, 10, 28),
        ),
      ];
      await controller.loadHistoryPage();
      expect(controller.history, hasLength(1));
      controller.dispose();
    });

    test('day and month lookups go through the repository', () async {
      final repository = _RecordingRepository();
      final controller = _controller(repository);
      await controller.load(repository.spaceId);

      final day = await controller.loadDay(DateTime(2026, 10, 20));
      final month = await controller.loadMonth(monthStart: DateTime(2026, 10, 1));

      expect(day?.hasComments, isTrue);
      expect(day?.commentCount, 2);
      expect(month?.days, hasLength(1));
      expect(repository.dayCalls, 1);
      expect(repository.monthCalls, 1);
      controller.dispose();
    });
  });

  group('v0.7 unlimited late-answer payloads', () {
    test('a date without an original question parses as has_question=false', () {
      final question = DailyQuestion.fromJson({
        'question_date': '2026-11-11',
        'question_id': null,
        'prompt': null,
        'has_question': false,
        'my_answer': null,
        'partner_answer': null,
        'unlocked': false,
        'answered_count': 0,
        'server_today': '2026-11-11',
        'is_today': true,
        'can_answer': false,
        'can_edit': false,
        'partner_answered': false,
        'space_ready': true,
        'comment_count': 0,
        'has_comments': false,
      });

      expect(question.hasQuestion, isFalse);
      expect(question.questionId, isEmpty);
      expect(question.prompt, isEmpty);
      expect(question.canAnswer, isFalse);
      expect(question.canEdit, isFalse);
      expect(question.spaceReady, isTrue);
    });

    test('editing flags and edited result parse', () {
      final question = DailyQuestion.fromJson({
        'question_date': '2026-11-09',
        'question_id': 'q-old',
        'prompt': '旧问题',
        'my_answer': '我的答案',
        'partner_answer': null,
        'unlocked': false,
        'answered_count': 1,
        'server_today': '2026-11-11',
        'is_today': false,
        'can_answer': false,
        'can_edit': true,
        'partner_answered': true,
        'space_ready': true,
      });
      final result = DailyAnswerResult.fromJson({
        'question_date': '2026-11-09',
        'answered_count': 1,
        'unlocked': false,
        'server_today': '2026-11-11',
        'edited': true,
      });

      expect(question.canEdit, isTrue);
      expect(question.partnerAnswered, isFalse);
      expect(result.edited, isTrue);
    });

    test('today payload exposes late-answer pending counts', () {
      final today = TodayTogether.fromJson({
        'date': '2026-11-11',
        'unread_misses': 0,
        'misses_sent_last_day': 0,
        'my_mood': null,
        'partner_mood': null,
        'server_today': '2026-11-11',
        'space_ready': true,
        'daily_qa_pending': {
          'count': 3,
          'partner_answered_count': 2,
        },
      });

      expect(today.dailyQaPendingCount, 3);
      expect(today.dailyQaPendingPartnerAnsweredCount, 2);
      expect(today.hasDailyQaPending, isTrue);
      expect(today.spaceReady, isTrue);
    });

    test('month rows expose can_answer/can_edit/partner_answered', () {
      final day = DailyQaMonthDay.fromJson({
        'question_date': '2026-11-08',
        'answered_count': 1,
        'unlocked': false,
        'my_answered': false,
        'can_answer': true,
        'can_edit': false,
        'partner_answered': true,
        'comment_count': 0,
        'has_comments': false,
      });

      expect(day.canAnswer, isTrue);
      expect(day.canEdit, isFalse);
      expect(day.partnerAnswered, isTrue);
    });
  });
}

