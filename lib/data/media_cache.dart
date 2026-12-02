import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

import '../features/home/home_cover.dart';
import 'signed_url_cache.dart';

/// Hand-written bounded-concurrency gate.
///
/// Replaces `package:pool` / `rxdart` for this feature so the image pipeline
/// keeps zero new dependencies. At most [max] tasks run at once; the rest wait
/// in FIFO order for a slot to be handed straight over on [release].
class Semaphore {
  Semaphore(this.max) : assert(max > 0, 'Semaphore needs at least one slot');

  final int max;
  int _active = 0;
  final Queue<Completer<void>> _waiters = Queue<Completer<void>>();

  /// Tasks currently holding a slot.
  int get active => _active;

  /// Tasks queued for the next free slot.
  int get pending => _waiters.length;

  /// Runs [task] once a slot is free and always gives the slot back.
  Future<T> run<T>(Future<T> Function() task) async {
    await acquire();
    try {
      return await task();
    } finally {
      release();
    }
  }

  Future<void> acquire() {
    if (_active < max) {
      _active++;
      return Future<void>.value();
    }
    final waiter = Completer<void>();
    _waiters.add(waiter);
    return waiter.future;
  }

  void release() {
    if (_waiters.isNotEmpty) {
      // The slot is handed over as-is, so `_active` must not be decremented.
      _waiters.removeFirst().complete();
      return;
    }
    if (_active > 0) _active--;
  }
}

/// Stable cache key for private Storage media: scope + bucket + object path,
/// never the signed URL, so re-signing can not invalidate cached bytes.
///
/// [scope] isolates one account/couple-space pair. Without it a shared device
/// would serve the previous couple's photos after a space switch, and a
/// revoked member could still find their old bytes on disk.
String mediaCacheKey(String bucket, String objectPath, {String scope = ''}) =>
    scope.isEmpty ? '$bucket/$objectPath' : '$scope/$bucket/$objectPath';

/// Byte store contract shared by the in-memory LRU and the on-disk store.
abstract class MediaBytesStore {
  Future<Uint8List?> read(String key);

  Future<void> write(String key, Uint8List bytes);

  Future<void> remove(String key);

  /// Drops every entry whose key starts with [keyPrefix].
  Future<void> purgePrefix(String keyPrefix);

  Future<void> purgeAll();
}

/// Bounded LRU over a [LinkedHashMap]; the oldest entry leaves first.
class MemoryLruMediaStore implements MediaBytesStore {
  MemoryLruMediaStore({
    this.maxBytes = 32 * 1024 * 1024,
    this.maxEntries = 120,
  });

  final int maxBytes;
  final int maxEntries;

  final LinkedHashMap<String, Uint8List> _entries =
      LinkedHashMap<String, Uint8List>();
  int _bytes = 0;

  /// Cached payload size, for tests and water-mark checks.
  int get bytes => _bytes;

  int get length => _entries.length;

  bool contains(String key) => _entries.containsKey(key);

  @override
  Future<Uint8List?> read(String key) async {
    final hit = _entries.remove(key);
    if (hit == null) return null;
    // Re-insert at the tail so the map order stays "least recent first".
    _entries[key] = hit;
    return hit;
  }

  @override
  Future<void> write(String key, Uint8List bytes) async {
    if (bytes.isEmpty) return;
    final previous = _entries.remove(key);
    if (previous != null) _bytes -= previous.lengthInBytes;
    // A single image over the whole budget is never worth keeping: it would
    // evict everything else and still not fit.
    if (bytes.lengthInBytes > maxBytes) {
      _evict();
      return;
    }
    _entries[key] = bytes;
    _bytes += bytes.lengthInBytes;
    _evict();
  }

  @override
  Future<void> remove(String key) async {
    final dropped = _entries.remove(key);
    if (dropped != null) _bytes -= dropped.lengthInBytes;
  }

