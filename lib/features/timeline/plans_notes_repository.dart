import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/local_snapshot_cache.dart';
import '../../data/write_outbox.dart';
import '../../data/models/entry_comment.dart';
import '../../data/models/note_record.dart';
import '../../data/models/plan_record.dart';

class PlansNotesPage<T> {
  const PlansNotesPage({required this.items, required this.hasMore});

  final List<T> items;
  final bool hasMore;
}

/// Thrown when an update matched no row **and** the row still exists. That
/// pairing means someone else changed it between our read and our write, which
/// is a conflict the user must see, not a silent overwrite.
///
/// Distinct from [PlansNotesWriteRejectedException], which means the row is
/// gone or no longer writable by this account (RLS).
class PlansNotesConflictException implements Exception {
  const PlansNotesConflictException(this.table, this.id);

  final String table;
  final String id;

  @override
  String toString() =>
      'PlansNotesConflictException: $table $id changed on another device';
}

/// Outcome of one optimistic update: either it wrote, or it reports what
/// happened so the caller can tell the user the truth.
enum PlansNotesWriteOutcome {
  /// The server confirmed the row.
  success,

  /// The row is gone or no longer writable by this account.
  rejected,

  /// Another device changed the row after we read it. Nothing was written.
  conflicted,

  /// The text is durably queued on this device and will sync when the network
  /// returns. NOT a failure: the user must not be told their text was lost.
  queuedLocally,

  /// Nothing was persisted anywhere (queue full or storage refused). The user
  /// still holds the text and must be told it was not saved.
  failed,
}

/// A rejected write left the stored row untouched, which is a different
/// message from "the network is down" — the user must not retry blindly.
String plansNotesWriteCopy(
  PlansNotesWriteOutcome outcome, {
  required bool isChinese,
  required String zhFallback,
  required String enFallback,
}) {
  if (outcome == PlansNotesWriteOutcome.rejected) {
    return isChinese
        ? '这条记录已被更新，请刷新后重试'
        : 'This entry has changed. Pull to refresh and try again.';
  }
  if (outcome == PlansNotesWriteOutcome.conflicted) {
    return isChinese
        ? '对方刚改过这条记录，你的修改没有覆盖它。下拉刷新后再改一次'
        : 'Your partner just changed this entry, so your edit was not applied. '
              'Pull to refresh and try again.';
  }
  if (outcome == PlansNotesWriteOutcome.queuedLocally) {
    return isChinese
        ? '已保存到本地，联网后会自动同步'
        : 'Saved on this device. It will sync when you are back online.';
  }
  return isChinese ? zhFallback : enFallback;
}

/// Thrown when the create could not reach the server but the payload is safely
/// persisted in the local outbox. Callers must treat this as "saved locally,
/// waiting to sync", never as a failure.
class PlansNotesWriteQueuedException implements Exception {
  const PlansNotesWriteQueuedException(this.id);

  final String id;

  @override
  String toString() => 'PlansNotesWriteQueuedException: $id queued locally';
}

/// Thrown when the local outbox refused the payload (full queue or unwritable
/// storage). Nothing is saved, so the UI must say so plainly and keep the draft.
class PlansNotesWriteNotPersistedException implements Exception {
  const PlansNotesWriteNotPersistedException(this.id, {required this.reason});

  final String id;

  /// Machine-readable cause: `queue_full` or `storage_failed`.
  final String reason;

  @override
  String toString() =>
      'PlansNotesWriteNotPersistedException: $id ($reason) not saved';
}

/// PostgREST answers a row-level-security filtered UPDATE with `200` and an
/// empty array, so a write that touched no row looks exactly like success
/// unless the caller checks the returned rows.
class PlansNotesWriteRejectedException implements Exception {
  const PlansNotesWriteRejectedException(this.table, this.id);

  final String table;
  final String id;

  @override
  String toString() =>
      'PlansNotesWriteRejectedException: no writable $table row $id';
}

void ensureRowWritten(
  List<dynamic> rows, {
  required String table,
  required String id,
}) {
  if (rows.isEmpty) throw PlansNotesWriteRejectedException(table, id);
}

/// True when PostgREST reported a unique violation: the write already landed.
///
/// Creates now carry a client-generated id, so replaying a request (user retry,
/// timeout recovery, two taps that both reached the network) must be a no-op
/// instead of a second record or a scary error.
bool isDuplicateKeyError(Object error) =>
    error is PostgrestException && error.code == '23505';

