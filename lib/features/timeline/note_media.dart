const int maxNoteImages = 9;

const Set<String> _supportedImageExtensions = {'jpg', 'jpeg', 'png', 'webp'};

bool canPublishNote({required String body, required int imageCount}) {
  return body.trim().isNotEmpty || imageCount > 0;
}

bool isSupportedNoteImagePath(String path) {
  final name = path.replaceAll('\\', '/').split('/').last;
  final dot = name.lastIndexOf('.');
  if (dot < 0) return false;
  return _supportedImageExtensions.contains(
    name.substring(dot + 1).toLowerCase(),
  );
}

int noteImageGridColumns(int count) {
  if (count <= 1) return 1;
  if (count <= 4) return 2;
  return 3;
}

String noteImageObjectPath({
  required String coupleSpaceId,
  required String userId,
  required String noteId,
  required int index,
  required String extension,
}) {
  var normalized = extension.toLowerCase();
  if (normalized.startsWith('.')) {
    normalized = normalized.substring(1);
  }
  if (!_supportedImageExtensions.contains(normalized)) {
    normalized = 'jpg';
  }
  return '$coupleSpaceId/$userId/$noteId/$index.$normalized';
}
