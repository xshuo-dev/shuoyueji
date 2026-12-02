import 'package:flutter/material.dart';

import 'shuo_tokens.dart';

/// 烁悦纪 house empty state.
///
/// One layout for every "nothing here yet" surface: a soft rose medallion, a
/// serif title, a quiet supporting line and an optional action slot. Replaces
/// the four hand-written empty blocks that previously drifted apart across
/// Calendar, Plans & Notes and Us.
class ShuoEmptyState extends StatelessWidget {
  const ShuoEmptyState({
    super.key,
    required this.title,
    this.description,
    this.icon = Icons.local_florist_outlined,
    this.action,
    this.compact = false,
  });

  final String title;
  final String? description;
  final IconData icon;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = ShuoTokens.of(context);
    final medallion = compact ? 44.0 : 56.0;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: t.spaceLg,
        vertical: compact ? t.spaceLg : t.space2xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: medallion,
            height: medallion,
            decoration: BoxDecoration(
              color: t.roseMist.withValues(
                alpha: t.scheme == Brightness.dark ? 0.55 : 0.75,
              ),
              shape: BoxShape.circle,
              border: Border.all(
                color: t.blush.withValues(alpha: 0.45),
                width: t.borderDefault,
              ),
            ),
            child: Icon(
              icon,
              size: compact ? t.iconMd : t.iconLg,
              color: t.rose.withValues(alpha: 0.85),
            ),
          ),
          SizedBox(height: compact ? t.spaceMd : t.spaceLg),
          Text(
            title,
            textAlign: TextAlign.center,
            style: (compact
                    ? t.typography.noteTitle
                    : t.typography.section)
                .copyWith(color: t.ink),
          ),
          if (description != null) ...[
            SizedBox(height: t.spaceSm),
            Text(
              description!,
              textAlign: TextAlign.center,
              style: t.typography.bodySmall.copyWith(
                color: t.inkMute,
                height: 1.6,
              ),
            ),
          ],
          if (action != null) ...[
            SizedBox(height: t.spaceLg),
            action!,
          ],
        ],
      ),
    );
  }
}
