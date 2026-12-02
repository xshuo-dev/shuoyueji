import 'package:between_us/app/app_theme.dart';
import 'package:between_us/shared/scenes/art/maple_galaxy_accents.dart';
import 'package:between_us/shared/scenes/maple_leaf_drift.dart';
import 'package:between_us/shared/scenes/raster_scene_animations.dart';
import 'package:between_us/shared/scenes/romantic_scene_background.dart';
import 'package:between_us/shared/scenes/scene_animated_painters.dart';
import 'package:between_us/shared/scenes/scene_config.dart';
import 'package:between_us/shared/scenes/scene_kind.dart';
import 'package:between_us/shared/scenes/scene_static_painters.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// V016-E4 mechanics: one scene per page, static art cached, animated layer
/// only while motion is allowed. Visual taste stays with the user.
void main() {
  group('scene contract', () {
    test('each kind maps to its own static and animated painter', () {
      expect(
        staticScenePainter(SceneKind.roseGarden, isDark: false),
        isA<RoseGardenStaticPainter>(),
      );
      expect(
        staticScenePainter(SceneKind.moonLake, isDark: false),
        isA<MoonLakeStaticPainter>(),
      );
      expect(
        staticScenePainter(SceneKind.autumnMaple, isDark: false),
        isA<AutumnMapleStaticPainter>(),
      );
      expect(
        staticScenePainter(SceneKind.milkyWay, isDark: false),
        isA<MilkyWayStaticPainter>(),
      );

      final controller = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(seconds: 30),
      );
      addTearDown(controller.dispose);
      expect(
        animatedScenePainter(SceneKind.roseGarden, animation: controller),
        isA<RoseGardenAnimatedPainter>(),
      );
      expect(
        animatedScenePainter(SceneKind.moonLake, animation: controller),
        isA<MoonLakeAnimatedPainter>(),
      );
      expect(
        animatedScenePainter(SceneKind.autumnMaple, animation: controller),
        isA<AutumnMapleAnimatedPainter>(),
      );
      expect(
        animatedScenePainter(SceneKind.milkyWay, animation: controller),
        isA<MilkyWayAnimatedPainter>(),
      );
    });

    test('SceneConfig keeps the four scenes distinct and typed', () {
      expect(SceneConfig.all.length, SceneKind.values.length);
      expect(
        SceneConfig.all.map((config) => config.kind).toSet().length,
        SceneKind.values.length,
      );
      expect(SceneConfig.milkyWay.hasDarkTop, isTrue);
      // milky way and the moonlit-lake night plate carry night chrome; the
      // rose garden and autumn maple plates stay light at the top.
      expect(SceneConfig.moonLake.hasDarkTop, isTrue);
      expect(SceneConfig.all.where((config) => config.hasDarkTop).length, 2);
      for (final config in SceneConfig.all) {
        expect(config.heroRegion, greaterThan(0));
        expect(config.heroRegion, lessThan(0.6));
        expect(SceneConfig.of(config.kind), same(config));
      }
      // Moon and galaxy animate in a band; petals and leaves span the page.
      expect(SceneConfig.moonLake.animatedBand, isNotNull);
      expect(SceneConfig.milkyWay.animatedBand, isNotNull);
      expect(SceneConfig.roseGarden.animatedBand, isNull);
      expect(SceneConfig.autumnMaple.animatedBand, isNull);
    });

    test('raster plates have their own motion painter per scene', () {
      final controller = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(seconds: 30),
      );
      addTearDown(controller.dispose);
      expect(
        rasterSceneAnimation(SceneKind.roseGarden, animation: controller),
        isA<RasterRosePetalsPainter>(),
      );
      expect(
        rasterSceneAnimation(SceneKind.moonLake, animation: controller),
        isA<RasterMoonWaterPainter>(),
      );
      expect(
        rasterSceneAnimation(SceneKind.autumnMaple, animation: controller),
        isA<MapleLeafDriftPainter>(),
      );
      expect(
        rasterSceneAnimation(SceneKind.milkyWay, animation: controller),
        isA<RasterMilkyWayPainter>(),
      );
      // Water and sky motion stay inside their band; petals/leaves span.
      expect(rasterAnimationBand(SceneKind.moonLake), isNotNull);
      expect(rasterAnimationBand(SceneKind.milkyWay), isNotNull);
      expect(rasterAnimationBand(SceneKind.roseGarden), isNull);
      expect(rasterAnimationBand(SceneKind.autumnMaple), isNull);
    });
  });

  group('scene widget', () {
    Widget harness(Widget child, {bool disableAnimations = false}) {
      return MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: disableAnimations),
          child: Scaffold(
            body: Stack(children: [Positioned.fill(child: child)]),
          ),
        ),
      );
    }

    int painterCount<T extends CustomPainter>(
      WidgetTester tester,
      SceneKind kind,
    ) {
      return tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byKey(ValueKey('scene-${kind.name}')),
              matching: find.byType(CustomPaint),
            ),
          )
          .where((paint) => paint.painter is T)
          .length;
    }

    testWidgets('raster plate receives its motion overlay', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures();
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(
        harness(
          const RomanticSceneBackground(
            kind: SceneKind.roseGarden,
            useRasterArt: true,
            revealOnMount: false,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      expect(find.byKey(const ValueKey('scene-roseGarden')), findsOneWidget);
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('raster plate stays still when the switch is off', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures();
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(
        harness(
          const RomanticSceneBackground(
            kind: SceneKind.milkyWay,
            useRasterArt: true,
            animationEnabled: false,
            revealOnMount: false,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.byKey(const ValueKey('scene-milkyWay')), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('renders the cached static layer by default', (tester) async {
      await tester.pumpWidget(
        harness(
          const RomanticSceneBackground(
            kind: SceneKind.autumnMaple,
            revealOnMount: false,
          ),
          disableAnimations: true,
        ),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('scene-autumnMaple')), findsOneWidget);
      expect(
        painterCount<SceneAccentPainter>(tester, SceneKind.autumnMaple),
        1,
      );
      expect(
        painterCount<SceneAnimatedPainter>(tester, SceneKind.autumnMaple),
        0,
      );
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('adds the animated layer when motion is allowed', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures();
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(
        harness(const RomanticSceneBackground(kind: SceneKind.roseGarden)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const ValueKey('scene-roseGarden')), findsOneWidget);
      expect(
        painterCount<SceneAnimatedPainter>(tester, SceneKind.roseGarden),
        1,
      );
      expect(tester.binding.transientCallbackCount, greaterThan(0));
    });

    testWidgets('the global preference freezes the scene', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures();
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(
        harness(
          const RomanticSceneBackground(
            kind: SceneKind.milkyWay,
            animationEnabled: false,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.byKey(const ValueKey('scene-milkyWay')), findsOneWidget);
      expect(painterCount<SceneAnimatedPainter>(tester, SceneKind.milkyWay), 0);
      expect(painterCount<SceneAccentPainter>(tester, SceneKind.milkyWay), 1);
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('a hidden tab mutes the scene ticker', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures();
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      var visible = false;
      late StateSetter rebuild;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(),
            child: StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return TickerMode(
                  enabled: visible,
                  child: Stack(
                    children: const [
                      Positioned.fill(
                        child: RomanticSceneBackground(
                          kind: SceneKind.roseGarden,
                          revealOnMount: false,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.binding.transientCallbackCount,
        0,
        reason: 'TickerMode must silence the scene on an inactive tab',
      );

      rebuild(() => visible = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
    });

    testWidgets('each page scene is a distinct painter composition', (
      tester,
    ) async {
      for (final kind in SceneKind.values) {
        await tester.pumpWidget(
          harness(RomanticSceneBackground(kind: kind), disableAnimations: true),
        );
        await tester.pump();
        expect(
          find.byKey(ValueKey('scene-${kind.name}')),
          findsOneWidget,
          reason: '${kind.name} should render its own scene',
        );
      }
    });
  });
}
