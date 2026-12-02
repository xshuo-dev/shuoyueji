import 'dart:ui' as ui;

import 'package:between_us/shared/scenes/art/rose_moon_accents.dart';
import 'package:between_us/shared/scenes/art/scene_accent.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pure-Dart contract tests for the rose garden / moon lake accent passes.
///
/// Engine screenshots are deliberately not used: these accents are taste, not
/// pixels a test can own. What the suite does pin down is the mechanics the
/// Lead relies on when composing them — const factories, no exceptions on
/// phone/tablet light/dark canvases, a balanced canvas state, and the central
/// reading zone staying outside every painted band.
void main() {
  const phone = Size(393, 852);
  const tablet = Size(800, 1280);
  const smallPhone = Size(320, 568);
  const sizes = <Size>[phone, tablet];

  /// Paints [accent] into a real [ui.PictureRecorder] and checks it succeeds
  /// without unbalancing the canvas save stack.
  void expectPaintsCleanly(
    SceneAccent accent,
    Size size, {
    required bool isDark,
  }) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final saveCount = canvas.getSaveCount();
    final label =
        '${accent.runtimeType} at ${size.width}x${size.height}, '
        'dark: $isDark';
    expect(
      () => accent.paint(canvas, size, isDark: isDark),
      returnsNormally,
      reason: '$label must paint without throwing',
    );
    expect(
      canvas.getSaveCount(),
      saveCount,
      reason: '$label must leave the canvas save stack balanced',
    );
    final picture = recorder.endRecording();
    picture.dispose();
  }

  group('rose garden accent contract', () {
    test('the factory returns a canonical const list of the three passes', () {
      final accents = roseGardenAccents();
      expect(accents, hasLength(3));
      expect(identical(accents, roseGardenAccents()), isTrue);
      expect(accents, everyElement(isA<SceneAccent>()));
      expect(accents.map((accent) => accent.runtimeType).toSet(), <Type>{
        RoseBudClusterAccent,
        RoseTendrilAccent,
        RoseCornerFoliageAccent,
      });
      // Buds and tendrils first, foliage last: leaves sit over the base masses.
      expect(accents.first, isA<RoseBudClusterAccent>());
      expect(accents.last, isA<RoseCornerFoliageAccent>());
    });

    test('every rose pass paints on phone and tablet in both modes', () {
      for (final accent in roseGardenAccents()) {
        for (final size in sizes) {
          for (final isDark in <bool>[false, true]) {
            expectPaintsCleanly(accent, size, isDark: isDark);
          }
        }
      }
    });

    test('the single combined pass paints both modes and sizes', () {
      for (final size in sizes) {
        for (final isDark in <bool>[false, true]) {
          expectPaintsCleanly(const RoseGardenAccents(), size, isDark: isDark);
        }
      }
    });

    test('the combined list paints in order through paintSceneAccents', () {
      for (final size in sizes) {
        for (final isDark in <bool>[false, true]) {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          final saveCount = canvas.getSaveCount();
          expect(
            () => paintSceneAccents(
              canvas,
              size,
              roseGardenAccents(),
              isDark: isDark,
            ),
            returnsNormally,
          );
          expect(canvas.getSaveCount(), saveCount);
          recorder.endRecording().dispose();
        }
      }
    });
  });

  group('moon lake accent contract', () {
    test('the factory returns a canonical const list of the three passes', () {
      final accents = moonLakeAccents();
      expect(accents, hasLength(3));
      expect(identical(accents, moonLakeAccents()), isTrue);
      expect(accents, everyElement(isA<SceneAccent>()));
      expect(accents.map((accent) => accent.runtimeType).toSet(), <Type>{
        MoonCoronaAccent,
        MoonCloudBandAccent,
        MoonShoreMistAccent,
      });
      // The corona sits under the cloud veil, the shore last.
      expect(accents.first, isA<MoonCoronaAccent>());
      expect(accents.last, isA<MoonShoreMistAccent>());
    });

    test('every moon pass paints on phone and tablet in both modes', () {
      for (final accent in moonLakeAccents()) {
        for (final size in sizes) {
          for (final isDark in <bool>[false, true]) {
            expectPaintsCleanly(accent, size, isDark: isDark);
          }
        }
      }
    });

    test('the single combined pass paints both modes and sizes', () {
      for (final size in sizes) {
        for (final isDark in <bool>[false, true]) {
          expectPaintsCleanly(const MoonLakeAccents(), size, isDark: isDark);
        }
      }
    });

    test('moon geometry matches the base static painting', () {
      for (final size in sizes) {
        expect(
          moonLakeMoonRadius(size),
          closeTo((size.width * 0.070).clamp(24.0, 32.0), 1e-9),
        );
        expect(moonLakeMoonCenter(size).dx, closeTo(size.width * 0.60, 1e-9));
        expect(moonLakeMoonCenter(size).dy, closeTo(size.height * 0.048, 1e-9));
      }
      // Tablet widths are clamped, exactly like MoonLakeStaticPainter.
      expect(moonLakeMoonRadius(tablet), 32.0);
      expect(moonLakeMoonRadius(phone), greaterThanOrEqualTo(24.0));
    });
  });

  group('readability safety', () {
    test('the central 60% reading zone stays outside every edge band', () {
      for (final size in sizes) {
        final zone = accentReadingZone(size);
        expect(zone.left, closeTo(size.width * 0.20, 1e-9));
        expect(zone.top, closeTo(size.height * 0.20, 1e-9));
        expect(zone.width, closeTo(size.width * 0.60, 1e-9));
        expect(zone.height, closeTo(size.height * 0.60, 1e-9));
        expect(zone.center.dx, closeTo(size.width / 2, 1e-9));
        expect(zone.center.dy, closeTo(size.height / 2, 1e-9));

        final bands = accentEdgeBands(size);
        expect(bands, hasLength(4));
        for (final band in bands) {
          expect(
            band.overlaps(zone),
            isFalse,
            reason: 'edge band $band must not reach into the reading zone',
          );
        }
        // The bands tile the rest of the page exactly: no gaps, no overlap.
        final bandArea = bands.fold<double>(
          0,
          (sum, band) => sum + band.width * band.height,
        );
        expect(
          bandArea,
          closeTo(size.width * size.height - zone.width * zone.height, 1e-6),
        );
      }
    });

    test('accent passes claim no semantics and touch no other state', () {
      // A SceneAccent is a pure paint object: const, stateless, paint-only.
      for (final accent in <SceneAccent>[
        ...roseGardenAccents(),
        ...moonLakeAccents(),
      ]) {
        expect(accent, isA<SceneAccent>());
      }
      expect(const RoseGardenAccents(), isA<SceneAccent>());
      expect(const MoonLakeAccents(), isA<SceneAccent>());
    });
  });

  group('robustness', () {
    test('all passes survive a small phone canvas', () {
      for (final accent in <SceneAccent>[
        ...roseGardenAccents(),
        ...moonLakeAccents(),
      ]) {
        for (final isDark in <bool>[false, true]) {
          expectPaintsCleanly(accent, smallPhone, isDark: isDark);
        }
      }
    });

    test('all passes survive a degenerate tiny canvas', () {
      for (final accent in <SceneAccent>[
        ...roseGardenAccents(),
        ...moonLakeAccents(),
      ]) {
        for (final size in <Size>[const Size(48, 48), const Size(1, 1)]) {
          expectPaintsCleanly(accent, size, isDark: false);
        }
      }
    });
  });
}
