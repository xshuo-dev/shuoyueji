import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/data/models/light_interactions.dart';
import 'package:between_us/features/home/daily_qa_detail_screen.dart';
import 'package:between_us/features/home/daily_qa_history_screen.dart';
import 'package:between_us/features/home/light_interactions_repository.dart';

/// Fake repository for the history screen: two history pages plus a month
/// payload whose active days are fixed so the grid assertions stay stable.
class _HistoryRepository implements LightInteractionsRepository {
  DateTime serverToday = DateTime(2026, 10, 28);

  int historyPageCalls = 0;
  int monthCalls = 0;
  int dayCalls = 0;
  DateTime? lastMonthStart;
  DateTime? lastBeforeDate;
  bool? lastPendingOnly;

  List<DailyQaHistoryPage> pages = <DailyQaHistoryPage>[];

  DailyQuestion get _lockedQuestion => DailyQuestion(
    questionDate: DateTime(2026, 10, 27),
    questionId: 'q-27',
    prompt: '昨天的问题',
    myAnswer: '我昨天说想你',
    partnerAnswer: null,
    unlocked: false,
    answeredCount: 1,
    serverToday: serverToday,
  );

  @override
  Future<DailyQaHistoryPage> fetchHistoryPage(
    String coupleSpaceId, {
    DateTime? beforeDate,
    int limit = 20,
    bool pendingOnly = false,
  }) async {
    lastBeforeDate = beforeDate;
    lastPendingOnly = pendingOnly;
    final index = historyPageCalls;
    historyPageCalls++;
    if (index < pages.length) {
      final page = pages[index];
      // The payload always reports the *current* server day, so a test can move
      // the trusted day forward and observe the screen realign itself.
      return DailyQaHistoryPage(
        items: page.items,
        hasMore: page.hasMore,
        nextCursor: page.nextCursor,
        pageSize: page.pageSize,
        serverToday: serverToday,
        pendingCount: page.pendingCount,
        spaceReady: page.spaceReady,
      );
    }
    return DailyQaHistoryPage(
      items: const <DailyQuestion>[],
      hasMore: false,
      serverToday: serverToday,
    );
  }

  @override
  Future<DailyQaMonth> fetchMonth(
    String coupleSpaceId, {
    DateTime? monthStart,
  }) async {
    monthCalls++;
    lastMonthStart = monthStart;
    final start = monthStart ?? DateTime(2026, 10, 1);
    return DailyQaMonth(
      monthStart: start,
      monthEnd: DateTime(start.year, start.month + 1, 0),
      days: <DailyQaMonthDay>[
        DailyQaMonthDay(
          date: DateTime(start.year, start.month, 3),
          answeredCount: 2,
          unlocked: true,
          myAnswered: true,
        ),
        DailyQaMonthDay(
          date: DateTime(start.year, start.month, 5),
          answeredCount: 1,
          unlocked: false,
          myAnswered: true,
        ),
      ],
      serverToday: serverToday,
      pendingCount: 3,
      spaceReady: true,
    );
  }

  @override
  Future<DailyQaDay> fetchDay(String coupleSpaceId, DateTime date) async {
    dayCalls++;
    return DailyQaDay(
      questionDate: date,
      question: _lockedQuestion,
      hasQuestion: true,
      isToday: false,
      canAnswer: false,
      commentCount: 0,
      hasComments: false,
      serverToday: serverToday,
    );
  }

  @override
  Future<TodayTogether> fetchTodayTogether(String coupleSpaceId) async =>
      TodayTogether(
        date: serverToday,
        unreadMisses: 0,
        missesSentLastDay: 0,
        serverToday: serverToday,
      );

  @override
  Future<CoupleMiss> sendMiss({
    required String coupleSpaceId,
    required String clientRequestId,
    String? note,
  }) async => throw UnsupportedError('sendMiss');

  @override
  Future<int> markMissesSeen(String coupleSpaceId) async => 0;

