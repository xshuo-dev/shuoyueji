import 'package:flutter/material.dart';

import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/models/entry_comment.dart';
import '../../shared/design/shuo_button.dart';
import '../../shared/design/shuo_pressable.dart';
import '../../shared/design/shuo_text_field.dart';
import '../../shared/design/shuo_tokens.dart';
import '../../shared/utils/display_name.dart';

typedef CommentSubmitCallback =
    Future<void> Function({
      required String body,
      String? parentCommentId,
      String? replyToProfileId,
    });

typedef CommentDeleteCallback = Future<void> Function(EntryComment comment);

/// Inline comment area rendered inside an existing plan or note card.
///
/// Root comments are listed oldest-first; replies are flattened under their
/// root with an "A 回复 B" prefix instead of deep nesting.
class EntryCommentsSection extends StatefulWidget {
  const EntryCommentsSection({
    super.key,
    required this.entryOwnerId,
    required this.comments,
    required this.selfProfileId,
    required this.resolveAuthorName,
    required this.onSubmit,
    required this.onDelete,
    this.highlightCommentId,
    this.title,
    this.emptyText,
    this.locked = false,
    this.lockedText,
    this.hasMore = false,
    this.loadingMore = false,
    this.onLoadMore,
  });

  final String entryOwnerId;
  final List<EntryComment> comments;
  final String selfProfileId;
  final String Function(String profileId) resolveAuthorName;
  final CommentSubmitCallback onSubmit;
  final CommentDeleteCallback onDelete;

  /// A comment opened from a notification: expand the thread and scroll to it.
  final String? highlightCommentId;

  /// Optional copy for contexts other than plan/note cards, such as the daily
  /// question's 「我们的悄悄话」 section.
  final String? title;
  final String? emptyText;
  final bool locked;
  final String? lockedText;
  final bool hasMore;
  final bool loadingMore;
  final VoidCallback? onLoadMore;

  @override
  State<EntryCommentsSection> createState() => _EntryCommentsSectionState();
}

class _EntryCommentsSectionState extends State<EntryCommentsSection> {
  final TextEditingController _input = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  final GlobalKey _highlightKey = GlobalKey();
  final Set<String> _deleting = {};
  bool _expanded = false;
  bool _sending = false;
  bool _composerOpen = false;
  bool _highlightScrolled = false;
  String? _replyRootId;
  String? _replyToProfileId;
  String? _replyToName;

  @override
  void initState() {
    super.initState();
    if (widget.highlightCommentId != null) _expanded = true;
  }

