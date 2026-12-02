import 'package:between_us/app/app_controller.dart';
import 'package:between_us/data/models/note_record.dart';
import 'package:between_us/data/models/plan_record.dart';
import 'package:between_us/features/timeline/plans_notes_repository.dart';
import 'package:between_us/features/timeline/timeline_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// P0 data-reliability guard: creating a plan must be idempotent.
///
/// A create that times out can still have been stored by the server. The fix
/// mints one client id per editor session, reuses it for every retry, and
/// treats a duplicate primary key as success. These tests pin both halves.
void main() {
  group('isDuplicateKeyError', () {
    test('accepts a unique-violation from PostgREST', () {
      expect(
        isDuplicateKeyError(
          const PostgrestException(message: 'duplicate key', code: '23505'),
        ),
        isTrue,
      );
    });

    test('rejects every other error', () {
      expect(
        isDuplicateKeyError(
          const PostgrestException(message: 'permission denied', code: '42501'),
        ),
        isFalse,
      );
      expect(
        isDuplicateKeyError(const PostgrestException(message: 'timeout')),
        isFalse,
      );
      expect(isDuplicateKeyError(Exception('socket closed')), isFalse);
    });
  });

  testWidgets('a failed create retries with the same client id', (
    tester,
  ) async {
    final repository = _Repository(failFirstCreate: true);

    await _pumpTimeline(tester, repository: repository);

    await tester.tap(find.text('加一个计划'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '周末旅行');

    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();

    // The editor stays open and says the write failed: no fake success.
    expect(repository.createPlanIds, hasLength(1));
    expect(find.text('创建失败，请重试'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();

    expect(repository.createPlanIds, hasLength(2));
    expect(
      repository.createPlanIds[1],
      repository.createPlanIds[0],
      reason: 'a retry must replay the first attempt, not invent a second id',
    );
    // The dialog closes only once the write actually landed.
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('editing an existing plan sends no client id', (tester) async {
    final plan = _plan(id: 'plan-1', title: '旧计划', spaceId: 'space-a');
    final repository = _Repository(plans: [plan]);

    await _pumpTimeline(tester, repository: repository);

    await tester.tap(find.byKey(const ValueKey('plan-actions-plan-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '新计划');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(repository.updatePlanCalls, 1);
    expect(
      repository.createPlanIds,
      isEmpty,
      reason: 'editing routes through updatePlan, never a second create',
    );
  });
}

Future<void> _pumpTimeline(
  WidgetTester tester, {
  required _Repository repository,
}) async {
  const size = Size(400, 800);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final controller = AppController();
  controller.debugSetAuthState(
    status: AppAuthStatus.authenticated,
    supabaseReady: true,
    selfProfileId: 'me',
    displayName: '测试用户',
    currentSpaceId: 'space-a',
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
            // Keep the suite-wide reduced-motion flag so the ambient drift
            // does not restart and hang pumpAndSettle.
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
}

PlanRecord _plan({
  required String id,
  required String title,
  required String spaceId,
}) {
  final now = DateTime.utc(2026, 1, 1);
  return PlanRecord(
    id: id,
    coupleSpaceId: spaceId,
    createdBy: 'me',
    title: title,
    status: 'idea',
    createdAt: now,
    updatedAt: now,
  );
}

class _Repository extends PlansNotesRepositoryBase {
  _Repository({List<PlanRecord>? plans, this.failFirstCreate = false})
    : plans = [...?plans];

  final List<PlanRecord> plans;
  final bool failFirstCreate;

  final List<String> createPlanIds = [];
  int updatePlanCalls = 0;

  @override
  Future<PlansNotesPage<PlanRecord>> fetchPlans(
    String spaceId, {
    required int limit,
    required int offset,
  }) async {
    final visible = plans
        .where((plan) => plan.coupleSpaceId == spaceId)
        .toList();
    final items = visible.skip(offset).take(limit).toList();
    return PlansNotesPage(
      items: items,
      hasMore: offset + items.length < visible.length,
    );
  }

  @override
  Future<PlansNotesPage<NoteRecord>> fetchNotes(
    String spaceId, {
    required int limit,
    required int offset,
  }) async => const PlansNotesPage(items: [], hasMore: false);

  @override
  Stream<List<PlanRecord>> watchPlans(String spaceId) => const Stream.empty();

  @override
  Stream<List<NoteRecord>> watchNotes(String spaceId) => const Stream.empty();

  @override
  Future<void> createPlan({
    required String id,
    required String spaceId,
    required String createdBy,
    required String title,
    String? body,
  }) async {
    createPlanIds.add(id);
    if (failFirstCreate && createPlanIds.length == 1) {
      throw Exception('network unreachable');
    }
    if (plans.any((plan) => plan.id == id)) return; // duplicate replay
    plans.insert(
      0,
      PlanRecord(
        id: id,
        coupleSpaceId: spaceId,
        createdBy: createdBy,
        title: title,
        body: body,
        status: 'idea',
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
    );
  }

  @override
  Future<void> updatePlan({
    required String planId,
    required String title,
    String? body,
    DateTime? expectedUpdatedAt,
  }) async {
    updatePlanCalls++;
  }

  @override
  Future<void> updatePlanStatus({
    required String planId,
    required String status,
    DateTime? expectedUpdatedAt,
  }) async {}

  @override
  Future<void> archivePlan(String planId, {DateTime? expectedUpdatedAt}) async {
    plans.removeWhere((plan) => plan.id == planId);
  }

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

  @override
  Future<void> archiveNote(String noteId, {DateTime? expectedUpdatedAt}) async {}
}
