import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import '../design/shuo_pressable.dart';
import '../design/shuo_tokens.dart';
import '../scenes/romantic_scene_background.dart';
import '../scenes/scene_kind.dart';
import 'paper_atmosphere.dart';
import '../design/shuo_accents.dart';

/// Page canvas: warm paper ground with a faint champagne wash.
class PageAtmosphere extends StatelessWidget {
  const PageAtmosphere({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 36),
    this.scene,
    this.sceneAnimationEnabled = true,
    this.sceneTopScrim = false,
    this.sceneTopScrimColor,
    this.sceneVeilColor,
    this.useRasterSceneArt = false,
    this.enableSceneMotion = true,
  });

  /// Inset for a page whose body scrolls under a transparent [AppBar]: the
  /// status bar plus the toolbar, so the first row never touches the title.
  static EdgeInsets subPage(BuildContext context) => EdgeInsets.fromLTRB(
    16,
    MediaQuery.paddingOf(context).top + kToolbarHeight + 16,
    16,
    32,
  );

  final Widget child;
  final EdgeInsets padding;

  /// V016-E4: when set, the page renders that immersive scene instead of the
  /// flat cream/champagne atmosphere. Business content keeps the same layout.
  final SceneKind? scene;
  final bool sceneAnimationEnabled;
  final bool useRasterSceneArt;
  final bool enableSceneMotion;

  /// A quiet cream veil over the very top of the page so dark masthead text
  /// stays legible on the night scene.
  final bool sceneTopScrim;

  /// Defaults to cream; pages on the night sky pass a deep colour instead.
  final Color? sceneTopScrimColor;

  /// Optional translucent veil over the scene (not over the content). Used by
  /// content-dense pages that want the scene mood without pattern noise.
  final Color? sceneVeilColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sceneKind = scene;
    return Stack(
      children: [
        if (sceneKind != null)
          Positioned.fill(
            child: RomanticSceneBackground(
              kind: sceneKind,
              animationEnabled: sceneAnimationEnabled,
              useRasterArt: useRasterSceneArt,
              enableMotion: enableSceneMotion,
            ),
          )
        else ...[
          Positioned.fill(
            child: ColoredBox(
              color: isDark ? AppTheme.deepNight : AppTheme.cream,
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: isDark
                      ? AppTheme.pageAtmosphereDark
                      : AppTheme.pageAtmosphereLight,
                ),
              ),
            ),
          ),
        ],
        const Positioned.fill(child: PaperAtmosphereOverlay()),
        if (sceneVeilColor != null)
          Positioned.fill(
            child: IgnorePointer(child: ColoredBox(color: sceneVeilColor!)),
          ),
        if (sceneTopScrim && !isDark)
          Positioned.fill(
            child: IgnorePointer(
              child: Align(
                alignment: Alignment.topLeft,
                child: Container(
                  height: 240,
                  decoration: BoxDecoration(
                    // A radial veil anchored past the top-left corner keeps
                    // the masthead copy readable while the right side of the
                    // scene (moon, stars) stays visible.
                    gradient: RadialGradient(
                      center: const Alignment(-1.15, -1.15),
                      radius: 1.55,
                      colors: [
                        (sceneTopScrimColor ?? AppTheme.cream).withValues(
                          alpha: sceneTopScrimColor == null ? 0.94 : 0.55,
                        ),
                        (sceneTopScrimColor ?? AppTheme.cream).withValues(
                          alpha: sceneTopScrimColor == null ? 0.82 : 0.32,
                        ),
                        (sceneTopScrimColor ?? AppTheme.cream).withValues(
                          alpha: 0.0,
                        ),
                      ],
                      stops: const [0.0, 0.42, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          ),
        // Lazy, single-child scroll view: identical pixels, but the page body
        // is built by a builder instead of an eager child list, so long pages
        // no longer construct every note subtree up front. A page body that
        // already owns its scroll view must stay untouched, otherwise the two
        // viewports fight over the incoming height constraints.
        if (child is CustomScrollView)
          child
        else
          ListView.builder(
            padding: padding,
            itemCount: 1,
            itemBuilder: (context, index) => child,
          ),
      ],
    );
  }
}

/// Editorial page masthead: spaced eyebrow, serif title, quiet subtitle.
class PageMasthead extends StatelessWidget {
  const PageMasthead({
    super.key,
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String eyebrow;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ShuoTokens.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final inkColor = isDark ? tokens.onDark : tokens.ink;

    return Padding(
      padding: EdgeInsets.only(
        top: tokens.spaceXs,
        bottom: tokens.space2xl - 2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eyebrow,
                  style: tokens.typography.overline.copyWith(
                    color: isDark
                        ? tokens.gold.withValues(alpha: 0.9)
                        : tokens.roseDeep,
                  ),
                ),
                SizedBox(height: tokens.spaceSm),
                Text(
                  title,
                  style: tokens.typography.display.copyWith(
                    color: inkColor,
                    height: 1.18,
                  ),
                ),
                if (subtitle != null) ...[
                  SizedBox(height: tokens.spaceSm - 2),
                  Text(
                    subtitle!,
                    style: tokens.typography.bodySmall.copyWith(
                      color: isDark ? tokens.onDarkSoft : tokens.inkMute,
                      height: 1.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            SizedBox(width: tokens.spaceMd),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Round icon button used at the right edge of a page masthead.
class PageMastheadAction extends StatelessWidget {
  const PageMastheadAction({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.filled = false,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String tooltip;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ShuoTokens.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final background = filled
        ? colorScheme.primary
        : (isDark ? tokens.nightElevated : tokens.surface);
    final borderColor = filled
        ? Colors.transparent
        : (isDark
              ? tokens.nightHairline
              : tokens.blush.withValues(alpha: 0.55));
    final foreground = filled
        ? colorScheme.onPrimary
        : (isDark ? tokens.onDark : tokens.roseDeep);

    return Tooltip(
      message: tooltip,
      child: ShuoPressable(
        onTap: onPressed,
        semanticLabel: tooltip,
        minWidth: 46,
        minHeight: 46,
        borderRadius: BorderRadius.circular(tokens.radiusPill),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: background,
            shape: BoxShape.circle,
            border: Border.all(color: borderColor, width: 0.8),
          ),
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(icon, size: filled ? 18 : 19, color: foreground),
          ),
        ),
      ),
    );
  }
}

class PageSectionHeader extends StatelessWidget {
  const PageSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onDarkBackground = false,
  });

  final String title;
  final String? subtitle;
  final bool onDarkBackground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ShuoTokens.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onDark = isDark || onDarkBackground;
    final inkColor = onDark ? tokens.onDark : tokens.ink;

    return Padding(
      padding: EdgeInsets.only(
        left: 2,
        right: 2,
        bottom: tokens.spaceSm - 4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 1.5,
            margin: EdgeInsets.only(bottom: tokens.spaceSm + 1),
            color: tokens.gold.withValues(alpha: isDark ? 0.8 : 0.9),
          ),
          Text(
            title,
            style: tokens.typography.section.copyWith(color: inkColor),
          ),
          if (subtitle != null) ...[
            SizedBox(height: tokens.spaceXs),
            Text(
              subtitle!,
              style: tokens.typography.bodySmall.copyWith(
                color: onDark ? tokens.onDarkSoft : tokens.inkMute,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Flat paper card: hairline border, one soft shadow, no blur.
class PageSurfaceCard extends StatelessWidget {
  const PageSurfaceCard({
    super.key,
    required this.child,
    this.padding,
    this.radius,
    this.variant = PageSurfaceVariant.primary,
    this.fillOpacity,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double? radius;
  final PageSurfaceVariant variant;

  /// Optional override for the fill alpha, used where a page should let the
  /// scene underneath show through (for example the calendar day detail card).
  final double? fillOpacity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ShuoTokens.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final effectiveRadius = radius ?? tokens.radiusXl;
    final effectivePadding = padding ?? EdgeInsets.all(tokens.cardPadding);

    // Glass, not paper. The authored scene plate is the page's material, so a
    // card has to tint it rather than cover it: a 0.66–0.72 fill keeps the
    // background readable through the surface, while the hairline edge and the
    // single soft shadow keep the card edge unambiguous on busy areas.
    final baseFill = switch ((variant, isDark)) {
      (PageSurfaceVariant.primary, false) => tokens.surface.withValues(
        alpha: 0.72,
      ),
      (PageSurfaceVariant.secondary, false) => tokens.surfaceMuted.withValues(
        alpha: 0.66,
      ),
      (PageSurfaceVariant.tertiary, false) => tokens.surfaceSunken.withValues(
        alpha: 0.56,
      ),
      (PageSurfaceVariant.primary, true) => tokens.nightSurface.withValues(
        alpha: 0.68,
      ),
      (PageSurfaceVariant.secondary, true) => tokens.nightElevated.withValues(
        alpha: 0.60,
      ),
      (PageSurfaceVariant.tertiary, true) => ShuoAccents
          .surfaceTertiaryDark
          .withValues(alpha: 0.52),
    };
    final fill = fillOpacity == null
        ? baseFill
        : baseFill.withValues(alpha: fillOpacity!.clamp(0.0, 1.0));

    final border = switch ((variant, isDark)) {
      (PageSurfaceVariant.primary, false) => tokens.hairline,
      (PageSurfaceVariant.secondary, false) => tokens.hairline.withValues(
        alpha: 0.8,
      ),
      (PageSurfaceVariant.tertiary, false) => tokens.hairlineStrong.withValues(
        alpha: 0.7,
      ),
      (PageSurfaceVariant.primary, true) => Colors.white.withValues(alpha: 0.08),
      (PageSurfaceVariant.secondary, true) => Colors.white.withValues(
        alpha: 0.07,
      ),
      (PageSurfaceVariant.tertiary, true) => Colors.white.withValues(alpha: 0.06),
    };

    return Container(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(effectiveRadius),
        border: Border.all(color: border, width: 0.8),
        boxShadow: isDark ? null : tokens.shadowCard,
      ),
      // The card paints its own fill, so ink effects of descendants (ListTile,
      // InkWell rows) need a Material inside this DecoratedBox to stay visible.
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(effectiveRadius),
        child: Padding(padding: effectivePadding, child: child),
      ),
    );
  }
}

enum PageSurfaceVariant { primary, secondary, tertiary }

class PageInsetPanel extends StatelessWidget {
  const PageInsetPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuoTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isDark
            ? tokens.nightElevated.withValues(alpha: 0.55)
            : tokens.surfaceMuted.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: isDark ? tokens.nightHairline : tokens.hairline,
          width: 0.8,
        ),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class PageIconBadge extends StatelessWidget {
  const PageIconBadge({
    super.key,
    required this.icon,
    this.color,
    this.size = 40,
  });

  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final effectiveColor = color ?? theme.colorScheme.primary;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: effectiveColor.withValues(alpha: isDark ? 0.16 : 0.09),
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(
          color: effectiveColor.withValues(alpha: isDark ? 0.22 : 0.14),
          width: 0.8,
        ),
      ),
      child: Icon(icon, color: effectiveColor, size: size * 0.48),
    );
  }
}

/// Small letterspaced pill used for metadata (dates, counts, categories).
class PageTag extends StatelessWidget {
  const PageTag({super.key, required this.label, this.icon, this.color});

  final String label;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final effectiveColor = color ?? theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: effectiveColor.withValues(alpha: isDark ? 0.14 : 0.07),
        borderRadius: BorderRadius.circular(AppTheme.radiusFull),
        border: Border.all(
          color: effectiveColor.withValues(alpha: isDark ? 0.24 : 0.16),
          width: 0.7,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: effectiveColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: AppTheme.labelOverline.copyWith(
              fontSize: 10,
              letterSpacing: 1.1,
              color: effectiveColor,
            ),
          ),
        ],
      ),
    );
  }
}

class PageListItem extends StatelessWidget {
  const PageListItem({
    super.key,
    required this.title,
    this.titleKey,
    this.leading,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.titleColor,
    this.titleStyle,
    this.enabled = true,
    this.compact = false,
  });

  final Widget? leading;
  final String title;
  final Key? titleKey;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? titleColor;
  final TextStyle? titleStyle;
  final bool enabled;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ShuoTokens.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    final row = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 0 : tokens.spaceSm - 4,
        vertical: compact ? tokens.spaceSm + 2 : tokens.spaceMd,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[
            leading!,
            SizedBox(width: tokens.spaceMd + 2),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  key: titleKey,
                  style: (titleStyle ?? theme.textTheme.bodyLarge)?.copyWith(
                    color:
                        titleColor ??
                        titleStyle?.color ??
                        (enabled
                            ? (isDark ? tokens.onDark : colorScheme.onSurface)
                            : colorScheme.onSurfaceVariant),
                    fontWeight: titleStyle?.fontWeight ?? FontWeight.w600,
                  ),
                ),
                if (subtitle != null) ...[
                  SizedBox(height: tokens.spaceXs),
                  Text(
                    subtitle!,
                    style: tokens.typography.bodySmall.copyWith(
                      color: isDark
                          ? tokens.onDarkSoft
                          : colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            SizedBox(width: tokens.spaceMd),
            trailing!,
          ],
        ],
      ),
    );

    if (onTap == null && !enabled) return row;

    return ShuoPressable(
      onTap: enabled ? onTap : null,
      semanticLabel: title,
      minHeight: tokens.tapTarget,
      borderRadius: BorderRadius.circular(tokens.radiusMd),
      child: row,
    );
  }
}

