// Named parameters can't be private initializing formals, so the constructor
// assigns fields the long way on purpose.
// ignore_for_file: prefer_initializing_formals

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../data/cover_album_cache.dart';
import '../../data/cover_album_repository.dart';
import '../../data/cover_upload_queue.dart';
import 'cover_album.dart';
import 'home_cover.dart';

/// A freshly picked photo waiting for the shared album.
class CoverPhotoDraft {
  const CoverPhotoDraft({required this.bytes, required this.type});

  final Uint8List bytes;
  final CoverImageType type;
}

/// Owns the shared cover album for the current couple space.
///
/// Cache-first: a cold start shows the last confirmed snapshot behind an
/// explicit offline badge, uploads live in a persistent queue so a process
/// kill can never lose a picked photo, and every server mutation refreshes
/// from the authoritative list instead of trusting local edits.
class CoverAlbumController extends ChangeNotifier {
  CoverAlbumController({
    required CoverAlbumRepository repository,
    required CoverAlbumCache cache,
    required CoverUploadQueueStore queueStore,
    Uuid? uuid,
  }) : _repository = repository,
       _cache = cache,
       _queueStore = queueStore,
       _uuid = uuid ?? const Uuid();

  final CoverAlbumRepository _repository;
  final CoverAlbumCache _cache;
  final CoverUploadQueueStore _queueStore;
  final Uuid _uuid;

  String? _spaceId;
  String? _ownerId;
  List<CoverPhoto> _photos = const [];
  final Map<String, Uint8List> _bytesById = {};
  List<CoverUploadTask> _pending = const [];
  bool _offlineSnapshot = false;
  HomeCoverErrorKind? _lastError;
  bool _processing = false;

  List<CoverPhoto> get photos => List.unmodifiable(_photos);
  Uint8List? photoBytes(String photoId) => _bytesById[photoId];
  List<CoverUploadTask> get pendingUploads => List.unmodifiable(_pending);
  bool get hasPendingUploads => _pending.isNotEmpty;
  bool get showsOfflineSnapshot => _offlineSnapshot;
  HomeCoverErrorKind? get lastError => _lastError;
  int get photoCount => _photos.length;
  String? get attachedSpaceId => _spaceId;
  String? get attachedOwnerId => _ownerId;

  /// Sign-out/unpair cleanup: drops every cached photo and queued upload.
  Future<void> purgeAllData() async {
    await _cache.purgeAll();
    await _queueStore.purgeAll();
  }

  /// Space switch cleanup: drops everything cached for [coupleSpaceId].
  Future<void> purgeSpaceData(String coupleSpaceId) async {
    await _cache.purgeSpace(coupleSpaceId);
    await _queueStore.purgeSpace(coupleSpaceId);
  }

  /// Number of slots still available in the album.
  int get remainingSlots =>
      maxCoverAlbumPhotos - _photos.length - _pending.length;

  void attach({required String coupleSpaceId, required String ownerId}) {
    _spaceId = coupleSpaceId;
    _ownerId = ownerId;
  }

  /// Releases all state; the caller purges caches on sign-out/unpair.
  void detach() {
    _spaceId = null;
    _ownerId = null;
    _photos = const [];
    _bytesById.clear();
    _pending = const [];
    _offlineSnapshot = false;
    _lastError = null;
    notifyListeners();
  }

  Future<Uint8List?> pendingBytes(CoverUploadTask task) {
    return _queueStore.readTaskBytes(task);
  }

  /// Shows the last confirmed snapshot before any network call succeeds.
  Future<void> restoreColdStart() async {
    final spaceId = _spaceId;
    final ownerId = _ownerId;
    if (spaceId == null || ownerId == null) return;

    final context = await _cache.readAlbumContext(
      coupleSpaceId: spaceId,
      ownerId: ownerId,
    );
    _pending = await _queueStore.load(spaceId);
    if (context != null) {
      _photos = coverAlbumActivePhotos(context.photos);
      for (final photo in _photos) {
        final bytes = await _cache.readPhoto(
          coupleSpaceId: spaceId,
          photoId: photo.id,
        );
        if (bytes != null) _bytesById[photo.id] = bytes;
      }
      _offlineSnapshot = true;
    }
    notifyListeners();
  }

