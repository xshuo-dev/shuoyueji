/// Plans-page maple drift.
///
/// The authored plate (`assets/scenes/notes_autumn_maple.webp`) keeps its
/// photographic maple branch in the top-right corner; this layer adds the
/// leaves that detach from it and fall through the page. It replaces the old
/// 20-dot star-polygon drift with a depth-sorted field of palmate, serrated
/// maple leaves:
///
/// * far leaves — small, soft, slow; middle leaves — the main drift;
///   near leaves — a few large translucent ones for depth.
/// * every leaf falls, sways on two incommensurate sine waves, spins and
///   turns edge-on (3D flip), so no two leaves share a rhythm.
/// * parameters are generated once from a fixed seed; painting allocates
///   nothing per frame and rebuilds no particle system per widget build.
/// * leaves fade in below the masthead and fade out above the bottom bar, so
///   titles, comments, the input row and the tab bar stay readable.
///
/// Reduced motion, the global motion preference, inactive tabs and app
/// backgrounding are handled by [RomanticSceneBackground]; the frame rate is
/// capped at 30fps by its elapsed-time animation.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'scene_animated_painters.dart';

/// A seven-lobe palmate maple silhouette (Japanese-maple cut: deep sinuses,
/// pointed lobes, serrated margins), authored in unit space.
///
/// x spans [-0.5, 0.5], y spans [-0.62, 0.58] (blade + petiole). Point kinds:
/// 0 = smooth flank (quadratic through the point), 1 = lobe tip (crisp),
/// 2 = serration notch (crisp). The right half is mirrored for the left.
abstract final class MapleLeafShape {
  static const List<(double, double, int)> _rightHalf = [
    (0.000, -0.620, 1), // central lobe tip
    (0.040, -0.520, 0),
    (0.028, -0.492, 2),
    (0.070, -0.420, 0),
    (0.052, -0.392, 2),
    (0.098, -0.310, 0),
    (0.078, -0.282, 2),
    (0.118, -0.215, 0),
    (0.052, -0.150, 0), // sinus central / upper-lateral
    (0.150, -0.235, 0),
    (0.138, -0.205, 2),
    (0.235, -0.265, 0),
    (0.222, -0.232, 2),
    (0.330, -0.285, 1), // upper-lateral tip
    (0.240, -0.170, 0),
    (0.250, -0.135, 2),
    (0.150, -0.060, 0),
    (0.060, -0.020, 0), // sinus upper / middle-lateral
    (0.200, -0.020, 0),
    (0.192, 0.012, 2),
    (0.330, 0.000, 0),
    (0.318, 0.032, 2),
    (0.470, 0.045, 1), // middle-lateral tip (widest spread)
    (0.330, 0.105, 0),
    (0.338, 0.135, 2),
    (0.200, 0.150, 0),
    (0.075, 0.150, 0), // sinus middle / basal
    (0.180, 0.215, 0),
    (0.168, 0.243, 2),
    (0.255, 0.300, 1), // basal lobe tip
    (0.150, 0.330, 0),
    (0.055, 0.360, 0),
    (0.018, 0.400, 0), // blade base / petiole junction
  ];

  /// Number of pointed lobes (central + three mirrored pairs).
  static const int lobeTips = 7;

  static int get outlinePointCount => _rightHalf.length * 2 - 1;

  static List<(double, double, int)> _fullOutline() {
    final left = _rightHalf.reversed.map((p) => (-p.$1, p.$2, p.$3)).toList()
      ..removeLast(); // mirrored central tip == path start
    return [..._rightHalf, ...left];
  }

  /// Closed blade outline: curved flanks, crisp tips and serrations.
  static ui.Path outline() {
    final pts = _fullOutline();
    final path = ui.Path()..moveTo(pts.first.$1, pts.first.$2);
    for (var i = 1; i < pts.length; i++) {
      final p = pts[i];
      final next = pts[(i + 1) % pts.length];
      if (p.$3 == 0) {
        path.quadraticBezierTo(
          p.$1,
          p.$2,
          (p.$1 + next.$1) / 2,
          (p.$2 + next.$2) / 2,
        );
      } else {
        path.lineTo(p.$1, p.$2);
      }
    }
    return path..close();
  }

