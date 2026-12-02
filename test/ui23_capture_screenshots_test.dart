import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/between_us_app.dart';
import 'package:between_us/shared/scenes/scene_art_assets.dart';
import 'package:between_us/shared/scenes/scene_kind.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';

/// Real Flutter-rendered UI 2.3 capture pass.
///
/// This is not a golden comparison: it rasterises the live widget tree through a
/// [RepaintBoundary] and writes the PNG bytes, so every image in
/// `test/ui23_screenshots/` came out of the engine that ships the app — same
/// layout, same theme, same bundled fonts. Run it with:
///
///   $env:UI23_CAPTURE='1'; flutter test test/ui23_capture_screenshots_test.dart
///
/// Without the environment flag the suite installs one skipped test, so the
/// normal `flutter test` run stays fast and free of image diffs.
const _shotKey = ValueKey<String>('ui23-shot');

final _pages = <_Page>[
  _Page('home', Icons.home_outlined),
  _Page('calendar', Icons.calendar_month_outlined),
  _Page('plans', Icons.edit_note_outlined),
  _Page('us', Icons.favorite_border),
];

class _Page {
  const _Page(this.name, this.icon);

  final String name;
  final IconData icon;
}

void main() {
  final enabled = Platform.environment['UI23_CAPTURE'] == '1';

  group('UI 2.3 screenshots', () {
    setUpAll(() async {
      if (enabled) await _loadFonts();
    });

    for (final page in _pages) {
      testWidgets('${page.name}: light and dark', (tester) async {
        await _capture(tester, page, suffix: 'light');
        await _capture(
          tester,
          page,
          suffix: 'dark',
          theme: AppThemePreference.dark,
        );
      }, skip: !enabled);

      testWidgets('${page.name}: text scale ladder', (tester) async {
        for (final scale in const [1.3, 1.5, 1.6]) {
          await _capture(tester, page, suffix: '${scale}x', textScale: scale);
        }
      }, skip: !enabled);

      testWidgets('${page.name}: 360dp and motion off', (tester) async {
        await _capture(tester, page, suffix: '360dp', width: 360);
        await _capture(tester, page, suffix: 'motion-off', reduceMotion: true);
      }, skip: !enabled);
    }
  });
}

/// The app declares one bundled family (NotoSerifSC) and leans on the platform
/// sans for body copy. The test engine ships neither, so both families are
/// registered from the real font files — otherwise every glyph would render as
/// a fallback box and the screenshots would be worthless.
Future<void> _loadFonts() async {
  const serif = 'build/unit_test_assets/assets/fonts/NotoSerifSC.ttf';
  const icons = 'build/unit_test_assets/fonts/MaterialIcons-Regular.otf';
  const fallbackSerif = 'assets/fonts/NotoSerifSC.ttf';

  Future<void> register(String family, String path) async {
    final file = File(path);
    if (!file.existsSync()) return;
    final bytes = await file.readAsBytes();
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }

  final serifPath = File(serif).existsSync() ? serif : fallbackSerif;
  await register('NotoSerifSC', serifPath);
  // The default sans family in the test engine is "Roboto"; pointing it at the
  // bundled CJK face keeps body copy readable in the captures.
  await register('Roboto', serifPath);
  await register('MaterialIcons', icons);
}

Future<void> _capture(
  WidgetTester tester,
  _Page page, {
  required String suffix,
  AppThemePreference theme = AppThemePreference.light,
  double textScale = 1.0,
  double width = 412,
  bool reduceMotion = false,
}) async {
  tester.view.physicalSize = Size(width, width * 2.2);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reduceMotion);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

  final controller = AppController()
    ..setLanguage(AppLanguage.zhCn)
    ..setThemePreference(theme)
    ..debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: false,
      displayName: '小雨',
      gender: AppController.genderFemale,
      selfProfileId: 'self-profile-id',
      currentSpaceId: 'test-space-id',
      memberCount: 2,
      partnerDisplayName: '阿澈',
    );

  await tester.pumpWidget(
    RepaintBoundary(
      key: _shotKey,
      child: BetweenUsApp(
        // A fresh key forces a new shell state per capture, so the tab index does
        // not leak from the previous shot in the same test.
        key: ValueKey('ui23-$suffix-${theme.name}-$width-$textScale-$reduceMotion'),
        controller: controller,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));

  if (page.name != 'home') {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(page.icon),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
  }

  // The authored scene plates decode asynchronously. On the fake-async test
  // clock they would still be transparent when the boundary is rasterised, and
  // every page would look like a flat wash instead of the real background.
  await tester.runAsync(() async {
    final context = tester.element(find.byType(BetweenUsApp));
    for (final kind in SceneKind.values) {
      await precacheImage(AssetImage(SceneArtAssets.pathFor(kind)), context);
    }
  });
  await tester.pump();

  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_shotKey),
  );
  final dir = Directory('test/ui23_screenshots')..createSync(recursive: true);
  final file = File('${dir.path}/${page.name}-$suffix.png');

  // Rasterising has to happen on the real async scheduler; the fake-async test
  // clock would deadlock waiting for the engine to hand back pixels.
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    file.writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });

  // ignore: avoid_print
  print('captured ${file.path} (${file.lengthSync()} bytes)');
}
