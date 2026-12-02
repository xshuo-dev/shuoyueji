import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/data/cover_album_cache.dart';
import 'package:between_us/data/cover_album_repository.dart';
import 'package:between_us/data/cover_upload_queue.dart';
import 'package:between_us/features/home/cover_album.dart';
import 'package:between_us/features/home/cover_album_controller.dart';
import 'package:between_us/features/home/home_cover.dart';

Uint8List _png([int seed = 0]) {
  // 1x1 transparent PNG; last byte varies so tests can tell photos apart.
  final bytes = Uint8List.fromList([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // signature
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, // IHDR length+type
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
    0x89, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, // IEND (partial)
    0x82, seed,
  ]);
  return bytes;
}

CoverPhoto _photo(String id, int sortIndex, {int revision = 1}) => CoverPhoto(
      id: id,
      coupleSpaceId: 'space-1',
      storagePath: 'space-1/u/$id.png',
      sortIndex: sortIndex,
      revision: revision,
      uploadedBy: 'u',
      createdAt: null,
      updatedAt: null,
      deletedAt: null,
    );

class _FakeRepository implements CoverAlbumRepository {
  List<CoverPhoto> album = [];
  bool failFetch = false;
  bool failAdd = false;
  bool offlineAdd = false;
  int addCalls = 0;
  int downloadCalls = 0;
  int reorderCalls = 0;
  int deleteCalls = 0;
  bool conflictOnDelete = false;
  bool conflictOnReorder = false;

  @override
  Future<List<CoverPhoto>> fetchAlbum(String coupleSpaceId) async {
    if (failFetch) throw const HomeCoverException(HomeCoverErrorKind.offline);
    return album;
  }

  @override
  Future<CoverPhoto> addPhoto({
    required String coupleSpaceId,
    required String uploaderId,
    required Uint8List bytes,
    required CoverImageType type,
    required String clientRequestId,
  }) async {
    addCalls++;
    if (offlineAdd) throw const HomeCoverException(HomeCoverErrorKind.offline);
    if (failAdd) throw const HomeCoverException(HomeCoverErrorKind.server);
    final photo = CoverPhoto(
      id: 'srv-$clientRequestId',
      coupleSpaceId: coupleSpaceId,
      storagePath: '$coupleSpaceId/$uploaderId/$clientRequestId.png',
      sortIndex: album.length,
      revision: 1,
      uploadedBy: uploaderId,
      createdAt: DateTime.utc(2026, 10, 23),
      updatedAt: DateTime.utc(2026, 10, 23),
      deletedAt: null,
    );
    album = [...album, photo];
    return photo;
  }

  @override
  Future<CoverPhoto> deletePhoto({
    required String photoId,
    required int revision,
  }) async {
    deleteCalls++;
    if (conflictOnDelete) {
      throw const HomeCoverException(HomeCoverErrorKind.conflict);
    }
    final index = album.indexWhere((p) => p.id == photoId);
    final removed = album.removeAt(index);
    return removed;
  }

  @override
  Future<List<CoverPhoto>> reorderPhotos({
    required String coupleSpaceId,
    required List<String> photoIds,
  }) async {
    reorderCalls++;
    if (conflictOnReorder) {
      throw const HomeCoverException(HomeCoverErrorKind.conflict);
    }
    final byId = {for (final p in album) p.id: p};
    album = [
      for (var i = 0; i < photoIds.length; i++)
        CoverPhoto(
          id: byId[photoIds[i]]!.id,
          coupleSpaceId: coupleSpaceId,
          storagePath: byId[photoIds[i]]!.storagePath,
          sortIndex: i,
          revision: byId[photoIds[i]]!.revision,
          uploadedBy: byId[photoIds[i]]!.uploadedBy,
          createdAt: null,
          updatedAt: null,
          deletedAt: null,
        ),
    ];
    return album;
  }

  @override
  Future<Uint8List> downloadPhoto(String storagePath) async {
    downloadCalls++;
    return _png(storagePath.length % 250);
  }

