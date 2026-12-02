import 'package:flutter/material.dart';

/// 烁悦纪 Design Tokens 2.3
///
/// One source of truth for the app's visual language. Every widget reads
/// colours, type, spacing, radii, shadows, elevation, blur, iconography,
/// border weights and motion from here (through [ShuoTokens] / `context.shuo`),
/// never from a raw hex value at the call site.
///
/// The palette is the v0.1.3 brand baseline: warm cream paper, dusty rose,
/// soft lavender and warm brown. UI 2.3 extends the token set with elevation
/// tiers, blur, iconography, border weights and motion curves so that every
/// component can derive its look from tokens instead of ad-hoc values.
@immutable
class ShuoTokens extends ThemeExtension<ShuoTokens> {
  const ShuoTokens({
    required this.scheme,
    required this.canvas,
    required this.canvasDeep,
    required this.surface,
    required this.surfaceMuted,
    required this.surfaceSunken,
    required this.hairline,
    required this.hairlineStrong,
    required this.ink,
    required this.inkSoft,
    required this.inkMute,
    required this.onDark,
    required this.onDarkSoft,
    required this.rose,
    required this.roseDeep,
    required this.roseInk,
    required this.roseMist,
    required this.roseVeil,
    required this.blush,
    required this.lavender,
    required this.lavenderSoft,
    required this.lavenderDeep,
    required this.gold,
    required this.goldSoft,
    required this.wine,
    required this.brown,
    required this.nightSky,
    required this.nightSurface,
    required this.nightElevated,
    required this.nightHairline,
    required this.success,
    required this.warning,
    required this.danger,
    required this.radiusXs,
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
    required this.radiusXl,
    required this.radiusPill,
    required this.spaceXs,
    required this.spaceSm,
    required this.spaceMd,
    required this.spaceLg,
    required this.spaceXl,
    required this.space2xl,
    required this.space3xl,
    required this.gutter,
    required this.cardPadding,
    required this.tapTarget,
    required this.durationFast,
    required this.durationBase,
    required this.durationSlow,
    required this.curveStandard,
    required this.elevation1,
    required this.elevation2,
    required this.elevation3,
    required this.blurSm,
    required this.blurMd,
    required this.blurLg,
    required this.blurXl,
    required this.iconXs,
    required this.iconSm,
    required this.iconMd,
    required this.iconLg,
    required this.iconXl,
    required this.iconLineWidth,
    required this.borderHairline,
    required this.borderDefault,
    required this.borderEmphasis,
    required this.curveEntrance,
    required this.curveDecel,
    required this.curveExit,
    required this.typography,
  });

  final Brightness scheme;

  // ── Surfaces ──────────────────────────────────────────────────────────
  final Color canvas;
  final Color canvasDeep;
  final Color surface;
  final Color surfaceMuted;
  final Color surfaceSunken;
  final Color hairline;
  final Color hairlineStrong;

  // ── Inks ─────────────────────────────────────────────────────────────
  final Color ink;
  final Color inkSoft;
  final Color inkMute;
  final Color onDark;
  final Color onDarkSoft;

  // ── Brand accents ────────────────────────────────────────────────────
  final Color rose;
  final Color roseDeep;
  final Color roseInk;
  final Color roseMist;
  final Color roseVeil;
  final Color blush;
  final Color lavender;
  final Color lavenderSoft;
  final Color lavenderDeep;
  final Color gold;
  final Color goldSoft;
  final Color wine;
  final Color brown;

  // ── Night scenes ─────────────────────────────────────────────────────
  final Color nightSky;
  final Color nightSurface;
  final Color nightElevated;
  final Color nightHairline;

  // ── Semantics ────────────────────────────────────────────────────────
  final Color success;
  final Color warning;
  final Color danger;

  // ── Shape ────────────────────────────────────────────────────────────
  final double radiusXs;
  final double radiusSm;
  final double radiusMd;
  final double radiusLg;
  final double radiusXl;
  final double radiusPill;

  // ── Rhythm ───────────────────────────────────────────────────────────
  final double spaceXs;
  final double spaceSm;
  final double spaceMd;
  final double spaceLg;
  final double spaceXl;
  final double space2xl;
  final double space3xl;
  final double gutter;
  final double cardPadding;
  final double tapTarget;

