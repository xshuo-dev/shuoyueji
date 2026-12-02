import 'dart:typed_data';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/data/home_cover_cache.dart';
import 'package:between_us/data/home_cover_repository.dart';
import 'package:between_us/features/home/home_cover.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _jpeg(int marker) => Uint8List.fromList(<int>[
  0xFF,
  0xD8,
  0xFF,
  0xE0,
  marker,
  marker,
  marker,
  marker,
]);

CoupleCover _cover(int version, {String? path}) => CoupleCover(
  objectPath: path ?? 'space-1/user-1/v$version.jpg',
  version: version,
);

class _FakeCoverRepository implements HomeCoverRepository {
  CoupleCover? cover;
  Uint8List bytes = _jpeg(1);
  HomeCoverException? fetchError;
  HomeCoverException? publishError;
  HomeCoverPublishResult? publishResult;

  int fetchCalls = 0;
  int downloadCalls = 0;
  final List<Uint8List> published = <Uint8List>[];
  final List<String> deleted = <String>[];

  @override
  Future<CoupleCover?> fetchCover(String coupleSpaceId) async {
    fetchCalls++;
    final error = fetchError;
    if (error != null) throw error;
    return cover;
  }

  @override
  Future<HomeCoverPublishResult> publishCover({
    required String coupleSpaceId,
    required String uploaderId,
    required Uint8List bytes,
    required CoverImageType type,
  }) async {
    published.add(bytes);
    final error = publishError;
    if (error != null) throw error;
    final result = publishResult;
    if (result != null) {
      cover = result.cover;
      return result;
    }
    final accepted = HomeCoverPublishResult(cover: _cover(1), keptUpload: true);
    cover = accepted.cover;
    this.bytes = bytes;
    return accepted;
  }

  @override
  Future<CoupleCover?> clearCover(String coupleSpaceId) async {
    final previous = cover;
    cover = null;
    return previous;
  }

  @override
  Future<Uint8List> downloadCover(String objectPath) async {
    downloadCalls++;
    return bytes;
  }

  @override
  Future<void> deleteObjectQuietly(String objectPath) async {
    deleted.add(objectPath);
  }
}

AppController _controller({
  required _FakeCoverRepository repository,
  required HomeCoverCache cache,
}) {
  final controller = AppController(
    homeCoverRepository: repository,
    homeCoverCache: cache,
  );
  controller.debugSetAuthState(
    status: AppAuthStatus.authenticated,
    supabaseReady: true,
    selfProfileId: 'user-1',
    currentSpaceId: 'space-1',
    memberCount: 2,
  );
  return controller;
}