  /// Midrib + one primary vein per lobe + two secondaries per primary.
  static ui.Path veins() {
    const base = Offset(0, 0.38);
    final path = ui.Path()
      ..moveTo(base.dx, base.dy)
      ..quadraticBezierTo(0.012, -0.1, 0, -0.58);
    const tips = [
      Offset(0.330, -0.285),
      Offset(0.470, 0.045),
      Offset(0.255, 0.300),
    ];
    for (final tip in tips) {
      for (final sign in [1.0, -1.0]) {
        final t = Offset(tip.dx * sign, tip.dy);
        final bow = Offset(
          (base.dx + t.dx) / 2 + 0.02 * sign,
          (base.dy + t.dy) / 2 - 0.03,
        );
        path
          ..moveTo(base.dx, base.dy)
          ..quadraticBezierTo(bow.dx, bow.dy, t.dx * 0.92, t.dy * 0.92);
        for (final f in [0.45, 0.7]) {
          final from = Offset.lerp(base, t, f)!;
          final to = Offset(from.dx + 0.075 * sign, from.dy - 0.055 + 0.05 * f);
          path
            ..moveTo(from.dx, from.dy)
            ..quadraticBezierTo(
              (from.dx + to.dx) / 2,
              (from.dy + to.dy) / 2 - 0.015,
              to.dx,
              to.dy,
            );
        }
      }
    }
    return path;
  }

  /// Thin stem below the blade base.
  static ui.Path petiole() => ui.Path()
    ..moveTo(0.018, 0.395)
    ..quadraticBezierTo(0.030, 0.49, 0.048, 0.575);
}

/// Cached high-resolution maple sprites, tinted to the plate's crimson /
/// vermilion / amber / rust palette. Built once, never per frame.
abstract final class MapleLeafSprites {
  static const int spriteWidth = 200;
  static const int spriteHeight = 232;

  /// Crimson, vermilion, orange-red, amber, rust — the plate's leaf colours.
  static const List<Color> tints = [
    Color(0xFFB02E31),
    Color(0xFFC24A2E),
    Color(0xFFD06A2C),
    Color(0xFFC0803A),
    Color(0xFF9A5A34),
  ];

  static final Map<int, ui.Image> _cache = {};

  static ui.Image leaf(int tint, {int variant = 0}) {
    final key = tint * 2 + variant;
    return _cache.putIfAbsent(key, () => _build(tint, variant));
  }

  static ui.Image _build(int tint, int variant) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final base = tints[tint % tints.length];
    final light = Color.lerp(base, Colors.white, 0.22)!;
    final deep = Color.lerp(base, const Color(0xFF3A1410), 0.34)!;
    const scale = 168.0;
    canvas
      ..translate(spriteWidth / 2, spriteHeight / 2 - 4)
      ..scale(scale, scale);
    if (variant == 1) {
      // Mirrored, slightly narrower cut: a second silhouette, not a recolour.
      canvas
        ..scale(-0.94, 1.0)
        ..skew(0.06, 0.0);
    }
    final blade = MapleLeafShape.outline();
    canvas.drawPath(
      blade,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-0.30, -0.60),
          const Offset(0.35, 0.45),
          [light, base, deep],
          const [0.0, 0.55, 1.0],
        ),
    );
    canvas.drawPath(
      blade,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.012
        ..color = deep.withValues(alpha: 0.55),
    );
    canvas.drawPath(
      blade,
      Paint()
        ..shader = ui.Gradient.radial(const Offset(-0.12, -0.26), 0.55, [
          Colors.white.withValues(alpha: 0.14),
          Colors.white.withValues(alpha: 0),
        ]),
    );
    canvas.drawPath(
      MapleLeafShape.veins(),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.010
        ..strokeCap = StrokeCap.round
        ..color = deep.withValues(alpha: 0.42),
    );
    canvas.drawPath(
      MapleLeafShape.petiole(),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.016
        ..strokeCap = StrokeCap.round
        ..color = deep.withValues(alpha: 0.8),
    );
    final picture = recorder.endRecording();
    final image = picture.toImageSync(spriteWidth, spriteHeight);
    picture.dispose();
    return image;
  }
}