  @override
  void didUpdateWidget(EntryCommentsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.highlightCommentId != oldWidget.highlightCommentId) {
      _expanded = widget.highlightCommentId != null || _expanded;
      _highlightScrolled = false;
    }
  }

  void _scheduleHighlightScroll() {
    final id = widget.highlightCommentId;
    if (id == null || _highlightScrolled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _highlightScrolled) return;
      final target = _highlightKey.currentContext;
      if (target == null) return;
      _highlightScrolled = true;
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        alignment: 0.45,
      );
    });
  }

  @override
  void dispose() {
    _input.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _openComposer() {
    setState(() => _composerOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _inputFocus.requestFocus();
    });
  }

  List<EntryComment> get _liveComments =>
      widget.comments.where((comment) => !comment.isDeleted).toList();

  bool _hasLiveReplies(String rootId) {
    return widget.comments.any(
      (comment) => comment.parentCommentId == rootId && !comment.isDeleted,
    );
  }

  List<EntryComment> get _roots {
    final roots =
        widget.comments
            .where(
              (comment) =>
                  !comment.isReply &&
                  (!comment.isDeleted || _hasLiveReplies(comment.id)),
            )
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return roots;
  }

  List<EntryComment> _repliesOf(String rootId) {
    return widget.comments
        .where(
          (comment) => comment.parentCommentId == rootId && !comment.isDeleted,
        )
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  bool _canDelete(EntryComment comment) {
    return comment.authorProfileId == widget.selfProfileId ||
        widget.entryOwnerId == widget.selfProfileId;
  }

  void _startReply(EntryComment comment) {
    setState(() {
      _composerOpen = true;
      _replyRootId = comment.parentCommentId ?? comment.id;
      _replyToProfileId = comment.authorProfileId;
      _replyToName = widget.resolveAuthorName(comment.authorProfileId);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _inputFocus.requestFocus();
    });
  }

  void _cancelReply() {
    setState(() {
      _replyRootId = null;
      _replyToProfileId = null;
      _replyToName = null;
    });
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    if (body.isEmpty || _sending) return;
    FocusScope.of(context).unfocus();
    setState(() => _sending = true);
    try {
      await widget.onSubmit(
        body: body,
        parentCommentId: _replyRootId,
        replyToProfileId: _replyRootId == null ? null : _replyToProfileId,
      );
      _input.clear();
      if (mounted) {
        setState(() {
          _composerOpen = false;
          _replyRootId = null;
          _replyToProfileId = null;
          _replyToName = null;
        });
      }
    } catch (error) {
      debugPrint('[Comments] send failed: $error');
      if (mounted) {
        final strings = AppStrings.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${strings.commentFailed}\n${_errorDetail(error)}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _confirmDelete(EntryComment comment) async {
    if (_deleting.contains(comment.id)) return;
    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(strings.commentDeleteTitle),
        content: Text(strings.commentDeleteBody),
        actions: [
          ShuoButton(
            variant: ShuoButtonVariant.ghost,
            onPressed: () => Navigator.of(dialogContext).pop(false),
            label: strings.cancelAction,
          ),
          ShuoButton(
            variant: ShuoButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            label: strings.deleteAction,
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting.add(comment.id));
    try {
      await widget.onDelete(comment);
    } catch (error) {
      debugPrint('[Comments] delete failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${strings.commentDeleteFailed}\n${_errorDetail(error)}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _deleting.remove(comment.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final strings = AppStrings.of(context);
    final roots = _roots;
    final liveComments = _liveComments;
    final showExpand = roots.length > 3;
    final visibleRoots = _expanded || !showExpand
        ? roots
        : roots.sublist(roots.length - 3);

    return Container(
      margin: const EdgeInsets.only(top: 13),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.035)
            : AppTheme.blushMist.withValues(alpha: 0.26),
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : AppTheme.blush.withValues(alpha: 0.28),
          width: 0.7,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.chat_bubble_outline_rounded,
                size: 14,
                color: isDark ? AppTheme.goldSoft : AppTheme.roseDeep,
              ),
              const SizedBox(width: 6),
              Semantics(
                container: true,
                header: true,
                child: Text(
                  '${widget.title ?? strings.commentsTitle} ${liveComments.length}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppTheme.warmWhite90 : AppTheme.roseInk,
                  ),
                ),
              ),
              const Spacer(),
              if (!widget.locked && !_composerOpen && _replyRootId == null)
                ShuoPressable(
                  onTap: _openComposer,
                  semanticLabel: strings.commentWriteAction,
                  minHeight: 48,
                  borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                  child: Text(
                    strings.commentWriteAction,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
                    ),
                  ),
                ),
              if (showExpand)
                ShuoPressable(
                  onTap: () => setState(() => _expanded = !_expanded),
                  semanticLabel: _expanded
                      ? strings.commentsCollapse
                      : strings.commentsShowAll(liveComments.length),
                  minHeight: 48,
                  borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                  child: Text(
                    _expanded
                        ? strings.commentsCollapse
                        : strings.commentsShowAll(liveComments.length),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
                    ),
                  ),
                ),
            ],
          ),
          if (widget.locked)
            Padding(
              padding: const EdgeInsets.only(top: 9, bottom: 3),
              child: Row(
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 13,
                    color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Semantics(
                      container: true,
                      child: Text(
                        widget.lockedText ?? strings.dailyQaCommentsLocked,
                        style: theme.textTheme.bodySmall?.copyWith(
                          height: 1.45,
                          color: isDark
                              ? AppTheme.warmWhite60
                              : AppTheme.warmGray600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (roots.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 2),
              child: Semantics(
                container: true,
                child: Text(
                  widget.emptyText ?? strings.commentsEmpty,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? AppTheme.warmWhite60 : AppTheme.warmGray600,
                  ),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                children: [
                  for (final root in visibleRoots) ...[
                    _commentRow(
                      theme: theme,
                      isDark: isDark,
                      comment: root,
                      isReply: false,
                    ),
                    for (final reply in _repliesOf(root.id))
                      _commentRow(
                        theme: theme,
                        isDark: isDark,
                        comment: reply,
                        isReply: true,
                        targetName: widget.resolveAuthorName(
                          reply.replyToProfileId ?? root.authorProfileId,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          if (!widget.locked && (_composerOpen || _replyRootId != null)) ...[
            const SizedBox(height: 8),
            if (_replyRootId != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        strings.commentReplyBanner(_replyToName ?? ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                          color: isDark
                              ? AppTheme.champagne
                              : AppTheme.roseDeep,
                        ),
                      ),
                    ),
                    ShuoPressable(
                      onTap: _cancelReply,
                      semanticLabel: strings.cancelAction,
                      minHeight: 40,
                      minWidth: 40,
                      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: Icon(
                          Icons.close_rounded,
                          size: 15,
                          color: isDark
                              ? AppTheme.warmWhite60
                              : AppTheme.warmGray600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: ShuoTextField(
                    controller: _input,
                    focusNode: _inputFocus,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 1000,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    hintText: _replyRootId == null
                        ? strings.commentHint
                        : strings.commentReplyBanner(_replyToName ?? ''),
                  ),
                ),
                const SizedBox(width: 7),
                ShuoButton(
                  variant: ShuoButtonVariant.primary,
                  loading: _sending,
                  onPressed: _sending ? null : _send,
                  label: strings.commentSend,
                ),
              ],
            ),
          ],
          if (!widget.locked && widget.hasMore)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Center(
                child: ShuoButton(
                  variant: ShuoButtonVariant.ghost,
                  loading: widget.loadingMore,
                  onPressed: widget.loadingMore ? null : widget.onLoadMore,
                  label: strings.dailyQaCommentsLoadMore,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _deletedCommentRow({
    required ThemeData theme,
    required bool isDark,
    required EntryComment comment,
    required bool isReply,
  }) {
    final strings = AppStrings.of(context);
    final highlighted = widget.highlightCommentId == comment.id;
    _scheduleHighlightScroll();
    return Container(
      key: highlighted ? _highlightKey : null,
      margin: const EdgeInsets.only(bottom: 2),
      padding: EdgeInsets.only(left: isReply ? 22 : 0, top: isReply ? 5 : 7),
      decoration: highlighted
          ? BoxDecoration(
              color: AppTheme.blushMist.withValues(alpha: isDark ? 0.14 : 0.5),
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            )
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: isReply ? 20 : 24,
            height: isReply ? 20 : 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : AppTheme.blushMist.withValues(alpha: 0.65),
            ),
            child: Icon(
              Icons.remove_rounded,
              size: 12,
              color: isDark ? AppTheme.warmWhite60 : AppTheme.warmGray600,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      strings.commentDeletedPlaceholder,
                      style: ShuoTokens.of(context).typography.commentBody
                          .copyWith(
                            fontStyle: FontStyle.italic,
                            color: isDark
                                ? AppTheme.warmWhite60
                                : AppTheme.warmGray600,
                          ),
                    ),
                  ),
                  Text(
                    _commentTime(comment.createdAt),
                    style: ShuoTokens.of(context).typography.caption.copyWith(
                      color: isDark
                          ? AppTheme.warmWhite60
                          : AppTheme.warmGray600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _commentRow({
    required ThemeData theme,
    required bool isDark,
    required EntryComment comment,
    required bool isReply,
    String? targetName,
  }) {
    if (comment.isDeleted) {
      return _deletedCommentRow(
        theme: theme,
        isDark: isDark,
        comment: comment,
        isReply: isReply,
      );
    }
    final strings = AppStrings.of(context);
    final name = widget.resolveAuthorName(comment.authorProfileId);
    final deleting = _deleting.contains(comment.id);
    final highlighted = widget.highlightCommentId == comment.id;
    _scheduleHighlightScroll();
    return Container(
      key: highlighted ? _highlightKey : null,
      margin: const EdgeInsets.only(bottom: 2),
      padding: EdgeInsets.only(left: isReply ? 22 : 0, top: isReply ? 5 : 7),
      decoration: highlighted
          ? BoxDecoration(
              color: AppTheme.blushMist.withValues(alpha: isDark ? 0.14 : 0.5),
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            )
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: isReply ? 20 : 24,
            height: isReply ? 20 : 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark
                  ? AppTheme.rose.withValues(alpha: 0.18)
                  : AppTheme.blushMist,
              border: Border.all(
                color: AppTheme.blush.withValues(alpha: isDark ? 0.25 : 0.5),
                width: 0.7,
              ),
            ),
            child: Text(
              displayInitial(name, fallback: '·'),
              style: ShuoTokens.of(context).typography.caption.copyWith(
                fontWeight: FontWeight.w700,
                color: isDark ? AppTheme.warmWhite90 : AppTheme.roseInk,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ShuoTokens.of(context).typography.commentName,
                      ),
                    ),
                    if (isReply && targetName != null)
                      Flexible(
                        child: Text(
                          ' 回复 $targetName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ShuoTokens.of(context).typography.caption
                              .copyWith(
                                color: isDark
                                    ? AppTheme.warmWhite60
                                    : AppTheme.warmGray600,
                              ),
                        ),
                      ),
                    const Spacer(),
                    Text(
                      _commentTime(comment.createdAt),
                      style: ShuoTokens.of(context).typography.caption.copyWith(
                        color: isDark
                            ? AppTheme.warmWhite60
                            : AppTheme.warmGray600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  comment.body,
                  style: ShuoTokens.of(context).typography.commentBody,
                ),
                if (!widget.locked)
                  Row(
                    children: [
                      ShuoPressable(
                        onTap: () => _startReply(comment),
                        semanticLabel: strings.commentReplyAction,
                        minHeight: 48,
                        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Text(
                            strings.commentReplyAction,
                            style: ShuoTokens.of(context)
                                .typography
                                .interactiveLabel
                                .copyWith(
                                  color: isDark
                                      ? AppTheme.champagne
                                      : AppTheme.roseDeep,
                                ),
                          ),
                        ),
                      ),
                      if (_canDelete(comment)) ...[
                        const SizedBox(width: 4),
                        ShuoPressable(
                          onTap: deleting
                              ? null
                              : () => _confirmDelete(comment),
                          semanticLabel: strings.deleteAction,
                          minHeight: 48,
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusSm,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            child: Text(
                              deleting ? '…' : strings.deleteAction,
                              style: ShuoTokens.of(context)
                                  .typography
                                  .interactiveLabel
                                  .copyWith(
                                    color: isDark
                                        ? AppTheme.warmWhite60
                                        : AppTheme.warmGray600,
                                  ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _commentTime(DateTime time) {
    final local = time.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(local.month)}.${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  String _errorDetail(Object error) {
    final text = error.toString().replaceAll('\n', ' ').trim();
    if (text.isEmpty) return 'unknown';
    return text.length <= 160 ? text : '${text.substring(0, 160)}…';
  }
}
