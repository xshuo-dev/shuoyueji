import 'dart:ui' show Color;

/// Page-level art accents that sit outside the themed [ShuoTokens] roles.
///
/// These are not semantic UI colours (surface, ink, danger…): they are the hand
/// tuned stops of specific illustrations — the dark hero plate, the notification
/// gradient, the paper wash and the petal tints. They live here so no page or
/// painter keeps a bare `Color(0x…)` at the call site, while the theme tokens
/// stay a description of meaning rather than of art direction.
abstract final class ShuoAccents {
  // Home hero, dark mode plate.
  static const heroShadeTop = Color(0xFF2A2225);
  static const heroShadeMid = Color(0xFF251D20);
  static const heroShadeBottom = Color(0xFF211B1D);

  // Notifications backdrop gradient end stops.
  static const notificationNightEnd = Color(0xFF211B21);
  static const notificationCreamEnd = Color(0xFFF6EAE8);

  // Ambient petals and their bloom.
  static const petalRose = Color(0xFFE8B3BF);
  static const petalMist = Color(0xFFF2C9D2);
  static const petalCream = Color(0xFFF7E3DF);
  static const roseDust = Color(0xFFB98190);
  static const champagneWarm = Color(0xFFD8BA93);

  // Rose shadow used to seat petals and glows on the plate.
  static const roseDeepInk = Color(0xFF7A3543);
  static const roseDeepShade = Color(0xFF6E3442);

  // Empty-state envelope in dark mode.
  static const envelopeFillDark = Color(0xFF5E424B);

  // Tertiary page surface, dark.
  static const surfaceTertiaryDark = Color(0xFF231D1F);

  // Paper wash stops behind long-form content.
  static const paperWarmBrown = Color(0xFF8A6A5C);
  static const paperRose = Color(0xFFB07C7C);
  static const paperGold = Color(0xFFC6A177);
}
