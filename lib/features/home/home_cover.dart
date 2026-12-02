import 'dart:typed_data';

/// Private bucket that holds one shared cover per couple space.
const String homeCoverBucket = 'couple-covers';

/// Matches the bucket's `file_size_limit`.
const int maxHomeCoverBytes = 8 * 1024 * 1024;

enum CoverImageType { jpeg, png, webp }

extension CoverImageTypeX on CoverImageType {
  String get extension => switch (this) {
    CoverImageType.jpeg => 'jpg',
    CoverImageType.png => 'png',
    CoverImageType.webp => 'webp',
  };

  String get contentType => switch (this) {
    CoverImageType.jpeg => 'image/jpeg',
    CoverImageType.png => 'image/png',
    CoverImageType.webp => 'image/webp',
  };
}

enum CoverUploadRejection { empty, tooLarge, unsupportedType }

enum HomeCoverErrorKind {
  tooLarge,
  unsupportedType,
  permissionDenied,
  offline,
  server,
  missingSpace,
  conflict,
  albumFull,
}

class HomeCoverException implements Exception {
  const HomeCoverException(this.kind);

  final HomeCoverErrorKind kind;

  @override
  String toString() => 'HomeCoverException($kind)';
}

/// Detects the format from magic bytes instead of trusting the file extension,
/// because the bucket only accepts jpeg/png/webp.
CoverImageType? sniffCoverImageType(List<int> bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0D &&
      bytes[5] == 0x0A &&
      bytes[6] == 0x1A &&
      bytes[7] == 0x0A) {
    return CoverImageType.png;
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return CoverImageType.webp;
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return CoverImageType.jpeg;
  }
  return null;
}

CoverUploadRejection? validateHomeCoverUpload(Uint8List bytes) {
  if (bytes.isEmpty) return CoverUploadRejection.empty;
  if (bytes.length > maxHomeCoverBytes) return CoverUploadRejection.tooLarge;
  if (sniffCoverImageType(bytes) == null) {
    return CoverUploadRejection.unsupportedType;
  }
  return null;
}

/// Whether [bytes] reached an end-of-file marker for its format.
///
/// A cache read can land while a previous write is still in flight, so a valid
/// signature alone does not prove the bytes are complete.
bool isCompleteCoverImage(List<int> bytes) {
  final type = sniffCoverImageType(bytes);
  if (type == null) return false;
  switch (type) {
    case CoverImageType.png:
      const iend = <int>[0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82];
      if (bytes.length < 8 + iend.length) return false;
      for (var i = 0; i < iend.length; i++) {
        if (bytes[bytes.length - iend.length + i] != iend[i]) return false;
      }
      return true;
    case CoverImageType.jpeg:
      return bytes.length >= 4 &&
          bytes[bytes.length - 2] == 0xFF &&
          bytes[bytes.length - 1] == 0xD9;
    case CoverImageType.webp:
      if (bytes.length < 12) return false;
      final riffSize =
          bytes[4] | bytes[5] << 8 | bytes[6] << 16 | bytes[7] << 24;
      return riffSize + 8 <= bytes.length;
  }
}

/// `spaceId/uploaderId/randomId.ext` keeps objects isolated per couple and
/// gives every replacement a fresh name, so a stale client can never overwrite
/// a live cover.
String homeCoverObjectPath({
  required String coupleSpaceId,
  required String uploaderId,
  required String coverId,
  required CoverImageType type,
}) {
  return '$coupleSpaceId/$uploaderId/$coverId.${type.extension}';
}

String homeCoverExtension(CoverImageType type) => type.extension;

class CoupleCover {
  const CoupleCover({
    required this.objectPath,
    required this.version,
    this.updatedBy,
    this.updatedAt,
  });

  final String objectPath;
  final int version;
  final String? updatedBy;
  final DateTime? updatedAt;
}

class HomeCoverPublishResult {
  const HomeCoverPublishResult({required this.cover, required this.keptUpload});

  /// The space's authoritative row after the swap.
  final CoupleCover cover;

  /// False when another device replaced the pointer between our upload and
  /// the swap, so [cover] describes their photo instead of ours.
  final bool keptUpload;
}

CoupleCover? coupleCoverFromRow(Object? row) {
  if (row is! Map) return null;
  final rawPath = row['object_path'];
  if (rawPath is! String || rawPath.trim().isEmpty) return null;
  return CoupleCover(
    objectPath: rawPath.trim(),
    version: _parseVersion(row['version']),
    updatedBy: row['updated_by'] as String?,
    updatedAt: _parseTimestamp(row['updated_at']),
  );
}

int _parseVersion(Object? value) {
  if (value is int && value > 0) return value;
  if (value is num && value > 0) return value.toInt();
  if (value is String) {
    final parsed = int.tryParse(value.trim());
    if (parsed != null && parsed > 0) return parsed;
  }
  return 1;
}

DateTime? _parseTimestamp(Object? value) {
  if (value is String) return DateTime.tryParse(value);
  return null;
}

/// The file name carries the server version so a revision bump always misses
/// the previous cached bytes instead of showing a stale cover.
String homeCoverCacheFileName({
  required String coupleSpaceId,
  required int version,
}) {
  final safeSpace = coupleSpaceId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  return 'home_cover_${safeSpace}_$version.img';
}

String homeCoverCacheSpacePrefix(String coupleSpaceId) {
  final safeSpace = coupleSpaceId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  return 'home_cover_${safeSpace}_';
}

/// Used to recover the newest cached cover when the metadata fetch fails.
int? homeCoverCacheVersion(String coupleSpaceId, String fileName) {
  final prefix = homeCoverCacheSpacePrefix(coupleSpaceId);
  if (!fileName.startsWith(prefix) || !fileName.endsWith('.img')) return null;
  final version = int.tryParse(
    fileName.substring(prefix.length, fileName.length - '.img'.length),
  );
  if (version == null || version < 1) return null;
  return version;
}
