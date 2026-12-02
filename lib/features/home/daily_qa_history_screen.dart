import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/models/light_interactions.dart';
import '../../shared/widgets/page_states.dart';
import 'daily_qa_detail_screen.dart';
import 'light_interactions_repository.dart';

/// 往期问答：服务端游标分页 + 按日期浏览。
///
/// 分页游标完全由服务端 (`list_daily_qa_history_page`) 决定，客户端只负责
/// 追加与去重，所以既不会漏掉某一天，也不会重复显示。日期浏览用
/// `list_daily_qa_month`，一次只取一个月，避免一次性拉全量历史。
class DailyQaHistoryScreen extends StatefulWidget {
  const DailyQaHistoryScreen({
    super.key,
    required this.spaceId,
    required this.selfProfileId,
    required this.selfName,
    required this.partnerName,
    this.highlightCommentId,
    this.repository,
    this.initialPendingOnly = false,
  });

  final String spaceId;
  final String selfProfileId;
  final String selfName;
  final String partnerName;
  final String? highlightCommentId;
  final LightInteractionsRepository? repository;

  /// 从首页“待补答”入口进入时，首屏直接筛选待补答。
  final bool initialPendingOnly;

  /// 回到前台后的最小刷新间隔；只有测试会覆盖这个值。
  @visibleForTesting
  static Duration resumeFreshnessWindow = const Duration(seconds: 60);

  @override
  State<DailyQaHistoryScreen> createState() => _DailyQaHistoryScreenState();
}