  // ── Motion ───────────────────────────────────────────────────────────
  final Duration durationFast;
  final Duration durationBase;
  final Duration durationSlow;
  final Curve curveStandard;
  final Curve curveEntrance;
  final Curve curveDecel;
  final Curve curveExit;

  // ── Depth / Elevation ────────────────────────────────────────────────
  final List<BoxShadow> elevation1; // card
  final List<BoxShadow> elevation2; // floating
  final List<BoxShadow> elevation3; // hero

  // ── Blur ────────────────────────────────────────────────────────────
  final double blurSm;
  final double blurMd;
  final double blurLg;
  final double blurXl;

  // ── Iconography ─────────────────────────────────────────────────────
  final double iconXs;
  final double iconSm;
  final double iconMd;
  final double iconLg;
  final double iconXl;
  final double iconLineWidth;

  // ── Border weights ──────────────────────────────────────────────────
  final double borderHairline;
  final double borderDefault;
  final double borderEmphasis;

  // ── Type ─────────────────────────────────────────────────────────────
  final ShuoType typography;

  // ── Compile-time palette mirrors ──────────────────────────────────────
  // Dart's const evaluator cannot read a `final` field of a const object,
  // so `ShuoTokens.light.ink` is not a valid const expression. These
  // `static const` mirrors are the compile-time source of truth for every
  // palette value; `light` / `dark` below are built from them, so there is
  // exactly one place where each colour value is written.
  static const Color lightCanvas = Color(0xFFF9F5F0);
  static const Color lightCanvasDeep = Color(0xFFF5EAE4);
  static const Color lightSurface = Color(0xFFFFFCFA);
  static const Color lightSurfaceMuted = Color(0xFFFBF3EE);
  static const Color lightSurfaceSunken = Color(0xFFF4E9E2);
  static const Color lightHairline = Color(0xFFE9DDDB);
  static const Color lightHairlineStrong = Color(0xFFDCC9C4);
  static const Color lightInk = Color(0xFF352D30);
  static const Color lightInkSoft = Color(0xFF5A4C4F);
  static const Color lightInkMute = Color(0xFF76686B);
  static const Color lightOnDark = Color(0xFFF3EBE3);
  static const Color lightOnDarkSoft = Color(0xFFB7A9A4);
  static const Color lightRose = Color(0xFF9F5A65);
  static const Color lightRoseDeep = Color(0xFF9A4F60);
  static const Color lightRoseInk = Color(0xFF7A3543);
  static const Color lightRoseMist = Color(0xFFF8E7E4);
  static const Color lightRoseVeil = Color(0xFFF8E1E1);
  static const Color lightBlush = Color(0xFFE7B9B1);
  static const Color lightLavender = Color(0xFFDCD6F0);
  static const Color lightLavenderSoft = Color(0xFFF3EFFB);
  static const Color lightLavenderDeep = Color(0xFF9C8FB8);
  static const Color lightGold = Color(0xFFC6A177);
  static const Color lightGoldSoft = Color(0xFFEED7B5);
  static const Color lightWine = Color(0xFF64464B);
  static const Color lightBrown = Color(0xFF76686B);
  static const Color lightNightSky = Color(0xFF151113);
  static const Color lightNightSurface = Color(0xFF1E191B);
  static const Color lightNightElevated = Color(0xFF262023);
  static const Color lightNightHairline = Color(0xFF3A3134);
  static const Color lightSuccess = Color(0xFF6F8F7F);
  static const Color lightWarning = Color(0xFFC6A177);
  static const Color lightDanger = Color(0xFFA03B43);

