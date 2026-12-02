import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../shared/widgets/cached_storage_image.dart';
import '../../data/cover_upload_queue.dart';
import 'cover_album_controller.dart';

/// Rotates the couple's shared cover photos inside the existing hero frame.
///
/// Autoplay advances every five seconds. A manual swipe buys ten quiet seconds
/// so the photo you just chose stays put, and the timer stops entirely while
/// the app is backgrounded.
class CoverCarousel extends StatefulWidget {
  const CoverCarousel({
    super.key,
    required this.album,
    required this.strings,
    this.height = 250,
    this.showArrows = false,
    this.onPhotoTap,
  });

  final CoverAlbumController album;
  final AppStrings strings;
  final double height;
  final bool showArrows;
  final VoidCallback? onPhotoTap;

  @override
  State<CoverCarousel> createState() => _CoverCarouselState();
}

class _CoverCarouselState extends State<CoverCarousel>
    with WidgetsBindingObserver {
  static const _advanceEvery = Duration(seconds: 5);
  static const _quietAfterSwipe = Duration(seconds: 10);

  final PageController _pages = PageController();
  final Map<String, Future<Uint8List?>> _pendingBytes = {};
  Timer? _autoAdvance;
  Timer? _quiet;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.album.addListener(_onAlbumChanged);
    _startAutoplay();
  }

  @override
  void didUpdateWidget(covariant CoverCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.album, widget.album)) {
      oldWidget.album.removeListener(_onAlbumChanged);
      widget.album.addListener(_onAlbumChanged);
    }
  }

  @override
  void dispose() {
    _autoAdvance?.cancel();
    _quiet?.cancel();
    widget.album.removeListener(_onAlbumChanged);
    WidgetsBinding.instance.removeObserver(this);
    _pages.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startAutoplay();
    } else {
      _autoAdvance?.cancel();
      _autoAdvance = null;
      _quiet?.cancel();
      _quiet = null;
    }
  }

  void _startAutoplay() {
    _quiet?.cancel();
    _quiet = null;
    _autoAdvance?.cancel();
    _autoAdvance = Timer.periodic(_advanceEvery, (_) => _advance());
  }

  /// A manual swipe pauses autoplay so the photo just chosen stays on screen.
  void _onUserScroll() {
    _autoAdvance?.cancel();
    _autoAdvance = null;
    _quiet?.cancel();
    _quiet = Timer(_quietAfterSwipe, _startAutoplay);
  }

  int get _pageCount =>
      widget.album.photos.length + widget.album.pendingUploads.length;

  void _onAlbumChanged() {
    if (!mounted) return;
    final live = {
      for (final task in widget.album.pendingUploads) task.clientRequestId,
    };
    _pendingBytes.removeWhere((key, _) => !live.contains(key));
    final count = _pageCount;
    if (count > 0 && _index >= count) {
      _index = count - 1;
      if (_pages.hasClients) _pages.jumpToPage(_index);
    }
    setState(() {});
  }

  void _advance() {
    if (!mounted || !_pages.hasClients) return;
    final count = _pageCount;
    if (count < 2) return;
    _pages.animateToPage(
      (_index + 1) % count,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  void _step(int delta) {
    if (!_pages.hasClients) return;
    final count = _pageCount;
    if (count < 2) return;
    _onUserScroll();
    _pages.animateToPage(
      (_index + delta + count) % count,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  Future<Uint8List?> _bytesFor(CoverUploadTask task) {
    return _pendingBytes.putIfAbsent(
      task.clientRequestId,
      () => widget.album.pendingBytes(task),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.album.photos;
    final pending = widget.album.pendingUploads;
    final count = photos.length + pending.length;
    if (count == 0) return const SizedBox.shrink();

    return SizedBox(
      height: widget.height,
      child: Stack(
        children: [
          Positioned.fill(
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: (notification) {
                if (notification.dragDetails != null) _onUserScroll();
                return false;
              },
              child: PageView.builder(
                key: const ValueKey('cover-carousel'),
                controller: _pages,
                itemCount: count,
                onPageChanged: (value) => setState(() => _index = value),
                itemBuilder: (context, index) {
                  if (index < photos.length) {
                    final photo = photos[index];
                    return GestureDetector(
                      onTap: widget.onPhotoTap,
                      child: _PhotoPage(
                        key: ValueKey('cover-page-${photo.id}'),
                        bytes: widget.album.photoBytes(photo.id),
                      ),
                    );
                  }
                  final taskIndex = index - photos.length;
                  return GestureDetector(
                    onTap: widget.onPhotoTap,
                    child: _PendingPage(
                      key: ValueKey('cover-page-pending-$taskIndex'),
                      bytes: _bytesFor(pending[taskIndex]),
                      label: widget.strings.coverAlbumUploadingLabel,
                    ),
                  );
                },
              ),
            ),
          ),
          // A single photo has nothing to page through, so no dots either.
          if (count > 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: widget.showArrows ? 78 : 10,
              child: IgnorePointer(
                child: _PageDots(
                  key: const ValueKey('cover-carousel-dots'),
                  count: count,
                  active: _index.clamp(0, count - 1),
                ),
              ),
            ),
          if (widget.showArrows && count > 1) ...[
            Positioned(
              left: 12,
              top: widget.height / 2 - 22,
              child: _CarouselArrow(
                key: const ValueKey('cover-carousel-prev'),
                icon: Icons.chevron_left_rounded,
                onTap: () => _step(-1),
              ),
            ),
            Positioned(
              right: 12,
              top: widget.height / 2 - 22,
              child: _CarouselArrow(
                key: const ValueKey('cover-carousel-next'),
                icon: Icons.chevron_right_rounded,
                onTap: () => _step(1),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CarouselArrow extends StatelessWidget {
  const _CarouselArrow({super.key, required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.28),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, color: Colors.white, size: 26),
        ),
      ),
    );
  }
}

class _PhotoPage extends StatelessWidget {
  const _PhotoPage({super.key, required this.bytes});

  final Uint8List? bytes;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final data = bytes;
    if (data == null) {
      return _Placeholder(
        icon: Icons.image_outlined,
        tint: isDark ? AppTheme.warmWhite60 : AppTheme.roseInk,
        background: isDark ? AppTheme.nightSurface : AppTheme.blushMist,
      );
    }
    return Image.memory(
      data,
      fit: BoxFit.cover,
      // One axis only: both dimensions would stretch a non-square photo.
      cacheWidth: decodePixels(context, MediaQuery.sizeOf(context).width),
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => _Placeholder(
        icon: Icons.broken_image_outlined,
        tint: isDark ? AppTheme.warmWhite60 : AppTheme.roseInk,
        background: isDark ? AppTheme.nightSurface : AppTheme.blushMist,
      ),
    );
  }
}

class _PendingPage extends StatelessWidget {
  const _PendingPage({super.key, required this.bytes, required this.label});

  final Future<Uint8List?> bytes;
  final String label;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return FutureBuilder<Uint8List?>(
      future: bytes,
      builder: (context, snapshot) {
        final data = snapshot.data;
        return Stack(
          fit: StackFit.expand,
          children: [
            if (data != null)
              Image.memory(
                data,
                fit: BoxFit.cover,
                cacheWidth: decodePixels(
                  context,
                  MediaQuery.sizeOf(context).width,
                ),
                gaplessPlayback: true,
              )
            else
              _Placeholder(
                icon: Icons.photo_outlined,
                tint: isDark ? AppTheme.warmWhite60 : AppTheme.roseInk,
                background: isDark ? AppTheme.nightSurface : AppTheme.blushMist,
              ),
            ColoredBox(color: Colors.black.withValues(alpha: 0.34)),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    label,
                    style: const TextStyle(fontSize: 11, color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({
    required this.icon,
    required this.tint,
    required this.background,
  });

  final IconData icon;
  final Color tint;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: background,
      child: Center(child: Icon(icon, size: 34, color: tint)),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({super.key, required this.count, required this.active});

  final int count;
  final int active;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            width: i == active ? 12 : 5,
            height: 5,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: i == active ? 0.9 : 0.38),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}
