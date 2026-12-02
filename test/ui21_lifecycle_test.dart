import 'package:between_us/shared/scenes/romantic_scene_background.dart';
import 'package:between_us/shared/scenes/scene_kind.dart';
import 'package:between_us/shared/widgets/dreamy_scene_backdrop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// UI 2.1 lifecycle gate for the shared ambient backdrop.
///
/// The redesign must not trade away the already-verified pause rules:
/// background → stop, resume → continue, switch off → static, reduced motion →
/// static.
void main() {
  Future<void> pumpBackdrop(
    WidgetTester tester, {
    required bool motionEnabled,
  }) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 393,
          height: 852,
          child: DreamySceneBackdrop(
            scene: DreamyScene.sunsetMeadow,
            motionEnabled: motionEnabled,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));
  }

  testWidgets('backdrop animates while the app is in the foreground', (
    tester,
  ) async {
    await pumpBackdrop(tester, motionEnabled: true);
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  testWidgets('going to the background stops the backdrop ticker', (
    tester,
  ) async {
    await pumpBackdrop(tester, motionEnabled: true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.binding.hasScheduledFrame, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  testWidgets('switching the global petal switch off freezes the backdrop', (
    tester,
  ) async {
    await pumpBackdrop(tester, motionEnabled: false);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a hidden tab pauses and restores the dreamy backdrop', (
    tester,
  ) async {
    await pumpBackdrop(tester, motionEnabled: true);
    expect(tester.binding.hasScheduledFrame, isTrue);

    await tester.pumpWidget(
      const MaterialApp(
        home: TickerMode(
          enabled: false,
          child: SizedBox(
            width: 393,
            height: 852,
            child: DreamySceneBackdrop(
              scene: DreamyScene.moonLake,
              motionEnabled: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 393,
          height: 852,
          child: DreamySceneBackdrop(
            scene: DreamyScene.moonLake,
            motionEnabled: true,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  testWidgets('a hidden tab pauses and restores the romantic scene', (
    tester,
  ) async {
    Widget scene({required bool visible}) => MaterialApp(
      home: TickerMode(
        enabled: visible,
        child: const SizedBox(
          width: 393,
          height: 852,
          child: RomanticSceneBackground(
            kind: SceneKind.autumnMaple,
            animationEnabled: true,
            revealOnMount: false,
            useRasterArt: true,
          ),
        ),
      ),
    );

    await tester.pumpWidget(scene(visible: true));
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.binding.hasScheduledFrame, isTrue);

    await tester.pumpWidget(scene(visible: false));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pumpWidget(scene(visible: true));
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  testWidgets('system reduced motion freezes the backdrop', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 393,
          height: 852,
          child: DreamySceneBackdrop(
            scene: DreamyScene.sunsetMeadow,
            motionEnabled: true,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}