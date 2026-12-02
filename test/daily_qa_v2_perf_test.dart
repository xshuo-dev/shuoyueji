import 'package:flutter/foundation.dart';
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

/// Counts every RPC so request-economy claims are measured, not asserted.
class _CountingRepository implements LightInteractionsRepository {
  final DateTime serverDay = DateTime(2026, 10, 28);
  final List<String> log = <String>[];

  DailyAnswerResult Function(String answer)? answerResult;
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

  int get total => log.length;

  @override
  Future<TodayTogether> fetchTodayTogether(String coupleSpaceId) async {
    log.add('get_today_together');
    return TodayTogether(
      date: serverDay,
      unreadMisses: 0,
      missesSentLastDay: 0,
      dailyQuestion: question,
      serverToday: serverDay,
    );
  }

  @override
  Future<DailyQuestion> fetchDailyQuestion(
    String coupleSpaceId, {
    DateTime? onDate,
  }) async {
    log.add('get_daily_question');
    return question;
  }

  @override
  Future<DailyAnswerResult> submitAnswer({
    required String coupleSpaceId,
    required DateTime questionDate,
    required String answer,
  }) async {
    log.add('submit_daily_answer');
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
  }) async {
    log.add('list_daily_qa_history');
    return const <DailyQuestion>[];
  }

  @override
  Future<DailyQaHistoryPage> fetchHistoryPage(
    String coupleSpaceId, {
    DateTime? beforeDate,
    int limit = 20,
    bool pendingOnly = false,
  }) async {
    log.add('list_daily_qa_history_page');
    return DailyQaHistoryPage(items: const <DailyQuestion>[], hasMore: false);
  }

  @override
  Future<DailyQaDay> fetchDay(String coupleSpaceId, DateTime date) async {
    log.add('get_daily_qa_day');
    return DailyQaDay(
      questionDate: date,
      question: question,
      hasQuestion: true,
      isToday: false,
      canAnswer: false,
      serverToday: serverDay,
    );
  }

  @override
  Future<DailyQaMonth> fetchMonth(
    String coupleSpaceId, {
    DateTime? monthStart,
  }) async {
    log.add('list_daily_qa_month');
    final start = monthStart ?? DateTime(2026, 10, 1);
    return DailyQaMonth(
      monthStart: start,
      monthEnd: DateTime(start.year, start.month + 1, 0),
      days: const <DailyQaMonthDay>[],
      serverToday: serverDay,
    );
  }

  @override
  Future<CoupleMiss> sendMiss({
    required String coupleSpaceId,
    required String clientRequestId,
    String? note,
  }) async {
    log.add('send_miss');
    return CoupleMiss(
      id: 'miss-1',
      coupleSpaceId: coupleSpaceId,
      senderProfileId: 'me',
      recipientProfileId: 'you',
      createdAt: serverDay,
    );
  }

  @override
  Future<int> markMissesSeen(String coupleSpaceId) async {
    log.add('mark_misses_seen');
    return 0;
  }

  @override
  Future<CoupleMood> setMood({
    required String coupleSpaceId,
    required DateTime moodDate,
    required CoupleMoodKey moodKey,
    CoupleMoodVisibility visibility = CoupleMoodVisibility.shared,
    String? note,
  }) async {
    log.add('set_mood');
    throw UnsupportedError('set_mood');
  }

  @override
  Future<bool> withdrawMood({
    required String coupleSpaceId,
    required DateTime moodDate,
  }) async {
    log.add('withdraw_mood');
    return false;
  }
}

LightInteractionsController _controller(_CountingRepository repository) =>
    LightInteractionsController(
      repository,
      pendingStore: _MemoryPendingMissStore(),
      realtimeEnabled: false,
      dayBoundaryEnabled: false,
    );

