import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'maple_leaf_drift.dart';
import 'meteor_shower.dart';
import 'scene_animated_painters.dart';
import 'scene_kind.dart';

/// Motion overlays for the approved E5 raster plates.
///
/// These are deliberately light: particles are cached sprites, the moon scene
/// only paints in the lake band, and the galaxy only paints in the sky band.
/// The static plate is never redrawn or blurred per frame.
CustomPainter rasterSceneAnimation(
  SceneKind kind, {
  required Animation<double> animation,
}) {
  return switch (kind) {
    SceneKind.roseGarden => RasterRosePetalsPainter(animation: animation),
    SceneKind.moonLake => RasterMoonWaterPainter(animation: animation),
    SceneKind.autumnMaple => MapleLeafDriftPainter(animation: animation),
    SceneKind.milkyWay => RasterMilkyWayPainter(animation: animation),
  };
}

Rect? rasterAnimationBand(SceneKind kind) {
  return switch (kind) {
    // The moon halo and light shaft start in the sky; ripples and the
    // reflection still stay on the water only.
    SceneKind.moonLake => const Rect.fromLTRB(0, 0.02, 1, 1),
    // Twinkles, nebula pulse and meteors stay in the sky.
    SceneKind.milkyWay => const Rect.fromLTRB(0, 0, 1, 0.56),
    SceneKind.roseGarden || SceneKind.autumnMaple => null,
  };
}

// ─── 首页 · 玫瑰花瓣 ───────────────────────────────────────────────────
class RasterRosePetalsPainter extends SceneAnimatedPainter {
  RasterRosePetalsPainter({required super.animation})
    : _petals = List<_RosePetal>.generate(30, (index) {
        final random = math.Random(9100 + index * 31);
        final margin = index % 2 == 0
            ? 0.24 +
                  random.nextDouble() *
                      0.52 // half cross the middle, like real petals
            : (index % 4 == 1
                  ? 0.02 + random.nextDouble() * 0.22
                  : 0.76 + random.nextDouble() * 0.22);
        return _RosePetal(
          start: random.nextDouble(),
          baseX: margin,
          speed: 0.014 + random.nextDouble() * 0.030,
          size: 16 + random.nextDouble() * 24,
          sway: 0.020 + random.nextDouble() * 0.040,
          swayFreq: 0.18 + random.nextDouble() * 0.34,
          phase: random.nextDouble() * math.pi * 2,
          spin: (random.nextDouble() - 0.5) * 1.1,
          flipFreq: 0.18 + random.nextDouble() * 0.32,
          shape: index % 3,
          tint: index % 4,
          opacity: 0.52 + random.nextDouble() * 0.32,
          depth: 0.60 + random.nextDouble() * 0.60,
        );
      });

  final List<_RosePetal> _petals;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    for (final petal in _petals) {
      final progress = (petal.start + t * petal.speed) % 1.15;
      // Keep the masthead clean: petals fade in below 9% of the page.
      final y = size.height * 0.09 + progress * size.height * 1.02;
      final x =
          petal.baseX * size.width +
          math.sin(t * petal.swayFreq * math.pi * 2 + petal.phase) *
              petal.sway *
              size.width;
      final rotation = petal.phase * 0.3 + t * petal.spin;
      final flip = math
          .cos(t * petal.flipFreq * math.pi * 2 + petal.phase)
          .abs();
      final scaleX = 0.42 + 0.58 * flip;
      final fadeIn = (progress / 0.10).clamp(0.0, 1.0);
      final fadeOut = ((1.15 - progress) / 0.16).clamp(0.0, 1.0);
      final opacity = petal.opacity * fadeIn * fadeOut;
      if (opacity <= 0.01) continue;
      if (petal.depth >= 0.95) {
        final glowRadius = petal.size * petal.depth * 1.5;
        canvas.drawCircle(
          Offset(x, y),
          glowRadius,
          Paint()
            ..shader =
                RadialGradient(
                  colors: [
                    ScenePalette.roseSoft.withValues(alpha: 0.10 * opacity),
                    ScenePalette.roseSoft.withValues(alpha: 0.0),
                  ],
                ).createShader(
                  Rect.fromCircle(center: Offset(x, y), radius: glowRadius),
                ),
        );
      }
      final sprite = SceneSpriteCache.petal(petal.shape, petal.tint);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(rotation);
      canvas.scale(petal.size * petal.depth * scaleX, petal.size * petal.depth);
      canvas.drawImageRect(
        sprite,
        Rect.fromLTWH(0, 0, sprite.width.toDouble(), sprite.height.toDouble()),
        const Rect.fromLTWH(-0.5, -0.5, 1, 1),
        Paint()
          ..filterQuality = FilterQuality.low
          ..colorFilter = ColorFilter.mode(
            Color.fromRGBO(255, 255, 255, opacity),
            BlendMode.modulate,
          ),
      );
      canvas.restore();
    }
  }
}