  static const Color darkCanvas = Color(0xFF151113);
  static const Color darkCanvasDeep = Color(0xFF191416);
  static const Color darkSurface = Color(0xFF1E191B);
  static const Color darkSurfaceMuted = Color(0xFF262023);
  static const Color darkSurfaceSunken = Color(0xFF322B2E);
  static const Color darkHairline = Color(0xFF3A3134);
  static const Color darkHairlineStrong = Color(0xFF4A4044);
  static const Color darkInk = Color(0xFFF3EBE3);
  static const Color darkInkSoft = Color(0xFFD5C8C1);
  static const Color darkInkMute = Color(0xFFB7A9A4);
  static const Color darkOnDark = Color(0xFFF3EBE3);
  static const Color darkOnDarkSoft = Color(0xFFB7A9A4);
  static const Color darkRose = Color(0xFFD99AA5);
  static const Color darkRoseDeep = Color(0xFFD99AA5);
  static const Color darkRoseInk = Color(0xFFF0C3CC);
  static const Color darkRoseMist = Color(0xFF3A262B);
  static const Color darkRoseVeil = Color(0xFF332126);
  static const Color darkBlush = Color(0xFF4A3036);
  static const Color darkLavender = Color(0xFFDCD6F0);
  static const Color darkLavenderSoft = Color(0xFF262033);
  static const Color darkLavenderDeep = Color(0xFFB3A6D2);
  static const Color darkGold = Color(0xFFD7B78C);
  static const Color darkGoldSoft = Color(0xFF3A3026);
  static const Color darkWine = Color(0xFF8F6B72);
  static const Color darkBrown = Color(0xFF9C8D93);
  static const Color darkNightSky = Color(0xFF151113);
  static const Color darkNightSurface = Color(0xFF1E191B);
  static const Color darkNightElevated = Color(0xFF262023);
  static const Color darkNightHairline = Color(0xFF3A3134);
  static const Color darkSuccess = Color(0xFF95B5A5);
  static const Color darkWarning = Color(0xFFDDBF94);
  static const Color darkDanger = Color(0xFFE39AA0);

  static const ShuoType _sharedType = ShuoType();

  /// v0.1.3 brand baseline, light.
  static const ShuoTokens light = ShuoTokens(
    scheme: Brightness.light,
    canvas: lightCanvas,
    canvasDeep: lightCanvasDeep,
    surface: lightSurface,
    surfaceMuted: lightSurfaceMuted,
    surfaceSunken: lightSurfaceSunken,
    hairline: lightHairline,
    hairlineStrong: lightHairlineStrong,
    ink: lightInk,
    inkSoft: lightInkSoft,
    inkMute: lightInkMute,
    onDark: lightOnDark,
    onDarkSoft: lightOnDarkSoft,
    rose: lightRose,
    roseDeep: lightRoseDeep,
    roseInk: lightRoseInk,
    roseMist: lightRoseMist,
    roseVeil: lightRoseVeil,
    blush: lightBlush,
    lavender: lightLavender,
    lavenderSoft: lightLavenderSoft,
    lavenderDeep: lightLavenderDeep,
    gold: lightGold,
    goldSoft: lightGoldSoft,
    wine: lightWine,
    brown: lightBrown,
    nightSky: lightNightSky,
    nightSurface: lightNightSurface,
    nightElevated: lightNightElevated,
    nightHairline: lightNightHairline,
    success: lightSuccess,
    warning: lightWarning,
    danger: lightDanger,
    radiusXs: 6,
    radiusSm: 10,
    radiusMd: 14,
    radiusLg: 18,
    radiusXl: 22,
    radiusPill: 999,
    spaceXs: 4,
    spaceSm: 8,
    spaceMd: 12,
    spaceLg: 16,
    spaceXl: 20,
    space2xl: 24,
    space3xl: 32,
    gutter: 20,
    cardPadding: 20,
    tapTarget: 48,
    durationFast: Duration(milliseconds: 140),
    durationBase: Duration(milliseconds: 220),
    durationSlow: Duration(milliseconds: 380),
    curveStandard: Curves.easeOutCubic,
    curveEntrance: Curves.easeOutCubic,
    curveDecel: Curves.easeOutQuart,
    curveExit: Curves.easeInQuad,
    elevation1: [
      BoxShadow(
        color: Color(0x0A3E2A30),
        offset: Offset(0, 8),
        blurRadius: 22,
        spreadRadius: -16,
      ),
    ],
    elevation2: [
      BoxShadow(
        color: Color(0x143E2A30),
        offset: Offset(0, 14),
        blurRadius: 28,
        spreadRadius: -16,
      ),
    ],
    elevation3: [
      BoxShadow(
        color: Color(0x143E2A30),
        offset: Offset(0, 16),
        blurRadius: 30,
        spreadRadius: -14,
      ),
      BoxShadow(color: Color(0x07000000), offset: Offset(0, 2), blurRadius: 8),
    ],
    blurSm: 6,
    blurMd: 12,
    blurLg: 20,
    blurXl: 40,
    iconXs: 12,
    iconSm: 16,
    iconMd: 20,
    iconLg: 24,
    iconXl: 32,
    iconLineWidth: 1.6,
    borderHairline: 0.6,
    borderDefault: 1.0,
    borderEmphasis: 1.4,
    typography: _sharedType,
  );

