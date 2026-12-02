import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../features/home/home_cover.dart';

abstract class HomeCoverRepository {
  Future<CoupleCover?> fetchCover(String coupleSpaceId);

  /// Uploads [bytes] then atomically swaps the space's cover pointer.
  ///
  /// Returns the server's resulting row. If this device lost a concurrent
  /// update, `keptUpload` is false and the uploaded object has already been
  /// cleaned up.
  Future<HomeCoverPublishResult> publishCover({
    required String coupleSpaceId,
    required String uploaderId,
    required Uint8List bytes,
    required CoverImageType type,
  });

  Future<CoupleCover?> clearCover(String coupleSpaceId);

  Future<Uint8List> downloadCover(String objectPath);

  /// Best-effort orphan cleanup. Never throws.
  Future<void> deleteObjectQuietly(String objectPath);
}

class SupabaseHomeCoverRepository implements HomeCoverRepository {
  SupabaseHomeCoverRepository({Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final Uuid _uuid;

  SupabaseClient get _client => Supabase.instance.client;

  static const String _bucket = homeCoverBucket;

  @override
  Future<CoupleCover?> fetchCover(String coupleSpaceId) async {
    try {
      final row = await _client
          .from('couple_covers')
          .select()
          .eq('couple_space_id', coupleSpaceId)
          .maybeSingle();
      return coupleCoverFromRow(row);
    } catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<HomeCoverPublishResult> publishCover({
    required String coupleSpaceId,
    required String uploaderId,
    required Uint8List bytes,
    required CoverImageType type,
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
      throw _mapError(error);
    }

    try {
      final response = await _client.rpc(
        'set_couple_cover',
        params: {'p_object_path': objectPath},
      );
      final cover = coupleCoverFromRow(_firstRow(response));
      if (cover == null) {
        throw const HomeCoverException(HomeCoverErrorKind.server);
      }
      if (cover.objectPath != objectPath) {
        await deleteObjectQuietly(objectPath);
        return HomeCoverPublishResult(cover: cover, keptUpload: false);
      }
      return HomeCoverPublishResult(cover: cover, keptUpload: true);
    } catch (error) {
      // The RPC may have committed even though the response never arrived, so
      // check the pointer before deleting an object it might now reference.
      try {
        final current = await fetchCover(coupleSpaceId);
        if (current != null && current.objectPath == objectPath) {
          return HomeCoverPublishResult(cover: current, keptUpload: true);
        }
      } catch (_) {
        // Fall through: without proof the pointer references it, drop it.
      }
      await deleteObjectQuietly(objectPath);
      throw error is HomeCoverException ? error : _mapError(error);
    }
  }

  @override
  Future<CoupleCover?> clearCover(String coupleSpaceId) async {
    try {
      final response = await _client.rpc(
        'clear_couple_cover',
        params: {'p_couple_space_id': coupleSpaceId},
      );
      return coupleCoverFromRow(_firstRow(response));
    } catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<Uint8List> downloadCover(String objectPath) async {
    try {
      return await _client.storage.from(_bucket).download(objectPath);
    } catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<void> deleteObjectQuietly(String objectPath) async {
    try {
      await _client.storage.from(_bucket).remove([objectPath]);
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

HomeCoverException _mapError(Object error) => mapHomeCoverError(error);

/// Shared network/permission error mapping for the cover features.
HomeCoverException mapHomeCoverError(Object error) {
  if (error is HomeCoverException) return error;
  if (error is SocketException || error is TimeoutException) {
    return const HomeCoverException(HomeCoverErrorKind.offline);
  }
  if (error is StorageException) {
    final status = error.statusCode;
    final message = error.message.toLowerCase();
    if (message.contains('too large') || status == '413') {
      return const HomeCoverException(HomeCoverErrorKind.tooLarge);
    }
    if (status == '401' ||
        status == '403' ||
        message.contains('row-level security') ||
        message.contains('unauthorized')) {
      return const HomeCoverException(HomeCoverErrorKind.permissionDenied);
    }
    return const HomeCoverException(HomeCoverErrorKind.server);
  }
  if (error is PostgrestException) {
    final message = error.message.toLowerCase();
    if (error.code == '40001' || message.contains('refresh and retry')) {
      return const HomeCoverException(HomeCoverErrorKind.conflict);
    }
    if (message.contains('album is full')) {
      return const HomeCoverException(HomeCoverErrorKind.albumFull);
    }
    if (error.code == '42501' ||
        message.contains('row-level security') ||
        message.contains('permission denied') ||
        message.contains('not an active couple member') ||
        message.contains('no active couple space')) {
      return const HomeCoverException(HomeCoverErrorKind.permissionDenied);
    }
    return const HomeCoverException(HomeCoverErrorKind.server);
  }
  if (error is AuthException) {
    return const HomeCoverException(HomeCoverErrorKind.permissionDenied);
  }
  final text = error.toString().toLowerCase();
  if (text.contains('socketexception') ||
      text.contains('failed host lookup') ||
      text.contains('connection') ||
      text.contains('timeout')) {
    return const HomeCoverException(HomeCoverErrorKind.offline);
  }
  return const HomeCoverException(HomeCoverErrorKind.server);
}