class _RosePetal {
  const _RosePetal({
    required this.start,
    required this.baseX,
    required this.speed,
    required this.size,
    required this.sway,
    required this.swayFreq,
    required this.phase,
    required this.spin,
    required this.flipFreq,
    required this.shape,
    required this.tint,
    required this.opacity,
    required this.depth,
  });

  final double start;
  final double baseX;
  final double speed;
  final double size;
  final double sway;
  final double swayFreq;
  final double phase;
  final double spin;
  final double flipFreq;
  final int shape;
  final int tint;
  final double opacity;
  final double depth;
}

// ─── 日历 · 月光湖水 ───────────────────────────────────────────────────
class RasterMoonWaterPainter extends SceneAnimatedPainter {
  RasterMoonWaterPainter({
    required super.animation,
    this.moonXFraction = 0.56,
    this.moonYFraction = 0.105,
    this.waterTopFraction = 0.45,
    this.reflectionBottomFraction = 0.93,
  }) : _ripples = List<_Ripple>.generate(24, (index) {
         final random = math.Random(4600 + index * 17);
         return _Ripple(
           t: random.nextDouble(),
           width: 0.05 + random.nextDouble() * 0.16,
           x: random.nextDouble(),
           speed: 0.18 + random.nextDouble() * 0.30,
           phase: random.nextDouble() * math.pi * 2,
           alpha: 0.045 + random.nextDouble() * 0.07,
         );
       });

  final List<_Ripple> _ripples;

  /// Normalised moon position, so the same shimmer can sit on the Redesign 2.0
  /// plate (moon at 0.74/0.19) without duplicating the painter.
  final double moonXFraction;
  final double moonYFraction;
  final double waterTopFraction;
  final double reflectionBottomFraction;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    final slow = 0.85 + 0.15 * math.sin(t * math.pi * 2 / 19);
    final waterTop = size.height * waterTopFraction;
    final moonX = size.width * moonXFraction;

    // Breathing halo around the moon; visible above the calendar card.
    final breath = 0.5 + 0.5 * math.sin(t * math.pi * 2 / 17);
    final haloCenter = Offset(moonX, size.height * moonYFraction);
    final haloRadius = size.width * (0.30 + breath * 0.045);
    canvas.drawCircle(
      haloCenter,
      haloRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            ScenePalette.moonGlow.withValues(alpha: 0.07 + breath * 0.06),
            ScenePalette.moonGlow.withValues(alpha: 0.025),
            ScenePalette.moonGlow.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(Rect.fromCircle(center: haloCenter, radius: haloRadius)),
    );

