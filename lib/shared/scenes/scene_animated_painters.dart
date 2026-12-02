import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'scene_accents.dart';
import 'scene_kind.dart';
import 'scene_static_painters.dart';

abstract class SceneAnimatedPainter extends CustomPainter {
  SceneAnimatedPainter({required this.animation}) : super(repaint: animation);

  final Animation<double> animation;

  @override
  bool shouldRepaint(SceneAnimatedPainter oldDelegate) =>
      oldDelegate.animation != animation;
}

/// Pre-renders each petal/leaf shape once and reuses the bitmap every frame.
///
/// Tessellating paths and rebuilding gradient shaders for every particle on
/// every frame dominated the software-rendered emulator frame budget; a small
/// sprite blit is far cheaper.
abstract final class SceneSpriteCache {
  static final Map<String, ui.Image> _cache = {};
  static const int _resolution = 128;

  static ui.Image petal(int shape, int tint) {
    final key = 'petal_${shape}_$tint';
    return _cache.putIfAbsent(key, () {
      final path = shape == 1
          ? SceneShapes.slimPetal()
          : SceneShapes.rosePetal();
      final palette = switch (tint) {
        0 => const [
          SceneAccents.rose57,
          ScenePalette.roseSoft,
          SceneAccents.rose40,
        ],
        1 => const [SceneAccents.rose59, SceneAccents.rose49, SceneAccents.rose23],
        2 => const [SceneAccents.rose60, SceneAccents.rose47, SceneAccents.rose24],
        _ => const [
          SceneAccents.clay48,
          ScenePalette.roseChampagne,
          SceneAccents.clay09,
        ],
      };
      return _renderSprite(path, palette, vein: true);
    });
  }

  static ui.Image maple(int tint, {int shape = 0}) {
    final key = 'maple_${shape}_$tint';
    return _cache.putIfAbsent(key, () {
      final palette = switch (tint) {
        0 => const [ScenePalette.mapleGold, ScenePalette.mapleClay],
        1 => const [ScenePalette.mapleClay, ScenePalette.mapleRose],
        2 => const [SceneAccents.amber04, SceneAccents.clay03],
        _ => const [SceneAccents.clay26, SceneAccents.rose29],
      };
      final path = switch (shape) {
        1 => SceneShapes.mapleLeafSlim(),
        2 => SceneShapes.mapleLeafRound(),
        _ => SceneShapes.mapleLeaf(),
      };
      return _renderSprite(
        path,
        [palette[0], palette[1], palette[1]],
        vein: false,
        stemVein: true,
      );
    });
  }

  static ui.Image _renderSprite(
    Path path,
    List<Color> colors, {
    required bool vein,
    bool stemVein = false,
  }) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final size = _resolution.toDouble();
    canvas.scale(size, size);
    const rect = Rect.fromLTWH(0, 0, 1, 1);
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors[0],
            colors[1],
            colors.length > 2 ? colors[2] : colors[1],
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(rect),
    );
    canvas.save();
    canvas.clipPath(path);
    canvas.drawCircle(
      const Offset(0.36, 0.30),
      0.55,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                Colors.white.withValues(alpha: 0.16),
                Colors.white.withValues(alpha: 0.0),
              ],
            ).createShader(
              Rect.fromCircle(center: const Offset(0.36, 0.30), radius: 0.55),
            ),
    );
    canvas.restore();
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.018
        ..color = colors[colors.length - 1].withValues(alpha: 0.55),
    );
    if (vein) {
      canvas.drawPath(
        Path()
          ..moveTo(0.5, 0.90)
          ..quadraticBezierTo(0.58, 0.52, 0.50, 0.14),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.014
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.42),
      );
      canvas.drawPath(
        Path()
          ..moveTo(0.50, 0.64)
          ..quadraticBezierTo(0.36, 0.52, 0.26, 0.36)
          ..moveTo(0.50, 0.64)
          ..quadraticBezierTo(0.64, 0.52, 0.74, 0.36),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.010
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.22),
      );
      canvas.drawOval(
        const Rect.fromLTWH(0.24, 0.16, 0.30, 0.20),
        Paint()..color = Colors.white.withValues(alpha: 0.18),
      );
    }
    if (stemVein) {
      canvas.drawPath(
        Path()
          ..moveTo(0.5, 1.0)
          ..lineTo(0.5, 0.10),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.022
          ..color = SceneAccents.rose10.withValues(alpha: 0.50),
      );
    }
    return recorder.endRecording().toImageSync(_resolution, _resolution);
  }
}

