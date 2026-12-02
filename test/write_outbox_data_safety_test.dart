import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/data/write_outbox.dart';

WriteOutboxEntry _entry({
  String id = 'plan-1',
  String userId = 'user-a',
  String spaceId = 'space-1',
  String title = '周末去看海',
}) {
  return WriteOutboxEntry(
    id: id,
    table: 'plans',
    userId: userId,
    spaceId: spaceId,
    payload: <String, dynamic>{'id': id, 'title': title},
    createdAt: DateTime.utc(2026, 12, 2),
  );
}

/// Seeds [store] with two real pending entries and returns the exact bytes so a
/// test can prove they were not touched.
Future<String> _seedTwo(MemoryWriteOutboxStore store) async {
  final outbox = WriteOutbox(store: store);
  await outbox.enqueue(_entry(id: 'keep-1', title: '第一条未发送'));
  await outbox.enqueue(_entry(id: 'keep-2', title: '第二条未发送'));
  return store.blob!;
}

void main() {
  group('DEF-1 · read failure must never be treated as an empty queue', () {
    test('enqueue does not overwrite the queue when the read fails', () async {
      final store = MemoryWriteOutboxStore();
      final blobBefore = await _seedTwo(store);
      final outbox = WriteOutbox(store: store);

      store.failRead = true;
      final result = await outbox.enqueue(_entry(id: 'new-1'));
      store.failRead = false;

      // 1. The caller is told nothing was saved.
      expect(result, WriteOutboxEnqueueResult.storageFailed);
      // 2. The stored bytes are byte-for-byte unchanged.
      expect(store.blob, blobBefore);
      // 3. The original texts are still readable.
      final entries = await outbox.entries();
      expect(entries.map((e) => e.id), <String>['keep-1', 'keep-2']);
      expect(entries.first.payload['title'], '第一条未发送');
    });

    test('flush aborts without writing when the read fails', () async {
      final store = MemoryWriteOutboxStore();
      final blobBefore = await _seedTwo(store);
      final outbox = WriteOutbox(store: store);

      store.failRead = true;
      var replayCalls = 0;
      final report = await outbox.flush(
        replay: (entry) async => replayCalls++,
      );
      store.failRead = false;

      expect(report.readFailed, isTrue);
      expect(replayCalls, 0);
      expect(store.blob, blobBefore);
      expect(await outbox.pendingCount(), 2);
    });

    test('deleteEntry does not delete anything when the read fails', () async {
      final store = MemoryWriteOutboxStore();
      final blobBefore = await _seedTwo(store);
      final outbox = WriteOutbox(store: store);

      store.failRead = true;
      await outbox.deleteEntry('keep-1');
      store.failRead = false;

      expect(store.blob, blobBefore);
      expect(
        (await outbox.entries()).map((e) => e.id),
        <String>['keep-1', 'keep-2'],
      );
    });

    test('resetAttempts reports failure and keeps the queue', () async {
      final store = MemoryWriteOutboxStore();
      final blobBefore = await _seedTwo(store);
      final outbox = WriteOutbox(store: store);

      store.failRead = true;
      final rearmed = await outbox.resetAttempts('keep-1');
      store.failRead = false;

      expect(rearmed, isFalse);
      expect(store.blob, blobBefore);
      expect(await outbox.pendingCount(), 2);
    });

    test('resetAllPermanentFailures reports 0 and keeps the queue', () async {
      final store = MemoryWriteOutboxStore();
      final blobBefore = await _seedTwo(store);
      final outbox = WriteOutbox(store: store);

      store.failRead = true;
      final changed = await outbox.resetAllPermanentFailures();
      store.failRead = false;

      expect(changed, 0);
      expect(store.blob, blobBefore);
      expect(await outbox.pendingCount(), 2);
    });

    test('discardAllForUser refuses to act on an unreadable queue', () async {
      final store = MemoryWriteOutboxStore();
      final blobBefore = await _seedTwo(store);
      final outbox = WriteOutbox(store: store);

      store.failRead = true;
      final ok = await outbox.discardAllForUser('user-a');
      store.failRead = false;

      expect(ok, isFalse);
      expect(store.blob, blobBefore);
      expect(await outbox.pendingCount(userId: 'user-a'), 2);
    });

    test('entries() throws instead of returning an empty list', () async {
      final store = MemoryWriteOutboxStore();
      await _seedTwo(store);
      final outbox = WriteOutbox(store: store);

      store.failRead = true;
      await expectLater(
        outbox.entries(),
        throwsA(isA<WriteOutboxReadException>()),
      );
      store.failRead = false;
    });

    test('tryEntries returns null (not empty) on read failure', () async {
      final store = MemoryWriteOutboxStore();
      await _seedTwo(store);
      final outbox = WriteOutbox(store: store);

      store.failRead = true;
      expect(await outbox.tryEntries(), isNull);
      store.failRead = false;
      expect(await outbox.tryEntries(), hasLength(2));
    });

    test('the queue is intact on the next successful read', () async {
      final store = MemoryWriteOutboxStore();
      final blobBefore = await _seedTwo(store);
      final outbox = WriteOutbox(store: store);

      store.failRead = true;
      await outbox.enqueue(_entry(id: 'new-1'));
      store.failRead = false;

      // Recovery: normal operation resumes with the original data plus nothing.
      expect(store.blob, blobBefore);
      final result = await outbox.enqueue(_entry(id: 'new-2'));
      expect(result, WriteOutboxEnqueueResult.enqueued);
      expect(
        (await outbox.entries()).map((e) => e.id),
        <String>['keep-1', 'keep-2', 'new-2'],
      );
    });
  });

  group('DEF-1 · corruption is preserved, not cleared', () {
    test('unparseable JSON keeps the raw bytes and reports failure', () async {
      final store = MemoryWriteOutboxStore('{this is not json');
      final outbox = WriteOutbox(store: store);

      expect(await outbox.tryEntries(), isNull);
      await expectLater(
        outbox.entries(),
        throwsA(isA<WriteOutboxReadException>()),
      );
      // The live blob was NOT replaced with "[]".
      expect(store.blob, '{this is not json');
      // And the exact bytes were handed to the quarantine store.
      expect(store.quarantined, hasLength(1));
      expect(store.quarantined.single.raw, '{this is not json');
      expect(store.quarantined.single.reason, 'json_decode_failed');
    });

    test('a non-list payload keeps the raw bytes', () async {
      final store = MemoryWriteOutboxStore('{"rows":[]}');
      final outbox = WriteOutbox(store: store);

      expect(await outbox.tryEntries(), isNull);
      expect(store.blob, '{"rows":[]}');
      expect(store.quarantined.single.reason, 'not_a_list');
    });

    test('partial corruption salvages valid rows and preserves the blob',
        () async {
      final valid = _entry(id: 'good').toJson();
      final raw = jsonEncode(<Object?>[
        <String, dynamic>{'id': 'broken'},
        valid,
      ]);
      final store = MemoryWriteOutboxStore(raw);
      final outbox = WriteOutbox(store: store);

      final entries = await outbox.entries();

      expect(entries.map((e) => e.id), <String>['good']);
      // The original blob is still there and quarantined for recovery.
      expect(store.blob, raw);
      expect(store.quarantined.single.reason, 'partial_corruption:1');
    });

    test('a genuinely empty store reads as an empty queue, not a failure',
        () async {
      final store = MemoryWriteOutboxStore();
      final outbox = WriteOutbox(store: store);

      expect(await outbox.tryEntries(), isEmpty);
      expect(await outbox.entries(), isEmpty);
      expect(store.quarantined, isEmpty);
      // An empty queue still accepts the first write.
      expect(
        await outbox.enqueue(_entry()),
        WriteOutboxEnqueueResult.enqueued,
      );
    });
  });

  group('DEF-1 · write failure is never reported as success', () {
    test('failing store yields storageFailed and nothing is claimed', () async {
      final outbox = WriteOutbox(store: FailingWriteOutboxStore());

      final result = await outbox.enqueue(_entry());

      expect(result, WriteOutboxEnqueueResult.storageFailed);
    });

    test('flush surfaces a persist failure instead of swallowing it', () async {
      final store = _FailWritesAfterSeedStore();
      final outbox = WriteOutbox(store: store);
      await outbox.enqueue(_entry(id: 'a'));
      // From here the bookkeeping write cannot land.
      store.failWrites = true;

      final report = await outbox.flush(
        replay: (entry) async => throw StateError('offline'),
      );

      // The attempt bookkeeping could not be written; the report says so.
      expect(report.persistFailed, greaterThan(0));
      expect(report.isEmpty, isFalse);
    });
  });

  group('DEF-2 · sign-out keeps unsent data', () {
    test('entries survive a plain sign-out (no destructive call)', () async {
      final store = MemoryWriteOutboxStore();
      final blobBefore = await _seedTwo(store);
      final outbox = WriteOutbox(store: store);

      // A sign-out must not touch the outbox. Simulate "the app only clears
      // session state": no call into the outbox at all.
      expect(store.blob, blobBefore);
      expect(await outbox.pendingCount(userId: 'user-a'), 2);
    });

    test('another account cannot read or flush the first account rows',
        () async {
      final store = MemoryWriteOutboxStore();
      final outbox = WriteOutbox(store: store);
      await outbox.enqueue(_entry(id: 'a-1', userId: 'user-a'));
      await outbox.enqueue(_entry(id: 'b-1', userId: 'user-b'));

      final sent = <String>[];
      final report = await outbox.flush(
        userId: 'user-b',
        replay: (entry) async => sent.add(entry.id),
      );

      expect(sent, <String>['b-1']);
      expect(report.replayed, 1);
      // A's row is untouched and still pending.
      expect(await outbox.pendingCount(userId: 'user-a'), 1);
    });

    test('the original account recovers its rows after signing back in',
        () async {
      final store = MemoryWriteOutboxStore();
      final outbox = WriteOutbox(store: store);
      await outbox.enqueue(_entry(id: 'a-1', userId: 'user-a'));

      // Sign out (no outbox call), then a different user uses the device.
      await outbox.enqueue(_entry(id: 'b-1', userId: 'user-b'));
      await outbox.flush(
        userId: 'user-b',
        replay: (entry) async {},
      );

      // A signs back in on a fresh process instance.
      final revived = WriteOutbox(store: store);
      final sent = <String>[];
      final report = await revived.flush(
        userId: 'user-a',
        replay: (entry) async => sent.add(entry.id),
      );

      expect(sent, <String>['a-1']);
      expect(report.replayed, 1);
      expect(await revived.entries(), isEmpty);
    });

    test('an explicit discard is separate and still works', () async {
      final store = MemoryWriteOutboxStore();
      final outbox = WriteOutbox(store: store);
      await outbox.enqueue(_entry(id: 'a-1', userId: 'user-a'));
      await outbox.enqueue(_entry(id: 'b-1', userId: 'user-b'));

      final ok = await outbox.discardAllForUser('user-a');

      expect(ok, isTrue);
      expect((await outbox.entries()).map((e) => e.id), <String>['b-1']);
    });

    test('an error during sign-out cannot delete the outbox', () async {
      final store = MemoryWriteOutboxStore();
      final blobBefore = await _seedTwo(store);
      final outbox = WriteOutbox(store: store);

      // Even if a caller wrongly tries a destructive discard while the queue
      // is unreadable, the bytes must survive.
      store.failRead = true;
      await outbox.discardAllForUser('user-a');
      await outbox.clearForUser('user-a');
      store.failRead = false;

      expect(store.blob, blobBefore);
      expect(await outbox.pendingCount(userId: 'user-a'), 2);
    });
  });
}

/// Writes succeed during setup, then fail during the flush bookkeeping.
class _FailWritesAfterSeedStore implements WriteOutboxStore {
  String? _value;
  bool failWrites = false;

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String value) async {
    if (failWrites) throw StateError('disk full');
    _value = value;
  }
}
