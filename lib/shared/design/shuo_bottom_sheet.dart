import 'package:flutter/material.dart';

import 'shuo_tokens.dart';

/// 烁悦纪 bottom sheet frame: paper panel with a house grab handle.
///
/// The sheet keeps the Material modal route (drag-to-dismiss, focus trap,
/// barrier semantics) and only replaces the surface so every sheet in the app
/// reads as the same piece of paper.
class ShuoBottomSheet extends StatelessWidget {
  const ShuoBottomSheet({
    super.key,
    required this.child,
    this.title,
    this.padding,
    this.showHandle = true,
  });

  final Widget child;
  final String? title;
  final EdgeInsetsGeometry? padding;
  final bool showHandle;

  /// Present [builder] inside a house-styled modal sheet.
  static Future<T?> show<T>(
    BuildContext context, {
    required WidgetBuilder builder,
    bool isScrollControlled = true,
    bool useSafeArea = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.32),
      builder: builder,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ShuoTokens.of(context);
    final isDark = t.scheme == Brightness.dark;
    final resolvedPadding =
        padding ?? EdgeInsets.fromLTRB(t.gutter, 6, t.gutter, t.spaceLg);

    return Container(
      decoration: BoxDecoration(
        color: isDark ? t.nightElevated : t.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(t.radiusXl + 4),
        ),
        border: Border(
          top: BorderSide(
            color: isDark ? t.nightHairline : t.hairline,
            width: t.borderDefault,
          ),
        ),
        boxShadow: isDark ? t.elevation2 : t.elevation3,
      ),
      child: Padding(
        padding: resolvedPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showHandle)
              Center(
                child: Container(
                  width: 34,
                  height: 4,
                  margin: const EdgeInsets.only(top: 6, bottom: 10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? t.nightHairline
                        : t.blush.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(t.radiusPill),
                  ),
                ),
              ),
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: t.typography.cardTitle.copyWith(
                    fontSize: 16,
                    color: isDark ? t.onDark : t.ink,
                  ),
                ),
              ),
            Flexible(child: child),
          ],
        ),
      ),
    );
  }
}
