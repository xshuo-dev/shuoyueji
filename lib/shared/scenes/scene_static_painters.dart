import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import 'scene_accents.dart';
import 'scene_kind.dart';

/// Shared unit outlines reused by the static and animated layers.
abstract final class SceneShapes {
  /// A curled rose petal in a 0..1 box, point up.
  static Path rosePetal() => Path()
    ..moveTo(0.50, 0.02)
    ..cubicTo(0.76, 0.03, 0.97, 0.24, 0.93, 0.50)
    ..cubicTo(0.89, 0.77, 0.70, 0.95, 0.50, 0.98)
    ..cubicTo(0.31, 0.95, 0.11, 0.78, 0.07, 0.52)
    ..cubicTo(0.03, 0.27, 0.24, 0.04, 0.50, 0.02)
    ..close();

  /// A slimmer petal with a soft tip.
  static Path slimPetal() => Path()
    ..moveTo(0.50, 0.02)
    ..cubicTo(0.72, 0.10, 0.86, 0.34, 0.80, 0.60)
    ..cubicTo(0.75, 0.82, 0.63, 0.95, 0.50, 0.98)
    ..cubicTo(0.37, 0.95, 0.25, 0.82, 0.20, 0.60)
    ..cubicTo(0.14, 0.34, 0.28, 0.10, 0.50, 0.02)
    ..close();

  /// A palmate maple leaf (5 lobes + stem) in a 0..1 box.
  static Path mapleLeaf() => Path()
    ..moveTo(0.50, 1.00)
    ..lineTo(0.56, 0.80)
    ..lineTo(0.80, 0.87)
    ..lineTo(0.70, 0.63)
    ..lineTo(0.96, 0.56)
    ..lineTo(0.73, 0.41)
    ..lineTo(0.89, 0.18)
    ..lineTo(0.60, 0.27)
    ..lineTo(0.50, 0.00)
    ..lineTo(0.40, 0.27)
    ..lineTo(0.11, 0.18)
    ..lineTo(0.27, 0.41)
    ..lineTo(0.04, 0.56)
    ..lineTo(0.30, 0.63)
    ..lineTo(0.20, 0.87)
    ..lineTo(0.44, 0.80)
    ..close();

  /// A slimmer autumn leaf with an elongated tip and a different silhouette.
  static Path mapleLeafSlim() => Path()
    ..moveTo(0.52, 1.00)
    ..lineTo(0.58, 0.80)
    ..lineTo(0.75, 0.86)
    ..lineTo(0.70, 0.64)
    ..lineTo(0.88, 0.52)
    ..lineTo(0.72, 0.39)
    ..lineTo(0.82, 0.17)
    ..lineTo(0.60, 0.28)
    ..lineTo(0.52, 0.00)
    ..lineTo(0.44, 0.28)
    ..lineTo(0.20, 0.17)
    ..lineTo(0.30, 0.39)
    ..lineTo(0.12, 0.52)
    ..lineTo(0.30, 0.64)
    ..lineTo(0.24, 0.86)
    ..lineTo(0.45, 0.80)
    ..close();

  /// A rounder, five-lobed leaf for variation without another image asset.
  static Path mapleLeafRound() => Path()
    ..moveTo(0.50, 1.00)
    ..lineTo(0.55, 0.81)
    ..lineTo(0.78, 0.86)
    ..lineTo(0.68, 0.62)
    ..lineTo(0.91, 0.55)
    ..lineTo(0.74, 0.40)
    ..lineTo(0.85, 0.20)
    ..lineTo(0.61, 0.29)
    ..lineTo(0.50, 0.02)
    ..lineTo(0.39, 0.29)
    ..lineTo(0.15, 0.20)
    ..lineTo(0.26, 0.40)
    ..lineTo(0.09, 0.55)
    ..lineTo(0.32, 0.62)
    ..lineTo(0.22, 0.86)
    ..lineTo(0.45, 0.81)
    ..close();

