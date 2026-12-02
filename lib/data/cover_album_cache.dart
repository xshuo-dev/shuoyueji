import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../features/home/cover_album.dart';
import '../features/home/home_cover.dart';

/// The last album snapshot this device confirmed, with its owner.
///
/// Lets a cold start without network show the couple's cached photos behind
/// an explicit offline badge, and keeps one account from ever seeing another
/// account's album on a shared device.
class CoverAlbumContext {
  const CoverAlbumContext({
    required this.coupleSpaceId,
    required this.ownerProfileId,
    required this.photos,
  });

  final String coupleSpaceId;
  final String ownerProfileId;
  final List<CoverPhoto> photos;
}

/// Disk cache for cover album photos, keyed by stable photo id.
abstract class CoverAlbumCache {
  Future<Uint8List?> readPhoto({
    required String coupleSpaceId,
    required String photoId,
  });

  Future<void> writePhoto({
    required String coupleSpaceId,
    required String photoId,
    required Uint8List bytes,
  });

  /// Drops cached photos whose ids are not listed (deleted or replaced).
  Future<void> retainPhotos({
    required String coupleSpaceId,
    required List<String> photoIds,
  });

  Future<void> writeAlbumContext({
    required String coupleSpaceId,
    required String ownerId,
    required List<CoverPhoto> photos,
  });

  /// Returns the stored snapshot only when it belongs to [ownerId].
  Future<CoverAlbumContext?> readAlbumContext({
    required String coupleSpaceId,
    required String ownerId,
  });

  Future<void> purgeSpace(String coupleSpaceId);

  /// Releases every cached album photo, e.g. when the user signs out.
  Future<void> purgeAll();
}

class MemoryCoverAlbumCache implements CoverAlbumCache {
  final Map<String, Map<String, Uint8List>> _photos = {};
  final Map<String, CoverAlbumContext> _contexts = {};

  @override
  Future<Uint8List?> readPhoto({
    required String coupleSpaceId,
    required String photoId,
  }) async {
    return _photos[coupleSpaceId]?[photoId];
  }

  @override
  Future<void> writePhoto({
    required String coupleSpaceId,
    required String photoId,
    required Uint8List bytes,
  }) async {
    _photos.putIfAbsent(coupleSpaceId, () => {})[photoId] = bytes;
  }

  @override
  Future<void> retainPhotos({
    required String coupleSpaceId,
    required List<String> photoIds,
  }) async {
    final space = _photos[coupleSpaceId];
    if (space == null) return;
    space.removeWhere((id, _) => !photoIds.contains(id));
  }

  @override
  Future<void> writeAlbumContext({
    required String coupleSpaceId,
    required String ownerId,
    required List<CoverPhoto> photos,
  }) async {
    _contexts[coupleSpaceId] = CoverAlbumContext(
      coupleSpaceId: coupleSpaceId,
      ownerProfileId: ownerId,
      photos: List.unmodifiable(photos),
    );
  }

  @override
  Future<CoverAlbumContext?> readAlbumContext({
    required String coupleSpaceId,
    required String ownerId,
  }) async {
    final context = _contexts[coupleSpaceId];
    if (context == null || context.ownerProfileId != ownerId) return null;
    return context;
  }

  @override
  Future<void> purgeSpace(String coupleSpaceId) async {
    _photos.remove(coupleSpaceId);
    _contexts.remove(coupleSpaceId);
  }

  @override
  Future<void> purgeAll() async {
    _photos.clear();
    _contexts.clear();
  }
}

class FileCoverAlbumCache implements CoverAlbumCache {
  FileCoverAlbumCache({Future<Directory> Function()? directoryProvider})
    : _directoryProvider = directoryProvider ?? _defaultDirectory;

  final Future<Directory> Function() _directoryProvider;
  Directory? _cachedDirectory;