/// Soft blush disc behind a row or tile icon 鈥?the A-kit wax-seal motif.
class PageIconDisc extends StatelessWidget {
  const PageIconDisc({
    super.key,
    required this.icon,
    this.size = 30,
    this.iconSize,
    this.foreground,
  });

  final IconData icon;
  final double size;
  final double? iconSize;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: isDark
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppTheme.blushMist, AppTheme.paper],
              ),
        color: isDark ? AppTheme.rose.withValues(alpha: 0.14) : null,
        border: Border.all(
          color: AppTheme.blush.withValues(alpha: isDark ? 0.3 : 0.55),
          width: 0.9,
        ),
      ),
      child: Icon(
        icon,
        size: iconSize ?? size * 0.5,
        color: foreground ?? (isDark ? AppTheme.goldSoft : AppTheme.roseInk),
      ),
    );
  }
}

/// Small letterspaced label that sits above a form field or a page section.
class DialogFieldLabel extends StatelessWidget {
  const DialogFieldLabel({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 6),
      child: Text(
        text,
        style: AppTheme.labelOverline.copyWith(
          fontSize: 10.5,
          letterSpacing: 1.2,
          color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
        ),
      ),
    );
  }
}

/// Tappable date / time picker row used inside composer dialogs: a soft paper
/// tile with an overline label above the currently chosen value.
class DialogPickerRow extends StatelessWidget {
  const DialogPickerRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: isDark ? AppTheme.nightSurface : AppTheme.paper,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : AppTheme.hairline.withValues(alpha: 0.95),
          width: 0.8,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: ShuoPressable(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          minHeight: 48,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Row(
              children: [
                PageIconDisc(
                  icon: icon,
                  size: 28,
                  iconSize: 14,
                  foreground: isDark ? AppTheme.warmWhite90 : null,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: AppTheme.labelOverline.copyWith(
                          fontSize: 9.5,
                          letterSpacing: 1.3,
                          color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        value,
                        style: AppTheme.displaySerif.copyWith(
                          fontSize: 15,
                          color: isDark
                              ? AppTheme.warmWhite90
                              : AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (trailing != null)
                  trailing!
                else
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: (isDark ? AppTheme.warmWhite60 : AppTheme.brown)
                        .withValues(alpha: 0.45),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PageDivider extends StatelessWidget {
  const PageDivider({super.key, this.indent = 0});

  final double indent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: Container(
        height: 0.7,
        color: isDark
            ? Colors.white.withValues(alpha: 0.07)
            : AppTheme.hairline,
      ),
    );
  }
}

/// Hand-drawn botanical sprig used sparingly in corners and empty states.
class BotanicalSprig extends StatelessWidget {
  const BotanicalSprig({
    super.key,
    this.color,
    this.size = 92,
    this.opacity = 0.32,
    this.flip = false,
  });

  final Color? color;
  final double size;
  final double opacity;
  final bool flip;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effective = color ?? (isDark ? AppTheme.goldSoft : AppTheme.rose);
    return IgnorePointer(
      child: Transform.flip(
        flipX: flip,
        child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _SprigPainter(
              color: effective.withValues(alpha: opacity),
              accent: AppTheme.champagne.withValues(alpha: opacity * 0.9),
            ),
          ),
        ),
      ),
    );
  }
}

class _SprigPainter extends CustomPainter {
  const _SprigPainter({required this.color, required this.accent});

  final Color color;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stem = Path()
      ..moveTo(w * 0.18, h * 0.92)
      ..cubicTo(w * 0.3, h * 0.68, w * 0.44, h * 0.52, w * 0.72, h * 0.16);
    final stemPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(stem, stemPaint);

    final leafPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final leafStroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;

    void leaf(Offset anchor, double angle, double length) {
      canvas.save();
      canvas.translate(anchor.dx, anchor.dy);
      canvas.rotate(angle);
      final path = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(length * 0.55, -length * 0.28, length, 0)
        ..quadraticBezierTo(length * 0.55, length * 0.2, 0, 0);
      canvas.drawPath(path, leafPaint..color = color.withValues(alpha: 0.55));
      canvas.drawPath(path, leafStroke);
      canvas.restore();
    }

    leaf(Offset(w * 0.29, h * 0.76), -0.7, w * 0.18);
    leaf(Offset(w * 0.39, h * 0.63), 2.5, w * 0.16);
    leaf(Offset(w * 0.47, h * 0.51), -0.55, w * 0.15);
    leaf(Offset(w * 0.58, h * 0.36), 2.6, w * 0.13);

    final petalPaint = Paint()..color = accent;
    for (final blossom in [
      Offset(w * 0.68, h * 0.2),
      Offset(w * 0.52, h * 0.46),
      Offset(w * 0.34, h * 0.72),
    ]) {
      for (var i = 0; i < 5; i++) {
        final angle = i * math.pi * 2 / 5;
        canvas.drawCircle(
          blossom +
              Offset(math.cos(angle) * w * 0.022, math.sin(angle) * w * 0.022),
          w * 0.018,
          petalPaint,
        );
      }
      canvas.drawCircle(
        blossom,
        w * 0.012,
        Paint()..color = color.withValues(alpha: 0.9),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SprigPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.accent != accent;
}

/// Dashed circle used for "add" affordances: an invite slot, an empty photo well.
class DottedCircle extends StatelessWidget {
  const DottedCircle({
    super.key,
    required this.size,
    required this.isDark,
    required this.child,
  });

  final double size;
  final bool isDark;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _DottedCirclePainter(isDark: isDark),
        child: Center(child: child),
      ),
    );
  }
}

class _DottedCirclePainter extends CustomPainter {
  const _DottedCirclePainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 1.3;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2 - strokeWidth;
    if (radius <= 0) return;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = isDark
          ? Colors.white.withValues(alpha: 0.24)
          : AppTheme.blush.withValues(alpha: 0.9);

