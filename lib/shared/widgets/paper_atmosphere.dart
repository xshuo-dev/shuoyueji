import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import '../design/shuo_accents.dart';

/// A quiet warm-paper atmosphere painted over the scene plate.
///
/// This layer is deliberately static: one cached [CustomPaint] per page size
/// adds the warmth, paper grain and soft vignette that make the photographic
/// scene read as printed stationery instead of a wallpaper. It never absorbs
/// gestures and never repaints while scrolling.
class PaperAtmosphereOverlay extends StatelessWidget {
  const PaperAtmosphereOverlay({
    super.key,
    this.warmth = 1.0,
    this.grain = 1.0,
  });

  /// Multiplier for the cream/champagne wash (0 disables it).
  final double warmth;

  /// Multiplier for the paper grain (0 disables it).
  final double grain;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _PaperAtmospherePainter(
            isDark: isDark,
            warmth: warmth,
            grain: grain,
          ),
          isComplex: true,
          willChange: false,
        ),
      ),
    );
  }
}

class _PaperAtmospherePainter extends CustomPainter {
  _PaperAtmospherePainter({
    required this.isDark,
    required this.warmth,
    required this.grain,
  });

  final bool isDark;
  final double warmth;
  final double grain;

  static const List<Color> _grainPalette = <Color>[
    ShuoAccents.paperWarmBrown,
    ShuoAccents.paperRose,
    ShuoAccents.paperGold,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;

    // A very light warm tint unifies the photographic scene with the cream
    // pages: the top stays airy, the bottom settles into the paper.
    final tint = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: isDark
          ? [
              AppTheme.nightSurface.withValues(alpha: 0.22 * warmth),
              AppTheme.deepNight.withValues(alpha: 0.10 * warmth),
              AppTheme.deepNight.withValues(alpha: 0.24 * warmth),
            ]
          : [
              AppTheme.cream.withValues(alpha: 0.16 * warmth),
              AppTheme.cream.withValues(alpha: 0.03 * warmth),
              AppTheme.warmGray50.withValues(alpha: 0.18 * warmth),
            ],
      stops: const [0.0, 0.46, 1.0],
    ).createShader(rect);
    canvas.drawRect(rect, Paint()..shader = tint);

    // Two off-canvas blooms act like window light on paper: champagne in the
    // top-left corner, a rose reflection in the bottom-right.
    _drawBloom(
      canvas,
      size: size,
      center: const Alignment(-1.18, -1.08),
      radius: 0.95,
      color: isDark
          ? AppTheme.champagne.withValues(alpha: 0.10 * warmth)
          : AppTheme.champagne.withValues(alpha: 0.16 * warmth),
    );
    _drawBloom(
      canvas,
      size: size,
      center: const Alignment(1.25, 1.10),
      radius: 0.85,
      color: isDark
          ? AppTheme.darkBlushAccent.withValues(alpha: 0.08 * warmth)
          : AppTheme.blush.withValues(alpha: 0.12 * warmth),
    );

    // Paper grain: a fixed, deterministic scatter of short fibres. Drawing it
    // once and caching the layer keeps it free during scroll.
    if (grain > 0) {
      final random = math.Random(20261025);
      final count = (size.width * size.height / 9000).round().clamp(90, 900);
      final paint = Paint()..strokeCap = StrokeCap.round;
      for (var i = 0; i < count; i++) {
        final x = random.nextDouble() * size.width;
        final y = random.nextDouble() * size.height;
        final length = 0.6 + random.nextDouble() * 1.8;
        final tilt = (random.nextDouble() - 0.5) * 1.2;
        final color = _grainPalette[random.nextInt(_grainPalette.length)];
        final alpha =
            (isDark ? 0.050 : 0.038) *
            grain *
            (0.35 + random.nextDouble() * 0.65);
        paint
          ..color = color.withValues(alpha: alpha)
          ..strokeWidth = 0.5 + random.nextDouble() * 0.7;
        canvas.drawLine(
          Offset(x, y),
          Offset(x + length * math.cos(tilt), y + length * math.sin(tilt)),
          paint,
        );
      }
    }

    // A warm vignette keeps the corners from looking like a raw photograph.
    final vignette = RadialGradient(
      center: Alignment.center,
      radius: 1.05,
      colors: [
        Colors.transparent,
        (isDark ? AppTheme.deepNight : AppTheme.warmGray200).withValues(
          alpha: (isDark ? 0.22 : 0.13) * warmth,
        ),
      ],
      stops: const [0.58, 1.0],
    ).createShader(rect);
    canvas.drawRect(rect, Paint()..shader = vignette);
  }

  void _drawBloom(
    Canvas canvas, {
    required Size size,
    required Alignment center,
    required double radius,
    required Color color,
  }) {
    final cx = (center.x + 1) / 2 * size.width;
    final cy = (center.y + 1) / 2 * size.height;
    final r = size.shortestSide * radius;
    final shader = RadialGradient(
      colors: [color, color.withValues(alpha: 0)],
    ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r));
    canvas.drawCircle(Offset(cx, cy), r, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_PaperAtmospherePainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.warmth != warmth ||
        oldDelegate.grain != grain;
  }
}
