import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/shared/design/shuo_tokens.dart';
import 'package:between_us/shared/scenes/scene_config.dart';
import 'package:between_us/shared/widgets/shuo_scene_chrome.dart';

double _luminance(Color color) {
  double channel(double value) => value <= 0.03928
      ? value / 12.92
      : math.pow((value + 0.055) / 1.055, 2.4).toDouble();

  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('tab bar ink', () {
    test('selected destination clears 4.5:1 on both schemes', () {
      final light = ShuoTokens.light;
      final dark = ShuoTokens.dark;
      // The 2.3 dark bar used goldSoft on nightElevated: 1.35:1.
      expect(
        _contrast(dark.roseInk, dark.nightElevated),
        greaterThan(8.0),
        reason: 'dark selected label must stay readable',
      );
      expect(
        _contrast(light.roseInk, light.surface),
        greaterThan(4.5),
        reason: 'light selected label must stay readable',
      );
    });

    test('idle destinations clear 4.5:1 on both schemes', () {
      final light = ShuoTokens.light;
      final dark = ShuoTokens.dark;
      expect(_contrast(light.inkMute, light.surface), greaterThan(4.5));
      expect(_contrast(dark.onDarkSoft, dark.nightElevated), greaterThan(4.5));
    });
  });

  group('scene tone', () {
    test('light paper scenes keep dark status icons', () {
      expect(
        ShuoSceneChrome.toneFor(SceneConfig.roseGarden, Brightness.light),
        ShuoSceneTone.paper,
      );
      expect(
        ShuoSceneChrome.toneFor(SceneConfig.autumnMaple, Brightness.light),
        ShuoSceneTone.paper,
      );
    });

    // The moonlit-lake plate is a night scene in both themes (indigo sky,
    // moon at the top), so it joins the milky way in the night group.
    test('moon lake and milky way keep light status icons in light theme', () {
      expect(
        ShuoSceneChrome.toneFor(SceneConfig.moonLake, Brightness.light),
        ShuoSceneTone.night,
      );
      expect(
        ShuoSceneChrome.toneFor(SceneConfig.milkyWay, Brightness.light),
        ShuoSceneTone.night,
      );
    });

    test('every scene is night tone under the dark theme', () {
      for (final config in SceneConfig.all) {
        expect(
          ShuoSceneChrome.toneFor(config, Brightness.dark),
          ShuoSceneTone.night,
        );
      }
    });

    test('the status-bar plate is opaque and scheme specific', () {
      for (final config in SceneConfig.all) {
        expect(config.topPlateLight.a, 1.0);
        expect(config.topPlateDark.a, 1.0);
        expect(
          config.topPlateLight,
          isNot(config.topPlateDark),
          reason: '${config.kind.name} needs a distinct plate per scheme',
        );
      }
    });
  });

  group('system overlay', () {
    test('night tone asks for light status icons', () {
      final style = ShuoSceneChrome.overlayFor(ShuoSceneTone.night);
      expect(style.statusBarIconBrightness, Brightness.light);
      expect(style.statusBarBrightness, Brightness.dark);
    });

    test('paper tone asks for dark status icons', () {
      final style = ShuoSceneChrome.overlayFor(ShuoSceneTone.paper);
      expect(style.statusBarIconBrightness, Brightness.dark);
      expect(style.statusBarBrightness, Brightness.light);
    });
  });

  testWidgets('bottom fade never intercepts taps', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => tapped = true,
                child: const ColoredBox(color: Color(0xFF1E191B)),
              ),
            ),
            const ShuoBottomSceneFade(color: Color(0xFF1E191B)),
          ],
        ),
      ),
    );

    // Tap where the fade sits; the gesture must reach the page underneath.
    await tester.tapAt(const Offset(400, 300));
    expect(tapped, isTrue);
  });
}
