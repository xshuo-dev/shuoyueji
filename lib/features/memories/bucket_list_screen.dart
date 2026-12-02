import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/models/memory_models.dart';
import '../../shared/widgets/page_visual_language.dart';
import 'bucket_photo_service.dart';
import 'memories_repository.dart';
import 'memory_change_stream.dart';
import 'memory_media.dart';

/// 一起完成的 100 件事: a shared, both-editable wish list with optimistic
/// locking. Completion date and author come from the server.
class BucketListScreen extends StatefulWidget {
  const BucketListScreen({
    super.key,
    this.repository,
    this.photoService,
    this.mediaResolver,
    this.changes,
  });

  final MemoriesRepository? repository;
  final BucketPhotoService? photoService;
  final MemoryMediaResolver? mediaResolver;
  final Stream<void>? changes;

  @override
  State<BucketListScreen> createState() => _BucketListScreenState();
}

class _BucketListScreenState extends State<BucketListScreen> {
  late final MemoriesRepository _repository;
  late final BucketPhotoService _photoService;
  late final MemoryMediaResolver _mediaResolver;
  String? _spaceId;
  StreamSubscription<void>? _changeSubscription;
  MemoryChangeDebouncer? _debouncer;
  List<BucketItem> _items = const [];
  BucketProgress _progress = const BucketProgress(total: 0, completed: 0);
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? SupabaseMemoriesRepository();
    _photoService = widget.photoService ?? GalleryBucketPhotoService();
    _mediaResolver =
        widget.mediaResolver ?? const SupabaseMemoryMediaResolver();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  void _startWatching(String spaceId) {
    if (_debouncer != null) return;
    _debouncer = MemoryChangeDebouncer(() async {
      if (mounted) await _load();
    });
    final stream =
        widget.changes ??
        watchMemoryTables(spaceId, const ['couple_bucket_items']);
    _changeSubscription = stream.listen((_) => _debouncer?.trigger());
  }

  Future<void> _load() async {
    final spaceId = AppScope.read(context).currentSpaceId;
    _spaceId = spaceId;
    if (spaceId == null) {
      setState(() => _loading = false);
      return;
    }
    _startWatching(spaceId);
    setState(() => _loading = true);
    try {
      final results = await Future.wait<Object>([
        _repository.fetchBucketItems(spaceId),
        _repository.fetchBucketProgress(spaceId),
      ]);
      if (!mounted) return;
      setState(() {
        _items = results[0] as List<BucketItem>;
        _progress = results[1] as BucketProgress;
        _loading = false;
      });
    } on MemoryException {
      if (!mounted) return;
      setState(() => _loading = false);
      _showSnack(AppStrings.of(context).memoryLoadFailed);
    }
  }

