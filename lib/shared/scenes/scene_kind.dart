import 'package:flutter/material.dart';

import '../../app/app_theme.dart';

/// The four immersive scene identities of V016-E4.
enum SceneKind { roseGarden, moonLake, autumnMaple, milkyWay }

/// Palette shared by the four scenes. Brand colours stay untouched; the scene
/// accents are low-saturation companions.
abstract final class ScenePalette {
  // Rose garden
  static const roseCream = Color(0xFFF8F3EF);
  static const roseMist = Color(0xFFEAD7DC);
  static const roseSoft = Color(0xFFE6AEBB);
  static const roseMid = Color(0xFFD997A7);
  static const roseChampagne = Color(0xFFEACCB2);
  static const roseInkVignette = Color(0xFFB98190);

  // Moon lake
  static const nightSky = Color(0xFFAEB9CC);
  static const nightSkyDeep = Color(0xFF8D9AB2);
  static const moonWhite = Color(0xFFFFF8E9);
  static const moonGlow = Color(0xFFF3EDD9);
  static const lakeBlue = Color(0xFF93A6B7);
  static const lakeDeep = Color(0xFF7C8FA2);
  static const lakeShine = Color(0xFFF4EEDC);
  static const lilac = Color(0xFFCCC4D2);

  // Autumn maple
  static const autumnCream = Color(0xFFFBF3EA);
  static const autumnGlow = Color(0xFFF3D9C4);
  static const mapleRose = Color(0xFFA56366);
  static const mapleClay = Color(0xFFB77E67);
  static const mapleGold = Color(0xFFD8AD88);
  static const branchBrown = Color(0xFF86625F);
  static const paperFade = Color(0xFFFFFAF4);

  // Milky way
  static const galaxyDeep = Color(0xFF2B2F4A);
  static const galaxyMid = Color(0xFF5C5872);
  static const galaxyLilac = Color(0xFFA9A5B8);
  static const galaxyRose = Color(0xFFD1A9C2);
  static const starWarm = Color(0xFFFFF7EA);

  static Color get brandPaper => AppTheme.cream;
}
