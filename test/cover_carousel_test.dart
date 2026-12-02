import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_strings.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/data/cover_album_cache.dart';
import 'package:between_us/data/cover_album_repository.dart';
import 'package:between_us/data/cover_upload_queue.dart';
import 'package:between_us/features/home/cover_album.dart';
import 'package:between_us/features/home/cover_album_controller.dart';
import 'package:between_us/features/home/cover_carousel.dart';
import 'package:between_us/features/home/home_cover.dart';

late Uint8List _pngBytes;

/// A real 2x2 PNG. Image.memory rejects hand-rolled bytes, and a decode failure
/// would drown the assertions below in framework exceptions.
Future<Uint8List> _encodeRealPng() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 2, 2),
    Paint()..color = const Color(0xFFE7B8B0),
  );
  final image = await recorder.endRecording().toImage(2, 2);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

Uint8List get _png => _pngBytes;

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

class _FakeRepository implements CoverAlbumRepository {
  List<CoverPhoto> album = [];
  bool offlineAdd = false;
  int reorderCalls = 0;
  int deleteCalls = 0;
  List<String>? lastReorder;

  @override
  Future<List<CoverPhoto>> fetchAlbum(String coupleSpaceId) async => album;

  @override
  Future<CoverPhoto> addPhoto({
    required String coupleSpaceId,
    required String uploaderId,
    required Uint8List bytes,
    required CoverImageType type,
    required String clientRequestId,
  }) async {
    if (offlineAdd) throw const HomeCoverException(HomeCoverErrorKind.offline);
    final photo = CoverPhoto(
      id: 'srv-$clientRequestId',
      coupleSpaceId: coupleSpaceId,
      storagePath: '$coupleSpaceId/$uploaderId/$clientRequestId.png',
      sortIndex: album.length,
      revision: 1,
      uploadedBy: uploaderId,
      createdAt: null,
      updatedAt: null,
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
    final index = album.indexWhere((p) => p.id == photoId);
    return album.removeAt(index);
  }

  @override
  Future<List<CoverPhoto>> reorderPhotos({
    required String coupleSpaceId,
    required List<String> photoIds,
  }) async {
    reorderCalls++;
    lastReorder = photoIds;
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
  Future<Uint8List> downloadPhoto(String storagePath) async =>
      _png;

  @override
  Future<void> deleteObjectQuietly(String storagePath) async {}
}

Future<CoverAlbumController> _album(_FakeRepository repo) async {
  final controller = CoverAlbumController(
    repository: repo,
    cache: MemoryCoverAlbumCache(),
    queueStore: MemoryCoverUploadQueueStore(),
  );
  controller.attach(coupleSpaceId: 'space-1', ownerId: 'owner-1');
  await controller.refresh();
  return controller;
}

Widget _carouselHarness(CoverAlbumController album) {
  return MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 360,
          child: Builder(
            builder: (context) => CoverCarousel(
              album: album,
              strings: AppStrings.of(context),
            ),
          ),
        ),
      ),
    ),
  );
}

/// AppStrings.of needs an AppScope, so tests wrap the app in one.
Widget _scoped(Widget child) {
  final controller = AppController();
  controller.debugSetAuthState(status: AppAuthStatus.authenticated);
  return AppScope(controller: controller, child: child);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    _pngBytes = await _encodeRealPng();
  });

  testWidgets('shows one dot-free page for a single photo', (tester) async {
    final repo = _FakeRepository()..album = [_photo('a', 0)];
    final album = await _album(repo);

    await tester.pumpWidget(_scoped(_carouselHarness(album)));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('cover-carousel')), findsOneWidget);
    expect(find.byKey(const ValueKey('cover-page-a')), findsOneWidget);
    // One photo must not advertise a pager.
    expect(find.byKey(const ValueKey('cover-carousel-dots')), findsNothing);
  });

  testWidgets('advances to the next photo after five seconds', (tester) async {
    final repo = _FakeRepository()
      ..album = [_photo('a', 0), _photo('b', 1), _photo('c', 2)];
    final album = await _album(repo);

    await tester.pumpWidget(_scoped(_carouselHarness(album)));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('cover-carousel-dots')), findsOneWidget);
    final center = tester.getCenter(find.byKey(const ValueKey('cover-carousel')));

    expect(tester.getCenter(find.byKey(const ValueKey('cover-page-a'))).dx,
        closeTo(center.dx, 1));

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(tester.getCenter(find.byKey(const ValueKey('cover-page-b'))).dx,
        closeTo(center.dx, 1));
  });

  testWidgets('waits ten seconds after a manual swipe before resuming',
      (tester) async {
    final repo = _FakeRepository()
      ..album = [_photo('a', 0), _photo('b', 1), _photo('c', 2)];
    final album = await _album(repo);

    await tester.pumpWidget(_scoped(_carouselHarness(album)));
    await tester.pumpAndSettle();
    final center = tester.getCenter(find.byKey(const ValueKey('cover-carousel')));

    await tester.drag(find.byKey(const ValueKey('cover-carousel')),
        const Offset(-360, 0));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.byKey(const ValueKey('cover-page-b'))).dx,
        closeTo(center.dx, 1));

    // Autoplay is paused: five seconds later it is still on the swiped page.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.byKey(const ValueKey('cover-page-b'))).dx,
        closeTo(center.dx, 1));

    // Ten quiet seconds, then the five second cadence resumes on its own.
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.byKey(const ValueKey('cover-page-c'))).dx,
        closeTo(center.dx, 1));
  });

  testWidgets('shows a queued photo as a page waiting to sync', (tester) async {
    final repo = _FakeRepository()..offlineAdd = true;
    final album = await _album(repo);
    await album.addPhotos(
      [CoverPhotoDraft(bytes: _png, type: CoverImageType.png)],
    );

    await tester.pumpWidget(_scoped(_carouselHarness(album)));
    // The pending page spins an indeterminate progress indicator, which never
    // settles, so pump a fixed number of frames instead of pumpAndSettle.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }

    expect(
      find.byKey(const ValueKey('cover-page-pending-0')),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    expect(find.text('正在同步…'), findsOneWidget);
  });
}
