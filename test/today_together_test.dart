import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_strings.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/data/models/entry_comment.dart';
import 'package:between_us/data/models/light_interactions.dart';
import 'package:between_us/features/home/daily_qa_comments_repository.dart';
import 'package:between_us/features/home/light_interactions_controller.dart';
import 'package:between_us/features/home/light_interactions_repository.dart';
import 'package:between_us/features/home/today_together_card.dart';

class _MemoryPendingMissStore implements PendingMissStore {
  final Map<String, List<PendingMiss>> _items = {};

  @override
  Future<List<PendingMiss>?> read(String coupleSpaceId) async =>
      List<PendingMiss>.from(_items[coupleSpaceId] ?? const <PendingMiss>[]);

  @override
  Future<void> write(String coupleSpaceId, List<PendingMiss> items) async {
    _items[coupleSpaceId] = List<PendingMiss>.from(items);
  }

  int count(String coupleSpaceId) => _items[coupleSpaceId]?.length ?? 0;
}

class _FakeLightRepository implements LightInteractionsRepository {
  TodayTogether today = TodayTogether(
    date: DateTime(2026, 10, 24),
    unreadMisses: 2,
    missesSentLastDay: 1,
    dailyQuestion: DailyQuestion(
      questionDate: DateTime(2026, 10, 24),
      questionId: 'q-1',
      prompt: '今天最想对我说的一句话是什么？',
      myAnswer: null,
      partnerAnswer: null,
      unlocked: false,
      answeredCount: 0,
    ),
  );

  Object? sendError;
  Object? moodError;
  Object? answerError;
  int sendCalls = 0;
  int moodCalls = 0;
  int answerCalls = 0;
  int markSeenCalls = 0;
  String? lastMoodKey;
  CoupleMoodVisibility? lastMoodVisibility;
  String? lastAnswer;

  @override
  Future<TodayTogether> fetchTodayTogether(String coupleSpaceId) async => today;

  @override
  Future<CoupleMiss> sendMiss({
    required String coupleSpaceId,
    required String clientRequestId,
    String? note,
  }) async {
    sendCalls++;
    final error = sendError;
    if (error != null) throw error;
    return CoupleMiss(
      id: 'miss-$sendCalls',
      coupleSpaceId: coupleSpaceId,
      senderProfileId: 'alice',
      recipientProfileId: 'bob',
      createdAt: DateTime(2026, 10, 24, 12),
    );
  }

  @override
  Future<int> markMissesSeen(String coupleSpaceId) async {
    markSeenCalls++;
    return 2;
  }

  @override
  Future<CoupleMood> setMood({
    required String coupleSpaceId,
    required DateTime moodDate,
    required CoupleMoodKey moodKey,
    CoupleMoodVisibility visibility = CoupleMoodVisibility.shared,
    String? note,
  }) async {
    moodCalls++;
    lastMoodKey = moodKey.name;
    lastMoodVisibility = visibility;
    final error = moodError;
    if (error != null) throw error;
    return CoupleMood(
      id: 'mood-1',
      coupleSpaceId: coupleSpaceId,
      authorProfileId: 'alice',
      moodDate: moodDate,
      moodKey: moodKey,
      visibility: visibility,
      note: note,
      createdAt: DateTime(2026, 10, 24, 12),
      updatedAt: DateTime(2026, 10, 24, 12),
    );
  }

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
    return today.dailyQuestion!;
  }

  @override
  Future<DailyAnswerResult> submitAnswer({
    required String coupleSpaceId,
    required DateTime questionDate,
    required String answer,
  }) async {
    answerCalls++;
    lastAnswer = answer;
    final error = answerError;
    if (error != null) throw error;
    return DailyAnswerResult(
      questionDate: questionDate,
      answeredCount: 1,
      unlocked: false,
    );
  }

  @override
  Future<List<DailyQuestion>> fetchHistory(
    String coupleSpaceId, {
    int limit = 20,
  }) async => const <DailyQuestion>[];

  @override
  Future<DailyQaHistoryPage> fetchHistoryPage(
    String coupleSpaceId, {
    DateTime? beforeDate,
    int limit = 20,
    bool pendingOnly = false,
  }) async => DailyQaHistoryPage(
    items: await fetchHistory(coupleSpaceId, limit: limit),
    hasMore: false,
  );

  @override
  Future<DailyQaDay> fetchDay(String coupleSpaceId, DateTime date) async {
    return DailyQaDay(questionDate: date, serverToday: DateTime(2026, 10, 27));
  }

  @override
  Future<DailyQaMonth> fetchMonth(
    String coupleSpaceId, {
    DateTime? monthStart,
  }) async {
    final start = monthStart ?? DateTime(2026, 10, 1);
    return DailyQaMonth(
      monthStart: start,
      monthEnd: DateTime(start.year, start.month + 1, 0),
      days: const <DailyQaMonthDay>[],
      serverToday: DateTime(2026, 10, 27),
    );
  }
}

