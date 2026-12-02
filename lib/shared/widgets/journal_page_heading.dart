import 'package:flutter/material.dart';
import '../../app/app_theme.dart';

class JournalPageHeading extends StatelessWidget {
  const JournalPageHeading({
    super.key,
    required this.title,
    required this.subtitle,
    this.actions = const [],
    this.padding = const EdgeInsets.symmetric(vertical: 6),
    this.onDarkBackground = false,
    this.titleFontSize = 30,
  });
  final String title;
  final String subtitle;
  final List<Widget> actions;
  final EdgeInsetsGeometry padding;
  final bool onDarkBackground;

  /// Masthead titles that share their row with two 48dp actions need a step
  /// down in size, otherwise the last character orphans onto its own line.
  final double titleFontSize;

  @override
  Widget build(BuildContext context) {
    final dark =
        onDarkBackground || Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: AppTheme.displaySerif.copyWith(
                    fontSize: titleFontSize,
                    height: 1.3,
                    letterSpacing: -0.2,
                    color: dark ? AppTheme.warmWhite90 : AppTheme.ink,
                  ),
                ),
              ),
              ...actions,
            ],
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 13,
              height: 1.45,
              color: dark ? AppTheme.warmWhite60 : AppTheme.subtitleInk,
            ),
          ),
        ],
      ),
    );
  }
}
