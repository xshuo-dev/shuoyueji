import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_strings.dart';
import '../../data/models/light_interactions.dart';
import '../../shared/design/shuo_button.dart';
import '../../shared/design/shuo_pressable.dart';
import '../../shared/design/shuo_snack_bar.dart';
import '../../shared/design/shuo_tokens.dart';
import '../../shared/widgets/page_visual_language.dart';
import 'daily_qa_comments_repository.dart';
import 'daily_qa_comments_section.dart';
import 'daily_qa_detail_screen.dart';
import 'daily_qa_history_screen.dart';
import 'light_interactions_controller.dart';

/// "今日彼此" — the calm daily corner on the home page: one tap to say 想你了,
/// a one-line mood that can stay private, and a two-person daily question whose
/// answers only open when both have answered (the server enforces that).
class TodayTogetherCard extends StatefulWidget {
  const TodayTogetherCard({
    super.key,
    required this.controller,
    required this.strings,
    required this.isDark,
    this.coupleSpaceId,
    this.selfProfileId,
    this.selfDisplayName,
    this.partnerDisplayName,
    this.highlightCommentId,
    this.dailyQaCommentsRepository,
    this.hideHeader = false,
  });

  final LightInteractionsController controller;
  final AppStrings strings;
  final bool isDark;

  /// Optional identity for the date-bound comment section. Existing callers
  /// (and widget tests) can omit these; comments stay hidden in that case.
  final String? coupleSpaceId;
  final String? selfProfileId;
  final String? selfDisplayName;
  final String? partnerDisplayName;
  final String? highlightCommentId;
  final DailyQaCommentsRepository? dailyQaCommentsRepository;

  /// When true the outer "今日彼此" heading is omitted so the question card can
  /// sit tighter on the redesigned home page.
  final bool hideHeader;

  @override
  State<TodayTogetherCard> createState() => _TodayTogetherCardState();
}

class _TodayTogetherCardState extends State<TodayTogetherCard> {
  CoupleMoodVisibility _visibility = CoupleMoodVisibility.shared;
  bool _busy = false;

  AppStrings get _strings => widget.strings;
  LightInteractionsController get _controller => widget.controller;
  bool get _isDark => widget.isDark;
  bool get _canShowComments =>
      widget.coupleSpaceId != null &&
      widget.selfProfileId != null &&
      widget.selfDisplayName != null &&
      widget.partnerDisplayName != null;

  Future<void> _sendMiss() async {
    if (_busy) return;
    setState(() => _busy = true);
    final outcome = await _controller.sendMiss();
    if (!mounted) return;
    setState(() => _busy = false);
    final copy = switch (outcome) {
      MissSendOutcome.sent => _strings.missSentLabel,
      MissSendOutcome.queued => _strings.lightInteractionSendFailed,
      MissSendOutcome.rateLimited => _strings.missRateLimitedLabel,
      MissSendOutcome.notMember ||
      MissSendOutcome.failed => _strings.lightInteractionSendFailed,
    };
    _showSnack(copy);
  }

