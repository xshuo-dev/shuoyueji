import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../shared/design/shuo_tokens.dart';

class AppTheme {
  // ─── 烁悦纪 · A1「情侣照片手帐」design tokens ────────────────────
  // 暖月白纸张、豆沙玫瑰、香槟金与燕麦棕。装饰只做细节，不铺满渐变。
  static const Color ink = ShuoTokens.lightInk;
  static const Color paper = ShuoTokens.lightSurface;
  static const Color midnight = ShuoTokens.darkNightSky;
  static const Color nightCard = Color(
    0xFF201A1D,
  ); // AppTheme-only，未纳入 ShuoTokens
  static const Color blush = ShuoTokens.lightBlush;
  static const Color berry = Color(0xFFC75A6A); // AppTheme-only，未纳入 ShuoTokens
  static const Color mint = Color(0xFF7E9B8C); // AppTheme-only，未纳入 ShuoTokens
  static const Color gold = ShuoTokens.lightGold;

  // ─── Light mode palette ────────────────────────────────────────────
  static const Color cream = ShuoTokens.lightCanvas;
  static const Color creamDark = ShuoTokens.lightCanvasDeep;
  static const Color blushMist = ShuoTokens.lightRoseMist;
  static const Color blushLight = ShuoTokens.lightRoseVeil;
  static const Color blushAccent = berry; // 与 berry 同值，别名引用
  static const Color peach = Color(0xFFE3C4A9); // AppTheme-only，未纳入 ShuoTokens
  static const Color peachLight = Color(
    0xFFF7EBDD,
  ); // AppTheme-only，未纳入 ShuoTokens
  static const Color fog = Color(0xFFD9CFD4); // AppTheme-only，未纳入 ShuoTokens
  static const Color fogLight = Color(
    0xFFEFE9EB,
  ); // AppTheme-only，未纳入 ShuoTokens
  static const Color sage = mint; // 与 mint 同值，别名引用
  static const Color sageLight = Color(
    0xFFDDE8E1,
  ); // AppTheme-only，未纳入 ShuoTokens
  static const Color warmGray50 = ShuoTokens.lightSurfaceMuted;
  static const Color warmGray100 = ShuoTokens.lightSurfaceSunken;
  static const Color warmGray200 = Color(
    0xFFE8D9D2,
  ); // AppTheme-only，未纳入 ShuoTokens
  static const Color warmGray400 = Color(
    0xFFB3A49A,
  ); // AppTheme-only，未纳入 ShuoTokens
  static const Color warmGray600 = ShuoTokens.lightBrown;

  /// Slightly deeper secondary ink for copy that sits directly on the scene
  /// backgrounds; keeps small text above the 4.5:1 contrast target.
  static const Color subtitleInk = ShuoTokens.lightInkSoft;
  static const Color warmGray800 = ShuoTokens.lightInk;
  static const Color warmWhite = ShuoTokens.lightSurface;

  // ─── Dark mode palette ─────────────────────────────────────────────
  static const Color deepNight = ShuoTokens.darkNightSky;
  static const Color nightSurface = ShuoTokens.darkNightSurface;
  static const Color nightElevated = ShuoTokens.darkNightElevated;
  static const Color nightMuted = ShuoTokens.darkSurfaceSunken;
  static const Color darkBlush = ShuoTokens.darkBlush;
  static const Color darkBlushAccent = ShuoTokens.darkRose;
  static const Color darkPeach = Color(
    0xFFE3C4A9,
  ); // AppTheme-only，未纳入 ShuoTokens
  static const Color darkFog = ShuoTokens.darkBrown;
  static const Color darkSage = Color(
    0xFF87A093,
  ); // AppTheme-only，未纳入 ShuoTokens
  static const Color nightBorder = ShuoTokens.darkNightHairline;
  static const Color nightBorderLight = ShuoTokens.darkHairlineStrong;
  static const Color warmWhite90 = ShuoTokens.darkInk;
  static const Color warmWhite60 = ShuoTokens.darkInkMute;
  static const Color warmWhite25 = Color(
    0xFF74666A,
  ); // AppTheme-only，未纳入 ShuoTokens

