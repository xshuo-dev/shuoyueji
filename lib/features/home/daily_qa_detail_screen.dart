import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/models/light_interactions.dart';
import 'daily_qa_comments_section.dart';
import 'light_interactions_repository.dart';

/// One historical daily question, opened from 往期问答 or a notification.
///
/// It re-fetches the exact server date instead of trusting a cached history
/// row, so comments and the unlock state always use the same question identity.
class DailyQaDetailScreen extends StatefulWidget {
  const DailyQaDetailScreen({
    super.key,
    required this.spaceId,
    required this.questionDate,
    required this.selfProfileId,
    required this.selfName,
    required this.partnerName,
    this.highlightCommentId,
    this.repository,
  });

  final String spaceId;
  final DateTime questionDate;
  final String selfProfileId;
  final String selfName;
  final String partnerName;
  final String? highlightCommentId;
  final LightInteractionsRepository? repository;

  @override
  State<DailyQaDetailScreen> createState() => _DailyQaDetailScreenState();
}

class _DailyQaDetailScreenState extends State<DailyQaDetailScreen> {
  late final LightInteractionsRepository _repository =
      widget.repository ?? SupabaseLightInteractionsRepository();

  DailyQuestion? _question;
  Object? _error;
  bool _loading = true;
  RealtimeChannel? _answersChannel;
  Timer? _answerDebounce;
  final TextEditingController _lateAnswerController = TextEditingController();
  bool _submittingLateAnswer = false;
  bool _editingAnswer = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _subscribeAnswers();
  }

  @override
  void dispose() {
    _answerDebounce?.cancel();
    _lateAnswerController.dispose();
    final channel = _answersChannel;
    _answersChannel = null;
    if (channel != null) {
      unawaited(Supabase.instance.client.removeChannel(channel));
    }
    super.dispose();
  }

  // A detail sheet can stay open while the partner submits the second answer.
  // v033 之后答案表不再进入 Realtime publication，改用受控信号表
  // `couple_qa_events`，所以不暴露未解锁答案的 payload。
  void _subscribeAnswers() {
    if (widget.repository != null) return;
    _answersChannel = Supabase.instance.client
        .channel(
          'daily_qa_answers_${widget.spaceId}_'
          '${lightInteractionDateKey(widget.questionDate)}_'
          '${identityHashCode(this)}',
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'couple_qa_events',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'couple_space_id',
            value: widget.spaceId,
          ),
          callback: (_) {
            _answerDebounce?.cancel();
            _answerDebounce = Timer(const Duration(milliseconds: 250), () {
              if (mounted) unawaited(_refresh());
            });
          },
        )
        .subscribe();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    try {
      final question = await _repository.fetchDailyQuestion(
        widget.spaceId,
        onDate: widget.questionDate,
      );
      if (!mounted) return;
      setState(() {
        _question = question;
        _error = null;
        _loading = false;
      });
    } catch (_) {
      // Keep the last good detail; the explicit retry button still works.
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final question = await _repository.fetchDailyQuestion(
        widget.spaceId,
        onDate: widget.questionDate,
      );
      if (!mounted) return;
      setState(() {
        _question = question;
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

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? AppTheme.midnight : AppTheme.cream,
      appBar: AppBar(
        title: Text(strings.dailyQaDetailTitle),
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
          child: _loading
              ? const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : _error != null
              ? _ErrorView(
                  message: strings.questionLoadFailed,
                  retryLabel: strings.authRetryLabel,
                  onRetry: () => unawaited(_load()),
                )
              : _buildBody(context, theme, isDark, strings, _question!),
        ),
      ),
    );
  }

  void _showSnack(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submitLateAnswer() async {
    final question = _question;
    final answer = _lateAnswerController.text.trim();
    if (question == null || answer.isEmpty || _submittingLateAnswer) return;
    setState(() => _submittingLateAnswer = true);
    try {
      final result = await _repository.submitAnswer(
        coupleSpaceId: widget.spaceId,
        questionDate: question.questionDate,
        answer: answer,
      );
      if (!mounted) return;
      _lateAnswerController.clear();
      setState(() => _editingAnswer = false);
      await _refresh();
      if (!mounted) return;
      final strings = AppStrings.of(context);
      _showSnack(
        result.edited
            ? strings.answerEditSaved
            : result.unlocked
            ? strings.answerUnlockedLabel
            : strings.answerSubmittedWaiting,
      );
    } on LightInteractionException catch (error) {
      if (!mounted) return;
      final strings = AppStrings.of(context);
      _showSnack(switch (error.kind) {
        LightInteractionFailureKind.answersLocked =>
          strings.answerAlreadyUnlocked,
        LightInteractionFailureKind.dateOutOfWindow ||
        LightInteractionFailureKind.questionNotFound =>
          strings.lateAnswerClosed,
        LightInteractionFailureKind.spaceNotReady => strings.spaceNotReady,
        _ => strings.lightInteractionSaveFailed,
      });
    } catch (_) {
      if (!mounted) return;
      _showSnack(AppStrings.of(context).lightInteractionSaveFailed);
    } finally {
      if (mounted) {
        setState(() => _submittingLateAnswer = false);
      }
    }
  }

  void _startEditing(DailyQuestion question) {
    setState(() {
      _editingAnswer = true;
      _lateAnswerController.text = question.myAnswer ?? '';
      _lateAnswerController.selection = TextSelection.collapsed(
        offset: _lateAnswerController.text.length,
      );
    });
  }

  void _cancelEditing() {
    setState(() {
      _editingAnswer = false;
      _lateAnswerController.clear();
    });
  }

  Widget _buildLateAnswerComposer({
    required AppStrings strings,
    required ThemeData theme,
    required bool isDark,
    required DailyQuestion question,
  }) {
    final hint = question.partnerAnswered
        ? strings.lateAnswerPartnerHint
        : strings.lateAnswerHint;
    final canSubmit =
        !_submittingLateAnswer && _lateAnswerController.text.trim().isNotEmpty;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : AppTheme.paper.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppTheme.blush.withValues(alpha: isDark ? 0.28 : 0.55),
          width: 0.8,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: AppTheme.roseInk.withValues(alpha: 0.05),
                  blurRadius: 22,
                  offset: const Offset(0, 10),
                  spreadRadius: -12,
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.edit_note_rounded,
                size: 18,
                color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  hint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    height: 1.45,
                    color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('daily-qa-late-answer-field'),
            controller: _lateAnswerController,
            enabled: !_submittingLateAnswer,
            minLines: 2,
            maxLines: 4,
            maxLength: 500,
            onChanged: (_) => setState(() {}),
            style: theme.textTheme.bodyMedium,
            decoration: InputDecoration(
              hintText: strings.lateAnswerPlaceholder,
              counterText: '',
              filled: true,
              fillColor: isDark
                  ? AppTheme.midnight.withValues(alpha: 0.42)
                  : AppTheme.paper.withValues(alpha: 0.96),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonal(
              key: const ValueKey('daily-qa-late-answer-submit'),
              onPressed: canSubmit ? _submitLateAnswer : null,
              style: FilledButton.styleFrom(
                backgroundColor: isDark
                    ? AppTheme.nightMuted
                    : AppTheme.blush.withValues(alpha: 0.55),
                foregroundColor: isDark
                    ? AppTheme.champagne
                    : AppTheme.roseDeep,
                visualDensity: VisualDensity.compact,
              ),
              child: _submittingLateAnswer
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      _editingAnswer
                          ? strings.saveAnswerEdit
                          : strings.lateAnswerAction,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ThemeData theme,
    bool isDark,
    AppStrings strings,
    DailyQuestion question,
  ) {
    final date = question.questionDate;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        Text(
          '${date.year}.${date.month.toString().padLeft(2, '0')}.'
          '${date.day.toString().padLeft(2, '0')}',
          style: theme.textTheme.bodySmall?.copyWith(
            letterSpacing: 0.8,
            color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          question.prompt,
          style: theme.textTheme.titleMedium?.copyWith(
            height: 1.55,
            fontWeight: FontWeight.w600,
            color: isDark ? AppTheme.warmWhite90 : AppTheme.roseInk,
          ),
        ),
        const SizedBox(height: 18),
        if (!question.hasQuestion) ...[
          Text(
            strings.noDailyQuestion,
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.6,
              color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
            ),
          ),
        ] else if (_editingAnswer &&
            question.spaceReady != false &&
            (question.canEdit == true || question.canAnswer == true)) ...[
          _buildLateAnswerComposer(
            strings: strings,
            theme: theme,
            isDark: isDark,
            question: question,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: const ValueKey('daily-qa-cancel-edit'),
              onPressed: _submittingLateAnswer ? null : _cancelEditing,
              child: Text(strings.cancelAnswerEdit),
            ),
          ),
        ] else if (question.unlocked) ...[
          _AnswerCard(
            label: strings.myAnswerPrefix,
            answer: question.myAnswer ?? '—',
            isDark: isDark,
          ),
          const SizedBox(height: 8),
          _AnswerCard(
            label: strings.partnerAnswerPrefix,
            answer: question.partnerAnswer ?? '—',
            isDark: isDark,
            highlighted: true,
          ),
          if (question.canEdit == true) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: const ValueKey('daily-qa-edit-answer'),
                onPressed: () => _startEditing(question),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(strings.editMyAnswer),
              ),
            ),
          ],
        ] else if (question.myAnswer != null) ...[
          _LockedAnswers(isDark: isDark, label: strings.dailyQaAnswersLocked),
          const SizedBox(height: 10),
          _AnswerCard(
            label: strings.myAnswerPrefix,
            answer: question.myAnswer!,
            isDark: isDark,
          ),
          if (question.canEdit == true) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: const ValueKey('daily-qa-edit-answer'),
                onPressed: () => _startEditing(question),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(strings.editMyAnswer),
              ),
            ),
          ],
          if (question.spaceReady == false) ...[
            const SizedBox(height: 8),
            Text(
              strings.spaceNotReady,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
              ),
            ),
          ],
        ] else if (question.canAnswer == true) ...[
          _buildLateAnswerComposer(
            strings: strings,
            theme: theme,
            isDark: isDark,
            question: question,
          ),
        ] else ...[
          _LockedAnswers(isDark: isDark, label: strings.dailyQaAnswersLocked),
          if (question.spaceReady == false) ...[
            const SizedBox(height: 8),
            Text(
              strings.spaceNotReady,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
              ),
            ),
          ] else if (question.partnerAnswered) ...[
            const SizedBox(height: 8),
            Text(
              strings.lateAnswerNeeded,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
              ),
            ),
          ],
        ],
        const SizedBox(height: 12),
        if (question.hasQuestion && question.questionId.isNotEmpty)
          DailyQaCommentsSection(
            spaceId: widget.spaceId,
            questionId: question.questionId,
            questionDate: question.questionDate,
            selfProfileId: widget.selfProfileId,
            selfName: widget.selfName,
            partnerName: widget.partnerName,
            unlocked: question.unlocked,
            highlightCommentId: widget.highlightCommentId,
          )
        else if (question.hasQuestion && !question.unlocked)
          Text(
            strings.dailyQaCommentsLocked,
            style: theme.textTheme.bodySmall?.copyWith(
              color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
            ),
          ),
      ],
    );
  }
}

class _AnswerCard extends StatelessWidget {
  const _AnswerCard({
    required this.label,
    required this.answer,
    required this.isDark,
    this.highlighted = false,
  });

  final String label;
  final String answer;
  final bool isDark;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: highlighted
            ? (isDark
                  ? AppTheme.nightMuted
                  : AppTheme.blush.withValues(alpha: 0.5))
            : (isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : AppTheme.paper.withValues(alpha: 0.92)),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppTheme.blush.withValues(alpha: isDark ? 0.28 : 0.55),
          width: 0.8,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: AppTheme.roseInk.withValues(alpha: 0.04),
                  blurRadius: 20,
                  offset: const Offset(0, 9),
                  spreadRadius: -12,
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 10.5,
              letterSpacing: 0.4,
              color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            answer,
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.5,
              color: isDark ? AppTheme.warmWhite90 : AppTheme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _LockedAnswers extends StatelessWidget {
  const _LockedAnswers({required this.isDark, required this.label});

  final bool isDark;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.035)
            : AppTheme.blushMist.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 15,
            color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message),
          const SizedBox(height: 8),
          TextButton(onPressed: onRetry, child: Text(retryLabel)),
        ],
      ),
    );
  }
}
