import 'dart:ui' show Color, Rect;

import 'scene_kind.dart';

/// Immutable per-scene presentation contract shared by the background widget,
/// the pages and the tests.
///
/// [animatedBand] is the fraction of the scene where the animated layer can be
/// seen; `null` means the movement spans the whole page. Keeping the band here
/// (instead of in the widget) lets pages reserve the right area and lets tests
/// assert the four scenes stay distinguishable.
class SceneConfig {
  const SceneConfig({
    required this.kind,
    required this.heroRegion,
    required this.hasDarkTop,
    required this.animatedBand,
    required this.topPlateLight,
    required this.topPlateDark,
  });

  final SceneKind kind;

  /// Preferred fraction of the viewport owned by the scene's hero element.
  final double heroRegion;

  /// True when the scene paints a dark top band; a page may switch its top copy
  /// and system overrides to light-on-dark for this scene.
  final bool hasDarkTop;

  /// Fraction of the scene height that the animated layer occupies.
  final Rect? animatedBand;

  /// Flat colour sampled from the artwork's top band. The shell paints it
  /// behind the status bar so a tall status bar never shows a cream seam over
  /// a night scene.
  final Color topPlateLight;
  final Color topPlateDark;

  static const SceneConfig roseGarden = SceneConfig(
    kind: SceneKind.roseGarden,
    heroRegion: 0.42,
    hasDarkTop: false,
    animatedBand: null,
    topPlateLight: Color(0xFFB7B9DE),
    topPlateDark: Color(0xFF171A35),
  );

  static const SceneConfig moonLake = SceneConfig(
    kind: SceneKind.moonLake,
    heroRegion: 0.44,
    // The moonlit-lake plate is a night scene in both themes (indigo sky,
    // moon at the top), so the chrome always reads as night.
    hasDarkTop: true,
    // Reflections and ripples live below the pinned calendar card.
    animatedBand: Rect.fromLTRB(0, 0.58, 1, 1),
    topPlateLight: Color(0xFF2D2854),
    topPlateDark: Color(0xFF0B1029),
  );

  static const SceneConfig autumnMaple = SceneConfig(
    kind: SceneKind.autumnMaple,
    heroRegion: 0.38,
    hasDarkTop: false,
    animatedBand: null,
    topPlateLight: Color(0xFFF7EFE3),
    topPlateDark: Color(0xFF2A2024),
  );

  static const SceneConfig milkyWay = SceneConfig(
    kind: SceneKind.milkyWay,
    heroRegion: 0.38,
    hasDarkTop: true,
    // Twinkles and meteors stay in the top band of the night sky.
    animatedBand: Rect.fromLTRB(0, 0, 1, 0.46),
    topPlateLight: Color(0xFF4D4C5E),
    topPlateDark: Color(0xFF1C1C2A),
  );

  static const List<SceneConfig> all = [
    roseGarden,
    moonLake,
    autumnMaple,
    milkyWay,
  ];

  static SceneConfig of(SceneKind kind) => switch (kind) {
    SceneKind.roseGarden => roseGarden,
    SceneKind.moonLake => moonLake,
    SceneKind.autumnMaple => autumnMaple,
    SceneKind.milkyWay => milkyWay,
  };
}