  static Path branchPath(Size size, double seed) {
    final w = size.width;
    final h = size.height;
    return Path()
      ..moveTo(-w * 0.06, h * 0.50)
      ..cubicTo(
        w * 0.04,
        h * (0.42 + seed * 0.02),
        w * 0.10,
        h * (0.30 - seed * 0.02),
        w * (0.16 + seed * 0.03),
        h * (0.18 + seed * 0.03),
      );
  }

  static Path leafVein(Path leaf, Offset scale) {
    return Path()
      ..moveTo(scale.dx * 0.5, scale.dy)
      ..lineTo(scale.dx * 0.5, scale.dy * 0.12);
  }
}

/// Cream → champagne → cream base shared by the warm scenes.
class RoseGardenStaticPainter extends CustomPainter {
  RoseGardenStaticPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (isDark) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppTheme.deepNight, SceneAccents.neutral02, AppTheme.deepNight],
          ).createShader(rect),
      );
    } else {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              SceneAccents.clay49,
              SceneAccents.rose58,
              ScenePalette.roseCream,
              SceneAccents.clay46,
            ],
            stops: [0.0, 0.30, 0.66, 1.0],
          ).createShader(rect),
      );
    }

    // Warm garden sunlight from the upper right.
    final sunCenter = Offset(size.width * 0.76, size.height * 0.05);
    final sunRadius = size.width * 0.66;
    canvas.drawCircle(
      sunCenter,
      sunRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            (isDark ? AppTheme.champagne : ScenePalette.roseChampagne)
                .withValues(alpha: isDark ? 0.26 : 0.62),
            (isDark ? AppTheme.rose : ScenePalette.roseMist).withValues(
              alpha: 0.0,
            ),
          ],
        ).createShader(Rect.fromCircle(center: sunCenter, radius: sunRadius)),
    );

    // Two rose-covered trellis corners: leaves, twigs and layered blooms.
    final ink = isDark ? AppTheme.champagne : AppTheme.roseDeep;
    _drawTrellis(
      canvas,
      size,
      start: Offset(-size.width * 0.06, size.height * 0.44),
      control1: Offset(size.width * 0.05, size.height * 0.30),
      control2: Offset(size.width * 0.02, size.height * 0.10),
      end: Offset(size.width * 0.17, -size.height * 0.02),
      ink: ink,
      blooms: [
        _BloomSpec(Offset(size.width * 0.06, size.height * 0.19), 0.075, 0.66),
        _BloomSpec(Offset(size.width * 0.14, size.height * 0.055), 0.058, 0.60),
        _BloomSpec(Offset(size.width * 0.015, size.height * 0.08), 0.045, 0.48),
        _BloomSpec(Offset(size.width * 0.10, size.height * 0.30), 0.038, 0.42),
      ],
      isDark: isDark,
    );
    _drawTrellis(
      canvas,
      size,
      start: Offset(size.width * 1.06, size.height * 0.40),
      control1: Offset(size.width * 0.94, size.height * 0.26),
      control2: Offset(size.width * 0.96, size.height * 0.08),
      end: Offset(size.width * 0.82, -size.height * 0.02),
      ink: ink,
      blooms: [
        _BloomSpec(Offset(size.width * 0.93, size.height * 0.17), 0.068, 0.62),
        _BloomSpec(Offset(size.width * 0.86, size.height * 0.045), 0.052, 0.55),
        _BloomSpec(Offset(size.width * 0.99, size.height * 0.29), 0.040, 0.42),
      ],
      isDark: isDark,
    );

    // Low foliage along the bottom corners keeps the scene grounded.
    _drawLeafMass(
      canvas,
      Offset(size.width * 0.04, size.height * 0.94),
      size.width * 0.24,
      color: isDark ? AppTheme.rose : ScenePalette.roseMid,
      alpha: isDark ? 0.10 : 0.16,
    );
    _drawLeafMass(
      canvas,
      Offset(size.width * 0.97, size.height * 0.97),
      size.width * 0.20,
      color: isDark ? AppTheme.rose : ScenePalette.roseSoft,
      alpha: isDark ? 0.08 : 0.14,
    );

    // Warm light gathers at the edges and melts into ivory in the middle.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            (isDark ? AppTheme.deepNight : ScenePalette.roseInkVignette)
                .withValues(alpha: isDark ? 0.34 : 0.10),
            Colors.transparent,
            Colors.transparent,
            (isDark ? AppTheme.deepNight : ScenePalette.roseInkVignette)
                .withValues(alpha: isDark ? 0.48 : 0.15),
          ],
          stops: const [0.0, 0.24, 0.70, 1.0],
        ).createShader(rect),
    );
  }

  void _drawTrellis(
    Canvas canvas,
    Size size, {
    required Offset start,
    required Offset control1,
    required Offset control2,
    required Offset end,
    required Color ink,
    required List<_BloomSpec> blooms,
    required bool isDark,
  }) {
    final stem = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(
        control1.dx,
        control1.dy,
        control2.dx,
        control2.dy,
        end.dx,
        end.dy,
      );
    canvas.drawPath(
      stem,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = size.width * 0.010
        ..color = ink.withValues(alpha: isDark ? 0.34 : 0.30),
    );

    // Side twigs with paired leaves.
    for (var i = 1; i <= 7; i++) {
      final t = i / 8;
      final point = _pointOnCubic(start, control1, control2, end, t);
      final direction = i.isEven ? 1.0 : -1.0;
      final twigEnd =
          point + Offset(direction * size.width * 0.075, -size.height * 0.02);
      final twig = Path()
        ..moveTo(point.dx, point.dy)
        ..quadraticBezierTo(
          point.dx + direction * size.width * 0.04,
          point.dy - size.height * 0.03,
          twigEnd.dx,
          twigEnd.dy,
        );
      canvas.drawPath(
        twig,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = size.width * 0.005
          ..color = ink.withValues(alpha: isDark ? 0.26 : 0.22),
      );
      for (var leaf = 0; leaf < 3; leaf++) {
        final leafT = 0.35 + leaf * 0.30;
        final leafCenter = Offset.lerp(point, twigEnd, leafT)!;
        _drawLeaf(
          canvas,
          leafCenter,
          size.width * (0.042 + leaf * 0.006),
          i.isEven ? 0.6 : -0.6,
          ink.withValues(alpha: isDark ? 0.24 : 0.30),
        );
      }
    }

    for (final bloom in blooms) {
      _drawDetailedBloom(
        canvas,
        bloom.center,
        size.width * bloom.scale,
        alpha: bloom.alpha * (isDark ? 0.55 : 1.0),
        isDark: isDark,
      );
    }
  }

  void _drawLeaf(
    Canvas canvas,
    Offset center,
    double radius,
    double rotation,
    Color color,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: radius * 2, height: radius),
      Paint()..color = color,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: radius * 2, height: radius),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6
        ..color = color.withValues(alpha: color.a * 0.7),
    );
    canvas.restore();
  }

  void _drawDetailedBloom(
    Canvas canvas,
    Offset center,
    double radius, {
    required double alpha,
    required bool isDark,
  }) {
    final outer = isDark
        ? const [SceneAccents.rose34, SceneAccents.rose15]
        : const [SceneAccents.rose54, SceneAccents.rose46];
    final inner = isDark
        ? const [SceneAccents.rose17, SceneAccents.rose04]
        : const [SceneAccents.rose44, SceneAccents.rose21];
    // Back ring: broad, slightly translucent petals.
    for (var i = 0; i < 7; i++) {
      final angle = i * math.pi * 2 / 7 + 0.2;
      final petalCenter =
          center + Offset(math.cos(angle), math.sin(angle)) * radius * 0.44;
      canvas.save();
      canvas.translate(petalCenter.dx, petalCenter.dy);
      canvas.rotate(angle);
      final petalRect = Rect.fromCenter(
        center: Offset.zero,
        width: radius * 0.98,
        height: radius * 0.72,
      );
      canvas.drawOval(
        petalRect,
        Paint()..color = outer[0].withValues(alpha: alpha * 0.92),
      );
      canvas.drawOval(
        petalRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = outer[1].withValues(alpha: alpha * 0.7),
      );
      canvas.restore();
    }
    // Front ring: smaller, deeper, offset so the curl reads.
    for (var i = 0; i < 5; i++) {
      final angle = i * math.pi * 2 / 5 + 0.75;
      final petalCenter =
          center +
          Offset(math.cos(angle), math.sin(angle)) * radius * 0.24 +
          Offset(radius * 0.05, -radius * 0.04);
      canvas.save();
      canvas.translate(petalCenter.dx, petalCenter.dy);
      canvas.rotate(angle + 0.3);
      final petalRect = Rect.fromCenter(
        center: Offset.zero,
        width: radius * 0.60,
        height: radius * 0.44,
      );
      canvas.drawOval(
        petalRect,
        Paint()..color = inner[0].withValues(alpha: alpha * 0.95),
      );
      canvas.drawOval(
        petalRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.7
          ..color = inner[1].withValues(alpha: alpha * 0.65),
      );
      canvas.restore();
    }
    // Heart + a curl of light.
    canvas.drawCircle(
      center + Offset(radius * 0.04, -radius * 0.02),
      radius * 0.16,
      Paint()..color = inner[1].withValues(alpha: alpha),
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * 0.34),
      3.6,
      2.2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.white.withValues(alpha: alpha * 0.42),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: center + Offset(-radius * 0.14, -radius * 0.20),
        width: radius * 0.40,
        height: radius * 0.18,
      ),
      Paint()..color = Colors.white.withValues(alpha: alpha * 0.30),
    );
  }

  void _drawLeafMass(
    Canvas canvas,
    Offset center,
    double radius, {
    required Color color,
    required double alpha,
  }) {
    for (var i = 0; i < 7; i++) {
      final angle = i * math.pi * 2 / 7;
      final offset =
          center + Offset(math.cos(angle), math.sin(angle)) * radius * 0.35;
      canvas.drawOval(
        Rect.fromCenter(
          center: offset,
          width: radius * (0.85 + (i % 3) * 0.12),
          height: radius * 0.52,
        ),
        Paint()..color = color.withValues(alpha: alpha),
      );
    }
  }

  static Offset _pointOnCubic(
    Offset p0,
    Offset p1,
    Offset p2,
    Offset p3,
    double t,
  ) {
    final mt = 1 - t;
    return Offset(
      mt * mt * mt * p0.dx +
          3 * mt * mt * t * p1.dx +
          3 * mt * t * t * p2.dx +
          t * t * t * p3.dx,
      mt * mt * mt * p0.dy +
          3 * mt * mt * t * p1.dy +
          3 * mt * t * t * p2.dy +
          t * t * t * p3.dy,
    );
  }

  @override
  bool shouldRepaint(RoseGardenStaticPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

class _BloomSpec {
  const _BloomSpec(this.center, this.scale, this.alpha);

  final Offset center;
  final double scale;
  final double alpha;
}

/// Dusk sky, textured moon, soft beams and a quiet lake.
class MoonLakeStaticPainter extends CustomPainter {
  MoonLakeStaticPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final top = isDark ? SceneAccents.sky17 : ScenePalette.nightSky;
    final mid = isDark ? SceneAccents.sky28 : SceneAccents.lilac05;
    final bottom = isDark ? AppTheme.deepNight : ScenePalette.roseCream;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, mid, bottom],
          stops: const [0.0, 0.30, 0.60],
        ).createShader(rect),
    );

    final moonCenter = Offset(size.width * 0.60, size.height * 0.048);
    final moonRadius = (size.width * 0.070).clamp(24.0, 32.0);

    // Layered halo.
    for (var layer = 4; layer >= 1; layer--) {
      final radius = moonRadius * (1.0 + layer * 0.85);
      canvas.drawCircle(
        moonCenter,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              (isDark ? ScenePalette.moonWhite : ScenePalette.moonGlow)
                  .withValues(alpha: 0.16 / layer),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: moonCenter, radius: radius)),
      );
    }

    // Moon disc with a soft maria texture.
    canvas.drawCircle(
      moonCenter,
      moonRadius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.25, -0.30),
          colors: [
            ScenePalette.moonWhite,
            SceneAccents.amber37,
            SceneAccents.amber25,
          ],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(Rect.fromCircle(center: moonCenter, radius: moonRadius)),
    );
    final maria = Paint()
      ..color = SceneAccents.amber01.withValues(alpha: isDark ? 0.16 : 0.22);
    canvas.drawCircle(
      moonCenter + Offset(-moonRadius * 0.28, -moonRadius * 0.18),
      moonRadius * 0.20,
      maria,
    );
    canvas.drawCircle(
      moonCenter + Offset(moonRadius * 0.24, moonRadius * 0.28),
      moonRadius * 0.13,
      maria,
    );
    canvas.drawCircle(
      moonCenter + Offset(-moonRadius * 0.10, moonRadius * 0.42),
      moonRadius * 0.09,
      maria,
    );
    canvas.drawCircle(
      moonCenter,
      moonRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = ScenePalette.moonWhite.withValues(alpha: 0.55),
    );

    // Moon beams reaching down to the lake.
    final lakeTop = size.height * 0.66;
    final beam = Path()
      ..moveTo(moonCenter.dx - moonRadius * 0.55, moonCenter.dy + moonRadius)
      ..lineTo(moonCenter.dx + moonRadius * 0.55, moonCenter.dy + moonRadius)
      ..lineTo(moonCenter.dx + size.width * 0.34, lakeTop)
      ..lineTo(moonCenter.dx - size.width * 0.34, lakeTop)
      ..close();
    canvas.drawPath(
      beam,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            ScenePalette.moonWhite.withValues(alpha: isDark ? 0.10 : 0.16),
            ScenePalette.moonWhite.withValues(alpha: 0.035),
          ],
        ).createShader(Rect.fromLTRB(0, moonCenter.dy, size.width, lakeTop)),
    );

    // Lake body.
    final lakePath = Path()
      ..moveTo(0, lakeTop + size.height * 0.012)
      ..cubicTo(
        size.width * 0.18,
        lakeTop - size.height * 0.006,
        size.width * 0.36,
        lakeTop + size.height * 0.016,
        size.width * 0.52,
        lakeTop + size.height * 0.004,
      )
      ..cubicTo(
        size.width * 0.70,
        lakeTop - size.height * 0.008,
        size.width * 0.86,
        lakeTop + size.height * 0.008,
        size.width,
        lakeTop,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      lakePath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [SceneAccents.sky30, SceneAccents.sky20, SceneAccents.sky09]
              : const [
                  ScenePalette.lakeBlue,
                  ScenePalette.lakeDeep,
                  SceneAccents.lake01,
                ],
          stops: const [0.0, 0.56, 1.0],
        ).createShader(Rect.fromLTRB(0, lakeTop, size.width, size.height)),
    );
    // Shoreline highlight.
    canvas.drawPath(
      lakePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = ScenePalette.lakeShine.withValues(
          alpha: isDark ? 0.16 : 0.42,
        ),
    );

    // Horizontal ripple lines, denser far away.
    final ripple = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.0;
    final random = math.Random(7);
    for (var i = 0; i < 26; i++) {
      final t = i / 26;
      final y = lakeTop + size.height * 0.02 + t * size.height * 0.34;
      final width = size.width * (0.08 + random.nextDouble() * 0.24);
      final x = size.width * random.nextDouble() * 0.92;
      ripple.color = ScenePalette.lakeShine.withValues(
        alpha: (isDark ? 0.07 : 0.18) * (1.0 - t * 0.6),
      );
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + width, size.width), y),
        ripple,
      );
    }

    // Silver reflection under the moon.
    final reflectionX = moonCenter.dx;
    for (var i = 0; i < 18; i++) {
      final t = i / 18;
      final y = lakeTop + size.height * 0.015 + t * size.height * 0.30;
      final spread = moonRadius * (1.25 - t * 0.35);
      final width = spread * (0.30 + (i % 4) * 0.14);
      final x = reflectionX - width / 2 + math.sin(i * 1.7) * spread * 0.18;
      canvas.drawLine(
        Offset(x, y),
        Offset(x + width, y),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.6 + (i % 3) * 0.6
          ..color = ScenePalette.lakeShine.withValues(
            alpha: (isDark ? 0.16 : 0.42) * (1.0 - t * 0.45),
          ),
      );
    }

    // A quiet cream scrim keeps the calendar readable at the bottom.
    canvas.drawRect(
      Rect.fromLTRB(0, size.height * 0.80, size.width, size.height),
      Paint()
        ..shader =
            LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                (isDark ? AppTheme.deepNight : ScenePalette.roseCream)
                    .withValues(alpha: 0.0),
                (isDark ? AppTheme.deepNight : ScenePalette.roseCream)
                    .withValues(alpha: 0.75),
              ],
            ).createShader(
              Rect.fromLTRB(0, size.height * 0.80, size.width, size.height),
            ),
    );
  }

  @override
  bool shouldRepaint(MoonLakeStaticPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

/// Autumn paper, a branch structure entering from the left and a palmate crown.
class AutumnMapleStaticPainter extends CustomPainter {
  AutumnMapleStaticPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [SceneAccents.wine04, SceneAccents.neutral01, AppTheme.deepNight]
              : const [
                  SceneAccents.clay42,
                  ScenePalette.autumnCream,
                  ScenePalette.paperFade,
                ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    // Autumn light pooling in the upper left.
    final glowCenter = Offset(size.width * 0.18, size.height * 0.10);
    final glowRadius = size.width * 0.75;
    canvas.drawCircle(
      glowCenter,
      glowRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            (isDark ? SceneAccents.sand01 : ScenePalette.autumnGlow)
                .withValues(alpha: isDark ? 0.28 : 0.55),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: glowCenter, radius: glowRadius)),
    );

    // Trunk entering from the left edge, then forking upward.
    final trunkPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = ScenePalette.branchBrown.withValues(
        alpha: isDark ? 0.55 : 0.62,
      );
    final trunk = Path()
      ..moveTo(-size.width * 0.05, size.height * 0.55)
      ..cubicTo(
        size.width * 0.06,
        size.height * 0.48,
        size.width * 0.08,
        size.height * 0.34,
        size.width * 0.16,
        size.height * 0.24,
      )
      ..cubicTo(
        size.width * 0.21,
        size.height * 0.18,
        size.width * 0.27,
        size.height * 0.13,
        size.width * 0.34,
        size.height * 0.10,
      );
    trunkPaint.strokeWidth = size.width * 0.042;
    canvas.drawPath(trunk, trunkPaint);

    final branches = <Path>[
      Path()
        ..moveTo(size.width * 0.10, size.height * 0.34)
        ..cubicTo(
          size.width * 0.18,
          size.height * 0.26,
          size.width * 0.28,
          size.height * 0.20,
          size.width * 0.44,
          size.height * 0.145,
        ),
      Path()
        ..moveTo(size.width * 0.13, size.height * 0.27)
        ..cubicTo(
          size.width * 0.20,
          size.height * 0.24,
          size.width * 0.22,
          size.height * 0.16,
          size.width * 0.24,
          size.height * 0.08,
        ),
      Path()
        ..moveTo(size.width * 0.28, size.height * 0.165)
        ..cubicTo(
          size.width * 0.34,
          size.height * 0.12,
          size.width * 0.40,
          size.height * 0.10,
          size.width * 0.47,
          size.height * 0.07,
        ),
      Path()
        ..moveTo(size.width * 0.36, size.height * 0.11)
        ..cubicTo(
          size.width * 0.44,
          size.height * 0.095,
          size.width * 0.52,
          size.height * 0.045,
          size.width * 0.57,
          size.height * 0.02,
        ),
      Path()
        ..moveTo(size.width * 0.06, size.height * 0.44)
        ..cubicTo(
          size.width * 0.13,
          size.height * 0.40,
          size.width * 0.19,
          size.height * 0.36,
          size.width * 0.26,
          size.height * 0.31,
        ),
    ];
    final twigPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = ScenePalette.branchBrown.withValues(
        alpha: isDark ? 0.42 : 0.48,
      );
    for (var i = 0; i < branches.length; i++) {
      twigPaint.strokeWidth = size.width * (i.isEven ? 0.010 : 0.006);
      canvas.drawPath(branches[i], twigPaint);
    }

    // Dense palmate crown: layered leaf fans along the top branches.
    final random = math.Random(11);
    final leaf = SceneShapes.mapleLeaf();
    final leafColors = [
      ScenePalette.mapleRose,
      ScenePalette.mapleClay,
      ScenePalette.mapleGold,
      SceneAccents.rose25,
    ];
    for (var i = 0; i < 58; i++) {
      final anchorT = i / 58;
      final anchor = Offset(
        size.width * (0.10 + anchorT * 0.52),
        size.height * (0.30 - anchorT * 0.24) +
            math.sin(anchorT * math.pi) * size.height * 0.055,
      );
      final jitter = Offset(
        (random.nextDouble() - 0.5) * size.width * 0.10,
        (random.nextDouble() - 0.5) * size.height * 0.07,
      );
      final position = anchor + jitter;
      final leafSize = size.width * (0.028 + random.nextDouble() * 0.036);
      final color = leafColors[i % leafColors.length];
      canvas.save();
      canvas.translate(position.dx, position.dy);
      canvas.rotate((random.nextDouble() - 0.5) * 2.4);
      canvas.scale(leafSize, leafSize);
      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: isDark ? 0.42 : 0.60),
            color.withValues(alpha: isDark ? 0.26 : 0.80),
          ],
        ).createShader(const Rect.fromLTWH(0, 0, 1, 1));
      canvas.translate(-0.5, -0.5);
      canvas.drawPath(leaf, paint);
      // Mid vein.
      canvas.drawPath(
        Path()
          ..moveTo(0.5, 1.0)
          ..lineTo(0.5, 0.18),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.05
          ..color = SceneAccents.rose10.withValues(alpha: 0.30),
      );
      canvas.restore();
    }

    // A few foreground leaves near the bottom corners.
    for (var i = 0; i < 4; i++) {
      final position = Offset(
        i.isEven
            ? size.width * (0.05 + i * 0.03)
            : size.width * (0.86 + i * 0.02),
        size.height * (0.86 + (i % 2) * 0.06),
      );
      final leafSize = size.width * 0.085;
      canvas.save();
      canvas.translate(position.dx, position.dy);
      canvas.rotate(i * 0.8);
      canvas.scale(leafSize, leafSize);
      canvas.translate(-0.5, -0.5);
      canvas.drawPath(
        leaf,
        Paint()
          ..color = ScenePalette.mapleClay.withValues(
            alpha: isDark ? 0.10 : 0.14,
          ),
      );
      canvas.restore();
    }

    // Paper fade for the lower content region.
    canvas.drawRect(
      Rect.fromLTRB(0, size.height * 0.58, size.width, size.height),
      Paint()
        ..shader =
            LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                (isDark ? AppTheme.deepNight : ScenePalette.paperFade)
                    .withValues(alpha: 0.0),
                (isDark ? AppTheme.deepNight : ScenePalette.paperFade)
                    .withValues(alpha: isDark ? 0.55 : 0.82),
              ],
            ).createShader(
              Rect.fromLTRB(0, size.height * 0.58, size.width, size.height),
            ),
    );
  }

  @override
  bool shouldRepaint(AutumnMapleStaticPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

/// Deep dusk that dissolves into cream, with a diagonal star band and nebulae.
class MilkyWayStaticPainter extends CustomPainter {
  MilkyWayStaticPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            ScenePalette.galaxyDeep,
            ScenePalette.galaxyMid,
            ScenePalette.galaxyLilac,
            SceneAccents.neutral16,
            ScenePalette.roseCream,
          ],
          stops: const [0.0, 0.18, 0.38, 0.56, 0.78],
        ).createShader(rect),
    );

    // Two offset nebula layers, tilted with the star band.
    void drawNebula(
      Offset center,
      double radius,
      Color color,
      double alpha,
      double rotation,
    ) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(rotation);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: radius * 2.6,
          height: radius * 1.5,
        ),
        Paint()
          ..shader =
              RadialGradient(
                colors: [
                  color.withValues(alpha: alpha),
                  Colors.transparent,
                ],
              ).createShader(
                Rect.fromCenter(
                  center: Offset.zero,
                  width: radius * 2.6,
                  height: radius * 1.5,
                ),
              ),
      );
      canvas.restore();
    }

    drawNebula(
      Offset(size.width * 0.24, size.height * 0.13),
      size.width * 0.46,
      SceneAccents.sky41,
      0.42,
      -0.30,
    );
    drawNebula(
      Offset(size.width * 0.74, size.height * 0.16),
      size.width * 0.38,
      ScenePalette.galaxyRose,
      0.34,
      -0.24,
    );
    drawNebula(
      Offset(size.width * 0.50, size.height * 0.09),
      size.width * 0.32,
      SceneAccents.violet13,
      0.30,
      -0.35,
    );

    // Diagonal star band, denser in the middle.
    final bandStart = Offset(-size.width * 0.10, size.height * 0.26);
    final bandEnd = Offset(size.width * 1.10, size.height * 0.02);
    final random = math.Random(23);
    for (var i = 0; i < 230; i++) {
      final t = random.nextDouble();
      final base = Offset.lerp(bandStart, bandEnd, t)!;
      final spread = size.height * 0.085 * (1.0 - (t - 0.5).abs() * 1.2);
      final jitter = Offset(
        (random.nextDouble() - 0.5) * size.width * 0.08,
        (random.nextDouble() - 0.5) * spread * 2,
      );
      final position = base + jitter;
      final radius = 0.45 + random.nextDouble() * 1.1;
      final alpha = 0.16 + random.nextDouble() * 0.55;
      canvas.drawCircle(
        position,
        radius,
        Paint()..color = ScenePalette.starWarm.withValues(alpha: alpha),
      );
    }

    // Sparse brighter stars with tiny halos.
    for (var i = 0; i < 26; i++) {
      final position = Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * size.height * 0.42,
      );
      final radius = 0.8 + random.nextDouble() * 1.1;
      canvas.drawCircle(
        position,
        radius * 3.1,
        Paint()..color = ScenePalette.starWarm.withValues(alpha: 0.05),
      );
      canvas.drawCircle(
        position,
        radius,
        Paint()..color = ScenePalette.starWarm.withValues(alpha: 0.75),
      );
    }

    // A few four-point sparkles.
    for (var i = 0; i < 5; i++) {
      final position = Offset(
        size.width * (0.12 + random.nextDouble() * 0.76),
        size.height * (0.03 + random.nextDouble() * 0.28),
      );
      final length = size.width * (0.012 + random.nextDouble() * 0.014);
      final paint = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 0.9
        ..color = ScenePalette.starWarm.withValues(alpha: 0.58);
      canvas.drawLine(
        position - Offset(length, 0),
        position + Offset(length, 0),
        paint,
      );
      canvas.drawLine(
        position - Offset(0, length),
        position + Offset(0, length),
        paint,
      );
    }

    // The night melts into the brand cream instead of ending abruptly.
    canvas.drawRect(
      Rect.fromLTRB(0, size.height * 0.34, size.width, size.height),
      Paint()
        ..shader =
            LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                ScenePalette.galaxyLilac.withValues(alpha: 0.0),
                (isDark ? AppTheme.deepNight : ScenePalette.roseCream)
                    .withValues(alpha: 0.92),
              ],
              stops: const [0.0, 0.72],
            ).createShader(
              Rect.fromLTRB(0, size.height * 0.34, size.width, size.height),
            ),
    );
  }

  @override
  bool shouldRepaint(MilkyWayStaticPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
