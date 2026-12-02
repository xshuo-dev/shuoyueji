import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/app_strings.dart';
import '../../data/note_image_storage.dart';
import '../../shared/widgets/cached_storage_image.dart';
import 'note_media.dart';

class NoteImageGallery extends StatefulWidget {
  const NoteImageGallery({super.key, required this.imagePaths});

  final List<String> imagePaths;

  @override
  State<NoteImageGallery> createState() => _NoteImageGalleryState();
}

class _NoteImageGalleryState extends State<NoteImageGallery> {
  List<String>? _urls;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(NoteImageGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.imagePaths, widget.imagePaths)) {
      _load();
    }
  }

  Future<void> _load() async {
    if (widget.imagePaths.isEmpty) {
      setState(() {
        _urls = const [];
        _loading = false;
        _failed = false;
      });
      return;
    }

    setState(() {
      _loading = true;
      _failed = false;
    });

    try {
      final urls = await const NoteImageStorage().createSignedUrls(
        widget.imagePaths,
      );
      if (!mounted) return;
      setState(() {
        _urls = urls;
        _loading = false;
      });
    } catch (e) {
      debugPrint('[NoteImages] sign failed: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return _NoteImageLayout(
        count: widget.imagePaths.length,
        tileBuilder: (context, index) => const _ImagePlaceholderTile(),
      );
    }

    if (_failed || _urls == null || _urls!.isEmpty) {
      return _ImageLoadError(onRetry: _load);
    }

    final urls = _urls!;
    final paths = widget.imagePaths;
    return _NoteImageLayout(
      count: paths.length,
      tileBuilder: (context, index) => _NoteImageTile(
        objectPath: paths[index],
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) => NoteImageViewer(
                imageUrls: urls,
                initialIndex: index < urls.length ? index : urls.length - 1,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _NoteImageLayout extends StatelessWidget {
  const _NoteImageLayout({required this.count, required this.tileBuilder});

  final int count;
  final IndexedWidgetBuilder tileBuilder;

  @override
  Widget build(BuildContext context) {
    if (count == 1) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: AspectRatio(aspectRatio: 4 / 3, child: tileBuilder(context, 0)),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: count,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: noteImageGridColumns(count),
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
      ),
      itemBuilder: tileBuilder,
    );
  }
}

class _NoteImageTile extends StatelessWidget {
  const _NoteImageTile({required this.objectPath, required this.onTap});

  /// Storage object path; the tile resolves bytes through the shared caches so
  /// a scrolled-back tile never downloads the photo twice.
  final String objectPath;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final strings = AppStrings.of(context);

    return GestureDetector(
      onTap: onTap,
      child: Semantics(
        button: true,
        label: strings.homeImageNotePreview,
        excludeSemantics: true,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: CachedStorageImage(
            bucket: NoteImageStorage.bucket,
            objectPath: objectPath,
            role: StorageImageRole.grid,
            // The host already clips to 12dp; the spec contributes fit + the
            // single-axis decode policy only.
            spec: const StorageImageSpec(
              role: StorageImageRole.grid,
              fit: BoxFit.cover,
              decodePolicy: ImageDecodePolicy.fitWidth,
            ),
            placeholder: ColoredBox(
              color: colorScheme.surfaceContainerHighest,
              child: const Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            errorBuilder: (context, error, stackTrace) => ColoredBox(
              color: colorScheme.surfaceContainerHighest,
              child: Icon(
                Icons.broken_image_outlined,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ImagePlaceholderTile extends StatelessWidget {
  const _ImagePlaceholderTile();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        Icons.image_outlined,
        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
      ),
    );
  }
}

class _ImageLoadError extends StatelessWidget {
  const _ImageLoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final strings = AppStrings.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.broken_image_outlined,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              strings.networkCheckConnectionError,
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: TextButton(
              onPressed: onRetry,
              child: Text(strings.authRetryLabel),
            ),
          ),
        ],
      ),
    );
  }
}

class NoteImageViewer extends StatefulWidget {
  const NoteImageViewer({
    super.key,
    required this.imageUrls,
    this.initialIndex = 0,
  });

  final List<String> imageUrls;
  final int initialIndex;

  @override
  State<NoteImageViewer> createState() => _NoteImageViewerState();
}

class _NoteImageViewerState extends State<NoteImageViewer> {
  late final PageController _pageController;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_precacheNeighbours(_index));
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// Warms the neighbouring pages at the same decode size, so swiping lands on
  /// a decoded frame instead of a spinner.
  Future<void> _precacheNeighbours(int index) async {
    if (!mounted) return;
    final decodeEdge = decodeTargetPixels(
      context,
      MediaQuery.sizeOf(context),
      ImageDecodePolicy.zoomedLongestEdge,
    );
    for (final neighbour in <int>[index + 1, index - 1]) {
      if (neighbour < 0 || neighbour >= widget.imageUrls.length) continue;
      try {
        await precacheImage(
          ResizeImage.resizeIfNeeded(
            decodeEdge,
            null,
            NetworkImage(widget.imageUrls[neighbour]),
          ),
          context,
          onError: (error, stackTrace) {},
        );
      } catch (_) {
        // A neighbour that fails to warm is simply re-requested on swipe.
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          '${_index + 1} / ${widget.imageUrls.length}',
          style: const TextStyle(fontSize: 14),
        ),
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.imageUrls.length,
        onPageChanged: (index) {
          setState(() => _index = index);
          unawaited(_precacheNeighbours(index));
        },
        itemBuilder: (context, index) {
          // The viewer never crops and never stretches: `contain` plus a
          // single-axis decode at twice the screen edge (capped by
          // kMaxZoomDecodeEdge) keeps pinch-zoom sharp without decoding a 12MP
          // bitmap.
          return InteractiveViewer(
            minScale: 1,
            maxScale: 4,
            child: Center(
              child: SignedStorageImage(
                url: widget.imageUrls[index],
                role: StorageImageRole.viewer,
                placeholder: const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
                errorBuilder: (context, error, stackTrace) => const Icon(
                  Icons.broken_image_outlined,
                  color: Colors.white54,
                  size: 48,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
