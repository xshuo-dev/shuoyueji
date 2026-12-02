import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:between_us/data/local_snapshot_cache.dart';
import 'package:between_us/data/models/note_record.dart';
import 'package:between_us/data/models/plan_record.dart';
import 'package:between_us/features/timeline/plans_notes_repository.dart';

PlanRecord _plan(String id) {
  return PlanRecord.fromJson({
    'id': id,
    'couple_space_id': 'space-1',
    'created_by': 'user-1',
    'title': 'title-$id',
    'body': null,
    'status': 'idea',
    'created_at': '2026-01-01T00:00:00.000Z',
    'updated_at': '2026-01-01T00:00:00.000Z',
    'deleted_at': null,
  });
}

NoteRecord _note(String id) {
  return NoteRecord.fromJson({
    'id': id,
    'couple_space_id': 'space-1',
    'author_profile_id': 'user-1',
    'body': 'body-$id',
    'image_paths': <String>[],
    'authored_at': '2026-01-01T00:00:00.000Z',
    'author_local_date': '2026-01-01',
    'created_at': '2026-01-01T00:00:00.000Z',
    'updated_at': '2026-01-01T00:00:00.000Z',
    'deleted_at': null,
  });
}

class _FakeRepository extends PlansNotesRepositoryBase {
  _FakeRepository({this.offline = false, this.hang = false});

  bool offline;
  bool hang;
  int planCalls = 0;
  int noteCalls = 0;

  @override
  Future<PlansNotesPage<PlanRecord>> fetchPlans(
    String spaceId, {
    required int limit,
    required int offset,
  }) async {
    planCalls += 1;
    if (offline) throw StateError('offline');
    if (hang) return Completer<PlansNotesPage<PlanRecord>>().future;
    return PlansNotesPage(items: [_plan('1'), _plan('2')], hasMore: true);
  }

  @override
  Future<PlansNotesPage<NoteRecord>> fetchNotes(
    String spaceId, {
    required int limit,
    required int offset,
  }) async {
    noteCalls += 1;
    if (offline) throw StateError('offline');
    if (hang) return Completer<PlansNotesPage<NoteRecord>>().future;
    return PlansNotesPage(items: [_note('1')], hasMore: false);
  }

  @override
  Future<void> createPlan({
    required String id,
    required String spaceId,
    required String createdBy,
    required String title,
    String? body,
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

  @override
  Stream<List<NoteRecord>> watchNotes(String spaceId) =>
      const Stream<List<NoteRecord>>.empty();

  @override
  Stream<List<PlanRecord>> watchPlans(String spaceId) =>
      const Stream<List<PlanRecord>>.empty();
}

void main() {
  test('first page is cached and served when the network goes away', () async {
    final cache = MemorySnapshotCache();
    var userId = 'user-1';
    final fake = _FakeRepository();
    final repository = CachingPlansNotesRepository(
      inner: fake,
      cache: cache,
      userIdProvider: () => userId,
    );

    final online = await repository.fetchPlans('space-1', limit: 20, offset: 0);
    expect(online.items.map((plan) => plan.id), ['1', '2']);
    expect(online.hasMore, isTrue);

    // The cache write is fire-and-forget; give it one microtask turn.
    await Future<void>.delayed(Duration.zero);

    fake.offline = true;
    final offline = await repository.fetchPlans(
      'space-1',
      limit: 20,
      offset: 0,
    );
    expect(offline.items.map((plan) => plan.id), ['1', '2']);
    expect(offline.hasMore, isTrue);

    final cached = await repository.readCachedPlans('space-1', limit: 20);
    expect(cached, isNotNull);
    expect(cached!.items.length, 2);

    // Another account on the same device must not see these rows.
    userId = 'user-2';
    expect(await repository.readCachedPlans('space-1', limit: 20), isNull);
  });

  test('notes share the same local-first contract', () async {
    final cache = MemorySnapshotCache();
    final fake = _FakeRepository();
    final repository = CachingPlansNotesRepository(
      inner: fake,
      cache: cache,
      userIdProvider: () => 'user-1',
    );

    await repository.fetchNotes('space-1', limit: 20, offset: 0);
    await Future<void>.delayed(Duration.zero);

    fake.offline = true;
    final offline = await repository.fetchNotes(
      'space-1',
      limit: 20,
      offset: 0,
    );
    expect(offline.items.single.body, 'body-1');
    expect(await repository.readCachedNotes('space-1', limit: 20), isNotNull);
  });

  test('a second page is never written to the snapshot cache', () async {
    final cache = MemorySnapshotCache();
    final fake = _FakeRepository();
    final repository = CachingPlansNotesRepository(
      inner: fake,
      cache: cache,
      userIdProvider: () => 'user-1',
    );

    await repository.fetchPlans('space-1', limit: 20, offset: 20);
    await Future<void>.delayed(Duration.zero);
    expect(await repository.readCachedPlans('space-1', limit: 20), isNull);
  });

  test('offline with an empty cache still surfaces the failure', () async {
    final cache = MemorySnapshotCache();
    final repository = CachingPlansNotesRepository(
      inner: _FakeRepository(offline: true),
      cache: cache,
      userIdProvider: () => 'user-1',
    );

    await expectLater(
      repository.fetchPlans('space-1', limit: 20, offset: 0),
      throwsA(isA<StateError>()),
    );
  });

  test('a hung request times out and falls back to the cached page', () async {
    final cache = MemorySnapshotCache();
    final fake = _FakeRepository();
    final repository = CachingPlansNotesRepository(
      inner: fake,
      cache: cache,
      userIdProvider: () => 'user-1',
      networkTimeout: const Duration(milliseconds: 60),
    );

    await repository.fetchPlans('space-1', limit: 20, offset: 0);
    await Future<void>.delayed(Duration.zero);

    fake.hang = true;
    final fallback = await repository.fetchPlans(
      'space-1',
      limit: 20,
      offset: 0,
    );
    expect(fallback.items.map((plan) => plan.id), ['1', '2']);
  });

  test('a hung request without cache surfaces a timeout', () async {
    final repository = CachingPlansNotesRepository(
      inner: _FakeRepository(hang: true),
      cache: MemorySnapshotCache(),
      userIdProvider: () => 'user-1',
      networkTimeout: const Duration(milliseconds: 60),
    );

    await expectLater(
      repository.fetchPlans('space-1', limit: 20, offset: 0),
      throwsA(isA<TimeoutException>()),
    );
  });

  test('clearing one user drops the cached page', () async {
    final cache = MemorySnapshotCache();
    final repository = CachingPlansNotesRepository(
      inner: _FakeRepository(),
      cache: cache,
      userIdProvider: () => 'user-1',
    );

    await repository.fetchPlans('space-1', limit: 20, offset: 0);
    await Future<void>.delayed(Duration.zero);
    expect(await repository.readCachedPlans('space-1', limit: 20), isNotNull);

    await cache.clearUser('user-1');
    expect(await repository.readCachedPlans('space-1', limit: 20), isNull);
  });
}