// The SELECT policies show tombstones to both partners so Realtime can deliver
// a deletion, which makes this the only thing that keeps a removed entry (and
// its `[redacted]` marker) out of the timeline.
List<PlanRecord> parsePlans(List<dynamic> rows) {
  return rows
      .whereType<Map<String, dynamic>>()
      .map(PlanRecord.fromJson)
      .where((plan) => plan.deletedAt == null)
      .toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
}

List<NoteRecord> parseNotes(List<dynamic> rows) {
  return rows
      .whereType<Map<String, dynamic>>()
      .map(NoteRecord.fromJson)
      .where((note) => note.deletedAt == null)
      .toList()
    ..sort((a, b) => b.authoredAt.compareTo(a.authoredAt));
}

List<EntryComment> parseEntryComments(List<dynamic> rows) {
  return rows
      .whereType<Map<String, dynamic>>()
      .map(EntryComment.fromJson)
      .toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
}

/// Optional capability: a repository that can hand back the last confirmed
/// first page while the network request is still running.
///
/// Kept separate from [PlansNotesRepository] on purpose so every existing fake
/// keeps compiling; screens probe for it with `is`.
abstract class PlansNotesLocalReader {
  Future<PlansNotesPage<PlanRecord>?> readCachedPlans(
    String spaceId, {
    required int limit,
  });

  Future<PlansNotesPage<NoteRecord>?> readCachedNotes(
    String spaceId, {
    required int limit,
  });
}

abstract class PlansNotesRepository {
  Future<PlansNotesPage<PlanRecord>> fetchPlans(
    String spaceId, {
    required int limit,
    required int offset,
  });

  Future<PlansNotesPage<NoteRecord>> fetchNotes(
    String spaceId, {
    required int limit,
    required int offset,
  });

  Stream<List<PlanRecord>> watchPlans(String spaceId);

  Stream<List<NoteRecord>> watchNotes(String spaceId);

  Future<void> createPlan({
    required String id,
    required String spaceId,
    required String createdBy,
    required String title,
    String? body,
  });

  Future<void> updatePlan({
    required String planId,
    required String title,
    String? body,
    DateTime? expectedUpdatedAt,
  });

  Future<void> updatePlanStatus({
    required String planId,
    required String status,
    DateTime? expectedUpdatedAt,
  });

  Future<void> archivePlan(String planId, {DateTime? expectedUpdatedAt});

  Future<void> archiveNote(String noteId, {DateTime? expectedUpdatedAt});

  Future<void> createNote({
    required String id,
    required String spaceId,
    required String authorId,
    required String body,
    required List<String> imagePaths,
    required DateTime authoredAt,
  });

  Future<void> updateNoteBody({
    required String noteId,
    required String body,
    DateTime? expectedUpdatedAt,
  });

  Future<List<EntryComment>> fetchComments({
    required String spaceId,
    required String entryType,
    required String entryId,
  }) async => throw UnimplementedError('fetchComments');

  Future<List<EntryComment>> fetchSpaceComments(String spaceId) async =>
      throw UnimplementedError('fetchSpaceComments');

  Stream<List<EntryComment>> watchComments(String spaceId) =>
      const Stream<List<EntryComment>>.empty();

  Future<void> createComment({
    required String spaceId,
    required String entryType,
    required String entryId,
    required String authorId,
    required String body,
    String? parentCommentId,
    String? replyToProfileId,
    String? id,
  }) async => throw UnimplementedError('createComment');

  Future<void> archiveComment(String commentId) async =>
      throw UnimplementedError('archiveComment');
}

/// Base for test fakes: comments are optional for older fake repositories.
abstract class PlansNotesRepositoryBase implements PlansNotesRepository {
  const PlansNotesRepositoryBase();

  @override
  Future<List<EntryComment>> fetchComments({
    required String spaceId,
    required String entryType,
    required String entryId,
  }) async => const [];

  @override
  Future<List<EntryComment>> fetchSpaceComments(String spaceId) async =>
      const [];

  @override
  Stream<List<EntryComment>> watchComments(String spaceId) =>
      const Stream<List<EntryComment>>.empty();

  @override
  Future<void> createComment({
    required String spaceId,
    required String entryType,
    required String entryId,
    required String authorId,
    required String body,
    String? parentCommentId,
    String? replyToProfileId,
    String? id,
  }) async {}

