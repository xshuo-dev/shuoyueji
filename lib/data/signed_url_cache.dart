import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'media_cache.dart';

/// One signed-URL lifetime for every private media bucket.
///
/// The codebase used to mix 1h (`memory_media.dart`) and 24h
/// (`note_image_storage.dart`); a single value is the only way the shared cache
/// can reason about freshness.
const int kSignedMediaUrlTtlSeconds = 86400;

const Duration kSignedMediaUrlTtl = Duration(
  seconds: kSignedMediaUrlTtlSeconds,
);

/// A signed Storage URL plus the moment it stops being trustworthy.
@immutable
class SignedMediaUrl {
  const SignedMediaUrl({required this.url, required this.expiresAt});

  final String url;

  /// Wall-clock instant the signature stops being accepted by Storage.
  final DateTime expiresAt;

  /// Re-sign this long before [expiresAt] so an in-flight download can not be
  /// rejected halfway through a scroll.
  static const Duration refreshSkew = Duration(minutes: 10);

  bool isUsableAt(DateTime now) =>
      url.isNotEmpty && now.isBefore(expiresAt.subtract(refreshSkew));

  bool get isUsable => isUsableAt(DateTime.now());

  @override
  bool operator ==(Object other) =>
      other is SignedMediaUrl &&
      other.url == url &&
      other.expiresAt == expiresAt;

  @override
  int get hashCode => Object.hash(url, expiresAt);

  @override
  String toString() => 'SignedMediaUrl(expiresAt: $expiresAt)';
}

/// Mints one signed URL. Injected so tests stay hermetic.
typedef SignedUrlSigner =
    Future<String> Function({
      required String bucket,
      required String objectPath,
      required int expiresInSeconds,
    });

/// In-memory signed-URL cache with single-flight refresh.
///
/// Concurrent callers for the same `(bucket, path)` share one
/// `createSignedUrl` request, which is what kept the timeline from firing
/// dozens of identical signing round-trips during one frame.
class SignedUrlCache {
  SignedUrlCache({
    SignedUrlSigner? signer,
    Duration ttl = kSignedMediaUrlTtl,
    int maxConcurrentSigns = 4,
    int maxEntries = 512,
    DateTime Function()? clock,
  }) : assert(ttl.inSeconds > 0),
       assert(maxConcurrentSigns > 0),
       assert(maxEntries > 0),
       _signer = signer ?? supabaseSigner,
       _ttl = ttl,
       _maxEntries = maxEntries,
       _clock = clock ?? DateTime.now,
       _signs = Semaphore(maxConcurrentSigns);

  /// Process-wide cache shared by every surface that shows private media.
  static final SignedUrlCache shared = SignedUrlCache();

  /// Default signer backed by the Supabase client.
  static Future<String> supabaseSigner({
    required String bucket,
    required String objectPath,
    required int expiresInSeconds,
  }) {
    return Supabase.instance.client.storage
        .from(bucket)
        .createSignedUrl(objectPath, expiresInSeconds);
  }

  final SignedUrlSigner _signer;

  /// Account + couple-space scope baked into every entry key.
  ///
  /// A signed URL is a bearer credential for one private object: keeping one
  /// alive across a couple-space switch would let the previous space's photo
  /// paint from cache after its access was revoked.
  String _scope = '';

  String get scope => _scope;

  /// Switches the isolation scope and drops every previously signed URL.
  void setScope(String scopeId) {
    final next = scopeId.trim();
    if (next == _scope) return;
    _scope = next;
    clear();
  }
  final Duration _ttl;
  final int _maxEntries;
  final DateTime Function() _clock;
  final Semaphore _signs;

  final Map<String, SignedMediaUrl> _byKey = <String, SignedMediaUrl>{};
  final Map<String, Future<SignedMediaUrl>> _inFlight =
      <String, Future<SignedMediaUrl>>{};

  Duration get ttl => _ttl;

  /// Number of cached (possibly stale) entries, for diagnostics.
  int get length => _byKey.length;

  /// Number of signing requests currently in flight.
  int get pendingSigns => _inFlight.length;

  /// Resolves one signed URL, reusing a still-usable entry.
  ///
  /// Callers that race on the same path share a single network request.
  Future<SignedMediaUrl> resolveOne({
    required String bucket,
    required String objectPath,
    bool forceRefresh = false,
  }) {
    final key = _keyFor(bucket, objectPath);
    if (forceRefresh) {
      _byKey.remove(key);
    } else {
      final cached = _byKey[key];
      if (cached != null && cached.isUsableAt(_clock())) {
        return Future.value(cached);
      }
    }

    final inFlight = _inFlight[key];
    if (inFlight != null) return inFlight;

    final future = _sign(bucket, objectPath, key);
    _inFlight[key] = future;
    return future;
  }

  /// Resolves many paths, preserving input order.
  ///
  /// A failure propagates instead of being filtered out, so returned URLs always
  /// stay index-aligned with [objectPaths].
  Future<List<String>> resolveUrls({
    required String bucket,
    required List<String> objectPaths,
  }) async {
    if (objectPaths.isEmpty) return const <String>[];
    final resolved = await Future.wait([
      for (final path in objectPaths)
        resolveOne(bucket: bucket, objectPath: path),
    ]);
    return [for (final signed in resolved) signed.url];
  }

  /// Drops cached signatures so the next resolve mints fresh ones.
  void invalidate({
    required String bucket,
    required Iterable<String> objectPaths,
  }) {
    for (final path in objectPaths) {
      _byKey.remove(_keyFor(bucket, path));
    }
  }

  /// Drops every cached signature (account switch, sign-out).
  void clear() => _byKey.clear();

  Future<SignedMediaUrl> _sign(
    String bucket,
    String objectPath,
    String key,
  ) async {
    try {
      final url = await _signs.run(
        () => _signer(
          bucket: bucket,
          objectPath: objectPath,
          expiresInSeconds: _ttl.inSeconds,
        ),
      );
      final signed = SignedMediaUrl(url: url, expiresAt: _clock().add(_ttl));
      _store(key, signed);
      return signed;
    } finally {
      _inFlight.remove(key);
    }
  }

  void _store(String key, SignedMediaUrl signed) {
    _byKey[key] = signed;
    if (_byKey.length <= _maxEntries) return;
    final now = _clock();
    _byKey.removeWhere((_, value) => !value.isUsableAt(now));
    while (_byKey.length > _maxEntries) {
      String? soonestKey;
      DateTime? soonest;
      for (final entry in _byKey.entries) {
        if (soonest == null || entry.value.expiresAt.isBefore(soonest)) {
          soonest = entry.value.expiresAt;
          soonestKey = entry.key;
        }
      }
      if (soonestKey == null) return;
      _byKey.remove(soonestKey);
    }
  }

  String _keyFor(String bucket, String objectPath) =>
      _scope.isEmpty ? '$bucket/$objectPath' : '$_scope/$bucket/$objectPath';
}