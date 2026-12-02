import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/app/app_theme.dart';
import 'package:between_us/shared/widgets/journal_empty_illustration.dart';

/// WCAG 2.1 relative-luminance contrast, computed from the real tokens so a
/// future palette tweak cannot quietly drop below the UI spec (§8).
double _luminance(Color color) {
  double channel(double value) => value <= 0.03928
      ? value / 12.92
      : math.pow((value + 0.055) / 1.055, 2.4).toDouble();

  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

double contrastRatio(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('light palette meets the spec contrast targets', () {
    test('ink on cream is at least 12:1', () {
      expect(contrastRatio(AppTheme.ink, AppTheme.cream), greaterThan(12.0));
    });

    test('secondary ink on paper is at least 4.6:1', () {
      expect(
        contrastRatio(AppTheme.warmGray600, AppTheme.paper),
        greaterThan(4.6),
      );
    });

    test('primary rose on paper is at least 5.5:1', () {
      expect(contrastRatio(AppTheme.roseDeep, AppTheme.paper), greaterThan(5.5));
    });
  });

  group('dark palette meets the spec contrast targets', () {
    test('body ink on midnight is at least 13:1', () {
      expect(
        contrastRatio(AppTheme.warmWhite90, AppTheme.midnight),
        greaterThan(13.0),
      );
    });

    test('secondary ink on midnight is at least 6:1', () {
      expect(
        contrastRatio(AppTheme.warmWhite60, AppTheme.midnight),
        greaterThan(6.0),
      );
    });

    test('dark primary on the night surface is at least 4.5:1', () {
      expect(
        contrastRatio(const Color(0xFFD894A0), AppTheme.nightSurface),
        greaterThan(4.5),
      );
    });
  });

  test('the dark empty-state envelope separates from the night surface', () {
    final ratio = contrastRatio(
      JournalEmptyIllustration.envelopeFillDark,
      AppTheme.nightSurface,
    );

    expect(ratio, greaterThan(1.8));
  });
}