  @override
  Future<void> archiveComment(String commentId) async {}
}

class SupabasePlansNotesRepository implements PlansNotesRepository {
  SupabasePlansNotesRepository({
    this.outbox,
    String? Function()? userIdProvider,
  }) : _readUserId = userIdProvider ?? _currentUserId;

  /// Queue used when a create fails for a *transport* reason.
  ///
  /// Permanent rejections (a broken RLS policy, a check violation) are never
  /// queued: replaying them would fail forever and hide the real bug.
  final WriteOutbox? outbox;
  final String? Function() _readUserId;

  SupabaseClient get _client => Supabase.instance.client;

  WriteOutbox get _queue => outbox ?? WriteOutbox.shared;

  static String? _currentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// True for offline/timeout style failures where the row may or may not
  /// have reached the server.
  static bool _isTransientFailure(Object error) => error is! PostgrestException;

  @override
  Future<PlansNotesPage<PlanRecord>> fetchPlans(
    String spaceId, {
    required int limit,
    required int offset,
  }) async {
    await _flushQueuedWrites(spaceId: spaceId);
    final response = await _client
        .from('plans')
        .select()
        .eq('couple_space_id', spaceId)
        .isFilter('deleted_at', null)
        .order('created_at', ascending: false)
        .range(offset, offset + limit);
    final records = parsePlans(response as List);
    return PlansNotesPage(
      items: records.take(limit).toList(),
      hasMore: records.length > limit,
    );
  }

  @override
  Future<PlansNotesPage<NoteRecord>> fetchNotes(
    String spaceId, {
    required int limit,
    required int offset,
  }) async {
    await _flushQueuedWrites(spaceId: spaceId);
    final response = await _client
        .from('notes')
        .select()
        .eq('couple_space_id', spaceId)
        .isFilter('deleted_at', null)
        .order('authored_at', ascending: false)
        .range(offset, offset + limit);
    final records = parseNotes(response as List);
    return PlansNotesPage(
      items: records.take(limit).toList(),
      hasMore: records.length > limit,
    );
  }

  @override
  Stream<List<PlanRecord>> watchPlans(String spaceId) {
    return _client
        .from('plans')
        .stream(primaryKey: ['id'])
        .eq('couple_space_id', spaceId)
        .map((rows) => parsePlans(rows));
  }

  @override
  Stream<List<NoteRecord>> watchNotes(String spaceId) {
    return _client
        .from('notes')
        .stream(primaryKey: ['id'])
        .eq('couple_space_id', spaceId)
        .map((rows) => parseNotes(rows));
  }

  @override
  Future<void> createPlan({
    required String id,
    required String spaceId,
    required String createdBy,
    required String title,
    String? body,
  }) async {
    await _insertQueued(
      table: 'plans',
      spaceId: spaceId,
      payload: {
        'id': id,
        'couple_space_id': spaceId,
        'created_by': createdBy,
        'title': title,
        'body': body,
        'status': 'idea',
      },
    );
  }

  @override
  Future<void> updatePlan({
    required String planId,
    required String title,
    String? body,
    DateTime? expectedUpdatedAt,
  }) => _patch(
    'plans',
    planId,
    {'title': title, 'body': body},
    expectedUpdatedAt: expectedUpdatedAt,
  );

  @override
  Future<void> updatePlanStatus({
    required String planId,
    required String status,
    DateTime? expectedUpdatedAt,
  }) => _patch(
    'plans',
    planId,
    {'status': status},
    expectedUpdatedAt: expectedUpdatedAt,
  );

  // Neither table grants a DELETE policy, so removal is a creator-only
  // `deleted_at` stamp that every read path already filters out.
  //
  // The stamp is optimistic-locked like any other edit: if a partner changed
  // the row since we read it, deleting would silently discard their work. The
  // conflict reaches the caller instead, which offers a refresh.
  @override
  Future<void> archivePlan(String planId, {DateTime? expectedUpdatedAt}) =>
      _patch(
        'plans',
        planId,
        {'deleted_at': DateTime.now().toUtc().toIso8601String()},
        expectedUpdatedAt: expectedUpdatedAt,
      );

  @override
  Future<void> archiveNote(String noteId, {DateTime? expectedUpdatedAt}) =>
      _patch(
        'notes',
        noteId,
        {'deleted_at': DateTime.now().toUtc().toIso8601String()},
        expectedUpdatedAt: expectedUpdatedAt,
      );

