import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/data/models/note_record.dart';
import 'package:between_us/data/models/plan_record.dart';
import 'package:between_us/features/home/home_screen.dart';
import 'package:between_us/features/timeline/plans_notes_repository.dart';
import 'package:between_us/features/timeline/timeline_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the home avatars show different letters for XiaoC and XiaoD', (
    tester,
  ) async {
    await _pumpHome(tester);

    expect(find.text('C'), findsWidgets);
    expect(find.text('D'), findsWidgets);
    expect(find.text('X'), findsNothing);
  });

  testWidgets('a note from the partner is monogrammed D, not X', (
    tester,
  ) async {
    final repository = _NotesRepository(
      notes: [_note(id: 'note-her', author: 'partner', body: '记得带伞')],
    );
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
          home: Scaffold(
            body: SafeArea(
              child: PlansNotesScreen(
                mode: PlansNotesMode.note,
                repository: repository,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('D'), findsOneWidget);
    expect(find.text('X'), findsNothing);
  });
}

Future<void> _pumpHome(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(400, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final controller = AppController();
  controller.debugSetAuthState(
    status: AppAuthStatus.authenticated,
    supabaseReady: false,
    displayName: 'XiaoC',
    gender: AppController.genderMale,
    selfProfileId: 'self-profile-id',
    currentSpaceId: 'test-space-id',
    memberCount: 2,
    partnerDisplayName: 'XiaoD',
  );

  await tester.pumpWidget(
    AppScope(
      controller: controller,
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SafeArea(
            child: HomeScreen(
              onOpenCalendar: () {},
              onOpenPlansNotes: () {},
              onOpenUs: () {},
              onCreatePlan: () {},
              onWriteNote: () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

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

class _NotesRepository extends PlansNotesRepositoryBase {
  _NotesRepository({required this.notes});

  final List<NoteRecord> notes;

  @override
  Future<PlansNotesPage<NoteRecord>> fetchNotes(
    String spaceId, {
    required int limit,
    required int offset,
  }) async => PlansNotesPage(
    items: notes.skip(offset).take(limit).toList(),
    hasMore: false,
  );

  @override
  Future<PlansNotesPage<PlanRecord>> fetchPlans(
    String spaceId, {
    required int limit,
    required int offset,
  }) async => const PlansNotesPage<PlanRecord>(items: [], hasMore: false);

  @override
  Stream<List<NoteRecord>> watchNotes(String spaceId) => const Stream.empty();

  @override
  Stream<List<PlanRecord>> watchPlans(String spaceId) => const Stream.empty();

  @override
  Future<void> archiveNote(String noteId, {DateTime? expectedUpdatedAt}) async {}

  @override
  Future<void> archivePlan(String planId, {DateTime? expectedUpdatedAt}) async {}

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
  Future<void> createPlan({
    required String id,
    required String spaceId,
    required String createdBy,
    required String title,
    String? body,
  }) async {}

  @override
  Future<void> updateNoteBody({
    required String noteId,
    required String body,
    DateTime? expectedUpdatedAt,
  }) async {}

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
}