class _FakeDailyQaCommentsRepository implements DailyQaCommentsRepository {
  _FakeDailyQaCommentsRepository(this.items);

  final List<EntryComment> items;

  @override
  Future<List<EntryComment>> fetch({
    required String spaceId,
    required DateTime questionDate,
    required String questionId,
    int limit = 60,
    int offset = 0,
  }) async => items.skip(offset).take(limit).toList();

  @override
  Future<void> create({
    required String spaceId,
    required DateTime questionDate,
    required String questionId,
    required String authorId,
    required String body,
    String? parentCommentId,
    String? replyToProfileId,
  }) async {}

  @override
  Future<void> archive(String commentId) async {}

  @override
  Stream<List<EntryComment>> watch({
    required String spaceId,
    required DateTime questionDate,
    required String questionId,
  }) => const Stream.empty();
}

void main() {
  group('LightInteractionsController', () {
    test('loads the today summary and question', () async {
      final repository = _FakeLightRepository();
      final controller = LightInteractionsController(
        repository,
        pendingStore: _MemoryPendingMissStore(),
        realtimeEnabled: false,
        dayBoundaryEnabled: false,
      );
      addTearDown(controller.dispose);

      await controller.load('space-1');

      expect(controller.hasData, isTrue);
      expect(controller.today?.unreadMisses, 2);
      expect(controller.question?.prompt, contains('最想对我说'));
      expect(controller.loading, isFalse);
    });

    test('loads the late-answer pending counter from the today payload', () async {
      final repository = _FakeLightRepository();
      repository.today = repository.today.copyWith(
        dailyQaPendingCount: 3,
        dailyQaPendingPartnerAnsweredCount: 2,
        spaceReady: true,
      );
      final controller = LightInteractionsController(
        repository,
        pendingStore: _MemoryPendingMissStore(),
        realtimeEnabled: false,
        dayBoundaryEnabled: false,
      );
      addTearDown(controller.dispose);

      await controller.load('space-1');

      expect(controller.lateAnswerPendingCount, 3);
      expect(controller.lateAnswerPendingPartnerAnsweredCount, 2);
      expect(controller.hasLateAnswerPending, isTrue);
      expect(controller.spaceReady, isTrue);
    });

    test('failed miss is queued and flushed on the next load', () async {
      final repository = _FakeLightRepository();
      final store = _MemoryPendingMissStore();
      final controller = LightInteractionsController(
        repository,
        pendingStore: store,
        realtimeEnabled: false,
        dayBoundaryEnabled: false,
      );
      addTearDown(controller.dispose);
      await controller.load('space-1');

      repository.sendError = const LightInteractionException(
        LightInteractionFailureKind.unknown,
      );
      final outcome = await controller.sendMiss(note: '在忙吗');
      expect(outcome, MissSendOutcome.queued);
      expect(store.count('space-1'), 1);
      expect(controller.pendingMissCount, 1);

      repository.sendError = null;
      await controller.load('space-1', force: true);
      expect(store.count('space-1'), 0);
      expect(controller.pendingMissCount, 0);
      expect(repository.sendCalls, 2);
    });

    test('rate-limited miss is not queued as a retry', () async {
      final repository = _FakeLightRepository();
      final store = _MemoryPendingMissStore();
      final controller = LightInteractionsController(
        repository,
        pendingStore: store,
        realtimeEnabled: false,
        dayBoundaryEnabled: false,
      );
      addTearDown(controller.dispose);
      await controller.load('space-1');

      repository.sendError = const LightInteractionException(
        LightInteractionFailureKind.rateLimited,
      );
      final outcome = await controller.sendMiss();
      expect(outcome, MissSendOutcome.rateLimited);
      expect(store.count('space-1'), 0);
    });

    test('marking misses seen clears the unread count', () async {
      final repository = _FakeLightRepository();
      final controller = LightInteractionsController(
        repository,
        pendingStore: _MemoryPendingMissStore(),
        realtimeEnabled: false,
        dayBoundaryEnabled: false,
      );
      addTearDown(controller.dispose);
      await controller.load('space-1');

      await controller.markMissesSeen();

      expect(repository.markSeenCalls, 1);
      expect(controller.today?.unreadMisses, 0);
    });

    test('saving a mood updates the summary in place', () async {
      final repository = _FakeLightRepository();
      final controller = LightInteractionsController(
        repository,
        pendingStore: _MemoryPendingMissStore(),
        realtimeEnabled: false,
        dayBoundaryEnabled: false,
      );
      addTearDown(controller.dispose);
      await controller.load('space-1');

      final outcome = await controller.setMood(
        moodKey: CoupleMoodKey.missing,
        visibility: CoupleMoodVisibility.private,
      );

      expect(outcome, MoodSaveOutcome.saved);
      expect(repository.lastMoodKey, 'missing');
      expect(repository.lastMoodVisibility, CoupleMoodVisibility.private);
      expect(controller.today?.myMood?.moodKey, CoupleMoodKey.missing);
      expect(controller.today?.myMood?.isPrivate, isTrue);
    });

    test('fetching a newer question advances the stale summary date', () async {
      final repository = _FakeLightRepository();
      final controller = LightInteractionsController(
        repository,
        pendingStore: _MemoryPendingMissStore(),
        realtimeEnabled: false,
        dayBoundaryEnabled: false,
      );
      addTearDown(controller.dispose);
      await controller.load('space-1');

      repository.today = TodayTogether(
        date: DateTime(2026, 10, 25),
        unreadMisses: 0,
        missesSentLastDay: 0,
        dailyQuestion: DailyQuestion(
          questionDate: DateTime(2026, 10, 25),
          questionId: 'q-2',
          prompt: '新一天的问题',
          unlocked: false,
          answeredCount: 0,
        ),
      );
      final fetched = await controller.fetchQuestion();

      expect(fetched?.questionDate, DateTime(2026, 10, 25));
      expect(controller.today?.date, DateTime(2026, 10, 25));
      expect(controller.today?.dailyQuestion?.questionId, 'q-2');
    });

    test('submitting an answer refreshes the question state', () async {
      final repository = _FakeLightRepository();
      final controller = LightInteractionsController(
        repository,
        pendingStore: _MemoryPendingMissStore(),
        realtimeEnabled: false,
        dayBoundaryEnabled: false,
      );
      addTearDown(controller.dispose);
      await controller.load('space-1');
      await controller.fetchQuestion();

      final outcome = await controller.submitAnswer('想你了');

      expect(outcome, AnswerSubmitOutcome.submitted);
      expect(repository.answerCalls, 1);
      expect(repository.lastAnswer, '想你了');
    });

    test('answer already unlocked is reported as such', () async {
      final repository = _FakeLightRepository();
      repository.answerError = const LightInteractionException(
        LightInteractionFailureKind.answersLocked,
      );
      final controller = LightInteractionsController(
        repository,
        pendingStore: _MemoryPendingMissStore(),
        realtimeEnabled: false,
        dayBoundaryEnabled: false,
      );
      addTearDown(controller.dispose);
      await controller.load('space-1');
      await controller.fetchQuestion();

      expect(
        await controller.submitAnswer('改一下'),
        AnswerSubmitOutcome.alreadyUnlocked,
      );
    });
  });

  group('TodayTogetherCard', () {
    Future<LightInteractionsController> pumpCard(
      WidgetTester tester,
      _FakeLightRepository repository, {
      DailyQaCommentsRepository? commentsRepository,
    }) async {
      final controller = LightInteractionsController(
        repository,
        pendingStore: _MemoryPendingMissStore(),
        realtimeEnabled: false,
        dayBoundaryEnabled: false,
      );
      addTearDown(controller.dispose);
      final appController = AppController();
      addTearDown(appController.dispose);
      await controller.load('space-1');
      final withComments = commentsRepository != null;
      await tester.pumpWidget(
        AppScope(
          controller: appController,
          child: MaterialApp(
            theme: AppTheme.light,
            locale: const Locale('zh', 'CN'),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: TodayTogetherCard(
                  controller: controller,
                  strings: const AppStrings.forLanguage(AppLanguage.zhCn),
                  isDark: false,
                  coupleSpaceId: withComments ? 'space-1' : null,
                  selfProfileId: withComments ? 'alice' : null,
                  selfDisplayName: withComments ? '小满' : null,
                  partnerDisplayName: withComments ? '阿澈' : null,
                  dailyQaCommentsRepository: commentsRepository,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return controller;
    }

    testWidgets('shows the daily card, miss button and question prompt', (
      tester,
    ) async {
      await pumpCard(tester, _FakeLightRepository());

      expect(find.text('今日彼此'), findsOneWidget);
      expect(find.text('想你了'), findsWidgets);
      expect(find.textContaining('今天最想对我说的一句话'), findsOneWidget);
      expect(find.textContaining('TA 也想你了'), findsOneWidget);
    });

    testWidgets('history button shows the late-answer pending badge', (
      tester,
    ) async {
      final repository = _FakeLightRepository();
      repository.today = repository.today.copyWith(
        dailyQaPendingCount: 2,
        spaceReady: true,
      );
      await pumpCard(tester, repository);

      expect(
        find.byKey(const ValueKey('daily-qa-pending-badge')),
        findsOneWidget,
      );
    });

    testWidgets('sending 想你了 calls the repository and confirms locally', (
      tester,
    ) async {
      final repository = _FakeLightRepository();
      await pumpCard(tester, repository);

      await tester.tap(find.byKey(const ValueKey('miss-you-button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repository.sendCalls, 1);
      expect(find.text('已送到'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets(
      'locked answer shows the waiting copy, never the partner text',
      (tester) async {
        final repository = _FakeLightRepository();
        repository.today = TodayTogether(
          date: DateTime(2026, 10, 24),
          unreadMisses: 0,
          missesSentLastDay: 0,
          dailyQuestion: DailyQuestion(
            questionDate: DateTime(2026, 10, 24),
            questionId: 'q-1',
            prompt: '今天最想对我说的一句话是什么？',
            myAnswer: '想你了',
            partnerAnswer: null,
            unlocked: false,
            answeredCount: 1,
          ),
        );
        await pumpCard(tester, repository);

        expect(find.textContaining('想你了'), findsWidgets);
        expect(find.text('等 TA 写完，答案就一起打开'), findsOneWidget);
        expect(find.textContaining('TA 的答案'), findsNothing);
      },
    );

    testWidgets('locked question shows the comments gate before unlock', (
      tester,
    ) async {
      final repository = _FakeLightRepository();
      repository.today = TodayTogether(
        date: DateTime(2026, 10, 24),
        unreadMisses: 0,
        missesSentLastDay: 0,
        dailyQuestion: DailyQuestion(
          questionDate: DateTime(2026, 10, 24),
          questionId: 'q-1',
          prompt: '今天最想对我说的一句话是什么？',
          myAnswer: '想你了',
          partnerAnswer: null,
          unlocked: false,
          answeredCount: 1,
        ),
      );
      final comments = _FakeDailyQaCommentsRepository([
        EntryComment(
          id: 'must-not-render',
          coupleSpaceId: 'space-1',
          entryType: 'daily_question',
          entryId: 'q-1',
          authorProfileId: 'bob',
          body: '这条不应该出现',
          createdAt: DateTime(2026, 10, 24, 10),
          questionDate: DateTime(2026, 10, 24),
        ),
      ]);
      await pumpCard(tester, repository, commentsRepository: comments);

      expect(find.textContaining('我们的悄悄话'), findsOneWidget);
      expect(find.text('等你们都回答后，悄悄话就打开'), findsOneWidget);
      expect(find.text('这条不应该出现'), findsNothing);
    });

    testWidgets('unlocked question shows the couple comments below answers', (
      tester,
    ) async {
      final repository = _FakeLightRepository();
      repository.today = TodayTogether(
        date: DateTime(2026, 10, 24),
        unreadMisses: 0,
        missesSentLastDay: 0,
        dailyQuestion: DailyQuestion(
          questionDate: DateTime(2026, 10, 24),
          questionId: 'q-1',
          prompt: '今天最想对我说的一句话是什么？',
          myAnswer: '想你了',
          partnerAnswer: '我也是',
          unlocked: true,
          answeredCount: 2,
        ),
      );
      final comments = _FakeDailyQaCommentsRepository([
        EntryComment(
          id: 'c-1',
          coupleSpaceId: 'space-1',
          entryType: 'daily_question',
          entryId: 'q-1',
          authorProfileId: 'bob',
          body: '今天也想你',
          createdAt: DateTime(2026, 10, 24, 10),
          questionDate: DateTime(2026, 10, 24),
        ),
      ]);
      await pumpCard(tester, repository, commentsRepository: comments);

      expect(find.textContaining('我们的悄悄话'), findsOneWidget);
      expect(find.text('今天也想你'), findsOneWidget);
    });

    testWidgets('unlocked question shows both answers', (tester) async {
      final repository = _FakeLightRepository();
      repository.today = TodayTogether(
        date: DateTime(2026, 10, 24),
        unreadMisses: 0,
        missesSentLastDay: 0,
        dailyQuestion: DailyQuestion(
          questionDate: DateTime(2026, 10, 24),
          questionId: 'q-1',
          prompt: '今天最想对我说的一句话是什么？',
          myAnswer: '想你了',
          partnerAnswer: '我也是',
          unlocked: true,
          answeredCount: 2,
        ),
      );
      await pumpCard(tester, repository);

      expect(find.text('想你了'), findsWidgets);
      expect(find.text('我也是'), findsOneWidget);
      expect(find.text('答案已互相打开'), findsOneWidget);
    });

    testWidgets('answering opens the sheet and submits to the repository', (
      tester,
    ) async {
      final repository = _FakeLightRepository();
      await pumpCard(tester, repository);

      await tester.tap(find.byKey(const ValueKey('question-answer-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('question-answer-field')),
        '想和你一起看晚霞',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('question-submit-button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repository.answerCalls, 1);
      expect(repository.lastAnswer, '想和你一起看晚霞');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('a mood chip saves the chosen mood', (tester) async {
      final repository = _FakeLightRepository();
      await pumpCard(tester, repository);

      await tester.tap(find.byKey(const ValueKey('mood-chip-happy')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repository.moodCalls, 1);
      expect(repository.lastMoodKey, 'happy');
      expect(repository.lastMoodVisibility, CoupleMoodVisibility.shared);
      expect(find.text('心情已记下'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });
}

