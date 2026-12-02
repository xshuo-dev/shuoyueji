import 'package:flutter/material.dart';

import 'shuo_tokens.dart';

/// 烁悦纪 tooltip: house paper bubble instead of the stock dark Material pill.
///
/// Long-press and hover both work, the message is announced for screen readers
/// and the bubble honours the reduce-motion setting. Use it wherever a control
/// is icon-only so the affordance never depends on the tooltip alone (the icon
/// still needs a semantic label).
class ShuoTooltip extends StatelessWidget {
  const ShuoTooltip({
    super.key,
    required this.message,
    required this.child,
    this.preferBelow = true,
  });

  final String message;
  final Widget child;
  final bool preferBelow;

  @override
  Widget build(BuildContext context) {
    final t = ShuoTokens.of(context);
    final isDark = t.scheme == Brightness.dark;
    return Tooltip(
      message: message,
      preferBelow: preferBelow,
      waitDuration: const Duration(milliseconds: 420),
      verticalOffset: 18,
      textStyle: t.typography.caption.copyWith(
        fontSize: 11.5,
        height: 1.25,
        color: isDark ? t.onDark : t.ink,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: isDark
            ? t.nightElevated.withValues(alpha: 0.97)
            : t.surface.withValues(alpha: 0.99),
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(
          color: isDark ? t.nightHairline : t.hairline,
          width: t.borderDefault,
        ),
        boxShadow: isDark ? t.elevation1 : t.elevation2,
      ),
      child: child,
    );
  }
}
