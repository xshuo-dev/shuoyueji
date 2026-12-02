import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../data/media_cache.dart';
import '../../data/signed_url_cache.dart';
import 'storage_image_spec.dart';

export 'storage_image_spec.dart';

/// Renders a private Storage object through the shared caches.
///
/// Resolution order: [SignedUrlCache] (auto re-signs when a signature nears
/// expiry) → [MediaCache] (LRU + disk, bounded downloads) → `Image.memory`
/// decoded at the on-screen size of its [role].
///
/// The disk layer always keeps the **original** bytes; only the in-memory
/// bitmap is resized, and only along one axis so the aspect ratio survives.
class CachedStorageImage extends StatefulWidget {
  const CachedStorageImage({
    super.key,
    required this.bucket,
    required this.objectPath,
    this.role = StorageImageRole.grid,
    this.spec,
    this.logicalWidth,
    this.logicalHeight,
    this.fit,
    this.alignment,
    this.placeholder,
    this.errorBuilder,
    this.signedUrls,
    this.mediaCache,
    this.gaplessPlayback = true,
  });

  final String bucket;
  final String objectPath;

  /// On-screen role; decides fit, decode policy and corner radius.
  final StorageImageRole role;

  /// Explicit override of [role]'s defaults.
  final StorageImageSpec? spec;

  /// On-screen width in dp. Falls back to the incoming layout constraint.
  final double? logicalWidth;

  /// On-screen height in dp. Falls back to the incoming layout constraint.
  final double? logicalHeight;

  /// Legacy override of the role's fit.
  final BoxFit? fit;

  final Alignment? alignment;
  final Widget? placeholder;
  final ImageErrorWidgetBuilder? errorBuilder;
  final SignedUrlCache? signedUrls;
  final MediaCache? mediaCache;
  final bool gaplessPlayback;

  @override
  State<CachedStorageImage> createState() => _CachedStorageImageState();
}

class _CachedStorageImageState extends State<CachedStorageImage> {
  late final SignedUrlCache _signedUrls =
      widget.signedUrls ?? SignedUrlCache.shared;
  late final MediaCache _mediaCache = widget.mediaCache ?? MediaCache.shared;

