import 'package:image_picker/image_picker.dart';

import '../../data/note_image_storage.dart';

/// Picks a completion photo and uploads it to the private note-images bucket.
/// Injectable so the bucket-list widget tests never touch the gallery or
/// Storage.
abstract class BucketPhotoService {
  Future<String?> pickAndUpload({
    required String coupleSpaceId,
    required String userId,
    required String itemId,
  });
}

class GalleryBucketPhotoService implements BucketPhotoService {
  GalleryBucketPhotoService({
    ImagePicker? picker,
    this.storage = const NoteImageStorage(),
  }) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;
  final NoteImageStorage storage;

  @override
  Future<String?> pickAndUpload({
    required String coupleSpaceId,
    required String userId,
    required String itemId,
  }) async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (file == null) return null;
    return storage.uploadImage(
      file: file,
      coupleSpaceId: coupleSpaceId,
      userId: userId,
      noteId: itemId,
      index: 0,
    );
  }
}
