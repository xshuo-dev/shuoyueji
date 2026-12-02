import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/data/cover_upload_queue.dart';
import 'package:between_us/features/home/home_cover.dart';

CoverUploadTask _task(String id, {int attempts = 0}) => CoverUploadTask(
      clientRequestId: id,
      coupleSpaceId: 'space-1',
      type: CoverImageType.png,
      createdAt: DateTime.utc(2026, 10, 23, 12),
      attempts: attempts,
    );

void main() {
  group('CoverUploadTask serialization', () {
    test('round-trips through json', () {
      final task = _task('req-1', attempts: 3);
      final restored = CoverUploadTask.fromJson(task.toJson());
      expect(restored, isNotNull);
      expect(restored!.clientRequestId, 'req-1');
      expect(restored.coupleSpaceId, 'space-1');
      expect(restored.type, CoverImageType.png);
      expect(restored.attempts, 3);
      expect(restored.createdAt, DateTime.utc(2026, 10, 23, 12));
    });

    test('rejects malformed entries instead of crashing a load', () {
      expect(CoverUploadTask.fromJson(null), isNull);
      expect(CoverUploadTask.fromJson({}), isNull);
      expect(
        CoverUploadTask.fromJson({'client_request_id': 'x'}),
        isNull,
      );
    });
  });

  group('MemoryCoverUploadQueueStore', () {
    test('persists tasks per space in order', () async {
      final store = MemoryCoverUploadQueueStore();
      await store.save('space-1', [_task('a'), _task('b')]);
      await store.save('space-2', [_task('c')]);

      final loaded = await store.load('space-1');
      expect(loaded.map((t) => t.clientRequestId), ['a', 'b']);
      expect((await store.load('space-2')).single.clientRequestId, 'c');
      expect(await store.load('unknown'), isEmpty);
    });

    test('stores task bytes separately from the queue listing', () async {
      final store = MemoryCoverUploadQueueStore();
      final task = _task('a');
      await store.writeTaskBytes(task, Uint8List.fromList([9, 8, 7]));

      expect(await store.readTaskBytes(task), [9, 8, 7]);
      await store.removeTaskBytes(task);
      expect(await store.readTaskBytes(task), isNull);
    });

    test('purgeSpace clears that space only', () async {
      final store = MemoryCoverUploadQueueStore();
      final a = _task('a');
      final b = _task('b');
      await store.save('space-1', [a]);
      await store.writeTaskBytes(a, Uint8List.fromList([1]));
      await store.save('space-2', [b]);
      await store.writeTaskBytes(b, Uint8List.fromList([2]));

      await store.purgeSpace('space-1');

      expect(await store.load('space-1'), isEmpty);
      expect(await store.readTaskBytes(a), isNull);
      expect((await store.load('space-2')).single.clientRequestId, 'b');
      expect(await store.readTaskBytes(b), [2]);
    });

    test('purgeAll clears every space', () async {
      final store = MemoryCoverUploadQueueStore();
      await store.save('space-1', [_task('a')]);
      await store.save('space-2', [_task('b')]);

      await store.purgeAll();

      expect(await store.load('space-1'), isEmpty);
      expect(await store.load('space-2'), isEmpty);
    });
  });

  group('FileCoverUploadQueueStore', () {
    test('survives a fresh instance (process restart)', () async {
      final dir = await Directory.systemTemp.createTemp('cover_queue_test');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });

      final first = FileCoverUploadQueueStore(directoryProvider: () async => dir);
      final task = _task('persist-me', attempts: 2);
      await first.writeTaskBytes(task, Uint8List.fromList([1, 2, 3, 4]));
      await first.save('space-1', [task]);

      final second = FileCoverUploadQueueStore(directoryProvider: () async => dir);
      final loaded = await second.load('space-1');
      expect(loaded, hasLength(1));
      expect(loaded.single.clientRequestId, 'persist-me');
      expect(loaded.single.attempts, 2);
      expect(await second.readTaskBytes(loaded.single), [1, 2, 3, 4]);

      await second.removeTaskBytes(loaded.single);
      await second.save('space-1', []);
      expect(await second.load('space-1'), isEmpty);
      expect(await second.readTaskBytes(loaded.single), isNull);
    });
  });
}
