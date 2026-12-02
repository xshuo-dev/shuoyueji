import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../shared/widgets/cached_storage_image.dart';

import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/cover_upload_queue.dart';
import 'cover_album.dart';
import 'cover_album_controller.dart';
import 'home_cover.dart';

/// The shared cover album's manager: add, reorder and remove the photos that
/// rotate on the home hero.
///
/// Every mutation goes through [CoverAlbumController], so the server stays the
/// source of truth and a partner's device converges through realtime.
class CoverAlbumSheet extends StatefulWidget {
  const CoverAlbumSheet({
    super.key,
    required this.album,
    required this.onPickPhotos,
  });

  final CoverAlbumController album;

  /// Returns the freshly cropped drafts, or an empty list when the user backed
  /// out of the picker.
  final Future<List<CoverPhotoDraft>> Function() onPickPhotos;

  @override
  State<CoverAlbumSheet> createState() => _CoverAlbumSheetState();
}

class _CoverAlbumSheetState extends State<CoverAlbumSheet> {
  bool _busy = false;
  HomeCoverErrorKind? _localError;

  CoverAlbumController get _album => widget.album;

  Future<void> _add() async {
    if (_album.remainingSlots <= 0) return;
    setState(() {
      _busy = true;
      _localError = null;
    });
    try {
      final drafts = await widget.onPickPhotos();
      if (drafts.isNotEmpty) await _album.addPhotos(drafts);
    } on HomeCoverException catch (error) {
      _localError = error.kind;
    } catch (_) {
      _localError = HomeCoverErrorKind.unsupportedType;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onReorder(int oldIndex, int newIndex) {
    final photos = _album.photos;
    // Pending uploads trail the synced photos in the same list; they have no
    // server row to reorder yet, so a drop past them is clamped back.
    if (oldIndex >= photos.length) return;
    final ids = [for (final photo in photos) photo.id];
    ids.insert(newIndex.clamp(0, ids.length - 1), ids.removeAt(oldIndex));
    _album.reorder(ids);
  }

  Future<void> _confirmRemove(CoverPhoto photo) async {
    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.coverAlbumDeleteTitle),
        content: Text(strings.coverAlbumDeleteConfirm),
        actions: [
          TextButton(
            key: const ValueKey('cover-album-delete-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.profileCancelLabel),
          ),
          FilledButton(
            key: const ValueKey('cover-album-delete-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.coverAlbumDeleteAction),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _album.deletePhoto(photo);
  }

  Future<void> _retryPending() async {
    setState(() => _busy = true);
    try {
      await _album.retryPendingUploads();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _album,
      builder: (context, _) {
        final strings = AppStrings.of(context);
        final photos = _album.photos;
        final pending = _album.pendingUploads;
        final full = _album.remainingSlots <= 0;
        final error = _localError ?? _album.lastError;

        return Column(
          key: const ValueKey('cover-album-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              strings: strings,
              count: photos.length + pending.length,
            ),
            if (error != null) _ErrorLine(strings: strings, kind: error),
            if (pending.isNotEmpty)
              _PendingBar(
                strings: strings,
                count: pending.length,
                busy: _busy,
                onRetry: _retryPending,
              ),
            Flexible(
              child: photos.isEmpty && pending.isEmpty
                  ? _Empty(strings: strings)
                  : ReorderableListView(
                      buildDefaultDragHandles: false,
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      onReorderItem: _onReorder,
                      children: [
                        for (var i = 0; i < photos.length; i++)
                          _PhotoRow(
                            key: ValueKey('cover-album-item-${photos[i].id}'),
                            photoId: photos[i].id,
                            index: i,
                            bytes: _album.photoBytes(photos[i].id),
                            busy: _busy,
                            onRemove: () => _confirmRemove(photos[i]),
                          ),
                        for (var i = 0; i < pending.length; i++)
                          _PendingRow(
                            key: ValueKey('cover-album-pending-$i'),
                            task: pending[i],
                            album: _album,
                          ),
                      ],
                    ),
            ),
            if (photos.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  strings.coverAlbumReorderHint,
                  style: AppTheme.labelOverline.copyWith(
                    fontSize: 10,
                    color: AppTheme.brown,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              child: FilledButton.icon(
                key: const ValueKey('cover-album-add'),
                onPressed: _busy || full ? null : _add,
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                label: Text(strings.coverAlbumAdd),
              ),
            ),
            if (full)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Text(
                  strings.coverErrorAlbumFull,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppTheme.brown,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.strings, required this.count});

  final AppStrings strings;
  final int count;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'COVER ALBUM',
                  style: AppTheme.labelOverline.copyWith(
                    fontSize: 9,
                    color: isDark ? AppTheme.goldSoft : AppTheme.roseInk,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  strings.coverAlbumManage,
                  style: AppTheme.displaySerif.copyWith(
                    fontSize: 20,
                    color: isDark ? AppTheme.warmWhite90 : AppTheme.ink,
                  ),
                ),
              ],
            ),
          ),
          Text(
            strings.coverAlbumCountLabel(count),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorLine extends StatelessWidget {
  const _ErrorLine({required this.strings, required this.kind});

  final AppStrings strings;
  final HomeCoverErrorKind kind;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 15, color: AppTheme.roseDeep),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              strings.coverErrorLabel(kind),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppTheme.roseDeep,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingBar extends StatelessWidget {
  const _PendingBar({
    required this.strings,
    required this.count,
    required this.busy,
    required this.onRetry,
  });

  final AppStrings strings;
  final int count;
  final bool busy;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.blushMist.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.hairline),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: Row(
            children: [
              const Icon(Icons.cloud_upload_outlined,
                  size: 16, color: AppTheme.roseInk),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.coverAlbumPendingLabel,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppTheme.ink,
                  ),
                ),
              ),
              TextButton(
                key: const ValueKey('cover-album-retry'),
                onPressed: busy ? null : onRetry,
                child: Text(strings.coverAlbumRetryAll),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
      child: Column(
        children: [
          const Icon(
            Icons.photo_library_outlined,
            size: 34,
            color: AppTheme.roseInk,
          ),
          const SizedBox(height: 10),
          Text(
            strings.coverAlbumEmptyHint,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppTheme.brown,
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoRow extends StatelessWidget {
  const _PhotoRow({
    super.key,
    required this.photoId,
    required this.index,
    required this.bytes,
    required this.busy,
    required this.onRemove,
  });

  final String photoId;
  final int index;
  final Uint8List? bytes;
  final bool busy;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: 72,
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.nightSurface : AppTheme.paper,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isDark ? AppTheme.nightBorder : AppTheme.hairline),
      ),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            enabled: !busy,
            child: Padding(
              key: ValueKey('cover-album-drag-$photoId'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 20),
              child: Icon(
                Icons.drag_handle,
                size: 18,
                color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
              ),
            ),
          ),
          _Thumb(bytes: bytes),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '${index + 1}',
              style: AppTheme.displaySerif.copyWith(
                fontSize: 16,
                color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
              ),
            ),
          ),
          IconButton(
            key: ValueKey('cover-album-remove-$photoId'),
            onPressed: busy ? null : onRemove,
            icon: const Icon(Icons.delete_outline, size: 20),
            color: AppTheme.roseDeep,
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}

class _PendingRow extends StatelessWidget {
  const _PendingRow({
    super.key,
    required this.task,
    required this.album,
  });

  final CoverUploadTask task;
  final CoverAlbumController album;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: 72,
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.nightSurface : AppTheme.blushMist,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.hairline),
      ),
      child: Row(
        children: [
          const SizedBox(width: 20),
          FutureBuilder<Uint8List?>(
            future: album.pendingBytes(task),
            builder: (context, snapshot) => _Thumb(bytes: snapshot.data),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.bytes});

  final Uint8List? bytes;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 56,
        height: 42,
        child: bytes == null
            ? ColoredBox(
                color: isDark ? AppTheme.nightBorder : AppTheme.hairline,
                child: const Icon(
                  Icons.image_outlined,
                  size: 18,
                  color: AppTheme.warmWhite60,
                ),
              )
            : Image.memory(
                bytes!,
                fit: BoxFit.cover,
                cacheWidth: decodePixels(context, 56),
                gaplessPlayback: true,
                errorBuilder: (context, error, stackTrace) => ColoredBox(
                  color: isDark ? AppTheme.nightBorder : AppTheme.hairline,
                ),
              ),
      ),
    );
  }
}