  @override
  Future<CoupleMood> setMood({
    required String coupleSpaceId,
    required DateTime moodDate,
    required CoupleMoodKey moodKey,
    CoupleMoodVisibility visibility = CoupleMoodVisibility.shared,
    String? note,
  }) async => throw UnsupportedError('setMood');

  @override
  Future<bool> withdrawMood({
    required String coupleSpaceId,
    required DateTime moodDate,
  }) async => false;

  @override
  Future<DailyQuestion> fetchDailyQuestion(
    String coupleSpaceId, {
    DateTime? onDate,
  }) async => _lockedQuestion;

  @override
  Future<DailyAnswerResult> submitAnswer({
    required String coupleSpaceId,
    required DateTime questionDate,
    required String answer,
  }) async => DailyAnswerResult(
    questionDate: questionDate,
    answeredCount: 1,
    unlocked: false,
    serverToday: serverToday,
  );

  @override
  Future<List<DailyQuestion>> fetchHistory(
    String coupleSpaceId, {
    int limit = 20,
  }) async => pages.isEmpty ? const <DailyQuestion>[] : pages.first.items;
}

DailyQuestion _row(
  DateTime date, {
  String? myAnswer,
  int comments = 0,
  bool partnerAnswered = false,
}) {
  return DailyQuestion(
    questionDate: date,
    questionId: 'q-${date.day}',
    prompt: '第 ${date.day} 天的问题',
    myAnswer: myAnswer,
    partnerAnswer: null,
    unlocked: false,
    answeredCount: myAnswer == null ? (partnerAnswered ? 1 : 0) : 1,
    serverToday: DateTime(2026, 10, 28),
    commentCount: comments,
    hasComments: comments > 0,
  );
}