void main() {
  group('refreshHomeCover', () {
    test('downloads and caches the current version', () async {
      final repository = _FakeCoverRepository()
        ..cover = _cover(2)
        ..bytes = _jpeg(9);
      final cache = MemoryHomeCoverCache();
      final controller = _controller(repository: repository, cache: cache);

      await controller.refreshHomeCover(force: true);

      expect(controller.homeCoverStatus, HomeCoverStatus.synced);
      expect(controller.homeCoverBytes, _jpeg(9));
      expect(controller.homeCoverVersion, 2);
      expect(controller.homeCoverShowsCachedBytes, isFalse);
      expect(repository.downloadCalls, 1);
      expect(
        cache.entries[homeCoverCacheFileName(
          coupleSpaceId: 'space-1',
          version: 2,
        )],
        _jpeg(9),
      );
    });

    test('serves the cached bytes without downloading again', () async {
      final repository = _FakeCoverRepository()..cover = _cover(3);
      final cache = MemoryHomeCoverCache();
      await cache.write(
        coupleSpaceId: 'space-1',
        version: 3,
        bytes: _jpeg(7),
      );
      final controller = _controller(repository: repository, cache: cache);

      await controller.refreshHomeCover(force: true);

      expect(controller.homeCoverStatus, HomeCoverStatus.synced);
      expect(controller.homeCoverBytes, _jpeg(7));
      expect(controller.homeCoverShowsCachedBytes, isTrue);
      expect(repository.downloadCalls, 0);
    });

    test('offline cold start shows the newest cached photo but not "synced"',
        () async {
      final repository = _FakeCoverRepository()
        ..fetchError = const HomeCoverException(HomeCoverErrorKind.offline);
      final cache = MemoryHomeCoverCache();
      await cache.write(
        coupleSpaceId: 'space-1',
        version: 4,
        bytes: _jpeg(4),
      );
      await cache.write(
        coupleSpaceId: 'space-1',
        version: 6,
        bytes: _jpeg(6),
      );
      final controller = _controller(repository: repository, cache: cache);

      await controller.refreshHomeCover(force: true);

      expect(controller.homeCoverStatus, HomeCoverStatus.failed);
      expect(controller.homeCoverError, HomeCoverErrorKind.offline);
      expect(controller.homeCoverBytes, _jpeg(6));
      expect(controller.homeCoverShowsCachedBytes, isTrue);
      expect(controller.homeCoverIsShared, isFalse);
      expect(controller.homeCoverCanRetry, isTrue);
    });

    test('a failed refresh keeps bytes already on screen', () async {
      final repository = _FakeCoverRepository()..cover = _cover(1);
      final cache = MemoryHomeCoverCache();
      final controller = _controller(repository: repository, cache: cache);
      await controller.refreshHomeCover(force: true);
      expect(controller.homeCoverStatus, HomeCoverStatus.synced);

      repository.fetchError =
          const HomeCoverException(HomeCoverErrorKind.offline);
      await controller.refreshHomeCover(force: true);

      expect(controller.homeCoverStatus, HomeCoverStatus.failed);
      expect(controller.homeCoverBytes, _jpeg(1));
      expect(controller.homeCoverShowsCachedBytes, isTrue);
    });

    test('the server removing the cover clears stale bytes', () async {
      final repository = _FakeCoverRepository()..cover = _cover(1);
      final cache = MemoryHomeCoverCache();
      final controller = _controller(repository: repository, cache: cache);
      await controller.refreshHomeCover(force: true);

      repository.cover = null;
      await controller.refreshHomeCover(force: true);

      expect(controller.homeCoverStatus, HomeCoverStatus.empty);
      expect(controller.homeCoverBytes, isNull);
    });

    test('a local preview survives a background refresh', () async {
      final repository = _FakeCoverRepository()..cover = _cover(1);
      final cache = MemoryHomeCoverCache();
      final controller = _controller(repository: repository, cache: cache);
      await controller.refreshHomeCover(force: true);

      controller.setLocalCover(_jpeg(8));
      await controller.refreshHomeCover();

      expect(controller.homeCoverStatus, HomeCoverStatus.localPreview);
      expect(controller.homeCoverBytes, _jpeg(8));
      expect(controller.homeCoverIsShared, isFalse);
    });
  });

  group('publishHomeCover', () {
    test('reports synced only after the server accepted the upload', () async {
      final repository = _FakeCoverRepository();
      final cache = MemoryHomeCoverCache();
      final controller = _controller(repository: repository, cache: cache);

      final error = await controller.publishHomeCover(_jpeg(5));

      expect(error, isNull);
      expect(controller.homeCoverStatus, HomeCoverStatus.synced);
      expect(controller.homeCoverIsShared, isTrue);
      expect(controller.homeCoverBytes, _jpeg(5));
      expect(repository.published.single, _jpeg(5));
      expect(
        cache.entries[homeCoverCacheFileName(
          coupleSpaceId: 'space-1',
          version: 1,
        )],
        _jpeg(5),
      );
    });

    test('a failed publish stays failed and can be retried', () async {
      final repository = _FakeCoverRepository()
        ..publishError = const HomeCoverException(HomeCoverErrorKind.offline);
      final cache = MemoryHomeCoverCache();
      final controller = _controller(repository: repository, cache: cache);

      final error = await controller.publishHomeCover(_jpeg(5));

      expect(error, HomeCoverErrorKind.offline);
      expect(controller.homeCoverStatus, HomeCoverStatus.failed);
      expect(controller.homeCoverIsShared, isFalse);
      expect(controller.homeCoverBusy, isFalse);
      expect(controller.homeCoverCanRetry, isTrue);
      expect(controller.homeCoverBytes, _jpeg(5));

      repository.publishError = null;
      final retryError = await controller.retryHomeCover();

      expect(retryError, isNull);
      expect(controller.homeCoverStatus, HomeCoverStatus.synced);
      expect(repository.published.length, 2);
    });

    test('a lost race shows the partner cover instead of ours', () async {
      final repository = _FakeCoverRepository();
      final cache = MemoryHomeCoverCache();
      final controller = _controller(repository: repository, cache: cache);

      final partnerCover = _cover(9, path: 'space-1/user-2/partner.jpg');
      repository.publishResult = HomeCoverPublishResult(
        cover: partnerCover,
        keptUpload: false,
      );
      repository.cover = partnerCover;
      repository.bytes = _jpeg(2);

      final error = await controller.publishHomeCover(_jpeg(5));

      expect(error, isNull);
      expect(controller.homeCoverStatus, HomeCoverStatus.synced);
      expect(controller.homeCoverVersion, 9);
      expect(controller.homeCoverObjectPath, 'space-1/user-2/partner.jpg');
      expect(controller.homeCoverBytes, _jpeg(2));
    });

    test('rejects files the bucket would refuse before touching the network',
        () async {
      final repository = _FakeCoverRepository();
      final controller = _controller(
        repository: repository,
        cache: MemoryHomeCoverCache(),
      );

      final error = await controller.publishHomeCover(
        Uint8List.fromList('not an image'.codeUnits),
      );

      expect(error, HomeCoverErrorKind.unsupportedType);
      expect(controller.homeCoverStatus, HomeCoverStatus.failed);
      expect(repository.published, isEmpty);
    });
  });

  group('clearHomeCover', () {
    test('clears the pointer on both devices and purges the cache', () async {
      final repository = _FakeCoverRepository()..cover = _cover(2);
      final cache = MemoryHomeCoverCache();
      final controller = _controller(repository: repository, cache: cache);
      await controller.refreshHomeCover(force: true);

      final error = await controller.clearHomeCover();

      expect(error, isNull);
      expect(controller.homeCoverStatus, HomeCoverStatus.empty);
      expect(controller.homeCoverBytes, isNull);
      expect(cache.entries, isEmpty);
      expect(repository.deleted, contains('space-1/user-1/v2.jpg'));
    });
  });

  group('offline cold start', () {
    Future<MemoryHomeCoverCache> seededCache({int version = 5}) async {
      final cache = MemoryHomeCoverCache();
      await cache.write(
        coupleSpaceId: 'space-1',
        version: version,
        bytes: _jpeg(version),
      );
      await cache.writeContext(
        HomeCoverContext(
          coupleSpaceId: 'space-1',
          ownerProfileId: 'user-1',
          version: version,
        ),
      );
      return cache;
    }

    Future<void> coldStartOffline(AppController controller) async {
      await controller.debugSyncSessionUser(
        'user-1',
        onReloadProfile: ({bool force = false}) async {
          throw Exception('offline');
        },
      );
      // The restore runs alongside the session snapshot, not inside it.
      await Future<void>.delayed(Duration.zero);
    }

    test('shows the last cached cover, never labelled as synced', () async {
      final repository = _FakeCoverRepository();
      final cache = await seededCache();
      final controller =
          AppController(
            homeCoverRepository: repository,
            homeCoverCache: cache,
          )..debugSetAuthState(
            status: AppAuthStatus.authenticated,
            supabaseReady: true,
          );

      await coldStartOffline(controller);

      expect(controller.currentSpaceId, isNull);
      expect(controller.homeCoverStatus, HomeCoverStatus.failed);
      expect(controller.homeCoverError, HomeCoverErrorKind.offline);
      expect(controller.homeCoverBytes, _jpeg(5));
      expect(controller.homeCoverShowsCachedBytes, isTrue);
      expect(controller.homeCoverIsShared, isFalse);
      expect(controller.homeCoverCanRetry, isTrue);
    });

    test('ignores a context that belongs to another account', () async {
      final repository = _FakeCoverRepository();
      final cache = MemoryHomeCoverCache();
      await cache.write(
        coupleSpaceId: 'space-1',
        version: 5,
        bytes: _jpeg(5),
      );
      await cache.writeContext(
        const HomeCoverContext(
          coupleSpaceId: 'space-1',
          ownerProfileId: 'user-2',
          version: 5,
        ),
      );
      final controller =
          AppController(
            homeCoverRepository: repository,
            homeCoverCache: cache,
          )..debugSetAuthState(
            status: AppAuthStatus.authenticated,
            supabaseReady: true,
          );

      await coldStartOffline(controller);

      expect(controller.homeCoverBytes, isNull);
      expect(controller.homeCoverStatus, HomeCoverStatus.empty);
    });

    test('retry stays honest while the network is still down', () async {
      final repository = _FakeCoverRepository();
      final cache = await seededCache();
      final controller =
          AppController(
            homeCoverRepository: repository,
            homeCoverCache: cache,
          )..debugSetAuthState(
            status: AppAuthStatus.authenticated,
            supabaseReady: true,
          );
      await coldStartOffline(controller);

      final error = await controller.retryHomeCover();

      expect(error, HomeCoverErrorKind.offline);
      expect(controller.homeCoverStatus, HomeCoverStatus.failed);
      expect(controller.homeCoverBytes, _jpeg(5));
      expect(controller.homeCoverIsShared, isFalse);
    });

    test('retry turns the cached cover into synced once reachable', () async {
      final repository = _FakeCoverRepository()
        ..cover = _cover(5)
        ..bytes = _jpeg(9);
      final cache = await seededCache();
      final controller =
          AppController(
            homeCoverRepository: repository,
            homeCoverCache: cache,
          )..debugSetAuthState(
            status: AppAuthStatus.authenticated,
            supabaseReady: true,
          );
      await coldStartOffline(controller);

      controller.debugSetAuthState(
        status: AppAuthStatus.authenticated,
        supabaseReady: true,
        selfProfileId: 'user-1',
        currentSpaceId: 'space-1',
        memberCount: 2,
      );
      final error = await controller.retryHomeCover();

      expect(error, isNull);
      expect(controller.homeCoverStatus, HomeCoverStatus.synced);
      expect(controller.homeCoverIsShared, isTrue);
      expect(controller.homeCoverBytes, _jpeg(5));
      expect(repository.downloadCalls, 0);
    });
  });

  group('cover context persistence', () {
    test('a successful refresh records the synced context', () async {
      final repository = _FakeCoverRepository()
        ..cover = _cover(3)
        ..bytes = _jpeg(3);
      final cache = MemoryHomeCoverCache();
      final controller = _controller(repository: repository, cache: cache);

      await controller.refreshHomeCover(force: true);

      final context = await cache.readContext(ownerProfileId: 'user-1');
      expect(context?.coupleSpaceId, 'space-1');
      expect(context?.version, 3);
    });

    test('the session names the cover owner before the profile row loads',
        () async {
      final repository = _FakeCoverRepository()
        ..cover = _cover(3)
        ..bytes = _jpeg(3);
      final cache = MemoryHomeCoverCache();
      final controller = AppController(
        homeCoverRepository: repository,
        homeCoverCache: cache,
      )..debugSetAuthState(
        status: AppAuthStatus.authenticated,
        supabaseReady: true,
        currentSpaceId: 'space-1',
      );

      await controller.debugSyncSessionUser('user-1');
      expect(controller.selfProfileId, 'user-1');

      await controller.refreshHomeCover(force: true);

      final context = await cache.readContext(ownerProfileId: 'user-1');
      expect(context?.coupleSpaceId, 'space-1');
      expect(context?.version, 3);
    });

    test('a refresh that short-circuits as unchanged still records the context',
        () async {
      final repository = _FakeCoverRepository()
        ..cover = _cover(3)
        ..bytes = _jpeg(3);
      final cache = MemoryHomeCoverCache();
      // Bootstrap can confirm the cover before the profile load names the
      // owner, so that first refresh cannot record the context itself.
      final controller = AppController(
        homeCoverRepository: repository,
        homeCoverCache: cache,
      )..debugSetAuthState(
        status: AppAuthStatus.authenticated,
        supabaseReady: true,
        currentSpaceId: 'space-1',
      );

      await controller.refreshHomeCover(force: true);
      expect(controller.homeCoverStatus, HomeCoverStatus.synced);
      expect(await cache.readContext(ownerProfileId: 'user-1'), isNull);

      controller.debugSeedLoadedProfile(
        userId: 'user-1',
        currentSpaceId: 'space-1',
      );
      await controller.refreshHomeCover();

      final context = await cache.readContext(ownerProfileId: 'user-1');
      expect(context?.coupleSpaceId, 'space-1');
      expect(context?.version, 3);
    });

    test('a server-side removal clears the stored context', () async {
      final repository = _FakeCoverRepository()..cover = _cover(3);
      final cache = MemoryHomeCoverCache();
      final controller = _controller(repository: repository, cache: cache);
      await controller.refreshHomeCover(force: true);

      repository.cover = null;
      await controller.refreshHomeCover(force: true);

      expect(await cache.readContext(ownerProfileId: 'user-1'), isNull);
    });

    test('signing out releases every cached cover and the context', () async {
      final repository = _FakeCoverRepository();
      final cache = MemoryHomeCoverCache();
      await cache.write(
        coupleSpaceId: 'space-1',
        version: 1,
        bytes: _jpeg(1),
      );
      await cache.write(
        coupleSpaceId: 'space-2',
        version: 2,
        bytes: _jpeg(2),
      );
      await cache.writeContext(
        const HomeCoverContext(
          coupleSpaceId: 'space-1',
          ownerProfileId: 'user-1',
          version: 1,
        ),
      );
      final controller = _controller(repository: repository, cache: cache);

      await controller.debugClearSessionForTest();

      expect(cache.entries, isEmpty);
      expect(await cache.readContext(ownerProfileId: 'user-1'), isNull);
    });
  });
}
