import 'package:between_us/shared/scenes/scene_elapsed_animation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The scene clocks are the one place that decides how often the artwork
/// repaints. These tests pin the contract that keeps the motion identical while
/// the repaint budget drops on high-refresh devices.
void main() {
  group('SceneFrameGate', () {
    test('releases one sample per 1/maxFps seconds of animation time', () {
      final gate = SceneFrameGate(maxFps: 30);
      // 60Hz deltas: every second tick is due.
      expect(gate.accrue(1 / 60), isFalse);
      expect(gate.accrue(1 / 60), isTrue);
      expect(gate.accrue(1 / 60), isFalse);
      expect(gate.accrue(1 / 60), isTrue);
    });

    test('a 120Hz source is halved to the cap', () {
      final gate = SceneFrameGate(maxFps: 30);
      var released = 0;
      for (var i = 0; i < 120; i++) {
        if (gate.accrue(1 / 120)) released++;
      }
      expect(released, 30);
    });

    test('a long stall never releases a catch-up burst', () {
      final gate = SceneFrameGate(maxFps: 30);
      // One 2s jump (hidden tab, debugger pause, resume).
      expect(gate.accrue(2), isTrue);
      // The backlog is dropped, so the next frames are quiet again.
      expect(gate.accrue(1 / 120), isFalse);
      expect(gate.accrue(1 / 120), isFalse);
      expect(gate.accrue(1 / 120), isFalse);
      expect(gate.accrue(1 / 60), isTrue);
    });

    test('reset clears the backlog when the ticker restarts', () {
      final gate = SceneFrameGate(maxFps: 30);
      expect(gate.accrue(1 / 60), isFalse);
      gate.reset();
      expect(gate.accrue(1 / 60), isFalse);
      expect(gate.accrue(1 / 60), isTrue);
    });
  });

  group('ElapsedSceneAnimation', () {
    testWidgets('unwraps the 0..1 phase into monotonic seconds', (
      tester,
    ) async {
      final source = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(seconds: 30),
      );
      final elapsed = ElapsedSceneAnimation(
        source,
        maxFps: 30,
        cycleSeconds: 30,
      );
      addTearDown(() {
        elapsed.dispose();
        source.dispose();
      });

      final samples = <double>[];
      elapsed.addListener(() => samples.add(elapsed.value));
      source.repeat();

      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 33));
      }
      source.stop();

      expect(samples, isNotEmpty);
      // 60 pumps of 33ms is just under 2s of animation time.
      expect(samples.last, closeTo(1.98, 0.35));
      for (var i = 1; i < samples.length; i++) {
        expect(samples[i], greaterThanOrEqualTo(samples[i - 1]));
      }
    });

    testWidgets('caps notifications at maxFps regardless of pump rate', (
      tester,
    ) async {
      final source = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(seconds: 30),
      );
      final elapsed = ElapsedSceneAnimation(
        source,
        maxFps: 30,
        cycleSeconds: 30,
      );
      addTearDown(() {
        elapsed.dispose();
        source.dispose();
      });

      var ticks = 0;
      elapsed.addListener(() => ticks++);
      source.repeat();

      // 120 pumps of ~8.3ms = one second of 120Hz frames.
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(microseconds: 8333));
      }
      source.stop();

      expect(ticks, lessThanOrEqualTo(31));
      expect(ticks, greaterThanOrEqualTo(28));
    });
  });

  group('FpsCappedAnimation', () {
    testWidgets('forwards the source phase, throttled', (tester) async {
      final source = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(seconds: 30),
      );
      final capped = FpsCappedAnimation(
        source,
        maxFps: 30,
        cycleSeconds: 30,
      );
      addTearDown(() {
        capped.dispose();
        source.dispose();
      });

      var ticks = 0;
      capped.addListener(() => ticks++);
      source.repeat();

      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(microseconds: 8333));
      }
      source.stop();

      expect(ticks, lessThanOrEqualTo(31));
      // The forwarded value is the source phase, not a rescaled clock.
      expect(capped.value, closeTo(source.value, 0.2));
    });
  });
}