  @override
  Future<void> purgePrefix(String keyPrefix) async {
    if (keyPrefix.isEmpty) return purgeAll();
    final doomed = [
      for (final key in _entries.keys)
        if (key.startsWith(keyPrefix)) key,
    ];
    for (final key in doomed) {
      final dropped = _entries.remove(key);
      if (dropped != null) _bytes -= dropped.lengthInBytes;
    }
  }

  @override
  Future<void> purgeAll() async {
    _entries.clear();
    _bytes = 0;
  }

  void _evict() {
    while (_entries.isNotEmpty &&
        (_bytes > maxBytes || _entries.length > maxEntries)) {
      final oldestKey = _entries.keys.first;
      final dropped = _entries.remove(oldestKey);
      if (dropped != null) _bytes -= dropped.lengthInBytes;
    }
  }
}

/// On-disk byte store under `<application support>/<directoryName>`.
///
/// Mirrors the proven `FileCoverAlbumCache` shape: one `.img` file per key,
/// temp+rename atomic writes, a completeness check on read, and a background
/// prune back to [maxTotalBytes] by modification time.
class FileMediaBytesStore implements MediaBytesStore {
  FileMediaBytesStore({
    this.directoryName = 'media_cache',
    this.maxTotalBytes = 200 * 1024 * 1024,
    this.directoryProvider,
    bool Function(Uint8List bytes)? isComplete,
  }) : _isComplete = isComplete ?? isCompleteCoverImage;

  final String directoryName;
  final int maxTotalBytes;

  /// Overrides the storage root; tests pass a temp directory to stay hermetic.
  final Future<Directory> Function()? directoryProvider;

  final bool Function(Uint8List bytes) _isComplete;

  static const int _maxSegmentLength = 96;

  Directory? _cachedDirectory;
  Future<void>? _pruning;

  Future<Directory?> _directory() async {
    if (_cachedDirectory != null) return _cachedDirectory;
    try {
      final provider = directoryProvider;
      final Directory dir;
      if (provider != null) {
        dir = await provider();
      } else {
        final support = await getApplicationSupportDirectory();
        dir = Directory('${support.path}/$directoryName');
      }
      if (!await dir.exists()) await dir.create(recursive: true);
      _cachedDirectory = dir;
      return dir;
    } catch (_) {
      return null;
    }
  }

  static String _sanitizeSegment(String segment) {
    if (segment.isEmpty) return '_';
    var safe = segment.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (safe == '.' || safe == '..') safe = '_';
    if (safe.length > _maxSegmentLength) {
      safe = safe.substring(0, _maxSegmentLength);
    }
    return safe;
  }

  String? _relativePathForKey(String key) {
    final segments = key.split('/');
    if (segments.length < 2) return null;
    final sanitized = segments.map(_sanitizeSegment).join('/');
    return '$sanitized.img';
  }

  static String _sanitizePrefix(String keyPrefix) {
    final segments = keyPrefix
        .split('/')
        .where((segment) => segment.isNotEmpty)
        .map(_sanitizeSegment);
    if (segments.isEmpty) return '';
    return '${segments.join('/')}/';
  }

  Future<File?> _fileForKey(String key) async {
    final base = await _directory();
    if (base == null) return null;
    final relative = _relativePathForKey(key);
    if (relative == null) return null;
    return File('${base.path}/$relative');
  }

  Future<void> _writeAtomically(File file, List<int> bytes) async {
    final parent = file.parent;
    if (!await parent.exists()) await parent.create(recursive: true);
    final temp = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    await temp.writeAsBytes(bytes, flush: true);
    try {
      await temp.rename(file.path);
    } on FileSystemException {
      if (await file.exists()) await file.delete();
      await temp.rename(file.path);
    }
  }

