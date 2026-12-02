import 'package:flutter/material.dart';

import 'shuo_button.dart';
import 'shuo_tokens.dart';

/// 烁悦纪 snack bar: paper strip that floats above the tab bar.
///
/// Replaces the stock dark [SnackBar] so confirmations read as house paper
/// instead of Material chrome. Callers keep the same
/// `ScaffoldMessenger.of(context).showSnackBar` call site by using
/// [ShuoSnackBar.show].
class ShuoSnackBar {
  const ShuoSnackBar._();

  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason> show(
    BuildContext context, {
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
    bool isError = false,
  }) {
    final t = ShuoTokens.of(context);
    final isDark = t.scheme == Brightness.dark;
    final accent = isError ? t.danger : t.roseInk;
    return ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: Colors.transparent,
        padding: EdgeInsets.zero,
        margin: EdgeInsets.symmetric(horizontal: t.gutter, vertical: 10),
        duration: const Duration(seconds: 3),
        content: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          decoration: BoxDecoration(
            color: isDark
                ? t.nightElevated.withValues(alpha: 0.98)
                : t.surface.withValues(alpha: 0.99),
            borderRadius: BorderRadius.circular(t.radiusLg),
            border: Border.all(
              color: isDark
                  ? t.nightHairline
                  : accent.withValues(alpha: 0.22),
              width: t.borderDefault,
            ),
            boxShadow: isDark ? t.elevation2 : t.elevation3,
          ),
          child: Row(
            children: [
              Icon(
                isError ? Icons.error_outline_rounded : Icons.check_rounded,
                size: t.iconMd,
                color: accent,
              ),
              SizedBox(width: t.spaceSm),
              Expanded(
                child: Text(
                  message,
                  style: t.typography.bodySmall.copyWith(
                    fontSize: 13,
                    height: 1.35,
                    color: isDark ? t.onDark : t.ink,
                  ),
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                SizedBox(width: t.spaceSm),
                ShuoButton(
                  label: actionLabel,
                  onPressed: onAction,
                  variant: ShuoButtonVariant.ghost,
                  compact: true,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
