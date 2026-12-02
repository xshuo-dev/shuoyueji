import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/models/longterm_models.dart';
import '../memories/memories_repository.dart';
import 'longterm_repository.dart';

/// 节日惊喜: upcoming anniversaries, birthdays and fixed couple days. The
/// screen only lists what the server can prove — no invented festivals.
class FestivalScreen extends StatefulWidget {
  const FestivalScreen({super.key, this.repository});

  final LongTermRepository? repository;

  @override
  State<FestivalScreen> createState() => _FestivalScreenState();
}

class _FestivalScreenState extends State<FestivalScreen> {
  late final LongTermRepository _repository;
  List<CoupleFestival> _festivals = const [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? SupabaseLongTermRepository();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final spaceId = AppScope.read(context).currentSpaceId;
    if (spaceId == null) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final festivals = await _repository.fetchUpcomingFestivals(spaceId);
      if (!mounted) return;
      setState(() {
        _festivals = festivals;
        _loading = false;
      });
    } on MemoryException {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  CoupleFestival? get _todayFestival {
    for (final festival in _festivals) {
      if (festival.daysUntil == 0) return festival;
    }
    return null;
  }

  Future<void> _showBlessing(CoupleFestival festival) async {
    final strings = AppStrings.of(context);
    await showDialog<void>(
      context: context,
      builder: (context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 420),
        builder: (context, value, child) => Transform.scale(
          scale: 0.94 + value * 0.06,
          child: Opacity(opacity: value, child: child),
        ),
        child: AlertDialog(
          key: const ValueKey('festival-blessing-dialog'),
          title: Text(strings.festivalTodayTitle(festival.title)),
          content: Text(
            strings.festivalBlessingMessage(festival.title),
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(height: 1.7),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(strings.memoryCancelAction),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? AppTheme.deepNight : AppTheme.cream,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(strings.festivalTitle),
            Text(
              strings.festivalSubtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
              ),
            ),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              color: AppTheme.roseDeep,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
                children: [
                  if (_failed)
                    _NoticeCard(
                      message: strings.memoryLoadFailed,
                      isDark: isDark,
                    )
                  else if (_todayFestival != null) ...[
                    _TodayBlessingCard(
                      key: const ValueKey('festival-today-card'),
                      festival: _todayFestival!,
                      strings: strings,
                      isDark: isDark,
                      onBless: () => _showBlessing(_todayFestival!),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_failed)
                    const SizedBox.shrink()
                  else if (_festivals.isEmpty)
                    _NoticeCard(message: strings.festivalEmpty, isDark: isDark)
                  else
                    for (final festival in _festivals)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _FestivalTile(
                          key: ValueKey(
                            'festival-${festival.title}-${festival.date.toIso8601String()}',
                          ),
                          festival: festival,
                          strings: strings,
                          isDark: isDark,
                        ),
                      ),
                  const SizedBox(height: 10),
                  Text(
                    strings.festivalScopeNote,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 10.5,
                      height: 1.6,
                      color: isDark ? AppTheme.warmWhite25 : AppTheme.brown,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _FestivalTile extends StatelessWidget {
  const _FestivalTile({
    super.key,
    required this.festival,
    required this.strings,
    required this.isDark,
  });

  final CoupleFestival festival;
  final AppStrings strings;
  final bool isDark;

  String get _sourceKey => switch (festival.source) {
    FestivalSource.anniversary => 'anniversary',
    FestivalSource.birthday => 'birthday',
    FestivalSource.festival => 'festival',
    FestivalSource.unknown => 'unknown',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = isDark ? AppTheme.goldSoft : AppTheme.roseDeep;
    final isToday = festival.daysUntil == 0;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.nightSurface : AppTheme.paper,
        borderRadius: BorderRadius.circular(20),
        border: isToday
            ? Border.all(color: accent.withValues(alpha: 0.65), width: 1.2)
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark
                  ? AppTheme.nightMuted
                  : AppTheme.blushMist.withValues(alpha: 0.7),
            ),
            child: Icon(
              festival.source == FestivalSource.birthday
                  ? Icons.cake_outlined
                  : (festival.source == FestivalSource.anniversary
                        ? Icons.favorite_outline
                        : Icons.celebration_outlined),
              size: 20,
              color: accent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  festival.title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${festival.date.year}.${festival.date.month.toString().padLeft(2, '0')}.${festival.date.day.toString().padLeft(2, '0')}'
                  ' · ${strings.festivalSourceLabel(_sourceKey)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                  ),
                ),
              ],
            ),
          ),
          Text(
            isToday
                ? strings.festivalToday
                : strings.festivalDaysUntil(festival.daysUntil),
            style: theme.textTheme.bodySmall?.copyWith(
              color: isToday
                  ? accent
                  : (isDark ? AppTheme.warmWhite60 : AppTheme.brown),
              fontWeight: isToday ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.message, required this.isDark});

  final String message;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.nightSurface : AppTheme.paper,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        message,
        style: theme.textTheme.bodySmall?.copyWith(
          height: 1.6,
          color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
        ),
      ),
    );
  }
}

class _TodayBlessingCard extends StatelessWidget {
  const _TodayBlessingCard({
    super.key,
    required this.festival,
    required this.strings,
    required this.isDark,
    required this.onBless,
  });

  final CoupleFestival festival;
  final AppStrings strings;
  final bool isDark;
  final VoidCallback onBless;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = isDark ? AppTheme.goldSoft : AppTheme.roseDeep;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 560),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Transform.translate(
        offset: Offset(0, 8 * (1 - value)),
        child: Opacity(opacity: value, child: child),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.nightSurface : AppTheme.paper,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: accent.withValues(alpha: 0.55)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, size: 18, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    strings.festivalTodayTitle(festival.title),
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              strings.festivalBlessingMessage(festival.title),
              style: theme.textTheme.bodySmall?.copyWith(
                height: 1.7,
                color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonal(
                key: const ValueKey('festival-bless-button'),
                onPressed: onBless,
                style: FilledButton.styleFrom(
                  backgroundColor: isDark
                      ? AppTheme.nightMuted
                      : AppTheme.blushMist.withValues(alpha: 0.7),
                  foregroundColor: accent,
                ),
                child: Text(strings.festivalBlessingAction),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