  @override
  Future<Uint8List?> read(String key) async {
    try {
      final file = await _fileForKey(key);
      if (file == null || !await file.exists()) return null;
      final bytes = await file.readAsBytes();
      if (!_isComplete(bytes)) {
        // A half-written file must never reach the decoder.
        try {
          await file.delete();
        } catch (_) {}
        return null;
      }
      return bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, Uint8List bytes) async {
    if (bytes.isEmpty) return;
    try {
      final file = await _fileForKey(key);
      if (file == null) return;
      await _writeAtomically(file, bytes);
      // Pruning is best effort and must never delay the image the user waits on.
      unawaited(pruneToBudget());
    } catch (_) {
      // Cache writes are best effort; the network copy stays authoritative.
    }
  }

  @override
  Future<void> remove(String key) async {
    try {
      final file = await _fileForKey(key);
      if (file != null && await file.exists()) await file.delete();
    } catch (_) {}
  }

  /// Deletes the oldest files until the store fits [maxTotalBytes].
  Future<void> pruneToBudget() {
    final inFlight = _pruning;
    if (inFlight != null) return inFlight;
    final future = _pruneOnce();
    _pruning = future;
    return future.whenComplete(() {
      if (identical(_pruning, future)) _pruning = null;
    });
  }

  Future<void> _pruneOnce() async {
    try {
      final base = await _directory();
      if (base == null) return;
      final entries = <({File file, int modified, int size})>[];
      var total = 0;
      await for (final entity in base.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is! File) continue;
        final stat = await entity.stat();
        total += stat.size;
        entries.add((
          file: entity,
          modified: stat.modified.millisecondsSinceEpoch,
          size: stat.size,
        ));
      }
      if (total <= maxTotalBytes) return;
      entries.sort((a, b) => a.modified.compareTo(b.modified));
      for (final entry in entries) {
        if (total <= maxTotalBytes) break;
        try {
          await entry.file.delete();
          total -= entry.size;
        } catch (_) {}
      }
    } catch (_) {}
  }

  @override
  Future<void> purgePrefix(String keyPrefix) async {
    if (keyPrefix.isEmpty) return purgeAll();
    try {
      final base = await _directory();
      if (base == null) return;
      final prefix = _sanitizePrefix(keyPrefix);
      if (prefix.isEmpty) {
        await purgeAll();
        return;
      }
      await for (final entity in base.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is! File) continue;
        final relative = entity.path
            .substring(base.path.length + 1)
            .replaceAll('\\', '/');
        if (!relative.startsWith(prefix)) continue;
        try {
          await entity.delete();
        } catch (_) {}
      }
    } catch (_) {}
  }

  @override
  Future<void> purgeAll() async {
    try {
      final base = await _directory();
      if (base == null) return;
      if (await base.exists()) await base.delete(recursive: true);
      _cachedDirectory = null;
    } catch (_) {}
  }
}

/// Downloads one signed URL into raw bytes.
typedef MediaByteFetcher =
    Future<Uint8List?> Function({
      required String bucket,
      required String objectPath,
      required String signedUrl,
    });

/// Signed-URL + byte cache facade for private Storage media.
///
/// Lookup order: memory LRU → disk store → signed URL + bounded HTTP download,
/// writing both caches back on success.
class MediaCache {
  MediaCache({
    required this.memory,
    required this.disk,
    SignedUrlCache? signedUrls,
    MediaByteFetcher? fetcher,
    int maxConcurrentDownloads = 3,
    Duration downloadTimeout = const Duration(seconds: 20),
  }) : assert(maxConcurrentDownloads > 0),
       _signedUrls = signedUrls ?? SignedUrlCache.shared,
       _fetcher = fetcher ?? _fetchSignedUrl,
       _downloads = Semaphore(maxConcurrentDownloads),
       _timeout = downloadTimeout;

  /// Process-wide cache used by every image surface.
  static final MediaCache shared = MediaCache(
    memory: MemoryLruMediaStore(),
    disk: FileMediaBytesStore(),
  );

  /// In-memory LRU layer.
  final MediaBytesStore memory;

  /// On-disk layer.
  final MediaBytesStore disk;
  final SignedUrlCache _signedUrls;
  final MediaByteFetcher _fetcher;
  final Semaphore _downloads;
  final Duration _timeout;

  /// Account + couple-space scope baked into every cache key.
  ///
  /// Empty means "unscoped" (tests, or before the first session resolves).
  String _scope = '';

