import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/models/entry_comment.dart';
import '../../data/models/light_interactions.dart';
import '../timeline/entry_comments_section.dart';
import 'daily_qa_comments_repository.dart';

/// Comments for one daily question.
///
/// The table and row widgets are the same ones used by plans and notes; this
/// widget only owns the date-scoped fetch, realtime reload and unlock gate.
class DailyQaCommentsSection extends StatefulWidget {
  const DailyQaCommentsSection({
    super.key,
    required this.spaceId,
    required this.questionId,
    required this.questionDate,
    required this.selfProfileId,
    required this.selfName,
    required this.partnerName,
    required this.unlocked,
    this.highlightCommentId,
    this.repository,
  });

  final String spaceId;
  final String questionId;
  final DateTime questionDate;
  final String selfProfileId;
  final String selfName;
  final String partnerName;
  final bool unlocked;
  final String? highlightCommentId;
  final DailyQaCommentsRepository? repository;

  @override
  State<DailyQaCommentsSection> createState() => DailyQaCommentsSectionState();
}

class DailyQaCommentsSectionState extends State<DailyQaCommentsSection> {
  static const _pageSize = 30;

  late final DailyQaCommentsRepository _repository =
      widget.repository ?? SupabaseDailyQaCommentsRepository();

  final List<EntryComment> _comments = [];
  RealtimeChannel? _channel;
  Timer? _reloadDebounce;
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasMore = false;
  Object? _error;

  bool get _canUseRealtime => widget.repository == null;

  // The date is part of the channel name: the same question id can be opened
  // from today's card and from a history detail sheet at the same time.
  String get _channelName =>
      'daily_qa_comments_${widget.spaceId}_${widget.questionId}_'
      '${lightInteractionDateKey(widget.questionDate)}_${identityHashCode(this)}';

  @override
  void initState() {
    super.initState();
    if (widget.unlocked) {
      unawaited(_load());
      _subscribe();
    }
  }

  @override
  void didUpdateWidget(covariant DailyQaCommentsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final identityChanged =
        oldWidget.spaceId != widget.spaceId ||
        oldWidget.questionId != widget.questionId ||
        !sameDailyQaDate(oldWidget.questionDate, widget.questionDate);
    if (identityChanged) {
      _unsubscribe();
      _comments.clear();
      _hasMore = false;
      _error = null;
      if (widget.unlocked) {
        unawaited(_load());
        _subscribe();
      }
      return;
    }
    if (!oldWidget.unlocked && widget.unlocked) {
      unawaited(_load());
      _subscribe();
    } else if (oldWidget.unlocked && !widget.unlocked) {
      _unsubscribe();
      _comments.clear();
      _hasMore = false;
      _error = null;
    }
  }

  @override
  void dispose() {
    _reloadDebounce?.cancel();
    _unsubscribe();
    super.dispose();
  }

  Future<void> _load({bool append = false}) async {
    if (!widget.unlocked || _loading) return;
    setState(() {
      _loading = true;
      if (!append) _error = null;
    });
    final offset = append ? _comments.length : 0;
    try {
      final page = await _repository.fetch(
        spaceId: widget.spaceId,
        questionDate: widget.questionDate,
        questionId: widget.questionId,
        limit: _pageSize,
        offset: offset,
      );
      if (!mounted) return;
      setState(() {
        if (!append) _comments.clear();
        final seen = _comments.map((comment) => comment.id).toSet();
        _comments.addAll(page.where((comment) => seen.add(comment.id)));
        _hasMore = page.length >= _pageSize;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _subscribe() {
    if (!_canUseRealtime || _channel != null || !widget.unlocked) return;
    _channel = Supabase.instance.client
        .channel(_channelName)
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'entry_comments',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'couple_space_id',
            value: widget.spaceId,
          ),
          callback: (payload) {
            final row = payload.newRecord.isNotEmpty
                ? payload.newRecord
                : payload.oldRecord;
            if (row['entry_type'] != null &&
                row['entry_type'] != 'daily_question') {
              return;
            }
            if (row['entry_id'] != null &&
                row['entry_id'] != widget.questionId) {
              return;
            }
            if (row['question_date'] != null &&
                row['question_date'] !=
                    lightInteractionDateKey(widget.questionDate)) {
              return;
            }
            _reloadDebounce?.cancel();
            _reloadDebounce = Timer(const Duration(milliseconds: 180), () {
              if (mounted) unawaited(_load());
            });
          },
        )
        .subscribe();
  }

  void _unsubscribe() {
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      unawaited(Supabase.instance.client.removeChannel(channel));
    }
  }

  Future<void> _create({
    required String body,
    String? parentCommentId,
    String? replyToProfileId,
  }) async {
    await _repository.create(
      spaceId: widget.spaceId,
      questionDate: widget.questionDate,
      questionId: widget.questionId,
      authorId: widget.selfProfileId,
      body: body,
      parentCommentId: parentCommentId,
      replyToProfileId: replyToProfileId,
    );
    await _load();
  }

  Future<void> _delete(EntryComment comment) async {
    await _repository.archive(comment.id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final strings = AppStrings.of(context);
    final section = EntryCommentsSection(
      entryOwnerId: '',
      comments: List<EntryComment>.unmodifiable(_comments),
      selfProfileId: widget.selfProfileId,
      resolveAuthorName: (profileId) => profileId == widget.selfProfileId
          ? widget.selfName
          : widget.partnerName,
      onSubmit: _create,
      onDelete: _delete,
      highlightCommentId: widget.highlightCommentId,
      title: strings.dailyQaCommentsTitle,
      emptyText: strings.dailyQaCommentsEmpty,
      locked: !widget.unlocked,
      lockedText: strings.dailyQaCommentsLocked,
      hasMore: widget.unlocked && _hasMore,
      loadingMore: _loadingMore,
      onLoadMore: () {
        if (_loadingMore || _loading) return;
        setState(() => _loadingMore = true);
        unawaited(
          _load(append: true).whenComplete(() {
            if (mounted) setState(() => _loadingMore = false);
          }),
        );
      },
    );

    if (!widget.unlocked) return section;

    if (_loading && _comments.isEmpty) {
      return Container(
        margin: const EdgeInsets.only(top: 13),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.035)
              : AppTheme.blushMist.withValues(alpha: 0.26),
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
        child: const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (_error != null && _comments.isEmpty) {
      return Container(
        margin: const EdgeInsets.only(top: 13),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.035)
              : AppTheme.blushMist.withValues(alpha: 0.26),
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          border: Border.all(
            color: AppTheme.blush.withValues(alpha: isDark ? 0.2 : 0.28),
            width: 0.7,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                strings.dailyQaCommentsLoadFailed,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                ),
              ),
            ),
            TextButton(
              onPressed: () => unawaited(_load()),
              child: Text(strings.authRetryLabel),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        section,
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(
              strings.dailyQaCommentsLoadFailed,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
              ),
            ),
          ),
      ],
    );
  }
}

bool sameDailyQaDate(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
