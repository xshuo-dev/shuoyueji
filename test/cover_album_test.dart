import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/features/home/cover_album.dart';

void main() {
  group('coverPhotoFromRow', () {
    test('parses a complete row', () {
      final photo = coverPhotoFromRow({
        'id': '582ba771-825d-4034-bb17-8512c659c119',
        'couple_space_id': '22b49682-c480-4ce5-95b6-d9ea77d9f128',
        'storage_path': '22b49682-c480-4ce5-95b6-d9ea77d9f128/u/p.png',
        'sort_index': 3,
        'uploaded_by': 'd06d7115-4720-4788-ba7a-df6b3c388c13',
        'revision': 2,
        'created_at': '2026-10-23T14:56:30.491607+00:00',
        'updated_at': '2026-10-23T15:00:00+00:00',
        'deleted_at': null,
      });

      expect(photo, isNotNull);
      expect(photo!.id, '582ba771-825d-4034-bb17-8512c659c119');
      expect(photo.coupleSpaceId, '22b49682-c480-4ce5-95b6-d9ea77d9f128');
      expect(photo.storagePath, endsWith('p.png'));
      expect(photo.sortIndex, 3);
      expect(photo.revision, 2);
      expect(photo.isDeleted, isFalse);
    });

    test('rejects rows without a usable id or storage path', () {
      expect(coverPhotoFromRow(null), isNull);
      expect(coverPhotoFromRow({}), isNull);
      expect(
        coverPhotoFromRow({'id': 'x', 'storage_path': '  '}),
        isNull,
      );
      expect(
        coverPhotoFromRow({'id': '  ', 'storage_path': 'a/b/c.png'}),
        isNull,
      );
      expect(coverPhotoFromRow('nope'), isNull);
    });

    test('marks tombstoned rows as deleted', () {
      final photo = coverPhotoFromRow({
        'id': 'p1',
        'couple_space_id': 's1',
        'storage_path': 's1/u/p.png',
        'sort_index': 0,
        'deleted_at': '2026-10-23T16:00:00+00:00',
      });
      expect(photo, isNotNull);
      expect(photo!.isDeleted, isTrue);
    });

    test('defaults missing revision to 1 and tolerates string numbers', () {
      final photo = coverPhotoFromRow({
        'id': 'p1',
        'couple_space_id': 's1',
        'storage_path': 's1/u/p.png',
        'sort_index': '4',
      });
      expect(photo!.sortIndex, 4);
      expect(photo.revision, 1);
    });
  });

  group('coverAlbumActivePhotos', () {
    CoverPhoto photo(String id, int sortIndex, {bool deleted = false}) {
      return CoverPhoto(
        id: id,
        coupleSpaceId: 's1',
        storagePath: 's1/u/$id.png',
        sortIndex: sortIndex,
        revision: 1,
        uploadedBy: 'u',
        createdAt: null,
        updatedAt: null,
        deletedAt: deleted ? DateTime.utc(2026, 1, 1) : null,
      );
    }

    test('drops tombstones and sorts by sort_index', () {
      final active = coverAlbumActivePhotos([
        photo('b', 1),
        photo('gone', 0, deleted: true),
        photo('a', 0),
      ]);
      expect(active.map((p) => p.id), ['a', 'b']);
    });
  });

  group('coverPhotoCacheFileName', () {
    test('is stable per photo and safe for the file system', () {
      final name = coverPhotoCacheFileName(
        coupleSpaceId: '22b49682-c480-4ce5-95b6-d9ea77d9f128',
        photoId: '582ba771-825d-4034-bb17-8512c659c119',
      );
      expect(name, 'cover_photo_22b49682-c480-4ce5-95b6-d9ea77d9f128_582ba771-825d-4034-bb17-8512c659c119.img');
      expect(name, isNot(contains('/')));
    });
  });
}
