import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../features/home/cover_album.dart';
import '../features/home/home_cover.dart';
import 'home_cover_repository.dart' show mapHomeCoverError;

abstract class CoverAlbumRepository {
  /// Live photos in display order (tombstones filtered server-side by the
  /// caller; this returns every row so sync can converge).
  Future<List<CoverPhoto>> fetchAlbum(String coupleSpaceId);

  /// Uploads [bytes] then registers the photo via RPC in one logical step.
  ///
  /// [clientRequestId] makes retries idempotent: the server returns the
  /// original row when the same request lands twice.
  Future<CoverPhoto> addPhoto({
    required String coupleSpaceId,
    required String uploaderId,
    required Uint8List bytes,
    required CoverImageType type,
    required String clientRequestId,
  });

  Future<CoverPhoto> deletePhoto({
    required String photoId,
    required int revision,
  });

  Future<List<CoverPhoto>> reorderPhotos({
    required String coupleSpaceId,
    required List<String> photoIds,
  });

  Future<Uint8List> downloadPhoto(String storagePath);

  /// Best-effort orphan cleanup. Never throws.
  Future<void> deleteObjectQuietly(String storagePath);
}

class SupabaseCoverAlbumRepository implements CoverAlbumRepository {
  SupabaseCoverAlbumRepository({Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final Uuid _uuid;

  SupabaseClient get _client => Supabase.instance.client;

  static const String _bucket = homeCoverBucket;

  @override
  Future<List<CoverPhoto>> fetchAlbum(String coupleSpaceId) async {
    try {
      final rows = await _client
          .from('couple_cover_photos')
          .select()
          .eq('couple_space_id', coupleSpaceId)
          .order('sort_index', ascending: true);
      return [for (final row in rows) ?coverPhotoFromRow(row)];
    } catch (error) {
      throw mapHomeCoverError(error);
    }
  }

  @override
  Future<CoverPhoto> addPhoto({
    required String coupleSpaceId,
    required String uploaderId,
    required Uint8List bytes,
    required CoverImageType type,
    required String clientRequestId,
  }) async {
    final objectPath = homeCoverObjectPath(
      coupleSpaceId: coupleSpaceId,
      uploaderId: uploaderId,
      coverId: _uuid.v4(),
      type: type,
    );

    try {
      await _client.storage
          .from(_bucket)
          .uploadBinary(
            objectPath,
            bytes,
            fileOptions: FileOptions(
              contentType: type.contentType,
              cacheControl: '31536000',
            ),
          );
    } catch (error) {
      throw mapHomeCoverError(error);
    }

    try {
      final response = await _client.rpc(
        'add_cover_photo',
        params: {
          'p_storage_path': objectPath,
          'p_client_request_id': clientRequestId,
        },
      );
      final photo = coverPhotoFromRow(_firstRow(response));
      if (photo == null) {
        throw const HomeCoverException(HomeCoverErrorKind.server);
      }
      if (photo.storagePath != objectPath) {
        // A retry found the original committed row; our duplicate upload is
        // an orphan now.
        await deleteObjectQuietly(objectPath);
      }
      return photo;
    } catch (error) {
      await deleteObjectQuietly(objectPath);
      throw error is HomeCoverException ? error : mapHomeCoverError(error);
    }
  }

  @override
  Future<CoverPhoto> deletePhoto({
    required String photoId,
    required int revision,
  }) async {
    try {
      final response = await _client.rpc(
        'delete_cover_photo',
        params: {'p_photo_id': photoId, 'p_revision': revision},
      );
      final photo = coverPhotoFromRow(_firstRow(response));
      if (photo == null) {
        throw const HomeCoverException(HomeCoverErrorKind.server);
      }
      return photo;
    } catch (error) {
      throw mapHomeCoverError(error);
    }
  }

  @override
  Future<List<CoverPhoto>> reorderPhotos({
    required String coupleSpaceId,
    required List<String> photoIds,
  }) async {
    try {
      final response = await _client.rpc(
        'reorder_cover_photos',
        params: {
          'p_couple_space_id': coupleSpaceId,
          'p_photo_ids': photoIds,
        },
      );
      if (response is! List) {
        throw const HomeCoverException(HomeCoverErrorKind.server);
      }
      return [for (final row in response) ?coverPhotoFromRow(row)];
    } catch (error) {
      throw mapHomeCoverError(error);
    }
  }

  @override
  Future<Uint8List> downloadPhoto(String storagePath) async {
    try {
      return await _client.storage.from(_bucket).download(storagePath);
    } catch (error) {
      throw mapHomeCoverError(error);
    }
  }

  @override
  Future<void> deleteObjectQuietly(String storagePath) async {
    try {
      await _client.storage.from(_bucket).remove([storagePath]);
    } catch (_) {
      // Orphan cleanup is best effort; a leftover private object is harmless.
    }
  }
}

Object? _firstRow(Object? response) {
  if (response is List) {
    return response.isEmpty ? null : response.first;
  }
  return response;
}
