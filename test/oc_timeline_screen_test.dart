import 'dart:async';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/data/models/note_record.dart';
import 'package:between_us/data/models/plan_record.dart';
import 'package:between_us/features/timeline/plans_notes_repository.dart';
import 'package:between_us/features/timeline/timeline_screen.dart';
import 'package:between_us/shared/design/shuo_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('plans load failure shows a retryable error', (tester) async {
    final repository = _FakePlansNotesRepository(failFirstPlanFetch: true);

    await _pumpTimeline(tester, repository: repository);

    expect(find.text('请检查网络连接'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('journal-state-primary-action')),
    );
    await tester.pumpAndSettle();

    expect(find.text('还没有计划'), findsOneWidget);
    expect(repository.planFetchCalls, greaterThanOrEqualTo(2));
  });

  testWidgets('plans render one page and reveal the next on demand', (
    tester,
  ) async {
    final plans = List.generate(
      25,
      (index) => _plan(
        id: 'plan-${index + 1}',
        title: '计划 ${index + 1}',
        spaceId: 'space-a',
        minute: index,
      ),
    );
    final repository = _FakePlansNotesRepository(
      plansBySpace: {'space-a': plans},
    );

    await _pumpTimeline(tester, repository: repository);

    expect(find.text('计划 20'), findsOneWidget);
    expect(find.text('计划 21'), findsNothing);
    expect(repository.planFetchCalls, 1);

    await tester.ensureVisible(find.text('加载更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('加载更多'));
    await tester.pumpAndSettle();

    expect(find.text('计划 21'), findsOneWidget);
    expect(find.text('计划 25'), findsOneWidget);
    expect(repository.planFetchCalls, 2);
  });

  testWidgets('switching spaces reloads data and subscriptions', (
    tester,
  ) async {
    final repository = _FakePlansNotesRepository(
      plansBySpace: {
        'space-a': [_plan(id: 'a', title: '空间 A 计划', spaceId: 'space-a')],
        'space-b': [_plan(id: 'b', title: '空间 B 计划', spaceId: 'space-b')],
      },
    );
    final controller = await _pumpTimeline(
      tester,
      repository: repository,
      spaceId: 'space-a',
    );

    expect(find.text('空间 A 计划'), findsOneWidget);

    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      selfProfileId: 'me',
      displayName: '测试用户',
      currentSpaceId: 'space-b',
      memberCount: 2,
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('空间 B 计划'), findsOneWidget);
    expect(find.text('空间 A 计划'), findsNothing);
    expect(repository.watchedPlanSpaces, ['space-a', 'space-b']);
  });

  testWidgets('mode and entry actions meet the 48dp touch target', (
    tester,
  ) async {
    final repository = _FakePlansNotesRepository(
      plansBySpace: {
        'space-a': [_plan(id: 'plan-1', title: '计划', spaceId: 'space-a')],
      },
    );

    await _pumpTimeline(tester, repository: repository);

    expect(
      tester
          .getSize(find.byKey(const ValueKey('plans-notes-mode-plan')))
          .height,
      greaterThanOrEqualTo(48),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('plan-actions-plan-1'))).height,
      greaterThanOrEqualTo(48),
    );
  });

  testWidgets('plan creation ignores a second tap while saving', (
    tester,
  ) async {
    final gate = Completer<void>();
    final repository = _FakePlansNotesRepository(createPlanGate: gate);

    await _pumpTimeline(tester, repository: repository);

    await tester.tap(find.text('加一个计划'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '周末旅行');

    await tester.tap(find.text('创建'));
    await tester.pump();
    expect(repository.createPlanCalls, 1);

    await tester.tap(find.byType(ShuoButton).last, warnIfMissed: false);
    await tester.pump();
    expect(repository.createPlanCalls, 1);

    gate.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('returning to the foreground reloads plans and notes', (
    tester,
  ) async {
    final repository = _FakePlansNotesRepository(
      plansBySpace: {
        'space-a': [_plan(id: 'plan-1', title: '计划 1', spaceId: 'space-a')],
      },
    );

    await _pumpTimeline(tester, repository: repository);
    final initialPlanFetches = repository.planFetchCalls;
    final initialNoteFetches = repository.noteFetchCalls;

    // Realtime delivers a partner's delete while the socket is up, but Android
    // freezes the process on background and drops it, and nothing replays what
    // was missed. Resuming has to re-fetch or the tab opens onto a stale list.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(repository.planFetchCalls, greaterThan(initialPlanFetches));
    expect(repository.noteFetchCalls, greaterThan(initialNoteFetches));
  });

  testWidgets('timeline fits a 360dp screen at 1.3x text', (tester) async {
    final repository = _FakePlansNotesRepository(
      plansBySpace: {
        'space-a': [
          _plan(id: 'long', title: '一起去看很远的山和海，再慢慢走回来', spaceId: 'space-a'),
        ],
      },
    );

    await _pumpTimeline(
      tester,
      repository: repository,
      size: const Size(360, 800),
      textScale: 1.3,
    );

    expect(tester.takeException(), isNull);
  });
}

class _FakePlansNotesRepository extends PlansNotesRepositoryBase {
  _FakePlansNotesRepository({
    Map<String, List<PlanRecord>>? plansBySpace,
    Map<String, List<NoteRecord>>? notesBySpace,
    this.failFirstPlanFetch = false,
    this.createPlanGate,
  }) : plansBySpace = plansBySpace ?? {},
       notesBySpace = notesBySpace ?? {};

  final Map<String, List<PlanRecord>> plansBySpace;
  final Map<String, List<NoteRecord>> notesBySpace;
  final bool failFirstPlanFetch;
  final Completer<void>? createPlanGate;
  final List<String> watchedPlanSpaces = [];
  final List<String> watchedNoteSpaces = [];
  int planFetchCalls = 0;
  int noteFetchCalls = 0;
  int createPlanCalls = 0;

  @override
  Future<PlansNotesPage<PlanRecord>> fetchPlans(
    String spaceId, {
    required int limit,
    required int offset,
  }) async {
    planFetchCalls++;
    if (failFirstPlanFetch && planFetchCalls == 1) {
      throw StateError('network unavailable');
    }
    final records = plansBySpace[spaceId] ?? const [];
    final items = records.skip(offset).take(limit).toList();
    return PlansNotesPage(
      items: items,
      hasMore: offset + items.length < records.length,
    );
  }

  @override
  Future<PlansNotesPage<NoteRecord>> fetchNotes(
    String spaceId, {
    required int limit,
    required int offset,
  }) async {
    noteFetchCalls++;
    final records = notesBySpace[spaceId] ?? const [];
    final items = records.skip(offset).take(limit).toList();
    return PlansNotesPage(
      items: items,
      hasMore: offset + items.length < records.length,
    );
  }

  @override
  Stream<List<PlanRecord>> watchPlans(String spaceId) {
    watchedPlanSpaces.add(spaceId);
    return const Stream.empty();
  }

  @override
  Stream<List<NoteRecord>> watchNotes(String spaceId) {
    watchedNoteSpaces.add(spaceId);
    return const Stream.empty();
  }

  @override
  Future<void> createPlan({
    required String id,
    required String spaceId,
    required String createdBy,
    required String title,
    String? body,
  }) async {
    createPlanCalls++;
    await createPlanGate?.future;
  }

  @override
  Future<void> updatePlan({
    required String planId,
    required String title,
    String? body,
    DateTime? expectedUpdatedAt,
  }) async {}

  @override
  Future<void> updatePlanStatus({
    required String planId,
    required String status,
    DateTime? expectedUpdatedAt,
  }) async {}

  @override
  Future<void> archivePlan(String planId, {DateTime? expectedUpdatedAt}) async {}

  @override
  Future<void> archiveNote(String noteId, {DateTime? expectedUpdatedAt}) async {}

  @override
  Future<void> createNote({
    required String id,
    required String spaceId,
    required String authorId,
    required String body,
    required List<String> imagePaths,
    required DateTime authoredAt,
  }) async {}

  @override
  Future<void> updateNoteBody({
    required String noteId,
    required String body,
    DateTime? expectedUpdatedAt,
  }) async {}
}

Future<AppController> _pumpTimeline(
  WidgetTester tester, {
  required _FakePlansNotesRepository repository,
  String spaceId = 'space-a',
  Size size = const Size(400, 800),
  double textScale = 1,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final controller = AppController();
  controller.debugSetAuthState(
    status: AppAuthStatus.authenticated,
    supabaseReady: true,
    selfProfileId: 'me',
    displayName: '测试用户',
    currentSpaceId: spaceId,
    memberCount: 2,
  );

  await tester.pumpWidget(
    AppScope(
      controller: controller,
      child: MaterialApp(
        locale: controller.locale,
        supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
            // Keep the suite-wide reduced-motion flag: an overriding MediaQuery
            // would otherwise restart the ambient drift and hang pumpAndSettle.
            disableAnimations: tester
                .platformDispatcher
                .accessibilityFeatures
                .disableAnimations,
          ),
          child: Scaffold(
            body: SafeArea(
              child: PlansNotesScreen(
                mode: PlansNotesMode.overview,
                repository: repository,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

PlanRecord _plan({
  required String id,
  required String title,
  required String spaceId,
  int minute = 0,
}) {
  final createdAt = DateTime.utc(2026, 1, 1).add(Duration(minutes: minute));
  return PlanRecord(
    id: id,
    coupleSpaceId: spaceId,
    createdBy: 'me',
    title: title,
    status: 'idea',
    createdAt: createdAt,
    updatedAt: createdAt,
  );
}
