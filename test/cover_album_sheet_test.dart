import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/data/cover_album_cache.dart';
import 'package:between_us/data/cover_album_repository.dart';
import 'package:between_us/data/cover_upload_queue.dart';
import 'package:between_us/features/home/cover_album.dart';
import 'package:between_us/features/home/cover_album_controller.dart';
import 'package:between_us/features/home/cover_album_sheet.dart';
import 'package:between_us/features/home/home_cover.dart';

late Uint8List _pngBytes;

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
  Future<Uint8List> downloadPhoto(String storagePath) async => _pngBytes;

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

/// Records what the sheet asked the picker for, so tests never touch a channel.
class _Picker {
  List<CoverPhotoDraft> next = const [];
  int calls = 0;

  Future<List<CoverPhotoDraft>> pick() async {
    calls++;
    return next;
  }
}

Future<void> _openSheet(
  WidgetTester tester, {
  required CoverAlbumController album,
  required _Picker picker,
  bool settle = true,
}) async {
  final app = AppController();
  app.debugSetAuthState(status: AppAuthStatus.authenticated);
  await tester.pumpWidget(
    AppScope(
      controller: app,
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: CoverAlbumSheet(album: album, onPickPhotos: picker.pick),
        ),
      ),
    ),
  );
  // A pending row spins an indeterminate indicator that never settles, so
  // callers with queued uploads pump a fixed number of frames instead.
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    _pngBytes = await _encodeRealPng();
  });

  testWidgets('lists every synced photo in album order', (tester) async {
    final repo = _FakeRepository()
      ..album = [_photo('a', 0), _photo('b', 1), _photo('c', 2)];
    final album = await _album(repo);

    await _openSheet(tester, album: album, picker: _Picker());

    expect(find.text('共 3 张'), findsOneWidget);
    expect(find.byKey(const ValueKey('cover-album-item-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('cover-album-item-c')), findsOneWidget);
    final aY = tester.getTopLeft(
      find.byKey(const ValueKey('cover-album-item-a')),
    ).dy;
    final cY = tester.getTopLeft(
      find.byKey(const ValueKey('cover-album-item-c')),
    ).dy;
    expect(aY, lessThan(cY));
  });

  testWidgets('uploads what the picker returns', (tester) async {
    final repo = _FakeRepository();
    final album = await _album(repo);
    final picker = _Picker()
      ..next = [CoverPhotoDraft(bytes: _pngBytes, type: CoverImageType.png)];

    await _openSheet(tester, album: album, picker: picker);
    await tester.tap(find.byKey(const ValueKey('cover-album-add')));
    await tester.pumpAndSettle();

    expect(picker.calls, 1);
    expect(album.photos, hasLength(1));
    expect(find.text('共 1 张'), findsOneWidget);
  });

  testWidgets('dragging a handle saves the new order', (tester) async {
    final repo = _FakeRepository()
      ..album = [_photo('a', 0), _photo('b', 1), _photo('c', 2)];
    final album = await _album(repo);

    await _openSheet(tester, album: album, picker: _Picker());
    // One continuous jump only moves a single slot: the proxy recomputes its
    // target between frames, so the handle has to travel in steps.
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('cover-album-drag-a'))),
    );
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(0, 50));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(repo.reorderCalls, 1);
    expect(repo.lastReorder, ['b', 'c', 'a']);
    expect(album.photos.map((p) => p.id), ['b', 'c', 'a']);
  });

  testWidgets('removes a photo only after the confirm dialog', (tester) async {
    final repo = _FakeRepository()
      ..album = [_photo('a', 0), _photo('b', 1)];
    final album = await _album(repo);

    await _openSheet(tester, album: album, picker: _Picker());
    await tester.tap(find.byKey(const ValueKey('cover-album-remove-b')));
    await tester.pumpAndSettle();

    expect(find.text('移除这张照片'), findsOneWidget);
    expect(repo.deleteCalls, 0);

    await tester.tap(find.byKey(const ValueKey('cover-album-delete-confirm')));
    await tester.pumpAndSettle();

    expect(repo.deleteCalls, 1);
    expect(album.photos.map((p) => p.id), ['a']);
  });

  testWidgets('cancelling the confirm dialog keeps the photo', (tester) async {
    final repo = _FakeRepository()
      ..album = [_photo('a', 0), _photo('b', 1)];
    final album = await _album(repo);

    await _openSheet(tester, album: album, picker: _Picker());
    await tester.tap(find.byKey(const ValueKey('cover-album-remove-b')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cover-album-delete-cancel')));
    await tester.pumpAndSettle();

    expect(repo.deleteCalls, 0);
    expect(album.photos.map((p) => p.id), ['a', 'b']);
  });

  testWidgets('a queued photo shows a pending row that retry can flush', (
    tester,
  ) async {
    final repo = _FakeRepository()..offlineAdd = true;
    final album = await _album(repo);
    await album.addPhotos([
      CoverPhotoDraft(bytes: _pngBytes, type: CoverImageType.png),
    ]);

    await _openSheet(tester, album: album, picker: _Picker(), settle: false);
    expect(find.text('等待同步'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('cover-album-pending-0')),
      findsOneWidget,
    );

    repo.offlineAdd = false;
    await tester.tap(find.byKey(const ValueKey('cover-album-retry')));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }

    expect(album.pendingUploads, isEmpty);
    expect(album.photos, hasLength(1));
    expect(find.text('等待同步'), findsNothing);
  });

  testWidgets('adding stops at the 12 photo cap', (tester) async {
    final repo = _FakeRepository()
      ..album = [for (var i = 0; i < 12; i++) _photo('p$i', i)];
    final album = await _album(repo);
    final picker = _Picker();

    await _openSheet(tester, album: album, picker: picker);
    await tester.tap(find.byKey(const ValueKey('cover-album-add')));
    await tester.pumpAndSettle();

    expect(picker.calls, 0);
    expect(find.text('封面最多 12 张，先移除一张再添加'), findsOneWidget);
  });
}
