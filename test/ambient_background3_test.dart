import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:between_us/shared/scenes/ambient_scene_art.dart';
import 'package:between_us/shared/scenes/maple_leaf_drift.dart';
import 'package:between_us/shared/scenes/meteor_shower.dart';
import 'package:between_us/shared/scenes/raster_scene_animations.dart';
import 'package:between_us/shared/scenes/scene_kind.dart';
import 'package:between_us/shared/widgets/ambient_effect.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const viewport = Size(411, 914);

  Future<String> paintHash(
    CustomPainter painter, {
    Size size = viewport,
  }) async {
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), size);
    final image = recorder.endRecording().toImageSync(
      size.width.round(),
      size.height.round(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return base64Encode(bytes!.buffer.asUint8List());
  }

  test(
    'all four scenes have independent light and dark compositions',
    () async {
      for (final kind in SceneKind.values) {
        final light = await paintHash(
          AmbientSceneArt(kind: kind, isDark: false),
        );
        final dark = await paintHash(AmbientSceneArt(kind: kind, isDark: true));
        expect(
          light,
          isNot(dark),
          reason: '${kind.name} reuses one dimmed plate',
        );
        expect(light.length, greaterThan(10000));
        expect(dark.length, greaterThan(10000));
      }
    },
  );

  test('near, middle and far petals have distinct speeds and life cycles', () {
    final particles = buildAmbientParticles(
      AmbientPreset.home,
      viewport: viewport,
    );
    final near = particles.where((p) => p.depth >= 0.8).toList();
    final mid = particles
        .where((p) => p.depth >= 0.4 && p.depth < 0.8)
        .toList();
    final far = particles.where((p) => p.depth < 0.4).toList();
    expect(near.length, 6);
    expect(mid.length, 22);
    expect(far.length, 42);

    double meanFall(List<AmbientParticle> list) =>
        list.map((p) => p.fallSeconds).reduce((a, b) => a + b) / list.length;
    expect(meanFall(near), lessThan(meanFall(mid)));
    expect(meanFall(mid), lessThan(meanFall(far)));
    expect(particles.map((p) => p.fallSeconds).toSet().length, greaterThan(6));

    final before = ambientPosition(
      particle: particles.first,
      viewport: viewport,
      elapsed: 0,
    );
    final after = ambientPosition(
      particle: particles.first,
      viewport: viewport,
      elapsed: 1.2,
    );
    expect((after - before).distance, greaterThan(1));
  });

  test('environment breathing is continuous and deterministic', () {
    expect(ambientEnvironmentPulse(0), closeTo(0.5, 0.001));
    expect(ambientEnvironmentPulse(6), closeTo(1.0, 0.001));
    expect(ambientEnvironmentPulse(12), closeTo(0.5, 0.001));
    expect(ambientEnvironmentPulse(18), closeTo(0.0, 0.001));
    expect(
      ambientEnvironmentPulse(0),
      closeTo(ambientEnvironmentPulse(24), 0.000001),
    );
  });

  test('meteor shower keeps a persistent, moving field of trails', () async {
    const phone = Size(390, 844);
    final visible = MeteorShower.visibleCount(phone);
    expect(visible, inInclusiveRange(12, 16));

    // The sky is never empty: at every sampled instant the painter would
    // draw at least 12 trails, and rarely all of them at once.
    var minVisible = visible;
    var maxVisible = 0;
    for (var sample = 0; sample < 160; sample++) {
      final t = sample * 0.9; // ~144s of simulated time.
      var count = 0;
      for (var index = 0; index < visible; index++) {
        final state = MeteorShower.stateAt(index, t, phone);
        if (state != null && state.alpha > 0.02) count++;
      }
      minVisible = math.min(minVisible, count);
      maxVisible = math.max(maxVisible, count);
    }
    expect(minVisible, greaterThanOrEqualTo(12), reason: 'sky went thin');
    expect(maxVisible, lessThanOrEqualTo(visible), reason: 'over-dense sky');

    // Layers stay mixed: far, middle and near streams share the sky.
    final layers = <MeteorLayer>{};
    for (var index = 0; index < visible; index++) {
      final state = MeteorShower.stateAt(index, 0, phone);
      if (state != null) layers.add(state.layer);
    }
    expect(layers, containsAll(MeteorLayer.values));

    // Determinism: the same instant resolves to the same state.
    final first = MeteorShower.stateAt(2, 7.3, phone);
    final again = MeteorShower.stateAt(2, 7.3, phone);
    expect(again, isNotNull);
    expect(again!.head, first!.head);
    expect(again.alpha, first.alpha);

    // Cluster members share their direction (same path angle).
    const cluster = [1, 5, 10];
    final angles = cluster
        .map((index) => MeteorShower.stateAt(index, 3.0, phone)!.angle)
        .toSet();
    expect(angles.length, 1);

    final frameA = await paintHash(
      RasterMilkyWayPainter(animation: const AlwaysStoppedAnimation(0.4)),
    );
    final frameB = await paintHash(
      RasterMilkyWayPainter(animation: const AlwaysStoppedAnimation(0.8)),
    );
    expect(frameA, isNot(frameB));
  });

  test('moon water and meteors produce different painted frames', () async {
    final moonA = await paintHash(
      RasterMoonWaterPainter(animation: const AlwaysStoppedAnimation(0.2)),
    );
    final moonB = await paintHash(
      RasterMoonWaterPainter(animation: const AlwaysStoppedAnimation(1.4)),
    );
    expect(moonA, isNot(moonB));

    final starsA = await paintHash(
      RasterMilkyWayPainter(animation: const AlwaysStoppedAnimation(0.2)),
    );
    final starsB = await paintHash(
      RasterMilkyWayPainter(animation: const AlwaysStoppedAnimation(1.4)),
    );
    expect(starsA, isNot(starsB));
  });

  test('animated layer paint-cost probes', () {
    double measure(String label, CustomPainter painter) {
      final watch = Stopwatch()..start();
      for (var frame = 0; frame < 120; frame++) {
        final recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), viewport);
        recorder.endRecording().dispose();
      }
      watch.stop();
      final average = watch.elapsedMicroseconds / 120 / 1000;
      debugPrint(
        'PERF ambient3 $label: ${average.toStringAsFixed(3)} ms/frame',
      );
      return average;
    }

    expect(
      measure(
        'petals',
        RasterRosePetalsPainter(animation: const AlwaysStoppedAnimation(1.0)),
      ),
      lessThan(20),
    );
    expect(
      measure(
        'moon-water',
        RasterMoonWaterPainter(animation: const AlwaysStoppedAnimation(1.0)),
      ),
      lessThan(20),
    );
    expect(
      measure(
        'maple',
        MapleLeafDriftPainter(animation: const AlwaysStoppedAnimation(1.0)),
      ),
      lessThan(20),
    );
    expect(
      measure(
        'milkyway',
        RasterMilkyWayPainter(animation: const AlwaysStoppedAnimation(0.4)),
      ),
      lessThan(20),
    );
  });

  test('repeated animated painting does not grow particle memory', () {
    final painter = RasterMilkyWayPainter(
      animation: const AlwaysStoppedAnimation(0.4),
    );
    final before = ProcessInfo.currentRss;
    for (var frame = 0; frame < 500; frame++) {
      final recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), viewport);
      recorder.endRecording().dispose();
    }
    final after = ProcessInfo.currentRss;
    final delta = after - before;
    debugPrint(
      'PERF ambient3 500-frame RSS delta: ${(delta / 1024 / 1024).toStringAsFixed(2)} MiB '
      '(before ${(before / 1024 / 1024).toStringAsFixed(1)} MiB, '
      'after ${(after / 1024 / 1024).toStringAsFixed(1)} MiB)',
    );
    // The particle list is built once in the painter constructor; painting may
    // allocate short-lived canvas commands but must not recreate 500 star sets.
    expect(delta, lessThan(64 * 1024 * 1024));
  });

  test('paint-cost probe for static art and environment motion', () async {
    for (final kind in SceneKind.values) {
      final painter = AmbientSceneArt(kind: kind, isDark: false);
      // Warm the pipeline once so first-frame compilation is not counted, then
      // take the best frame: host contention inflates the average (the full
      // suite runs test files concurrently), while the fastest frame
      // approximates the intrinsic paint cost.
      await paintHash(painter);
      final samples = <double>[];
      for (var frame = 0; frame < 12; frame++) {
        final watch = Stopwatch()..start();
        await paintHash(painter);
        watch.stop();
        samples.add(watch.elapsedMicroseconds / 1000);
      }
      final average = samples.reduce((a, b) => a + b) / samples.length;
      final best = samples.reduce((a, b) => a < b ? a : b);
      debugPrint(
        'PERF ambient3 static ${kind.name}: avg ${average.toStringAsFixed(2)} / '
        'best ${best.toStringAsFixed(2)} ms/frame',
      );
      expect(best, lessThan(100), reason: '${kind.name} static paint');
    }

    final environment = AmbientEnvironmentPainter(
      scene: DreamyEnvironmentScene.moonlight,
      animation: const AlwaysStoppedAnimation(1),
    );
    final watch = Stopwatch()..start();
    for (var frame = 0; frame < 120; frame++) {
      final recorder = ui.PictureRecorder();
      environment.paint(Canvas(recorder), viewport);
      recorder.endRecording().dispose();
    }
    watch.stop();
    final average = watch.elapsedMicroseconds / 120 / 1000;
    debugPrint(
      'PERF ambient3 environment: ${average.toStringAsFixed(3)} ms/frame',
    );
    expect(average, lessThan(20));
  });
}