  /// Insert that survives transport failures without losing the user's text.
  ///
  /// 1. happy path: insert once;
  /// 2. `23505`: the same client id already landed, so treat as success;
  /// 3. any other PostgREST rejection: surface it, never queue it (replaying a
  ///    policy failure would fail forever and hide the real bug);
  /// 4. transport failure: check whether the row actually landed - a timeout
  ///    often means "committed server-side" - otherwise persist it in the
  ///    outbox and report [PlansNotesWriteQueuedException] so the UI can say
  ///    "saved on this device" instead of "failed".
  /// 5. outbox full / storage refused: [PlansNotesWriteNotPersistedException],
  ///    because nothing was saved and the UI must not pretend otherwise.
  Future<void> _insertQueued({
    required String table,
    required String spaceId,
    required Map<String, dynamic> payload,
  }) async {
    final id = payload['id'] as String;
    try {
      await _client.from(table).insert(payload);
    } on PostgrestException catch (error) {
      if (isDuplicateKeyError(error)) return;
      rethrow;
    } catch (error) {
      if (!_isTransientFailure(error)) rethrow;
      if (await _rowLanded(table, id)) return;
      final result = await _queueInsert(
        table: table,
        id: id,
        spaceId: spaceId,
        payload: payload,
      );
      switch (result) {
        case WriteOutboxEnqueueResult.enqueued:
        case WriteOutboxEnqueueResult.replaced:
          throw PlansNotesWriteQueuedException(id);
        case WriteOutboxEnqueueResult.queueFull:
          throw PlansNotesWriteNotPersistedException(id, reason: 'queue_full');
        case WriteOutboxEnqueueResult.storageFailed:
          throw PlansNotesWriteNotPersistedException(
            id,
            reason: 'storage_failed',
          );
      }
    }
  }

  Future<bool> _rowLanded(String table, String id) async {
    try {
      final rows = await _client.from(table).select('id').eq('id', id).limit(1);
      return rows.isNotEmpty;
    } catch (_) {
      // Still offline: we genuinely do not know. Queue it; replay is
      // idempotent, so a duplicate insert later costs nothing.
      return false;
    }
  }