  /// v0.1.3 brand baseline, night surfaces.
  static const ShuoTokens dark = ShuoTokens(
    scheme: Brightness.dark,
    canvas: darkCanvas,
    canvasDeep: darkCanvasDeep,
    surface: darkSurface,
    surfaceMuted: darkSurfaceMuted,
    surfaceSunken: darkSurfaceSunken,
    hairline: darkHairline,
    hairlineStrong: darkHairlineStrong,
    ink: darkInk,
    inkSoft: darkInkSoft,
    inkMute: darkInkMute,
    onDark: darkOnDark,
    onDarkSoft: darkOnDarkSoft,
    rose: darkRose,
    roseDeep: darkRoseDeep,
    roseInk: darkRoseInk,
    roseMist: darkRoseMist,
    roseVeil: darkRoseVeil,
    blush: darkBlush,
    lavender: darkLavender,
    lavenderSoft: darkLavenderSoft,
    lavenderDeep: darkLavenderDeep,
    gold: darkGold,
    goldSoft: darkGoldSoft,
    wine: darkWine,
    brown: darkBrown,
    nightSky: darkNightSky,
    nightSurface: darkNightSurface,
    nightElevated: darkNightElevated,
    nightHairline: darkNightHairline,
    success: darkSuccess,
    warning: darkWarning,
    danger: darkDanger,
    radiusXs: 6,
    radiusSm: 10,
    radiusMd: 14,
    radiusLg: 18,
    radiusXl: 22,
    radiusPill: 999,
    spaceXs: 4,
    spaceSm: 8,
    spaceMd: 12,
    spaceLg: 16,
    spaceXl: 20,
    space2xl: 24,
    space3xl: 32,
    gutter: 20,
    cardPadding: 20,
    tapTarget: 48,
    durationFast: Duration(milliseconds: 140),
    durationBase: Duration(milliseconds: 220),
    durationSlow: Duration(milliseconds: 380),
    curveStandard: Curves.easeOutCubic,
    curveEntrance: Curves.easeOutCubic,
    curveDecel: Curves.easeOutQuart,
    curveExit: Curves.easeInQuad,
    elevation1: [
      BoxShadow(
        color: Color(0x24000000),
        offset: Offset(0, 8),
        blurRadius: 22,
        spreadRadius: -16,
      ),
    ],
    elevation2: [
      BoxShadow(
        color: Color(0x33000000),
        offset: Offset(0, 14),
        blurRadius: 26,
        spreadRadius: -14,
      ),
    ],
    elevation3: [
      BoxShadow(
        color: Color(0x33000000),
        offset: Offset(0, 16),
        blurRadius: 30,
        spreadRadius: -14,
      ),
    ],
    blurSm: 6,
    blurMd: 12,
    blurLg: 20,
    blurXl: 40,
    iconXs: 12,
    iconSm: 16,
    iconMd: 20,
    iconLg: 24,
    iconXl: 32,
    iconLineWidth: 1.6,
    borderHairline: 0.6,
    borderDefault: 1.0,
    borderEmphasis: 1.4,
    typography: _sharedType,
  );

  static ShuoTokens of(BuildContext context) {
    final theme = Theme.of(context);
    final ext = theme.extension<ShuoTokens>();
    if (ext != null) return ext;
    // Widget tests and standalone widget previews can mount a bare ThemeData;
    // fall back to the matching shipped token set instead of failing the build.
    return theme.brightness == Brightness.dark ? dark : light;
  }

  /// Convenience: the surrounding night scene wants light-on-dark inks no
  /// matter which theme is active.
  Color get sceneInk => onDark;
  Color get sceneInkSoft => onDarkSoft;

  // ── Backward-compatible aliases ───────────────────────────────────────
  List<BoxShadow> get shadowCard => elevation1;
  List<BoxShadow> get shadowHero => elevation3;

