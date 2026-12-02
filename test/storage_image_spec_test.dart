import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:between_us/data/media_cache.dart';
import 'package:between_us/data/signed_url_cache.dart';
import 'package:between_us/shared/widgets/cached_storage_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Minimal truecolor PNG writer. Generating fixtures synchronously keeps the
/// aspect-ratio tests independent of the engine; only real decoding needs the
/// async engine, and that is isolated in [runAsync].
final List<int> _crcTable = List<int>.generate(256, (int n) {
  var c = n;
  for (var k = 0; k < 8; k += 1) {
    c = (c & 1) == 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int _crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final byte in bytes) {
    c = _crcTable[(c ^ byte) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}

Uint8List _pngBytes(int width, int height) {
  final raw = BytesBuilder();
  for (var y = 0; y < height; y += 1) {
    raw.addByte(0); // no per-row filter
    for (var x = 0; x < width; x += 1) {
      raw
        ..addByte(0x3B)
        ..addByte(0x6E)
        ..addByte(0xA5);
    }
  }
  final out = BytesBuilder();
  out.add(const <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

  void chunk(String type, List<int> data) {
    final length = ByteData(4)..setUint32(0, data.length);
    out.add(length.buffer.asUint8List());
    final payload = <int>[...type.codeUnits, ...data];
    out.add(payload);
    final crc = ByteData(4)..setUint32(0, _crc32(payload));
    out.add(crc.buffer.asUint8List());
  }

  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 2) // truecolor
    ..setUint8(10, 0)
    ..setUint8(11, 0)
    ..setUint8(12, 0);
  chunk('IHDR', header.buffer.asUint8List());
  chunk('IDAT', ZLibEncoder().convert(raw.takeBytes()));
  chunk('IEND', const <int>[]);
  return out.takeBytes();
}

Future<ui.Image> _decode(
  WidgetTester tester,
  Uint8List bytes, {
  int? targetWidth,
  int? targetHeight,
}) async {
  final image = await tester.runAsync(() async {
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
    );
    final frame = await codec.getNextFrame();
    final decoded = frame.image;
    codec.dispose();
    return decoded;
  });
  return image!;
}

class _MemoryStore implements MediaBytesStore {
  final Map<String, Uint8List> entries = <String, Uint8List>{};
  final List<String> purgedPrefixes = <String>[];

  @override
  Future<Uint8List?> read(String key) async => entries[key];

  @override
  Future<void> write(String key, Uint8List bytes) async {
    entries[key] = bytes;
  }

  @override
  Future<void> remove(String key) async {
    entries.remove(key);
  }

  @override
  Future<void> purgePrefix(String keyPrefix) async {
    purgedPrefixes.add(keyPrefix);
    entries.removeWhere((key, _) => key.startsWith(keyPrefix));
  }

  @override
  Future<void> purgeAll() async {
    entries.clear();
  }
}

class _Signer {
  _Signer({this.failFirst = false});

  int calls = 0;
  bool failFirst;

  Future<String> sign({
    required String bucket,
    required String objectPath,
    required int expiresInSeconds,
  }) async {
    calls += 1;
    if (failFirst) {
      failFirst = false;
      throw StateError('signing temporarily unavailable');
    }
    return 'https://storage.test/$bucket/$objectPath?t=$calls';
  }
}

class _Fetcher {
  _Fetcher(this.bytes, {this.failFirst = false, this.byPath});

  int calls = 0;
  bool failFirst;
  final Uint8List bytes;
  final Map<String, Uint8List>? byPath;

  Future<Uint8List?> fetch({
    required String bucket,
    required String objectPath,
    required String signedUrl,
  }) async {
    calls += 1;
    if (failFirst) {
      failFirst = false;
      throw const SocketException('temporary network failure');
    }
    return byPath?[objectPath] ?? bytes;
  }
}

MediaCache _cache({
  required _MemoryStore memory,
  required _MemoryStore disk,
  required _Signer signer,
  required _Fetcher fetcher,
}) {
  return MediaCache(
    memory: memory,
    disk: disk,
    signedUrls: SignedUrlCache(signer: signer.sign),
    fetcher: fetcher.fetch,
  );
}

Future<BuildContext> _context(WidgetTester tester, {double ratio = 3}) async {
  late BuildContext captured;
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(devicePixelRatio: ratio),
      child: Builder(
        builder: (context) {
          captured = context;
          return const SizedBox.shrink();
        },
      ),
    ),
  );
  return captured;
}

