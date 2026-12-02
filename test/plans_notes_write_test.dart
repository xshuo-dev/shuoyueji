import 'package:between_us/app/app_controller.dart';
import 'package:between_us/data/models/note_record.dart';
import 'package:between_us/data/models/plan_record.dart';
import 'package:between_us/features/timeline/plans_notes_repository.dart';
import 'package:between_us/features/timeline/timeline_screen.dart';
import 'package:between_us/shared/design/shuo_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

const emptyTitleCopy = '先给计划起个标题';
const rejectedCopy = '这条记录已被更新，请刷新后重试';

void main() {
  group('write contract', () {
    test('an update that matches no row is a rejection, not a success', () {
      expect(
        () => ensureRowWritten(const [], table: 'plans', id: 'plan-1'),
        throwsA(isA<PlansNotesWriteRejectedException>()),
      );
    });

    test('an update that returns a row is a success', () {
      ensureRowWritten(
        const [
          {'id': 'plan-1'},
        ],
        table: 'plans',
        id: 'plan-1',
      );
    });

    // The SELECT policy shows tombstones to both partners so Realtime can
    // deliver a deletion; the client is the only thing left that keeps the
    // removed entry out of the timeline.
    test('a stamped plan row is dropped when parsing a realtime page', () {
      final ids = parsePlans([
        _rawPlan(id: 'live'),
        _rawPlan(id: 'gone', deletedAt: '2026-01-02T00:00:00.000Z'),
      ]).map((plan) => plan.id).toList();
      expect(ids, ['live']);
    });

    test('a stamped note row is dropped when parsing a realtime page', () {
      final ids = parseNotes([
        _rawNote(id: 'live'),
        _rawNote(id: 'gone', deletedAt: '2026-01-02T00:00:00.000Z'),
      ]).map((note) => note.id).toList();
      expect(ids, ['live']);
    });
  });

  group('plan editor feedback', () {
    testWidgets('a blank title asks for a title, not a generic failure', (
      tester,
    ) async {
      final repository = _Repository();
      await _pumpTimeline(tester, repository: repository);

      await tester.tap(find.text('加一个计划'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ShuoButton, '创建'));
      await tester.pumpAndSettle();

      expect(_snackTexts(tester), contains(emptyTitleCopy));
      expect(repository.createPlanCalls, 0);
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('a rejected edit says so and keeps the dialog open', (
      tester,
    ) async {
      final repository = _Repository(
        plans: [_plan(id: 'plan-1', title: '周末旅行')],
      )..rejectWrites = true;
      await _pumpTimeline(tester, repository: repository);

      await _openActions(tester, 'plan-actions-plan-1');
      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '周末去爬山');
      await tester.tap(find.widgetWithText(ShuoButton, '保存'));
      await tester.pumpAndSettle();

      expect(_snackTexts(tester), contains(rejectedCopy));
      expect(find.text('编辑计划'), findsOneWidget);
    });

    testWidgets('a rejected status toggle never pretends to have worked', (
      tester,
    ) async {
      final repository = _Repository(
        plans: [_plan(id: 'plan-1', title: '周末旅行')],
      )..rejectWrites = true;
      await _pumpTimeline(tester, repository: repository);

      await _openActions(tester, 'plan-actions-plan-1');
      await tester.tap(find.text('标记完成'));
      await tester.pumpAndSettle();

      expect(_snackTexts(tester), contains(rejectedCopy));
      expect(find.text('想法中'), findsOneWidget);
    });
  });

  group('removing entries', () {
    testWidgets('the creator can delete a plan after confirming', (
      tester,
    ) async {
      final repository = _Repository(
        plans: [_plan(id: 'plan-1', title: '周末旅行')],
      );
      await _pumpTimeline(tester, repository: repository);

      await _openActions(tester, 'plan-actions-plan-1');
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();

      expect(find.text('删除这条计划？'), findsOneWidget);
      expect(repository.archivePlanCalls, isEmpty);

      await tester.tap(find.byKey(const ValueKey('destructive-confirm')));
      await tester.pumpAndSettle();

      expect(repository.archivePlanCalls, ['plan-1']);
      expect(find.text('周末旅行'), findsNothing);
      expect(_snackTexts(tester), isEmpty);
    });

    testWidgets('cancelling keeps the plan', (tester) async {
      final repository = _Repository(
        plans: [_plan(id: 'plan-1', title: '周末旅行')],
      );
      await _pumpTimeline(tester, repository: repository);

      await _openActions(tester, 'plan-actions-plan-1');
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('destructive-cancel')));
      await tester.pumpAndSettle();

      expect(repository.archivePlanCalls, isEmpty);
      expect(find.text('周末旅行'), findsOneWidget);
    });

    testWidgets('a rejected delete is reported instead of hidden', (
      tester,
    ) async {
      final repository = _Repository(
        plans: [_plan(id: 'plan-1', title: '周末旅行')],
      )..rejectWrites = true;
      await _pumpTimeline(tester, repository: repository);

      await _openActions(tester, 'plan-actions-plan-1');
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('destructive-confirm')));
      await tester.pumpAndSettle();

      expect(_snackTexts(tester), contains(rejectedCopy));
      expect(find.text('周末旅行'), findsOneWidget);
    });

    testWidgets('the author can delete her own note but not the partner\'s', (
      tester,
    ) async {
      final repository = _Repository(
        notes: [
          _note(id: 'note-me', author: 'me', body: '今天的晚霞很软'),
          _note(id: 'note-her', author: 'partner', body: '记得带伞'),
        ],
      );
      await _pumpTimeline(
        tester,
        repository: repository,
        mode: PlansNotesMode.note,
      );

      await _openActions(tester, 'note-actions-note-me');
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('destructive-confirm')));
      await tester.pumpAndSettle();

      expect(repository.archiveNoteCalls, ['note-me']);
      expect(find.text('今天的晚霞很软'), findsNothing);
      expect(find.byKey(const ValueKey('note-actions-note-her')), findsNothing);
      expect(_snackTexts(tester), isEmpty);
    });

    testWidgets('a plan created by the partner exposes no actions at all', (
      tester,
    ) async {
      final repository = _Repository(
        plans: [_plan(id: 'plan-her', title: '她的计划', createdBy: 'partner')],
      );
      await _pumpTimeline(tester, repository: repository);

      expect(find.byKey(const ValueKey('plan-actions-plan-her')), findsNothing);
      expect(find.text('她的计划'), findsOneWidget);
    });
  });

  group('plan action menu resilience', () {
    testWidgets('the menu stays tappable and readable at 1.3x text scale', (
      tester,
    ) async {
      final repository = _Repository(
        plans: [_plan(id: 'plan-1', title: '周末旅行')],
      );
      await _pumpTimeline(tester, repository: repository, textScale: 1.3);

      expect(tester.takeException(), isNull);
      final button = find.byKey(const ValueKey('plan-actions-plan-1'));
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));

      await _openActions(tester, 'plan-actions-plan-1');
      expect(find.text('标记完成'), findsOneWidget);
      expect(find.text('编辑'), findsOneWidget);
      expect(find.text('删除'), findsOneWidget);
    });

    testWidgets('dismissing the action sheet writes nothing', (tester) async {
      final repository = _Repository(
        plans: [_plan(id: 'plan-1', title: '周末旅行')],
      );
      await _pumpTimeline(tester, repository: repository);

      await _openActions(tester, 'plan-actions-plan-1');
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(repository.archivePlanCalls, isEmpty);
      expect(repository.createPlanCalls, 0);
      expect(find.text('周末旅行'), findsOneWidget);
    });
  });
}