  // ── UI 2.2 / 2.3 derived roles (no second palette, no new source of truth) ──
  Duration get durationPage => const Duration(milliseconds: 240);
  Duration get durationDialog => const Duration(milliseconds: 280);
  Curve get curveEmphasized => curveDecel;

  /// A very restrained top-left sheen for hero surfaces. It is intentionally
  /// low-alpha: the paper remains opaque and the content remains the focus.
  LinearGradient get cardSheen => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      scheme == Brightness.dark
          ? roseMist.withValues(alpha: 0.44)
          : roseMist.withValues(alpha: 0.62),
      surface.withValues(alpha: 0.96),
    ],
  );

  @override
  ShuoTokens copyWith({
    Brightness? scheme,
    Color? canvas,
    Color? canvasDeep,
    Color? surface,
    Color? surfaceMuted,
    Color? surfaceSunken,
    Color? hairline,
    Color? hairlineStrong,
    Color? ink,
    Color? inkSoft,
    Color? inkMute,
    Color? onDark,
    Color? onDarkSoft,
    Color? rose,
    Color? roseDeep,
    Color? roseInk,
    Color? roseMist,
    Color? roseVeil,
    Color? blush,
    Color? lavender,
    Color? lavenderSoft,
    Color? lavenderDeep,
    Color? gold,
    Color? goldSoft,
    Color? wine,
    Color? brown,
    Color? nightSky,
    Color? nightSurface,
    Color? nightElevated,
    Color? nightHairline,
    Color? success,
    Color? warning,
    Color? danger,
    double? radiusXs,
    double? radiusSm,
    double? radiusMd,
    double? radiusLg,
    double? radiusXl,
    double? radiusPill,
    double? spaceXs,
    double? spaceSm,
    double? spaceMd,
    double? spaceLg,
    double? spaceXl,
    double? space2xl,
    double? space3xl,
    double? gutter,
    double? cardPadding,
    double? tapTarget,
    Duration? durationFast,
    Duration? durationBase,
    Duration? durationSlow,
    Curve? curveStandard,
    Curve? curveEntrance,
    Curve? curveDecel,
    Curve? curveExit,
    List<BoxShadow>? elevation1,
    List<BoxShadow>? elevation2,
    List<BoxShadow>? elevation3,
    double? blurSm,
    double? blurMd,
    double? blurLg,
    double? blurXl,
    double? iconXs,
    double? iconSm,
    double? iconMd,
    double? iconLg,
    double? iconXl,
    double? iconLineWidth,
    double? borderHairline,
    double? borderDefault,
    double? borderEmphasis,
    ShuoType? typography,
  }) {
    return ShuoTokens(
      scheme: scheme ?? this.scheme,
      canvas: canvas ?? this.canvas,
      canvasDeep: canvasDeep ?? this.canvasDeep,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      surfaceSunken: surfaceSunken ?? this.surfaceSunken,
      hairline: hairline ?? this.hairline,
      hairlineStrong: hairlineStrong ?? this.hairlineStrong,
      ink: ink ?? this.ink,
      inkSoft: inkSoft ?? this.inkSoft,
      inkMute: inkMute ?? this.inkMute,
      onDark: onDark ?? this.onDark,
      onDarkSoft: onDarkSoft ?? this.onDarkSoft,
      rose: rose ?? this.rose,
      roseDeep: roseDeep ?? this.roseDeep,
      roseInk: roseInk ?? this.roseInk,
      roseMist: roseMist ?? this.roseMist,
      roseVeil: roseVeil ?? this.roseVeil,
      blush: blush ?? this.blush,
      lavender: lavender ?? this.lavender,
      lavenderSoft: lavenderSoft ?? this.lavenderSoft,
      lavenderDeep: lavenderDeep ?? this.lavenderDeep,
      gold: gold ?? this.gold,
      goldSoft: goldSoft ?? this.goldSoft,
      wine: wine ?? this.wine,
      brown: brown ?? this.brown,
      nightSky: nightSky ?? this.nightSky,
      nightSurface: nightSurface ?? this.nightSurface,
      nightElevated: nightElevated ?? this.nightElevated,
      nightHairline: nightHairline ?? this.nightHairline,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      radiusXs: radiusXs ?? this.radiusXs,
      radiusSm: radiusSm ?? this.radiusSm,
      radiusMd: radiusMd ?? this.radiusMd,
      radiusLg: radiusLg ?? this.radiusLg,
      radiusXl: radiusXl ?? this.radiusXl,
      radiusPill: radiusPill ?? this.radiusPill,
      spaceXs: spaceXs ?? this.spaceXs,
      spaceSm: spaceSm ?? this.spaceSm,
      spaceMd: spaceMd ?? this.spaceMd,
      spaceLg: spaceLg ?? this.spaceLg,
      spaceXl: spaceXl ?? this.spaceXl,
      space2xl: space2xl ?? this.space2xl,
      space3xl: space3xl ?? this.space3xl,
      gutter: gutter ?? this.gutter,
      cardPadding: cardPadding ?? this.cardPadding,
      tapTarget: tapTarget ?? this.tapTarget,
      durationFast: durationFast ?? this.durationFast,
      durationBase: durationBase ?? this.durationBase,
      durationSlow: durationSlow ?? this.durationSlow,
      curveStandard: curveStandard ?? this.curveStandard,
      curveEntrance: curveEntrance ?? this.curveEntrance,
      curveDecel: curveDecel ?? this.curveDecel,
      curveExit: curveExit ?? this.curveExit,
      elevation1: elevation1 ?? this.elevation1,
      elevation2: elevation2 ?? this.elevation2,
      elevation3: elevation3 ?? this.elevation3,
      blurSm: blurSm ?? this.blurSm,
      blurMd: blurMd ?? this.blurMd,
      blurLg: blurLg ?? this.blurLg,
      blurXl: blurXl ?? this.blurXl,
      iconXs: iconXs ?? this.iconXs,
      iconSm: iconSm ?? this.iconSm,
      iconMd: iconMd ?? this.iconMd,
      iconLg: iconLg ?? this.iconLg,
      iconXl: iconXl ?? this.iconXl,
      iconLineWidth: iconLineWidth ?? this.iconLineWidth,
      borderHairline: borderHairline ?? this.borderHairline,
      borderDefault: borderDefault ?? this.borderDefault,
      borderEmphasis: borderEmphasis ?? this.borderEmphasis,
      typography: typography ?? this.typography,
    );
  }

  @override
  ShuoTokens lerp(ThemeExtension<ShuoTokens>? other, double t) {
    if (other is! ShuoTokens) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return ShuoTokens(
      scheme: t < 0.5 ? scheme : other.scheme,
      canvas: mix(canvas, other.canvas),
      canvasDeep: mix(canvasDeep, other.canvasDeep),
      surface: mix(surface, other.surface),
      surfaceMuted: mix(surfaceMuted, other.surfaceMuted),
      surfaceSunken: mix(surfaceSunken, other.surfaceSunken),
      hairline: mix(hairline, other.hairline),
      hairlineStrong: mix(hairlineStrong, other.hairlineStrong),
      ink: mix(ink, other.ink),
      inkSoft: mix(inkSoft, other.inkSoft),
      inkMute: mix(inkMute, other.inkMute),
      onDark: mix(onDark, other.onDark),
      onDarkSoft: mix(onDarkSoft, other.onDarkSoft),
      rose: mix(rose, other.rose),
      roseDeep: mix(roseDeep, other.roseDeep),
      roseInk: mix(roseInk, other.roseInk),
      roseMist: mix(roseMist, other.roseMist),
      roseVeil: mix(roseVeil, other.roseVeil),
      blush: mix(blush, other.blush),
      lavender: mix(lavender, other.lavender),
      lavenderSoft: mix(lavenderSoft, other.lavenderSoft),
      lavenderDeep: mix(lavenderDeep, other.lavenderDeep),
      gold: mix(gold, other.gold),
      goldSoft: mix(goldSoft, other.goldSoft),
      wine: mix(wine, other.wine),
      brown: mix(brown, other.brown),
      nightSky: mix(nightSky, other.nightSky),
      nightSurface: mix(nightSurface, other.nightSurface),
      nightElevated: mix(nightElevated, other.nightElevated),
      nightHairline: mix(nightHairline, other.nightHairline),
      success: mix(success, other.success),
      warning: mix(warning, other.warning),
      danger: mix(danger, other.danger),
      radiusXs: radiusXs,
      radiusSm: radiusSm,
      radiusMd: radiusMd,
      radiusLg: radiusLg,
      radiusXl: radiusXl,
      radiusPill: radiusPill,
      spaceXs: spaceXs,
      spaceSm: spaceSm,
      spaceMd: spaceMd,
      spaceLg: spaceLg,
      spaceXl: spaceXl,
      space2xl: space2xl,
      space3xl: space3xl,
      gutter: gutter,
      cardPadding: cardPadding,
      tapTarget: tapTarget,
      durationFast: durationFast,
      durationBase: durationBase,
      durationSlow: durationSlow,
      curveStandard: curveStandard,
      curveEntrance: curveEntrance,
      curveDecel: curveDecel,
      curveExit: curveExit,
      elevation1: elevation1,
      elevation2: elevation2,
      elevation3: elevation3,
      blurSm: blurSm,
      blurMd: blurMd,
      blurLg: blurLg,
      blurXl: blurXl,
      iconXs: iconXs,
      iconSm: iconSm,
      iconMd: iconMd,
      iconLg: iconLg,
      iconXl: iconXl,
      iconLineWidth: iconLineWidth,
      borderHairline: borderHairline,
      borderDefault: borderDefault,
      borderEmphasis: borderEmphasis,
      typography: typography,
    );
  }
}