  Future<void> refresh() async {
    final spaceId = _spaceId;
    final ownerId = _ownerId;
    if (spaceId == null || ownerId == null) return;

    try {
      final rows = await _repository.fetchAlbum(spaceId);
      final active = coverAlbumActivePhotos(rows);

      final nextBytes = <String, Uint8List>{};
      for (final photo in active) {
        final cached =
            _bytesById[photo.id] ??
            await _cache.readPhoto(coupleSpaceId: spaceId, photoId: photo.id);
        if (cached != null) {
          nextBytes[photo.id] = cached;
          continue;
        }
        try {
          final downloaded = await _repository.downloadPhoto(
            photo.storagePath,
          );
          nextBytes[photo.id] = downloaded;
          await _cache.writePhoto(
            coupleSpaceId: spaceId,
            photoId: photo.id,
            bytes: downloaded,
          );
        } catch (_) {
          // A photo whose bytes cannot load yet keeps its slot; the UI shows
          // a per-photo placeholder instead of dropping the entry.
        }
      }

      _photos = active;
      _bytesById
        ..clear()
        ..addAll(nextBytes);
      await _cache.retainPhotos(
        coupleSpaceId: spaceId,
        photoIds: [for (final p in active) p.id],
      );
      await _cache.writeAlbumContext(
        coupleSpaceId: spaceId,
        ownerId: ownerId,
        photos: active,
      );
      _pending = await _queueStore.load(spaceId);
      _offlineSnapshot = false;
      _lastError = null;
    } on HomeCoverException catch (error) {
      _lastError = error.kind;
      if (_photos.isEmpty) {
        // First load failed: fall back to the last confirmed snapshot.
        final context = await _cache.readAlbumContext(
          coupleSpaceId: spaceId,
          ownerId: ownerId,
        );
        if (context != null) {
          _photos = coverAlbumActivePhotos(context.photos);
          for (final photo in _photos) {
            final bytes = await _cache.readPhoto(
              coupleSpaceId: spaceId,
              photoId: photo.id,
            );
            if (bytes != null) _bytesById[photo.id] = bytes;
          }
        }
      }
      if (_photos.isNotEmpty) _offlineSnapshot = true;
    }
    notifyListeners();
  }

  /// Queues picked photos durably, then tries to flush the queue.
  ///
  /// Never throws for network failures — the task stays queued; validation
  /// problems (album full, bad bytes) throw before anything is persisted.
  Future<void> addPhotos(List<CoverPhotoDraft> drafts) async {
    final spaceId = _spaceId;
    if (spaceId == null) {
      throw const HomeCoverException(HomeCoverErrorKind.missingSpace);
    }
    if (drafts.isEmpty) return;
    if (drafts.length > remainingSlots) {
      throw const HomeCoverException(HomeCoverErrorKind.albumFull);
    }
    for (final draft in drafts) {
      final rejection = validateHomeCoverUpload(draft.bytes);
      if (rejection != null) {
        throw HomeCoverException(switch (rejection) {
          CoverUploadRejection.tooLarge => HomeCoverErrorKind.tooLarge,
          CoverUploadRejection.unsupportedType =>
            HomeCoverErrorKind.unsupportedType,
          CoverUploadRejection.empty => HomeCoverErrorKind.unsupportedType,
        });
      }
    }

    final tasks = <CoverUploadTask>[];
    for (final draft in drafts) {
      final task = CoverUploadTask(
        clientRequestId: _uuid.v4(),
        coupleSpaceId: spaceId,
        type: draft.type,
        createdAt: DateTime.now().toUtc(),
      );
      // Bytes first, then the listing: a kill between the two leaves an
      // orphan file, never a queue entry that points at nothing.
      await _queueStore.writeTaskBytes(task, draft.bytes);
      tasks.add(task);
    }
    _pending = [..._pending, ...tasks];
    await _queueStore.save(spaceId, _pending);
    notifyListeners();

    await processPendingUploads();
  }

