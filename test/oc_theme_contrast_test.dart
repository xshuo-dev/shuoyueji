import 'dart:math' as math;

import 'package:between_us/app/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _channel(int value) {
  final srgb = value / 255.0;
  return srgb <= 0.03928
      ? srgb / 12.92
      : math.pow((srgb + 0.055) / 1.055, 2.4) as double;
}

double _luminance(Color color) {
  final argb = color.toARGB32();
  final r = (argb >> 16) & 0xFF;
  final g = (argb >> 8) & 0xFF;
  final b = argb & 0xFF;
  return 0.2126 * _channel(r) + 0.7152 * _channel(g) + 0.0722 * _channel(b);
}

double contrastRatio(Color foreground, Color background) {
  final a = _luminance(foreground);
  final b = _luminance(background);
  final lighter = a > b ? a : b;
  final darker = a > b ? b : a;
  return (lighter + 0.05) / (darker + 0.05);
}

void _expectTextContrast(String label, Color fg, Color bg) {
  final ratio = contrastRatio(fg, bg);
  expect(
    ratio,
    greaterThanOrEqualTo(4.5),
    reason: '$label contrast ${ratio.toStringAsFixed(2)}:1 < 4.5:1',
  );
}

void _expectUiContrast(String label, Color fg, Color bg) {
  final ratio = contrastRatio(fg, bg);
  expect(
    ratio,
    greaterThanOrEqualTo(3.0),
    reason: '$label contrast ${ratio.toStringAsFixed(2)}:1 < 3.0:1',
  );
}

void main() {
  group('light mode text tokens', () {
    const backgrounds = <String, Color>{
      'cream': AppTheme.cream,
      'paper': AppTheme.paper,
      'surfaceMuted': AppTheme.surfaceMuted,
    };

    for (final entry in backgrounds.entries) {
      test('primary text on ${entry.key}', () {
        _expectTextContrast('textPrimary', AppTheme.textPrimary, entry.value);
        _expectTextContrast('ink', AppTheme.ink, entry.value);
      });

      test('secondary text on ${entry.key}', () {
        _expectTextContrast(
          'textSecondary',
          AppTheme.textSecondary,
          entry.value,
        );
        _expectTextContrast('brown', AppTheme.brown, entry.value);
      });

      test('accent text on ${entry.key}', () {
        _expectTextContrast('rose', AppTheme.rose, entry.value);
        _expectTextContrast('roseDeep', AppTheme.roseDeep, entry.value);
        _expectTextContrast('wine', AppTheme.wine, entry.value);
        _expectTextContrast('wineDeep', AppTheme.wineDeep, entry.value);
        _expectTextContrast('roseInk', AppTheme.roseInk, entry.value);
      });
    }

    test('primary container pairing', () {
      final theme = AppTheme.light;
      _expectTextContrast(
        'onPrimary on primary',
        theme.colorScheme.onPrimary,
        theme.colorScheme.primary,
      );
      _expectTextContrast(
        'onPrimaryContainer on primaryContainer',
        theme.colorScheme.onPrimaryContainer,
        theme.colorScheme.primaryContainer,
      );
    });
  });

  group('dark mode text tokens', () {
    const backgrounds = <String, Color>{
      'deepNight': AppTheme.deepNight,
      'nightSurface': AppTheme.nightSurface,
      'nightElevated': AppTheme.nightElevated,
      'nightMuted': AppTheme.nightMuted,
    };

    for (final entry in backgrounds.entries) {
      test('primary text on ${entry.key}', () {
        _expectTextContrast('warmWhite90', AppTheme.warmWhite90, entry.value);
        _expectTextContrast('warmWhite60', AppTheme.warmWhite60, entry.value);
      });

      test('accent text on ${entry.key}', () {
        _expectTextContrast(
          'darkBlushAccent',
          AppTheme.darkBlushAccent,
          entry.value,
        );
        _expectTextContrast('goldSoft', AppTheme.goldSoft, entry.value);
      });
    }

    test('primary container pairing', () {
      final theme = AppTheme.dark;
      _expectTextContrast(
        'onPrimary on primary',
        theme.colorScheme.onPrimary,
        theme.colorScheme.primary,
      );
      _expectTextContrast(
        'onPrimaryContainer on primaryContainer',
        theme.colorScheme.onPrimaryContainer,
        theme.colorScheme.primaryContainer,
      );
    });
  });

  group('non-text UI accents', () {
    test('light icons meet 3:1', () {
      _expectUiContrast('rose icon', AppTheme.rose, AppTheme.cream);
      _expectUiContrast('roseDeep icon', AppTheme.roseDeep, AppTheme.cream);
      _expectUiContrast('roseInk icon', AppTheme.roseInk, AppTheme.cream);
    });

    test('dark icons meet 3:1', () {
      _expectUiContrast(
        'rose accent icon',
        AppTheme.darkBlushAccent,
        AppTheme.nightSurface,
      );
      _expectUiContrast(
        'champagne accent',
        AppTheme.champagne,
        AppTheme.nightElevated,
      );
      _expectUiContrast('gold icon', AppTheme.goldSoft, AppTheme.nightElevated);
    });

    test('decorative color-coding dots stay visible (annotated below 3:1)', () {
      final sageDot = contrastRatio(AppTheme.sage, AppTheme.cream);
      expect(
        sageDot,
        greaterThanOrEqualTo(2.5),
        reason:
            'sage pair-dot ${sageDot.toStringAsFixed(2)}:1 is decorative, '
            'always paired with a text label; floor is 2.5:1 not 3:1',
      );
      final darkFogDot = contrastRatio(AppTheme.darkFog, AppTheme.nightMuted);
      expect(
        darkFogDot,
        greaterThanOrEqualTo(2.5),
        reason:
            'darkFog pair-dot ${darkFogDot.toStringAsFixed(2)}:1 is decorative, '
            'always paired with a text label; floor is 2.5:1 not 3:1',
      );
    });

    test('focused input border stays visible', () {
      final lightTheme = AppTheme.light;
      final lightBorder = Color.alphaBlend(
        lightTheme.colorScheme.primary.withValues(alpha: 0.75),
        AppTheme.cream,
      );
      _expectUiContrast('light focused border', lightBorder, AppTheme.cream);

      final darkTheme = AppTheme.dark;
      final darkBorder = Color.alphaBlend(
        darkTheme.colorScheme.primary.withValues(alpha: 0.65),
        AppTheme.nightSurface,
      );
      _expectUiContrast('dark focused border', darkBorder, AppTheme.nightSurface);
    });

    // Hairline borders/dividers are intentionally below 3:1, matching
    // Material-style redundant decoration. They are always paired with
    // contrast-checked text, icons, or filled surfaces. Annotated here so the
    // gap is documented instead of silently passing a weaker threshold.
  });
}