  Uint8List? _bytes;
  bool _failed = false;
  bool _retried = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CachedStorageImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bucket != widget.bucket ||
        oldWidget.objectPath != widget.objectPath) {
      _bytes = null;
      _failed = false;
      _retried = false;
      _load();
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    if (_failed || _bytes != null) {
      setState(() {
        _failed = false;
        _bytes = null;
      });
    }
    try {
      final signed = await _signedUrls.resolveOne(
        bucket: widget.bucket,
        objectPath: widget.objectPath,
      );
      final bytes = await _mediaCache.bytes(
        bucket: widget.bucket,
        objectPath: widget.objectPath,
        signedUrl: signed.url,
      );
      if (!mounted || generation != _generation) return;
      if (bytes == null || bytes.isEmpty) {
        throw StateError('empty media bytes for ${widget.objectPath}');
      }
      setState(() {
        _bytes = bytes;
        _failed = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      if (!_retried) {
        // Most first failures are a signature that expired between the cache
        // write and the download: drop both layers, re-sign once, then retry.
        _retried = true;
        _signedUrls.invalidate(
          bucket: widget.bucket,
          objectPaths: [widget.objectPath],
        );
        await _mediaCache.invalidate(
          bucket: widget.bucket,
          objectPath: widget.objectPath,
        );
        if (!mounted || generation != _generation) return;
        await _load();
        return;
      }
      setState(() {
        _failed = true;
        _bytes = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final spec = _spec;

        if (_failed) {
          final builder = widget.errorBuilder;
          if (builder != null) {
            return builder(
              context,
              StateError('failed to load ${widget.objectPath}'),
              StackTrace.empty,
            );
          }
          return _DefaultImageError(
            logicalWidth: _logicalWidth(constraints),
            logicalHeight: _logicalHeight(constraints),
            borderRadius: spec.borderRadius,
          );
        }

        final bytes = _bytes;
        if (bytes == null) {
          return widget.placeholder ??
              _DefaultImagePlaceholder(
                logicalWidth: _logicalWidth(constraints),
                logicalHeight: _logicalHeight(constraints),
                borderRadius: spec.borderRadius,
              );
        }

        final decoded = decodeTargetPixels(
          context,
          Size(
            _logicalWidth(constraints) ?? double.infinity,
            _logicalHeight(constraints) ?? double.infinity,
          ),
          spec.decodePolicy,
        );

        final image = Image.memory(
          bytes,
          fit: widget.fit ?? spec.fit,
          alignment: widget.alignment ?? spec.alignment,
          gaplessPlayback: widget.gaplessPlayback,
          // One axis only: decoding with both dimensions would stretch the
          // picture, which is exactly the 0.3.8 regression.
          cacheWidth: decoded,
          errorBuilder: widget.errorBuilder,
        );

        final radius = spec.borderRadius;
        if (radius == null) return image;
        return ClipRRect(borderRadius: BorderRadius.circular(radius), child: image);
      },
    );
  }

  StorageImageSpec get _spec {
    final override = widget.spec;
    if (override != null) return override;
    final base = StorageImageSpec.of(widget.role);
    // A host that already clips (legacy layouts) must not be clipped twice.
    return base;
  }

  double? _logicalWidth(BoxConstraints constraints) {
    final width = widget.logicalWidth;
    if (width != null && width > 0) return width;
    if (constraints.hasBoundedWidth && constraints.maxWidth.isFinite) {
      return constraints.maxWidth;
    }
    return null;
  }

  double? _logicalHeight(BoxConstraints constraints) {
    final height = widget.logicalHeight;
    if (height != null && height > 0) return height;
    if (constraints.hasBoundedHeight && constraints.maxHeight.isFinite) {
      return constraints.maxHeight;
    }
    return null;
  }
}

/// Renders an already-signed URL with the same role contract as
/// [CachedStorageImage].
///
/// Used where the object path is not available (a `RecentEntry` that exposes
/// only a signed URL, gallery items handed over as URLs) and inside the
/// full-screen viewer. Decoding still goes through [ImageDecodePolicy] so a URL
/// surface can never stretch a photo either.
class SignedStorageImage extends StatelessWidget {
  const SignedStorageImage({
    super.key,
    required this.url,
    this.role = StorageImageRole.thumbnail,
    this.spec,
    this.logicalWidth,
    this.logicalHeight,
    this.fit,
    this.alignment,
    this.placeholder,
    this.errorBuilder,
    this.gaplessPlayback = true,
  });

  final String url;
  final StorageImageRole role;
  final StorageImageSpec? spec;
  final double? logicalWidth;
  final double? logicalHeight;
  final BoxFit? fit;
  final Alignment? alignment;
  final Widget? placeholder;
  final ImageErrorWidgetBuilder? errorBuilder;
  final bool gaplessPlayback;

  @override
  Widget build(BuildContext context) {
    final resolved = spec ?? StorageImageSpec.of(role);
    return LayoutBuilder(
      builder: (context, constraints) {
        final boxWidth = _size(logicalWidth, constraints.hasBoundedWidth, constraints.maxWidth);
        final boxHeight = _size(logicalHeight, constraints.hasBoundedHeight, constraints.maxHeight);
        final decoded = decodeTargetPixels(
          context,
          Size(boxWidth ?? double.infinity, boxHeight ?? double.infinity),
          resolved.decodePolicy,
        );
        final image = Image.network(
          url,
          fit: fit ?? resolved.fit,
          alignment: alignment ?? resolved.alignment,
          gaplessPlayback: gaplessPlayback,
          cacheWidth: decoded,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return placeholder ??
                ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: const Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                );
          },
          errorBuilder: errorBuilder ??
              (context, error, stackTrace) => _DefaultImageError(
                logicalWidth: boxWidth,
                logicalHeight: boxHeight,
                borderRadius: resolved.borderRadius,
              ),
        );
        final radius = resolved.borderRadius;
        if (radius == null) return image;
        return ClipRRect(borderRadius: BorderRadius.circular(radius), child: image);
      },
    );
  }

  static double? _size(double? explicit, bool bounded, double max) {
    if (explicit != null && explicit > 0) return explicit;
    if (bounded && max.isFinite) return max;
    return null;
  }
}

class _DefaultImagePlaceholder extends StatelessWidget {
  const _DefaultImagePlaceholder({
    this.logicalWidth,
    this.logicalHeight,
    this.borderRadius,
  });

  final double? logicalWidth;
  final double? logicalHeight;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final box = SizedBox(
      width: logicalWidth,
      height: logicalHeight,
      child: ColoredBox(
        color: colors.surfaceContainerHighest,
        child: const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
    );
    final radius = borderRadius;
    if (radius == null) return box;
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: box);
  }
}

class _DefaultImageError extends StatelessWidget {
  const _DefaultImageError({
    this.logicalWidth,
    this.logicalHeight,
    this.borderRadius,
  });

  final double? logicalWidth;
  final double? logicalHeight;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final box = SizedBox(
      width: logicalWidth,
      height: logicalHeight,
      child: ColoredBox(
        color: colors.surfaceContainerHighest,
        child: Icon(
          Icons.broken_image_outlined,
          color: colors.onSurfaceVariant,
          size: 20,
        ),
      ),
    );
    final radius = borderRadius;
    if (radius == null) return box;
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: box);
  }
}