  String get scope => _scope;

  /// Switches the isolation scope, purging the previous scope's entries.
  ///
  /// Called by `AppController` on sign-in/out and on couple-space changes. The
  /// purge is targeted (prefix delete) instead of `purgeAll`, so a user who
  /// switches space does not lose the bytes of the space they are in now.
  Future<void> setScope(String scopeId) async {
    final next = scopeId.trim();
    if (next == _scope) return;
    final previous = _scope;
    _scope = next;
    clearDecodedCache();
    if (previous.isEmpty) return;
    await memory.purgePrefix('$previous/');
    await disk.purgePrefix('$previous/');
  }

  /// Returns the bytes for one object, downloading at most
  /// `maxConcurrentDownloads` images at a time.
  ///
  /// [signedUrl] lets a caller that already resolved a URL (through
  /// [SignedUrlCache]) avoid a second lookup; it is only used on a cache miss.
  Future<Uint8List?> bytes({
    required String bucket,
    required String objectPath,
    String? signedUrl,
    bool forceRefresh = false,
  }) async {
    final key = mediaCacheKey(bucket, objectPath, scope: scope);
    if (forceRefresh) {
      await memory.remove(key);
      await disk.remove(key);
    } else {
      final cached = await _readCached(key);
      if (cached != null) return cached;
    }

    final Uint8List? downloaded;
    try {
      downloaded = await _downloads.run(() async {
        try {
          final url =
              signedUrl ??
              (await _signedUrls.resolveOne(
                bucket: bucket,
                objectPath: objectPath,
              )).url;
          final fetched = _fetcher(
            bucket: bucket,
            objectPath: objectPath,
            signedUrl: url,
          );
          return await fetched.timeout(_timeout, onTimeout: () => null);
        } catch (_) {
          // Offline, 403 from an expired signature, or a decode-hostile body:
          // the caller gets null and the placeholder keeps the UI honest.
          return null;
        }
      });
    } catch (_) {
      return null;
    }
    if (downloaded == null || downloaded.isEmpty) return null;
    await memory.write(key, downloaded);
    await disk.write(key, downloaded);
    return downloaded;
  }

  /// Batch variant that still shares the one download semaphore, so a list of
  /// thumbnails can never open more than `maxConcurrentDownloads` sockets.
  Future<List<Uint8List?>> bytesAll({
    required String bucket,
    required List<String> objectPaths,
  }) {
    return Future.wait([
      for (final path in objectPaths) bytes(bucket: bucket, objectPath: path),
    ]);
  }

  /// Drops one object from both layers; the next [bytes] call fetches again.
  Future<void> invalidate({
    required String bucket,
    required String objectPath,
  }) async {
    final key = mediaCacheKey(bucket, objectPath, scope: scope);
    await memory.remove(key);
    await disk.remove(key);
  }

  /// Drops every cached object inside one couple space.
  Future<void> purgeSpace({
    required String bucket,
    required String spaceId,
  }) async {
    final prefix = mediaCacheKey(bucket, '$spaceId/', scope: scope);
    await memory.purgePrefix(prefix);
    await disk.purgePrefix(prefix);
  }

  Future<void> purgeAll() async {
    await memory.purgeAll();
    await disk.purgeAll();
  }

  /// Releases Flutter's decoded-image cache.
  ///
  /// Privacy level requirement, not an optimisation: `Image.memory` keys its
  /// decoded frames by bytes, so switching accounts without this can paint the
  /// previous couple's photos.
  void clearDecodedCache() {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  }

  Future<Uint8List?> _readCached(String key) async {
    final memoryHit = await memory.read(key);
    if (memoryHit != null) return memoryHit;
    final diskHit = await disk.read(key);
    if (diskHit == null) return null;
    await memory.write(key, diskHit);
    return diskHit;
  }

  static Future<Uint8List?> _fetchSignedUrl({
    required String bucket,
    required String objectPath,
    required String signedUrl,
  }) async {
    if (signedUrl.isEmpty) return null;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(Uri.parse(signedUrl));
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
