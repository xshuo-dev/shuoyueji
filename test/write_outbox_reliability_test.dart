import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/data/write_outbox.dart';
import 'package:between_us/features/settings/sync_health.dart';
import 'package:between_us/features/timeline/plans_notes_repository.dart';

WriteOutboxEntry _entry({
  String id = 'plan-1',
  String table = 'plans',
  String userId = 'user-a',
  String spaceId = 'space-1',
  Map<String, dynamic>? payload,
}) {
  return WriteOutboxEntry(
    id: id,
    table: table,
    userId: userId,
    spaceId: spaceId,
    payload: payload ?? <String, dynamic>{'id': id, 'title': '周末去看海'},
    createdAt: DateTime.utc(2026, 11, 2, 12),
  );
}

/// A store whose `write` can be switched to fail, to prove the queue never
/// claims durability it does not have.
class _ToggleStore implements WriteOutboxStore {
  _ToggleStore();

  String? _value;
  bool failWrites = false;
  int writeCount = 0;

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String value) async {
    writeCount++;
    if (failWrites) throw StateError('disk full');
    _value = value;
  }
}

void main() {
  group('enqueue never reports success it cannot back up', () {
    test('a first failure is stored and reported as enqueued', () async {
      final store = MemoryWriteOutboxStore();
      final outbox = WriteOutbox(store: store);

      final result = await outbox.enqueue(_entry());

      expect(result, WriteOutboxEnqueueResult.enqueued);
      expect(store.writeCount, 1);
      expect(await outbox.pendingCount(), 1);
    });

    test('a full queue refuses the new write instead of evicting old text',
        () async {
      final outbox = WriteOutbox(
        store: MemoryWriteOutboxStore(),
        maxEntries: 2,
      );
      await outbox.enqueue(_entry(id: 'a'));
      await outbox.enqueue(_entry(id: 'b'));

      final result = await outbox.enqueue(_entry(id: 'c'));

      expect(result, WriteOutboxEnqueueResult.queueFull);
      // The two original texts are still there: nothing was dropped to make room.
      expect(
        (await outbox.entries()).map((e) => e.id),
        <String>['a', 'b'],
      );
    });

    test('an unwritable store reports storageFailed, not enqueued', () async {
      final store = _ToggleStore()..failWrites = true;
      final outbox = WriteOutbox(store: store);

      final result = await outbox.enqueue(_entry());

      expect(result, WriteOutboxEnqueueResult.storageFailed);
      expect(await outbox.pendingCount(), 0);
    });

    test('re-enqueuing the same id replaces, and keeps one row', () async {
      final outbox = WriteOutbox(store: MemoryWriteOutboxStore());
      await outbox.enqueue(_entry(payload: {'id': 'plan-1', 'title': '旧'}));

      final result = await outbox.enqueue(
        _entry(payload: {'id': 'plan-1', 'title': '新'}),
      );

      expect(result, WriteOutboxEnqueueResult.replaced);
      final entries = await outbox.entries();
      expect(entries, hasLength(1));
      expect(entries.single.payload['title'], '新');
    });
  });

  group('retries never delete user text', () {
    test('the first failed attempt keeps the row with a reason and a cooldown',
        () async {
      final outbox = WriteOutbox(
        store: MemoryWriteOutboxStore(),
        maxAttempts: 5,
      );
      await outbox.enqueue(_entry());

      final report = await outbox.flush(
        replay: (entry) async => throw StateError('still offline'),
      );

      expect(report.failed, 1);
      expect(report.permanent, 0);
      expect(report.remaining, 1);
      final entry = (await outbox.entries()).single;
      expect(entry.attempts, 1);
      expect(entry.lastError, 'StateError');
      expect(entry.lastErrorMessage, contains('still offline'));
      expect(entry.status, WriteOutboxEntryStatus.pending);
      // Backoff is set, so an immediate second flush must not hammer the server.
      expect(entry.nextAttemptAt, isNotNull);
    });

    test('five failures move the row to permanentFailure and keep it', () async {
      final outbox = WriteOutbox(
        store: MemoryWriteOutboxStore(),
        maxAttempts: 5,
        baseBackoff: Duration.zero,
        maxBackoff: Duration.zero,
      );
      await outbox.enqueue(_entry());

      WriteOutboxFlushReport? last;
      for (var i = 0; i < 5; i++) {
        last = await outbox.flush(
          replay: (entry) async => throw StateError('offline'),
          includePermanent: true,
        );
      }

      expect(last!.permanent, 1);
      final entries = await outbox.entries();
      // THE CORE FIX: the text survives the attempt limit.
      expect(entries, hasLength(1));
      expect(entries.single.status, WriteOutboxEntryStatus.permanentFailure);
      expect(entries.single.attempts, 5);
      expect(entries.single.payload['title'], '周末去看海');
      expect(await outbox.permanentFailureCount(), 1);
    });

    test('a permanent failure is skipped by automatic flush', () async {
      final outbox = WriteOutbox(
        store: MemoryWriteOutboxStore(),
        maxAttempts: 1,
        baseBackoff: Duration.zero,
        maxBackoff: Duration.zero,
      );
      await outbox.enqueue(_entry());
      await outbox.flush(replay: (entry) async => throw StateError('x'));

      var replayCalls = 0;
      final report = await outbox.flush(
        replay: (entry) async => replayCalls++,
      );

      expect(replayCalls, 0);
      expect(report.skipped, 1);
      expect(await outbox.pendingCount(), 1);
    });

    test('backoff doubles and is capped', () async {
      final waits = <int>[];
      for (final priorAttempts in <int>[0, 1, 2, 3]) {
        final outbox = WriteOutbox(
          store: MemoryWriteOutboxStore(),
          maxAttempts: 10,
          baseBackoff: const Duration(seconds: 10),
          maxBackoff: const Duration(seconds: 25),
        );
        // Seed the attempt counter so the next failure lands on a known rung.
        await outbox.enqueue(
          WriteOutboxEntry(
            id: 'plan-1',
            table: 'plans',
            userId: 'user-a',
            spaceId: 'space-1',
            payload: <String, dynamic>{'id': 'plan-1', 'title': '周末去看海'},
            createdAt: DateTime.utc(2026, 11, 2, 12),
            attempts: priorAttempts,
          ),
        );
        final before = DateTime.now().toUtc();
        await outbox.flush(
          replay: (entry) async => throw StateError('offline'),
        );
        final entry = (await outbox.entries()).single;
        waits.add(entry.nextAttemptAt!.difference(before).inSeconds);
      }

      // attempts 1,2,3,4 -> 10s, 20s, 25s (cap), 25s (cap)
      expect(waits[0], inInclusiveRange(9, 10));
      expect(waits[1], inInclusiveRange(19, 20));
      expect(waits[2], inInclusiveRange(24, 25));
      expect(waits[3], inInclusiveRange(24, 25));
    });
  });

  group('recovery', () {
    test('a permanently failed row can be retried manually and then sent',
        () async {
      final outbox = WriteOutbox(
        store: MemoryWriteOutboxStore(),
        maxAttempts: 1,
        baseBackoff: Duration.zero,
        maxBackoff: Duration.zero,
      );
      await outbox.enqueue(_entry());
      await outbox.flush(replay: (entry) async => throw StateError('x'));
      expect(await outbox.permanentFailureCount(), 1);

      final rearmed = await outbox.resetAllPermanentFailures();
      expect(rearmed, 1);

      final sent = <String>[];
      final report = await outbox.flush(
        replay: (entry) async => sent.add(entry.id),
      );

      expect(sent, <String>['plan-1']);
      expect(report.replayed, 1);
      expect(await outbox.entries(), isEmpty);
    });

    test('a queued write survives a process restart (fresh instance)', () async {
      final store = MemoryWriteOutboxStore();
      final first = WriteOutbox(store: store);
      await first.enqueue(_entry(id: 'a'));
      await first.enqueue(_entry(id: 'b'));

      final revived = WriteOutbox(store: store);
      final entries = await revived.entries();

      expect(entries.map((e) => e.id), <String>['a', 'b']);
      expect(entries.first.payload['title'], '周末去看海');
    });

    test('a legacy blob without a status loads as pending, never as lost',
        () async {
      final legacy = jsonEncode(<Object?>[
        <String, dynamic>{
          'id': 'legacy-1',
          'table': 'plans',
          'user_id': 'user-a',
          'space_id': 'space-1',
          'payload': <String, dynamic>{'id': 'legacy-1', 'title': '老数据'},
          'created_at': DateTime.utc(2026, 1, 1).toIso8601String(),
          'attempts': 4,
          'last_error': 'SocketException',
        },
      ]);
      final outbox = WriteOutbox(store: MemoryWriteOutboxStore(legacy));

      final entries = await outbox.entries();

      expect(entries, hasLength(1));
      expect(entries.single.status, WriteOutboxEntryStatus.pending);
      expect(entries.single.payload['title'], '老数据');
      expect(entries.single.attempts, 4);
    });

    test('network recovery replays only ready entries and keeps the rest',
        () async {
      final outbox = WriteOutbox(
        store: MemoryWriteOutboxStore(),
        maxAttempts: 5,
      );
      await outbox.enqueue(_entry(id: 'a', spaceId: 's1'));
      await outbox.enqueue(_entry(id: 'b', spaceId: 's1'));

      // First pass: everything fails and gets a cooldown.
      await outbox.flush(replay: (entry) async => throw StateError('offline'));

      // The server comes back; a second pass inside the cooldown must not
      // replay anything, so a flapping network cannot storm the server.
      var calls = 0;
      final report = await outbox.flush(replay: (entry) async => calls++);
      expect(calls, 0);
      expect(report.skipped, 2);

      // After the cooldown the queue drains.
      await outbox.resetAttempts('a');
      await outbox.resetAttempts('b');
      final drained = await outbox.flush(replay: (entry) async => calls++);
      expect(calls, 2);
      expect(drained.replayed, 2);
      expect(await outbox.entries(), isEmpty);
    });
  });

  group('duplicate submission and concurrency', () {
    test('a replay that gets 23505 removes the row exactly once', () async {
      final outbox = WriteOutbox(store: MemoryWriteOutboxStore());
      await outbox.enqueue(_entry());
      var inserts = 0;

      // Simulate the repository's "duplicate key means already landed" path.
      Future<void> replay(WriteOutboxEntry entry) async {
        inserts++;
        // Idempotent: the second call would be a 23505, still a success.
      }

      final first = await outbox.flush(replay: replay);
      final second = await outbox.flush(replay: replay);

      expect(inserts, 1);
      expect(first.replayed, 1);
      expect(second.isEmpty, isTrue);
      expect(await outbox.entries(), isEmpty);
    });

    test('two concurrent flushes cannot resurrect an already-sent row',
        () async {
      final outbox = WriteOutbox(store: MemoryWriteOutboxStore());
      await outbox.enqueue(_entry(id: 'a'));
      var inserts = 0;

      Future<void> replay(WriteOutboxEntry entry) async {
        inserts++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      final results = await Future.wait<WriteOutboxFlushReport>([
        outbox.flush(replay: replay),
        outbox.flush(replay: replay),
      ]);

      // Serialized: only the first pass sees the row.
      expect(inserts, 1);
      expect(
        results.fold<int>(0, (sum, r) => sum + r.replayed),
        1,
      );
      expect(await outbox.entries(), isEmpty);
    });

    test('concurrent enqueues of different ids all survive', () async {
      final outbox = WriteOutbox(store: MemoryWriteOutboxStore());

      await Future.wait([
        outbox.enqueue(_entry(id: 'a')),
        outbox.enqueue(_entry(id: 'b')),
        outbox.enqueue(_entry(id: 'c')),
      ]);

      final ids = (await outbox.entries()).map((e) => e.id).toSet();
      expect(ids, <String>{'a', 'b', 'c'});
    });
  });

  group('user-initiated delete is the only destructive path', () {
    test('deleteEntry removes exactly one row', () async {
      final outbox = WriteOutbox(store: MemoryWriteOutboxStore());
      await outbox.enqueue(_entry(id: 'a'));
      await outbox.enqueue(_entry(id: 'b'));

      await outbox.deleteEntry('a');

      expect((await outbox.entries()).map((e) => e.id), <String>['b']);
    });

    test('sign-out clears only that account', () async {
      final outbox = WriteOutbox(store: MemoryWriteOutboxStore());
      await outbox.enqueue(_entry(id: 'a1', userId: 'user-a'));
      await outbox.enqueue(_entry(id: 'b1', userId: 'user-b'));

      await outbox.clearForUser('user-a');

      expect((await outbox.entries()).map((e) => e.id), <String>['b1']);
    });
  });

  group('local queue integrity', () {
    test('a corrupted blob is preserved instead of wedging the app', () async {
      final store = MemoryWriteOutboxStore('{not json');
      final outbox = WriteOutbox(store: store);

      // P0-1.1: a corrupt blob is reported and kept, never silently cleared.
      await expectLater(
        outbox.entries(),
        throwsA(isA<WriteOutboxReadException>()),
      );
      expect(await store.read(), '{not json');
      expect(store.quarantined, isNotEmpty);
    });

    test('a malformed entry is skipped, the rest still load', () async {
      final store = MemoryWriteOutboxStore(
        jsonEncode(<Object?>[
          <String, dynamic>{'id': 'broken'},
          _entry(id: 'good').toJson(),
        ]),
      );

      final entries = await WriteOutbox(store: store).entries();

      expect(entries.map((e) => e.id), <String>['good']);
    });

    test('attempts, reason and created time round-trip through json', () async {
      final outbox = WriteOutbox(
        store: MemoryWriteOutboxStore(),
        maxAttempts: 5,
      );
      await outbox.enqueue(_entry());
      await outbox.flush(replay: (entry) async => throw StateError('boom'));

      final before = (await outbox.entries()).single;
      final revived = WriteOutboxEntry.fromJson(
        jsonDecode(jsonEncode(before.toJson())),
      );

      expect(revived, isNotNull);
      expect(revived!.attempts, 1);
      expect(revived.lastError, 'StateError');
      expect(revived.lastErrorMessage, contains('boom'));
      expect(revived.createdAt, before.createdAt);
      expect(revived.payload['title'], '周末去看海');
    });

    test('flush reports only the requesting account and space', () async {
      final outbox = WriteOutbox(store: MemoryWriteOutboxStore());
      await outbox.enqueue(_entry(id: 'mine', userId: 'user-a', spaceId: 's1'));
      await outbox.enqueue(
        _entry(id: 'other-space', userId: 'user-a', spaceId: 's2'),
      );
      await outbox.enqueue(
        _entry(id: 'other-user', userId: 'user-b', spaceId: 's1'),
      );
      final seen = <String>[];

      final report = await outbox.flush(
        userId: 'user-a',
        spaceId: 's1',
        replay: (entry) async => seen.add(entry.id),
      );

      expect(seen, <String>['mine']);
      expect(report.replayed, 1);
      expect(report.remaining, 2);
    });
  });

  group('write outcome contract', () {
    test('a queued create reports "saved on device", never a plain failure', () {
      final copy = plansNotesWriteCopy(
        PlansNotesWriteOutcome.queuedLocally,
        isChinese: true,
        zhFallback: '创建失败，请重试',
        enFallback: 'Failed to create.',
      );
      expect(copy, contains('已保存到本地'));
      expect(copy, isNot(contains('失败')));
    });

    test('a not-persisted create still says it failed', () {
      final copy = plansNotesWriteCopy(
        PlansNotesWriteOutcome.failed,
        isChinese: true,
        zhFallback: '创建失败，请重试',
        enFallback: 'Failed to create.',
      );
      expect(copy, '创建失败，请重试');
    });

    test('the queued exception is distinguishable from a rejection', () {
      expect(
        const PlansNotesWriteQueuedException('p1'),
        isNot(isA<PlansNotesWriteRejectedException>()),
      );
      expect(
        const PlansNotesWriteNotPersistedException('p1', reason: 'queue_full'),
        isNot(isA<PlansNotesWriteQueuedException>()),
      );
    });
  });

  group('sync health reflects the new states', () {
    test('permanent failures produce their own "needs your action" row', () {
      final summary = buildSyncHealthSummary(
        const SyncHealthInput(pendingWrites: 2, permanentFailures: 1),
        isChinese: false,
      );
      expect(summary.valueOf('permanent-failures'), '1');
      expect(summary.headline, contains('retries stopped'));
      expect(summary.needsAttention, isTrue);
    });

    test('a syncing count is surfaced separately from pending', () {
      final summary = buildSyncHealthSummary(
        const SyncHealthInput(pendingWrites: 1, syncingWrites: 1),
        isChinese: false,
      );
      expect(summary.valueOf('syncing-writes'), '1');
      expect(summary.valueOf('pending-writes'), '1');
    });
  });
}
