import 'dart:ui' as ui;

import 'package:between_us/shared/scenes/art/maple_galaxy_accents.dart';
import 'package:between_us/shared/scenes/art/scene_accent.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// V016-E4 accent layers for 计划笔记「秋枫手札」 / 我们「星河赴约」.
///
/// These tests are deliberately engine-free: the accents are plain Canvas
/// passes, so recording them into a [ui.PictureRecorder] proves they paint
/// without throwing at the two reference canvas sizes, in both brightnesses.
void main() {
  const phone = Size(393, 852);
  const tablet = Size(800, 1280);
  const sizes = <Size>[phone, tablet];

  final layers = <String, List<SceneAccent>>{
    'autumnMaple': autumnMapleAccents(),
    'milkyWay': milkyWayAccents(),
  };

  group('accent factories', () {
    test('maple factory returns the autumn detail pass as a const list', () {
      final accents = autumnMapleAccents();
      expect(accents, isNotEmpty);
      expect(accents, everyElement(isA<AutumnMapleAccents>()));
      // Const factories must canonicalise, so the Lead can rebuild the scene
      // every frame without triggering a repaint.
      expect(identical(autumnMapleAccents(), autumnMapleAccents()), isTrue);
    });

    test(
      'galaxy factory returns the milky-way detail pass as a const list',
      () {
        final accents = milkyWayAccents();
        expect(accents, isNotEmpty);
        expect(accents, everyElement(isA<MilkyWayAccents>()));
        expect(identical(milkyWayAccents(), milkyWayAccents()), isTrue);
      },
    );

    test('both passes are const-constructible scene accents', () {
      const List<SceneAccent> layers = [
        AutumnMapleAccents(),
        MilkyWayAccents(),
      ];
      expect(layers.length, 2);
    });
  });

  group('paint contract', () {
    for (final entry in layers.entries) {
      for (final size in sizes) {
        for (final isDark in <bool>[false, true]) {
          test('${entry.key} accents paint without throwing on '
              '${size.width.toInt()}x${size.height.toInt()} '
              '(isDark: $isDark)', () {
            final recorder = ui.PictureRecorder();
            final canvas = Canvas(recorder);
            paintSceneAccents(canvas, size, entry.value, isDark: isDark);
            final picture = recorder.endRecording();
            expect(picture, isNotNull);
            picture.dispose();
          });
        }
      }

      test('${entry.key} accents paint each layer on its own', () {
        for (final size in sizes) {
          for (final isDark in <bool>[false, true]) {
            final recorder = ui.PictureRecorder();
            final canvas = Canvas(recorder);
            for (final accent in entry.value) {
              accent.paint(canvas, size, isDark: isDark);
            }
            recorder.endRecording().dispose();
          }
        }
      });
    }

    test('accents survive degenerate and extreme resizes', () {
      const edgeSizes = <Size>[
        Size.zero,
        Size(1, 1),
        Size(2, 600),
        Size(600, 2),
        Size(393, 0.5),
        Size(3840, 2160),
      ];
      for (final accents in layers.values) {
        for (final size in edgeSizes) {
          for (final isDark in <bool>[false, true]) {
            final recorder = ui.PictureRecorder();
            paintSceneAccents(Canvas(recorder), size, accents, isDark: isDark);
            recorder.endRecording().dispose();
          }
        }
      }
    });

    test('an empty accent list is a no-op', () {
      final recorder = ui.PictureRecorder();
      paintSceneAccents(Canvas(recorder), phone, const [], isDark: false);
      recorder.endRecording().dispose();
    });
  });

  group('scene accent painter', () {
    test('repaints only when brightness or the accent list changes', () {
      const painter = SceneAccentPainter(accents: [], isDark: false);
      expect(painter.shouldRepaint(painter), isFalse);
      const sameList = SceneAccentPainter(accents: [], isDark: false);
      expect(painter.shouldRepaint(sameList), isFalse);
      const otherBrightness = SceneAccentPainter(accents: [], isDark: true);
      expect(painter.shouldRepaint(otherBrightness), isTrue);
      final otherList = SceneAccentPainter(
        accents: const [AutumnMapleAccents()],
        isDark: false,
      );
      expect(painter.shouldRepaint(otherList), isTrue);
    });

    test('painter delegates to the accent passes', () {
      final recorder = ui.PictureRecorder();
      const painter = SceneAccentPainter(
        accents: [AutumnMapleAccents(), MilkyWayAccents()],
        isDark: true,
      );
      painter.paint(Canvas(recorder), phone);
      recorder.endRecording().dispose();
    });
  });
}
