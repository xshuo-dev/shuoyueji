import 'package:flutter/material.dart';

import 'shuo_pressable.dart';
import 'shuo_tokens.dart';

/// 烁悦纪 house switch.
///
/// Replaces the stock Material [Switch] on branded surfaces. The track is a
/// rose capsule when on and a sunken hairline capsule when off; the thumb is a
/// soft paper disc with a small shadow. Taps answer with the house pressable
/// and the hit target is always at least 48dp tall.
class ShuoSwitch extends StatelessWidget {
  const ShuoSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
    this.enabled = true,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;
  final bool enabled;

  bool get _interactive => enabled && onChanged != null;

  @override
  Widget build(BuildContext context) {
    final t = ShuoTokens.of(context);
    final trackWidth = 46.0;
    final trackHeight = 26.0;
    final thumb = 20.0;

    return Semantics(
      toggled: value,
      enabled: _interactive,
      label: semanticLabel,
      child: ShuoPressable(
        onTap: _interactive ? () => onChanged!(!value) : null,
        enabled: _interactive,
        minHeight: t.tapTarget,
        minWidth: t.tapTarget,
        borderRadius: BorderRadius.circular(t.radiusPill),
        scaleTo: 0.96,
        child: Center(
          child: AnimatedContainer(
            duration: t.durationBase,
            curve: t.curveStandard,
            width: trackWidth,
            height: trackHeight,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: !_interactive
                  ? t.surfaceSunken
                  : value
                  ? t.roseDeep
                  : t.surfaceSunken,
              borderRadius: BorderRadius.circular(t.radiusPill),
              border: value
                  ? null
                  : Border.all(
                      color: t.hairlineStrong.withValues(alpha: 0.8),
                      width: t.borderDefault,
                    ),
            ),
            child: AnimatedAlign(
              duration: t.durationBase,
              curve: t.curveStandard,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: thumb,
                height: thumb,
                decoration: BoxDecoration(
                  color: _interactive ? t.surface : t.surfaceMuted,
                  shape: BoxShape.circle,
                  boxShadow: value ? t.elevation1 : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
