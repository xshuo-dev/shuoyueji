import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'scene_accents.dart';
import 'scene_kind.dart';

/// Procedural art direction for Ambient Background 3.0.
///
/// Every scene is painted as a far / middle / near composition, with separate
/// light and dark palettes. This is deliberately not a photograph and not a
/// black veil over one shared bitmap: the horizon, water, foliage and nebula
/// keep their depth at every aspect ratio. Dynamic petals, leaves, water and
/// meteors remain separate animated layers owned by the existing scene system.
class AmbientSceneArt extends CustomPainter {
  const AmbientSceneArt({required this.kind, required this.isDark});

  final SceneKind kind;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    switch (kind) {
      case SceneKind.roseGarden:
        _paintRoseGarden(canvas, size);
      case SceneKind.moonLake:
        _paintMoonLake(canvas, size);
      case SceneKind.autumnMaple:
        _paintAutumn(canvas, size);
      case SceneKind.milkyWay:
        _paintMilkyWay(canvas, size);
    }
  }

  void _paintRoseGarden(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final colors = isDark
        ? const [SceneAccents.sky13, SceneAccents.plum01, SceneAccents.rose22]
        : const [SceneAccents.sky44, SceneAccents.rose53, SceneAccents.clay45];
    _gradientRect(
      canvas,
      rect,
      colors,
      const [0.0, 0.48, 1.0],
    );

    // Far sky: a small sunset disk and broad, translucent evening cloud bands.
    final sun = Offset(w * 0.76, h * 0.29);
    _glow(
      canvas,
      sun,
      w * 0.32,
      isDark ? SceneAccents.clay30 : SceneAccents.amber42,
      isDark ? 0.20 : 0.42,
    );
    canvas.drawCircle(
      sun,
      w * 0.047,
      Paint()
        ..color = (isDark ? SceneAccents.clay35 : SceneAccents.amber51)
            .withValues(alpha: isDark ? 0.62 : 0.88),
    );
    _cloudBand(
      canvas,
      Offset(-w * 0.08, h * 0.17),
      w * 0.72,
      h * 0.038,
      isDark ? SceneAccents.plum05 : SceneAccents.clay47,
      isDark ? 0.08 : 0.24,
    );
    _cloudBand(
      canvas,
      Offset(w * 0.46, h * 0.39),
      w * 0.62,
      h * 0.026,
      isDark ? SceneAccents.rose50 : SceneAccents.amber50,
      isDark ? 0.08 : 0.20,
    );

    // Middle distance: two independent ridges make a real horizon rather than
    // one blurred gradient.
    _ridge(
      canvas,
      size,
      baseY: 0.55,
      amplitude: 0.055,
      phase: 0.3,
      color: isDark ? SceneAccents.sky29 : SceneAccents.neutral12,
      alpha: isDark ? 0.64 : 0.32,
    );
    _ridge(
      canvas,
      size,
      baseY: 0.63,
      amplitude: 0.045,
      phase: 1.7,
      color: isDark ? SceneAccents.plum02 : SceneAccents.neutral07,
      alpha: isDark ? 0.72 : 0.34,
    );

    // Meadow: a naturally curved near hill, not a straight rectangle.
    final meadow = Path()
      ..moveTo(0, h * 0.70)
      ..quadraticBezierTo(w * 0.28, h * 0.64, w * 0.55, h * 0.70)
      ..quadraticBezierTo(w * 0.82, h * 0.75, w, h * 0.68)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      meadow,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [SceneAccents.neutral04, SceneAccents.sky25]
              : const [SceneAccents.neutral14, SceneAccents.clay41],
        ).createShader(Rect.fromLTWH(0, h * 0.64, w, h * 0.36)),
    );

    // Low-saturation flowers: quieter in the centre, more articulated at the
    // edges, so cards remain the visual foreground.
    final rng = math.Random(3017);
    for (var i = 0; i < 104; i++) {
      final depth = rng.nextDouble();
      final x = rng.nextDouble() * w;
      final y = h * (0.72 + depth * 0.26);
      final edge = (x / w - 0.5).abs() * 2;
      final scale = (0.42 + depth * 0.92) * (w / 411);
      final stemTop = Offset(x, y);
      final stemBottom = Offset(x + (rng.nextDouble() - 0.5) * 3, y + 13 * scale);
      canvas.drawLine(
        stemBottom,
        stemTop,
        Paint()
          ..strokeWidth = 0.65 + scale * 0.35
          ..color = (isDark ? SceneAccents.neutral06 : SceneAccents.neutral09)
              .withValues(alpha: isDark ? 0.30 : 0.38),
      );
      final palette = isDark
          ? const [SceneAccents.rose36, SceneAccents.rose42, SceneAccents.lilac03]
          : const [SceneAccents.rose48, SceneAccents.rose52, SceneAccents.violet07];
      final alpha = (isDark ? 0.20 : 0.28) + edge * (isDark ? 0.20 : 0.24);
      final r = (1.7 + depth * 3.1) * (w / 411);
      final flower = Paint()
        ..color = palette[i % palette.length].withValues(alpha: alpha);
      canvas.drawCircle(stemTop, r, flower);
      if (i % 3 == 0) {
        canvas.drawCircle(
          stemTop + Offset(r * 0.7, -r * 0.18),
          r * 0.64,
          flower,
        );
      }
      canvas.drawCircle(
        stemTop,
        math.max(0.55, r * 0.24),
        Paint()
          ..color = SceneAccents.amber41.withValues(
            alpha: isDark ? 0.32 : 0.66,
          ),
      );
    }

    // Near grass silhouettes frame the bottom corners without becoming a hedge
    // across the content area.
    final grass = Paint()
      ..strokeCap = StrokeCap.round
      ..color = (isDark ? SceneAccents.neutral05 : SceneAccents.neutral10)
          .withValues(alpha: isDark ? 0.36 : 0.30);
    for (var i = 0; i < 34; i++) {
      final left = i.isEven;
      final x = left ? rng.nextDouble() * w * 0.17 : w * (0.83 + rng.nextDouble() * 0.17);
      final base = h * (0.95 + rng.nextDouble() * 0.05);
      final height = h * (0.018 + rng.nextDouble() * 0.045);
      canvas.drawLine(
        Offset(x, base),
        Offset(x + (rng.nextDouble() - 0.5) * 9, base - height),
        grass..strokeWidth = 0.8 + rng.nextDouble() * 1.1,
      );
    }
    _bottomShade(canvas, size, isDark ? 0.14 : 0.05);
  }

  void _paintMoonLake(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final colors = isDark
        ? const [SceneAccents.sky02, SceneAccents.sky21, SceneAccents.violet03]
        : const [SceneAccents.sky26, SceneAccents.violet04, SceneAccents.neutral08];
    _gradientRect(
      canvas,
      Offset.zero & size,
      colors,
      const [0.0, 0.52, 1.0],
    );

    // Sparse fixed stars, each with its own size and luminance.
    final rng = math.Random(8123);
    for (var i = 0; i < 38; i++) {
      final x = rng.nextDouble() * w;
      final y = h * (0.025 + rng.nextDouble() * 0.43);
      final radius = 0.45 + rng.nextDouble() * 1.25;
      canvas.drawCircle(
        Offset(x, y),
        radius,
        Paint()
          ..color = SceneAccents.amber54.withValues(
            alpha: (isDark ? 0.20 : 0.26) + rng.nextDouble() * 0.38,
          ),
      );
      if (i % 13 == 0) {
        _sparkle(canvas, Offset(x, y), radius * 3.4, isDark ? 0.24 : 0.30);
      }
    }

    final moon = Offset(w * 0.80, h * 0.135);
    _glow(
      canvas,
      moon,
      w * 0.30,
      SceneAccents.amber44,
      isDark ? 0.34 : 0.44,
    );
    canvas.drawCircle(
      moon,
      w * 0.072,
      Paint()..color = SceneAccents.amber48.withValues(alpha: 0.96),
    );
    canvas.drawCircle(
      moon.translate(-w * 0.018, -w * 0.010),
      w * 0.014,
      Paint()..color = SceneAccents.amber13.withValues(alpha: 0.42),
    );
    canvas.drawCircle(
      moon.translate(w * 0.022, w * 0.018),
      w * 0.009,
      Paint()..color = SceneAccents.amber13.withValues(alpha: 0.28),
    );

    // Far and middle shores; the water remains a separate near plane.
    _ridge(
      canvas,
      size,
      baseY: 0.535,
      amplitude: 0.052,
      phase: 0.6,
      color: isDark ? SceneAccents.sky12 : SceneAccents.sky27,
      alpha: isDark ? 0.88 : 0.64,
    );
    _ridge(
      canvas,
      size,
      baseY: 0.595,
      amplitude: 0.030,
      phase: 2.2,
      color: isDark ? SceneAccents.sky18 : SceneAccents.lilac02,
      alpha: isDark ? 0.90 : 0.72,
    );

    final waterTop = h * 0.62;
    final waterRect = Rect.fromLTWH(0, waterTop, w, h - waterTop);
    canvas.drawRect(
      waterRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [SceneAccents.sky24, SceneAccents.sky07]
              : const [SceneAccents.sky33, SceneAccents.sky23],
        ).createShader(waterRect),
    );

    // Horizontal surface marks widen towards the viewer. The moon reflection is
    // broken into short horizontal glints, never a solid vertical stripe.
    for (var i = 0; i < 25; i++) {
      final row = i / 25;
      final y = waterTop + h * (0.012 + row * 0.35);
      final span = w * (0.10 + row * 0.30) * (0.6 + rng.nextDouble() * 0.8);
      final x = rng.nextDouble() * (w - span);
      canvas.drawLine(
        Offset(x, y),
        Offset(x + span, y + rng.nextDouble() * 0.7),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 0.55 + row * 0.75
          ..color = SceneAccents.violet09.withValues(
            alpha: (isDark ? 0.045 : 0.07) + row * 0.025,
          ),
      );
    }
    for (var i = 0; i < 18; i++) {
      final row = i / 18;
      final y = waterTop + h * (0.016 + row * 0.31);
      final spread = w * (0.022 + row * 0.095);
      final offset = (rng.nextDouble() - 0.5) * spread * 1.8;
      final width = spread * (0.35 + rng.nextDouble() * 0.75);
      canvas.drawLine(
        Offset(moon.dx + offset - width / 2, y),
        Offset(moon.dx + offset + width / 2, y),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 0.8 + row * 1.1
          ..color = SceneAccents.amber39.withValues(
            alpha: (isDark ? 0.16 : 0.20) * (1.0 - row * 0.55),
          ),
      );
    }

    // Near-bank reeds give the empty part of the page a finished lower edge.
    final reed = Paint()
      ..strokeCap = StrokeCap.round
      ..color = (isDark ? SceneAccents.sky10 : SceneAccents.sky19)
          .withValues(alpha: isDark ? 0.72 : 0.58);
    for (var i = 0; i < 20; i++) {
      final left = i < 10;
      final x = left ? rng.nextDouble() * w * 0.11 : w * (0.89 + rng.nextDouble() * 0.11);
      final base = h * (0.96 + rng.nextDouble() * 0.04);
      final tip = base - h * (0.035 + rng.nextDouble() * 0.075);
      canvas.drawLine(
        Offset(x, base),
        Offset(x + (rng.nextDouble() - 0.5) * 12, tip),
        reed..strokeWidth = 1.0 + rng.nextDouble() * 1.4,
      );
    }
  }

  void _paintAutumn(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final colors = isDark
        ? const [SceneAccents.lilac01, SceneAccents.wine05, SceneAccents.rose12]
        : const [SceneAccents.amber49, SceneAccents.amber26, SceneAccents.clay33];
    _gradientRect(
      canvas,
      Offset.zero & size,
      colors,
      const [0.0, 0.54, 1.0],
    );

    final sun = Offset(w * 0.10, h * 0.10);
    _glow(
      canvas,
      sun,
      w * 0.74,
      isDark ? SceneAccents.clay27 : SceneAccents.amber28,
      isDark ? 0.18 : 0.42,
    );
    // Soft sun shafts, clipped to the page and kept out of the text contrast.
    for (var i = 0; i < 3; i++) {
      final path = Path()
        ..moveTo(-w * 0.05, h * (0.02 + i * 0.055))
        ..lineTo(w * (0.48 + i * 0.15), h)
        ..lineTo(w * (0.63 + i * 0.15), h)
        ..lineTo(w * 0.10, h * (0.02 + i * 0.055))
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..color = SceneAccents.amber32.withValues(
            alpha: isDark ? 0.025 : 0.075,
          ),
      );
    }

    // Distant copper tree line with separate crowns and trunks.
    final rng = math.Random(4181);
    for (var i = 0; i < 20; i++) {
      final x = w * (i / 19) + (rng.nextDouble() - 0.5) * w * 0.025;
      final y = h * (0.49 + rng.nextDouble() * 0.055);
      final radius = w * (0.055 + rng.nextDouble() * 0.045);
      final tint = isDark
          ? const [SceneAccents.rose05, SceneAccents.sand02, SceneAccents.rose02]
          : const [SceneAccents.clay24, SceneAccents.amber02, SceneAccents.clay16];
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: radius * 1.7, height: radius),
        Paint()..color = tint[i % 3].withValues(alpha: isDark ? 0.34 : 0.30),
      );
      canvas.drawLine(
        Offset(x, y + radius * 0.20),
        Offset(x, h * 0.68),
        Paint()
          ..strokeWidth = 1.0
          ..color = SceneAccents.rose13.withValues(alpha: isDark ? 0.28 : 0.22),
      );
    }

    // Middle plane: a warm paper clearing and one illustrative branch from the
    // left. The centre stays quiet enough for plans and notes.
    final ground = Rect.fromLTWH(0, h * 0.65, w, h * 0.35);
    canvas.drawRect(
      ground,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [SceneAccents.wine06, SceneAccents.neutral03]
              : const [SceneAccents.amber16, SceneAccents.amber58],
        ).createShader(ground),
    );
    final branch = Path()
      ..moveTo(-w * 0.03, h * 0.77)
      ..cubicTo(w * 0.05, h * 0.63, w * 0.08, h * 0.43, w * 0.19, h * 0.25);
    canvas.drawPath(
      branch,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w * 0.012
        ..color = (isDark ? SceneAccents.wine08 : SceneAccents.sand03)
            .withValues(alpha: isDark ? 0.66 : 0.58),
    );
    for (var i = 0; i < 3; i++) {
      final twig = Path()
        ..moveTo(w * (0.065 + i * 0.035), h * (0.56 - i * 0.09))
        ..quadraticBezierTo(
          w * (0.15 + i * 0.02),
          h * (0.49 - i * 0.08),
          w * (0.25 + i * 0.03),
          h * (0.48 - i * 0.09),
        );
      canvas.drawPath(
        twig,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = w * 0.005
          ..color = (isDark ? SceneAccents.wine08 : SceneAccents.sand03)
              .withValues(alpha: isDark ? 0.54 : 0.48),
      );
    }

    // Near leaf silhouettes are concentrated in the corners; no grey wash.
    for (var i = 0; i < 28; i++) {
      final left = i.isEven;
      final x = left ? rng.nextDouble() * w * 0.18 : w * (0.82 + rng.nextDouble() * 0.18);
      final y = h * (0.18 + rng.nextDouble() * 0.68);
      final leafScale = w * (0.012 + rng.nextDouble() * 0.017);
      final tint = isDark
          ? const [SceneAccents.clay01, SceneAccents.rose14, SceneAccents.clay02]
          : const [SceneAccents.clay08, SceneAccents.clay21, SceneAccents.rose37];
      _mapleLeaf(
        canvas,
        Offset(x, y),
        leafScale,
        rng.nextDouble() * math.pi * 2,
        tint[i % 3].withValues(alpha: isDark ? 0.34 : 0.30),
      );
    }
    for (var i = 0; i < 18; i++) {
      final x = rng.nextDouble() * w;
      final y = h * (0.12 + rng.nextDouble() * 0.58);
      canvas.drawCircle(
        Offset(x, y),
        0.7 + rng.nextDouble() * 1.8,
        Paint()
          ..color = SceneAccents.amber31.withValues(
            alpha: isDark ? 0.16 : 0.30,
          ),
      );
    }
    _bottomShade(canvas, size, isDark ? 0.10 : 0.025);
  }

  void _paintMilkyWay(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final colors = isDark
        ? const [SceneAccents.sky01, SceneAccents.sky15, SceneAccents.violet02]
        : const [SceneAccents.sky14, SceneAccents.sky31, SceneAccents.violet05];
    _gradientRect(
      canvas,
      Offset.zero & size,
      colors,
      const [0.0, 0.55, 1.0],
    );

    // Three separate nebula masses with different temperatures, plus a thin
    // galactic ribbon. Their edges are transparent, so there is no grey plate.
    _glow(canvas, Offset(w * 0.24, h * 0.16), w * 0.48,
        SceneAccents.sky39, isDark ? 0.16 : 0.22);
    _glow(canvas, Offset(w * 0.74, h * 0.23), w * 0.40,
        SceneAccents.plum03, isDark ? 0.12 : 0.17);
    _glow(canvas, Offset(w * 0.48, h * 0.39), w * 0.52,
        SceneAccents.sky36, isDark ? 0.10 : 0.15);
    final ribbon = Path()
      ..moveTo(-w * 0.12, h * 0.31)
      ..quadraticBezierTo(w * 0.44, h * 0.08, w * 1.10, h * 0.31)
      ..lineTo(w * 1.10, h * 0.42)
      ..quadraticBezierTo(w * 0.46, h * 0.20, -w * 0.12, h * 0.43)
      ..close();
    canvas.drawPath(
      ribbon,
      Paint()
        ..shader = LinearGradient(
          colors: [
            SceneAccents.violet06.withValues(alpha: 0.0),
            SceneAccents.plum06.withValues(alpha: isDark ? 0.10 : 0.15),
            SceneAccents.rose51.withValues(alpha: isDark ? 0.08 : 0.12),
            SceneAccents.violet06.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.38, 0.67, 1.0],
        ).createShader(Offset.zero & size),
    );

    final rng = math.Random(7139);
    for (var i = 0; i < 72; i++) {
      final x = rng.nextDouble() * w;
      final y = h * (0.018 + rng.nextDouble() * 0.57);
      final radius = 0.4 + rng.nextDouble() * 1.45;
      final alpha = (isDark ? 0.22 : 0.28) + rng.nextDouble() * 0.50;
      canvas.drawCircle(
        Offset(x, y),
        radius,
        Paint()..color = SceneAccents.amber49.withValues(alpha: alpha),
      );
      if (i % 17 == 0) _sparkle(canvas, Offset(x, y), radius * 4.0, alpha * 0.45);
    }

    // A very small constellation supplies structure without becoming a pattern.
    final constellation = <Offset>[
      Offset(w * 0.15, h * 0.10),
      Offset(w * 0.22, h * 0.075),
      Offset(w * 0.27, h * 0.13),
      Offset(w * 0.33, h * 0.105),
    ];
    canvas.drawPath(
      Path()..addPolygon(constellation, false),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.55
        ..color = SceneAccents.violet12.withValues(alpha: isDark ? 0.14 : 0.20),
    );

    _ridge(
      canvas,
      size,
      baseY: 0.76,
      amplitude: 0.045,
      phase: 1.4,
      color: isDark ? SceneAccents.sky03 : SceneAccents.sky16,
      alpha: isDark ? 0.82 : 0.58,
    );
    _ridge(
      canvas,
      size,
      baseY: 0.86,
      amplitude: 0.032,
      phase: 2.8,
      color: isDark ? SceneAccents.sky05 : SceneAccents.violet01,
      alpha: isDark ? 0.90 : 0.68,
    );
    _bottomShade(canvas, size, isDark ? 0.20 : 0.08);
  }

  void _gradientRect(
    Canvas canvas,
    Rect rect,
    List<Color> colors,
    List<double> stops,
  ) {
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
          stops: stops,
        ).createShader(rect),
    );
  }

  void _glow(Canvas canvas, Offset center, double radius, Color color, double alpha) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0.0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  void _cloudBand(Canvas canvas, Offset origin, double width, double height, Color color, double alpha) {
    final path = Path()
      ..moveTo(origin.dx, origin.dy)
      ..quadraticBezierTo(
        origin.dx + width * 0.28,
        origin.dy - height * 0.9,
        origin.dx + width * 0.52,
        origin.dy,
      )
      ..quadraticBezierTo(
        origin.dx + width * 0.76,
        origin.dy + height * 0.65,
        origin.dx + width,
        origin.dy - height * 0.12,
      )
      ..lineTo(origin.dx + width, origin.dy + height * 0.62)
      ..quadraticBezierTo(
        origin.dx + width * 0.46,
        origin.dy + height * 1.25,
        origin.dx,
        origin.dy + height * 0.45,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: alpha));
  }

  void _ridge(
    Canvas canvas,
    Size size, {
    required double baseY,
    required double amplitude,
    required double phase,
    required Color color,
    required double alpha,
  }) {
    final w = size.width;
    final h = size.height;
    final path = Path()..moveTo(0, h);
    for (var i = 0; i <= 12; i++) {
      final x = w * i / 12;
      final wave = math.sin(i * 0.82 + phase) * 0.55 + math.sin(i * 1.73 + phase * 0.6) * 0.25;
      final y = h * (baseY + wave * amplitude);
      if (i == 0) {
        path.lineTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: alpha));
  }

  void _sparkle(Canvas canvas, Offset center, double radius, double alpha) {
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.65
      ..color = SceneAccents.amber45.withValues(alpha: alpha);
    canvas.drawLine(center - Offset(radius, 0), center + Offset(radius, 0), paint);
    canvas.drawLine(center - Offset(0, radius), center + Offset(0, radius), paint);
  }

  void _mapleLeaf(Canvas canvas, Offset center, double size, double angle, Color color) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    canvas.scale(size, size);
    final path = Path()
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
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  void _bottomShade(Canvas canvas, Size size, double alpha) {
    final rect = Rect.fromLTWH(0, size.height * 0.78, size.width, size.height * 0.22);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withValues(alpha: 0.0), Colors.black.withValues(alpha: alpha)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(AmbientSceneArt oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.isDark != isDark;
}

/// Very small animated light layer shared by the home and calendar backdrops.
/// Petals and water have their own established painters; this adds only slow
/// environmental breathing, so there is no duplicate particle system.
class AmbientEnvironmentPainter extends CustomPainter {
  const AmbientEnvironmentPainter({required this.scene, required this.animation})
      : super(repaint: animation);

  final DreamyEnvironmentScene scene;
  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    final pulse = ambientEnvironmentPulse(t);
    if (scene == DreamyEnvironmentScene.sunset) {
      final center = Offset(size.width * 0.76, size.height * 0.29);
      final radius = size.width * 0.42;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              SceneAccents.amber29.withValues(alpha: 0.025 + pulse * 0.045),
              SceneAccents.amber29.withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
      return;
    }
    final center = Offset(size.width * 0.80, size.height * 0.135);
    final radius = size.width * 0.32;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            SceneAccents.amber40.withValues(alpha: 0.020 + pulse * 0.045),
            SceneAccents.amber40.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(AmbientEnvironmentPainter oldDelegate) =>
      oldDelegate.scene != scene || oldDelegate.animation != animation;
}

enum DreamyEnvironmentScene { sunset, moonlight }

/// Exposed for deterministic motion tests; returns a slow 24-second breath.
double ambientEnvironmentPulse(double elapsedSeconds) =>
    0.5 + 0.5 * math.sin(elapsedSeconds * math.pi * 2 / 24);
