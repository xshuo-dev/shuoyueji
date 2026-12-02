import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/data/signed_url_cache.dart';

/// Records signing traffic so the tests never touch Supabase or the network.
class _FakeSigner {
  _FakeSigner({this.delay = Duration.zero, this.failFirst = false});

  final Duration delay;
  final bool failFirst;

  int calls = 0;
  int _active = 0;
  int maxActive = 0;
  final List<String> requested = <String>[];
  final List<int> expiries = <int>[];

  Future<String> sign({
    required String bucket,
    required String objectPath,
    required int expiresInSeconds,
  }) async {
    calls++;
    requested.add('$bucket/$objectPath');
    expiries.add(expiresInSeconds);
    if (failFirst && calls == 1) {
      throw StateError('signing rejected');
    }
    _active++;
    if (_active > maxActive) maxActive = _active;
    try {
      if (delay > Duration.zero) {
        await Future<void>.delayed(delay);
      } else {
        await Future<void>.value();
      }
      return 'https://cdn.test/$bucket/$objectPath?token=$calls';
    } finally {
      _active--;
    }
  }
}

class _Clock {
  DateTime now = DateTime(2026, 10, 31, 20);

  DateTime call() => now;

  void advance(Duration delta) {
    now = now.add(delta);
  }
}

void main() {
  group('SignedUrlCache single-flight', () {
    test(
      'concurrent callers for one path share a single signing request',
      () async {
        final signer = _FakeSigner(delay: const Duration(milliseconds: 20));
        final clock = _Clock();
        final cache = SignedUrlCache(signer: signer.sign, clock: clock.call);

        final results = await Future.wait([
          for (var i = 0; i < 6; i++)
            cache.resolveOne(bucket: 'note-images', objectPath: 'space/a.jpg'),
        ]);

        expect(signer.calls, 1);
        expect(results.map((signed) => signed.url).toSet(), hasLength(1));
        expect(cache.length, 1);
        expect(cache.pendingSigns, 0);
      },
    );

    test('a cached signature is reused without another request', () async {
      final signer = _FakeSigner();
      final cache = SignedUrlCache(signer: signer.sign, clock: _Clock().call);

      final first = await cache.resolveOne(
        bucket: 'note-images',
        objectPath: 'space/a.jpg',
      );
      final second = await cache.resolveOne(
        bucket: 'note-images',
        objectPath: 'space/a.jpg',
      );

      expect(signer.calls, 1);
      expect(identical(first, second), isTrue);
    });

    test(
      'a failed signing request is not cached and clears its slot',
      () async {
        final signer = _FakeSigner(failFirst: true);
        final cache = SignedUrlCache(signer: signer.sign, clock: _Clock().call);

        await expectLater(
          cache.resolveOne(bucket: 'note-images', objectPath: 'space/a.jpg'),
          throwsA(isA<StateError>()),
        );
        expect(cache.pendingSigns, 0);
        expect(cache.length, 0);

        final signed = await cache.resolveOne(
          bucket: 'note-images',
          objectPath: 'space/a.jpg',
        );

        expect(signed.url, isNotEmpty);
        expect(signer.calls, 2);
      },
    );
  });

  group('SignedUrlCache expiry', () {
    test('signs with the unified 24h TTL', () async {
      final signer = _FakeSigner();
      final clock = _Clock();
      final cache = SignedUrlCache(signer: signer.sign, clock: clock.call);

      final signed = await cache.resolveOne(
        bucket: 'note-images',
        objectPath: 'space/a.jpg',
      );

      expect(kSignedMediaUrlTtlSeconds, 86400);
      expect(signer.expiries.single, 86400);
      expect(signed.expiresAt, clock.now.add(const Duration(hours: 24)));
    });

    test(
      'a signature is still usable until the 10 minute refresh skew',
      () async {
        final signer = _FakeSigner();
        final clock = _Clock();
        final cache = SignedUrlCache(signer: signer.sign, clock: clock.call);

        final signed = await cache.resolveOne(
          bucket: 'couple-covers',
          objectPath: 'space/cover.jpg',
        );

        expect(
          signed.isUsableAt(
            clock.now
                .add(const Duration(hours: 24))
                .subtract(const Duration(minutes: 11)),
          ),
          isTrue,
        );
        expect(
          signed.isUsableAt(
            clock.now
                .add(const Duration(hours: 24))
                .subtract(const Duration(minutes: 5)),
          ),
          isFalse,
        );
      },
    );

    test(
      're-signs from inside the skew window instead of using the entry',
      () async {
        final signer = _FakeSigner();
        final clock = _Clock();
        final cache = SignedUrlCache(signer: signer.sign, clock: clock.call);

        final first = await cache.resolveOne(
          bucket: 'note-images',
          objectPath: 'space/a.jpg',
        );

        clock.advance(const Duration(hours: 24) - const Duration(minutes: 20));
        final stillFresh = await cache.resolveOne(
          bucket: 'note-images',
          objectPath: 'space/a.jpg',
        );
        expect(signer.calls, 1);
        expect(stillFresh.url, first.url);

        // Cross into the 10 minute refresh skew: the next resolve must re-sign.
        clock.advance(const Duration(minutes: 12));
        final resigned = await cache.resolveOne(
          bucket: 'note-images',
          objectPath: 'space/a.jpg',
        );
        expect(signer.calls, 2);
        expect(resigned.url, isNot(first.url));
        expect(resigned.expiresAt, clock.now.add(const Duration(hours: 24)));
      },
    );
  });

  group('SignedUrlCache invalidation', () {
    test('invalidate forces the next resolve to sign again', () async {
      final signer = _FakeSigner();
      final clock = _Clock();
      final cache = SignedUrlCache(signer: signer.sign, clock: clock.call);

      await cache.resolveOne(bucket: 'note-images', objectPath: 'space/a.jpg');
      cache.invalidate(bucket: 'note-images', objectPaths: ['space/a.jpg']);
      await cache.resolveOne(bucket: 'note-images', objectPath: 'space/a.jpg');

      expect(signer.calls, 2);
    });

    test('clear drops every cached signature', () async {
      final signer = _FakeSigner();
      final clock = _Clock();
      final cache = SignedUrlCache(signer: signer.sign, clock: clock.call);

      await cache.resolveUrls(
        bucket: 'note-images',
        objectPaths: ['space/a.jpg', 'space/b.jpg'],
      );
      cache.clear();
      expect(cache.length, 0);

      await cache.resolveUrls(
        bucket: 'note-images',
        objectPaths: ['space/a.jpg', 'space/b.jpg'],
      );

      expect(signer.calls, 4);
    });
  });

  group('SignedUrlCache batch resolution', () {
    test('resolveUrls preserves input order and dedupes repeats', () async {
      final signer = _FakeSigner();
      final clock = _Clock();
      final cache = SignedUrlCache(signer: signer.sign, clock: clock.call);

      final urls = await cache.resolveUrls(
        bucket: 'note-images',
        objectPaths: ['space/b.jpg', 'space/a.jpg', 'space/b.jpg'],
      );

      expect(urls, hasLength(3));
      expect(urls[0], contains('space/b.jpg'));
      expect(urls[1], contains('space/a.jpg'));
      expect(urls[2], urls[0]);
      expect(signer.calls, 2);
    });

    test('an empty batch signs nothing', () async {
      final signer = _FakeSigner();
      final cache = SignedUrlCache(signer: signer.sign);

      expect(
        await cache.resolveUrls(bucket: 'note-images', objectPaths: const []),
        isEmpty,
      );
      expect(signer.calls, 0);
    });

    test('signing concurrency is capped by maxConcurrentSigns', () async {
      final signer = _FakeSigner(delay: const Duration(milliseconds: 10));
      final cache = SignedUrlCache(signer: signer.sign, maxConcurrentSigns: 2);

      await cache.resolveUrls(
        bucket: 'note-images',
        objectPaths: [for (var i = 0; i < 8; i++) 'space/$i.jpg'],
      );

      expect(signer.calls, 8);
      expect(signer.maxActive, lessThanOrEqualTo(2));
      expect(signer.maxActive, greaterThan(1));
    });
  });
}
