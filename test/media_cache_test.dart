import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/data/media_cache.dart';
import 'package:between_us/data/signed_url_cache.dart';

class _FakeSigner {
  int calls = 0;

  Future<String> sign({
    required String bucket,
    required String objectPath,
    required int expiresInSeconds,
  }) async {
    calls++;
    return 'https://cdn.test/$bucket/$objectPath?token=$calls';
  }
}

class _FakeFetcher {
  _FakeFetcher({this.delay = Duration.zero});

  final Duration delay;

  /// Payload size of every fake download.
  static const int byteSize = 64;

  int calls = 0;
  int _active = 0;
  int maxActive = 0;
  final List<String> urls = <String>[];

  Future<Uint8List?> fetch({
    required String bucket,
    required String objectPath,
    required String signedUrl,
  }) async {
    calls++;
    urls.add(signedUrl);
    _active++;
    if (_active > maxActive) maxActive = _active;
    try {
      if (delay > Duration.zero) {
        await Future<void>.delayed(delay);
      }
      return Uint8List.fromList(List<int>.filled(byteSize, 0xAB));
    } finally {
      _active--;
    }
  }
}

/// A fetcher that always fails, typed explicitly so the future stays
/// `Future<Uint8List?>` rather than `Future<Never>`.
class _FailingFetcher {
  Future<Uint8List?> fetch({
    required String bucket,
    required String objectPath,
    required String signedUrl,
  }) async {
    throw const SocketException('offline');
  }
}

MediaCache _buildCache({
  MediaBytesStore? memory,
  MediaBytesStore? disk,
  _FakeFetcher? fetcher,
  _FakeSigner? signer,
  int maxConcurrentDownloads = 3,
}) {
  return MediaCache(
    memory: memory ?? MemoryLruMediaStore(),
    disk: disk ?? MemoryLruMediaStore(),
    signedUrls: SignedUrlCache(signer: (signer ?? _FakeSigner()).sign),
    fetcher: (fetcher ?? _FakeFetcher()).fetch,
    maxConcurrentDownloads: maxConcurrentDownloads,
  );
}

Uint8List _bytesOf(int size) =>
    Uint8List.fromList(List<int>.filled(size, 0x11));

Future<List<File>> _filesIn(Directory dir) async {
  final files = <File>[];
  if (!await dir.exists()) return files;
  await for (final entity in dir.list(recursive: true, followLinks: false)) {
    if (entity is File) files.add(entity);
  }
  return files;
}

Future<int> _totalSize(Iterable<File> files) async {
  var total = 0;
  for (final file in files) {
    total += await file.length();
  }
  return total;
}

