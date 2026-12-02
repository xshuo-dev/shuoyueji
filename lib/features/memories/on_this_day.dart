import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import '../../data/models/memory_models.dart';

/// Entries that happened on today's month/day in an earlier year.
class OnThisDayGroup {
  const OnThisDayGroup({required this.yearsAgo, required this.entries});

  final int yearsAgo;
  final List<TimelineEntry> entries;

  bool get isEmpty => entries.isEmpty;
}

/// Groups timeline entries that share today's month/day in earlier years.
///
/// The comparison uses the same Asia/Shanghai calendar day the server uses, so
/// a note written at 00:30 Beijing time does not slide into the previous day.
/// February 29th is skipped in non-leap years instead of being folded into the
/// 28th, which keeps "去年的今天" honest.
List<OnThisDayGroup> groupOnThisDay(
  List<TimelineEntry> entries, {
  required DateTime today,
  int maxYears = 5,
}) {
  if (entries.isEmpty) return const [];
  final day = DateTime(today.year, today.month, today.day);
  final groups = <OnThisDayGroup>[];
  for (var back = 1; back <= maxYears; back++) {
    final year = day.year - back;
    final lastDayOfMonth = DateTime(year, day.month + 1, 0).day;
    if (day.day > lastDayOfMonth) continue; // Feb 29 in a non-leap year.
    final matches = entries
        .where(
          (entry) =>
              entry.occurredOn.year == year &&
              entry.occurredOn.month == day.month &&
              entry.occurredOn.day == day.day,
        )
        .toList()
      ..sort((a, b) => b.occurredOn.compareTo(a.occurredOn));
    if (matches.isEmpty) continue;
    groups.add(OnThisDayGroup(yearsAgo: back, entries: matches));
  }
  return groups;
}

/// Compact "on this day" card shown above the memory timeline.
class OnThisDayCard extends StatelessWidget {
  const OnThisDayCard({
    super.key,
    required this.groups,
    required this.onOpen,
    required this.titleFor,
    this.isDark = false,
  });

  final List<OnThisDayGroup> groups;
  final ValueChanged<TimelineEntry> onOpen;
  final String Function(OnThisDayGroup group) titleFor;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Container(
      key: const ValueKey('memory-on-this-day'),
      margin: const EdgeInsets.fromLTRB(18, 4, 18, 8),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : AppTheme.blushMist.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : AppTheme.blush.withValues(alpha: 0.4),
          width: 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.history_rounded,
                size: 16,
                color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
              ),
              const SizedBox(width: 6),
              Text(
                titleFor(groups.first),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final group in groups)
            for (final entry in group.entries.take(2))
              InkWell(
                key: ValueKey('on-this-day-${group.yearsAgo}-${entry.id}'),
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                onTap: () => onOpen(entry),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Text(
                        '${entry.occurredOn.year}.${entry.occurredOn.month}.${entry.occurredOn.day}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          entry.title ?? entry.detail ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                      if (entry.imageCount > 0)
                        Icon(
                          Icons.photo_outlined,
                          size: 14,
                          color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                        ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

/// Entries whose month/day fall within [windowDays] of [anchor], across years.
///
/// Used by the anniversary review entry: a 3月14日 anniversary surfaces the
/// notes and photos written around that date in every year the couple has been
/// together. The anchor entry itself is excluded.
List<TimelineEntry> entriesAroundDate(
  List<TimelineEntry> entries, {
  required DateTime anchor,
  required String excludeId,
  int windowDays = 7,
}) {
  if (entries.isEmpty) return const [];
  final probe = DateTime(2000, anchor.month, anchor.day);
  final matches = <TimelineEntry>[];
  for (final entry in entries) {
    if (entry.id == excludeId) continue;
    final candidate = DateTime(2000, entry.occurredOn.month, entry.occurredOn.day);
    final raw = candidate.difference(probe).inDays.abs();
    final wrapped = raw > 180 ? 365 - raw : raw;
    if (wrapped <= windowDays) matches.add(entry);
  }
  matches.sort((a, b) => b.occurredOn.compareTo(a.occurredOn));
  return matches;
}