/// Lets real async work (image download + decode) finish, then renders the
/// frames that arrived. `pumpAndSettle` never returns while a placeholder
/// animation is on screen, so frames are advanced a bounded number of times.
Future<void> _pumpUntilLoaded(WidgetTester tester, Widget app) async {
  await tester.runAsync(() async {
    await tester.pumpWidget(app);
    await Future<void>.delayed(const Duration(milliseconds: 200));
  });
  for (var i = 0; i < 20; i += 1) {
    await tester.pump(const Duration(milliseconds: 20));
    final images = tester.widgetList<RawImage>(find.byType(RawImage));
    if (images.isNotEmpty && images.every((image) => image.image != null)) {
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('display contract', () {
    test('every role pins fit and corner radius', () {
      expect(StorageImageSpec.grid.fit, BoxFit.cover);
      expect(StorageImageSpec.grid.borderRadius, 12);
      expect(StorageImageSpec.thumbnail.fit, BoxFit.cover);
      expect(StorageImageSpec.thumbnail.borderRadius, 12);
      expect(StorageImageSpec.cover.fit, BoxFit.cover);
      expect(StorageImageSpec.cover.borderRadius, isNull);
      expect(StorageImageSpec.avatar.fit, BoxFit.cover);
      expect(StorageImageSpec.avatar.borderRadius, 999);
      expect(StorageImageSpec.viewer.fit, BoxFit.contain);
      expect(StorageImageSpec.viewer.borderRadius, isNull);
      for (final role in StorageImageRole.values) {
        expect(StorageImageSpec.of(role).role, role);
      }
    });

    testWidgets('decode helper honours device pixel ratio', (tester) async {
      final context = await _context(tester, ratio: 3);
      expect(decodePixels(context, 100), 300);
      expect(decodePixels(context, 12.5), 38);
    });

    testWidgets('grid and viewer decode along a single axis', (tester) async {
      final context = await _context(tester);
      expect(
        decodeTargetPixels(
          context,
          const Size(120, 120),
          ImageDecodePolicy.fitWidth,
        ),
        360,
      );
      expect(
        decodeTargetPixels(
          context,
          const Size(400, 300),
          ImageDecodePolicy.fitLongestEdge,
        ),
        1200,
      );
      expect(
        decodeTargetPixels(
          context,
          const Size(400, 300),
          ImageDecodePolicy.zoomedLongestEdge,
        ),
        kMaxZoomDecodeEdge,
      );
    });
  });

  group('aspect ratio regression (0.3.8 stretch bug)', () {
    testWidgets('16:9 landscape keeps its ratio at a square tile width', (
      tester,
    ) async {
      final bytes = _pngBytes(160, 90);
      final single = await _decode(tester, bytes, targetWidth: 64);
      expect(single.width, 64);
      expect(single.height, 36);
      single.dispose();

      // The 0.3.8 defect: both axes at once rescales into that exact box.
      final both = await _decode(
        tester,
        bytes,
        targetWidth: 64,
        targetHeight: 64,
      );
      expect(both.width, 64);
      expect(both.height, 64);
      both.dispose();
    });

    testWidgets('9:16 portrait keeps its ratio', (tester) async {
      final bytes = _pngBytes(90, 160);
      final image = await _decode(tester, bytes, targetWidth: 64);
      expect(image.width, 64);
      expect(image.height / image.width, closeTo(160 / 90, 0.05));
      expect(image.height, greaterThan(image.width));
      image.dispose();
    });

    testWidgets('1:1 square stays square', (tester) async {
      final bytes = _pngBytes(100, 100);
      final image = await _decode(tester, bytes, targetWidth: 64);
      expect(image.width, 64);
      expect(image.height, 64);
      image.dispose();
    });
  });

  group('cached storage image', () {
    testWidgets('mixed grid renders cover tiles and downloads each once', (
      tester,
    ) async {
      final memory = _MemoryStore();
      final disk = _MemoryStore();
      final signer = _Signer();
      final landscape = _pngBytes(160, 90);
      final portrait = _pngBytes(90, 160);
      final square = _pngBytes(100, 100);
      final fetcher = _Fetcher(
        landscape,
        byPath: {
          'space/a.jpg': landscape,
          'space/b.jpg': portrait,
          'space/c.jpg': square,
        },
      );
      final cache = _cache(
        memory: memory,
        disk: disk,
        signer: signer,
        fetcher: fetcher,
      );
      final signedUrls = SignedUrlCache(signer: signer.sign);

      final app = MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              for (final path in ['space/a.jpg', 'space/b.jpg', 'space/c.jpg'])
                SizedBox(
                  width: 100,
                  height: 100,
                  child: CachedStorageImage(
                    bucket: 'memory-media',
                    objectPath: path,
                    role: StorageImageRole.grid,
                    mediaCache: cache,
                    signedUrls: signedUrls,
                  ),
                ),
            ],
          ),
        ),
      );
      await _pumpUntilLoaded(tester, app);

      final tiles = tester.widgetList<RawImage>(find.byType(RawImage)).toList();
      expect(tiles, hasLength(3));
      for (final tile in tiles) {
        expect(tile.fit, BoxFit.cover);
        expect(tile.image, isNotNull);
      }
      final ratios = tiles
          .map((tile) => tile.image!.width / tile.image!.height)
          .toList();
      // BoxFit.cover crops; it never rescales the decoded bitmap to the slot.
      expect(ratios[0], closeTo(160 / 90, 0.05));
      expect(ratios[1], closeTo(90 / 160, 0.05));
      expect(ratios[2], closeTo(1, 0.02));
      expect(fetcher.calls, 3);
    });

    testWidgets('viewer role renders contain, never crop', (tester) async {
      final memory = _MemoryStore();
      final disk = _MemoryStore();
      final signer = _Signer();
      final cache = _cache(
        memory: memory,
        disk: disk,
        signer: signer,
        fetcher: _Fetcher(_pngBytes(90, 160)),
      );

      final app = MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            height: 400,
            child: CachedStorageImage(
              bucket: 'memory-media',
              objectPath: 'space/viewer.jpg',
              role: StorageImageRole.viewer,
              mediaCache: cache,
              signedUrls: SignedUrlCache(signer: signer.sign),
            ),
          ),
        ),
      );
      await _pumpUntilLoaded(tester, app);

      final raw = tester.widget<RawImage>(find.byType(RawImage));
      expect(raw.fit, BoxFit.contain);
      expect(raw.image, isNotNull);
      // A portrait original stays portrait: contain never rewrites the ratio.
      expect(raw.image!.height, greaterThan(raw.image!.width));
    });

    testWidgets('a transient signing failure recovers without an error UI', (
      tester,
    ) async {
      final memory = _MemoryStore();
      final disk = _MemoryStore();
      final signer = _Signer(failFirst: true);
      final fetcher = _Fetcher(_pngBytes(120, 60));

      final app = MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 100,
            height: 100,
            child: CachedStorageImage(
              bucket: 'memory-media',
              objectPath: 'space/missing.jpg',
              role: StorageImageRole.grid,
              mediaCache: _cache(
                memory: memory,
                disk: disk,
                signer: signer,
                fetcher: fetcher,
              ),
              signedUrls: SignedUrlCache(signer: signer.sign),
              errorBuilder: (context, error, stackTrace) =>
                  const Text('load failed'),
            ),
          ),
        ),
      );
      await _pumpUntilLoaded(tester, app);

      expect(find.text('load failed'), findsNothing);
      expect(find.byType(RawImage), findsOneWidget);
      expect(fetcher.calls, 1);
    });
  });

  group('cache behaviour', () {
    testWidgets('first load downloads once, second hits the cache', (
      tester,
    ) async {
      final memory = _MemoryStore();
      final disk = _MemoryStore();
      final signer = _Signer();
      final fetcher = _Fetcher(_pngBytes(64, 64));
      final cache = _cache(
        memory: memory,
        disk: disk,
        signer: signer,
        fetcher: fetcher,
      );

      final first = await cache.bytes(
        bucket: 'memory-media',
        objectPath: 'space/hit.jpg',
      );
      final second = await cache.bytes(
        bucket: 'memory-media',
        objectPath: 'space/hit.jpg',
      );
      expect(first, isNotNull);
      expect(second, isNotNull);
      expect(fetcher.calls, 1);
      expect(signer.calls, 1);
    });

    testWidgets('invalidate forces a fresh download', (tester) async {
      final memory = _MemoryStore();
      final disk = _MemoryStore();
      final signer = _Signer();
      final fetcher = _Fetcher(_pngBytes(64, 64));
      final cache = _cache(
        memory: memory,
        disk: disk,
        signer: signer,
        fetcher: fetcher,
      );

      await cache.bytes(bucket: 'memory-media', objectPath: 'space/x.jpg');
      await cache.invalidate(
        bucket: 'memory-media',
        objectPath: 'space/x.jpg',
      );
      await cache.bytes(bucket: 'memory-media', objectPath: 'space/x.jpg');
      expect(fetcher.calls, 2);
    });

    testWidgets('a failed download returns null and recovers on retry', (
      tester,
    ) async {
      final memory = _MemoryStore();
      final disk = _MemoryStore();
      final signer = _Signer();
      final fetcher = _Fetcher(_pngBytes(64, 64), failFirst: true);
      final cache = _cache(
        memory: memory,
        disk: disk,
        signer: signer,
        fetcher: fetcher,
      );

      final failed = await cache.bytes(
        bucket: 'memory-media',
        objectPath: 'space/retry.jpg',
      );
      expect(failed, isNull);

      final recovered = await cache.bytes(
        bucket: 'memory-media',
        objectPath: 'space/retry.jpg',
      );
      expect(recovered, isNotNull);
      expect(fetcher.calls, 2);
    });

    testWidgets('an expired signature is minted again', (tester) async {
      var now = DateTime(2026, 11, 2, 8);
      final signer = _Signer();
      // Entries are refreshed ten minutes before expiry, so the ttl must clear
      // that skew or every entry would be unusable the instant it is minted.
      final signedUrls = SignedUrlCache(
        signer: signer.sign,
        ttl: const Duration(hours: 1),
        clock: () => now,
      );

      await signedUrls.resolveOne(
        bucket: 'memory-media',
        objectPath: 'space/sig.jpg',
      );
      await signedUrls.resolveOne(
        bucket: 'memory-media',
        objectPath: 'space/sig.jpg',
      );
      expect(signer.calls, 1, reason: 'a fresh entry is reused');

      now = now.add(const Duration(hours: 3));
      await signedUrls.resolveOne(
        bucket: 'memory-media',
        objectPath: 'space/sig.jpg',
      );
      expect(signer.calls, 2, reason: 'an expired entry is minted again');
    });

    testWidgets('account switch isolates bytes and purges the old scope', (
      tester,
    ) async {
      final memory = _MemoryStore();
      final disk = _MemoryStore();
      final signer = _Signer();
      final fetcher = _Fetcher(_pngBytes(64, 64));
      final cache = _cache(
        memory: memory,
        disk: disk,
        signer: signer,
        fetcher: fetcher,
      );

      await cache.setScope('u:user-a');
      await cache.bytes(bucket: 'memory-media', objectPath: 'space/iso.jpg');
      expect(cache.scope, 'u:user-a');
      expect(memory.purgedPrefixes, isEmpty);

      await cache.setScope('u:user-b');
      expect(memory.purgedPrefixes, contains('u:user-a/'));
      expect(disk.purgedPrefixes, contains('u:user-a/'));
      await cache.bytes(bucket: 'memory-media', objectPath: 'space/iso.jpg');
      expect(fetcher.calls, 2);
    });

    testWidgets('couple-space switch changes the cache key', (tester) async {
      final inSpaceOne = mediaCacheKey(
        'memory-media',
        'space/photo.jpg',
        scope: 'u:user-a/s:space-1',
      );
      final inSpaceTwo = mediaCacheKey(
        'memory-media',
        'space/photo.jpg',
        scope: 'u:user-a/s:space-2',
      );
      expect(inSpaceOne, isNot(inSpaceTwo));
      expect(inSpaceOne, startsWith('u:user-a/s:space-1/'));
      expect(mediaCacheKey('b', 'p'), 'b/p');
    });

    testWidgets('sign-out scope reset leaves no previous-account bytes', (
      tester,
    ) async {
      final memory = _MemoryStore();
      final disk = _MemoryStore();
      final signer = _Signer();
      final cache = _cache(
        memory: memory,
        disk: disk,
        signer: signer,
        fetcher: _Fetcher(_pngBytes(64, 64)),
      );

      await cache.setScope('u:user-a/s:space-1');
      await cache.bytes(bucket: 'memory-media', objectPath: 'space/p.jpg');
      expect(
        memory.entries.keys.single,
        startsWith('u:user-a/s:space-1/'),
      );

      await cache.setScope('');
      expect(memory.purgedPrefixes, contains('u:user-a/s:space-1/'));
      await cache.bytes(bucket: 'memory-media', objectPath: 'space/p.jpg');
      expect(
        memory.entries.keys.where((key) => key.startsWith('u:user-a/')),
        isEmpty,
      );
    });
  });

  group('repository guard', () {
    test('no widget decodes both dimensions any more', () {
      final offenders = <String>[];
      final files = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'));

      for (final file in files) {
        final source = file.readAsStringSync();
        if (source.contains('cacheHeight')) {
          offenders.add('${file.path}: cacheHeight');
        }
        for (final match in RegExp(
          r'ResizeImage\.resizeIfNeeded\(',
        ).allMatches(source)) {
          final window = source.substring(
            match.start,
            (match.start + 240).clamp(0, source.length),
          );
          if (!RegExp(
            r'resizeIfNeeded\(\s*[^,]+,\s*null\s*,',
          ).hasMatch(window)) {
            offenders.add('${file.path}: resizeIfNeeded without null height');
          }
        }
      }

      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });
  });
}
