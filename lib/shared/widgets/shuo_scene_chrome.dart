import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../scenes/scene_config.dart';

/// How a page sits on its artwork.
///
/// UI 2.4 makes the scene itself declare its tone so the status bar, the
/// masthead ink and the plate behind the status bar all follow one rule instead
/// of one-off per-page overrides.
enum ShuoSceneTone {
  /// Light artwork under the status bar: dark status icons, dark masthead ink.
  paper,

  /// Night artwork under the status bar: light status icons, light masthead ink.
  night,
}

/// Per-page system chrome derived from the scene tone.
///
/// Wrap the shell body (or a pushed page) in this instead of setting
/// [SystemUiOverlayStyle] by hand; it is the only place that decides status bar
/// icon brightness.
class ShuoSceneChrome extends StatelessWidget {
  const ShuoSceneChrome({super.key, required this.tone, required this.child});

  final ShuoSceneTone tone;
  final Widget child;

  static SystemUiOverlayStyle overlayFor(ShuoSceneTone tone) {
    final lightIcons = tone == ShuoSceneTone.night;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: lightIcons ? Brightness.light : Brightness.dark,
      statusBarBrightness: lightIcons ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: lightIcons
          ? Brightness.light
          : Brightness.dark,
    );
  }

  /// The flat plate painted behind the status bar, above the scrollable scene.
  ///
  /// Sampled from the artwork's top band so a device with a tall status bar
  /// never shows a cream seam over a night scene.
  static Color topPlate(SceneConfig config, Brightness brightness) {
    return brightness == Brightness.dark
        ? config.topPlateDark
        : config.topPlateLight;
  }

  static ShuoSceneTone toneFor(SceneConfig config, Brightness brightness) {
    if (brightness == Brightness.dark) return ShuoSceneTone.night;
    return config.hasDarkTop ? ShuoSceneTone.night : ShuoSceneTone.paper;
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayFor(tone),
      child: child,
    );
  }
}

/// A quiet fade that lets the scene land on the tab bar instead of colliding
/// with it. Painted above the page body and below the bar.
class ShuoBottomSceneFade extends StatelessWidget {
  const ShuoBottomSceneFade({
    super.key,
    required this.color,
    this.height = 56,
    this.strength = 0.94,
  });

  final Color color;
  final double height;
  final double strength;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  color.withValues(alpha: 0),
                  color.withValues(alpha: strength * 0.55),
                  color.withValues(alpha: strength),
                ],
                stops: const [0.0, 0.62, 1.0],
              ),
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}
