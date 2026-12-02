import 'package:between_us/app/app_theme.dart';
import 'package:between_us/shared/widgets/ambient_effect.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Visual baselines for the four ambient presets.
///
/// Each frame is painted with `TickerMode` off, so the clock sits at zero and
/// the image is a pure function of the preset and the seed — no text, no fonts,
/// no timing. Regenerate with `flutter test --update-goldens
/// test/ambient_goldens_test.dart` after an intentional preset change.
void main() {
  const phone = Size(393, 852);

  Future<void> capture(
    WidgetTester tester,
    String name,
    AmbientEffectConfig config,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.binding.setSurfaceSize(phone);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            key: ValueKey('ambient-golden-$name'),
            width: phone.width,
            height: phone.height,
            child: DecoratedBox(
              decoration: const BoxDecoration(color: AppTheme.canvas),
              child: TickerMode(
                enabled: false,
                child: AmbientEffectOverlay(config: config, enabled: true),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byKey(ValueKey(config.overlayKey)), findsOneWidget);
    await expectLater(
      find.byKey(ValueKey('ambient-golden-$name')),
      matchesGoldenFile('goldens/ambient_$name.png'),
    );
  }

  testWidgets('home drift baseline', (tester) => capture(tester, 'home', AmbientPreset.home));

  testWidgets('calendar drift baseline',
      (tester) => capture(tester, 'calendar', AmbientPreset.calendar));

  testWidgets('notes drift baseline',
      (tester) => capture(tester, 'notes', AmbientPreset.notes));

  testWidgets('us drift baseline', (tester) => capture(tester, 'us', AmbientPreset.us));
}
