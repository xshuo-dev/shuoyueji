import 'package:between_us/shared/scenes/ambient_scene_art.dart';
import 'package:between_us/shared/scenes/scene_kind.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Visual baselines for the four Ambient Background 3.0 compositions.
/// Regenerate only after an intentional art change:
/// `flutter test --update-goldens test/ambient_scene_goldens_test.dart`.
void main() {
  const phone = Size(393, 852);

  Future<void> capture(WidgetTester tester, SceneKind kind, bool isDark) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.binding.setSurfaceSize(phone);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final mode = isDark ? 'dark' : 'light';
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: isDark ? Brightness.dark : Brightness.light),
        home: SizedBox(
          key: ValueKey('ambient3-${kind.name}-$mode'),
          width: phone.width,
          height: phone.height,
          child: CustomPaint(
            painter: AmbientSceneArt(kind: kind, isDark: isDark),
          ),
        ),
      ),
    );
    await expectLater(
      find.byKey(ValueKey('ambient3-${kind.name}-$mode')),
      matchesGoldenFile('goldens/ambient3_${kind.name}_$mode.png'),
    );
  }

  for (final kind in SceneKind.values) {
    testWidgets('${kind.name} light composition', (tester) {
      return capture(tester, kind, false);
    });
    testWidgets('${kind.name} dark composition', (tester) {
      return capture(tester, kind, true);
    });
  }
}
