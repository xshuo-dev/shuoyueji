import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/data/models/light_interactions.dart';
import 'package:between_us/features/home/daily_qa_detail_screen.dart';
import 'package:between_us/features/home/light_interactions_repository.dart';

/// Serves one locked past day with the partner's answer already present, then
/// flips to the unlocked payload after the late answer is submitted.
class _LateAnswerRepository implements LightInteractionsRepository {
  DateTime? submittedDate;
  String? submittedAnswer;

  DailyQuestion _question = DailyQuestion(
    questionDate: DateTime(2026, 11, 9),
    questionId: '',
    prompt: '哪一件小事让你觉得被爱？',
    myAnswer: null,
    partnerAnswer: null,
    unlocked: false,
    answeredCount: 1,
    serverToday: DateTime(2026, 11, 11),
    isToday: false,
    canAnswer: true,
  );

  @override
  Future<DailyQuestion> fetchDailyQuestion(
    String coupleSpaceId, {
    DateTime? onDate,
  }) async => _question;

  @override
  Future<DailyAnswerResult> submitAnswer({
    required String coupleSpaceId,
    required DateTime questionDate,
    required String answer,
  }) async {
    submittedDate = questionDate;
    submittedAnswer = answer;
    _question = DailyQuestion(
      questionDate: questionDate,
      questionId: '',
      prompt: '哪一件小事让你觉得被爱？',
      myAnswer: answer,
      partnerAnswer: '你在我难过的时候没有走开。',
      unlocked: true,
      answeredCount: 2,
      serverToday: DateTime(2026, 11, 11),
      isToday: false,
      canAnswer: false,
    );
    return DailyAnswerResult(
      questionDate: questionDate,
      answeredCount: 2,
      unlocked: true,
      serverToday: DateTime(2026, 11, 11),
    );
  }

  @override
  Future<TodayTogether> fetchTodayTogether(String coupleSpaceId) async =>
      throw UnimplementedError();

  @override
  Future<CoupleMiss> sendMiss({
    required String coupleSpaceId,
    required String clientRequestId,
    String? note,
  }) async => throw UnimplementedError();

  @override
  Future<int> markMissesSeen(String coupleSpaceId) async =>
      throw UnimplementedError();

  @override
  Future<CoupleMood> setMood({
    required String coupleSpaceId,
    required DateTime moodDate,
    required CoupleMoodKey moodKey,
    CoupleMoodVisibility visibility = CoupleMoodVisibility.shared,
    String? note,
  }) async => throw UnimplementedError();

  @override
  Future<bool> withdrawMood({
    required String coupleSpaceId,
    required DateTime moodDate,
  }) async => throw UnimplementedError();

  @override
  Future<List<DailyQuestion>> fetchHistory(
    String coupleSpaceId, {
    int limit = 20,
  }) async => throw UnimplementedError();

  @override
  Future<DailyQaHistoryPage> fetchHistoryPage(
    String coupleSpaceId, {
    DateTime? beforeDate,
    int limit = 20,
    bool pendingOnly = false,
  }) async => throw UnimplementedError();

  @override
  Future<DailyQaDay> fetchDay(String coupleSpaceId, DateTime date) async =>
      throw UnimplementedError();

  @override
  Future<DailyQaMonth> fetchMonth(
    String coupleSpaceId, {
    DateTime? monthStart,
  }) async => throw UnimplementedError();
}

