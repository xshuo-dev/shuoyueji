import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../features/home/home_cover.dart';

/// Identifies the last cover this device confirmed as synced.
///
/// Costs nothing to keep and lets a cold start with no network still show the
/// couple's photo behind an explicit offline badge.
class HomeCoverContext {
  const HomeCoverContext({
    required this.coupleSpaceId,
    required this.ownerProfileId,
    required this.version,
  });

  final String coupleSpaceId;
  final String ownerProfileId;
  final int version;
}

/// Disk cache so a shared cover survives a cold start without network.
///
/// Every entry is keyed by the server version, therefore a revision bump can
/// never be masked by previous bytes.
abstract class HomeCoverCache {
  Future<Uint8List?> read({
    required String coupleSpaceId,
    required int version,
  });

  /// Best-effort fallback for cold starts where the metadata fetch failed.
  Future<Uint8List?> readLatest(String coupleSpaceId);

  Future<void> write({
    required String coupleSpaceId,
    required int version,
    required Uint8List bytes,
  });

  Future<void> purgeSpace(String coupleSpaceId);

  /// Records which space/version this account last saw in sync.
  Future<void> writeContext(HomeCoverContext context);

  /// Returns the stored context only when it belongs to [ownerProfileId].
  Future<HomeCoverContext?> readContext({required String ownerProfileId});

  Future<void> clearContext();

  /// Drops every cached cover that does not belong to [coupleSpaceId].
  ///
  /// Called after a profile load proves which space the account is in, and on
  /// unpair (a null space clears everything).
  Future<void> retainSpace(String? coupleSpaceId);

  /// Releases every cached cover, e.g. when the user signs out.
  Future<void> purgeAll();
}

class FileHomeCoverCache implements HomeCoverCache {
  FileHomeCoverCache({Future<Directory> Function()? directoryProvider})
    : _directoryProvider = directoryProvider ?? _defaultDirectory;

  static const String _contextFileName = 'cover_context.json';

  final Future<Directory> Function() _directoryProvider;
  Directory? _cachedDirectory;