  @override
  Future<void> deleteObjectQuietly(String storagePath) async {}
}

CoverAlbumController _controller(
  _FakeRepository repo, {
  MemoryCoverAlbumCache? cache,
  MemoryCoverUploadQueueStore? queue,
}) {
  final controller = CoverAlbumController(
    repository: repo,
    cache: cache ?? MemoryCoverAlbumCache(),
    queueStore: queue ?? MemoryCoverUploadQueueStore(),
  );
  controller.attach(coupleSpaceId: 'space-1', ownerId: 'owner-1');
  return controller;
}

void main() {
  group('refresh', () {
    test('loads album, downloads missing bytes, prunes stale cache', () async {
      final repo = _FakeRepository()..album = [_photo('a', 0), _photo('b', 1)];
      final cache = MemoryCoverAlbumCache();
      await cache.writePhoto(
        coupleSpaceId: 'space-1',
        photoId: 'stale',
        bytes: _png(1),
      );
      final controller = _controller(repo, cache: cache);

      await controller.refresh();

      expect(controller.photos.map((p) => p.id), ['a', 'b']);
      expect(controller.photoBytes('a'), isNotNull);
      expect(repo.downloadCalls, 2);
      expect(
        await cache.readPhoto(coupleSpaceId: 'space-1', photoId: 'stale'),
        isNull,
      );
      expect(controller.showsOfflineSnapshot, isFalse);
    });

    test('uses cached bytes instead of downloading again', () async {
      final repo = _FakeRepository()..album = [_photo('a', 0)];
      final cache = MemoryCoverAlbumCache();
      await cache.writePhoto(
        coupleSpaceId: 'space-1',
        photoId: 'a',
        bytes: _png(7),
      );
      final controller = _controller(repo, cache: cache);

      await controller.refresh();

      expect(controller.photoBytes('a'), _png(7));
      expect(repo.downloadCalls, 0);
    });

    test('keeps showing the cached album when the fetch fails', () async {
      final repo = _FakeRepository()
        ..album = [_photo('a', 0)]
        ..failFetch = true;
      final cache = MemoryCoverAlbumCache();
      await cache.writePhoto(
        coupleSpaceId: 'space-1',
        photoId: 'a',
        bytes: _png(3),
      );
      await cache.writeAlbumContext(
        coupleSpaceId: 'space-1',
        ownerId: 'owner-1',
        photos: [_photo('a', 0)],
      );
      final controller = _controller(repo, cache: cache);

      await controller.refresh();

      expect(controller.photos.map((p) => p.id), ['a']);
      expect(controller.photoBytes('a'), _png(3));
      expect(controller.showsOfflineSnapshot, isTrue);
    });
  });

  group('cold start', () {
    test('restores the cached snapshot without any network', () async {
      final repo = _FakeRepository()..failFetch = true;
      final cache = MemoryCoverAlbumCache();
      await cache.writePhoto(
        coupleSpaceId: 'space-1',
        photoId: 'a',
        bytes: _png(5),
      );
      await cache.writeAlbumContext(
        coupleSpaceId: 'space-1',
        ownerId: 'owner-1',
        photos: [_photo('a', 0)],
      );
      final controller = _controller(repo, cache: cache);

      await controller.restoreColdStart();

      expect(controller.photos.map((p) => p.id), ['a']);
      expect(controller.photoBytes('a'), _png(5));
      expect(controller.showsOfflineSnapshot, isTrue);
    });
  });

  group('addPhotos', () {
    test('uploads and lands in the synced album', () async {
      final repo = _FakeRepository();
      final controller = _controller(repo);

      await controller.addPhotos([
        CoverPhotoDraft(bytes: _png(1), type: CoverImageType.png),
      ]);

      expect(controller.photos, hasLength(1));
      expect(controller.pendingUploads, isEmpty);
      expect(controller.photoBytes(controller.photos.single.id), _png(1));
    });

    test('queues locally when offline and keeps the photo visible', () async {
      final repo = _FakeRepository()..offlineAdd = true;
      final queue = MemoryCoverUploadQueueStore();
      final controller = _controller(repo, queue: queue);

      await controller.addPhotos([
        CoverPhotoDraft(bytes: _png(2), type: CoverImageType.png),
      ]);

      expect(controller.pendingUploads, hasLength(1));
      expect(controller.hasPendingUploads, isTrue);
      expect(await queue.load('space-1'), hasLength(1));
      // The queued bytes must survive on disk, readable for preview.
      expect(
        await controller.pendingBytes(controller.pendingUploads.single),
        _png(2),
      );
    });

    test('processes a persisted queue after a simulated restart', () async {
      final repo = _FakeRepository()..offlineAdd = true;
      final queue = MemoryCoverUploadQueueStore();
      final first = _controller(repo, queue: queue);
      await first.addPhotos([
        CoverPhotoDraft(bytes: _png(4), type: CoverImageType.png),
      ]);
      expect(first.pendingUploads, hasLength(1));

      // "Restart": new controller, same stores; network is back.
      repo.offlineAdd = false;
      final second = _controller(repo, queue: queue);
      await second.restoreColdStart();
      await second.processPendingUploads();

      expect(second.pendingUploads, isEmpty);
      expect(second.photos, hasLength(1));
      expect(repo.addCalls, 2);
    });

    test('rejects additions beyond the 12 photo cap', () async {
      final repo = _FakeRepository()
        ..album = [for (var i = 0; i < 12; i++) _photo('p$i', i)];
      final controller = _controller(repo);
      await controller.refresh();

      expect(
        () => controller.addPhotos([
          CoverPhotoDraft(bytes: _png(9), type: CoverImageType.png),
        ]),
        throwsA(
          isA<HomeCoverException>().having(
            (e) => e.kind,
            'kind',
            HomeCoverErrorKind.albumFull,
          ),
        ),
      );
      expect(repo.addCalls, 0);
    });
  });

  group('deletePhoto', () {
    test('removes the photo and its cached bytes', () async {
      final repo = _FakeRepository()..album = [_photo('a', 0), _photo('b', 1)];
      final cache = MemoryCoverAlbumCache();
      final controller = _controller(repo, cache: cache);
      await controller.refresh();
      final target = controller.photos.first;

      await controller.deletePhoto(target);

      expect(controller.photos.map((p) => p.id), ['b']);
      expect(
        await cache.readPhoto(coupleSpaceId: 'space-1', photoId: 'a'),
        isNull,
      );
    });

    test('refreshes instead of losing data when the server reports a conflict',
        () async {
      final repo = _FakeRepository()
        ..album = [_photo('a', 0, revision: 2)]
        ..conflictOnDelete = true;
      final controller = _controller(repo);
      await controller.refresh();

      await controller.deletePhoto(controller.photos.first);

      expect(repo.deleteCalls, 1);
      expect(controller.photos, hasLength(1));
      expect(controller.lastError, HomeCoverErrorKind.conflict);
    });
  });

  group('reorder', () {
    test('applies the authoritative server order', () async {
      final repo = _FakeRepository()..album = [_photo('a', 0), _photo('b', 1)];
      final controller = _controller(repo);
      await controller.refresh();

      await controller.reorder(['b', 'a']);

      expect(controller.photos.map((p) => p.id), ['b', 'a']);
    });

    test('refreshes on conflict so both devices converge', () async {
      final repo = _FakeRepository()
        ..album = [_photo('a', 0), _photo('b', 1)]
        ..conflictOnReorder = true;
      final controller = _controller(repo);
      await controller.refresh();

      await controller.reorder(['b', 'a']);

      expect(repo.reorderCalls, 1);
      // Order comes back from the post-conflict refresh, unchanged here.
      expect(controller.photos.map((p) => p.id), ['a', 'b']);
      expect(controller.lastError, HomeCoverErrorKind.conflict);
    });
  });
}