    // Moonlight falling to the lake: a quiet cone from the moon to the water,
    // with a few soft rays so the light reads as beams, not a spotlight.
    final shaftTop = size.height * (moonYFraction + 0.005);
    final shaftBottom = size.height * 0.46;
    final shaft = Path()
      ..moveTo(moonX - size.width * 0.055, shaftTop)
      ..lineTo(moonX + size.width * 0.055, shaftTop)
      ..lineTo(moonX + size.width * 0.22, shaftBottom)
      ..lineTo(moonX - size.width * 0.22, shaftBottom)
      ..close();
    canvas.drawPath(
      shaft,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            ScenePalette.moonGlow.withValues(alpha: 0.10 + breath * 0.035),
            ScenePalette.moonGlow.withValues(alpha: 0.035),
            ScenePalette.moonGlow.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromLTRB(0, shaftTop, size.width, shaftBottom)),
    );
    for (var i = 0; i < 5; i++) {
      final spread = (i - 2) * size.width * 0.075;
      final ray = Path()
        ..moveTo(moonX + spread * 0.25, shaftTop)
        ..lineTo(moonX + spread * 0.55, shaftTop)
        ..lineTo(moonX + spread * 1.9 + size.width * 0.03, shaftBottom)
        ..lineTo(moonX + spread * 1.9 - size.width * 0.03, shaftBottom)
        ..close();
      canvas.drawPath(
        ray,
        Paint()
          ..color = ScenePalette.moonGlow.withValues(
            alpha: 0.011 + breath * 0.007,
          ),
      );
    }

    // Ripples spread across the whole water band.
    final ripplePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.9;
    for (final ripple in _ripples) {
      final depthT = ripple.t;
      final y = waterTop + depthT * depthT * size.height * 0.52;
      final drift = math.sin(t * ripple.speed * math.pi * 2 / 4 + ripple.phase);
      final x = (ripple.x + drift * 0.035) * size.width;
      final width = ripple.width * size.width * (0.7 + depthT * 0.8);
      ripplePaint.color = ScenePalette.lakeShine.withValues(
        alpha: (ripple.alpha * 2.1 * slow * (0.5 + depthT * 0.8)).clamp(
          0.02,
          0.26,
        ),
      );
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + width, size.width), y),
        ripplePaint,
      );
    }

    // Foreground shimmer in the visible strip between the month card and the
    // detail card, where the water is not covered by opaque content.
    for (var i = 0; i < 6; i++) {
      final y = waterTop + size.height * (0.012 + i * 0.020);
      final drift =
          math.sin(t * 0.22 * math.pi * 2 + i * 1.3) * size.width * 0.02;
      final width = size.width * (0.06 + (i % 3) * 0.035);
      final x = size.width * (0.12 + i * 0.14) + drift;
      canvas.drawLine(
        Offset(x, y),
        Offset(x + width, y),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.3
          ..color = ScenePalette.lakeShine.withValues(
            alpha: (0.16 + 0.06 * math.sin(t * 0.3 * math.pi * 2 + i)) * slow,
          ),
      );
    }

    // Moon reflection: short, bright horizontal strokes with a slow shimmer.
    final reflectionTop = waterTop + size.height * 0.01;
    final reflectionBottom = size.height * reflectionBottomFraction;
    for (var i = 0; i < 18; i++) {
      final row = i / 17;
      final y = reflectionTop + row * (reflectionBottom - reflectionTop);
      final wobble = math.sin(t * 0.35 * math.pi * 2 + i * 0.55) * 0.007;
      final width =
          size.width *
          (0.055 + 0.045 * math.sin(i * 1.7).abs()) *
          (1 - row * 0.35);
      final x = (moonX / size.width + wobble) * size.width - width / 2;
      final alpha =
          (0.22 + 0.09 * math.sin(t * 0.5 * math.pi * 2 + i * 0.8)) *
          slow *
          (1 - row * 0.45);
      canvas.drawLine(
        Offset(x, y),
        Offset(x + width, y),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.1 + (i % 3) * 0.5
          ..color = ScenePalette.lakeShine.withValues(
            alpha: alpha.clamp(0.02, 0.22),
          ),
      );
    }

    // One broad, very soft sheen under the moon (no per-frame blur).
    final sheenRect = Rect.fromCenter(
      center: Offset(moonX, waterTop + size.height * 0.22),
      width: size.width * 0.34,
      height: size.height * 0.36,
    );
    canvas.drawOval(
      sheenRect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            ScenePalette.lakeShine.withValues(alpha: 0.035 * slow),
            ScenePalette.lakeShine.withValues(alpha: 0.0),
          ],
        ).createShader(sheenRect),
    );
  }
}

class _Ripple {
  const _Ripple({
    required this.t,
    required this.width,
    required this.x,
    required this.speed,
    required this.phase,
    required this.alpha,
  });

  final double t;
  final double width;
  final double x;
  final double speed;
  final double phase;
  final double alpha;
}