class _DailyQaHistoryScreenState extends State<DailyQaHistoryScreen>
    with WidgetsBindingObserver {
  static const int _pageSize = 20;

  late final LightInteractionsRepository _repository =
      widget.repository ?? SupabaseLightInteractionsRepository();

  final List<DailyQuestion> _items = <DailyQuestion>[];
  final ScrollController _scroll = ScrollController();
  bool _loading = false;
  bool _hasMore = true;
  DateTime? _cursor;
  String? _error;
  bool _pendingOnly = false;
  int _pendingCount = 0;
  bool _spaceReady = true;

  /// 用户手动翻到的月份；null 表示「跟随服务端今天」。
  DateTime? _monthOverride;
  DailyQaMonth? _monthData;
  DateTime? _loadedMonth;
  bool _monthLoading = false;
  DateTime? _serverToday;
  DateTime? _lastLoadedAt;

  /// 展示月份一律优先服务端可信日期（`server_today`），因此不同设备时区
  /// 看到的月份一致；服务端日期尚未返回时才退回设备时钟。
  DateTime get _month {
    final base = _monthOverride ?? _serverToday ?? DateTime.now();
    return DateTime(base.year, base.month, 1);
  }

  /// 服务端“当前月”，用于禁用向未来的翻页。
  DateTime get _serverMonth {
    final base = _serverToday ?? DateTime.now();
    return DateTime(base.year, base.month, 1);
  }

  @override
  void initState() {
    super.initState();
    _pendingOnly = widget.initialPendingOnly;
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
    unawaited(_loadFirstPage());
    unawaited(_loadMonth());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_onResume());
    }
  }

  /// 从后台回到前台：跨日后服务端日期可能前进，需要把首屏与月历对齐。
  /// 60 秒内的重复恢复不重复发请求。
  Future<void> _onResume() async {
    final last = _lastLoadedAt;
    if (last != null &&
        DateTime.now().difference(last) <
            DailyQaHistoryScreen.resumeFreshnessWindow) {
      return;
    }
    await _loadFirstPage();
    _maybeReloadMonth();
  }

  void _adoptServerToday(DateTime? serverToday) {
    if (serverToday == null) return;
    _serverToday = serverToday;
    final override = _monthOverride;
    if (override != null && override.isAfter(_serverMonth)) {
      _monthOverride = null;
    }
  }

  /// 服务端日期到达（或跨日）后，如果当前展示的月份与已加载数据不一致，
  /// 就补拉一次该月数据；`_monthLoading` 期间直接跳过，避免请求风暴。
  void _maybeReloadMonth() {
    if (_monthLoading) return;
    if (_loadedMonth == _month) return;
    unawaited(_loadMonth());
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - 240) {
      unawaited(_loadMore());
    }
  }

  Future<void> _loadFirstPage() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _repository.fetchHistoryPage(
        widget.spaceId,
        limit: _pageSize,
        pendingOnly: _pendingOnly,
      );
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _hasMore = page.hasMore;
        _cursor = page.nextCursor;
        _pendingCount = page.pendingCount;
        _spaceReady = page.spaceReady;
        _adoptServerToday(page.serverToday);
        _loading = false;
        _lastLoadedAt = DateTime.now();
      });
      _maybeReloadMonth();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AppStrings.of(context).questionLoadFailed;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() => _loading = true);
    try {
      final page = await _repository.fetchHistoryPage(
        widget.spaceId,
        beforeDate: _cursor,
        limit: _pageSize,
        pendingOnly: _pendingOnly,
      );
      if (!mounted) return;
      setState(() {
        final seen = _items.map((item) => item.dateKey).toSet();
        _items.addAll(page.items.where((item) => seen.add(item.dateKey)));
        _hasMore = page.hasMore;
        _cursor = page.nextCursor;
        _pendingCount = page.pendingCount;
        _spaceReady = page.spaceReady;
        _adoptServerToday(page.serverToday);
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AppStrings.of(context).questionLoadFailed;
      });
    }
  }

  Future<void> _loadMonth() async {
    final target = _month;
    setState(() {
      _monthLoading = true;
      _monthData = null;
    });
    try {
      final month = await _repository.fetchMonth(
        widget.spaceId,
        monthStart: target,
      );
      if (!mounted) return;
      setState(() {
        _monthData = month;
        _loadedMonth = target;
        _pendingCount = month.pendingCount;
        _spaceReady = month.spaceReady;
        _adoptServerToday(month.serverToday);
        _monthLoading = false;
      });
      _maybeReloadMonth();
    } catch (_) {
      if (!mounted) return;
      setState(() => _monthLoading = false);
    }
  }

  void _shiftMonth(int delta) {
    final candidate = DateTime(_month.year, _month.month + delta, 1);
    if (candidate.isAfter(_serverMonth)) return;
    setState(() => _monthOverride = candidate);
    unawaited(_loadMonth());
  }

  void _backToToday() {
    if (_monthOverride == null && _loadedMonth == _serverMonth) return;
    setState(() => _monthOverride = null);
    unawaited(_loadMonth());
  }

  void _togglePendingOnly() {
    setState(() {
      _pendingOnly = !_pendingOnly;
      _cursor = null;
      _hasMore = true;
    });
    unawaited(_loadFirstPage());
  }

  Future<void> _openDay(DateTime date) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DailyQaDetailScreen(
          spaceId: widget.spaceId,
          questionDate: date,
          selfProfileId: widget.selfProfileId,
          selfName: widget.selfName,
          partnerName: widget.partnerName,
          highlightCommentId: widget.highlightCommentId,
          repository: widget.repository,
        ),
      ),
    );
    if (!mounted) return;
    unawaited(_loadFirstPage());
    unawaited(_loadMonth());
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? AppTheme.midnight : AppTheme.cream,
      appBar: AppBar(
        title: Text(strings.historyAction),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: isDark
              ? AppTheme.pageAtmosphereDark
              : AppTheme.pageAtmosphereLight,
        ),
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () async {
              await _loadFirstPage();
              await _loadMonth();
            },
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                _buildMonthCard(strings, theme, isDark),
                const SizedBox(height: 12),
                if (!_spaceReady)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      strings.spaceNotReady,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${strings.pendingLateAnswers} · $_pendingCount',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: _pendingCount > 0
                              ? (isDark
                                    ? AppTheme.champagne
                                    : AppTheme.roseDeep)
                              : (isDark
                                    ? AppTheme.warmWhite60
                                    : AppTheme.brown),
                        ),
                      ),
                    ),
                    FilterChip(
                      key: const ValueKey('daily-qa-pending-filter'),
                      selected: _pendingOnly,
                      onSelected: (_) => _togglePendingOnly(),
                      label: Text(strings.pendingLateAnswersFilter),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                if (_error != null)
                  ErrorState(
                    title: strings.questionLoadFailed,
                    message: _error,
                    retryLabel: strings.authRetryLabel,
                    onRetry: () => unawaited(_loadFirstPage()),
                  )
                else if (_items.isEmpty && !_loading)
                  EmptyState(
                    title: _pendingOnly
                        ? strings.pendingLateAnswers
                        : strings.historyEmpty,
                    icon: Icons.auto_awesome_outlined,
                  )
                else
                  ..._items.map(
                    (item) => _buildHistoryRow(item, strings, theme, isDark),
                  ),
                const SizedBox(height: 12),
                if (_loading)
                  const LoadingState(compact: true)
                else if (_hasMore)
                  Center(
                    child: TextButton(
                      onPressed: () => unawaited(_loadMore()),
                      child: Text(strings.historyLoadMore),
                    ),
                  )
                else if (_items.isNotEmpty)
                  Center(
                    child: Text(
                      strings.historyAllLoaded,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMonthCard(AppStrings strings, ThemeData theme, bool isDark) {
    final data = _monthData;
    final activeDays = <String, DailyQaMonthDay>{
      for (final day in data?.days ?? const <DailyQaMonthDay>[])
        lightInteractionDateKey(day.date): day,
    };
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final leadingBlanks = DateTime(_month.year, _month.month, 1).weekday - 1;
    final now = _serverToday ?? DateTime.now();
    final isCurrentMonth = _month.year == now.year && _month.month == now.month;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.nightSurface : AppTheme.paper,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? AppTheme.nightBorder
              : AppTheme.brown.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: strings.historyBrowseByDate,
                onPressed: () => _shiftMonth(-1),
                icon: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    '${_month.year}.${_month.month.toString().padLeft(2, '0')}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ),
              IconButton(
                onPressed: isCurrentMonth ? null : () => _shiftMonth(1),
                icon: const Icon(Icons.chevron_right_rounded, size: 20),
              ),
            ],
          ),
          if (!isCurrentMonth)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _backToToday,
                child: Text(strings.historyBackToToday),
              ),
            ),
          if (_monthLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (activeDays.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                strings.historyMonthEmpty,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                ),
              ),
            )
          else
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1,
              children: [
                for (var i = 0; i < leadingBlanks; i++) const SizedBox(),
                for (var day = 1; day <= daysInMonth; day++)
                  _buildDayCell(
                    DateTime(_month.year, _month.month, day),
                    activeDays[lightInteractionDateKey(
                      DateTime(_month.year, _month.month, day),
                    )],
                    strings,
                    theme,
                    isDark,
                  ),
              ],
            ),
          const SizedBox(height: 10),
          _buildLegend(strings, theme, isDark),
        ],
      ),
    );
  }

  Widget _buildDayCell(
    DateTime date,
    DailyQaMonthDay? day,
    AppStrings strings,
    ThemeData theme,
    bool isDark,
  ) {
    final hasQuestion = day != null;
    final hasActivity = day != null && day.hasActivity;
    final unlocked = day?.unlocked ?? false;
    final answered = day?.myAnswered ?? false;
    final canAnswer = day?.canAnswer == true;
    final filled = unlocked
        ? AppTheme.roseDeep
        : canAnswer
        ? (isDark
              ? AppTheme.champagne.withValues(alpha: 0.28)
              : AppTheme.blush.withValues(alpha: 0.7))
        : answered
        ? (isDark ? AppTheme.champagne : AppTheme.blush)
        : Colors.transparent;
    final borderColor = unlocked || answered || canAnswer
        ? AppTheme.roseDeep
        : isDark
        ? AppTheme.nightBorder
        : AppTheme.brown.withValues(alpha: 0.10);
    final label = '${date.day}';
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: hasQuestion ? () => _openDay(date) : null,
          child: Tooltip(
            message: unlocked
                ? strings.historyUnlockedMark
                : canAnswer
                ? strings.lateAnswerAvailable
                : answered
                ? strings.historyAnsweredMark
                : label,
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: filled == Colors.transparent
                    ? (hasActivity
                          ? AppTheme.blush.withValues(alpha: 0.28)
                          : Colors.transparent)
                    : filled,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor, width: 0.8),
              ),
              child: Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  fontWeight: hasActivity ? FontWeight.w600 : FontWeight.w400,
                  color: unlocked
                      ? Colors.white
                      : hasActivity
                      ? (isDark ? AppTheme.warmWhite90 : AppTheme.roseInk)
                      : (isDark ? AppTheme.warmWhite60 : AppTheme.brown),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLegend(AppStrings strings, ThemeData theme, bool isDark) {
    final labelStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: 11,
      color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
    );
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: const BoxDecoration(
            color: AppTheme.roseDeep,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(strings.historyUnlockedMark, style: labelStyle),
        const SizedBox(width: 14),
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: AppTheme.blush.withValues(alpha: 0.45),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(strings.historyAnsweredMark, style: labelStyle),
      ],
    );
  }

  Widget _buildHistoryRow(
    DailyQuestion item,
    AppStrings strings,
    ThemeData theme,
    bool isDark,
  ) {
    final date = item.questionDate;
    final dateLabel =
        '${date.year}.${date.month.toString().padLeft(2, '0')}.'
        '${date.day.toString().padLeft(2, '0')}';
    final muted = isDark ? AppTheme.warmWhite60 : AppTheme.brown;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _openDay(date),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$dateLabel · ${item.prompt}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.5,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 16, color: muted),
              ],
            ),
            const SizedBox(height: 4),
            if (item.unlocked) ...[
              Text(
                '${strings.myAnswerPrefix}：${item.myAnswer ?? '—'}',
                style: theme.textTheme.bodySmall,
              ),
              Text(
                '${strings.partnerAnswerPrefix}：${item.partnerAnswer ?? '—'}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
                ),
              ),
            ] else
              Text(
                item.myAnswer == null
                    ? (item.partnerAnswered
                          ? strings.lateAnswerNeeded
                          : (item.canAnswer == true
                                ? strings.lateAnswerAvailable
                                : strings.waitingPartnerAnswer))
                    : (item.canEdit == true
                          ? strings.answeredCanEdit
                          : strings.answerSubmittedWaiting),
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            if (item.commentCount > 0) ...[
              const SizedBox(height: 2),
              Row(
                children: [
                  Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 12,
                    color: muted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${item.commentCount}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: muted,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