/// Type scale. Serif carries the brand voice; the sans stack carries data.
///
/// Sizes are the v0.1.3 editorial scale, tightened so that Chinese glyphs sit
/// on a consistent optical rhythm (display 30 / section 19 / body 15).
/// UI 2.3 adds noteTitle, commentName, commentBody and dateLabel so that
/// notes, comments and date metadata no longer need ad-hoc sizes.
@immutable
class ShuoType {
  const ShuoType();

  static const String serifFamily = 'NotoSerifSC';
  static const List<String> serifFallback = <String>[
    'Noto Serif CJK SC',
    'Noto Serif',
    'Songti SC',
    'serif',
  ];

  TextStyle get display => const TextStyle(
    fontFamily: serifFamily,
    fontFamilyFallback: serifFallback,
    fontSize: 30,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.4,
    height: 1.2,
  );

  TextStyle get displaySmall => const TextStyle(
    fontFamily: serifFamily,
    fontFamilyFallback: serifFallback,
    fontSize: 24,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    height: 1.24,
  );

  TextStyle get section => const TextStyle(
    fontFamily: serifFamily,
    fontFamilyFallback: serifFallback,
    fontSize: 19,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.1,
    height: 1.32,
  );

  TextStyle get cardTitle => const TextStyle(
    fontFamily: serifFamily,
    fontFamilyFallback: serifFallback,
    fontSize: 16.5,
    fontWeight: FontWeight.w600,
    height: 1.34,
  );