  Future<void> _addItem() async {
    final strings = AppStrings.of(context);
    final title = await showDialog<String>(
      context: context,
      builder: (_) => const _AddBucketItemDialog(),
    );
    if (title == null || _spaceId == null) return;
    setState(() => _busy = true);
    try {
      await _repository.createBucketItem(
        coupleSpaceId: _spaceId!,
        title: title,
      );
      await _load();
    } on MemoryException {
      if (!mounted) return;
      _showSnack(strings.memoryLoadFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(BucketItem item) async {
    final strings = AppStrings.of(context);
    setState(() => _busy = true);
    try {
      await _repository.updateBucketItem(
        itemId: item.id,
        expectedRevision: item.revision,
        completed: !item.isCompleted,
      );
      await _load();
    } on MemoryException catch (error) {
      if (!mounted) return;
      _showSnack(
        error.kind == MemoryFailureKind.bucketConflict
            ? strings.bucketConflictLabel
            : strings.memoryLoadFailed,
      );
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _attachPhoto(BucketItem item) async {
    final strings = AppStrings.of(context);
    final controller = AppScope.read(context);
    final spaceId = controller.currentSpaceId;
    final userId = controller.selfProfileId;
    if (_spaceId == null || spaceId == null || userId == null) return;
    setState(() => _busy = true);
    try {
      final path = await _photoService.pickAndUpload(
        coupleSpaceId: spaceId,
        userId: userId,
        itemId: item.id,
      );
      if (path == null) return;
      await _repository.updateBucketItem(
        itemId: item.id,
        expectedRevision: item.revision,
        photoPath: path,
      );
      if (!mounted) return;
      _showSnack(strings.bucketPhotoSavedLabel);
      await _load();
    } on MemoryException catch (error) {
      if (!mounted) return;
      _showSnack(
        error.kind == MemoryFailureKind.bucketConflict
            ? strings.bucketConflictLabel
            : strings.bucketPhotoFailedLabel,
      );
    } catch (_) {
      if (!mounted) return;
      _showSnack(strings.bucketPhotoFailedLabel);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removePhoto(BucketItem item) async {
    final strings = AppStrings.of(context);
    setState(() => _busy = true);
    try {
      await _repository.updateBucketItem(
        itemId: item.id,
        expectedRevision: item.revision,
        clearPhoto: true,
      );
      if (!mounted) return;
      await _load();
    } on MemoryException {
      if (!mounted) return;
      _showSnack(strings.bucketPhotoFailedLabel);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(BucketItem item) async {
    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(strings.bucketDeleteAction),
        content: Text(item.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(strings.memoryCancelAction),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(strings.bucketDeleteAction),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _repository.deleteBucketItem(item.id);
      if (!mounted) return;
      _showSnack(strings.memoryDeletedLabel);
      await _load();
    } on MemoryException {
      if (!mounted) return;
      _showSnack(strings.memoryLoadFailed);
    }
  }

  Future<void> _openDetail(BucketItem item) async {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: isDark ? AppTheme.nightSurface : AppTheme.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.title, style: theme.textTheme.titleMedium),
              if ((item.note ?? '').isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  item.note!,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
                ),
              ],
              if (item.isCompleted) ...[
                const SizedBox(height: 10),
                Text(
                  '${strings.bucketCompletedAtLabel} · '
                  '${item.completedAt!.year}.${item.completedAt!.month.toString().padLeft(2, '0')}.${item.completedAt!.day.toString().padLeft(2, '0')}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
                  ),
                ),
              ],
              if (item.photoPath != null) ...[
                const SizedBox(height: 14),
                MemoryImageStrip(
                  key: ValueKey('bucket-photo-${item.id}'),
                  bucket: MemoryMediaBucket.noteImages,
                  paths: [item.photoPath!],
                  resolver: _mediaResolver,
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: ValueKey('bucket-remove-photo-${item.id}'),
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _removePhoto(item);
                    },
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: Text(strings.bucketRemovePhotoLabel),
                  ),
                ),
              ] else
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: ValueKey('bucket-add-photo-${item.id}'),
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _attachPhoto(item);
                    },
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(strings.bucketAddPhotoLabel),
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonal(
                      key: ValueKey('bucket-detail-toggle-${item.id}'),
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _toggle(item);
                      },
                      child: Text(
                        item.isCompleted
                            ? strings.bucketUndo
                            : strings.bucketMarkDone,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton(
                    key: ValueKey('bucket-detail-delete-${item.id}'),
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _delete(item);
                    },
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  void dispose() {
    _changeSubscription?.cancel();
    _debouncer?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? AppTheme.deepNight : AppTheme.cream,
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('bucket-add-fab'),
        onPressed: _busy ? null : _addItem,
        backgroundColor: AppTheme.roseDeep,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text(strings.bucketAddAction),
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: isDark
              ? AppTheme.pageAtmosphereDark
              : AppTheme.pageAtmosphereLight,
        ),
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                color: AppTheme.roseDeep,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 96),
                  children: [
                    PageMasthead(
                      eyebrow: strings.memoriesSectionTitle,
                      title: strings.bucketListTitle,
                    ),
                    _ProgressHeader(progress: _progress, strings: strings),
                    const SizedBox(height: 14),
                    if (_items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 60),
                        child: Text(
                          strings.bucketEmpty,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark
                                ? AppTheme.warmWhite60
                                : AppTheme.brown,
                            height: 1.6,
                          ),
                        ),
                      )
                    else
                      for (final item in _items)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _BucketTile(
                            key: ValueKey('bucket-item-${item.id}'),
                            item: item,
                            isDark: isDark,
                            onToggle: _busy ? null : () => _toggle(item),
                            onTap: () => _openDetail(item),
                          ),
                        ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({required this.progress, required this.strings});

  final BucketProgress progress;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.nightSurface : AppTheme.paper,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.favorite_outline,
                size: 18,
                color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
              ),
              const SizedBox(width: 8),
              Text(
                strings.bucketProgressLabel(progress.completed, progress.total),
                style: theme.textTheme.titleSmall,
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress.ratio,
              minHeight: 8,
              backgroundColor: isDark
                  ? AppTheme.nightMuted
                  : AppTheme.blushMist.withValues(alpha: 0.7),
              valueColor: AlwaysStoppedAnimation<Color>(
                isDark ? AppTheme.champagne : AppTheme.roseDeep,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BucketTile extends StatelessWidget {
  const _BucketTile({
    super.key,
    required this.item,
    required this.isDark,
    required this.onToggle,
    required this.onTap,
  });

  final BucketItem item;
  final bool isDark;
  final VoidCallback? onToggle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: isDark ? AppTheme.nightSurface : AppTheme.paper,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              Checkbox(
                key: ValueKey('bucket-check-${item.id}'),
                value: item.isCompleted,
                onChanged: onToggle == null ? null : (_) => onToggle!(),
                activeColor: AppTheme.roseDeep,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        decoration: item.isCompleted
                            ? TextDecoration.lineThrough
                            : null,
                        color: item.isCompleted
                            ? (isDark ? AppTheme.warmWhite60 : AppTheme.brown)
                            : null,
                      ),
                    ),
                    if ((item.note ?? '').isNotEmpty)
                      Text(
                        item.note!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                        ),
                      ),
                  ],
                ),
              ),
              if (item.photoPath != null)
                Icon(
                  Icons.photo_outlined,
                  size: 18,
                  color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddBucketItemDialog extends StatefulWidget {
  const _AddBucketItemDialog();

  @override
  State<_AddBucketItemDialog> createState() => _AddBucketItemDialogState();
}

class _AddBucketItemDialogState extends State<_AddBucketItemDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(strings.bucketAddAction),
      content: TextField(
        key: const ValueKey('bucket-add-field'),
        controller: _controller,
        autofocus: true,
        maxLength: 120,
        decoration: InputDecoration(hintText: strings.bucketAddHint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(strings.memoryCancelAction),
        ),
        TextButton(
          onPressed: () {
            final value = _controller.text.trim();
            if (value.isNotEmpty) Navigator.of(context).pop(value);
          },
          child: Text(strings.memorySaveAction),
        ),
      ],
    );
  }
}
