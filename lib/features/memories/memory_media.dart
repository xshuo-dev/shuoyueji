import 'dart:async';

import 'package:flutter/material.dart';

import '../../shared/widgets/cached_storage_image.dart';

import '../../app/app_theme.dart';
import '../../data/note_image_storage.dart';
import '../../data/signed_url_cache.dart';

enum MemoryMediaBucket { noteImages, coverPhotos }

/// Resolves private Storage paths into short-lived signed URLs. Kept injectable
/// so widget tests never touch the network.
abstract class MemoryMediaResolver {
  Future<List<String>> signedUrls({
    required MemoryMediaBucket bucket,
    required List<String> paths,
  });
}

class SupabaseMemoryMediaResolver implements MemoryMediaResolver {
  const SupabaseMemoryMediaResolver();

  static const String coverBucket = 'couple-covers';

  @override
  Future<List<String>> signedUrls({
    required MemoryMediaBucket bucket,
    required List<String> paths,
  }) async {
    if (paths.isEmpty) return const <String>[];
    switch (bucket) {
      case MemoryMediaBucket.noteImages:
        return const NoteImageStorage().createSignedUrls(paths);
      case MemoryMediaBucket.coverPhotos:
        // Same 24h TTL and single-flight cache as note images. The old 1h window
        // re-signed on every visit and could expire mid-scroll; it also filtered
        // empty URLs, which shifted every later thumbnail by one slot.
        return SignedUrlCache.shared.resolveUrls(
          bucket: coverBucket,
          objectPaths: paths,
        );
    }
  }
}

/// Horizontal thumbnail strip for memory images (bucket completion photos,
/// timeline note images and cover-album photos).
class MemoryImageStrip extends StatefulWidget {
  const MemoryImageStrip({
    super.key,
    required this.bucket,
    required this.paths,
    this.resolver,
    this.height = 96,
  });

  final MemoryMediaBucket bucket;
  final List<String> paths;
  final MemoryMediaResolver? resolver;
  final double height;

  @override
  State<MemoryImageStrip> createState() => _MemoryImageStripState();
}

class _MemoryImageStripState extends State<MemoryImageStrip> {
  late final MemoryMediaResolver _resolver =
      widget.resolver ?? const SupabaseMemoryMediaResolver();
  List<String>? _urls;
  bool _failed = false;

  /// Thumbnails that already burned their one automatic retry.
  final Set<int> _retried = <int>{};

  /// Decoded size for one strip thumbnail: never the camera resolution.
  ImageProvider _provider(BuildContext context, String url) {
    // One axis only: a wide photo in this strip must keep its own aspect ratio.
    final width = decodePixels(context, widget.height * 0.86);
    return ResizeImage.resizeIfNeeded(width, null, NetworkImage(url));
  }

  /// Drops the failed decode and rebuilds once, so a transient 403 from an
  /// expired signature does not leave a permanent broken icon.
  void _retryOnce(int index, BuildContext context) {
    if (!mounted || !_retried.add(index)) return;
    final urls = _urls;
    if (urls == null || index >= urls.length) return;
    final provider = _provider(context, urls[index]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(provider.evict());
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(MemoryImageStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paths != widget.paths || oldWidget.bucket != widget.bucket) {
      _load();
    }
  }

  Future<void> _load() async {
    if (widget.paths.isEmpty) {
      setState(() => _urls = const []);
      return;
    }
    try {
      final urls = await _resolver.signedUrls(
        bucket: widget.bucket,
        paths: widget.paths,
      );
      if (!mounted) return;
      setState(() {
        _urls = urls;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (widget.paths.isEmpty) return const SizedBox.shrink();
    if (_urls == null && !_failed) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
            ),
          ),
        ),
      );
    }
    final urls = _urls ?? const <String>[];
    if (urls.isEmpty) {
      return Row(
        children: [
          Icon(
            Icons.photo_outlined,
            size: 16,
            color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
          ),
          const SizedBox(width: 6),
          Text(
            '${widget.paths.length}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      );
    }
    return SizedBox(
      height: widget.height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: urls.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) => ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image(
            image: _provider(context, urls[index]),
            width: widget.height * 0.86,
            height: widget.height,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stack) {
              _retryOnce(index, context);
              return Container(
                width: widget.height * 0.86,
                color: isDark ? AppTheme.nightMuted : AppTheme.blushMist,
                child: Icon(
                  Icons.broken_image_outlined,
                  size: 18,
                  color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