  // ─── Semantic colors ───────────────────────────────────────────────
  static const Color success = ShuoTokens.lightSuccess;
  static const Color successDark = ShuoTokens.darkSuccess;
  static const Color warning = ShuoTokens.lightGold;
  static const Color lavender = ShuoTokens.lightLavender;
  static const Color lavenderSoft = ShuoTokens.lightLavenderSoft;
  static const Color lavenderDeep = ShuoTokens.lightLavenderDeep;
  static const Color roseMist = ShuoTokens.lightRoseMist;
  static const Color warningDark = ShuoTokens.darkWarning;

  // ─── 语义令牌（新页面优先使用） ─────────────────────────────────────
  static const Color canvas = ShuoTokens.lightCanvas;
  static const Color surface = ShuoTokens.lightSurface;
  static const Color surfaceMuted = ShuoTokens.lightSurfaceMuted;
  static const Color textPrimary = ShuoTokens.lightInk;
  static const Color textSecondary = ShuoTokens.lightBrown;
  static const Color hairline = ShuoTokens.lightHairline;
  static const Color brown = ShuoTokens.lightBrown;
  static const Color wine = ShuoTokens.lightWine;
  static const Color wineDeep = Color(
    0xFF6E3442,
  ); // AppTheme-only，未纳入 ShuoTokens
  static const Color champagne = ShuoTokens.lightGold;
  static const Color goldSoft = ShuoTokens.lightGoldSoft;
  static const Color rose = ShuoTokens.lightRose;
  static const Color roseDeep = ShuoTokens.lightRoseDeep;
  static const Color roseInk = ShuoTokens.lightRoseInk;

  // ─── Typography ────────────────────────────────────────────────────
  static const String serifFamily = 'NotoSerifSC';
  static const List<String> serifFallback = [
    'Noto Serif CJK SC',
    'Noto Serif',
    'Songti SC',
    'serif',
  ];

  static const TextStyle displaySerif = TextStyle(
    fontFamily: serifFamily,
    fontFamilyFallback: serifFallback,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.5,
    height: 1.05,
  );

  static const TextStyle labelOverline = TextStyle(
    fontSize: 10,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.8,
    height: 1.2,
  );

  // ─── Us-page hero & surface colors ──────────────────────────────────
  static const Color heroBlushLight = Color(
    0xFF5B3B43,
  ); // AppTheme-only，未纳入 ShuoTokens
  static const Color heroPeachLight = Color(
    0xFF4A3038,
  ); // AppTheme-only，未纳入 ShuoTokens
  static const Color heroFogLight = Color(
    0xFF3E2A30,
  ); // AppTheme-only，未纳入 ShuoTokens
  static const Color heroCreamOverlay = Color(
    0xFFFDF8F3,
  ); // AppTheme-only，未纳入 ShuoTokens

  static const Color heroDeepPurple = Color(
    0xFF241A1E,
  ); // AppTheme-only，未纳入 ShuoTokens
  static const Color heroNightAccent = Color(
    0xFF2E2024,
  ); // AppTheme-only，未纳入 ShuoTokens
  static const Color heroGlowPurple = Color(
    0xFF8A5B64,
  ); // AppTheme-only，未纳入 ShuoTokens
  static const Color heroGlowBlush = ShuoTokens.lightGold;

  static const Color cardSurfaceLight = ShuoTokens.lightSurface;
  static const Color cardBorderLight = Color(0x1A000000);
  static const Color cardBorderDark = Color(0x30FFFFFF);
  static const Color surfaceBorderLight = Color(0x26DED2C7);
  static const Color surfaceBorderLightSoft = Color(0x1FE9DDDB);
  static const Color surfaceBorderLightStrong = Color(0x33C6A177);
  static const Color surfaceBorderDark = Color(0x2ED7B78C);
  static const Color surfaceBorderDarkSoft = Color(0x24F3EBE3);
  static const Color surfaceBorderDarkStrong = Color(0x40D7B78C);