  TextStyle get noteTitle => const TextStyle(
    fontFamily: serifFamily,
    fontFamilyFallback: serifFallback,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.34,
  );

  TextStyle get body => const TextStyle(fontSize: 15, height: 1.6);

  TextStyle get bodySmall => const TextStyle(fontSize: 13, height: 1.58);

  TextStyle get caption => const TextStyle(fontSize: 12, height: 1.45);

  TextStyle get overline => const TextStyle(
    fontSize: 10.5,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.8,
    height: 1.2,
  );

  TextStyle get numeric => const TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.6,
    height: 1.1,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  TextStyle get numericHero => const TextStyle(
    fontFamily: serifFamily,
    fontFamilyFallback: serifFallback,
    fontSize: 38,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.8,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  TextStyle get bodyEmphasis =>
      const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.55);

  TextStyle get interactiveLabel => const TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.1,
    height: 1.25,
  );

  // ── UI 2.3 additions ────────────────────────────────────────────────
  TextStyle get commentName =>
      const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.4);

  TextStyle get commentBody => const TextStyle(fontSize: 14, height: 1.55);

  TextStyle get dateLabel => const TextStyle(fontSize: 12.5, height: 1.45);
}

extension ShuoTokensX on BuildContext {
  ShuoTokens get shuo => ShuoTokens.of(this);
}
