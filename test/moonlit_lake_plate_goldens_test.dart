import 'package:between_us/app/app_theme.dart';
import 'package:between_us/shared/scenes/moonlit_lake_plate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Baselines for the 「月湖听风 · Moonlit Lake」 plate generator.
///
/// This test is the provenance of `assets/scenes/calendar_moon_lake_v2.png`:
/// the shipped plate is the light golden exported at exactly 1080x2400.
/// Regenerate only after an intentional art change:
///
///   flutter test --update-goldens test/moonlit_lake_plate_goldens_test.dart
///   copy test/goldens/moonlake/plate_light.png assets/scenes/calendar_moon_lake_v2.png
///
/// The old photographic plate (`calendar_moon_lake.webp`) stays in the repo
/// untouched as the rollback target.
void main() {
  Future<void> pumpPlate(WidgetTester tester, bool isDark) async {
    // Golden capture renders at pixelRatio 1, so paint at the full 1080x2400
    // logical surface to get a phone-native plate asset.
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: isDark ? AppTheme.dark : AppTheme.light,
        debugShowCheckedModeBanner: false,
        home: RepaintBoundary(
          child: SizedBox(
            width: 1080,
            height: 2400,
            child: CustomPaint(
              painter: MoonlitLakePlatePainter(isDark: isDark),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('moonlit lake plate light matches its baseline', (tester) async {
    await pumpPlate(tester, false);
    await expectLater(
      find.byType(RepaintBoundary).first,
      matchesGoldenFile('goldens/moonlake/plate_light.png'),
    );
  });

  testWidgets('moonlit lake plate dark matches its baseline', (tester) async {
    await pumpPlate(tester, true);
    await expectLater(
      find.byType(RepaintBoundary).first,
      matchesGoldenFile('goldens/moonlake/plate_dark.png'),
    );
  });
}
