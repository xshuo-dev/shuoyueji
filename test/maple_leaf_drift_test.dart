import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:between_us/app/app_theme.dart';
import 'package:between_us/shared/scenes/maple_leaf_drift.dart';
import 'package:between_us/shared/scenes/romantic_scene_background.dart';
import 'package:between_us/shared/scenes/scene_kind.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Plans-page maple drift: shape fidelity, deterministic field, staggered
/// respawn, depth/opacity contract, bottom-bar clearance, paint cost.
void main() {
  const phone = Size(390, 844);

  group('maple leaf shape', () {
    test(
      'outline is a serrated seven-lobe palmate leaf, not a star polygon',
      () {
        expect(MapleLeafShape.lobeTips, 7);
        // 33 points per half → 65 outline points: far denser than a 5/10-point
        // star, with crisp tips and serration notches between curved flanks.
        expect(MapleLeafShape.outlinePointCount, greaterThanOrEqualTo(60));
        final bounds = MapleLeafShape.outline().getBounds();
        // Blade is about as wide as it is tall (middle lobes spread widest).
        expect(bounds.width / bounds.height, closeTo(0.94 / 1.02, 0.12));
        // A serrated outline is long relative to its bounding box.
        var perimeter = 0.0;
        MapleLeafShape.outline().computeMetrics().forEach(
          (m) => perimeter += m.length,
        );
        expect(perimeter, greaterThan(3.2));
        expect(MapleLeafShape.veins().computeMetrics().length, greaterThan(0));
        expect(
          MapleLeafShape.petiole().computeMetrics().length,
          greaterThan(0),
        );
      },
    );

    test('sprites are cached per tint/variant and silhouettes differ', () {
      final a = MapleLeafSprites.leaf(0);
      final b = MapleLeafSprites.leaf(0);
      expect(identical(a, b), isTrue, reason: 'sprites must be built once');
      expect(identical(a, MapleLeafSprites.leaf(0, variant: 1)), isFalse);
      expect(identical(a, MapleLeafSprites.leaf(1)), isFalse);
      expect(a.width, MapleLeafSprites.spriteWidth);
      expect(a.height, MapleLeafSprites.spriteHeight);
    });

    test(
      'sprite pixels are tinted and the two variants are distinct images',
      () async {
        Future<String> hash(int tint, int variant) async {
          final image = MapleLeafSprites.leaf(tint, variant: variant);
          final bytes = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          return base64Encode(bytes!.buffer.asUint8List());
        }

        final v0 = await hash(0, 0);
        final v1 = await hash(0, 1);
        final other = await hash(2, 0);
        expect(v0, isNot(v1));
        expect(v0, isNot(other));
      },
    );
  });

  group('maple leaf field', () {
    test('parameters are generated once and shared by every painter', () {
      expect(identical(MapleLeafField.specs, MapleLeafField.specs), isTrue);
      expect(MapleLeafField.specs.length, MapleLeafField.maxLeaves);
      final near = MapleLeafField.specs
          .take(MapleLeafField.referenceLeaves)
          .where((s) => s.layer == MapleLeafLayer.near)
          .length;
      expect(
        near,
        inInclusiveRange(2, 4),
        reason: 'a few large foreground leaves',
      );
    });

    test('visible count tracks screen size within 10–24', () {
      final small = MapleLeafField.visibleCount(const Size(320, 568));
      final mid = MapleLeafField.visibleCount(phone);
      final large = MapleLeafField.visibleCount(const Size(430, 932));
      final tablet = MapleLeafField.visibleCount(const Size(1024, 1366));
      expect(mid, MapleLeafField.referenceLeaves);
      expect(small, lessThan(mid));
      expect(large, greaterThan(mid));
      expect(tablet, MapleLeafField.maxLeaves);
      for (final n in [small, mid, large, tablet]) {
        expect(n, inInclusiveRange(10, MapleLeafField.maxLeaves));
      }
    });

    test('leaves enter in staggered batches, never all at once', () {
      final phases = MapleLeafField.specs
          .take(MapleLeafField.referenceLeaves)
          .map((s) => s.phase)
          .toSet();
      expect(
        phases.length,
        MapleLeafField.referenceLeaves,
        reason: 'every leaf needs its own entry phase',
      );
      // The field is mid-drift on the very first frame: most leaves are
      // already on screen and only a handful sit in the entry band.
      int entering(double t) => List.generate(
        MapleLeafField.referenceLeaves,
        (i) => MapleLeafField.stateAt(i, t, phone),
      ).where((s) => s.center.dy < phone.height * 0.14 && s.alpha > 0.0).length;
      int visible(double t) => List.generate(
        MapleLeafField.referenceLeaves,
        (i) => MapleLeafField.stateAt(i, t, phone),
      ).where((s) => s.alpha > 0.05).length;
      expect(visible(0), greaterThan(10));
      // At most one leaf per speed lane sits in the entry band at a time.
      final lanes = MapleLeafLayer.values.length * 2;
      expect(entering(0), lessThanOrEqualTo(lanes));
      var minVisible = visible(0), maxVisible = visible(0);
      for (var step = 1; step < 200; step++) {
        final t = step * 0.9;
        final v = visible(t);
        if (v < minVisible) minVisible = v;
        if (v > maxVisible) maxVisible = v;
        expect(entering(t), lessThanOrEqualTo(lanes), reason: 't=$t');
      }
      debugPrint(
        'PERF maple drift visible leaves (alpha>0.05): '
        'min=$minVisible max=$maxVisible of ${MapleLeafField.referenceLeaves}',
      );
      // Steady field: at least 12 leaves read on screen at any instant.
      expect(minVisible, greaterThanOrEqualTo(12));
    });

    test('state is a pure function of time and deterministic', () {
      for (var i = 0; i < MapleLeafField.referenceLeaves; i++) {
        final a = MapleLeafField.stateAt(i, 12.34, phone);
        final b = MapleLeafField.stateAt(i, 12.34, phone);
        expect(a.center, b.center);
        expect(a.angle, b.angle);
        expect(a.alpha, b.alpha);
      }
    });

    test('respawn happens while invisible with no visible pop', () {
      for (var i = 0; i < MapleLeafField.referenceLeaves; i++) {
        final spec = MapleLeafField.specs[i];
        final travel = 0.92 * phone.height + 2 * 16;
        final period = travel / spec.fallPxPerSec;
        final firstWrap = (1 - spec.phase) * period;
        final before = MapleLeafField.stateAt(i, firstWrap - 0.02, phone);
        final after = MapleLeafField.stateAt(i, firstWrap + 0.02, phone);
        // Below the fade-out end before the wrap, above the fade-in start
        // after it: the leaf is fully transparent on both sides.
        expect(before.center.dy, greaterThanOrEqualTo(0.92 * phone.height));
        expect(before.alpha, 0.0);
        expect(after.center.dy, lessThanOrEqualTo(0));
        expect(after.alpha, 0.0);
        // Transparent through the wrap itself, then a gradual ramp in
        // (the fade-in spans the top 14% of the screen, so no pop).
        for (var dt = -0.1; dt <= 0.1; dt += 0.05) {
          expect(
            MapleLeafField.stateAt(i, firstWrap + dt, phone).alpha,
            0.0,
            reason: 'leaf $i at dt=$dt',
          );
        }
        expect(
          MapleLeafField.stateAt(i, firstWrap + 0.5, phone).alpha,
          lessThan(0.2),
          reason: 'leaf $i half a second after respawn',
        );
        expect(
          MapleLeafField.stateAt(i, firstWrap + 1.0, phone).alpha,
          lessThan(0.35),
          reason: 'leaf $i one second after respawn',
        );
      }
    });

    test('depth layers: far small and faint, near large and translucent', () {
      for (var i = 0; i < MapleLeafField.maxLeaves; i++) {
        final spec = MapleLeafField.specs[i];
        switch (spec.layer) {
          case MapleLeafLayer.far:
            expect(spec.sidePx, inInclusiveRange(24, 34));
            expect(spec.alpha, lessThanOrEqualTo(0.40));
          case MapleLeafLayer.middle:
            expect(spec.sidePx, inInclusiveRange(40, 58));
            expect(spec.alpha, inInclusiveRange(0.50, 0.66));
          case MapleLeafLayer.near:
            expect(spec.sidePx, inInclusiveRange(68, 100));
            // Foreground leaves stay translucent so text behind them reads.
            expect(spec.alpha, lessThanOrEqualTo(0.58));
        }
        expect(spec.fallPxPerSec, inInclusiveRange(16, 62));
      }
    });

    test('leaves fade out before the bottom bar and never sit on it', () {
      for (var step = 0; step < 400; step++) {
        final t = step * 0.37;
        for (var i = 0; i < MapleLeafField.referenceLeaves; i++) {
          final s = MapleLeafField.stateAt(i, t, phone);
          if (s.center.dy >= phone.height * 0.93) {
            expect(
              s.alpha,
              lessThanOrEqualTo(0.02),
              reason: 'leaf $i at t=$t overlaps the bottom bar',
            );
          }
          if (s.center.dy <= 0) {
            expect(s.alpha, 0.0, reason: 'leaf $i pops in above the screen');
          }
          expect(s.alpha, lessThanOrEqualTo(0.66));
          expect(s.scaleX, inInclusiveRange(0.30, 1.0));
        }
      }
    });

    test('motion is continuous between 30fps frames (no teleporting)', () {
      for (var step = 0; step < 200; step++) {
        final t = step * 1.5;
        for (var i = 0; i < MapleLeafField.referenceLeaves; i++) {
          final a = MapleLeafField.stateAt(i, t, phone);
          final b = MapleLeafField.stateAt(i, t + 1 / 30, phone);
          if (a.alpha > 0.1 && b.alpha > 0.1) {
            final jump = (b.center - a.center).distance;
            expect(
              jump,
              lessThan(6.0),
              reason: 'leaf $i jumped ${jump.toStringAsFixed(1)}px',
            );
          }
        }
      }
    });

    test('leaves spread across the full width over time', () {
      final xs = <double>[];
      for (var step = 0; step < 300; step++) {
        for (var i = 0; i < MapleLeafField.referenceLeaves; i++) {
          final s = MapleLeafField.stateAt(i, step * 0.9, phone);
          if (s.alpha > 0.1) xs.add(s.center.dx / phone.width);
        }
      }
      expect(xs.reduce(math.min), lessThan(0.15));
      expect(xs.reduce(math.max), greaterThan(0.85));
    });
  });

  group('painter cost', () {
    test('120 frames of maple drift stay well under the 20ms budget', () {
      final painter = MapleLeafDriftPainter(
        animation: const AlwaysStoppedAnimation(1.0),
      );
      final watch = Stopwatch()..start();
      for (var frame = 0; frame < 120; frame++) {
        final recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), phone);
        recorder.endRecording().dispose();
      }
      watch.stop();
      final average = watch.elapsedMicroseconds / 120 / 1000;
      debugPrint('PERF maple drift: ${average.toStringAsFixed(3)} ms/frame');
      expect(average, lessThan(20));
    });

    test('500 frames do not grow particle memory', () {
      final painter = MapleLeafDriftPainter(
        animation: const AlwaysStoppedAnimation(0.4),
      );
      final before = ProcessInfo.currentRss;
      for (var frame = 0; frame < 500; frame++) {
        final recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), phone);
        recorder.endRecording().dispose();
      }
      final delta = ProcessInfo.currentRss - before;
      debugPrint(
        'PERF maple drift 500-frame RSS delta: '
        '${(delta / 1024 / 1024).toStringAsFixed(2)} MiB',
      );
      expect(delta, lessThan(64 * 1024 * 1024));
    });

    test('different animation values paint different frames', () async {
      Future<String> hash(double value) async {
        final recorder = ui.PictureRecorder();
        MapleLeafDriftPainter(
          animation: AlwaysStoppedAnimation(value),
        ).paint(Canvas(recorder), phone);
        final image = recorder.endRecording().toImageSync(
          phone.width.round(),
          phone.height.round(),
        );
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        return base64Encode(bytes!.buffer.asUint8List());
      }

      expect(await hash(0.5), isNot(await hash(1.5)));
    });
  });

  group('plans scene wiring', () {
    Widget harness(Widget child, {bool disableAnimations = false}) =>
        MaterialApp(
          theme: AppTheme.light,
          debugShowCheckedModeBanner: false,
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: disableAnimations),
            child: SizedBox.fromSize(size: phone, child: child),
          ),
        );

    testWidgets('raster autumn scene mounts the maple drift layer', (
      tester,
    ) async {
      // The suite runs with the platform reduced-motion flag on; opt back in.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures();
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.binding.setSurfaceSize(phone);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        harness(
          RomanticSceneBackground(
            kind: SceneKind.autumnMaple,
            useRasterArt: true,
            revealOnMount: false,
          ),
        ),
      );
      await tester.pump();
      final painters = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<MapleLeafDriftPainter>();
      expect(painters.length, 1);
      // The animated layer sits behind the page content and ignores pointers.
      final animated = find.ancestor(
        of: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is MapleLeafDriftPainter,
        ),
        matching: find.byType(IgnorePointer),
      );
      expect(animated, findsWidgets);
      // The drift is driven by a running ticker.
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
    });

    testWidgets('reduced motion removes the maple drift layer', (tester) async {
      await tester.binding.setSurfaceSize(phone);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        harness(
          RomanticSceneBackground(
            kind: SceneKind.autumnMaple,
            useRasterArt: true,
            revealOnMount: false,
          ),
          disableAnimations: true,
        ),
      );
      await tester.pump();
      expect(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is MapleLeafDriftPainter,
        ),
        findsNothing,
      );
      expect(tester.binding.transientCallbackCount, 0);
    });
  });
}
