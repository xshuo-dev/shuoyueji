import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/timeline/note_media.dart';
import 'signed_url_cache.dart';

class NoteImageStorage {
  const NoteImageStorage();

  static const String bucket = 'note-images';

  /// Global default lifetime, owned by [kSignedMediaUrlTtlSeconds] so every
  /// private bucket signs with the same 24h window.
  static const int signedUrlExpirySeconds = kSignedMediaUrlTtlSeconds;

  SupabaseClient get _client => Supabase.instance.client;

  Future<String> uploadImage({
    required XFile file,
    required String coupleSpaceId,
    required String userId,
    required String noteId,
    required int index,
  }) async {
    final extension = _extensionOf(file.path);
    final objectPath = noteImageObjectPath(
      coupleSpaceId: coupleSpaceId,
      userId: userId,
      noteId: noteId,
      index: index,
      extension: extension,
    );
    final bytes = await file.readAsBytes();
    await _client.storage
        .from(bucket)
        .uploadBinary(
          objectPath,
          bytes,
          fileOptions: FileOptions(
            contentType: _contentTypeOf(extension),
            cacheControl: '31536000',
          ),
        );
    return objectPath;
  }

  /// Signs [paths] through the shared single-flight cache: duplicate paths in
  /// one frame cost one request, and still-valid signatures are reused.
  Future<List<String>> createSignedUrls(List<String> paths) {
    return SignedUrlCache.shared.resolveUrls(
      bucket: bucket,
      objectPaths: paths,
    );
  }

  Future<void> removeImages(List<String> paths) async {
    if (paths.isEmpty) return;
    await _client.storage.from(bucket).remove(paths);
  }
}

String _extensionOf(String path) {
  final name = path.replaceAll('\\', '/').split('/').last;
  final dot = name.lastIndexOf('.');
  if (dot < 0 || dot == name.length - 1) return 'jpg';
  return name.substring(dot + 1).toLowerCase();
}

String _contentTypeOf(String extension) {
  switch (extension) {
    case 'png':
      return 'image/png';
    case 'webp':
      return 'image/webp';
    default:
      return 'image/jpeg';
  }
}