  static Future<Directory> _defaultDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}/cover_albums');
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
    // Rename publishes in one step; a Realtime-triggered reader must never
    // see half an image. The unique suffix keeps overlapping writes apart.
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

  Directory _spaceDir(Directory base, String coupleSpaceId) {
    final safe = coupleSpaceId.replaceAll(RegExp('[^A-Za-z0-9_-]'), '_');
    return Directory('${base.path}/$safe');
  }

  @override
  Future<Uint8List?> readPhoto({
    required String coupleSpaceId,
    required String photoId,
  }) async {
    try {
      final base = await _directory();
      if (base == null) return null;
      final file = File(
        '${_spaceDir(base, coupleSpaceId).path}/'
        '${coverPhotoCacheFileName(coupleSpaceId: coupleSpaceId, photoId: photoId)}',
      );
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      if (!isCompleteCoverImage(bytes)) return null;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writePhoto({
    required String coupleSpaceId,
    required String photoId,
    required Uint8List bytes,
  }) async {
    try {
      final base = await _directory();
      if (base == null) return;
      final spaceDir = _spaceDir(base, coupleSpaceId);
      if (!await spaceDir.exists()) await spaceDir.create(recursive: true);
      await _writeAtomically(
        File(
          '${spaceDir.path}/'
          '${coverPhotoCacheFileName(coupleSpaceId: coupleSpaceId, photoId: photoId)}',
        ),
        bytes,
      );
    } catch (_) {
      // Cache writes are best effort; the network copy stays authoritative.
    }
  }

  @override
  Future<void> retainPhotos({
    required String coupleSpaceId,
    required List<String> photoIds,
  }) async {
    try {
      final base = await _directory();
      if (base == null) return;
      final spaceDir = _spaceDir(base, coupleSpaceId);
      if (!await spaceDir.exists()) return;
      final keep = photoIds
          .map(
            (id) =>
                coverPhotoCacheFileName(coupleSpaceId: coupleSpaceId, photoId: id),
          )
          .toSet();
      await for (final entity in spaceDir.list()) {
        if (entity is File &&
            entity.path.endsWith('.img') &&
            !keep.contains(entity.uri.pathSegments.last)) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  @override
  Future<void> writeAlbumContext({
    required String coupleSpaceId,
    required String ownerId,
    required List<CoverPhoto> photos,
  }) async {
    try {
      final base = await _directory();
      if (base == null) return;
      final spaceDir = _spaceDir(base, coupleSpaceId);
      if (!await spaceDir.exists()) await spaceDir.create(recursive: true);
      final payload = {
        'space_id': coupleSpaceId,
        'owner_id': ownerId,
        'photos': [
          for (final p in photos)
            {
              'id': p.id,
              'storage_path': p.storagePath,
              'sort_index': p.sortIndex,
              'revision': p.revision,
              'uploaded_by': p.uploadedBy,
              'updated_at': p.updatedAt?.toIso8601String(),
            },
        ],
      };
      await _writeAtomically(
        File('${spaceDir.path}/album_context.json'),
        utf8.encode(jsonEncode(payload)),
      );
    } catch (_) {}
  }

  @override
  Future<CoverAlbumContext?> readAlbumContext({
    required String coupleSpaceId,
    required String ownerId,
  }) async {
    try {
      final base = await _directory();
      if (base == null) return null;
      final file = File('${_spaceDir(base, coupleSpaceId).path}/album_context.json');
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['owner_id'] != ownerId) return null;
      if (decoded['space_id'] != coupleSpaceId) return null;
      final rawPhotos = decoded['photos'];
      if (rawPhotos is! List) return null;
      final photos = <CoverPhoto>[];
      for (final raw in rawPhotos) {
        if (raw is! Map) continue;
        final photo = coverPhotoFromRow({
          ...raw,
          'couple_space_id': coupleSpaceId,
        });
        if (photo != null) photos.add(photo);
      }
      return CoverAlbumContext(
        coupleSpaceId: coupleSpaceId,
        ownerProfileId: ownerId,
        photos: photos,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> purgeSpace(String coupleSpaceId) async {
    try {
      final base = await _directory();
      if (base == null) return;
      final spaceDir = _spaceDir(base, coupleSpaceId);
      if (await spaceDir.exists()) {
        await spaceDir.delete(recursive: true);
      }
    } catch (_) {}
  }

  @override
  Future<void> purgeAll() async {
    try {
      final base = await _directory();
      if (base == null) return;
      if (await base.exists()) {
        await base.delete(recursive: true);
        _cachedDirectory = null;
      }
    } catch (_) {}
  }
}