enum MapleLeafLayer { far, middle, near }

/// Immutable per-leaf parameters. Generated once from a fixed seed.
class MapleLeafSpec {
  const MapleLeafSpec({
    required this.layer,
    required this.tint,
    required this.variant,
    required this.x0,
    required this.phase,
    required this.fallPxPerSec,
    required this.swayAmpPx,
    required this.swayFreq1,
    required this.swayFreq2,
    required this.swayPhase1,
    required this.swayPhase2,
    required this.spinRadPerSec,
    required this.rotOscAmp,
    required this.rotOscFreq,
    required this.rotPhase,
    required this.flipFreq,
    required this.flipPhase,
    required this.sidePx,
    required this.alpha,
  });

  final MapleLeafLayer layer;
  final int tint;
  final int variant;
  final double x0;
  final double phase;
  final double fallPxPerSec;
  final double swayAmpPx;
  final double swayFreq1;
  final double swayFreq2;
  final double swayPhase1;
  final double swayPhase2;
  final double spinRadPerSec;
  final double rotOscAmp;
  final double rotOscFreq;
  final double rotPhase;
  final double flipFreq;
  final double flipPhase;
  final double sidePx;
  final double alpha;
}

/// One leaf's resolved state at a point in time. Pure function of
/// (index, seconds, size) — no stored simulation state, so respawn is
/// deterministic and nothing is rebuilt while the page scrolls or rebuilds.
class MapleLeafState {
  const MapleLeafState({
    required this.layer,
    required this.tint,
    required this.variant,
    required this.center,
    required this.angle,
    required this.scaleX,
    required this.scaleY,
    required this.side,
    required this.alpha,
  });

  final MapleLeafLayer layer;
  final int tint;
  final int variant;
  final Offset center;
  final double angle;
  final double scaleX;
  final double scaleY;

  /// Leaf height in logical pixels.
  final double side;
  final double alpha;
}

abstract final class MapleLeafField {
  static const int maxLeaves = 24;
  static const int referenceLeaves = 17;
  static const double referenceArea = 390 * 844;

  /// Layer order is interleaved so any prefix of the list keeps a balanced
  /// far / middle / near mix when small screens show fewer leaves.
  static const List<MapleLeafLayer> _layerOrder = [
    MapleLeafLayer.far,
    MapleLeafLayer.middle,
    MapleLeafLayer.far,
    MapleLeafLayer.near,
    MapleLeafLayer.middle,
    MapleLeafLayer.far,
    MapleLeafLayer.middle,
    MapleLeafLayer.far,
    MapleLeafLayer.near,
    MapleLeafLayer.middle,
    MapleLeafLayer.far,
    MapleLeafLayer.middle,
    MapleLeafLayer.far,
    MapleLeafLayer.near,
    MapleLeafLayer.middle,
    MapleLeafLayer.far,
    MapleLeafLayer.middle,
    MapleLeafLayer.far,
    MapleLeafLayer.near,
    MapleLeafLayer.middle,
    MapleLeafLayer.far,
    MapleLeafLayer.middle,
    MapleLeafLayer.far,
    MapleLeafLayer.near,
  ];

  static final List<MapleLeafSpec> specs = _buildSpecs();

  /// Fall speeds per depth layer, two lanes each. Leaves in one lane share a
  /// lap period, so their stratified entry phases keep that spacing for the
  /// whole session; with a continuous speed spread the phases would drift
  /// into clumps and the field would thin to a few leaves at some moments
  /// and bunch up at others.
  static const _laneFallPxPerSec = <MapleLeafLayer, List<double>>{
    MapleLeafLayer.far: [18, 24],
    MapleLeafLayer.middle: [31, 39],
    MapleLeafLayer.near: [48, 60],
  };