void main() {
  testWidgets('a locked past day offers a late answer and then unlocks both', (
    tester,
  ) async {
    final repository = _LateAnswerRepository();
    final appController = AppController();
    addTearDown(appController.dispose);

    await tester.pumpWidget(
      AppScope(
        controller: appController,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('zh', 'CN'),
          home: DailyQaDetailScreen(
            spaceId: 'space-1',
            questionDate: DateTime(2026, 11, 9),
            selfProfileId: 'alice',
            selfName: '小满',
            partnerName: '阿澈',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('daily-qa-late-answer-field')),
      findsOneWidget,
    );
    expect(find.text('TA 已经写了，补上你的答案，就能看到彼此的答案'), findsOneWidget);
    expect(find.textContaining('你在我难过的时候没有走开'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('daily-qa-late-answer-field')),
      '你记得我不吃香菜。',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('daily-qa-late-answer-submit')));
    await tester.pumpAndSettle();

    expect(repository.submittedDate, DateTime(2026, 11, 9));
    expect(repository.submittedAnswer, '你记得我不吃香菜。');
    expect(find.textContaining('你在我难过的时候没有走开'), findsOneWidget);
    expect(find.textContaining('你记得我不吃香菜'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('daily-qa-late-answer-field')),
      findsNothing,
    );
  });

  testWidgets('a date without a stored question shows the empty state', (
    tester,
  ) async {
    final repository = _NoQuestionRepository();
    final appController = AppController();
    addTearDown(appController.dispose);

    await tester.pumpWidget(
      AppScope(
        controller: appController,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('zh', 'CN'),
          home: DailyQaDetailScreen(
            spaceId: 'space-1',
            questionDate: DateTime(2026, 11, 9),
            selfProfileId: 'alice',
            selfName: '小满',
            partnerName: '阿澈',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('这一天还没有恋爱问答'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('daily-qa-late-answer-field')),
      findsNothing,
    );
  });

  testWidgets('my unlocked answer can be edited from the detail page', (
    tester,
  ) async {
    final repository = _EditableRepository();
    final appController = AppController();
    addTearDown(appController.dispose);

    await tester.pumpWidget(
      AppScope(
        controller: appController,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('zh', 'CN'),
          home: DailyQaDetailScreen(
            spaceId: 'space-1',
            questionDate: DateTime(2026, 11, 9),
            selfProfileId: 'alice',
            selfName: '小满',
            partnerName: '阿澈',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('daily-qa-edit-answer')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('daily-qa-edit-answer')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('daily-qa-late-answer-field')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('daily-qa-late-answer-field')),
      '新答案',
    );
    await tester.tap(find.byKey(const ValueKey('daily-qa-late-answer-submit')));
    await tester.pumpAndSettle();

    expect(repository.submittedAnswer, '新答案');
    expect(find.textContaining('新答案'), findsWidgets);
  });
}

class _NoQuestionRepository extends _LateAnswerRepository {
  @override
  Future<DailyQuestion> fetchDailyQuestion(
    String coupleSpaceId, {
    DateTime? onDate,
  }) async => DailyQuestion(
    questionDate: DateTime(2026, 11, 9),
    questionId: '',
    prompt: '',
    hasQuestion: false,
    myAnswer: null,
    partnerAnswer: null,
    unlocked: false,
    answeredCount: 0,
    serverToday: DateTime(2026, 11, 11),
    isToday: false,
    canAnswer: false,
    canEdit: false,
    spaceReady: true,
  );
}

class _EditableRepository extends _LateAnswerRepository {
  String? latestAnswer;

  @override
  Future<DailyQuestion> fetchDailyQuestion(
    String coupleSpaceId, {
    DateTime? onDate,
  }) async => DailyQuestion(
    questionDate: DateTime(2026, 11, 9),
    questionId: '',
    prompt: '哪一件小事让你觉得被爱？',
    myAnswer: latestAnswer ?? '旧答案',
    partnerAnswer: '对方答案',
    unlocked: true,
    answeredCount: 2,
    serverToday: DateTime(2026, 11, 11),
    isToday: false,
    canAnswer: false,
    canEdit: true,
    spaceReady: true,
  );

  @override
  Future<DailyAnswerResult> submitAnswer({
    required String coupleSpaceId,
    required DateTime questionDate,
    required String answer,
  }) async {
    latestAnswer = answer;
    submittedDate = questionDate;
    submittedAnswer = answer;
    return DailyAnswerResult(
      questionDate: questionDate,
      answeredCount: 2,
      unlocked: true,
      serverToday: DateTime(2026, 11, 11),
      edited: true,
    );
  }
}