void main() {
  Future<_HistoryRepository> pumpHistory(
    WidgetTester tester, {
    DateTime? serverToday,
    bool initialPendingOnly = false,
  }) async {
    final repository = _HistoryRepository();
    if (serverToday != null) repository.serverToday = serverToday;
    repository.pages = <DailyQaHistoryPage>[
      DailyQaHistoryPage(
        items: <DailyQuestion>[
          _row(DateTime(2026, 10, 27), myAnswer: '想你了', comments: 3),
          _row(DateTime(2026, 10, 26)),
        ],
        hasMore: true,
        nextCursor: DateTime(2026, 10, 26),
        serverToday: repository.serverToday,
        pendingCount: 3,
      ),
      DailyQaHistoryPage(
        items: <DailyQuestion>[
          _row(DateTime(2026, 10, 25), myAnswer: '也想你'),
          _row(DateTime(2026, 10, 24), partnerAnswered: true),
        ],
        hasMore: false,
        serverToday: repository.serverToday,
      ),
    ];
    final appController = AppController();
    addTearDown(appController.dispose);
    // The month card is tall, so give the list enough room to build the rows.
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      AppScope(
        controller: appController,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('zh', 'CN'),
          home: DailyQaHistoryScreen(
            spaceId: 'space-1',
            selfProfileId: 'alice',
            selfName: '小满',
            partnerName: '阿澈',
            repository: repository,
            initialPendingOnly: initialPendingOnly,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repository;
  }

  testWidgets('history list shows the first page and loads older days', (
    tester,
  ) async {
    final repository = await pumpHistory(tester);

    expect(find.textContaining('第 27 天的问题'), findsOneWidget);
    expect(find.textContaining('第 26 天的问题'), findsOneWidget);
    expect(find.textContaining('第 25 天的问题'), findsNothing);
    // Locked answers stay hidden in the list.
    expect(find.textContaining('我昨天说想你'), findsNothing);
    // Comment activity travels with the history row.
    expect(find.byIcon(Icons.chat_bubble_outline_rounded), findsOneWidget);

    await tester.tap(find.text('看更早的问答'));
    await tester.pumpAndSettle();

    expect(repository.historyPageCalls, 2);
    expect(repository.lastBeforeDate, DateTime(2026, 10, 26));
    expect(find.textContaining('第 25 天的问题'), findsOneWidget);
    // The partner already wrote on 10-24: the row must ask me to add my answer
    // instead of claiming the partner is still writing.
    expect(find.text('TA 已作答，点开补上你的答案'), findsOneWidget);
    expect(find.text('已经看到最早的一天了'), findsOneWidget);
  });

  testWidgets('month grid marks days and opens the day detail', (tester) async {
    final repository = await pumpHistory(tester);

    expect(repository.monthCalls, greaterThanOrEqualTo(1));
    expect(repository.lastMonthStart, DateTime(2026, 10, 1));
    expect(find.text('互相解锁'), findsOneWidget);
    expect(find.text('我已回答'), findsOneWidget);

    final grid = find.byType(GridView);
    expect(grid, findsOneWidget);

    await tester.tap(
      find.descendant(of: grid, matching: find.text('5')),
    );
    await tester.pumpAndSettle();

    expect(repository.dayCalls, 0, reason: 'day detail loads its own payload');
    expect(find.byType(DailyQaDetailScreen), findsOneWidget);
  });

  testWidgets('changing the month requests that month from the server', (
    tester,
  ) async {
    final repository = await pumpHistory(tester);
    final initialMonth = repository.lastMonthStart;
    final initialCalls = repository.monthCalls;

    await tester.tap(find.byIcon(Icons.chevron_left_rounded).first);
    await tester.pumpAndSettle();

    expect(repository.monthCalls, initialCalls + 1);
    expect(repository.lastMonthStart, isNotNull);
    expect(repository.lastMonthStart, isNot(initialMonth));
    expect(find.text('回到今天'), findsOneWidget);

    await tester.tap(find.text('回到今天'));
    await tester.pumpAndSettle();

    expect(repository.monthCalls, initialCalls + 2);
    expect(repository.lastMonthStart, initialMonth);
    expect(find.text('回到今天'), findsNothing);
  });

  testWidgets('first paint follows the server month, not the device clock', (
    tester,
  ) async {
    // The device clock is irrelevant: the calendar opens on the month the
    // server says it is, so every device shows the same month.
    final repository = await pumpHistory(
      tester,
      serverToday: DateTime(2026, 11, 15),
    );

    expect(repository.lastMonthStart, DateTime(2026, 11, 1));
    expect(find.text('2026.11'), findsOneWidget);
    expect(find.text('回到今天'), findsNothing);
  });

  testWidgets('forward navigation stops at the server month', (tester) async {
    await pumpHistory(tester, serverToday: DateTime(2026, 11, 15));

    await tester.tap(find.byIcon(Icons.chevron_left_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('2026.10'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('2026.11'), findsOneWidget);

    final forwardButton = tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.chevron_right_rounded).first,
        matching: find.byType(IconButton),
      ),
    );
    expect(forwardButton.onPressed, isNull);
  });

  testWidgets(
    'returning to the foreground realigns the month after the server day moved',
    (tester) async {
      final previousWindow = DailyQaHistoryScreen.resumeFreshnessWindow;
      DailyQaHistoryScreen.resumeFreshnessWindow = Duration.zero;
      addTearDown(
        () => DailyQaHistoryScreen.resumeFreshnessWindow = previousWindow,
      );

      final repository = await pumpHistory(tester);
      expect(find.text('2026.10'), findsOneWidget);

      // Cross a month boundary while the app sits in the background.
      repository.serverToday = DateTime(2026, 11, 2);
      final historyCallsBefore = repository.historyPageCalls;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(repository.historyPageCalls, greaterThan(historyCallsBefore));
      expect(find.text('2026.11'), findsOneWidget);
    },
  );

  testWidgets('the pending filter starts selected and requests pending rows', (
    tester,
  ) async {
    final repository = await pumpHistory(tester, initialPendingOnly: true);

    expect(repository.lastPendingOnly, isTrue);
    expect(
      find.byKey(const ValueKey('daily-qa-pending-filter')),
      findsOneWidget,
    );
    expect(find.text('待补答 · 3'), findsOneWidget);
  });
}