void main() {
  group('Semaphore', () {
    test('never runs more than its width and drains every caller', () async {
      final semaphore = Semaphore(2);
      var active = 0;
      var peak = 0;
      final completed = <int>[];

      await Future.wait([
        for (var i = 0; i < 6; i++)
          semaphore.run(() async {
            active++;
            if (active > peak) peak = active;
            await Future<void>.delayed(const Duration(milliseconds: 5));
            completed.add(i);
            active--;
          }),
      ]);

      expect(peak, 2);
      expect(completed, hasLength(6));
      expect(semaphore.active, 0);
      expect(semaphore.pending, 0);
    });

    test('a failing task still releases its slot', () async {
      final semaphore = Semaphore(1);

      await expectLater(
        semaphore.run(() async => throw StateError('boom')),
        throwsA(isA<StateError>()),
      );

      expect(semaphore.active, 0);
      expect(await semaphore.run(() async => 7), 7);
    });
  });

  group('MemoryLruMediaStore', () {
    test(
      'evicts the least recently used entry to respect the byte budget',
      () async {
        final store = MemoryLruMediaStore(maxBytes: 300, maxEntries: 10);

        await store.write('k/a', _bytesOf(100));
        await store.write('k/b', _bytesOf(100));
        await store.write('k/c', _bytesOf(100));
        // Touch "a" so "b" becomes the least recently used entry.
        expect(await store.read('k/a'), isNotNull);

        await store.write('k/d', _bytesOf(100));

        expect(await store.read('k/b'), isNull);
        expect(await store.read('k/a'), isNotNull);
        expect(await store.read('k/c'), isNotNull);
        expect(await store.read('k/d'), isNotNull);
        expect(store.length, 3);
        expect(store.bytes, lessThanOrEqualTo(300));
      },
    );

    test('never caches a single entry bigger than the whole budget', () async {
      final store = MemoryLruMediaStore(maxBytes: 100, maxEntries: 10);

      await store.write('k/huge', _bytesOf(200));

      expect(await store.read('k/huge'), isNull);
      expect(store.bytes, 0);
    });

    test('re-writing the same key does not double count its bytes', () async {
      final store = MemoryLruMediaStore(maxBytes: 1000, maxEntries: 10);

      await store.write('k/a', _bytesOf(100));
      await store.write('k/a', _bytesOf(120));

      expect(store.length, 1);
      expect(store.bytes, 120);
    });

    test('purgePrefix only drops the matching space', () async {
      final store = MemoryLruMediaStore();

      await store.write('note-images/space1/a.jpg', _bytesOf(10));
      await store.write('note-images/space2/b.jpg', _bytesOf(10));

      await store.purgePrefix('note-images/space1/');

      expect(await store.read('note-images/space1/a.jpg'), isNull);
      expect(await store.read('note-images/space2/b.jpg'), isNotNull);
      expect(store.bytes, 10);
    });
  });

  group('MediaCache', () {
    test(
      'serves repeated reads from memory without downloading again',
      () async {
        final fetcher = _FakeFetcher();
        final cache = _buildCache(fetcher: fetcher);

        final first = await cache.bytes(
          bucket: 'note-images',
          objectPath: 'spaces/one/a.jpg',
        );
        final second = await cache.bytes(
          bucket: 'note-images',
          objectPath: 'spaces/one/a.jpg',
        );

        expect(first, isNotNull);
        expect(fetcher.calls, 1);
        expect(listEquals(first, second), isTrue);
      },
    );

    test('falls back to the disk layer when memory is cold', () async {
      final disk = MemoryLruMediaStore();
      final warm = _FakeFetcher();
      await _buildCache(
        fetcher: warm,
        disk: disk,
      ).bytes(bucket: 'note-images', objectPath: 'spaces/one/a.jpg');
      expect(warm.calls, 1);

      final cold = _FakeFetcher();
      final cache = _buildCache(fetcher: cold, disk: disk);

      final fromDisk = await cache.bytes(
        bucket: 'note-images',
        objectPath: 'spaces/one/a.jpg',
      );
      expect(fromDisk, isNotNull);
      expect(cold.calls, 0);

      // The disk hit re-populates memory, so the next read is local too.
      await cache.bytes(bucket: 'note-images', objectPath: 'spaces/one/a.jpg');
      expect(cold.calls, 0);
    });

    test(
      'bytesAll keeps every download inside the concurrency bound',
      () async {
        final fetcher = _FakeFetcher(delay: const Duration(milliseconds: 15));
        final cache = _buildCache(fetcher: fetcher, maxConcurrentDownloads: 3);

        final results = await cache.bytesAll(
          bucket: 'note-images',
          objectPaths: [for (var i = 0; i < 8; i++) 'spaces/one/$i.jpg'],
        );

        expect(results, hasLength(8));
        expect(results.whereType<Uint8List>(), hasLength(8));
        expect(fetcher.calls, 8);
        expect(fetcher.maxActive, lessThanOrEqualTo(3));
        expect(fetcher.maxActive, greaterThan(1));
      },
    );

    test('invalidate and forceRefresh both trigger a fresh download', () async {
      final fetcher = _FakeFetcher();
      final cache = _buildCache(fetcher: fetcher);

      await cache.bytes(
        bucket: 'couple-covers',
        objectPath: 'spaces/one/a.jpg',
      );
      await cache.invalidate(
        bucket: 'couple-covers',
        objectPath: 'spaces/one/a.jpg',
      );
      await cache.bytes(
        bucket: 'couple-covers',
        objectPath: 'spaces/one/a.jpg',
      );
      expect(fetcher.calls, 2);

      await cache.bytes(
        bucket: 'couple-covers',
        objectPath: 'spaces/one/a.jpg',
        forceRefresh: true,
      );
      expect(fetcher.calls, 3);
    });

    test('purgeSpace leaves other spaces cached', () async {
      final fetcher = _FakeFetcher();
      final cache = _buildCache(fetcher: fetcher);

      await cache.bytes(bucket: 'note-images', objectPath: 'spaces/one/a.jpg');
      await cache.bytes(bucket: 'note-images', objectPath: 'spaces/two/b.jpg');
      expect(fetcher.calls, 2);

      await cache.purgeSpace(bucket: 'note-images', spaceId: 'spaces/one');

      await cache.bytes(bucket: 'note-images', objectPath: 'spaces/one/a.jpg');
      expect(fetcher.calls, 3);
      await cache.bytes(bucket: 'note-images', objectPath: 'spaces/two/b.jpg');
      expect(fetcher.calls, 3);
    });

    test('purgeAll forces every later read to download again', () async {
      final fetcher = _FakeFetcher();
      final cache = _buildCache(fetcher: fetcher);

      await cache.bytesAll(
        bucket: 'note-images',
        objectPaths: ['spaces/one/a.jpg', 'spaces/one/b.jpg'],
      );
      await cache.purgeAll();
      await cache.bytesAll(
        bucket: 'note-images',
        objectPaths: ['spaces/one/a.jpg', 'spaces/one/b.jpg'],
      );

      expect(fetcher.calls, 4);
    });

    test('a failed download is reported as null and not cached', () async {
      final cache = MediaCache(
        memory: MemoryLruMediaStore(),
        disk: MemoryLruMediaStore(),
        signedUrls: SignedUrlCache(signer: _FakeSigner().sign),
        fetcher: _FailingFetcher().fetch,
      );

      expect(
        await cache.bytes(
          bucket: 'note-images',
          objectPath: 'spaces/one/a.jpg',
        ),
        isNull,
      );
    });

    test('clearDecodedCache empties the painting image cache', () {
      final cache = _buildCache();

      cache.clearDecodedCache();

      expect(PaintingBinding.instance.imageCache.currentSize, 0);
    });
  });

  group('FileMediaBytesStore', () {
    late Directory root;
    late Directory cacheDir;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('between_us_media_test_');
      cacheDir = Directory('${root.path}/media_cache');
    });

    tearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    FileMediaBytesStore buildStore({
      int maxTotalBytes = 200 * 1024 * 1024,
      bool Function(Uint8List bytes)? isComplete,
    }) {
      return FileMediaBytesStore(
        directoryProvider: () async => cacheDir,
        maxTotalBytes: maxTotalBytes,
        isComplete: isComplete ?? (bytes) => bytes.isNotEmpty,
      );
    }

    test('round-trips bytes and leaves no temporary file behind', () async {
      final store = buildStore();
      final payload = _bytesOf(40);

      await store.write('note-images/spaces/one/a.jpg', payload);

      final read = await store.read('note-images/spaces/one/a.jpg');
      expect(read, isNotNull);
      expect(listEquals(read, payload), isTrue);

      final files = await _filesIn(cacheDir);
      expect(files, hasLength(1));
      expect(files.single.path.endsWith('.tmp'), isFalse);
    });

    test('rejects and deletes an incomplete file on read', () async {
      final writer = buildStore();
      await writer.write('note-images/spaces/one/a.jpg', _bytesOf(40));
      expect(await _filesIn(cacheDir), hasLength(1));

      final strict = buildStore(isComplete: (_) => false);
      expect(await strict.read('note-images/spaces/one/a.jpg'), isNull);
      expect(await _filesIn(cacheDir), isEmpty);
    });

    test('prunes the oldest files back under the byte budget', () async {
      final store = buildStore(maxTotalBytes: 300);

      await store.write('note-images/spaces/one/first.jpg', _bytesOf(120));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await store.write('note-images/spaces/one/second.jpg', _bytesOf(120));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await store.write('note-images/spaces/one/third.jpg', _bytesOf(120));

      await store.pruneToBudget();

      final files = await _filesIn(cacheDir);
      expect(await _totalSize(files), lessThanOrEqualTo(300));
      expect(
        await store.read('note-images/spaces/one/first.jpg'),
        isNull,
        reason: 'the oldest file is the one pruned',
      );
      expect(await store.read('note-images/spaces/one/third.jpg'), isNotNull);
    });

    test('purgePrefix only removes the matching space', () async {
      final store = buildStore();

      await store.write('note-images/spaces/one/a.jpg', _bytesOf(10));
      await store.write('note-images/spaces/two/b.jpg', _bytesOf(10));

      await store.purgePrefix('note-images/spaces/one/');

      expect(await store.read('note-images/spaces/one/a.jpg'), isNull);
      expect(await store.read('note-images/spaces/two/b.jpg'), isNotNull);
    });

    test('purgeAll removes every cached file', () async {
      final store = buildStore();

      await store.write('note-images/spaces/one/a.jpg', _bytesOf(10));
      await store.write('couple-covers/spaces/one/b.jpg', _bytesOf(10));

      await store.purgeAll();

      expect(await _filesIn(cacheDir), isEmpty);
    });

    test('works end to end behind MediaCache', () async {
      final fetcher = _FakeFetcher();
      final cache = _buildCache(disk: buildStore(), fetcher: fetcher);

      final first = await cache.bytes(
        bucket: 'note-images',
        objectPath: 'spaces/one/a.jpg',
      );
      expect(first, isNotNull);
      expect(fetcher.calls, 1);

      // A cold memory layer still finds the bytes on disk.
      final cold = _FakeFetcher();
      final second = await _buildCache(
        disk: buildStore(),
        fetcher: cold,
      ).bytes(bucket: 'note-images', objectPath: 'spaces/one/a.jpg');

      expect(second, isNotNull);
      expect(cold.calls, 0);
    });
  });
}