// ─── 计划笔记 · 枫叶飘落 ───────────────────────────────────────────────
// The drift itself lives in `maple_leaf_drift.dart`: a depth-sorted field of
// serrated palmate maple leaves over the authored maple-branch plate.

// ─── 我们 · 星河赴约 ───────────────────────────────────────────────────
// The meteor shower lives in `meteor_shower.dart`: a lane-stratified field of
// 12–16 continuously visible gradient trails in the sky band. The painter
// below keeps the nebula breathing and the twinkling stars and delegates the
// shower to [MeteorShowerPainter].
class RasterMilkyWayPainter extends SceneAnimatedPainter {
  RasterMilkyWayPainter({required super.animation})
    : _stars = List<_Star>.generate(36, (index) {
        final random = math.Random(5100 + index * 19);
        return _Star(
          x: random.nextDouble(),
          y: random.nextDouble() * 0.44,
          radius: 0.5 + random.nextDouble() * 1.8,
          baseOpacity: 0.16 + random.nextDouble() * 0.5,
          period: 4 + random.nextDouble() * 9,
          phase: random.nextDouble() * math.pi * 2,
          bright: index < 7,
        );
      }),
      _foregroundStars = List<_Star>.generate(18, (index) {
        final random = math.Random(6400 + index * 23);
        return _Star(
          x: 0.06 + random.nextDouble() * 0.88,
          y: 0.012 + random.nextDouble() * 0.12,
          radius: 1.0 + random.nextDouble() * 1.6,
          baseOpacity: 0.38 + random.nextDouble() * 0.42,
          period: 3 + random.nextDouble() * 5,
          phase: random.nextDouble() * math.pi * 2,
          bright: index % 3 == 0,
        );
      });

  late final MeteorShowerPainter _shower = MeteorShowerPainter(
    animation: animation,
  );
  final List<_Star> _stars;
  final List<_Star> _foregroundStars;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;

    // Very slow nebula breathing (two soft gradients, no blur).
    final breath = 0.5 + 0.5 * math.sin(t * math.pi * 2 / 41);
    // Galaxy regrade: a deeper sky + a faint rose core behind the plate's
    // nebula makes the meteor shower read instead of blending into the art.
    final skyRect = Rect.fromLTWH(0, 0, size.width, size.height * 0.56);
    canvas.drawRect(
      skyRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            ScenePalette.galaxyDeep.withValues(alpha: 0.18),
            ScenePalette.galaxyDeep.withValues(alpha: 0.09),
            ScenePalette.galaxyDeep.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(skyRect),
    );
    final coreRect = Rect.fromCircle(
      center: Offset(size.width * 0.44, size.height * 0.14),
      radius: size.width * 0.42,
    );
    canvas.drawCircle(
      coreRect.center,
      coreRect.width / 2,
      Paint()
        ..shader = RadialGradient(
          colors: [
            ScenePalette.galaxyRose.withValues(alpha: 0.08 + breath * 0.02),
            ScenePalette.galaxyLilac.withValues(alpha: 0.03),
            ScenePalette.galaxyLilac.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(coreRect),
    );
    _paintNebula(
      canvas,
      size,
      Offset(size.width * 0.30, size.height * 0.13),
      size.width * 0.55,
      0.055 + breath * 0.025,
    );
    _paintNebula(
      canvas,
      size,
      Offset(size.width * 0.74, size.height * 0.20),
      size.width * 0.42,
      0.045 + (1 - breath) * 0.020,
    );

    // Foreground stars stay in the narrow sky strip above the first card, so
    // the twinkle is actually visible on the Us page.
    for (final star in _foregroundStars) {
      final twinkle =
          0.5 + 0.5 * math.sin(t * math.pi * 2 / star.period + star.phase);
      final alpha = (star.baseOpacity * (0.55 + 0.45 * twinkle)).clamp(
        0.12,
        0.85,
      );
      final center = Offset(star.x * size.width, star.y * size.height);
      canvas.drawCircle(
        center,
        star.radius * (1.0 + 0.30 * twinkle),
        Paint()..color = ScenePalette.starWarm.withValues(alpha: alpha),
      );
      if (star.bright && twinkle > 0.62) {
        final length = star.radius * 4.0;
        final sparkle = Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 0.9
          ..color = ScenePalette.starWarm.withValues(
            alpha: (alpha * 0.55).clamp(0.0, 0.5),
          );
        canvas.drawLine(
          center - Offset(length, 0),
          center + Offset(length, 0),
          sparkle,
        );
        canvas.drawLine(
          center - Offset(0, length),
          center + Offset(0, length),
          sparkle,
        );
      }
    }

    for (final star in _stars) {
      final twinkle =
          0.5 + 0.5 * math.sin(t * math.pi * 2 / star.period + star.phase);
      final alpha = (star.baseOpacity * (0.6 + 0.4 * twinkle)).clamp(
        0.03,
        0.72,
      );
      final center = Offset(star.x * size.width, star.y * size.height);
      canvas.drawCircle(
        center,
        star.radius * (1.0 + 0.20 * twinkle),
        Paint()..color = ScenePalette.starWarm.withValues(alpha: alpha),
      );
      if (star.bright && twinkle > 0.78) {
        final length = star.radius * 3.4;
        final sparkle = Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 0.8
          ..color = ScenePalette.starWarm.withValues(
            alpha: (alpha * 0.5).clamp(0.0, 0.4),
          );
        canvas.drawLine(
          center - Offset(length, 0),
          center + Offset(length, 0),
          sparkle,
        );
        canvas.drawLine(
          center - Offset(0, length),
          center + Offset(0, length),
          sparkle,
        );
      }
    }

    // Layered meteor shower: delegates to the dedicated component.
    _shower.paint(canvas, size);
  }

  void _paintNebula(
    Canvas canvas,
    Size size,
    Offset center,
    double radius,
    double alpha,
  ) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            ScenePalette.galaxyRose.withValues(alpha: alpha),
            ScenePalette.galaxyLilac.withValues(alpha: alpha * 0.35),
            ScenePalette.galaxyLilac.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );
  }
}