  // ─── Gradients ─────────────────────────────────────────────────────
  static const LinearGradient pageBackgroundLight = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFFFF9F5), Color(0xFFFBF1EE), Color(0xFFFFF9F5)],
    stops: [0, 0.42, 1],
  );

  static const LinearGradient pageBackgroundDark = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF151113), Color(0xFF191416), Color(0xFF121012)],
    stops: [0, 0.45, 1],
  );

  static const RadialGradient pageAtmosphereLight = RadialGradient(
    center: Alignment(0.92, -0.98),
    radius: 1.25,
    colors: [Color(0x2AF3D9DE), Color(0x18DCD6F0), Color(0x00FFF7F3)],
    stops: [0, 0.52, 1],
  );

  static const RadialGradient pageAtmosphereDark = RadialGradient(
    center: Alignment(0.8, -0.9),
    radius: 1.15,
    colors: [Color(0x248A5B64), Color(0x10C6A177), Color(0x00151113)],
    stops: [0, 0.55, 1],
  );

  static const LinearGradient authBackgroundLight = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFF9F5), Color(0xFFF6E9ED)],
  );

  static const LinearGradient authBackgroundDark = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF151113), Color(0xFF1E191B)],
  );

  static const LinearGradient heroGradientLight = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF5B3B43), Color(0xFF3E2A30)],
  );

  static const LinearGradient heroGradientDark = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF2C1E23), Color(0xFF1B1417)],
  );

  static const RadialGradient heroAtmosphereLight = RadialGradient(
    center: Alignment(0.82, -0.72),
    radius: 1.05,
    colors: [Color(0x38C6A177), Color(0x14AD6671), Color(0x005B3B43)],
    stops: [0, 0.5, 1],
  );

  static const RadialGradient heroAtmosphereDark = RadialGradient(
    center: Alignment(0.8, -0.7),
    radius: 1.0,
    colors: [Color(0x33C6A177), Color(0x1A8A5B64), Color(0x002C1E23)],
    stops: [0, 0.52, 1],
  );

  static const LinearGradient surfaceCardGradientLight = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFFDFB), Color(0xFFFDF6F2)],
  );

  static const LinearGradient surfaceCardGradientLightAlt = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFEF9F6), Color(0xFFF9EFEB)],
  );

  static const LinearGradient surfaceCardGradientLightTertiary = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFFCFA), Color(0xFFF3E9E1)],
  );

  static const LinearGradient surfaceCardGradientDark = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF221C1F), Color(0xFF1B1618)],
  );

  static const LinearGradient surfaceCardGradientDarkAlt = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF262023), Color(0xFF1B1618)],
  );

  static const LinearGradient surfaceCardGradientDarkTertiary = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF2A2225), Color(0xFF1B1618)],
  );

  static const LinearGradient surfaceInsetGradientLight = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF7F1EA), Color(0xFFF2E8DF)],
  );

  static const LinearGradient surfaceInsetGradientDark = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF251F22), Color(0xFF1C1719)],
  );

  // ─── Auth decorative accents ───────────────────────────────────────
  static const Color authAccentCircleLight1 = Color(0xFFE8D2CD);
  static const Color authAccentCircleLight2 = Color(0xFFEADDCB);
  static const Color authAccentCircleDark1 = Color(0xFF3A2A2F);
  static const Color authAccentCircleDark2 = Color(0xFF2A2225);

  // ─── Spacing ───────────────────────────────────────────────────────
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 12;
  static const double spaceLg = 16;
  static const double spaceXl = 20;
  static const double space2xl = 24;
  static const double space3xl = 32;
  static const double space4xl = 48;

  // ─── Border radius ─────────────────────────────────────────────────
  static const double radiusSm = 10;
  static const double radiusMd = 14;
  static const double radiusLg = 18;
  static const double radiusXl = 22;
  static const double radius2xl = 26;
  static const double radiusFull = 999;

  // ─── Shadow ────────────────────────────────────────────────────────
  static const List<BoxShadow> shadowSm = [
    BoxShadow(color: Color(0x0A000000), offset: Offset(0, 2), blurRadius: 8),
  ];

  static List<BoxShadow> shadowHeroLight = [
    BoxShadow(
      color: const Color(0xFF3E2A30).withValues(alpha: 0.18),
      blurRadius: 28,
      offset: const Offset(0, 16),
      spreadRadius: -12,
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.06),
      blurRadius: 10,
      offset: const Offset(0, 4),
    ),
  ];

  static List<BoxShadow> shadowHeroDark = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.3),
      blurRadius: 24,
      offset: const Offset(0, 14),
      spreadRadius: -8,
    ),
  ];

  static const List<BoxShadow> shadowCardLight = [
    BoxShadow(
      color: Color(0x0A3E2A30),
      offset: Offset(0, 6),
      blurRadius: 18,
      spreadRadius: -14,
    ),
  ];

  static const List<BoxShadow> shadowCardLightSoft = [
    BoxShadow(
      color: Color(0x0A3E2A30),
      offset: Offset(0, 10),
      blurRadius: 24,
      spreadRadius: -18,
    ),
  ];

  static const List<BoxShadow> shadowCardLightStrong = [
    BoxShadow(
      color: Color(0x0F3E2A30),
      offset: Offset(0, 14),
      blurRadius: 30,
      spreadRadius: -20,
    ),
    BoxShadow(color: Color(0x05000000), offset: Offset(0, 2), blurRadius: 8),
  ];

  static const List<BoxShadow> shadowCardDark = [
    BoxShadow(
      color: Color(0x24000000),
      offset: Offset(0, 6),
      blurRadius: 18,
      spreadRadius: -14,
    ),
  ];

  static const List<BoxShadow> shadowCardDarkSoft = [
    BoxShadow(
      color: Color(0x2E000000),
      offset: Offset(0, 12),
      blurRadius: 26,
      spreadRadius: -18,
    ),
  ];

  static const List<BoxShadow> shadowCardDarkStrong = [
    BoxShadow(
      color: Color(0x38000000),
      offset: Offset(0, 16),
      blurRadius: 32,
      spreadRadius: -20,
    ),
    BoxShadow(
      color: Color(0x1AC6A177),
      offset: Offset(0, 0),
      blurRadius: 16,
      spreadRadius: -12,
    ),
  ];

  // ─── Theme builders ────────────────────────────────────────────────

  static ThemeData get light {
    return _buildTheme(
      colorScheme: const ColorScheme(
        brightness: Brightness.light,
        primary: Color(0xFF9A4F60),
        onPrimary: warmWhite,
        primaryContainer: blushMist,
        onPrimaryContainer: Color(0xFF6B2F3B),
        secondary: Color(0xFF8F7D7D),
        onSecondary: warmWhite,
        secondaryContainer: Color(0xFFF3E4DA),
        onSecondaryContainer: Color(0xFF4A332C),
        tertiary: Color(0xFFB9AEDD),
        onTertiary: Color(0xFF352A1C),
        tertiaryContainer: Color(0xFFF3EFFB),
        onTertiaryContainer: Color(0xFF4A3820),
        error: Color(0xFFA03B43),
        onError: Colors.white,
        errorContainer: Color(0xFFF4DADB),
        onErrorContainer: Color(0xFF481318),
        surface: cream,
        onSurface: ink,
        onSurfaceVariant: warmGray600,
        outline: warmGray200,
        outlineVariant: hairline,
        shadow: Color(0x1A352D30),
        surfaceContainerHighest: warmGray100,
        surfaceContainerHigh: warmGray50,
        surfaceContainer: warmWhite,
      ),
      scaffoldColor: cream,
      cardColor: warmWhite,
      navBackground: Color(0xFFFFF9F6),
      navIndicatorColor: Color(0xFFF6E3E7),
    );
  }

  static ThemeData get dark {
    return _buildTheme(
      colorScheme: const ColorScheme(
        brightness: Brightness.dark,
        primary: Color(0xFFD894A0),
        onPrimary: Color(0xFF3A1D24),
        primaryContainer: darkBlush,
        onPrimaryContainer: Color(0xFFF6E3E6),
        secondary: Color(0xFF9FB8AC),
        onSecondary: Color(0xFF1E3029),
        secondaryContainer: Color(0xFF2C4038),
        onSecondaryContainer: sageLight,
        tertiary: Color(0xFFD7B78C),
        onTertiary: Color(0xFF352A1C),
        tertiaryContainer: Color(0xFF3F3225),
        onTertiaryContainer: peachLight,
        error: Color(0xFFF2B8B5),
        onError: Color(0xFF601410),
        errorContainer: Color(0xFF8C1D18),
        onErrorContainer: Color(0xFFF9DEDC),
        surface: deepNight,
        onSurface: warmWhite90,
        onSurfaceVariant: warmWhite60,
        outline: nightBorderLight,
        outlineVariant: nightBorder,
        shadow: Color(0x55000000),
        surfaceContainerHighest: nightMuted,
        surfaceContainerHigh: nightElevated,
        surfaceContainer: nightSurface,
      ),
      scaffoldColor: deepNight,
      cardColor: nightElevated,
      navBackground: const Color(0xFF171315),
      navIndicatorColor: darkBlush,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme colorScheme,
    required Color scaffoldColor,
    required Color cardColor,
    required Color navBackground,
    required Color navIndicatorColor,
  }) {
    final isLight = colorScheme.brightness == Brightness.light;
    final textColor = colorScheme.onSurface;
    final mutedTextColor = colorScheme.onSurfaceVariant;

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldColor,

      // ── Branded chrome ──────────────────────────────────────────
      // Design tokens are the single source of truth for the visual language;
      // widgets read them through `context.shuo`. No ink ripples on branded
      // surfaces: taps answer with the house pressable (scale + sink).
      extensions: <ThemeExtension<dynamic>>[
        isLight ? ShuoTokens.light : ShuoTokens.dark,
      ],
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: isLight
          ? blushMist.withValues(alpha: 0.55)
          : darkBlush.withValues(alpha: 0.45),
      hoverColor: isLight
          ? blushMist.withValues(alpha: 0.35)
          : darkBlush.withValues(alpha: 0.30),
      focusColor: isLight
          ? roseDeep.withValues(alpha: 0.24)
          : warmWhite90.withValues(alpha: 0.18),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,

      // ── AppBar ───────────────────────────────────────────────────
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: textColor,
        titleTextStyle: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
          statusBarBrightness: isLight ? Brightness.light : Brightness.dark,
        ),
      ),

      // ── Page transitions ────────────────────────────────────────
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
        },
      ),

      // ── Bottom sheets ───────────────────────────────────────────
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardColor,
        modalBackgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(radiusXl + 4),
          ),
        ),
      ),

      // ── Cards ────────────────────────────────────────────────────
      cardTheme: CardThemeData(
        elevation: 0,
        color: cardColor,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusXl),
          side: BorderSide(
            color: isLight ? hairline : colorScheme.outlineVariant,
          ),
        ),
      ),

      // ── Filled buttons ───────────────────────────────────────────
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusFull),
          ),
        ),
      ),

      // ── Outlined buttons ─────────────────────────────────────────
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colorScheme.primary,
          side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.35)),
          backgroundColor: isLight ? Colors.white.withValues(alpha: 0.6) : null,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusFull),
          ),
        ),
      ),

      // ── Text buttons ─────────────────────────────────────────────
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colorScheme.primary,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
        ),
      ),

      // ── Dialogs ──────────────────────────────────────────────────
      dialogTheme: DialogThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusXl + 4),
          side: BorderSide(
            color: isLight ? hairline : colorScheme.outlineVariant,
          ),
        ),
        titleTextStyle: TextStyle(
          fontFamily: serifFamily,
          fontFamilyFallback: serifFallback,
          fontSize: 21,
          fontWeight: FontWeight.w600,
          height: 1.3,
          color: textColor,
        ),
        contentTextStyle: TextStyle(
          fontSize: 14,
          height: 1.6,
          color: mutedTextColor,
        ),
      ),

      // ── Snackbars ────────────────────────────────────────────────
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isLight ? ink : nightElevated,
        contentTextStyle: TextStyle(
          color: isLight ? warmWhite : warmWhite90,
          fontSize: 13.5,
          height: 1.45,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg),
        ),
        insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
      ),

      // ── Chips ────────────────────────────────────────────────────
      chipTheme: ChipThemeData(
        selectedColor: isLight ? blushLight : darkBlush,
        backgroundColor: Colors.transparent,
        labelStyle: TextStyle(
          color: mutedTextColor,
          fontWeight: FontWeight.w500,
          fontSize: 12.5,
        ),
        secondaryLabelStyle: TextStyle(
          color: isLight ? wineDeep : const Color(0xFFF6E3E6),
          fontWeight: FontWeight.w600,
          fontSize: 12.5,
        ),
        side: BorderSide(color: colorScheme.outlineVariant),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusFull),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      ),

      // ── Input fields ─────────────────────────────────────────────
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isLight ? surfaceMuted : nightSurface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusLg),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusLg),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusLg),
          borderSide: BorderSide(
            // 0.9 alpha keeps the focus ring above the 3:1 non-text contrast
            // floor against the cream canvas (0.75 measured 2.98:1).
            color: colorScheme.primary.withValues(alpha: 0.9),
            width: 1.4,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusLg),
          borderSide: BorderSide(color: colorScheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusLg),
          borderSide: BorderSide(color: colorScheme.error, width: 1.4),
        ),
        labelStyle: TextStyle(color: mutedTextColor, fontSize: 14),
        hintStyle: TextStyle(
          color: mutedTextColor.withValues(alpha: 0.65),
          fontSize: 14,
        ),
      ),

      // ── ListTile ─────────────────────────────────────────────────
      listTileTheme: ListTileThemeData(
        iconColor: colorScheme.primary,
        textColor: textColor,
      ),

      // ── Navigation bar ───────────────────────────────────────────
      // Branded tab bar: soft rose tile instead of the stock M3 pill, serif
      // labels, hairline-free flat surface (the shell draws its own seam).
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: navBackground,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        indicatorColor: isLight
            ? navIndicatorColor.withValues(alpha: 0.85)
            : navIndicatorColor.withValues(alpha: 0.40),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
        ),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.selected)
                ? (isLight ? roseInk : const Color(0xFFF0C3CC))
                : (isLight ? warmGray600 : warmWhite60),
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
            fontSize: 11.5,
            letterSpacing: 0.4,
            height: 1.2,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: states.contains(WidgetState.selected) ? 23 : 21,
            color: states.contains(WidgetState.selected)
                ? (isLight ? roseInk : const Color(0xFFF0C3CC))
                : (isLight ? warmGray600 : warmWhite60),
          ),
        ),
      ),

      // ── Divider ──────────────────────────────────────────────────
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant,
        thickness: 0.7,
      ),

      // ── Typography ───────────────────────────────────────────────
      // Serif carries the brand voice on headings; the body stack stays
      // sans for legibility at small sizes.
      textTheme: TextTheme(
        headlineLarge: TextStyle(
          color: textColor,
          fontFamily: serifFamily,
          fontFamilyFallback: serifFallback,
          fontSize: 30,
          fontWeight: FontWeight.w600,
          height: 1.2,
          letterSpacing: -0.4,
        ),
        headlineSmall: TextStyle(
          color: textColor,
          fontFamily: serifFamily,
          fontFamilyFallback: serifFallback,
          fontSize: 24,
          fontWeight: FontWeight.w600,
          height: 1.24,
          letterSpacing: -0.2,
        ),
        titleLarge: TextStyle(
          color: textColor,
          fontFamily: serifFamily,
          fontFamilyFallback: serifFallback,
          fontSize: 19,
          fontWeight: FontWeight.w600,
          height: 1.32,
        ),
        titleMedium: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
        titleSmall: TextStyle(
          color: textColor,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          height: 1.35,
          letterSpacing: 0.3,
        ),
        bodyLarge: TextStyle(color: textColor, fontSize: 15.5, height: 1.6),
        bodyMedium: TextStyle(
          color: textColor.withValues(alpha: 0.9),
          fontSize: 14,
          height: 1.55,
        ),
        bodySmall: TextStyle(
          color: mutedTextColor,
          fontSize: 12.5,
          height: 1.5,
        ),
        labelLarge: TextStyle(
          color: textColor,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          height: 1.3,
          letterSpacing: 0.8,
        ),
        labelMedium: TextStyle(
          color: mutedTextColor,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          height: 1.3,
          letterSpacing: 1.2,
        ),
        labelSmall: TextStyle(
          color: mutedTextColor,
          fontSize: 10,
          fontWeight: FontWeight.w600,
          height: 1.3,
          letterSpacing: 1.4,
        ),
      ),
    );
  }
}
