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
import 'package:between_us/features/home/home_cover.dart';
import 'package:between_us/features/home/home_screen.dart';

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

  @override
  Future<List<CoverPhoto>> fetchAlbum(String coupleSpaceId) async => album;

  @override
  Future<CoverPhoto> addPhoto({
    required String coupleSpaceId,
    required String uploaderId,
    required Uint8List bytes,
    required CoverImageType type,
    required String clientRequestId,
  }) async =>
      throw UnimplementedError();

  @override
  Future<CoverPhoto> deletePhoto({
    required String photoId,
    required int revision,
  }) async =>
      throw UnimplementedError();

  @override
  Future<List<CoverPhoto>> reorderPhotos({
    required String coupleSpaceId,
    required List<String> photoIds,
  }) async =>
      throw UnimplementedError();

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

Widget _harness(AppController controller) {
  return AppScope(
    controller: controller,
    child: MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SafeArea(
          child: HomeScreen(
            onOpenCalendar: () {},
            onOpenPlansNotes: () {},
            onOpenUs: () {},
            onCreatePlan: () {},
            onWriteNote: () {},
          ),
        ),
      ),
    ),
  );
}

AppController _app(CoverAlbumController album) {
  final controller = AppController(coverAlbum: album);
  controller.debugSetAuthState(
    status: AppAuthStatus.authenticated,
    supabaseReady: false,
    displayName: 'Xiaoman',
    gender: AppController.genderFemale,
    selfProfileId: 'self-profile-id',
    currentSpaceId: 'space-1',
    memberCount: 2,
    partnerDisplayName: 'Ache',
  );
  return controller;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    _pngBytes = await _encodeRealPng();
  });

  testWidgets('the hero rotates the shared album instead of one photo', (
    tester,
  ) async {
    final repo = _FakeRepository()
      ..album = [_photo('a', 0), _photo('b', 1)];
    final album = await _album(repo);

    await tester.pumpWidget(_harness(_app(album)));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('cover-carousel')), findsOneWidget);
    expect(find.byKey(const ValueKey('cover-page-a')), findsOneWidget);
    // The typography empty state must not sit on top of real photos.
    expect(find.byKey(const ValueKey('home-cover-empty')), findsNothing);
    expect(find.text('管理封面'), findsOneWidget);
  });

  testWidgets('an album with no photos keeps the existing paper cover', (
    tester,
  ) async {
    final album = await _album(_FakeRepository());

    await tester.pumpWidget(_harness(_app(album)));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('cover-carousel')), findsNothing);
    expect(find.byKey(const ValueKey('home-cover-empty')), findsOneWidget);
  });

  testWidgets('the hero overlay does not swallow carousel swipes', (
    tester,
  ) async {
    final repo = _FakeRepository()
      ..album = [_photo('a', 0), _photo('b', 1)];
    final album = await _album(repo);

    await tester.pumpWidget(_harness(_app(album)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('cover-page-a')), findsOneWidget);

    // Swipe at the carousel centre, which is exactly where the legibility
    // gradient paints. Without IgnorePointer the DecoratedBox hit-tests true
    // there and the drag never reaches the PageView.
    await tester.drag(
      find.byKey(const ValueKey('cover-carousel')),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('cover-page-b')), findsOneWidget);
  });
}
