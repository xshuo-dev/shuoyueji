/// One photo in a couple space's shared cover album.
class CoverPhoto {
  const CoverPhoto({
    required this.id,
    required this.coupleSpaceId,
    required this.storagePath,
    required this.sortIndex,
    required this.revision,
    required this.uploadedBy,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
  });

  final String id;
  final String coupleSpaceId;
  final String storagePath;
  final int sortIndex;
  final int revision;
  final String uploadedBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;
}

/// Product default cap for the shared album; the server enforces the same.
const int maxCoverAlbumPhotos = 12;

CoverPhoto? coverPhotoFromRow(Object? row) {
  if (row is! Map) return null;
  final id = row['id'];
  final storagePath = row['storage_path'];
  if (id is! String || id.trim().isEmpty) return null;
  if (storagePath is! String || storagePath.trim().isEmpty) return null;
  return CoverPhoto(
    id: id.trim(),
    coupleSpaceId: (row['couple_space_id'] as String?) ?? '',
    storagePath: storagePath.trim(),
    sortIndex: _parseInt(row['sort_index']),
    revision: _parseInt(row['revision'], fallback: 1),
    uploadedBy: (row['uploaded_by'] as String?) ?? '',
    createdAt: _parseTimestamp(row['created_at']),
    updatedAt: _parseTimestamp(row['updated_at']),
    deletedAt: _parseTimestamp(row['deleted_at']),
  );
}

/// The visible album: live photos in display order.
List<CoverPhoto> coverAlbumActivePhotos(Iterable<CoverPhoto> photos) {
  final active = photos.where((p) => !p.isDeleted).toList()
    ..sort((a, b) => a.sortIndex.compareTo(b.sortIndex));
  return active;
}

/// The photo id makes each file unique and stable across URL refreshes.
String coverPhotoCacheFileName({
  required String coupleSpaceId,
  required String photoId,
}) {
  return 'cover_photo_${coupleSpaceId}_$photoId.img';
}

int _parseInt(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

DateTime? _parseTimestamp(Object? value) {
  if (value is String) return DateTime.tryParse(value);
  return null;
}