  Future<WriteOutboxEnqueueResult> _queueInsert({
    required String table,
    required String id,
    required String spaceId,
    required Map<String, dynamic> payload,
  }) async {
    final userId = _readUserId();
    if (userId == null) {
      // No identity means the entry could never be replayed for anyone, so it
      // must not be stored under a stranger's key.
      return WriteOutboxEnqueueResult.storageFailed;
    }
    return _queue.enqueue(
      WriteOutboxEntry(
        id: id,
        table: table,
        userId: userId,
        spaceId: spaceId,
        payload: payload,
        createdAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Best-effort replay of queued creates, run at the top of the read paths:
  /// that is the moment the app knows the connection works again. The queue is
  /// empty on the normal path, so the cost is one preferences read.
  Future<void> _flushQueuedWrites({required String spaceId}) async {
    final userId = _readUserId();
    if (userId == null) return;
    try {
      final queued = await _queue.pendingCount(
        userId: userId,
        spaceId: spaceId,
      );
      if (queued == 0) return;
      final report = await _queue.flush(
        userId: userId,
        spaceId: spaceId,
        replay: (entry) async {
          try {
            await _client.from(entry.table).insert(entry.payload);
          } on PostgrestException catch (error) {
            if (isDuplicateKeyError(error)) return;
            rethrow;
          }
        },
      );
      if (report.replayed > 0 || report.permanent > 0 || report.failed > 0) {
        debugPrint(
          '[outbox] replayed=${report.replayed} failed=${report.failed} '
          'permanent=${report.permanent} skipped=${report.skipped} '
          'remaining=${report.remaining}',
        );
      }
    } catch (error) {
      debugPrint('[outbox] flush skipped: ${error.runtimeType}');
    }
  }

  /// Writes one update only if the row still has [expectedUpdatedAt].
  ///
  /// PostgREST answers `200` with an empty array when the filter matched
  /// nothing, so the emptiness carries the whole meaning here. Two very
  /// different things produce it, and the caller must not confuse them:
  ///
  ///  * the row is gone or RLS no longer allows writing it → rejection;
  ///  * the row exists but its `updated_at` moved → a real conflict.
  ///
  /// A re-read distinguishes them. Using the bare `rows.isEmpty` alone (the
  /// old behaviour) reported every conflict as "your record changed", which is
  /// the message a user gets when their own edit silently lost.
  Future<void> _patch(
    String table,
    String id,
    Map<String, dynamic> patch, {
    DateTime? expectedUpdatedAt,
  }) async {
    if (expectedUpdatedAt == null) {
      final rows = await _client
          .from(table)
          .update(patch)
          .eq('id', id)
          .select('id');
      ensureRowWritten(rows, table: table, id: id);
      return;
    }

    final rows = await _client
        .from(table)
        .update(patch)
        .eq('id', id)
        .eq('updated_at', expectedUpdatedAt.toUtc().toIso8601String())
        .select('id');
    if ((rows as List).isNotEmpty) return;

    // Nothing matched. Which of the two reasons was it?
    final existing = await _client
        .from(table)
        .select('id')
        .eq('id', id)
        .limit(1);
    if ((existing as List).isEmpty) {
      // Gone, or invisible to this account: the old rejection semantics.
      throw PlansNotesWriteRejectedException(table, id);
    }
    throw PlansNotesConflictException(table, id);
  }

  @override
  Future<void> createNote({
    required String id,
    required String spaceId,
    required String authorId,
    required String body,
    required List<String> imagePaths,
    required DateTime authoredAt,
  }) async {
    await _insertQueued(
      table: 'notes',
      spaceId: spaceId,
      payload: {
        'id': id,
        'couple_space_id': spaceId,
        'author_profile_id': authorId,
        'body': body,
        'image_paths': imagePaths,
        'authored_at': authoredAt.toIso8601String(),
        'author_local_date': authoredAt.toIso8601String().substring(0, 10),
      },
    );
  }

  @override
  Future<void> updateNoteBody({
    required String noteId,
    required String body,
    DateTime? expectedUpdatedAt,
  }) => _patch(
    'notes',
    noteId,
    {'body': body},
    expectedUpdatedAt: expectedUpdatedAt,
  );

  @override
  Future<List<EntryComment>> fetchComments({
    required String spaceId,
    required String entryType,
    required String entryId,
  }) async {
    final response = await _client
        .from('entry_comments')
        .select()
        .eq('couple_space_id', spaceId)
        .eq('entry_type', entryType)
        .eq('entry_id', entryId)
        .order('created_at', ascending: true);
    return parseEntryComments(response as List);
  }

  @override
  Future<List<EntryComment>> fetchSpaceComments(String spaceId) async {
    final response = await _client
        .from('entry_comments')
        .select()
        .eq('couple_space_id', spaceId)
        .order('created_at', ascending: true);
    return parseEntryComments(response as List);
  }

  @override
  Stream<List<EntryComment>> watchComments(String spaceId) {
    return _client
        .from('entry_comments')
        .stream(primaryKey: ['id'])
        .eq('couple_space_id', spaceId)
        .map((rows) => parseEntryComments(rows));
  }

  /// Creates one comment.
  ///
  /// [id] is a client-generated primary key. Sending the same id twice — a
  /// double tap, a timeout retry, or a replay after the response was lost —
  /// lands at most one row: the server answers `23505` and the retry is
  /// treated as success. Without it every retry created a duplicate comment.
  @override
  Future<void> createComment({
    required String spaceId,
    required String entryType,
    required String entryId,
    required String authorId,
    required String body,
    String? parentCommentId,
    String? replyToProfileId,
    String? id,
  }) async {
    final payload = <String, dynamic>{
      'id': ?id,
      'couple_space_id': spaceId,
      'entry_type': entryType,
      'entry_id': entryId,
      'author_profile_id': authorId,
      'body': body.trim(),
    };
    if (parentCommentId != null) {
      payload['parent_comment_id'] = parentCommentId;
    }
    if (replyToProfileId != null) {
      payload['reply_to_profile_id'] = replyToProfileId;
    }
    try {
      await _client.from('entry_comments').insert(payload);
    } on PostgrestException catch (error) {
      // Already landed: a replay is a no-op, never a duplicate row.
      if (isDuplicateKeyError(error)) return;
      rethrow;
    }
  }

  @override
  Future<void> archiveComment(String commentId) => _patch(
    'entry_comments',
    commentId,
    {'deleted_at': DateTime.now().toUtc().toIso8601String()},
  );
}

/// Local-first wrapper: paints the last confirmed first page, then refreshes
/// from Supabase and caches the result.
///
/// Scope invariants:
///  - cache keys are `userId + spaceId`; a different account or another couple
///    space can never read these rows;
///  - only the first page (list metadata + text) is cached, never comments,
///    never Storage bytes, never daily-QA partner answers;
///  - a failed refresh falls back to the cached page so an offline open still
///    shows the couple's own plans and notes instead of an error screen.
class CachingPlansNotesRepository
    implements PlansNotesRepository, PlansNotesLocalReader {
  CachingPlansNotesRepository({
    PlansNotesRepository? inner,
    LocalSnapshotCache? cache,
    String? Function()? userIdProvider,
    this._maxCacheAge = const Duration(days: 30),
    this._networkTimeout = const Duration(seconds: 8),
  }) : _inner = inner ?? SupabasePlansNotesRepository(),
       _cache = cache ?? SharedPreferencesSnapshotCache(),
       _readUserId = userIdProvider ?? _currentUserId;

  static const String plansNamespace = 'plans_page';
  static const String notesNamespace = 'notes_page';

  final Duration _networkTimeout;

  final PlansNotesRepository _inner;
  final LocalSnapshotCache _cache;
  final String? Function() _readUserId;
  final Duration _maxCacheAge;

  static String? _currentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<PlansNotesPage<PlanRecord>> fetchPlans(
    String spaceId, {
    required int limit,
    required int offset,
  }) async {
    final userId = _readUserId();
    try {
      final page = await _inner
          .fetchPlans(spaceId, limit: limit, offset: offset)
          .timeout(_networkTimeout);
      if (userId != null && offset == 0) {
        unawaited(
          _writePage(
            namespace: plansNamespace,
            userId: userId,
            spaceId: spaceId,
            rows: page.items.map((plan) => plan.toJson()).toList(),
            hasMore: page.hasMore,
          ),
        );
      }
      return page;
    } catch (error) {
      if (userId == null || offset != 0) rethrow;
      final cached = await _readRows(
        namespace: plansNamespace,
        userId: userId,
        spaceId: spaceId,
      );
      if (cached == null) rethrow;
      final items = parsePlans(cached.rows).take(limit).toList();
      if (items.isEmpty) rethrow;
      return PlansNotesPage(items: items, hasMore: cached.hasMore);
    }
  }

  @override
  Future<PlansNotesPage<NoteRecord>> fetchNotes(
    String spaceId, {
    required int limit,
    required int offset,
  }) async {
    final userId = _readUserId();
    try {
      final page = await _inner
          .fetchNotes(spaceId, limit: limit, offset: offset)
          .timeout(_networkTimeout);
      if (userId != null && offset == 0) {
        unawaited(
          _writePage(
            namespace: notesNamespace,
            userId: userId,
            spaceId: spaceId,
            rows: page.items.map((note) => note.toJson()).toList(),
            hasMore: page.hasMore,
          ),
        );
      }
      return page;
    } catch (error) {
      if (userId == null || offset != 0) rethrow;
      final cached = await _readRows(
        namespace: notesNamespace,
        userId: userId,
        spaceId: spaceId,
      );
      if (cached == null) rethrow;
      final items = parseNotes(cached.rows).take(limit).toList();
      if (items.isEmpty) rethrow;
      return PlansNotesPage(items: items, hasMore: cached.hasMore);
    }
  }

  @override
  Future<PlansNotesPage<PlanRecord>?> readCachedPlans(
    String spaceId, {
    required int limit,
  }) async {
    final userId = _readUserId();
    if (userId == null) return null;
    final cached = await _readRows(
      namespace: plansNamespace,
      userId: userId,
      spaceId: spaceId,
    );
    if (cached == null) return null;
    final items = parsePlans(cached.rows).take(limit).toList();
    if (items.isEmpty) return null;
    return PlansNotesPage(items: items, hasMore: cached.hasMore);
  }

  @override
  Future<PlansNotesPage<NoteRecord>?> readCachedNotes(
    String spaceId, {
    required int limit,
  }) async {
    final userId = _readUserId();
    if (userId == null) return null;
    final cached = await _readRows(
      namespace: notesNamespace,
      userId: userId,
      spaceId: spaceId,
    );
    if (cached == null) return null;
    final items = parseNotes(cached.rows).take(limit).toList();
    if (items.isEmpty) return null;
    return PlansNotesPage(items: items, hasMore: cached.hasMore);
  }

  Future<void> _writePage({
    required String namespace,
    required String userId,
    required String spaceId,
    required List<Map<String, dynamic>> rows,
    required bool hasMore,
  }) {
    return _cache.write(
      namespace: namespace,
      userId: userId,
      spaceId: spaceId,
      data: {'rows': rows, 'hasMore': hasMore},
    );
  }

  Future<({List<dynamic> rows, bool hasMore})?> _readRows({
    required String namespace,
    required String userId,
    required String spaceId,
  }) async {
    final snapshot = await _cache.read(
      namespace: namespace,
      userId: userId,
      spaceId: spaceId,
    );
    if (snapshot == null) return null;
    if (DateTime.now().difference(snapshot.savedAt) > _maxCacheAge) {
      return null;
    }
    final rows = snapshot.listField('rows');
    if (rows == null) return null;
    return (rows: rows, hasMore: snapshot.boolField('hasMore') ?? false);
  }

  // ---------------------------------------------------------------------------
  // Pass-through operations
  // ---------------------------------------------------------------------------

  @override
  Stream<List<PlanRecord>> watchPlans(String spaceId) =>
      _inner.watchPlans(spaceId);

  @override
  Stream<List<NoteRecord>> watchNotes(String spaceId) =>
      _inner.watchNotes(spaceId);

  @override
  Future<void> createPlan({
    required String id,
    required String spaceId,
    required String createdBy,
    required String title,
    String? body,
  }) => _inner.createPlan(
    id: id,
    spaceId: spaceId,
    createdBy: createdBy,
    title: title,
    body: body,
  );

  @override
  Future<void> updatePlan({
    required String planId,
    required String title,
    String? body,
    DateTime? expectedUpdatedAt,
  }) => _inner.updatePlan(
    planId: planId,
    title: title,
    body: body,
    expectedUpdatedAt: expectedUpdatedAt,
  );

  @override
  Future<void> updatePlanStatus({
    required String planId,
    required String status,
    DateTime? expectedUpdatedAt,
  }) => _inner.updatePlanStatus(
    planId: planId,
    status: status,
    expectedUpdatedAt: expectedUpdatedAt,
  );

  @override
  Future<void> archivePlan(String planId, {DateTime? expectedUpdatedAt}) =>
      _inner.archivePlan(planId, expectedUpdatedAt: expectedUpdatedAt);

  @override
  Future<void> archiveNote(String noteId, {DateTime? expectedUpdatedAt}) =>
      _inner.archiveNote(noteId, expectedUpdatedAt: expectedUpdatedAt);

  @override
  Future<void> createNote({
    required String id,
    required String spaceId,
    required String authorId,
    required String body,
    required List<String> imagePaths,
    required DateTime authoredAt,
  }) => _inner.createNote(
    id: id,
    spaceId: spaceId,
    authorId: authorId,
    body: body,
    imagePaths: imagePaths,
    authoredAt: authoredAt,
  );

  @override
  Future<void> updateNoteBody({
    required String noteId,
    required String body,
    DateTime? expectedUpdatedAt,
  }) => _inner.updateNoteBody(
    noteId: noteId,
    body: body,
    expectedUpdatedAt: expectedUpdatedAt,
  );

  @override
  Future<List<EntryComment>> fetchComments({
    required String spaceId,
    required String entryType,
    required String entryId,
  }) => _inner.fetchComments(
    spaceId: spaceId,
    entryType: entryType,
    entryId: entryId,
  );

  @override
  Future<List<EntryComment>> fetchSpaceComments(String spaceId) =>
      _inner.fetchSpaceComments(spaceId);

  @override
  Stream<List<EntryComment>> watchComments(String spaceId) =>
      _inner.watchComments(spaceId);

  @override
  Future<void> createComment({
    required String spaceId,
    required String entryType,
    required String entryId,
    required String authorId,
    required String body,
    String? parentCommentId,
    String? replyToProfileId,
    String? id,
  }) => _inner.createComment(
    spaceId: spaceId,
    entryType: entryType,
    entryId: entryId,
    authorId: authorId,
    body: body,
    parentCommentId: parentCommentId,
    replyToProfileId: replyToProfileId,
    id: id,
  );

  @override
  Future<void> archiveComment(String commentId) =>
      _inner.archiveComment(commentId);
}