  static Future<Directory> _defaultDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}/home_covers');
  }

  Future<Directory?> _directory() async {
    if (_cachedDirectory != null) return _cachedDirectory;
    try {
      final dir = await _directoryProvider();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _cachedDirectory = dir;
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeAtomically(File file, List<int> bytes) async {
    // Rename publishes the entry in one step: a reader triggered by Realtime
    // can run while this write is in flight and must never see half a PNG.
    // The unique suffix keeps two overlapping writes from sharing a temp file.
    final temp = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    try {
      await temp.rename(file.path);
    } on FileSystemException {
      if (await file.exists()) await file.delete();
      await temp.rename(file.path);
    }
  }

  HomeCoverContext? _decodeContext(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final spaceId = decoded['space_id'];
      final ownerId = decoded['owner_id'];
      final version = decoded['version'];
      if (spaceId is! String || spaceId.isEmpty) return null;
      if (ownerId is! String || ownerId.isEmpty) return null;
      if (version is! int || version < 1) return null;
      return HomeCoverContext(
        coupleSpaceId: spaceId,
        ownerProfileId: ownerId,
        version: version,
      );
    } catch (_) {
      return null;
    }
  }

  Future<HomeCoverContext?> _readStoredContext(Directory dir) async {
    try {
      final file = File('${dir.path}/$_contextFileName');
      if (!await file.exists()) return null;
      return _decodeContext(await file.readAsString());
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Uint8List?> read({
    required String coupleSpaceId,
    required int version,
  }) async {
    final dir = await _directory();
    if (dir == null) return null;
    final file = File(
      '${dir.path}/${homeCoverCacheFileName(coupleSpaceId: coupleSpaceId, version: version)}',
    );
    try {
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      if (!isCompleteCoverImage(bytes)) return null;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Uint8List?> readLatest(String coupleSpaceId) async {
    final dir = await _directory();
    if (dir == null) return null;
    try {
      final candidates = <MapEntry<int, File>>[];
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final version = homeCoverCacheVersion(
          coupleSpaceId,
          entity.uri.pathSegments.last,
        );
        if (version != null) candidates.add(MapEntry(version, entity));
      }
      candidates.sort((a, b) => b.key.compareTo(a.key));
      for (final candidate in candidates) {
        final bytes = await candidate.value.readAsBytes();
        if (isCompleteCoverImage(bytes)) return bytes;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write({
    required String coupleSpaceId,
    required int version,
    required Uint8List bytes,
  }) async {
    final dir = await _directory();
    if (dir == null) return;
    try {
      final file = File(
        '${dir.path}/${homeCoverCacheFileName(coupleSpaceId: coupleSpaceId, version: version)}',
      );
      await _writeAtomically(file, bytes);
      await _pruneOlderVersions(dir, coupleSpaceId, keepVersion: version);
    } catch (_) {
      // A failed cache write must never fail the sync itself.
    }
  }

  Future<void> _pruneOlderVersions(
    Directory dir,
    String coupleSpaceId, {
    required int keepVersion,
  }) async {
    final prefix = homeCoverCacheSpacePrefix(coupleSpaceId);
    final keep = homeCoverCacheFileName(
      coupleSpaceId: coupleSpaceId,
      version: keepVersion,
    );
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (name == keep || name.endsWith('.tmp')) continue;
      if (!name.startsWith(prefix)) continue;
      try {
        await entity.delete();
      } catch (_) {
        // ignore
      }
    }
  }

  @override
  Future<void> purgeSpace(String coupleSpaceId) async {
    final dir = await _directory();
    if (dir == null) return;
    final prefix = homeCoverCacheSpacePrefix(coupleSpaceId);
    try {
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        if (!entity.uri.pathSegments.last.startsWith(prefix)) continue;
        try {
          await entity.delete();
        } catch (_) {
          // ignore
        }
      }
      final context = await _readStoredContext(dir);
      if (context?.coupleSpaceId == coupleSpaceId) {
        await clearContext();
      }
    } catch (_) {
      // ignore
    }
  }

  @override
  Future<void> writeContext(HomeCoverContext context) async {
    if (context.coupleSpaceId.isEmpty ||
        context.ownerProfileId.isEmpty ||
        context.version < 1) {
      return;
    }
    final dir = await _directory();
    if (dir == null) return;
    try {
      final payload = utf8.encode(
        jsonEncode(<String, Object>{
          'space_id': context.coupleSpaceId,
          'owner_id': context.ownerProfileId,
          'version': context.version,
        }),
      );
      await _writeAtomically(File('${dir.path}/$_contextFileName'), payload);
    } catch (_) {
      // A missing context only costs the offline fallback.
    }
  }

  @override
  Future<HomeCoverContext?> readContext({required String ownerProfileId}) async {
    if (ownerProfileId.isEmpty) return null;
    final dir = await _directory();
    if (dir == null) return null;
    final context = await _readStoredContext(dir);
    if (context == null || context.ownerProfileId != ownerProfileId) {
      return null;
    }
    return context;
  }

  @override
  Future<void> clearContext() async {
    final dir = await _directory();
    if (dir == null) return;
    try {
      final file = File('${dir.path}/$_contextFileName');
      if (await file.exists()) await file.delete();
    } catch (_) {
      // ignore
    }
  }

  @override
  Future<void> retainSpace(String? coupleSpaceId) async {
    final dir = await _directory();
    if (dir == null) return;
    final prefix = coupleSpaceId == null
        ? null
        : homeCoverCacheSpacePrefix(coupleSpaceId);
    try {
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (name == _contextFileName) continue;
        if (prefix != null && name.startsWith(prefix)) continue;
        try {
          await entity.delete();
        } catch (_) {
          // ignore
        }
      }
      final context = await _readStoredContext(dir);
      if (context != null && context.coupleSpaceId != coupleSpaceId) {
        await clearContext();
      }
    } catch (_) {
      // ignore
    }
  }

  @override
  Future<void> purgeAll() async {
    final dir = await _directory();
    if (dir == null) return;
    try {
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        try {
          await entity.delete();
        } catch (_) {
          // ignore
        }
      }
    } catch (_) {
      // ignore
    }
  }
}

class MemoryHomeCoverCache implements HomeCoverCache {
  final Map<String, Uint8List> entries = <String, Uint8List>{};
  HomeCoverContext? context;

  @override
  Future<Uint8List?> read({
    required String coupleSpaceId,
    required int version,
  }) async {
    return entries[homeCoverCacheFileName(
      coupleSpaceId: coupleSpaceId,
      version: version,
    )];
  }

  @override
  Future<Uint8List?> readLatest(String coupleSpaceId) async {
    int? newest;
    Uint8List? bytes;
    entries.forEach((key, value) {
      final version = homeCoverCacheVersion(coupleSpaceId, key);
      if (version == null) return;
      if (newest == null || version > newest!) {
        newest = version;
        bytes = value;
      }
    });
    return bytes;
  }

  @override
  Future<void> write({
    required String coupleSpaceId,
    required int version,
    required Uint8List bytes,
  }) async {
    entries[homeCoverCacheFileName(
          coupleSpaceId: coupleSpaceId,
          version: version,
        )] =
        bytes;
  }

  @override
  Future<void> purgeSpace(String coupleSpaceId) async {
    final prefix = homeCoverCacheSpacePrefix(coupleSpaceId);
    entries.removeWhere((key, _) => key.startsWith(prefix));
    if (context?.coupleSpaceId == coupleSpaceId) {
      context = null;
    }
  }

  @override
  Future<void> writeContext(HomeCoverContext context) async {
    if (context.coupleSpaceId.isEmpty ||
        context.ownerProfileId.isEmpty ||
        context.version < 1) {
      return;
    }
    this.context = context;
  }

  @override
  Future<HomeCoverContext?> readContext({required String ownerProfileId}) async {
    final stored = context;
    if (stored == null || stored.ownerProfileId != ownerProfileId) return null;
    return stored;
  }

  @override
  Future<void> clearContext() async {
    context = null;
  }

  @override
  Future<void> retainSpace(String? coupleSpaceId) async {
    if (coupleSpaceId == null) {
      entries.clear();
    } else {
      final prefix = homeCoverCacheSpacePrefix(coupleSpaceId);
      entries.removeWhere((key, _) => !key.startsWith(prefix));
    }
    if (context != null && context!.coupleSpaceId != coupleSpaceId) {
      context = null;
    }
  }

  @override
  Future<void> purgeAll() async {
    entries.clear();
    context = null;
  }
}