// ─── 首页 · 玫瑰花瓣 ───────────────────────────────────────────────────
class RoseGardenAnimatedPainter extends SceneAnimatedPainter {
  RoseGardenAnimatedPainter({required super.animation})
    : _petals = List<PetalParticle>.generate(12, (index) {
        final random = math.Random(100 + index * 17);
        return PetalParticle(
          startOffset: random.nextDouble(),
          baseX: 0.08 + random.nextDouble() * 0.84,
          speed: 0.045 + random.nextDouble() * 0.035,
          size: 18 + random.nextDouble() * 22,
          swayAmplitude: 8 + random.nextDouble() * 18,
          swayFrequency: 0.4 + random.nextDouble() * 0.8,
          phase: random.nextDouble() * math.pi * 2,
          spin: (random.nextDouble() - 0.5) * 1.4,
          flipFrequency: 0.5 + random.nextDouble() * 0.9,
          shape: index % 3,
          opacity: 0.68 + random.nextDouble() * 0.27,
          tint: index % 4,
          wind: (random.nextDouble() - 0.4) * 0.03,
        );
      });

  final List<PetalParticle> _petals;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    for (final petal in _petals) {
      final progress = (petal.startOffset + t * petal.speed) % 1.12;
      final y = -size.height * 0.10 + progress * size.height * 1.05;
      final x =
          petal.baseX * size.width +
          math.sin(t * petal.swayFrequency + petal.phase) *
              petal.swayAmplitude +
          t * petal.wind * size.width;
      final rotation = petal.phase + t * petal.spin;
      final flip = math.cos(t * petal.flipFrequency + petal.phase).abs();
      final scaleX = 0.35 + 0.65 * flip;
      final fadeIn = (progress / 0.10).clamp(0.0, 1.0);
      final fadeOut = ((1.12 - progress) / 0.12).clamp(0.0, 1.0);
      final opacity = petal.opacity * fadeIn * fadeOut;
      if (opacity <= 0.01) continue;

      final sprite = SceneSpriteCache.petal(petal.shape, petal.tint);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(rotation);
      canvas.scale(petal.size * scaleX, petal.size);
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

class PetalParticle {
  const PetalParticle({
    required this.startOffset,
    required this.baseX,
    required this.speed,
    required this.size,
    required this.swayAmplitude,
    required this.swayFrequency,
    required this.phase,
    required this.spin,
    required this.flipFrequency,
    required this.shape,
    required this.opacity,
    required this.tint,
    required this.wind,
  });

  final double startOffset;
  final double baseX;
  final double speed;
  final double size;
  final double swayAmplitude;
  final double swayFrequency;
  final double phase;
  final double spin;
  final double flipFrequency;
  final int shape;
  final double opacity;
  final int tint;
  final double wind;
}

// ─── 日历 · 月光与湖水 ─────────────────────────────────────────────────
class MoonLakeAnimatedPainter extends SceneAnimatedPainter {
  MoonLakeAnimatedPainter({required super.animation});

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    final lakeTop = size.height * 0.66;
    final moonCenter = Offset(size.width * 0.60, size.height * 0.048);
    final moonRadius = (size.width * 0.070).clamp(24.0, 32.0);

    for (var i = 0; i < 16; i++) {
      final row = i / 16;
      final y = lakeTop + size.height * 0.018 + row * size.height * 0.30;
      final wobble = math.sin(t * 0.9 + i * 0.7) * size.width * 0.012;
      final width =
          moonRadius * (2.3 - row * 1.1) * (0.55 + 0.45 * math.sin(i * 1.9));
      final alpha =
          (0.16 + 0.12 * math.sin(t * 1.3 + i * 1.1)) * (1.0 - row * 0.55);
      final x = moonCenter.dx - width / 2 + wobble;
      canvas.drawLine(
        Offset(x, y),
        Offset(x + width, y),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.2 + (i % 3) * 0.7
          ..color = ScenePalette.lakeShine.withValues(
            alpha: alpha.clamp(0.0, 0.4),
          ),
      );
    }

    for (var i = 0; i < 10; i++) {
      final row = i / 10;
      final y = lakeTop + size.height * 0.03 + row * size.height * 0.26;
      final drift =
          math.sin(t * (0.35 + i * 0.03) + i * 1.3) * size.width * 0.02;
      final startX =
          -size.width * 0.1 + drift + (i.isEven ? 0 : size.width * 0.35);
      final span = size.width * (0.30 + (i % 3) * 0.18);
      canvas.drawLine(
        Offset(startX, y),
        Offset(startX + span, y + math.sin(i * 2.1) * 1.5),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 0.9
          ..color = ScenePalette.lakeShine.withValues(
            alpha: 0.09 * (1.0 - row * 0.5),
          ),
      );
    }
  }
}

// ─── 计划笔记 · 枫叶飘落 ───────────────────────────────────────────────
class AutumnMapleAnimatedPainter extends SceneAnimatedPainter {
  AutumnMapleAnimatedPainter({required super.animation})
    : _leaves = List<MapleParticle>.generate(6, (index) {
        final random = math.Random(300 + index * 31);
        return MapleParticle(
          startOffset: random.nextDouble(),
          baseX: 0.08 + random.nextDouble() * 0.50,
          speed: 0.055 + random.nextDouble() * 0.035,
          size: 16 + random.nextDouble() * 16,
          swayAmplitude: 12 + random.nextDouble() * 22,
          swayFrequency: 0.5 + random.nextDouble() * 0.7,
          phase: random.nextDouble() * math.pi * 2,
          spin: (random.nextDouble() - 0.5) * 2.2,
          flipFrequency: 0.6 + random.nextDouble() * 0.8,
          tint: index % 3,
          opacity: 0.55 + random.nextDouble() * 0.35,
        );
      });