Future<void> _openActions(WidgetTester tester, String key) async {
  final button = find.byKey(ValueKey(key));
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

List<String> _snackTexts(WidgetTester tester) {
  return tester
      .widgetList<SnackBar>(find.byType(SnackBar))
      .map((bar) => (bar.content as Text).data ?? '')
      .toList();
}

class _Repository extends PlansNotesRepositoryBase {
  _Repository({List<PlanRecord>? plans, List<NoteRecord>? notes})
    : plans = [...?plans],
      notes = [...?notes];

  final List<PlanRecord> plans;
  final List<NoteRecord> notes;
  bool rejectWrites = false;
  int createPlanCalls = 0;
  final List<String> archivePlanCalls = [];
  final List<String> archiveNoteCalls = [];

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
  }) async {
    final items = notes.skip(offset).take(limit).toList();
    return PlansNotesPage(
      items: items,
      hasMore: offset + items.length < notes.length,
    );
  }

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
    createPlanCalls++;
    final now = DateTime.utc(2026, 1, 1);
    plans.insert(
      0,
      PlanRecord(
        id: 'plan-$createPlanCalls',
        coupleSpaceId: spaceId,
        createdBy: createdBy,
        title: title,
        body: body,
        status: 'idea',
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  void _reject() {
    if (rejectWrites) {
      throw const PlansNotesWriteRejectedException('plans', 'plan-1');
    }
  }

  @override
  Future<void> updatePlan({
    required String planId,
    required String title,
    String? body,
    DateTime? expectedUpdatedAt,
  }) async {
    _reject();
    final index = plans.indexWhere((plan) => plan.id == planId);
    if (index >= 0) {
      plans[index] = PlanRecord(
        id: planId,
        coupleSpaceId: plans[index].coupleSpaceId,
        createdBy: plans[index].createdBy,
        title: title,
        body: body,
        status: plans[index].status,
        createdAt: plans[index].createdAt,
        updatedAt: plans[index].updatedAt,
      );
    }
  }

  @override
  Future<void> updatePlanStatus({
    required String planId,
    required String status,
    DateTime? expectedUpdatedAt,
  }) async {
    _reject();
  }

  @override
  Future<void> archivePlan(String planId, {DateTime? expectedUpdatedAt}) async {
    _reject();
    archivePlanCalls.add(planId);
    plans.removeWhere((plan) => plan.id == planId);
  }

  @override
  Future<void> archiveNote(String noteId, {DateTime? expectedUpdatedAt}) async {
    _reject();
    archiveNoteCalls.add(noteId);
    notes.removeWhere((note) => note.id == noteId);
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
  }) async {
    _reject();
  }
}

