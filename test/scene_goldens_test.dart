import 'package:between_us/app/app_theme.dart';
import 'package:between_us/shared/scenes/romantic_scene_background.dart';
import 'package:between_us/shared/scenes/scene_kind.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Static scene baselines. The suite runs with reduced motion on, so these
/// goldens capture the cached painting exactly (the layer users see when
/// animations are paused or the system asks for less motion).
void main() {
  const phone = Size(393, 852);

  Future<void> pumpScene(
    WidgetTester tester,
    SceneKind kind, {
    ThemeData? theme,
  }) async {
    await tester.binding.setSurfaceSize(phone);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        debugShowCheckedModeBanner: false,
        home: RepaintBoundary(
          child: SizedBox(
            width: phone.width,
            height: phone.height,
            child: RomanticSceneBackground(kind: kind, revealOnMount: false),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  for (final kind in SceneKind.values) {
    testWidgets('${kind.name} static scene matches its baseline', (
      tester,
    ) async {
      await pumpScene(tester, kind);
      await expectLater(
        find.byType(RepaintBoundary).first,
        matchesGoldenFile('goldens/e4_scene_${kind.name}.png'),
      );
    });

    testWidgets('${kind.name} dark scene matches its baseline', (tester) async {
      await pumpScene(tester, kind, theme: AppTheme.dark);
      await expectLater(
        find.byType(RepaintBoundary).first,
        matchesGoldenFile('goldens/e4_scene_dark_${kind.name}.png'),
      );
    });
  }
}
