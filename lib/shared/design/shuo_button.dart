import 'package:flutter/material.dart';

import 'shuo_pressable.dart';
import 'shuo_tokens.dart';

/// 烁悦纪 house button.
///
/// Replaces stock Material `FilledButton` / `OutlinedButton` / `TextButton` on
/// branded surfaces. Every variant reads its colours, radius, padding, motion
/// and minimum touch target from [ShuoTokens] and answers presses with the
/// house [ShuoPressable] (scale + sink, no ink ripple).
///
/// Variants:
/// - [ShuoButtonVariant.primary]   solid rose fill, cream label — one per view
/// - [ShuoButtonVariant.secondary] paper fill + blush hairline
/// - [ShuoButtonVariant.ghost]     no fill, rose label
/// - [ShuoButtonVariant.danger]    danger fill (destructive confirm)
///
/// States: enabled / pressed / disabled / loading. Loading keeps the button
/// width stable and blocks taps while showing a small spinner.
class ShuoButton extends StatelessWidget {
  const ShuoButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = ShuoButtonVariant.primary,
    this.icon,
    this.trailingIcon,
    this.loading = false,
    this.expand = false,
    this.semanticLabel,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final ShuoButtonVariant variant;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool loading;
  final bool expand;
  final String? semanticLabel;

  /// Compact keeps the 48dp hit target but reduces horizontal padding, for
  /// inline actions inside dense cards (list row actions, dialog footers).
  final bool compact;

  bool get _enabled => onPressed != null && !loading;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuoTokens.of(context);
    final palette = _ButtonPalette.resolve(tokens, variant);
    final textStyle = tokens.typography.interactiveLabel.copyWith(
      color: _enabled ? palette.label : palette.label.withValues(alpha: 0.45),
      fontSize: compact ? 12 : 13,
    );

    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading) ...[
          SizedBox(
            width: tokens.iconSm,
            height: tokens.iconSm,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              valueColor: AlwaysStoppedAnimation<Color>(palette.label),
            ),
          ),
          SizedBox(width: tokens.spaceSm),
        ] else if (icon != null) ...[
          Icon(icon, size: tokens.iconSm, color: palette.label),
          SizedBox(width: tokens.spaceSm),
        ],
        Flexible(
          child: Text(
            label,
            style: textStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        ),
        if (trailingIcon != null && !loading) ...[
          SizedBox(width: tokens.spaceSm),
          Icon(trailingIcon, size: tokens.iconSm, color: palette.label),
        ],
      ],
    );

    // The label lives here, so the inner text must not publish a second node:
    // without the exclusion every button is announced twice ("写答案, 写答案").
    // onTap has to move up with it, because the pressable's own semantics are
    // excluded along with the text.
    return Semantics(
      button: true,
      enabled: _enabled,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      onTap: _enabled ? onPressed : null,
      child: ShuoPressable(
        onTap: _enabled ? onPressed : null,
        enabled: _enabled,
        minHeight: tokens.tapTarget,
        borderRadius: BorderRadius.circular(palette.radius),
        scaleTo: 0.975,
        child: AnimatedContainer(
          duration: tokens.durationFast,
          curve: tokens.curveStandard,
          width: expand ? double.infinity : null,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? tokens.spaceMd : tokens.spaceXl,
            vertical: compact ? tokens.spaceSm : tokens.spaceMd,
          ),
          decoration: BoxDecoration(
            color: _enabled
                ? palette.fill
                : palette.fill.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(palette.radius),
            border: palette.border == null
                ? null
                : Border.fromBorderSide(
                    BorderSide(
                      color: _enabled
                          ? palette.border!
                          : palette.border!.withValues(alpha: 0.40),
                      width: tokens.borderDefault,
                    ),
                  ),
            boxShadow: _enabled && palette.fill.a > 0.5
                ? tokens.elevation1
                : null,
          ),
          child: content,
        ),
      ),
    );
  }
}

enum ShuoButtonVariant { primary, secondary, ghost, danger }

@immutable
class _ButtonPalette {
  const _ButtonPalette({
    required this.fill,
    required this.label,
    required this.border,
    required this.radius,
  });

  final Color fill;
  final Color label;
  final Color? border;
  final double radius;

  static _ButtonPalette resolve(ShuoTokens t, ShuoButtonVariant variant) {
    switch (variant) {
      case ShuoButtonVariant.primary:
        return _ButtonPalette(
          fill: t.roseDeep,
          label: t.onDark,
          border: null,
          radius: t.radiusPill,
        );
      case ShuoButtonVariant.secondary:
        return _ButtonPalette(
          fill: t.surface,
          label: t.roseInk,
          border: t.blush.withValues(alpha: 0.55),
          radius: t.radiusPill,
        );
      case ShuoButtonVariant.ghost:
        return _ButtonPalette(
          fill: Colors.transparent,
          label: t.rose,
          border: null,
          radius: t.radiusPill,
        );
      case ShuoButtonVariant.danger:
        return _ButtonPalette(
          fill: t.danger,
          label: t.onDark,
          border: null,
          radius: t.radiusPill,
        );
    }
  }
}