  final List<MapleParticle> _leaves;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    for (final particle in _leaves) {
      final progress = (particle.startOffset + t * particle.speed) % 1.15;
      final y = -size.height * 0.08 + progress * size.height * 1.08;
      final x =
          particle.baseX * size.width +
          math.sin(t * particle.swayFrequency + particle.phase) *
              particle.swayAmplitude;
      final rotation = particle.phase + t * particle.spin;
      final flip = math.cos(t * particle.flipFrequency + particle.phase).abs();
      final scaleX = 0.30 + 0.70 * flip;
      final fadeIn = (progress / 0.08).clamp(0.0, 1.0);
      final fadeOut = ((1.15 - progress) / 0.16).clamp(0.0, 1.0);
      final opacity = particle.opacity * fadeIn * fadeOut;
      if (opacity <= 0.01) continue;

      final sprite = SceneSpriteCache.maple(particle.tint);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(rotation);
      canvas.scale(particle.size * scaleX, particle.size);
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

class MapleParticle {
  const MapleParticle({
    required this.startOffset,
    required this.baseX,
    required this.speed,
    required this.size,
    required this.swayAmplitude,
    required this.swayFrequency,
    required this.phase,
    required this.spin,
    required this.flipFrequency,
    required this.tint,
    required this.opacity,
  });

  final double startOffset;
  final double baseX;
  final double speed;
  final double size;
  final double swayAmplitude;
  final double swayFrequency;
  final double phase;
  final double spin;
  final double flipFrequency;
  final int tint;
  final double opacity;
}

// ─── 我们 · 星辰与流星 ─────────────────────────────────────────────────
class MilkyWayAnimatedPainter extends SceneAnimatedPainter {
  MilkyWayAnimatedPainter({required super.animation})
    : _stars = List<StarParticle>.generate(26, (index) {
        final random = math.Random(500 + index * 13);
        return StarParticle(
          x: random.nextDouble(),
          y: random.nextDouble() * 0.40,
          radius: 0.6 + random.nextDouble() * 1.4,
          baseOpacity: 0.25 + random.nextDouble() * 0.55,
          frequency: 0.25 + random.nextDouble() * 0.7,
          phase: random.nextDouble() * math.pi * 2,
        );
      });

  final List<StarParticle> _stars;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    for (final star in _stars) {
      final twinkle =
          0.55 + 0.45 * math.sin(t * star.frequency * 2 * math.pi + star.phase);
      final alpha = (star.baseOpacity * twinkle).clamp(0.08, 0.85);
      canvas.drawCircle(
        Offset(star.x * size.width, star.y * size.height),
        star.radius * (1.0 + twinkle * 0.25),
        Paint()..color = ScenePalette.starWarm.withValues(alpha: alpha),
      );
      if (star.radius > 1.6 && twinkle > 0.82) {
        final center = Offset(star.x * size.width, star.y * size.height);
        final length = star.radius * 3.2;
        final sparkle = Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 0.8
          ..color = ScenePalette.starWarm.withValues(
            alpha: (alpha * 0.45).clamp(0.0, 0.5),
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

    _drawMeteor(canvas, size, t, start: 5.5, seed: 1);
    _drawMeteor(canvas, size, t, start: 19.0, seed: 2);
  }

  void _drawMeteor(
    Canvas canvas,
    Size size,
    double t, {
    required double start,
    required int seed,
  }) {
    const life = 1.15;
    final randomness = math.Random(900 + seed * 37);
    final cycleOffset = (t - start) % 30.0;
    if (cycleOffset < 0 || cycleOffset > life) return;
    final progress = cycleOffset / life;
    final head = Offset(
      size.width * (0.86 - randomness.nextDouble() * 0.12) -
          progress * size.width * 0.42,
      size.height * (0.06 + randomness.nextDouble() * 0.06) +
          progress * size.height * 0.16,
    );
    final tail = head + Offset(size.width * 0.16, -size.height * 0.075);
    final fade = math.sin(progress * math.pi);
    canvas.drawLine(
      head,
      tail,
      Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.0
        ..shader = LinearGradient(
          colors: [
            ScenePalette.starWarm.withValues(alpha: 0.85 * fade),
            ScenePalette.starWarm.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromPoints(head, tail)),
    );
    canvas.drawCircle(
      head,
      2.1,
      Paint()..color = ScenePalette.starWarm.withValues(alpha: 0.9 * fade),
    );
    canvas.drawCircle(
      head,
      5.5,
      Paint()..color = ScenePalette.starWarm.withValues(alpha: 0.10 * fade),
    );
  }
}

class StarParticle {
  const StarParticle({
    required this.x,
    required this.y,
    required this.radius,
    required this.baseOpacity,
    required this.frequency,
    required this.phase,
  });

  final double x;
  final double y;
  final double radius;
  final double baseOpacity;
  final double frequency;
  final double phase;
}
