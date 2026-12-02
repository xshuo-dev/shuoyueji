import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/models/note_record.dart';
import '../../data/models/plan_record.dart';
import '../../shared/widgets/page_states.dart';
import '../timeline/plans_notes_repository.dart';
import 'memory_search.dart';

/// Device-local search over the couple's own notes and plans.
///
/// Nothing is uploaded and nothing outside the active couple space can be
/// reached: the page loads through the same RLS-scoped repository the
/// timeline uses.
class MemorySearchScreen extends StatefulWidget {
  const MemorySearchScreen({super.key, this.repository, this.now});

  final PlansNotesRepository? repository;
  final DateTime? now;

  @override
  State<MemorySearchScreen> createState() => _MemorySearchScreenState();
}

class _MemorySearchScreenState extends State<MemorySearchScreen> {
  static const int _pageSize = 100;

  late final PlansNotesRepository _repository =
      widget.repository ?? CachingPlansNotesRepository();
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  List<NoteRecord> _notes = const [];
  List<PlanRecord> _plans = const [];
  List<MemorySearchHit> _hits = const [];
  List<MemoryOnThisDay> _onThisDay = const [];
  MemorySearchQuery _query = const MemorySearchQuery();
  bool _loading = true;
  String? _error;
  String? _spaceId;
  DateTime get _now => widget.now ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_bootstrap());
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final spaceId = AppScope.of(context).currentSpaceId;
    if (spaceId == null) {
      setState(() {
        _loading = false;
        _error = AppStrings.of(context).coverErrorMissingSpace;
      });
      return;
    }
    _spaceId = spaceId;
    await _load();
  }

  Future<void> _load() async {
    final spaceId = _spaceId;
    if (spaceId == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object>([
        _repository.fetchPlans(spaceId, limit: _pageSize, offset: 0),
        _repository.fetchNotes(spaceId, limit: _pageSize, offset: 0),
      ]).timeout(const Duration(seconds: 12));
      final plansPage = results[0] as PlansNotesPage<PlanRecord>;
      final notesPage = results[1] as PlansNotesPage<NoteRecord>;
      if (!mounted) return;
      setState(() {
        _plans = plansPage.items;
        _notes = notesPage.items;
        _loading = false;
        _recompute();
      });
      _focusNode.requestFocus();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AppStrings.of(context).memoryLoadFailed;
      });
    }
  }

  void _recompute() {
    _hits = MemorySearch.run(
      notes: _notes,
      plans: _plans,
      query: _query,
      now: _now,
    );
    _onThisDay = MemorySearch.onThisDay(
      notes: _notes,
      plans: _plans,
      now: _now,
    );
  }

  void _updateQuery(MemorySearchQuery next) {
    setState(() {
      _query = next;
      _recompute();
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isChinese = strings.isChinese;

    return Scaffold(
      appBar: AppBar(
        title: Text(isChinese ? '搜索回忆' : 'Search memories'),
        centerTitle: false,
      ),
      body: SafeArea(
        child: PageStateView(
          isLoading: _loading,
          isEmpty: false,
          errorMessage: _error,
          offlineErrorMessage: null,
          errorTitle: isChinese ? '搜索加载失败' : 'Search unavailable',
          emptyTitle: isChinese ? '没有搜索结果' : 'No results',
          retryLabel: isChinese ? '重试' : 'Retry',
          onRetry: () => unawaited(_load()),
          loadingLabel: isChinese ? '正在整理回忆' : 'Gathering memories',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                child: TextField(
                  key: const ValueKey('memory-search-field'),
                  controller: _controller,
                  focusNode: _focusNode,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) =>
                      _updateQuery(_query.copyWith(keyword: value)),
                  decoration: InputDecoration(
                    hintText: isChinese ? '搜索随记与计划' : 'Search notes and plans',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _controller.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: isChinese ? '清空' : 'Clear',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _controller.clear();
                              _updateQuery(_query.copyWith(keyword: ''));
                            },
                          ),
                  ),
                ),
              ),
              _buildTypeChips(isChinese),
              _buildRangeChips(isChinese),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
                child: Text(
                  _query.hasFilters
                      ? (isChinese
                            ? '找到 ${_hits.length} 条回忆'
                            : '${_hits.length} memories found')
                      : (isChinese
                            ? '共 ${_hits.length} 条可搜索回忆'
                            : '${_hits.length} searchable memories'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.brightness == Brightness.dark
                        ? AppTheme.warmWhite60
                        : AppTheme.brown,
                  ),
                ),
              ),
              Expanded(
                child: _hits.isEmpty && _query.hasFilters
                    ? EmptyState(
                        title: isChinese ? '没有找到相关回忆' : 'No matching memories',
                        message: isChinese
                            ? '试试更短的关键词，或放宽时间范围'
                            : 'Try a shorter keyword or a wider time range',
                        icon: Icons.search_off_rounded,
                      )
                    : _buildResultList(strings, theme, isChinese),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTypeChips(bool isChinese) {
    final options = <({MemorySearchType type, String label})>[
      (type: MemorySearchType.all, label: isChinese ? '全部' : 'All'),
      (type: MemorySearchType.note, label: isChinese ? '随记' : 'Notes'),
      (type: MemorySearchType.plan, label: isChinese ? '计划' : 'Plans'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
      child: Row(
        children: [
          for (final option in options)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                key: ValueKey('memory-search-type-${option.type.name}'),
                label: Text(option.label),
                selected: _query.type == option.type,
                onSelected: (_) =>
                    _updateQuery(_query.copyWith(type: option.type)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRangeChips(bool isChinese) {
    final options = <({MemorySearchRange range, String label})>[
      (range: MemorySearchRange.any, label: isChinese ? '不限时间' : 'Any time'),
      (
        range: MemorySearchRange.last7Days,
        label: isChinese ? '近 7 天' : 'Last 7 days',
      ),
      (
        range: MemorySearchRange.last30Days,
        label: isChinese ? '近 30 天' : 'Last 30 days',
      ),
      (
        range: MemorySearchRange.thisYear,
        label: isChinese ? '今年' : 'This year',
      ),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
      child: Row(
        children: [
          for (final option in options)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                key: ValueKey('memory-search-range-${option.range.name}'),
                label: Text(option.label),
                selected: _query.range == option.range,
                onSelected: (_) =>
                    _updateQuery(_query.copyWith(range: option.range)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildResultList(AppStrings strings, ThemeData theme, bool isChinese) {
    final rows = <Widget>[];
    if (!_query.hasFilters && _onThisDay.isNotEmpty) {
      for (final group in _onThisDay) {
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
            child: Text(
              '${group.yearsAgo} ${isChinese ? '年前的今天' : 'years ago today'}',
              style: theme.textTheme.titleSmall,
            ),
          ),
        );
        rows.addAll(group.hits.map((hit) => _buildHit(hit, theme, isChinese)));
      }
      if (_hits.isNotEmpty) {
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
            child: Text(
              isChinese ? '全部回忆' : 'All memories',
              style: theme.textTheme.titleSmall,
            ),
          ),
        );
      }
    }
    rows.addAll(_hits.map((hit) => _buildHit(hit, theme, isChinese)));
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: rows);
  }

  Widget _buildHit(MemorySearchHit hit, ThemeData theme, bool isChinese) {
    final dateLabel =
        '${hit.date.year}-${hit.date.month.toString().padLeft(2, '0')}-${hit.date.day.toString().padLeft(2, '0')}';
    final dayLabel = '${hit.date.year}.${hit.date.month}.${hit.date.day}';
    return ListTile(
      key: ValueKey('memory-hit-${hit.type.name}-${hit.id}'),
      leading: Icon(
        hit.isNote ? Icons.edit_note_rounded : Icons.checklist_rounded,
        color: hit.isNote ? AppTheme.roseDeep : AppTheme.gold,
      ),
      title: Text(
        hit.title.isEmpty ? (isChinese ? '未命名' : 'Untitled') : hit.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        hit.snippet.isEmpty ? dateLabel : '${hit.snippet}\n$dateLabel',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      isThreeLine: hit.snippet.isNotEmpty,
      trailing: hit.hasImages
          ? const Icon(Icons.photo_library_outlined, size: 18)
          : Text(
              dayLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.brightness == Brightness.dark
                    ? AppTheme.warmWhite60
                    : AppTheme.brown,
              ),
            ),
    );
  }
}