/// Replays the pre-optimisation call sequence on the same repository so the
/// "before" column is measured with the identical counters.
Future<int> _replayLegacySubmit(
  _CountingRepository repository, {
  required bool unlockedBySubmit,
}) async {
  repository.log.clear();
  final date = DateTime(2026, 10, 28);
  await repository.submitAnswer(
    coupleSpaceId: 'space-1',
    questionDate: date,
    answer: '想你了',
  );
  // 旧实现：提交后无条件再拉一次题目（:390-423 的 fetchQuestion 调用）
  await repository.fetchDailyQuestion('space-1', onDate: date);
  // 旧实现：couple_daily_answers 的 Realtime 事件触发 400ms 防抖后的强制
  // 首页刷新（`_spawnRealtimeRefresh` → `load(force: true)`）
  await repository.fetchTodayTogether('space-1');
  return repository.total;
}

void main() {
  test('submit keeps the request count at one when nothing unlocks', () async {
    final repository = _CountingRepository();
    final controller = _controller(repository);
    await controller.load('space-1');
    repository.log.clear();

    await controller.submitAnswer('想你了');

    debugPrint('[perf] first submit (no unlock): ${repository.log}');
    expect(repository.total, 1);
    expect(repository.log, <String>['submit_daily_answer']);
    controller.dispose();
  });

  test('the unlock refresh costs exactly one extra question fetch', () async {
    final repository = _CountingRepository();
    final controller = _controller(repository);
    repository.answerResult = (answer) => DailyAnswerResult(
      questionDate: DateTime(2026, 10, 28),
      answeredCount: 2,
      unlocked: true,
      serverToday: DateTime(2026, 10, 28),
    );
    await controller.load('space-1');
    repository.log.clear();

    await controller.submitAnswer('想你了');

    debugPrint('[perf] unlock moment: ${repository.log}');
    expect(repository.log, <String>[
      'submit_daily_answer',
      'get_daily_question',
    ]);
    controller.dispose();
  });

  test('a stale submit does not refetch the question', () async {
    final repository = _CountingRepository();
    repository.answerResult = (answer) => DailyAnswerResult(
      questionDate: DateTime(2026, 10, 27),
      answeredCount: 1,
      unlocked: false,
      serverToday: DateTime(2026, 10, 28),
      dateStale: true,
    );
    final controller = _controller(repository);
    await controller.load('space-1');
    repository.log.clear();

    await controller.submitAnswer('昨天的答案');
    await Future<void>.delayed(Duration.zero);

    debugPrint('[perf] stale submit: ${repository.log}');
    expect(repository.log, <String>[
      'submit_daily_answer',
      'get_today_together',
    ]);
    controller.dispose();
  });

  test('resume inside the freshness window makes no request', () async {
    final repository = _CountingRepository();
    final controller = _controller(repository);
    await controller.load('space-1');
    repository.log.clear();

    await controller.onAppForeground();

    debugPrint('[perf] resume within 60s: ${repository.log}');
    expect(repository.log, isEmpty);
    controller.dispose();
  });

  test('legacy submit sequence costs three RPCs (measured)', () async {
    final repository = _CountingRepository();
    final legacy = await _replayLegacySubmit(
      repository,
      unlockedBySubmit: false,
    );

    final controller = _controller(repository);
    await controller.load('space-1');
    repository.log.clear();
    await controller.submitAnswer('想你了');
    final current = repository.total;

    debugPrint('[perf] submit RPCs before=$legacy after=$current');
    expect(legacy, 3);
    expect(current, 1);
    controller.dispose();
  });

  test('legacy resume always refetched, new path is gated (measured)', () async {
    final repository = _CountingRepository();
    // 旧实现：didChangeAppLifecycleState 直接 refresh() → 每次回前台一次首页 RPC
    repository.log.clear();
    await repository.fetchTodayTogether('space-1');
    final legacy = repository.total;

    final controller = _controller(repository);
    await controller.load('space-1');
    repository.log.clear();
    await controller.onAppForeground();
    final current = repository.total;

    debugPrint('[perf] resume RPCs before=$legacy after=$current');
    expect(legacy, 1);
    expect(current, 0);
    controller.dispose();
  });
}

