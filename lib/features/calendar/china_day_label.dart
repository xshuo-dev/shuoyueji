import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import 'china_calendar.dart';

/// The small secondary line under a calendar day number.
///
/// Shows the statutory holiday, a solar term, the lunar month on its first
/// day, or the lunar date, in that order of precedence. Kept as its own widget
/// so the colour rules and priority can be tested without the whole calendar.
class ChinaDayLabel extends StatelessWidget {
  const ChinaDayLabel({
    super.key,
    required this.day,
    required this.isDark,
    this.selected = false,
    this.faded = false,
  });

  static const double _baseFontSize = 8.5;
  static const double _maxFontSize = 11.5;

  final ChinaCalendarDay day;
  final bool isDark;
  final bool selected;

  /// Out-of-month cells sit at the edge of the grid and read lighter.
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final label = day.gridLabel;
    final fontSize = MediaQuery.textScalerOf(
      context,
    ).scale(_baseFontSize).clamp(_baseFontSize, _maxFontSize);
    // The line box must follow the scaled glyphs or ascenders/descenders get
    // clipped inside the fixed-height cell.
    final lineHeight = (fontSize * 1.3).clamp(11.0, 15.0);
    if (label == null) return SizedBox(height: lineHeight);

    final colorScheme = Theme.of(context).colorScheme;
    Color color;
    if (selected) {
      // The label sits below the filled day circle, on the card surface, so it
      // must stay a solid ink tone instead of the white used on the circle.
      color = colorScheme.primary;
    } else if (day.isHoliday) {
      color = isDark ? AppTheme.darkBlushAccent : AppTheme.roseDeep;
    } else if (day.isAdjustedWorkday) {
      color = isDark ? AppTheme.warmWhite60 : AppTheme.brown;
    } else if (day.solarTerm != null) {
      color = isDark ? AppTheme.goldSoft : AppTheme.roseInk;
    } else {
      color = isDark ? AppTheme.warmWhite60 : AppTheme.warmGray600;
    }
    if (faded && !selected) {
      color = color.withValues(alpha: 0.55);
    }

    return SizedBox(
      height: lineHeight,
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.clip,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: fontSize,
          height: 1.1,
          fontWeight: day.isHoliday || day.isAdjustedWorkday
              ? FontWeight.w600
              : FontWeight.w500,
          color: color,
        ),
      ),
    );
  }
}