  static List<MapleLeafSpec> _buildSpecs() {
    // Pass 1: lane membership and the leaf's slot inside its lane.
    final laneOf = List<int>.filled(maxLeaves, 0);
    final slotInLane = List<int>.filled(maxLeaves, 0);
    final laneSize = List<int>.filled(MapleLeafLayer.values.length * 2, 0);
    final perLayer = List<int>.filled(MapleLeafLayer.values.length, 0);
    for (var i = 0; i < maxLeaves; i++) {
      final layerIndex = _layerOrder[i].index;
      final lane = layerIndex * 2 + perLayer[layerIndex] % 2;
      perLayer[layerIndex]++;
      slotInLane[i] = laneSize[lane];
      laneOf[i] = lane;
      laneSize[lane]++;
    }
    // Pass 2: per-leaf parameters from a fixed seed.
    return List.generate(maxLeaves, (i) {
      final random = math.Random(20261030 + i * 7919);
      final layer = _layerOrder[i];
      final lane = laneOf[i];
      final (sway, side, alpha) = switch (layer) {
        MapleLeafLayer.far => (
          5 + 5 * random.nextDouble(),
          24 + 10 * random.nextDouble(),
          0.30 + 0.10 * random.nextDouble(),
        ),
        MapleLeafLayer.middle => (
          10 + 9 * random.nextDouble(),
          40 + 18 * random.nextDouble(),
          0.50 + 0.16 * random.nextDouble(),
        ),
        MapleLeafLayer.near => (
          16 + 12 * random.nextDouble(),
          68 + 32 * random.nextDouble(),
          0.44 + 0.14 * random.nextDouble(),
        ),
      };
      return MapleLeafSpec(
        layer: layer,
        tint: random.nextInt(MapleLeafSprites.tints.length),
        variant: random.nextBool() ? 1 : 0,
        x0: 0.02 + 0.96 * random.nextDouble(),
        phase: phaseFor(random, slotInLane[i], laneSize[lane]),
        fallPxPerSec: _laneFallPxPerSec[layer]![lane % 2],
        swayAmpPx: sway,
        swayFreq1: 0.09 + 0.05 * random.nextDouble(),
        swayFreq2: 0.21 + 0.09 * random.nextDouble(),
        swayPhase1: random.nextDouble() * math.pi * 2,
        swayPhase2: random.nextDouble() * math.pi * 2,
        spinRadPerSec: (random.nextDouble() - 0.5) * 0.5,
        rotOscAmp: 0.25 + 0.25 * random.nextDouble(),
        rotOscFreq: 0.06 + 0.05 * random.nextDouble(),
        rotPhase: random.nextDouble() * math.pi * 2,
        flipFreq: 0.045 + 0.05 * random.nextDouble(),
        flipPhase: random.nextDouble(),
        sidePx: side,
        alpha: alpha,
      );
    });
  }

  /// 12–20 leaves on phones, fewer on small screens, more on tablets.
  static int visibleCount(Size size) {
    final area = size.width * size.height;
    return (referenceLeaves * math.sqrt(area / referenceArea)).round().clamp(
      10,
      maxLeaves,
    );
  }

  /// Stratified entry phase: each leaf owns one slice of the lap with a
  /// little jitter, so entries and respawns stay staggered and the number of
  /// leaves on screen never thins out (no clumps of offscreen leaves).
  static double phaseFor(math.Random random, int slot, int strata) =>
      ((slot + 0.5 + 0.6 * (random.nextDouble() - 0.5)) / strata) % 1;

  /// Entry column shifts a little each lap, chosen while the leaf is fully
  /// offscreen so the change is never visible.
  static double _cycleJitter(int index, int cycle) {
    var h = (cycle * 374761393 + index * 668265263) & 0x7fffffff;
    h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff;
    return (h % 1000) / 1000 - 0.5;
  }