  Future<void> _saveMood(CoupleMoodKey key) async {
    if (_busy) return;
    setState(() => _busy = true);
    final outcome = await _controller.setMood(
      moodKey: key,
      visibility: _visibility,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (outcome == MoodSaveOutcome.saved) {
      _showSnack(_strings.moodSavedLabel);
    } else {
      _showSnack(_strings.lightInteractionSaveFailed);
    }
  }

  Future<void> _withdrawMood() async {
    if (_busy) return;
    setState(() => _busy = true);
    final removed = await _controller.withdrawMood();
    if (!mounted) return;
    setState(() => _busy = false);
    if (removed) _showSnack(_strings.moodWithdrawnLabel);
  }

  Future<void> _markSeen() async {
    await _controller.markMissesSeen();
  }

  Future<void> _openQuestionSheet({String? initialAnswer}) async {
    await _controller.fetchQuestion();
    if (!mounted) return;
    final sheetTokens = ShuoTokens.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor:
          _isDark ? sheetTokens.nightSurface : sheetTokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(ShuoTokens.of(context).radiusXl),
        ),
      ),
      builder: (sheetContext) => _DailyQuestionSheet(
        controller: _controller,
        strings: _strings,
        isDark: _isDark,
        initialAnswer: initialAnswer,
      ),
    );
  }

  Future<void> _openHistorySheet() async {
    if (_controller.lateAnswerPendingCount > 0) {
      await _openHistoryBrowse(pendingOnly: true);
      return;
    }
    final history = await _controller.loadHistory();
    if (!mounted) return;
    final sheetTokens = ShuoTokens.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor:
          _isDark ? sheetTokens.nightSurface : sheetTokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(ShuoTokens.of(context).radiusXl),
        ),
      ),
      builder: (_) => _QuestionHistorySheet(
        strings: _strings,
        isDark: _isDark,
        history: history,
        onOpen: (date) => _openDailyQaDetail(date),
        onBrowse: _openHistoryBrowse,
      ),
    );
  }

  /// 往期分页与日期浏览：交给独立页面，避免把无限的往期列表塞进底部弹层。
  Future<void> _openHistoryBrowse({bool pendingOnly = false}) async {
    final spaceId = widget.coupleSpaceId;
    final profileId = widget.selfProfileId;
    final selfName = widget.selfDisplayName;
    final partnerName = widget.partnerDisplayName;
    if (spaceId == null ||
        profileId == null ||
        selfName == null ||
        partnerName == null) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DailyQaHistoryScreen(
          spaceId: spaceId,
          selfProfileId: profileId,
          selfName: selfName,
          partnerName: partnerName,
          initialPendingOnly: pendingOnly,
        ),
      ),
    );
    if (!mounted) return;
    await _controller.refresh();
  }

  void _openDailyQaDetail(DateTime date, {String? highlightCommentId}) {
    final spaceId = widget.coupleSpaceId;
    final profileId = widget.selfProfileId;
    final selfName = widget.selfDisplayName;
    final partnerName = widget.partnerDisplayName;
    if (spaceId == null ||
        profileId == null ||
        selfName == null ||
        partnerName == null) {
      return;
    }
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => DailyQaDetailScreen(
            spaceId: spaceId,
            questionDate: date,
            selfProfileId: profileId,
            selfName: selfName,
            partnerName: partnerName,
            highlightCommentId: highlightCommentId,
          ),
        ),
      ),
    );
  }

  void _showSnack(String message) {
    if (message.isEmpty) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ShuoSnackBar.show(context, message: message);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final tokens = ShuoTokens.of(context);
        final today = _controller.today;
        final todayQuestion = today?.dailyQuestion;
        final fetchedQuestion = _controller.question;
        final question =
            fetchedQuestion != null &&
                (todayQuestion == null ||
                    fetchedQuestion.questionDate.isAfter(
                      todayQuestion.questionDate,
                    ))
            ? fetchedQuestion
            : todayQuestion;
        return Column(
          key: const ValueKey('today-together-card'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!widget.hideHeader) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: PageSectionHeader(
                      title: _strings.todayTogetherTitle,
                    ),
                  ),
                  if (today?.myMood != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: ShuoPressable(
                        key: const ValueKey('mood-withdraw'),
                        semanticLabel: _strings.moodWithdrawAction,
                        minHeight: tokens.tapTarget,
                        borderRadius: BorderRadius.circular(
                          tokens.radiusPill,
                        ),
                        onTap: _busy ? null : _withdrawMood,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: Text(
                            _strings.moodWithdrawAction,
                            style: tokens.typography.interactiveLabel.copyWith(
                              letterSpacing: 0.6,
                              color: _isDark
                                  ? tokens.gold
                                  : tokens.roseDeep,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(height: tokens.spaceMd),
            ],
            PageSurfaceCard(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildQuestionSection(tokens, question),
                  SizedBox(height: tokens.spaceLg),
                  const PageDivider(),
                  SizedBox(height: tokens.spaceMd),
                  _buildMissRow(tokens),
                  if (today?.hasUnreadMiss ?? false) ...[
                    SizedBox(height: tokens.spaceMd),
                    _buildUnreadBanner(tokens),
                  ],
                  SizedBox(height: tokens.spaceLg),
                  const PageDivider(),
                  SizedBox(height: tokens.spaceMd),
                  _buildMoodSection(tokens),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMissRow(ShuoTokens tokens) {
    final today = _controller.today;
    return Row(
      children: [
        ShuoButton(
          key: const ValueKey('miss-you-button'),
          label: _strings.missYouAction,
          icon: Icons.favorite_rounded,
          variant: ShuoButtonVariant.secondary,
          loading: _controller.sendingMiss,
          onPressed: _busy ? null : _sendMiss,
        ),
        const Spacer(),
        if (today != null && today.missesSentLastDay > 0)
          Text(
            '${_strings.missSentLabel} ×${today.missesSentLastDay}',
            style: tokens.typography.bodySmall.copyWith(
              color: _isDark ? tokens.onDarkSoft : tokens.brown,
            ),
          ),
      ],
    );
  }

  Widget _buildUnreadBanner(ShuoTokens tokens) {
    final count = _controller.today?.unreadMisses ?? 0;
    return ShuoPressable(
      key: const ValueKey('miss-unread-banner'),
      semanticLabel: _strings.missUnreadLabel(count),
      borderRadius: BorderRadius.circular(tokens.radiusLg),
      onTap: _markSeen,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: _isDark
              ? tokens.surfaceSunken
              : tokens.blush.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(tokens.radiusLg),
        ),
        child: Text(
          _strings.missUnreadLabel(count),
          style: tokens.typography.bodySmall.copyWith(
            color: _isDark ? tokens.gold : tokens.roseDeep,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildMoodSection(ShuoTokens tokens) {
    final today = _controller.today;
    final myMood = today?.myMood;
    final partnerMood = today?.partnerMood;
    final isPartnerPrivate = partnerMood == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.wb_sunny_outlined,
              size: tokens.iconSm,
              color: _isDark ? tokens.goldSoft : tokens.roseDeep,
            ),
            const SizedBox(width: 6),
            Semantics(
              header: true,
              child: Text(
                _strings.moodSectionTitle,
                style: tokens.typography.interactiveLabel.copyWith(
                  letterSpacing: 0.4,
                ),
              ),
            ),
            const Spacer(),
            _VisibilityToggle(
              visibility: _visibility,
              isDark: _isDark,
              strings: _strings,
              onChanged: (value) => setState(() => _visibility = value),
            ),
          ],
        ),
        SizedBox(height: tokens.spaceSm),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final key in CoupleMoodKey.values)
              _MoodChip(
                key: ValueKey('mood-chip-${key.name}'),
                moodKey: key,
                label: _strings.moodLabel(key.name),
                selected: myMood?.moodKey == key,
                isDark: _isDark,
                onTap: _busy ? null : () => _saveMood(key),
              ),
          ],
        ),
        SizedBox(height: tokens.spaceSm),
        Row(
          children: [
            Expanded(
              child: Semantics(
                container: true,
                child: Text(
                  myMood == null
                      ? _strings.moodEmptyHint
                      : isPartnerPrivate && partnerMood == null
                      ? '${_strings.partnerMoodPrefix}：${_strings.partnerMoodEmpty}'
                      : '${_strings.partnerMoodPrefix}：${_strings.moodLabel(partnerMood.moodKey.name)}',
                  style: tokens.typography.bodySmall.copyWith(
                    color: _isDark ? tokens.onDarkSoft : tokens.brown,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQuestionSection(
    ShuoTokens tokens,
    DailyQuestion? question,
  ) {
    final unlocked = question?.unlocked ?? false;
    final answered = question?.hasAnswered ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.auto_awesome_outlined,
              size: tokens.iconSm,
              color: _isDark ? tokens.goldSoft : tokens.roseDeep,
            ),
            const SizedBox(width: 6),
            Semantics(
              header: true,
              child: Text(
                _strings.dailyQuestionTitle,
                style: tokens.typography.interactiveLabel.copyWith(
                  letterSpacing: 0.4,
                ),
              ),
            ),
            const Spacer(),
            ShuoPressable(
              key: const ValueKey('question-history-button'),
              semanticLabel: _strings.historyAction,
              minHeight: tokens.tapTarget,
              borderRadius: BorderRadius.circular(tokens.radiusPill),
              onTap: _openHistorySheet,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 6,
                ),
                child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _strings.historyAction,
                    style: tokens.typography.interactiveLabel,
                  ),
                  if (_controller.lateAnswerPendingCount > 0) ...[
                    const SizedBox(width: 5),
                    Container(
                      key: const ValueKey('daily-qa-pending-badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: _isDark
                            ? tokens.gold.withValues(alpha: 0.22)
                            : tokens.blush.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                      ),
                      child: Text(
                        '${_controller.lateAnswerPendingCount}',
                        style: tokens.typography.caption.copyWith(
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                          color: _isDark ? tokens.gold : tokens.roseDeep,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          ],
        ),
        SizedBox(height: tokens.spaceSm),
        if (question == null)
          Text(
            _strings.questionLoadFailed,
            style: tokens.typography.bodySmall.copyWith(
              color: _isDark ? tokens.onDarkSoft : tokens.brown,
            ),
          )
        else ...[
          Semantics(
            container: true,
            child: Text(
              question.prompt,
              style: tokens.typography.body.copyWith(height: 1.5),
            ),
          ),
          SizedBox(height: tokens.spaceSm),
          if (unlocked) ...[
            _answerBubble(
              tokens,
              label: _strings.myAnswerPrefix,
              answer: question.myAnswer ?? '—',
            ),
            SizedBox(height: tokens.spaceSm),
            _answerBubble(
              tokens,
              label: _strings.partnerAnswerPrefix,
              answer: question.partnerAnswer ?? '—',
              highlighted: true,
            ),
            SizedBox(height: tokens.spaceMd),
            Text(
              _strings.answerUnlockedLabel,
              style: tokens.typography.caption.copyWith(
                color: _isDark ? tokens.goldSoft : tokens.roseDeep,
              ),
            ),
            if (question.canEdit == true) ...[
              SizedBox(height: tokens.spaceXs),
              ShuoPressable(
                key: const ValueKey('question-edit-button'),
                semanticLabel: _strings.editMyAnswer,
                minHeight: tokens.tapTarget,
                borderRadius: BorderRadius.circular(tokens.radiusPill),
                onTap: () =>
                    _openQuestionSheet(initialAnswer: question.myAnswer),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  child: Text(
                    _strings.editMyAnswer,
                    style: tokens.typography.interactiveLabel.copyWith(
                      color: _isDark ? tokens.gold : tokens.roseDeep,
                    ),
                  ),
                ),
              ),
            ],
          ] else if (answered) ...[
            _answerBubble(
              tokens,
              label: _strings.myAnswerPrefix,
              answer: question.myAnswer ?? '—',
            ),
            SizedBox(height: tokens.spaceMd),
            Text(
              _strings.waitingPartnerAnswer,
              style: tokens.typography.bodySmall.copyWith(
                color: _isDark ? tokens.onDarkSoft : tokens.brown,
              ),
            ),
            if (question.canEdit == true) ...[
              SizedBox(height: tokens.spaceXs),
              ShuoPressable(
                key: const ValueKey('question-edit-button'),
                semanticLabel: _strings.editMyAnswer,
                minHeight: tokens.tapTarget,
                borderRadius: BorderRadius.circular(tokens.radiusPill),
                onTap: () =>
                    _openQuestionSheet(initialAnswer: question.myAnswer),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  child: Text(
                    _strings.editMyAnswer,
                    style: tokens.typography.interactiveLabel.copyWith(
                      color: _isDark ? tokens.gold : tokens.roseDeep,
                    ),
                  ),
                ),
              ),
            ],
          ] else ...[
            if (question.partnerAnswered) ...[
              Text(
                _strings.lateAnswerPartnerHint,
                style: tokens.typography.bodySmall.copyWith(
                  height: 1.4,
                  color: _isDark ? tokens.onDarkSoft : tokens.brown,
                ),
              ),
              SizedBox(height: tokens.spaceSm),
            ],
            ShuoButton(
              key: const ValueKey('question-answer-button'),
              label: question.partnerAnswered
                  ? _strings.lateAnswerAction
                  : _strings.answerAction,
              variant: ShuoButtonVariant.secondary,
              onPressed: _openQuestionSheet,
            ),
          ],
          if (_canShowComments && question.questionId.isNotEmpty) ...[
            SizedBox(height: tokens.spaceMd),
            DailyQaCommentsSection(
              spaceId: widget.coupleSpaceId!,
              questionId: question.questionId,
              questionDate: question.questionDate,
              selfProfileId: widget.selfProfileId!,
              selfName: widget.selfDisplayName!,
              partnerName: widget.partnerDisplayName!,
              unlocked: unlocked,
              highlightCommentId: widget.highlightCommentId,
              repository: widget.dailyQaCommentsRepository,
            ),
          ],
        ],
      ],
    );
  }

  Widget _answerBubble(
    ShuoTokens tokens, {
    required String label,
    required String answer,
    bool highlighted = false,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: highlighted
            ? (_isDark
                  ? tokens.surfaceSunken
                  : tokens.blush.withValues(alpha: 0.4))
            : (_isDark
                  ? tokens.surfaceSunken.withValues(alpha: 0.6)
                  : tokens.roseMist.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(tokens.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: tokens.typography.caption.copyWith(
              letterSpacing: 0.4,
              color: _isDark ? tokens.onDarkSoft : tokens.brown,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            answer,
            style: tokens.typography.bodySmall.copyWith(height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _VisibilityToggle extends StatelessWidget {
  const _VisibilityToggle({
    required this.visibility,
    required this.isDark,
    required this.strings,
    required this.onChanged,
  });

  final CoupleMoodVisibility visibility;
  final bool isDark;
  final AppStrings strings;
  final ValueChanged<CoupleMoodVisibility> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuoTokens.of(context);
    final isPrivate = visibility == CoupleMoodVisibility.private;
    return ShuoPressable(
      key: const ValueKey('mood-visibility-toggle'),
      semanticLabel:
          isPrivate ? strings.moodPrivateLabel : strings.moodSharedLabel,
      minHeight: tokens.tapTarget,
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      onTap: () => onChanged(
        isPrivate ? CoupleMoodVisibility.shared : CoupleMoodVisibility.private,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          children: [
            Icon(
              isPrivate ? Icons.lock_outline_rounded : Icons.favorite_border,
              size: tokens.iconSm,
              color: isDark ? tokens.gold : tokens.roseDeep,
            ),
            const SizedBox(width: 4),
            Text(
              isPrivate ? strings.moodPrivateLabel : strings.moodSharedLabel,
              style: tokens.typography.caption.copyWith(
                color: isDark ? tokens.onDarkSoft : tokens.brown,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MoodChip extends StatelessWidget {
  const _MoodChip({
    super.key,
    required this.moodKey,
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final CoupleMoodKey moodKey;
  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback? onTap;

  static const _icons = {
    CoupleMoodKey.happy: Icons.sentiment_satisfied_alt_rounded,
    CoupleMoodKey.calm: Icons.spa_rounded,
    CoupleMoodKey.tired: Icons.nightlight_round,
    CoupleMoodKey.sad: Icons.sentiment_dissatisfied_rounded,
    CoupleMoodKey.missing: Icons.favorite_rounded,
    CoupleMoodKey.excited: Icons.celebration_rounded,
    CoupleMoodKey.grateful: Icons.volunteer_activism_rounded,
    CoupleMoodKey.quiet: Icons.nights_stay_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final tokens = ShuoTokens.of(context);
    final background = selected
        ? (isDark ? tokens.gold : tokens.blush)
        : (isDark
              ? tokens.surfaceSunken
              : tokens.roseMist.withValues(alpha: 0.45));
    final foreground = selected
        ? (isDark ? tokens.nightSky : tokens.roseDeep)
        : (isDark ? tokens.onDarkSoft : tokens.brown);
    // A mood chip is a toggle: the selected state has to reach assistive tech,
    // otherwise an unselected and a selected "开心" read identically.
    return Semantics(
      toggled: selected,
      child: ShuoPressable(
        semanticLabel: label,
        minHeight: tokens.tapTarget,
        borderRadius: BorderRadius.circular(tokens.radiusPill),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          border: Border.all(
            color: selected
                ? (isDark ? tokens.gold : tokens.rose)
                : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _icons[moodKey] ?? Icons.circle_outlined,
              size: tokens.iconSm,
              color: foreground,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: tokens.typography.caption.copyWith(
                color: foreground,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
          ),
        ),
      ),
    );
  }
}

class _DailyQuestionSheet extends StatefulWidget {
  const _DailyQuestionSheet({
    required this.controller,
    required this.strings,
    required this.isDark,
    this.initialAnswer,
  });

  final LightInteractionsController controller;
  final AppStrings strings;
  final bool isDark;
  final String? initialAnswer;

  @override
  State<_DailyQuestionSheet> createState() => _DailyQuestionSheetState();
}

class _DailyQuestionSheetState extends State<_DailyQuestionSheet> {
  final TextEditingController _answerController = TextEditingController();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialAnswer;
    if (initial != null) {
      _answerController.text = initial;
      _answerController.selection = TextSelection.collapsed(
        offset: initial.length,
      );
    }
  }

  @override
  void dispose() {
    _answerController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final answer = _answerController.text.trim();
    if (answer.isEmpty) return;
    setState(() => _submitting = true);
    final outcome = await widget.controller.submitAnswer(answer);
    if (!mounted) return;
    setState(() => _submitting = false);
    final edited = widget.initialAnswer != null;
    switch (outcome) {
      case AnswerSubmitOutcome.submitted:
        _showSnack(
          edited
              ? widget.strings.answerEditSaved
              : widget.strings.answerSubmittedWaiting,
        );
      case AnswerSubmitOutcome.unlocked:
        _showSnack(widget.strings.answerUnlockedLabel);
      case AnswerSubmitOutcome.alreadyUnlocked:
        _showSnack(widget.strings.answerAlreadyUnlocked);
      case AnswerSubmitOutcome.notMember:
      case AnswerSubmitOutcome.failed:
        _showSnack(widget.strings.lightInteractionSaveFailed);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ShuoSnackBar.show(context, message: message);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuoTokens.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 22,
        right: 22,
        top: 18,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final question = widget.controller.question;
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: widget.isDark
                          ? tokens.surfaceSunken
                          : tokens.blush,
                      borderRadius: BorderRadius.circular(tokens.radiusXs),
                    ),
                  ),
                ),
                SizedBox(height: tokens.spaceLg),
                Text(
                  widget.strings.dailyQuestionTitle,
                  style: tokens.typography.cardTitle,
                ),
                SizedBox(height: tokens.spaceSm),
                if (question == null)
                  Text(widget.strings.questionLoadFailed)
                else ...[
                  Text(
                    question.prompt,
                    style: tokens.typography.body.copyWith(height: 1.5),
                  ),
                  SizedBox(height: tokens.spaceLg),
                  if (question.unlocked && widget.initialAnswer == null) ...[
                    _answerBlock(
                      tokens,
                      widget.strings.myAnswerPrefix,
                      question.myAnswer ?? '—',
                    ),
                    SizedBox(height: tokens.spaceSm),
                    _answerBlock(
                      tokens,
                      widget.strings.partnerAnswerPrefix,
                      question.partnerAnswer ?? '—',
                    ),
                  ] else if (question.hasAnswered &&
                      widget.initialAnswer == null) ...[
                    _answerBlock(
                      tokens,
                      widget.strings.myAnswerPrefix,
                      question.myAnswer ?? '—',
                    ),
                    SizedBox(height: tokens.spaceMd),
                    Text(
                      widget.strings.waitingPartnerAnswer,
                      style: tokens.typography.bodySmall,
                    ),
                  ] else ...[
                    TextField(
                      key: const ValueKey('question-answer-field'),
                      controller: _answerController,
                      maxLines: 4,
                      maxLength: 500,
                      decoration: InputDecoration(
                        hintText: widget.initialAnswer != null
                            ? widget.strings.editMyAnswer
                            : widget.strings.answerAction,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            tokens.radiusLg,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: tokens.spaceMd),
                    ShuoButton(
                      key: const ValueKey('question-submit-button'),
                      label: widget.initialAnswer != null
                          ? widget.strings.saveAnswerEdit
                          : widget.strings.answerAction,
                      variant: ShuoButtonVariant.primary,
                      loading: _submitting,
                      onPressed: _submitting ? null : _submit,
                    ),
                  ],
                ],
                SizedBox(height: tokens.spaceSm),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _answerBlock(ShuoTokens tokens, String label, String answer) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: widget.isDark
            ? tokens.surfaceSunken
            : tokens.roseMist.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(tokens.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: tokens.typography.caption,
          ),
          const SizedBox(height: 3),
          Text(
            answer,
            style: tokens.typography.bodySmall.copyWith(height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _QuestionHistorySheet extends StatelessWidget {
  const _QuestionHistorySheet({
    required this.strings,
    required this.isDark,
    required this.history,
    required this.onOpen,
    required this.onBrowse,
  });

  final AppStrings strings;
  final bool isDark;
  final List<DailyQuestion> history;
  final ValueChanged<DateTime> onOpen;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuoTokens.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              strings.historyAction,
              style: tokens.typography.cardTitle,
            ),
            SizedBox(height: tokens.spaceMd),
            if (history.isEmpty)
              Text(
                strings.historyEmpty,
                style: tokens.typography.bodySmall,
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: history.length,
                  separatorBuilder: (_, _) => const PageDivider(),
                  itemBuilder: (context, index) {
                    final item = history[index];
                    final date =
                        '${item.questionDate.year}.${item.questionDate.month.toString().padLeft(2, '0')}.${item.questionDate.day.toString().padLeft(2, '0')}';
                    return ShuoPressable(
                      semanticLabel: date,
                      minHeight: tokens.tapTarget,
                      borderRadius: BorderRadius.circular(tokens.radiusSm),
                      onTap: () {
                        Navigator.of(context).pop();
                        onOpen(item.questionDate);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '$date · ${item.prompt}',
                                    style: tokens.typography.bodySmall.copyWith(
                                      fontWeight: FontWeight.w600,
                                      height: 1.5,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: tokens.iconSm,
                                  color: isDark
                                      ? tokens.onDarkSoft
                                      : tokens.brown,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            if (item.unlocked) ...[
                              Text(
                                '${strings.myAnswerPrefix}：${item.myAnswer ?? '—'}',
                                style: tokens.typography.bodySmall,
                              ),
                              Text(
                                '${strings.partnerAnswerPrefix}：${item.partnerAnswer ?? '—'}',
                                style: tokens.typography.bodySmall.copyWith(
                                  color: isDark
                                      ? tokens.gold
                                      : tokens.roseDeep,
                                ),
                              ),
                            ] else
                              Text(
                                strings.waitingPartnerAnswer,
                                style: tokens.typography.bodySmall.copyWith(
                                  color: isDark
                                      ? tokens.onDarkSoft
                                      : tokens.brown,
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: ShuoButton(
                label: strings.historyBrowseByDate,
                icon: Icons.calendar_month_rounded,
                variant: ShuoButtonVariant.ghost,
                compact: true,
                onPressed: () {
                  Navigator.of(context).pop();
                  onBrowse();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
