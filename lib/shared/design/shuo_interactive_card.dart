import 'package:flutter/material.dart';

import 'shuo_pressable.dart';
import 'shuo_tokens.dart';

/// UI 2.2 branded interactive surface.
///
/// Opaque paper, a hairline, one soft shadow and a restrained rose accent. It
/// keeps a full 48dp hit area and uses the house scale/sink response instead of
/// a Material ripple. Suitable for quick actions, status cards and module tiles.
class ShuoInteractiveCard extends StatelessWidget {
  const ShuoInteractiveCard({
    super.key,
    required this.child,
    this.onTap,
    this.semanticLabel,
    this.padding,
    this.margin,
    this.radius,
    this.accent,
    this.selected = false,
    this.enabled = true,
    this.minHeight = 48,
  });

  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? radius;
  final Color? accent;
  final bool selected;
  final bool enabled;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuoTokens.of(context);
    final isDark = tokens.scheme == Brightness.dark;
    final effectiveRadius = radius ?? tokens.radiusLg;
    final effectiveAccent = accent ?? tokens.roseDeep;

    final surface = AnimatedContainer(
      duration: tokens.durationBase,
      curve: tokens.curveStandard,
      decoration: BoxDecoration(
        color: selected
            ? (isDark ? tokens.roseMist : tokens.roseMist.withValues(alpha: 0.72))
            : (isDark ? tokens.nightElevated : tokens.surface),
        borderRadius: BorderRadius.circular(effectiveRadius),
        border: Border.all(
          color: selected
              ? effectiveAccent.withValues(alpha: isDark ? 0.58 : 0.46)
              : (isDark ? tokens.nightHairline : tokens.blush.withValues(alpha: 0.42)),
          width: selected ? 1.0 : 0.8,
        ),
        boxShadow: isDark ? null : tokens.shadowCard,
      ),
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                width: 3,
                decoration: BoxDecoration(
                  color: effectiveAccent.withValues(
                    alpha: selected ? 0.82 : (onTap == null ? 0.0 : 0.26),
                  ),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(effectiveRadius),
                    bottomLeft: Radius.circular(effectiveRadius),
                  ),
                ),
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: Padding(
              padding: padding ?? EdgeInsets.all(tokens.cardPadding),
              child: child,
            ),
          ),
        ],
      ),
    );

    final content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: surface,
    );
    if (onTap == null) return content;
    return ShuoPressable(
      onTap: enabled ? onTap : null,
      enabled: enabled,
      semanticLabel: semanticLabel,
      minHeight: minHeight,
      borderRadius: BorderRadius.circular(effectiveRadius),
      child: content,
    );
  }
}
