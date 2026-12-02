import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import '../design/shuo_button.dart';

/// Shared page/state surfaces so every screen fails, waits and empties out the
/// same way.
///
/// The app already had a per-feature `journal_state_view` and a Home cover
/// placeholder; this file is the single contract the rest of the app should use
/// instead of one-off spinners. Nothing here introduces new colours or shapes:
/// every value comes from `AppTheme` so the cream-rose language is unchanged.
enum PageStateKind { loading, empty, error, offline, saving }

/// One key per state so widget tests (and the accessibility pass) can assert the
/// exact surface without depending on copy.
class PageStateKeys {
  const PageStateKeys._();

  static const Key loading = Key('page-state-loading');
  static const Key empty = Key('page-state-empty');
  static const Key error = Key('page-state-error');
  static const Key offline = Key('page-state-offline');
  static const Key saving = Key('page-state-saving');
  static const Key retry = Key('page-state-retry');
}

/// Retry affordance shared by the error/offline states.
class RetryAction extends StatelessWidget {
  const RetryAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.refresh_rounded,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return ShuoButton(
      key: PageStateKeys.retry,
      label: label,
      icon: icon,
      variant: ShuoButtonVariant.secondary,
      onPressed: onPressed,
    );
  }
}

class LoadingState extends StatelessWidget {
  const LoadingState({super.key, this.label, this.compact = false});

  final String? label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final indicator = SizedBox(
      width: compact ? 18 : 26,
      height: compact ? 18 : 26,
      child: const CircularProgressIndicator(strokeWidth: 2.2),
    );
    final text = label;
    if (text == null) {
      return Center(key: PageStateKeys.loading, child: indicator);
    }
    return Center(
      key: PageStateKeys.loading,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          indicator,
          const SizedBox(height: 12),
          Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Static, theme-aligned illustration slot: a soft circle with a glyph.
class _StateBadge extends StatelessWidget {
  const _StateBadge({required this.icon, this.tint});

  final IconData icon;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final color = tint ?? AppTheme.blush;
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: isDark ? 0.16 : 0.12),
      ),
      child: Icon(icon, size: 24, color: color),
    );
  }
}

class _StateScaffold extends StatelessWidget {
  const _StateScaffold({
    required this.stateKey,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.tint,
  });

  final Key stateKey;
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = message;
    return Center(
      key: stateKey,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StateBadge(icon: icon, tint: tint),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTheme.displaySerif.copyWith(
                fontSize: 16,
                height: 1.4,
                color: theme.colorScheme.onSurface,
              ),
            ),
            if (body != null) ...[
              const SizedBox(height: 6),
              Text(
                body,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  height: 1.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.auto_awesome_outlined,
    this.action,
  });

  final String title;
  final String? message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return _StateScaffold(
      stateKey: PageStateKeys.empty,
      icon: icon,
      title: title,
      message: message,
      action: action,
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.title,
    this.message,
    this.retryLabel,
    this.onRetry,
  });

  final String title;
  final String? message;
  final String? retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final label = retryLabel;
    return _StateScaffold(
      stateKey: PageStateKeys.error,
      icon: Icons.cloud_off_rounded,
      title: title,
      message: message,
      tint: AppTheme.berry,
      action: label == null ? null : RetryAction(label: label, onPressed: onRetry),
    );
  }
}

class OfflineState extends StatelessWidget {
  const OfflineState({
    super.key,
    required this.title,
    this.message,
    this.retryLabel,
    this.onRetry,
  });

  final String title;
  final String? message;
  final String? retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final label = retryLabel;
    return _StateScaffold(
      stateKey: PageStateKeys.offline,
      icon: Icons.wifi_off_rounded,
      title: title,
      message: message,
      tint: AppTheme.gold,
      action: label == null ? null : RetryAction(label: label, onPressed: onRetry),
    );
  }
}

/// Inline "we are writing to the server" strip. Used under a form so the button
/// can stay enabled-but-busy instead of freezing the screen.
class SavingState extends StatelessWidget {
  const SavingState({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      key: PageStateKeys.saving,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(
            strokeWidth: 1.8,
            color: AppTheme.blush.withValues(alpha: 0.9),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Chooses the right surface for a load result, so screens stop re-implementing
/// the same if/else ladder.
class PageStateView extends StatelessWidget {
  const PageStateView({
    super.key,
    required this.isLoading,
    required this.isEmpty,
    required this.errorMessage,
    required this.emptyTitle,
    required this.errorTitle,
    required this.retryLabel,
    required this.onRetry,
    this.offlineErrorMessage,
    this.offlineTitle,
    this.loadingLabel,
    this.emptyMessage,
    this.emptyAction,
    this.child,
  });

  final bool isLoading;
  final bool isEmpty;
  final String? errorMessage;
  final String? offlineErrorMessage;
  final String emptyTitle;
  final String? emptyMessage;
  final String? offlineTitle;
  final String errorTitle;
  final String retryLabel;
  final VoidCallback onRetry;
  final String? loadingLabel;
  final Widget? emptyAction;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final offline = offlineErrorMessage;
    if (offline != null) {
      return OfflineState(
        title: offlineTitle ?? errorTitle,
        message: offline,
        retryLabel: retryLabel,
        onRetry: onRetry,
      );
    }
    final error = errorMessage;
    if (error != null) {
      return ErrorState(
        title: errorTitle,
        message: error,
        retryLabel: retryLabel,
        onRetry: onRetry,
      );
    }
    if (isLoading) return LoadingState(label: loadingLabel);
    if (isEmpty) {
      return EmptyState(
        title: emptyTitle,
        message: emptyMessage,
        action: emptyAction,
      );
    }
    return child ?? const SizedBox.shrink();
  }
}