    const dashLength = 5.0;
    const gapLength = 4.5;
    final circumference = 2 * math.pi * radius;
    final count = (circumference / (dashLength + gapLength)).floor();
    if (count <= 0) return;
    final step = 2 * math.pi / count;
    final sweep = dashLength / radius;
    final rect = Rect.fromCircle(center: center, radius: radius);

    for (var i = 0; i < count; i++) {
      canvas.drawArc(rect, i * step, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(_DottedCirclePainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

/// A faint postmark ring: a small piece of stationery, never a full background.
class PostmarkStamp extends StatelessWidget {
  const PostmarkStamp({
    super.key,
    this.size = 62,
    this.label = 'SHUO 路 YUE',
    this.color,
    this.opacity = 0.34,
  });

  final double size;
  final String label;
  final Color? color;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effective = color ?? (isDark ? AppTheme.goldSoft : AppTheme.wineDeep);
    return IgnorePointer(
      child: Transform.rotate(
        angle: -0.12,
        child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _PostmarkPainter(
              color: effective.withValues(alpha: opacity),
              label: label,
            ),
          ),
        ),
      ),
    );
  }
}

class _PostmarkPainter extends CustomPainter {
  const _PostmarkPainter({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 1;
    final ring = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    canvas.drawCircle(center, radius, ring);
    canvas.drawCircle(center, radius - 4, ring..strokeWidth = 0.7);

    final dash = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    for (var i = 0; i < 12; i++) {
      final angle = i * math.pi * 2 / 12;
      final start =
          center + Offset(math.cos(angle), math.sin(angle)) * (radius - 10);
      final end =
          center + Offset(math.cos(angle), math.sin(angle)) * (radius - 6);
      canvas.drawLine(start, end, dash);
    }

    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: color,
          fontSize: size.width * 0.1,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.width);
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _PostmarkPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.label != label;
}
