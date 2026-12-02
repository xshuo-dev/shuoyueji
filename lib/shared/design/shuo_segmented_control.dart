import 'package:flutter/material.dart';

import 'shuo_pressable.dart';
import 'shuo_tokens.dart';

/// 烁悦纪 house segmented control.
///
/// A sliding rose pill marks the active segment; the inactive labels stay in
/// muted ink. Every segment keeps a 48dp hit target and announces its selected
/// state through semantics, so it replaces both the stock [SegmentedButton] and
/// the hand-rolled toggle chips used across Plans & Notes and Calendar filters.
class ShuoSegmentedControl<T> extends StatelessWidget {
  const ShuoSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.expand = true,
    this.semanticLabel,
  });

  final List<ShuoSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool expand;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = ShuoTokens.of(context);

    return Semantics(
      label: semanticLabel,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: t.surfaceSunken,
          borderRadius: BorderRadius.circular(t.radiusPill),
          border: Border.all(
            color: t.hairline.withValues(alpha: 0.9),
            width: t.borderDefault,
          ),
        ),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          children: [
            for (final segment in segments)
              if (expand)
                Expanded(child: _segment(t, segment))
              else
                _segment(t, segment),
          ],
        ),
      ),
    );
  }

  Widget _segment(ShuoTokens t, ShuoSegment<T> segment) {
    final active = segment.value == selected;
    return KeyedSubtree(
      key: segment.segmentKey,
      child: ShuoPressable(
        onTap: active ? null : () => onChanged(segment.value),
        enabled: !active,
        minHeight: t.tapTarget,
        borderRadius: BorderRadius.circular(t.radiusPill),
        scaleTo: 0.97,
        semanticLabel: segment.semanticLabel ?? segment.label,
        child: AnimatedContainer(
          duration: t.durationBase,
          curve: t.curveStandard,
          padding: EdgeInsets.symmetric(
            horizontal: t.spaceMd,
            vertical: t.spaceSm,
          ),
          decoration: BoxDecoration(
            color: active ? t.roseDeep : Colors.transparent,
            borderRadius: BorderRadius.circular(t.radiusPill),
            boxShadow: active ? t.elevation1 : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (segment.icon != null) ...[
                Icon(
                  segment.icon,
                  size: t.iconSm,
                  color: active ? t.onDark : t.inkMute,
                ),
                SizedBox(width: t.spaceXs + 2),
              ],
              Flexible(
                child: Text(
                  segment.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.typography.interactiveLabel.copyWith(
                    color: active ? t.onDark : t.inkMute,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              if (segment.count != null) ...[
                SizedBox(width: t.spaceXs + 2),
                Text(
                  '${segment.count}',
                  style: t.typography.caption.copyWith(
                    color: active
                        ? t.onDark.withValues(alpha: 0.75)
                        : t.inkMute.withValues(alpha: 0.75),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

@immutable
class ShuoSegment<T> {
  const ShuoSegment({
    required this.value,
    required this.label,
    this.icon,
    this.count,
    this.semanticLabel,
    this.segmentKey,
  });

  final T value;
  final String label;
  final IconData? icon;
  final int? count;
  final String? semanticLabel;

  /// Optional stable key for the segment's pressable, so hosts and widget
  /// tests can address one segment directly.
  final Key? segmentKey;
}
