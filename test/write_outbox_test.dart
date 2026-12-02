import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/data/write_outbox.dart';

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

void main() {
  group('WriteOutbox persistence', () {
    test('a queued write survives a new instance', () async {
      final store = MemoryWriteOutboxStore();
      await WriteOutbox(store: store).enqueue(_entry());

      final reloaded = WriteOutbox(store: store);
      final entries = await reloaded.entries();
      expect(entries, hasLength(1));
      expect(entries.single.id, 'plan-1');
      expect(entries.single.table, 'plans');
      expect(entries.single.payload['title'], '周末去看海');
      expect(await reloaded.pendingCount(), 1);
    });

    test('re-queuing the same id replaces instead of duplicating', () async {
      final outbox = WriteOutbox(store: MemoryWriteOutboxStore());
      await outbox.enqueue(_entry(payload: <String, dynamic>{'id': 'plan-1'}));
      await outbox.enqueue(
        _entry(
          payload: <String, dynamic>{
            'id': 'plan-1',
            'title': '改过的标题',
          },
        ),
      );

      final entries = await outbox.entries();
      expect(entries, hasLength(1));
      expect(entries.single.payload['title'], '改过的标题');
    });

    test('the queue refuses new writes at capacity and keeps every old row',
        () async {
      final outbox = WriteOutbox(store: MemoryWriteOutboxStore(), maxEntries: 2);
      await outbox.enqueue(_entry(id: 'a'));
      await outbox.enqueue(_entry(id: 'b'));
      final result = await outbox.enqueue(_entry(id: 'c'));

      expect(result, WriteOutboxEnqueueResult.queueFull);
      final ids = (await outbox.entries()).map((entry) => entry.id).toList();
      // Nothing was evicted: the previous silent "drop the oldest" is gone.
      expect(ids, <String>['a', 'b']);
    });

    test('a corrupted blob is preserved and reported, never cleared', () async {
      final store = MemoryWriteOutboxStore('{not json');
      final outbox = WriteOutbox(store: store);

      // P0-1.1: unreadable bytes are not a licence to wipe the queue.
      await expectLater(
        outbox.entries(),
        throwsA(isA<WriteOutboxReadException>()),
      );
      expect(await store.read(), '{not json');
      expect(store.quarantined, hasLength(1));
    });
  });

  group('WriteOutbox.flush', () {
    test('replayed writes are removed from the queue', () async {
      final outbox = WriteOutbox(store: MemoryWriteOutboxStore());
      await outbox.enqueue(_entry(id: 'a'));
      await outbox.enqueue(_entry(id: 'b'));
      final seen = <String>[];

      final report = await outbox.flush(
        replay: (entry) async => seen.add(entry.id),
      );

      expect(seen, <String>['a', 'b']);
      expect(report.replayed, 2);
      expect(report.failed, 0);
      expect(report.remaining, 0);
      expect(await outbox.entries(), isEmpty);
    });

    test('a failing replay stays queued with an attempt counter', () async {
      final outbox = WriteOutbox(
        store: MemoryWriteOutboxStore(),
        maxAttempts: 3,
        baseBackoff: Duration.zero,
        maxBackoff: Duration.zero,
      );
      await outbox.enqueue(_entry());

      final report = await outbox.flush(
        replay: (entry) async => throw StateError('still offline'),
      );

      expect(report.replayed, 0);
      expect(report.failed, 1);
      expect(report.remaining, 1);
      final entries = await outbox.entries();
      expect(entries.single.attempts, 1);
      expect(entries.single.lastError, 'StateError');
    });

    test('an entry becomes a permanent failure after maxAttempts, never lost',
        () async {
      final outbox = WriteOutbox(
        store: MemoryWriteOutboxStore(),
        maxAttempts: 2,
        baseBackoff: Duration.zero,
        maxBackoff: Duration.zero,
      );
      await outbox.enqueue(_entry());
      Future<void> failing(WriteOutboxEntry entry) async =>
          throw StateError('offline');

      await outbox.flush(replay: failing);
      final second = await outbox.flush(replay: failing);

      expect(second.permanent, 1);
      expect(second.remaining, 1);
      final entries = await outbox.entries();
      // The user's text is still on disk, flagged for manual handling.
      expect(entries, hasLength(1));
      expect(entries.single.status, WriteOutboxEntryStatus.permanentFailure);
      expect(entries.single.payload['title'], '周末去看海');
    });

    test('flush only replays the requesting account and space', () async {
      final outbox = WriteOutbox(store: MemoryWriteOutboxStore());
      await outbox.enqueue(_entry(id: 'mine', userId: 'user-a', spaceId: 's1'));
      await outbox.enqueue(_entry(id: 'other-space', userId: 'user-a', spaceId: 's2'));
      await outbox.enqueue(_entry(id: 'other-user', userId: 'user-b', spaceId: 's1'));
      final seen = <String>[];

      final report = await outbox.flush(
        userId: 'user-a',
        spaceId: 's1',
        replay: (entry) async => seen.add(entry.id),
      );

      expect(seen, <String>['mine']);
      expect(report.replayed, 1);
      expect(report.remaining, 2);
      expect(await outbox.pendingCount(userId: 'user-b'), 1);
    });

    test('a flush with nothing queued is a no-op', () async {
      final outbox = WriteOutbox(store: MemoryWriteOutboxStore());
      var calls = 0;

      final report = await outbox.flush(replay: (entry) async => calls++);

      expect(calls, 0);
      expect(report.isEmpty, isTrue);
      expect(report.remaining, 0);
    });
  });

  group('WriteOutbox sign-out hygiene', () {
    test('clearForUser only drops that account', () async {
      final outbox = WriteOutbox(store: MemoryWriteOutboxStore());
      await outbox.enqueue(_entry(id: 'a1', userId: 'user-a'));
      await outbox.enqueue(_entry(id: 'b1', userId: 'user-b'));

      await outbox.clearForUser('user-a');

      final ids = (await outbox.entries()).map((entry) => entry.id).toList();
      expect(ids, <String>['b1']);
    });

    test('an entry round-trips through json with attempts and lastError', () async {
      final outbox = WriteOutbox(store: MemoryWriteOutboxStore());
      await outbox.enqueue(_entry());
      // One failed replay stamps attempts/lastError, which must survive a reload.
      final attempt = await outbox.flush(
        replay: (entry) async => throw StateError('offline'),
        maxBatchSize: 1,
      );
      expect(attempt.failed, 1);

      final before = (await outbox.entries()).single;
      final revived = WriteOutboxEntry.fromJson(
        jsonDecode(jsonEncode(before.toJson())),
      );

      expect(revived, isNotNull);
      expect(revived!.id, before.id);
      expect(revived.table, before.table);
      expect(revived.userId, 'user-a');
      expect(revived.spaceId, 'space-1');
      expect(revived.attempts, 1);
      expect(revived.lastError, 'StateError');
      expect(revived.payload['title'], '周末去看海');
    });

    test('a malformed entry is skipped, the rest still load', () async {
      final store = MemoryWriteOutboxStore(
        jsonEncode(<Object?>[
          <String, dynamic>{'id': 'broken'},
          _entry(id: 'good').toJson(),
        ]),
      );

      final entries = await WriteOutbox(store: store).entries();

      expect(entries.map((entry) => entry.id), <String>['good']);
    });
  });
}
