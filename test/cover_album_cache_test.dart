import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/data/cover_album_cache.dart';
import 'package:between_us/features/home/cover_album.dart';

CoverPhoto _photo(String id, int sortIndex) => CoverPhoto(
      id: id,
      coupleSpaceId: 'space-1',
      storagePath: 'space-1/u/$id.png',
      sortIndex: sortIndex,
      revision: 1,
      uploadedBy: 'u',
      createdAt: null,
      updatedAt: null,
      deletedAt: null,
    );

void main() {
  group('MemoryCoverAlbumCache', () {
    test('round-trips photo bytes per space and photo', () async {
      final cache = MemoryCoverAlbumCache();
      await cache.writePhoto(
        coupleSpaceId: 'space-1',
        photoId: 'p1',
        bytes: Uint8List.fromList([1, 2, 3]),
      );

      final read = await cache.readPhoto(
        coupleSpaceId: 'space-1',
        photoId: 'p1',
      );
      expect(read, [1, 2, 3]);
      expect(
        await cache.readPhoto(coupleSpaceId: 'space-1', photoId: 'nope'),
        isNull,
      );
      expect(
        await cache.readPhoto(coupleSpaceId: 'other', photoId: 'p1'),
        isNull,
      );
    });

    test('retainPhotos drops everything not listed', () async {
      final cache = MemoryCoverAlbumCache();
      for (final id in ['a', 'b', 'c']) {
        await cache.writePhoto(
          coupleSpaceId: 'space-1',
          photoId: id,
          bytes: Uint8List.fromList([id.codeUnitAt(0)]),
        );
      }
      await cache.retainPhotos(coupleSpaceId: 'space-1', photoIds: ['b']);

      expect(
        await cache.readPhoto(coupleSpaceId: 'space-1', photoId: 'a'),
        isNull,
      );
      expect(
        await cache.readPhoto(coupleSpaceId: 'space-1', photoId: 'b'),
        isNotNull,
      );
      expect(
        await cache.readPhoto(coupleSpaceId: 'space-1', photoId: 'c'),
        isNull,
      );
    });

    test('purgeSpace removes photos and context for that space only', () async {
      final cache = MemoryCoverAlbumCache();
      await cache.writePhoto(
        coupleSpaceId: 'space-1',
        photoId: 'p1',
        bytes: Uint8List.fromList([1]),
      );
      await cache.writePhoto(
        coupleSpaceId: 'space-2',
        photoId: 'p2',
        bytes: Uint8List.fromList([2]),
      );
      await cache.writeAlbumContext(
        coupleSpaceId: 'space-1',
        ownerId: 'owner',
        photos: [_photo('p1', 0)],
      );

      await cache.purgeSpace('space-1');

      expect(
        await cache.readPhoto(coupleSpaceId: 'space-1', photoId: 'p1'),
        isNull,
      );
      expect(
        await cache.readAlbumContext(coupleSpaceId: 'space-1', ownerId: 'owner'),
        isNull,
      );
      expect(
        await cache.readPhoto(coupleSpaceId: 'space-2', photoId: 'p2'),
        isNotNull,
      );
    });
  });

  group('CoverAlbumContext', () {
    test('round-trips through the cache', () async {
      final cache = MemoryCoverAlbumCache();
      final photos = [_photo('p1', 0), _photo('p2', 1)];
      await cache.writeAlbumContext(
        coupleSpaceId: 'space-1',
        ownerId: 'owner',
        photos: photos,
      );

      final context = await cache.readAlbumContext(
        coupleSpaceId: 'space-1',
        ownerId: 'owner',
      );
      expect(context, isNotNull);
      expect(context!.photos.map((p) => p.id), ['p1', 'p2']);
      expect(context.photos.first.storagePath, 'space-1/u/p1.png');
    });

    test('is owner-scoped: a different account cannot read it', () async {
      final cache = MemoryCoverAlbumCache();
      await cache.writeAlbumContext(
        coupleSpaceId: 'space-1',
        ownerId: 'owner',
        photos: [_photo('p1', 0)],
      );

      expect(
        await cache.readAlbumContext(
          coupleSpaceId: 'space-1',
          ownerId: 'intruder',
        ),
        isNull,
      );
    });
  });
}
