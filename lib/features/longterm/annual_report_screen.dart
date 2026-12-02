import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/models/longterm_models.dart';
import '../memories/memories_repository.dart';
import 'longterm_repository.dart';

/// 年度恋爱报告: every number below comes straight from `get_annual_report`.
/// Months with no records are simply absent instead of being filled in.
class AnnualReportScreen extends StatefulWidget {
  const AnnualReportScreen({super.key, this.repository});

  final LongTermRepository? repository;

  @override
  State<AnnualReportScreen> createState() => _AnnualReportScreenState();
}

class _AnnualReportScreenState extends State<AnnualReportScreen> {
  late final LongTermRepository _repository;
  int _year = DateTime.now().year;
  AnnualReportData? _report;
  bool _loading = true;
  String? _error;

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
    setState(() => _loading = true);
    try {
      final report = await _repository.fetchAnnualReport(spaceId, year: _year);
      if (!mounted) return;
      setState(() {
        _report = report;
        _error = null;
        _loading = false;
      });
    } on MemoryException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AppStrings.of(context).memoryLoadFailed;
      });
    }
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
        title: Text(strings.annualReportTitle),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
              children: [
                _YearPicker(
                  year: _year,
                  onPrevious: () => _changeYear(-1),
                  onNext: _year >= DateTime.now().year
                      ? null
                      : () => _changeYear(1),
                  strings: strings,
                  isDark: isDark,
                ),
                const SizedBox(height: 16),
                if (_error != null)
                  _EmptyCard(message: _error!, isDark: isDark)
                else if (_report != null)
                  ..._buildBody(context, _report!, strings, isDark),
              ],
            ),
    );
  }

  List<Widget> _buildBody(
    BuildContext context,
    AnnualReportData report,
    AppStrings strings,
    bool isDark,
  ) {
    final theme = Theme.of(context);
    final headerStyle = theme.textTheme.titleSmall?.copyWith(
      letterSpacing: 0.4,
      color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
    );
    return [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.nightSurface : AppTheme.paper,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              strings.annualReportHeadline(report.year),
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              report.daysTogether != null
                  ? strings.annualReportDaysTogether(report.daysTogether!)
                  : strings.annualReportNoStartDate,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                height: 1.6,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Text(strings.annualReportNumbersTitle, style: headerStyle),
      const SizedBox(height: 10),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 2.1,
        children: [
          _StatCard(
            icon: Icons.edit_note_outlined,
            value: '${report.notesCount}',
            label: strings.annualReportNotesLabel,
            isDark: isDark,
          ),
          _StatCard(
            icon: Icons.photo_outlined,
            value: '${report.photosCount}',
            label: strings.annualReportPhotosLabel,
            isDark: isDark,
          ),
          _StatCard(
            icon: Icons.event_outlined,
            value: '${report.eventsCount}',
            label: strings.annualReportEventsLabel,
            isDark: isDark,
          ),
          _StatCard(
            icon: Icons.auto_awesome_outlined,
            value: '${report.completedWishesCount}',
            label: strings.annualReportWishesLabel,
            isDark: isDark,
          ),
        ],
      ),
      const SizedBox(height: 18),
      Text(strings.annualReportMonthsTitle, style: headerStyle),
      const SizedBox(height: 10),
      _MonthsChart(
        months: report.months,
        isDark: isDark,
        emptyLabel: strings.annualReportNoRecords,
      ),
      if (report.anniversaries.isNotEmpty) ...[
        const SizedBox(height: 18),
        Text(strings.annualReportAnniversariesTitle, style: headerStyle),
        const SizedBox(height: 10),
        for (final item in report.anniversaries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isDark ? AppTheme.nightSurface : AppTheme.paper,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.favorite_outline,
                    size: 16,
                    color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(item.title)),
                  Text(
                    '${item.date.year}.${item.date.month.toString().padLeft(2, '0')}.${item.date.day.toString().padLeft(2, '0')}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
      if (report.latestNote != null && report.latestNote!.isNotEmpty) ...[
        const SizedBox(height: 18),
        Text(strings.annualReportLatestNoteTitle, style: headerStyle),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? AppTheme.nightSurface : AppTheme.paper,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            report.latestNote!,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.7),
          ),
        ),
      ],
      if (report.recentCompletedWishes.isNotEmpty) ...[
        const SizedBox(height: 18),
        Text(strings.annualReportWishesDoneTitle, style: headerStyle),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final title in report.recentCompletedWishes)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppTheme.nightMuted
                      : AppTheme.blushMist.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(title, style: theme.textTheme.bodySmall),
              ),
          ],
        ),
      ],
    ];
  }

  void _changeYear(int delta) {
    setState(() => _year += delta);
    _load();
  }
}

class _YearPicker extends StatelessWidget {
  const _YearPicker({
    required this.year,
    required this.onPrevious,
    required this.onNext,
    required this.strings,
    required this.isDark,
  });

  final int year;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;
  final AppStrings strings;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        IconButton(
          key: const ValueKey('report-previous-year'),
          onPressed: onPrevious,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Center(
            child: Text(
              '$year',
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 20,
                letterSpacing: 2,
                color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
              ),
            ),
          ),
        ),
        IconButton(
          key: const ValueKey('report-next-year'),
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.value,
    required this.label,
    required this.isDark,
  });

  final IconData icon;
  final String value;
  final String label;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.nightSurface : AppTheme.paper,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
          ),
          const SizedBox(width: 10),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10.5,
                  color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MonthsChart extends StatelessWidget {
  const _MonthsChart({
    required this.months,
    required this.isDark,
    required this.emptyLabel,
  });

  final Map<int, int> months;
  final bool isDark;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (months.isEmpty) {
      return Text(
        emptyLabel,
        style: theme.textTheme.bodySmall?.copyWith(
          color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
        ),
      );
    }
    final maxValue = months.values.fold<int>(
      0,
      (max, value) => value > max ? value : max,
    );
    return Container(
      height: 96,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.nightSurface : AppTheme.paper,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var month = 1; month <= 12; month++)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    height: maxValue == 0
                        ? 0
                        : (months[month] ?? 0) / maxValue * 58,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: (months[month] ?? 0) > 0
                          ? (isDark ? AppTheme.champagne : AppTheme.roseDeep)
                          : (isDark ? AppTheme.nightMuted : AppTheme.blushMist),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$month',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 8.5,
                      color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.message, required this.isDark});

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
          color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
        ),
      ),
    );
  }
}