Future<void> _pumpTimeline(
  WidgetTester tester, {
  required _Repository repository,
  PlansNotesMode mode = PlansNotesMode.plan,
  double textScale = 1.0,
}) async {
  await tester.binding.setSurfaceSize(const Size(400, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final controller = AppController();
  controller.debugSetAuthState(
    status: AppAuthStatus.authenticated,
    supabaseReady: true,
    selfProfileId: 'me',
    displayName: 'XiaoC',
    partnerDisplayName: 'XiaoD',
    currentSpaceId: 'space-a',
    memberCount: 2,
  );

  await tester.pumpWidget(
    AppScope(
      controller: controller,
      child: MaterialApp(
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: Scaffold(
              body: SafeArea(
                child: PlansNotesScreen(mode: mode, repository: repository),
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
  String createdBy = 'me',
  String spaceId = 'space-a',
}) {
  final now = DateTime.utc(2026, 1, 1);
  return PlanRecord(
    id: id,
    coupleSpaceId: spaceId,
    createdBy: createdBy,
    title: title,
    status: 'idea',
    createdAt: now,
    updatedAt: now,
  );
}

Map<String, dynamic> _rawPlan({required String id, String? deletedAt}) => {
  'id': id,
  'couple_space_id': 'space-a',
  'created_by': 'me',
  'title': deletedAt == null ? '周末旅行' : '[redacted]',
  'status': 'idea',
  'created_at': '2026-01-01T00:00:00.000Z',
  'updated_at': '2026-01-01T00:00:00.000Z',
  'deleted_at': deletedAt,
};

Map<String, dynamic> _rawNote({required String id, String? deletedAt}) => {
  'id': id,
  'couple_space_id': 'space-a',
  'author_profile_id': 'me',
  'body': deletedAt == null ? '今天的晚霞很软' : '[redacted]',
  'authored_at': '2026-01-01T00:00:00.000Z',
  'author_local_date': '2026-01-01',
  'created_at': '2026-01-01T00:00:00.000Z',
  'updated_at': '2026-01-01T00:00:00.000Z',
  'deleted_at': deletedAt,
};

NoteRecord _note({
  required String id,
  required String author,
  required String body,
}) {
  final now = DateTime.utc(2026, 1, 1);
  return NoteRecord(
    id: id,
    coupleSpaceId: 'space-a',
    authorProfileId: author,
    body: body,
    authoredAt: now,
    authorLocalDate: '2026-01-01',
    createdAt: now,
    updatedAt: now,
  );
}