class _Star {
  const _Star({
    required this.x,
    required this.y,
    required this.radius,
    required this.baseOpacity,
    required this.period,
    required this.phase,
    required this.bright,
  });

  final double x;
  final double y;
  final double radius;
  final double baseOpacity;
  final double period;
  final double phase;
  final bool bright;
}

/// A quiet, low-density twinkle for the moon-lake page.
///
/// It deliberately has no meteors and no nebula wash: the calendar needs a few
/// stardust points in the sky, not a second galaxy. Star periods are long
/// (9–18 s), so the grid never competes with the dates.
class StardustPainter extends SceneAnimatedPainter {
  StardustPainter({
    required super.animation,
    this.count = 18,
    this.skyHeightFraction = 0.48,
  }) : _dust = List<_Dust>.generate(count, (index) {
         final random = math.Random(3100 + index * 23);
         return _Dust(
           x: 0.04 + random.nextDouble() * 0.92,
           y: 0.02 + random.nextDouble() * 0.42,
           radius: 0.45 + random.nextDouble() * 1.25,
           opacity: 0.16 + random.nextDouble() * 0.34,
           period: 9 + random.nextDouble() * 9,
           phase: random.nextDouble() * math.pi * 2,
           warm: index % 3 != 0,
         );
       });

  final int count;
  final double skyHeightFraction;
  final List<_Dust> _dust;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    for (final dust in _dust) {
      final twinkle =
          0.5 + 0.5 * math.sin(t * math.pi * 2 / dust.period + dust.phase);
      final alpha = (dust.opacity * (0.45 + 0.55 * twinkle)).clamp(0.02, 0.5);
      final center = Offset(
        dust.x * size.width,
        dust.y * size.height * (skyHeightFraction / 0.44),
      );
      canvas.drawCircle(
        center,
        dust.radius * (0.9 + 0.25 * twinkle),
        Paint()
          ..color =
              (dust.warm ? ScenePalette.starWarm : ScenePalette.galaxyLilac)
                  .withValues(alpha: alpha),
      );
    }
  }
}

class _Dust {
  const _Dust({
    required this.x,
    required this.y,
    required this.radius,
    required this.opacity,
    required this.period,
    required this.phase,
    required this.warm,
  });

  final double x;
  final double y;
  final double radius;
  final double opacity;
  final double period;
  final double phase;
  final bool warm;
}
