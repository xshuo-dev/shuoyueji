import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/models/memory_models.dart';
import 'memories_repository.dart';
import 'memory_change_stream.dart';
import '../search/memory_search_screen.dart';
import 'memory_media.dart';
import 'on_this_day.dart';

/// 我们的时光轴: real records (notes, dated events, anniversaries, album photos
/// and finished wishes) aggregated by the server, filtered by year/month.
class MemoryTimelineScreen extends StatefulWidget {
  const MemoryTimelineScreen({
    super.key,
    this.repository,
    this.mediaResolver,
    this.changes,
  });

  final MemoriesRepository? repository;
  final MemoryMediaResolver? mediaResolver;
  final Stream<void>? changes;

  @override
  State<MemoryTimelineScreen> createState() => _MemoryTimelineScreenState();
}

class _MemoryTimelineScreenState extends State<MemoryTimelineScreen> {
  late final MemoriesRepository _repository;
  late final MemoryMediaResolver _mediaResolver;
  StreamSubscription<void>? _changeSubscription;
  MemoryChangeDebouncer? _debouncer;
  List<TimelineEntry> _entries = const [];
  bool _loading = true;
  int? _year;
  int? _month;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? SupabaseMemoriesRepository();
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
        watchMemoryTables(spaceId, const [
          'notes',
          'calendar_events',
          'couple_cover_photos',
          'couple_bucket_items',
          'anniversaries',
        ]);
    _changeSubscription = stream.listen((_) => _debouncer?.trigger());
  }

  Future<void> _load() async {
    final spaceId = AppScope.read(context).currentSpaceId;
    if (spaceId == null) {
      setState(() => _loading = false);
      return;
    }
    _startWatching(spaceId);
    setState(() => _loading = true);
    try {
      final entries = await _repository.fetchTimeline(
        spaceId,
        year: _year,
        month: _month,
      );
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _loading = false;
      });
    } on MemoryException {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.of(context).memoryLoadFailed),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _selectYear(int? year) {
    setState(() => _year = year);
    _load();
  }

  void _selectMonth(int? month) {
    setState(() => _month = month);
    _load();
  }

  Future<void> _openEntry(TimelineEntry entry) async {
    final strings = AppStrings.of(context);
    final related = entry.kind == TimelineKind.anniversary
        ? entriesAroundDate(
            _entries,
            anchor: entry.occurredOn,
            excludeId: entry.id,
          )
        : const <TimelineEntry>[];
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? AppTheme.nightSurface : AppTheme.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.timelineKindLabel(_kindKey(entry.kind)),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  entry.title ??
                      strings.timelineKindLabel(_kindKey(entry.kind)),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  '${entry.occurredOn.year}.${entry.occurredOn.month.toString().padLeft(2, '0')}.${entry.occurredOn.day.toString().padLeft(2, '0')}',
                  style: theme.textTheme.bodySmall,
                ),
                if ((entry.detail ?? '').isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    entry.detail!,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.7),
                  ),
                ],
                if (entry.imagePaths.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  MemoryImageStrip(
                    key: ValueKey('timeline-images-${entry.id}'),
                    bucket: entry.kind == TimelineKind.photo
                        ? MemoryMediaBucket.coverPhotos
                        : MemoryMediaBucket.noteImages,
                    paths: entry.imagePaths,
                    resolver: _mediaResolver,
                  ),
                ],
                if (entry.kind == TimelineKind.anniversary &&
                    related.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    key: const ValueKey('anniversary-review-action'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      _openAnniversaryReview(entry, related);
                    },
                    icon: const Icon(Icons.auto_stories_outlined, size: 18),
                    label: Text(
                      strings.isChinese
                          ? '回顾这段纪念日'
                          : 'Revisit this anniversary',
                    ),
                  ),
                ],
                if (entry.imageCount > 0) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        Icons.photo_library_outlined,
                        size: 16,
                        color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${entry.imageCount} · ${strings.timelineKindLabel('photo')}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openAnniversaryReview(
    TimelineEntry anniversary,
    List<TimelineEntry> related,
  ) async {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? AppTheme.nightSurface : AppTheme.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.isChinese ? '纪念日回顾' : 'Anniversary review',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                strings.isChinese ? '这一天前后的回忆' : 'Memories around this date',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: related.length,
                  itemBuilder: (context, index) {
                    final item = related[index];
                    return ListTile(
                      key: ValueKey('anniversary-review-${item.id}'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        item.title ??
                            item.detail ??
                            strings.timelineKindLabel(_kindKey(item.kind)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${item.occurredOn.year}.${item.occurredOn.month.toString().padLeft(2, '0')}.${item.occurredOn.day.toString().padLeft(2, '0')}',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        _openEntry(item);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openMemorySearch() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const MemorySearchScreen()));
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
    final currentYear = DateTime.now().year;
    final years = <int?>[null, currentYear, currentYear - 1, currentYear - 2];

    // Only the unfiltered list can honestly answer "on this day"; a year/month
    // filter would otherwise hide older entries for the same date.
    final onThisDay = (_year == null && _month == null)
        ? groupOnThisDay(_entries, today: DateTime.now())
        : const <OnThisDayGroup>[];
    return Scaffold(
      backgroundColor: isDark ? AppTheme.deepNight : AppTheme.cream,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(strings.timelineTitle),
        actions: [
          IconButton(
            key: const ValueKey('timeline-search-action'),
            tooltip: strings.memorySearchEntry,
            icon: const Icon(Icons.search_rounded),
            onPressed: _openMemorySearch,
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              children: [
                for (final year in years)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _FilterChip(
                      key: ValueKey('timeline-year-${year ?? 'all'}'),
                      label: year == null ? strings.timelineAllYears : '$year',
                      selected: _year == year,
                      isDark: isDark,
                      onTap: () => _selectYear(year),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              children: [
                for (final month in <int?>[
                  null,
                  ...List<int>.generate(12, (i) => i + 1),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _FilterChip(
                      key: ValueKey('timeline-month-${month ?? 'all'}'),
                      label: month == null
                          ? strings.timelineAllMonths
                          : '$month',
                      selected: _month == month,
                      isDark: isDark,
                      onTap: () => _selectMonth(month),
                    ),
                  ),
              ],
            ),
          ),
          OnThisDayCard(
            groups: onThisDay,
            isDark: isDark,
            onOpen: _openEntry,
            titleFor: (group) => group.yearsAgo == 1
                ? (strings.isChinese ? '去年的今天' : 'One year ago today')
                : (strings.isChinese
                      ? '${group.yearsAgo} 年前的今天'
                      : '${group.yearsAgo} years ago today'),
          ),

          const SizedBox(height: 6),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    color: AppTheme.roseDeep,
                    child: _entries.isEmpty
                        ? ListView(
                            padding: const EdgeInsets.all(32),
                            children: [
                              const SizedBox(height: 60),
                              Icon(
                                Icons.timeline_rounded,
                                size: 40,
                                color: isDark
                                    ? AppTheme.warmWhite25
                                    : AppTheme.blush,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                strings.timelineEmpty,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: isDark
                                      ? AppTheme.warmWhite60
                                      : AppTheme.brown,
                                  height: 1.6,
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(18, 6, 18, 80),
                            itemCount: _entries.length,
                            itemBuilder: (context, index) {
                              final entry = _entries[index];
                              final previous = index == 0
                                  ? null
                                  : _entries[index - 1];
                              final showHeader =
                                  previous == null ||
                                  previous.occurredOn.year !=
                                      entry.occurredOn.year ||
                                  previous.occurredOn.month !=
                                      entry.occurredOn.month;
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (showHeader)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        top: 14,
                                        bottom: 8,
                                      ),
                                      child: Text(
                                        '${entry.occurredOn.year} 年 ${entry.occurredOn.month} 月',
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              letterSpacing: 0.4,
                                              color: isDark
                                                  ? AppTheme.champagne
                                                  : AppTheme.roseDeep,
                                            ),
                                      ),
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: _TimelineTile(
                                      key: ValueKey('timeline-${entry.id}'),
                                      entry: entry,
                                      strings: strings,
                                      isDark: isDark,
                                      onTap: () => _openEntry(entry),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  static String _kindKey(TimelineKind kind) {
    return switch (kind) {
      TimelineKind.note => 'note',
      TimelineKind.event => 'event',
      TimelineKind.anniversary => 'anniversary',
      TimelineKind.photo => 'photo',
      TimelineKind.wishCompleted => 'wish_completed',
      TimelineKind.unknown => 'unknown',
    };
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppTheme.radiusFull),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? AppTheme.champagne : AppTheme.roseDeep)
              : (isDark ? AppTheme.nightSurface : AppTheme.paper),
          borderRadius: BorderRadius.circular(AppTheme.radiusFull),
        ),
        child: Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: selected
                ? (isDark ? AppTheme.deepNight : Colors.white)
                : (isDark ? AppTheme.warmWhite60 : AppTheme.brown),
          ),
        ),
      ),
    );
  }
}

class _TimelineTile extends StatelessWidget {
  const _TimelineTile({
    super.key,
    required this.entry,
    required this.strings,
    required this.isDark,
    required this.onTap,
  });

  final TimelineEntry entry;
  final AppStrings strings;
  final bool isDark;
  final VoidCallback onTap;

  IconData get _icon => switch (entry.kind) {
    TimelineKind.note => Icons.edit_note_outlined,
    TimelineKind.event => Icons.event_outlined,
    TimelineKind.anniversary => Icons.favorite_outline,
    TimelineKind.photo => Icons.photo_outlined,
    TimelineKind.wishCompleted => Icons.auto_awesome_outlined,
    TimelineKind.unknown => Icons.circle_outlined,
  };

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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                _icon,
                size: 18,
                color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title ??
                          (entry.kind == TimelineKind.photo
                              ? strings.timelineCoverPhotoLabel
                              : strings.timelineKindLabel(
                                  entry.kind == TimelineKind.wishCompleted
                                      ? 'wish_completed'
                                      : entry.kind.name,
                                )),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${entry.occurredOn.day.toString().padLeft(2, '0')} · '
                      '${strings.timelineKindLabel(entry.kind == TimelineKind.wishCompleted ? 'wish_completed' : entry.kind.name)}'
                      '${entry.imageCount > 0 ? ' · ${entry.imageCount} 张照片' : ''}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: isDark ? AppTheme.warmWhite25 : AppTheme.blush,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
