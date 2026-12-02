import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import '../design/shuo_button.dart';
import 'journal_empty_illustration.dart';

enum JournalStateKind { loading, empty, error }

class JournalStateView extends StatefulWidget {
  const JournalStateView.loading({
    super.key,
    required this.title,
    this.message,
    this.compact = false,
  }) : kind = JournalStateKind.loading,
       icon = null,
       actionLabel = null,
       onAction = null;

  const JournalStateView.empty({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.favorite_border_rounded,
    String? actionLabel,
    FutureOr<void> Function()? onAction,
    this.compact = false,
  }) : kind = JournalStateKind.empty,
       actionLabel = actionLabel,
       onAction = onAction,
       assert((actionLabel == null) == (onAction == null));

  const JournalStateView.error({
    super.key,
    required this.title,
    this.message,
    String? retryLabel,
    FutureOr<void> Function()? onRetry,
    this.compact = false,
  }) : kind = JournalStateKind.error,
       icon = Icons.error_outline_rounded,
       actionLabel = retryLabel,
       onAction = onRetry,
       assert((retryLabel == null) == (onRetry == null));

  final JournalStateKind kind;
  final String title;
  final String? message;
  final IconData? icon;
  final String? actionLabel;
  final FutureOr<void> Function()? onAction;
  final bool compact;

  @override
  State<JournalStateView> createState() => _JournalStateViewState();
}

class _JournalStateViewState extends State<JournalStateView> {
  bool _actionPending = false;

  Future<void> _runAction() async {
    final action = widget.onAction;
    if (action == null || _actionPending) return;
    setState(() => _actionPending = true);
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() => _actionPending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasAction = widget.actionLabel != null && widget.onAction != null;

    if (widget.compact) {
      return _buildCompact(theme, hasAction);
    }

    return Semantics(
      container: true,
      liveRegion: widget.kind != JournalStateKind.empty,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(child: _buildVisual(theme)),
                const SizedBox(height: 18),
                Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  style: AppTheme.displaySerif.copyWith(
                    fontSize: 20,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
                if (widget.message != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    widget.message!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13.5,
                      height: 1.55,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                if (hasAction) ...[
                  const SizedBox(height: 22),
                  ShuoButton(
                    key: const ValueKey('journal-state-primary-action'),
                    label: widget.actionLabel!,
                    expand: true,
                    loading: _actionPending,
                    onPressed: _actionPending ? null : _runAction,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompact(ThemeData theme, bool hasAction) {
    final colors = theme.colorScheme;
    final isError = widget.kind == JournalStateKind.error;

    return Semantics(
      container: true,
      liveRegion: widget.kind != JournalStateKind.empty,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isError
                      ? colors.errorContainer
                      : colors.primary.withValues(alpha: 0.09),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: isError
                      ? Icon(
                          widget.icon ?? Icons.error_outline_rounded,
                          size: 20,
                          color: colors.onErrorContainer,
                        )
                      : _buildCompactGlyph(theme),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: AppTheme.displaySerif.copyWith(
                        fontSize: 15.5,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                    if (widget.message != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        widget.message!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12.5,
                          height: 1.45,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (hasAction) ...[
                const SizedBox(width: 8),
                ShuoButton(
                  key: const ValueKey('journal-state-primary-action'),
                  label: widget.actionLabel!,
                  variant: ShuoButtonVariant.ghost,
                  compact: true,
                  loading: _actionPending,
                  onPressed: _actionPending ? null : _runAction,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompactGlyph(ThemeData theme) {
    if (widget.kind == JournalStateKind.empty) {
      return Icon(
        widget.icon ?? Icons.favorite_border_rounded,
        size: 19,
        color: theme.colorScheme.primary,
      );
    }
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      return Icon(
        Icons.hourglass_bottom_rounded,
        size: 18,
        color: theme.colorScheme.primary,
      );
    }
    return SizedBox(
      width: 16,
      height: 16,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        color: theme.colorScheme.primary,
      ),
    );
  }

  Widget _buildVisual(ThemeData theme) {
    if (widget.kind == JournalStateKind.empty) {
      return JournalEmptyIllustration(
        icon: widget.icon ?? Icons.favorite_border_rounded,
      );
    }

    final colors = theme.colorScheme;
    final isError = widget.kind == JournalStateKind.error;
    final background = isError
        ? colors.errorContainer
        : colors.primary.withValues(alpha: 0.09);
    final border = isError
        ? colors.error.withValues(alpha: 0.28)
        : colors.primary.withValues(alpha: 0.26);
    final foreground = isError ? colors.onErrorContainer : colors.primary;

    return SizedBox(
      width: 156,
      height: 124,
      child: Center(
        child: Container(
          width: 78,
          height: 78,
          decoration: BoxDecoration(
            color: background,
            shape: BoxShape.circle,
            border: Border.all(color: border, width: 0.9),
          ),
          child: Center(
            child: isError
                ? Icon(
                    widget.icon ?? Icons.error_outline_rounded,
                    size: 32,
                    color: foreground,
                  )
                : _buildLoadingGlyph(theme),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingGlyph(ThemeData theme) {
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      return Icon(
        Icons.hourglass_bottom_rounded,
        size: 30,
        color: theme.colorScheme.primary,
      );
    }
    return SizedBox(
      width: 22,
      height: 22,
      child: CircularProgressIndicator(
        strokeWidth: 2.2,
        color: theme.colorScheme.primary,
      ),
    );
  }
}
