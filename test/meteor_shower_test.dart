import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:between_us/app/app_theme.dart';
import 'package:between_us/shared/scenes/meteor_shower.dart';
import 'package:between_us/shared/scenes/raster_scene_animations.dart';
import 'package:between_us/shared/scenes/romantic_scene_background.dart';
import 'package:between_us/shared/scenes/scene_kind.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const phone = Size(390, 844);

  Future<String> paintHash(CustomPainter painter, {Size size = phone}) async {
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

  group('meteor field', () {
    test('specs are deterministic and sized for the reference phone', () {
      final first = MeteorShower.specs;
      final second = MeteorShower.specs;
      expect(identical(first, second), isTrue);
      expect(first.length, MeteorShower.maxStreams);
      expect(MeteorShower.visibleCount(phone), inInclusiveRange(12, 16));
    });

    test('visible count scales with the screen', () {
      expect(
        MeteorShower.visibleCount(const Size(320, 568)),
        lessThan(MeteorShower.visibleCount(phone)),
      );
      expect(
        MeteorShower.visibleCount(const Size(430, 932)),
        greaterThan(MeteorShower.visibleCount(phone)),
      );
      expect(
        MeteorShower.visibleCount(const Size(1024, 1366)),
        MeteorShower.maxStreams,
      );
      for (final size in const [
        Size(320, 568),
        Size(390, 844),
        Size(430, 932),
        Size(1024, 1366),
      ]) {
        expect(
          MeteorShower.visibleCount(size),
          inInclusiveRange(10, MeteorShower.maxStreams),
        );
      }
    });

    test('streams fall diagonally with a consistent leftward drift', () {
      for (final spec in MeteorShower.specs) {
        expect(spec.dyTravel, greaterThan(0), reason: 'must fall downward');
        expect(spec.dxTravel, lessThan(0), reason: 'must drift leftward');
        expect(
          spec.dyTravel / spec.dxTravel.abs(),
          inInclusiveRange(1.0, 2.6),
          reason: 'slope stays coordinated across the field',
        );
      }
    });

    test('deeper layers fall slower with dimmer, shorter trails', () {
      double mean(List<double> values) =>
          values.reduce((a, b) => a + b) / values.length;
      double meanSpeed(MeteorLayer layer) => mean(
        MeteorShower.specs
            .where((spec) => spec.layer == layer)
            .map((spec) => spec.speedPxPerSec)
            .toList(),
      );
      expect(
        meanSpeed(MeteorLayer.near),
        greaterThan(meanSpeed(MeteorLayer.middle)),
      );
      expect(
        meanSpeed(MeteorLayer.middle),
        greaterThan(meanSpeed(MeteorLayer.far)),
      );

      double meanTail(MeteorLayer layer) => mean(
        MeteorShower.specs
            .where((spec) => spec.layer == layer)
            .map((spec) => spec.tailFrac)
            .toList(),
      );
      expect(
        meanTail(MeteorLayer.near),
        greaterThan(meanTail(MeteorLayer.far)),
      );

      final farAlpha = MeteorShower.specs
          .where((spec) => spec.layer == MeteorLayer.far)
          .map((spec) => spec.peakAlpha);
      final midAlpha = MeteorShower.specs
          .where((spec) => spec.layer == MeteorLayer.middle)
          .map((spec) => spec.peakAlpha);
      final nearAlpha = MeteorShower.specs
          .where((spec) => spec.layer == MeteorLayer.near)
          .map((spec) => spec.peakAlpha);
      expect(farAlpha.every((alpha) => alpha <= 0.48), isTrue);
      expect(midAlpha.every((alpha) => alpha <= 0.74), isTrue);
      expect(nearAlpha.every((alpha) => alpha <= 0.64), isTrue);
      expect(midAlpha.reduce(math.max), greaterThan(farAlpha.reduce(math.max)));
    });

    test('the sky keeps 12+ trails without ever saturating', () {
      final visible = MeteorShower.visibleCount(phone);
      var minVisible = visible;
      var maxVisible = 0;
      for (var sample = 0; sample < 200; sample++) {
        final t = sample * 0.73;
        var count = 0;
        for (var index = 0; index < visible; index++) {
          final state = MeteorShower.stateAt(index, t, phone);
          if (state != null && state.alpha > 0.02) count++;
        }
        minVisible = math.min(minVisible, count);
        maxVisible = math.max(maxVisible, count);
      }
      expect(minVisible, greaterThanOrEqualTo(12));
      expect(maxVisible, lessThanOrEqualTo(visible));
    });

    test('entrances stay staggered', () {
      final visible = MeteorShower.visibleCount(phone);
      for (var sample = 0; sample < 120; sample++) {
        final t = sample * 1.1;
        var entering = 0;
        for (var index = 0; index < visible; index++) {
          final state = MeteorShower.stateAt(index, t, phone);
          if (state == null) continue;
          // Still brightening: below 55% of its own peak alpha.
          if (state.alpha < MeteorShower.specs[index].peakAlpha * 0.55) {
            entering++;
          }
        }
        expect(entering, inInclusiveRange(0, 8), reason: 't=$t');
      }
    });

    test('re-entry begins fully transparent with a smooth fade-in', () {
      for (var index = 0; index < MeteorShower.maxStreams; index++) {
        final spec = MeteorShower.specs[index];
        final sizeFactor = (math.min(phone.width, phone.height) / 390).clamp(
          0.8,
          1.35,
        );
        final dxPx = spec.dxTravel * phone.width;
        final dyPx = spec.dyTravel * phone.height;
        final pathPx = math.sqrt(dxPx * dxPx + dyPx * dyPx);
        final speedPx = spec.speedPxPerSec * sizeFactor;
        final travelSeconds = pathPx / speedPx;
        final period = travelSeconds + spec.restSeconds;
        // First wrap after t=0.
        var wrapTime = -spec.phase * period;
        if (wrapTime <= 0) wrapTime += period;

        // Fully invisible around the wrap: a 1.2% window lands inside both
        // kill zones (<2% at entry, >98.5% at exit).
        final lip = 0.012 * period;
        for (final dt in [-lip, 0.0, lip]) {
          final state = MeteorShower.stateAt(index, wrapTime + dt, phone);
          expect(state, isNull, reason: 'stream $index popped at wrap');
        }
        // Fade-in ramps smoothly, never jumping to full brightness.
        final soon = MeteorShower.stateAt(
          index,
          wrapTime + 0.06 * period,
          phone,
        );
        if (soon != null) {
          expect(soon.alpha, lessThan(spec.peakAlpha * 0.75));
        }
      }
    });

    test('visible streams move continuously at 30fps (no teleport)', () {
      const step = 1 / 30;
      var moves = 0;
      for (var sample = 0; sample < 240; sample++) {
        final t = sample * 1.7;
        for (var index = 0; index < MeteorShower.visibleCount(phone); index++) {
          final a = MeteorShower.stateAt(index, t, phone);
          final b = MeteorShower.stateAt(index, t + step, phone);
          if (a == null || b == null) continue;
          final distance = (b.head - a.head).distance;
          // Fastest near stream (~330px/s * 1.35 scale) covers ~15px/frame.
          expect(distance, lessThan(18), reason: 'stream $index teleported');
          moves++;
        }
      }
      expect(moves, greaterThan(2000));
    });

    test('cluster members share one path angle', () {
      for (final cluster in const [
        [1, 5, 10],
        [3, 12],
        [9, 16],
      ]) {
        final angles = cluster
            .map((index) => MeteorShower.stateAt(index, 3.0, phone)!.angle)
            .toSet();
        expect(angles.length, 1, reason: 'cluster $cluster drifted apart');
      }
    });

    test('heads never bunch onto one spot', () {
      final heads = <Offset>[];
      for (var index = 0; index < MeteorShower.visibleCount(phone); index++) {
        final state = MeteorShower.stateAt(index, 0, phone);
        if (state != null) heads.add(state.head);
      }
      expect(heads.length, greaterThanOrEqualTo(12));
      for (var i = 0; i < heads.length; i++) {
        for (var j = i + 1; j < heads.length; j++) {
          expect(
            (heads[i] - heads[j]).distance,
            greaterThan(12),
            reason: 'streams $i and $j overlap',
          );
        }
      }
    });
  });

  group('meteor sprites', () {
    test('tail and head sprites are cached and tint-distinct', () async {
      final tailA = MeteorSprites.tail(0);
      expect(identical(MeteorSprites.tail(0), tailA), isTrue);
      final headA = MeteorSprites.head(0);
      expect(identical(MeteorSprites.head(0), headA), isTrue);
      final bytes = <int>{};
      for (var tint = 0; tint < MeteorColors.values.length; tint++) {
        final image = MeteorSprites.head(tint);
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        bytes.add(Object.hashAll(data!.buffer.asUint8List().take(2000)));
      }
      expect(bytes.length, MeteorColors.values.length);
    });
  });

  group('painter cost', () {
    test('paints 120 frames well under budget', () async {
      final painter = RasterMilkyWayPainter(
        animation: AlwaysStoppedAnimation(1.0),
      );
      final stopwatch = Stopwatch()..start();
      for (var frame = 0; frame < 120; frame++) {
        painter.paint(Canvas(ui.PictureRecorder()), phone);
        // ignore: cascade_invocations
      }
      stopwatch.stop();
      final perFrame = stopwatch.elapsedMicroseconds / 120 / 1000;
      // ignore: avoid_print
      print('PERF meteor milkyway ${perFrame.toStringAsFixed(3)} ms/frame');
      expect(perFrame, lessThan(20));
    });

    test('painting 500 frames keeps memory flat', () async {
      final painter = RasterMilkyWayPainter(
        animation: AlwaysStoppedAnimation(1.0),
      );
      final rssBefore = ProcessInfo.currentRss;
      for (var frame = 0; frame < 500; frame++) {
        painter.paint(Canvas(ui.PictureRecorder()), phone);
      }
      final delta = ProcessInfo.currentRss - rssBefore;
      // ignore: avoid_print
      print(
        'PERF meteor 500-frame RSS delta: ${(delta / 1048576).toStringAsFixed(2)} MiB',
      );
      expect(delta, lessThan(64 * 1048576));
    });

    test('different moments paint different skies', () async {
      final frameA = await paintHash(
        RasterMilkyWayPainter(animation: const AlwaysStoppedAnimation(2.0)),
      );
      final frameB = await paintHash(
        RasterMilkyWayPainter(animation: const AlwaysStoppedAnimation(9.5)),
      );
      expect(frameA, isNot(frameB));
    });
  });

  group('plans scene wiring', () {
    Future<void> pumpScene(WidgetTester tester, Size size) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures();
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(),
            child: SizedBox.fromSize(
              size: size,
              child: RomanticSceneBackground(
                kind: SceneKind.milkyWay,
                useRasterArt: true,
                revealOnMount: false,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('raster milky way mounts the meteor shower layer', (
      tester,
    ) async {
      await pumpScene(tester, phone);
      // milkyWay animates inside a band, so the shower painter is wrapped by
      // the band painter; assert via its public `inner` delegate.
      final bandPaints = tester.widgetList<CustomPaint>(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.painter != null &&
              widget.painter.runtimeType.toString() == '_BandScenePainter',
        ),
      );
      expect(bandPaints.length, 1);
      final inner =
          (bandPaints.single.painter! as dynamic).inner
              as RasterMilkyWayPainter;
      expect(inner.animation, isNotNull);
      expect(
        tester.widget<IgnorePointer>(
          find
              .ancestor(
                of: find.byWidget(bandPaints.single),
                matching: find.byType(IgnorePointer),
              )
              .first,
        ),
        isNotNull,
      );
      expect(tester.binding.transientCallbackCount, greaterThan(0));
    });

    testWidgets('reduced motion removes the meteor shower layer', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: SizedBox.fromSize(
              size: phone,
              child: RomanticSceneBackground(
                kind: SceneKind.milkyWay,
                useRasterArt: true,
                revealOnMount: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint && widget.painter is RasterMilkyWayPainter,
        ),
        findsNothing,
      );
      expect(tester.binding.transientCallbackCount, 0);
    });
  });
}
