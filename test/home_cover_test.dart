import 'dart:io';
import 'dart:typed_data';

import 'package:between_us/data/home_cover_cache.dart';
import 'package:between_us/features/home/home_cover.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _jpegBytes([int padding = 0]) {
  final header = <int>[0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46];
  return Uint8List.fromList([...header, ...List<int>.filled(padding, 0)]);
}

Uint8List _pngBytes() => Uint8List.fromList(<int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
]);

Uint8List _completePngBytes() => Uint8List.fromList(<int>[
  ..._pngBytes(),
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

Uint8List _webpBytes() => Uint8List.fromList(<int>[
  0x52,
  0x49,
  0x46,
  0x46,
  0x24,
  0x00,
  0x00,
  0x00,
  0x57,
  0x45,
  0x42,
  0x50,
]);

void main() {
  group('sniffCoverImageType', () {
    test('recognizes jpeg, png and webp magic bytes', () {
      expect(sniffCoverImageType(_jpegBytes()), CoverImageType.jpeg);
      expect(sniffCoverImageType(_pngBytes()), CoverImageType.png);
      expect(sniffCoverImageType(_webpBytes()), CoverImageType.webp);
    });

    test('returns null for bytes the bucket would reject', () {
      expect(
        sniffCoverImageType(Uint8List.fromList('not an image'.codeUnits)),
        isNull,
      );
      expect(sniffCoverImageType(Uint8List(0)), isNull);
      expect(
        sniffCoverImageType(Uint8List.fromList(<int>[0xFF, 0xD8])),
        isNull,
      );
    });
  });

  group('validateHomeCoverUpload', () {
    test('rejects an empty selection', () {
      expect(validateHomeCoverUpload(Uint8List(0)), CoverUploadRejection.empty);
    });

    test('rejects anything above the 8 MB bucket limit', () {
      final tooBig = _jpegBytes(maxHomeCoverBytes);
      expect(tooBig.length, greaterThan(maxHomeCoverBytes));
      expect(validateHomeCoverUpload(tooBig), CoverUploadRejection.tooLarge);
    });

    test('accepts a file exactly at the limit', () {
      expect(
        validateHomeCoverUpload(_jpegBytes(maxHomeCoverBytes - 8)),
        isNull,
      );
    });

    test('rejects a non-image payload', () {
      expect(
        validateHomeCoverUpload(Uint8List.fromList('hello'.codeUnits)),
        CoverUploadRejection.unsupportedType,
      );
    });

    test('accepts a small jpeg', () {
      expect(validateHomeCoverUpload(_jpegBytes(32)), isNull);
    });
  });

  group('homeCoverObjectPath', () {
    test('lays out space, uploader and a fresh random id', () {
      expect(
        homeCoverObjectPath(
          coupleSpaceId: 'space-1',
          uploaderId: 'user-1',
          coverId: 'cover-1',
          type: CoverImageType.jpeg,
        ),
        'space-1/user-1/cover-1.jpg',
      );
    });

    test('maps each image type to the extension the bucket accepts', () {
      expect(homeCoverExtension(CoverImageType.jpeg), 'jpg');
      expect(homeCoverExtension(CoverImageType.png), 'png');
      expect(homeCoverExtension(CoverImageType.webp), 'webp');
    });
  });

  group('coupleCoverFromRow', () {
    test('parses the metadata row returned by the RPC', () {
      final cover = coupleCoverFromRow(<String, dynamic>{
        'couple_space_id': 'space-1',
        'object_path': 'space-1/user-1/cover-1.jpg',
        'version': 7,
        'updated_by': 'user-1',
        'updated_at': '2026-10-23T12:00:00.000Z',
      });

      expect(cover, isNotNull);
      expect(cover!.objectPath, 'space-1/user-1/cover-1.jpg');
      expect(cover.version, 7);
      expect(cover.updatedBy, 'user-1');
      expect(cover.updatedAt, DateTime.parse('2026-10-23T12:00:00.000Z'));
    });

    test('treats a missing row as no shared cover', () {
      expect(coupleCoverFromRow(null), isNull);
      expect(coupleCoverFromRow(<String, dynamic>{}), isNull);
    });

    test('treats a blank object path as no shared cover', () {
      expect(
        coupleCoverFromRow(<String, dynamic>{
          'object_path': '   ',
          'version': 3,
        }),
        isNull,
      );
    });

    test('coerces a numeric version that arrives as a string', () {
      final cover = coupleCoverFromRow(<String, dynamic>{
        'object_path': 'space-1/user-1/cover-1.jpg',
        'version': '4',
      });
      expect(cover!.version, 4);
    });

    test('falls back to version 1 when the field is unusable', () {
      final cover = coupleCoverFromRow(<String, dynamic>{
        'object_path': 'space-1/user-1/cover-1.jpg',
        'version': null,
      });
      expect(cover!.version, 1);
    });
  });

  group('homeCoverCacheFileName', () {
    test('changes with the server version so stale bytes cannot win', () {
      final v1 = homeCoverCacheFileName(coupleSpaceId: 'space-1', version: 1);
      final v2 = homeCoverCacheFileName(coupleSpaceId: 'space-1', version: 2);
      expect(v1, isNot(v2));
    });

    test('isolates caches between couple spaces', () {
      final a = homeCoverCacheFileName(coupleSpaceId: 'space-a', version: 3);
      final b = homeCoverCacheFileName(coupleSpaceId: 'space-b', version: 3);
      expect(a, isNot(b));
    });

    test('keeps only filesystem-safe characters', () {
      final name = homeCoverCacheFileName(coupleSpaceId: 'space-1', version: 9);
      expect(name, matches(RegExp(r'^[A-Za-z0-9_.-]+$')));
    });
  });

  group('homeCoverCacheVersion', () {
    test('extracts the version from a file of this space', () {
      expect(homeCoverCacheVersion('space-1', 'home_cover_space-1_12.img'), 12);
    });

    test('round-trips the name produced by homeCoverCacheFileName', () {
      final name = homeCoverCacheFileName(coupleSpaceId: 'a/b c', version: 4);
      expect(homeCoverCacheVersion('a/b c', name), 4);
    });

    test('ignores another space, foreign files and garbage versions', () {
      expect(
        homeCoverCacheVersion('space-1', 'home_cover_space-2_12.img'),
        isNull,
      );
      expect(
        homeCoverCacheVersion('space-1', 'home_cover_space-1_x.img'),
        isNull,
      );
      expect(
        homeCoverCacheVersion('space-1', 'home_cover_space-1_0.img'),
        isNull,
      );
      expect(homeCoverCacheVersion('space-1', 'random.png'), isNull);
      expect(
        homeCoverCacheVersion('space-1', 'home_cover_space-1_.img'),
        isNull,
      );
    });
  });

  group('MemoryHomeCoverCache', () {
    test(
      'readLatest returns the highest cached version for the space',
      () async {
        final cache = MemoryHomeCoverCache();
        await cache.write(
          coupleSpaceId: 's1',
          version: 3,
          bytes: Uint8List.fromList(<int>[3]),
        );
        await cache.write(
          coupleSpaceId: 's1',
          version: 7,
          bytes: Uint8List.fromList(<int>[7]),
        );
        await cache.write(
          coupleSpaceId: 's2',
          version: 9,
          bytes: Uint8List.fromList(<int>[9]),
        );

        expect(await cache.readLatest('s1'), <int>[7]);
        expect(await cache.readLatest('s2'), <int>[9]);
      },
    );

    test('readLatest returns null when nothing is cached', () async {
      expect(await MemoryHomeCoverCache().readLatest('s1'), isNull);
    });

    test('stores the last synced context only for its owner', () async {
      final cache = MemoryHomeCoverCache();
      await cache.writeContext(
        const HomeCoverContext(
          coupleSpaceId: 's1',
          ownerProfileId: 'user-1',
          version: 4,
        ),
      );

      final context = await cache.readContext(ownerProfileId: 'user-1');
      expect(context?.coupleSpaceId, 's1');
      expect(context?.version, 4);
      expect(await cache.readContext(ownerProfileId: 'user-2'), isNull);
    });

    test('retainSpace drops other spaces and a mismatched context', () async {
      final cache = MemoryHomeCoverCache();
      await cache.write(
        coupleSpaceId: 's1',
        version: 1,
        bytes: Uint8List.fromList(<int>[1]),
      );
      await cache.write(
        coupleSpaceId: 's2',
        version: 1,
        bytes: Uint8List.fromList(<int>[2]),
      );
      await cache.writeContext(
        const HomeCoverContext(
          coupleSpaceId: 's1',
          ownerProfileId: 'user-1',
          version: 1,
        ),
      );

      await cache.retainSpace('s2');

      expect(await cache.read(coupleSpaceId: 's1', version: 1), isNull);
      expect(await cache.read(coupleSpaceId: 's2', version: 1), <int>[2]);
      expect(await cache.readContext(ownerProfileId: 'user-1'), isNull);
    });

    test('purgeAll releases every cover and the context', () async {
      final cache = MemoryHomeCoverCache();
      await cache.write(
        coupleSpaceId: 's1',
        version: 1,
        bytes: Uint8List.fromList(<int>[1]),
      );
      await cache.writeContext(
        const HomeCoverContext(
          coupleSpaceId: 's1',
          ownerProfileId: 'user-1',
          version: 1,
        ),
      );

      await cache.purgeAll();

      expect(cache.entries, isEmpty);
      expect(await cache.readContext(ownerProfileId: 'user-1'), isNull);
    });
  });

  group('FileHomeCoverCache', () {
    late Directory directory;
    late FileHomeCoverCache cache;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('home_cover_cache');
      cache = FileHomeCoverCache(directoryProvider: () async => directory);
    });

    tearDown(() async {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });

    test('writes atomically and never leaves temporary files behind', () async {
      final bytes = _completePngBytes();

      await cache.write(coupleSpaceId: 's1', version: 2, bytes: bytes);

      final names = await directory
          .list()
          .map((entity) => entity.uri.pathSegments.last)
          .toList();
      expect(names, <String>[
        homeCoverCacheFileName(coupleSpaceId: 's1', version: 2),
      ]);
      expect(await cache.read(coupleSpaceId: 's1', version: 2), bytes);
    });

    test('ignores an entry truncated inside the file signature', () async {
      final name = homeCoverCacheFileName(coupleSpaceId: 's1', version: 2);
      await File(
        '${directory.path}/$name',
      ).writeAsBytes(_pngBytes().sublist(0, 6));

      expect(await cache.read(coupleSpaceId: 's1', version: 2), isNull);
    });

    test('ignores an entry that ends before the image is complete', () async {
      final name = homeCoverCacheFileName(coupleSpaceId: 's1', version: 4);
      await File('${directory.path}/$name').writeAsBytes(_pngBytes());

      expect(await cache.read(coupleSpaceId: 's1', version: 4), isNull);
    });

    test('readLatest skips a corrupt newest entry', () async {
      await cache.write(
        coupleSpaceId: 's1',
        version: 3,
        bytes: _completePngBytes(),
      );
      final corrupt = homeCoverCacheFileName(coupleSpaceId: 's1', version: 5);
      await File('${directory.path}/$corrupt').writeAsBytes(_pngBytes());

      expect(await cache.readLatest('s1'), _completePngBytes());
    });

    test('persists the cover context and rejects another account', () async {
      await cache.writeContext(
        const HomeCoverContext(
          coupleSpaceId: 's1',
          ownerProfileId: 'user-1',
          version: 3,
        ),
      );

      final context = await cache.readContext(ownerProfileId: 'user-1');
      expect(context?.coupleSpaceId, 's1');
      expect(context?.version, 3);
      expect(await cache.readContext(ownerProfileId: 'user-2'), isNull);
    });

    test('retainSpace keeps only the active space and context', () async {
      await cache.write(
        coupleSpaceId: 's1',
        version: 1,
        bytes: _completePngBytes(),
      );
      await cache.write(
        coupleSpaceId: 's2',
        version: 2,
        bytes: _completePngBytes(),
      );
      await cache.writeContext(
        const HomeCoverContext(
          coupleSpaceId: 's1',
          ownerProfileId: 'user-1',
          version: 1,
        ),
      );

      await cache.retainSpace('s2');

      expect(await cache.read(coupleSpaceId: 's1', version: 1), isNull);
      expect(await cache.read(coupleSpaceId: 's2', version: 2), isNotNull);
      expect(await cache.readContext(ownerProfileId: 'user-1'), isNull);
    });

    test('purgeAll removes covers, context and leftover temp files', () async {
      await cache.write(
        coupleSpaceId: 's1',
        version: 1,
        bytes: _completePngBytes(),
      );
      await cache.writeContext(
        const HomeCoverContext(
          coupleSpaceId: 's1',
          ownerProfileId: 'user-1',
          version: 1,
        ),
      );
      await File('${directory.path}/leftover.tmp').writeAsBytes(<int>[1]);

      await cache.purgeAll();

      expect(await directory.list().toList(), isEmpty);
      expect(await cache.readContext(ownerProfileId: 'user-1'), isNull);
    });

    test('purgeSpace also removes a context pointing at that space', () async {
      await cache.write(
        coupleSpaceId: 's1',
        version: 1,
        bytes: _completePngBytes(),
      );
      await cache.writeContext(
        const HomeCoverContext(
          coupleSpaceId: 's1',
          ownerProfileId: 'user-1',
          version: 1,
        ),
      );

      await cache.purgeSpace('s1');

      expect(await cache.readContext(ownerProfileId: 'user-1'), isNull);
    });
  });
}
