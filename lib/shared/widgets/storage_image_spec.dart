import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// How a private image is decoded into memory before it is painted.
///
/// Every policy decodes with **one** target dimension only. Passing both
/// `targetWidth` and `targetHeight` makes the engine resize to exactly that
/// box, ignoring the source aspect ratio — that is what stretched the 0.3.8
/// grid photos. See `test/storage_image_spec_test.dart` for the regression
/// guard.
enum ImageDecodePolicy {
  /// Decode at the on-screen pixel width. The height follows the source aspect
  /// ratio, so a 16:9 photo in a square slot arrives as 16:9 and `BoxFit.cover`
  /// crops it instead of squashing it.
  fitWidth,

  /// Decode at the longest on-screen edge. Used for full-screen surfaces whose
  /// box changes orientation.
  fitLongestEdge,

  /// Decode at twice the longest on-screen edge, capped at [kMaxZoomDecodeEdge],
  /// so pinch-zoom in the viewer stays sharp without decoding a 12MP bitmap.
  zoomedLongestEdge,
}

/// Upper bound for zoomed viewer decodes (px). 2048 is ~16 MB decoded.
const int kMaxZoomDecodeEdge = 2048;

/// The on-screen role of a private image. Each role pins the parts that must
/// stay consistent across the app: fit, decode policy and corner radius.
enum StorageImageRole {
  /// Small list/tile thumbnail (recent entries, strips).
  thumbnail,

  /// Square grid tile in a note's photo layout.
  grid,

  /// Wide cover photo (home hero, album cover, note cover).
  cover,

  /// Circular profile photo.
  avatar,

  /// Full-screen, zoomable viewer. Always `BoxFit.contain`: never crop the
  /// original picture.
  viewer,
}

/// Immutable display contract for one image role.
@immutable
class StorageImageSpec {
  const StorageImageSpec({
    required this.role,
    required this.fit,
    required this.decodePolicy,
    this.borderRadius,
    this.alignment = Alignment.center,
  });

  final StorageImageRole role;
  final BoxFit fit;
  final ImageDecodePolicy decodePolicy;

  /// Corner radius applied by the widget itself. `null` means the host already
  /// clips (legacy layout) and the image must not clip a second time.
  final double? borderRadius;

  final Alignment alignment;

  static const StorageImageSpec thumbnail = StorageImageSpec(
    role: StorageImageRole.thumbnail,
    fit: BoxFit.cover,
    decodePolicy: ImageDecodePolicy.fitWidth,
    borderRadius: 12,
  );

  static const StorageImageSpec grid = StorageImageSpec(
    role: StorageImageRole.grid,
    fit: BoxFit.cover,
    decodePolicy: ImageDecodePolicy.fitWidth,
    borderRadius: 12,
  );

  static const StorageImageSpec cover = StorageImageSpec(
    role: StorageImageRole.cover,
    fit: BoxFit.cover,
    decodePolicy: ImageDecodePolicy.fitWidth,
  );

  static const StorageImageSpec avatar = StorageImageSpec(
    role: StorageImageRole.avatar,
    fit: BoxFit.cover,
    decodePolicy: ImageDecodePolicy.fitWidth,
    borderRadius: 999,
  );

  static const StorageImageSpec viewer = StorageImageSpec(
    role: StorageImageRole.viewer,
    fit: BoxFit.contain,
    decodePolicy: ImageDecodePolicy.zoomedLongestEdge,
  );

  static StorageImageSpec of(StorageImageRole role) {
    switch (role) {
      case StorageImageRole.thumbnail:
        return thumbnail;
      case StorageImageRole.grid:
        return grid;
      case StorageImageRole.cover:
        return cover;
      case StorageImageRole.avatar:
        return avatar;
      case StorageImageRole.viewer:
        return viewer;
    }
  }

  StorageImageSpec copyWith({
    BoxFit? fit,
    ImageDecodePolicy? decodePolicy,
    double? borderRadius,
    Alignment? alignment,
  }) {
    return StorageImageSpec(
      role: role,
      fit: fit ?? this.fit,
      decodePolicy: decodePolicy ?? this.decodePolicy,
      borderRadius: borderRadius ?? this.borderRadius,
      alignment: alignment ?? this.alignment,
    );
  }
}

/// Physical pixel size used for image decoding at [logical] dp.
int decodePixels(BuildContext context, double logical) =>
    (logical * MediaQuery.devicePixelRatioOf(context)).round();

/// Decode target for one on-screen [box], in physical pixels.
///
/// Returns `null` when the box is not measurable (unbounded constraints): the
/// caller then decodes at the source size instead of guessing.
int? decodeTargetPixels(
  BuildContext context,
  Size box,
  ImageDecodePolicy policy,
) {
  final width = box.width;
  final height = box.height;
  final hasWidth = width.isFinite && width > 0;
  final hasHeight = height.isFinite && height > 0;
  if (!hasWidth && !hasHeight) return null;

  final double logical;
  switch (policy) {
    case ImageDecodePolicy.fitWidth:
      logical = hasWidth
          ? width
          : height; // width unknown: fall back to the height edge.
    case ImageDecodePolicy.fitLongestEdge:
      logical = hasWidth && hasHeight ? math.max(width, height) : (hasWidth ? width : height);
    case ImageDecodePolicy.zoomedLongestEdge:
      final edge = hasWidth && hasHeight ? math.max(width, height) : (hasWidth ? width : height);
      logical = edge * 2;
  }
  final pixels = decodePixels(context, logical);
  if (pixels <= 0) return null;
  return math.min(pixels, kMaxZoomDecodeEdge);
}
