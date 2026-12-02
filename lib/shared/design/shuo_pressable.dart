import 'package:flutter/material.dart';

import 'shuo_tokens.dart';

/// 烁悦纪 house pressable.
///
/// Replaces Material ink ripples on branded surfaces: a press sinks and
/// scales the target slightly, keeps the hit area at least 48dp, preserves
/// semantics (button + label) and supports keyboard focus. No splash.
class ShuoPressable extends StatefulWidget {
  const ShuoPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.semanticLabel,
    this.enabled = true,
    this.minWidth,
    this.minHeight = 48,
    this.scaleTo = 0.97,
    this.sinkImage = const Offset(0, 1),
    this.borderRadius,
    this.focusColor,
    this.cursor = SystemMouseCursors.click,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final String? semanticLabel;
  final bool enabled;
  final double? minWidth;
  final double minHeight;
  final double scaleTo;
  final Offset sinkImage;
  final BorderRadius? borderRadius;
  final Color? focusColor;
  final MouseCursor cursor;

  bool get _interactive =>
      enabled &&
      (onTap != null || onLongPress != null || onSecondaryTap != null);

  @override
  State<ShuoPressable> createState() => _ShuoPressableState();
}

class _ShuoPressableState extends State<ShuoPressable> {
  bool _pressed = false;
  bool _focused = false;

  void _setPressed(bool value) {
    if (!widget._interactive || _pressed == value) return;
    setState(() => _pressed = value);
  }

  void _setFocused(bool value) {
    if (_focused == value) return;
    setState(() => _focused = value);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuoTokens.of(context);
    final radius =
        widget.borderRadius ?? BorderRadius.circular(tokens.radiusLg + 2);
    final interactive = widget._interactive;

    Widget content = AnimatedScale(
      scale: _pressed ? widget.scaleTo : 1.0,
      duration: tokens.durationFast,
      curve: tokens.curveStandard,
      child: AnimatedSlide(
        offset: _pressed
            ? Offset(widget.sinkImage.dx / 100, widget.sinkImage.dy / 100)
            : Offset.zero,
        duration: tokens.durationFast,
        curve: tokens.curveStandard,
        child: widget.child,
      ),
    );

    if (_focused && interactive) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: widget.focusColor ?? tokens.roseDeep,
            width: 1.4,
          ),
        ),
        child: content,
      );
    }

    content = MouseRegion(
      cursor: interactive ? widget.cursor : SystemMouseCursors.basic,
      child: content,
    );

    content = GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) => _setPressed(false),
      onTap: interactive ? widget.onTap : null,
      onLongPress: interactive ? widget.onLongPress : null,
      onSecondaryTap: interactive ? widget.onSecondaryTap : null,
      child: content,
    );

    content = FocusableActionDetector(
      enabled: interactive,
      onShowFocusHighlight: _setFocused,
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            if (interactive) widget.onTap?.call();
            return null;
          },
        ),
      },
      child: content,
    );

    // When an explicit label is supplied it replaces the child's own text for
    // assistive tech. Without this exclusion the node exposes both, and screen
    // readers announce every tile twice ("写随记, 写随记").
    final described = widget.semanticLabel == null
        ? content
        : ExcludeSemantics(child: content);

    return Semantics(
      button: interactive,
      enabled: interactive,
      label: widget.semanticLabel,
      onTap: interactive ? widget.onTap : null,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: widget.minWidth ?? 0,
          minHeight: widget.minHeight,
        ),
        child: described,
      ),
    );
  }
}