  static MapleLeafState stateAt(int index, double seconds, Size size) {
    final spec = specs[index];
    final sizeFactor = (math.min(size.width, size.height) / 390).clamp(
      0.8,
      1.35,
    );
    final side = spec.sidePx * sizeFactor;
    // Leaves are invisible at both ends of the fade bands, so the lap only
    // needs a small buffer past them: the respawn stays hidden and leaves
    // spend almost the whole lap on screen, which keeps the field dense.
    const margin = 16.0;
    final travel = 0.92 * size.height + 2 * margin;
    // Each leaf starts at its own phase of the fall so the field is already
    // mid-drift on the first frame and never enters as one batch.
    final laps = seconds * spec.fallPxPerSec / travel + spec.phase;
    final cycle = laps.floor();
    final progress = laps - cycle;
    final y = -margin + progress * travel;
    final sway =
        spec.swayAmpPx *
        (0.62 *
                math.sin(
                  2 * math.pi * (spec.swayFreq1 * seconds) + spec.swayPhase1,
                ) +
            0.38 *
                math.sin(
                  2 * math.pi * (spec.swayFreq2 * seconds) + spec.swayPhase2,
                ));
    final x = (spec.x0 + 0.16 * _cycleJitter(index, cycle)) * size.width + sway;
    final angle =
        spec.spinRadPerSec * seconds +
        spec.rotOscAmp *
            math.sin(2 * math.pi * (spec.rotOscFreq * seconds) + spec.rotPhase);
    final flip =
        0.30 +
        0.70 *
            (math.cos(
              2 * math.pi * (spec.flipFreq * seconds + spec.flipPhase),
            )).abs();
    final breathe =
        0.92 +
        0.08 *
            math.sin(
              2 * math.pi * (spec.flipFreq * 0.7 * seconds + spec.flipPhase),
            );
    // Fade in from the top edge to just below the masthead, fade out above
    // the input row and bottom bar, so nothing pops in or lands on chrome.
    final fadeIn = (y / (0.14 * size.height)).clamp(0.0, 1.0);
    final fadeOut = (1 - (y - 0.80 * size.height) / (0.12 * size.height)).clamp(
      0.0,
      1.0,
    );
    final shimmer =
        0.92 +
        0.08 * math.sin(2 * math.pi * (0.05 * seconds) + spec.swayPhase1);
    return MapleLeafState(
      layer: spec.layer,
      tint: spec.tint,
      variant: spec.variant,
      center: Offset(x, y),
      angle: angle,
      scaleX: flip,
      scaleY: breathe,
      side: side,
      alpha: spec.alpha * fadeIn * fadeOut * shimmer,
    );
  }
}

/// Depth-sorted maple drift for the plans page's raster plate.
class MapleLeafDriftPainter extends SceneAnimatedPainter {
  MapleLeafDriftPainter({required super.animation});

  final Paint _paint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final seconds = animation.value;
    final count = MapleLeafField.visibleCount(size);
    final source = Rect.fromLTWH(
      0,
      0,
      MapleLeafSprites.spriteWidth.toDouble(),
      MapleLeafSprites.spriteHeight.toDouble(),
    );
    for (final layer in MapleLeafLayer.values) {
      for (var i = 0; i < count; i++) {
        if (MapleLeafField.specs[i].layer != layer) continue;
        final state = MapleLeafField.stateAt(i, seconds, size);
        if (state.alpha <= 0.015) continue;
        final sprite = MapleLeafSprites.leaf(
          state.tint,
          variant: state.variant,
        );
        final height = state.side * state.scaleY;
        final width =
            state.side *
            state.scaleX *
            (MapleLeafSprites.spriteWidth / MapleLeafSprites.spriteHeight);
        canvas
          ..save()
          ..translate(state.center.dx, state.center.dy)
          ..rotate(state.angle);
        _paint
          ..filterQuality = layer == MapleLeafLayer.far
              ? FilterQuality.low
              : FilterQuality.medium
          ..color = Colors.white.withValues(alpha: state.alpha);
        canvas.drawImageRect(
          sprite,
          source,
          Rect.fromCenter(center: Offset.zero, width: width, height: height),
          _paint,
        );
        canvas.restore();
      }
    }
  }
}