  Future<void> processPendingUploads() async {
    final spaceId = _spaceId;
    final ownerId = _ownerId;
    if (spaceId == null || ownerId == null || _processing) return;
    _processing = true;
    try {
      var stop = false;
      for (final task in List.of(_pending)) {
        if (stop) break;
        final bytes = await _queueStore.readTaskBytes(task);
        if (bytes == null) {
          // Bytes are gone; the entry can never succeed, drop it.
          _pending = _pending.where((t) => t != task).toList();
          await _queueStore.save(spaceId, _pending);
          continue;
        }
        try {
          final photo = await _repository.addPhoto(
            coupleSpaceId: spaceId,
            uploaderId: ownerId,
            bytes: bytes,
            type: task.type,
            clientRequestId: task.clientRequestId,
          );
          _bytesById[photo.id] = bytes;
          await _cache.writePhoto(
            coupleSpaceId: spaceId,
            photoId: photo.id,
            bytes: bytes,
          );
          _pending = _pending.where((t) => t != task).toList();
          await _queueStore.removeTaskBytes(task);
          await _queueStore.save(spaceId, _pending);
          notifyListeners();
        } on HomeCoverException catch (error) {
          if (error.kind == HomeCoverErrorKind.offline) {
            stop = true;
            continue;
          }
          if (error.kind == HomeCoverErrorKind.albumFull ||
              error.kind == HomeCoverErrorKind.permissionDenied ||
              error.kind == HomeCoverErrorKind.tooLarge ||
              error.kind == HomeCoverErrorKind.unsupportedType) {
            // Permanent for this task: retrying cannot help.
            _pending = _pending.where((t) => t != task).toList();
            await _queueStore.removeTaskBytes(task);
            await _queueStore.save(spaceId, _pending);
          } else {
            final index = _pending.indexOf(task);
            if (index >= 0) {
              _pending[index] = task.withAttempt();
              await _queueStore.save(spaceId, _pending);
            }
          }
          _lastError = error.kind;
          notifyListeners();
        }
      }
    } finally {
      _processing = false;
    }
    if (_pending.isEmpty) {
      await refresh();
    } else {
      notifyListeners();
    }
  }

  Future<void> retryPendingUploads() => processPendingUploads();

  Future<void> deletePhoto(CoverPhoto photo) async {
    final spaceId = _spaceId;
    if (spaceId == null) return;
    try {
      await _repository.deletePhoto(
        photoId: photo.id,
        revision: photo.revision,
      );
      _photos = _photos.where((p) => p.id != photo.id).toList();
      _bytesById.remove(photo.id);
      await _cache.retainPhotos(
        coupleSpaceId: spaceId,
        photoIds: [for (final p in _photos) p.id],
      );
      _lastError = null;
      notifyListeners();
    } on HomeCoverException catch (error) {
      if (error.kind == HomeCoverErrorKind.conflict) {
        await refresh();
        // Surface the conflict after the refresh, which clears lastError.
        _lastError = HomeCoverErrorKind.conflict;
      } else {
        _lastError = error.kind;
      }
      notifyListeners();
    }
  }

  Future<void> reorder(List<String> photoIds) async {
    final spaceId = _spaceId;
    if (spaceId == null) return;
    try {
      final reordered = await _repository.reorderPhotos(
        coupleSpaceId: spaceId,
        photoIds: photoIds,
      );
      _photos = coverAlbumActivePhotos(reordered);
      final ownerId = _ownerId;
      if (ownerId != null) {
        await _cache.writeAlbumContext(
          coupleSpaceId: spaceId,
          ownerId: ownerId,
          photos: _photos,
        );
      }
      _lastError = null;
      notifyListeners();
    } on HomeCoverException catch (error) {
      if (error.kind == HomeCoverErrorKind.conflict) {
        await refresh();
        _lastError = HomeCoverErrorKind.conflict;
      } else {
        _lastError = error.kind;
      }
      notifyListeners();
    }
  }

  /// Realtime event: flush pending uploads first, then reconcile.
  Future<void> handleRemoteChange() async {
    if (_pending.isNotEmpty) {
      await processPendingUploads();
    } else {
      await refresh();
    }
  }

  /// App resume / network recovery: same reconciliation as a remote change.
  Future<void> resume() => handleRemoteChange();
}
