/// Us-page meteor shower.
///
/// The authored plate (`assets/scenes/us_milky_way.webp`) keeps its nebula
/// structure; this layer fills the sky band with a continuously populated,
/// layered meteor shower:
///
/// * far streams — thin, faint, slow; middle streams — the main shower;
///   near streams — fewer, brighter, faster, with long trails.
/// * every stream fades in near the top edge, slides diagonally down-left
///   inside the sky band, and fades out before it leaves, so respawn is never
///   a visible pop.
/// * streams are organised in speed lanes: streams sharing a lane keep their
///   stratified spacing for the whole session, so the visible count stays
///   inside the 8–16 band instead of clumping into bursts and droughts.
/// * one trio and two duos share lane, path and near-equal phase, so every
///   handful of cycles a small cluster of 2–3 meteors crosses together.
/// * parameters are generated once from a fixed seed; painting uses cached
///   gradient sprites (tail + head per colour) and allocates nothing per
///   frame beyond the two reused paints.
///
/// Reduced motion, the global motion preference, inactive tabs and app
/// backgrounding are handled by [RomanticSceneBackground]; the frame rate is
/// capped at 30fps by its elapsed-time animation.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'scene_accents.dart';
import 'scene_animated_painters.dart';
import 'scene_kind.dart';

/// Meteor colour families: moonlight silver, lavender, nebula blue and a
/// touch of rose — all pulled from the shared scene palettes so the shower
/// melts into the plate's nebula instead of glowing like neon.
abstract final class MeteorColors {
  static const int silver = 0;
  static const int lilac = 1;
  static const int blue = 2;
  static const int rose = 3;

  static const List<Color> values = [
    ScenePalette.starWarm, // silver white
    ScenePalette.galaxyLilac, // soft lavender
    SceneAccents.sky42, // nebula blue
    ScenePalette.galaxyRose, // a little rose
  ];
}

enum MeteorLayer { far, middle, near }

/// Immutable per-stream parameters. Generated once from a fixed seed.
class MeteorSpec {
  const MeteorSpec({
    required this.layer,
    required this.colorIndex,
    required this.startX,
    required this.startY,
    required this.dxTravel,
    required this.dyTravel,
    required this.speedPxPerSec,
    required this.restSeconds,
    required this.phase,
    required this.tailFrac,
    required this.widthPx,
    required this.peakAlpha,
    required this.clusterId,
  });

  final MeteorLayer layer;
  final int colorIndex;

  /// Head spawn point, as fractions of (width, height).
  final double startX;
  final double startY;

  /// Head travel across one lap, as fractions of (width, height). dx is
  /// always negative (left) and dy positive (down): the coordinated family.
  final double dxTravel;
  final double dyTravel;

  /// Horizontal speed at the reference size; scaled with the screen factor.
  final double speedPxPerSec;

  /// Hidden pause between laps, so the shower breathes instead of saturating.
  final double restSeconds;

  /// Stratified lap offset in 0..1.
  final double phase;
  final double tailFrac;
  final double widthPx;
  final double peakAlpha;
  final int clusterId;
}

/// One stream's resolved state at a point in time. Pure function of
/// (index, seconds, size) — no stored simulation state.
class MeteorState {
  const MeteorState({
    required this.layer,
    required this.colorIndex,
    required this.head,
    required this.angle,
    required this.tailLengthPx,
    required this.widthPx,
    required this.glowPx,
    required this.alpha,
  });

  final MeteorLayer layer;
  final int colorIndex;

  /// Bright head position in painter coordinates.
  final Offset head;

  /// Sprite rotation: the +x axis points from tail tip towards the head.
  final double angle;
  final double tailLengthPx;
  final double widthPx;
  final double glowPx;
  final double alpha;
}

abstract final class MeteorShower {
  static const int maxStreams = 18;
  static const int referenceStreams = 16;
  static const double referenceArea = 390 * 844;

  /// Interleaved so any prefix keeps a balanced far / middle / near mix when
  /// small screens show fewer streams.
  static const List<MeteorLayer> _layerOrder = [
    MeteorLayer.far, // 0
    MeteorLayer.middle, // 1  trio anchor
    MeteorLayer.near, // 2
    MeteorLayer.middle, // 3  duo anchor
    MeteorLayer.far, // 4
    MeteorLayer.middle, // 5  trio
    MeteorLayer.near, // 6
    MeteorLayer.middle, // 7
    MeteorLayer.far, // 8
    MeteorLayer.near, // 9  duo
    MeteorLayer.middle, // 10 trio
    MeteorLayer.far, // 11
    MeteorLayer.middle, // 12 duo
    MeteorLayer.near, // 13
    MeteorLayer.middle, // 14
    MeteorLayer.far, // 15
    MeteorLayer.near, // 16 duo
    MeteorLayer.middle, // 17
  ];

  /// One trio and two duos: streams that share lane, path and near-equal
  /// phase, so every few cycles a small group crosses together. Members sit
  /// in the same lane (identical speed), which keeps them visually close for
  /// the whole crossing.
  static const List<List<int>> clusters = [
    [1, 5, 10], // middle trio, lane 2, lavender
    [3, 12], // middle duo, lane 3, nebula blue
    [9, 16], // near duo, lane 4, rose
  ];

  static final List<MeteorSpec> specs = _buildSpecs();

  /// Two speed lanes per layer. Streams inside one lane share a lap period,
  /// so their stratified phases keep the spacing forever; a continuous speed
  /// spread would decorrelate and the count would swing between droughts and
  /// clumps.
  static const _laneSpeedPxPerSec = <MeteorLayer, List<double>>{
    MeteorLayer.far: [115, 145],
    MeteorLayer.middle: [185, 225],
    MeteorLayer.near: [280, 330],
  };

  static int clusterIdOf(int index) {
    for (var c = 0; c < clusters.length; c++) {
      if (clusters[c].contains(index)) return c;
    }
    return -1;
  }

  /// Evenly stratified with jitter: slot/strata spacing plus up to ±30% of
  /// one slot, so lanes never fire in lock-step.
  static double phaseFor(math.Random random, int slot, int strata) =>
      ((slot + 0.5 + 0.6 * (random.nextDouble() - 0.5)) / strata) % 1;

  /// 12–16 visible streams on phones, fewer on small screens, the full field
  /// on tablets.
  static int visibleCount(Size size) {
    final area = size.width * size.height;
    return (referenceStreams * math.sqrt(area / referenceArea)).round().clamp(
      10,
      maxStreams,
    );
  }

  /// Resolved stream state, or null when the stream is fully faded (inside
  /// its hidden rest, or inside the 2% invisible lips at both path ends).
  static MeteorState? stateAt(int index, double seconds, Size size) {
    final spec = specs[index];
    final sizeFactor = (math.min(size.width, size.height) / 390).clamp(
      0.8,
      1.35,
    );
    final dxPx = spec.dxTravel * size.width;
    final dyPx = spec.dyTravel * size.height;
    final pathPx = math.sqrt(dxPx * dxPx + dyPx * dyPx);
    final speedPx = spec.speedPxPerSec * sizeFactor;
    final travelSeconds = pathPx / speedPx;
    final period = travelSeconds + spec.restSeconds;
    final laps = seconds / period + spec.phase;
    final progress = laps - laps.floorToDouble();
    // Asymmetric envelope: quick soft rise, steady glide, gentle exit.
    double fade;
    if (progress < 0.02 || progress > 0.985) {
      fade = 0; // Invisible lips at both path ends.
    } else if (progress < 0.10) {
      fade = (progress - 0.02) / 0.08;
    } else if (progress > 0.90) {
      fade = ((0.985 - progress) / 0.085).clamp(0.0, 1.0);
    } else {
      fade = 1;
    }
    final alpha = spec.peakAlpha * fade;
    if (alpha <= 0.015) return null;
    final head = Offset(
      size.width * (spec.startX + progress * spec.dxTravel),
      size.height * (spec.startY + progress * spec.dyTravel),
    );
    final unit = Offset(dxPx / pathPx, dyPx / pathPx);
    // Sprite +x axis points from tail tip to head, i.e. against velocity.
    final angle = math.atan2(-unit.dy, -unit.dx);
    final width = spec.widthPx * sizeFactor;
    return MeteorState(
      layer: spec.layer,
      colorIndex: spec.colorIndex,
      head: head,
      angle: angle,
      tailLengthPx: size.height * spec.tailFrac * (0.75 + 0.55 * progress),
      widthPx: width,
      glowPx: width * 10,
      alpha: alpha,
    );
  }

  static List<MeteorSpec> _buildSpecs() {
    // Pass 1: lane membership and the stream's slot inside its lane.
    final laneOf = List<int>.filled(maxStreams, 0);
    final slotInLane = List<int>.filled(maxStreams, 0);
    final laneSize = List<int>.filled(MeteorLayer.values.length * 2, 0);
    final perLayer = List<int>.filled(MeteorLayer.values.length, 0);
    for (var i = 0; i < maxStreams; i++) {
      final layerIndex = _layerOrder[i].index;
      final lane = layerIndex * 2 + perLayer[layerIndex] % 2;
      perLayer[layerIndex]++;
      slotInLane[i] = laneSize[lane];
      laneOf[i] = lane;
      laneSize[lane]++;
    }
    // Pass 2: per-stream parameters from a fixed seed.
    final built = List<MeteorSpec>.generate(maxStreams, (i) {
      final random = math.Random(520000 + i * 104729);
      final layer = _layerOrder[i];
      final lane = laneOf[i];
      final (peak, tailFrac, widthPx, dx, dy) = switch (layer) {
        MeteorLayer.far => (
          0.34 + 0.12 * random.nextDouble(),
          0.17 + 0.07 * random.nextDouble(),
          2.4 + 1.2 * random.nextDouble(),
          -0.30 + 0.12 * random.nextDouble(),
          0.30 + 0.14 * random.nextDouble(),
        ),
        MeteorLayer.middle => (
          0.56 + 0.16 * random.nextDouble(),
          0.26 + 0.10 * random.nextDouble(),
          3.2 + 1.8 * random.nextDouble(),
          -0.34 + 0.14 * random.nextDouble(),
          0.32 + 0.18 * random.nextDouble(),
        ),
        MeteorLayer.near => (
          0.46 + 0.16 * random.nextDouble(),
          0.38 + 0.10 * random.nextDouble(),
          4.8 + 1.8 * random.nextDouble(),
          -0.36 + 0.14 * random.nextDouble(),
          0.36 + 0.16 * random.nextDouble(),
        ),
      };
      final roll = random.nextDouble();
      final colorIndex = roll < 0.40
          ? MeteorColors.silver
          : roll < 0.65
          ? MeteorColors.lilac
          : roll < 0.90
          ? MeteorColors.blue
          : MeteorColors.rose;
      // Rest scales with the reference-path duration so every stream keeps a
      // duty cycle of roughly 0.85-0.95: the sky never goes thin.
      final dxRef = dx * 390;
      final dyRef = dy * 844;
      final travelRef =
          math.sqrt(dxRef * dxRef + dyRef * dyRef) /
          _laneSpeedPxPerSec[layer]![lane % 2];
      final rest = travelRef * (0.06 + 0.12 * random.nextDouble());
      // Golden-ratio spread over the whole field keeps entrances staggered.
      final phase =
          (i * 0.61803398875 + (random.nextDouble() - 0.5) * 0.08) % 1.0;
      return MeteorSpec(
        layer: layer,
        colorIndex: colorIndex,
        startX: -0.05 + 1.10 * random.nextDouble(),
        startY: -0.03 + 0.10 * random.nextDouble(),
        dxTravel: dx,
        dyTravel: dy,
        speedPxPerSec: _laneSpeedPxPerSec[layer]![lane % 2],
        restSeconds: rest,
        phase: phase,
        tailFrac: tailFrac,
        widthPx: widthPx,
        peakAlpha: peak,
        clusterId: clusterIdOf(i),
      );
    });
    // Pass 3: clusters share lane, path and near-equal phase; only the start
    // point and brightness shimmer a little, so the group reads as one event.
    const startJitter = [
      [0.0, -0.07, 0.055],
      [0.0, -0.075],
      [0.0, -0.08],
    ];
    const colorOverride = [
      MeteorColors.lilac,
      MeteorColors.blue,
      MeteorColors.rose,
    ];
    for (var c = 0; c < clusters.length; c++) {
      final members = clusters[c];
      final anchor = built[members.first];
      var rank = 0;
      for (final m in members) {
        final jitter = startJitter[c][rank];
        final shimmer = 1.0 + 0.10 * (rank % 2 == 0 ? 0.0 : 0.6);
        built[m] = MeteorSpec(
          layer: anchor.layer,
          colorIndex: colorOverride[c],
          startX: (anchor.startX + jitter).clamp(-0.05, 1.05),
          startY: anchor.startY + 0.02 * rank,
          dxTravel: anchor.dxTravel,
          dyTravel: anchor.dyTravel,
          speedPxPerSec: anchor.speedPxPerSec,
          restSeconds: anchor.restSeconds,
          phase: (anchor.phase + rank * 0.012) % 1,
          tailFrac: anchor.tailFrac,
          widthPx: anchor.widthPx,
          peakAlpha: (anchor.peakAlpha * shimmer).clamp(0.0, 0.68),
          clusterId: c,
        );
        rank++;
      }
    }
    return List.unmodifiable(built);
  }
}

/// Cached gradient sprites. Two images per colour family, rendered once with
/// [ui.PictureRecorder.toImageSync]; painting only ever stretches them.
abstract final class MeteorSprites {
  static const double tailWidth = 256;
  static const double tailHeight = 96;
  static const int headSize = 96;
  static final Map<int, ui.Image> _tails = {};
  static final Map<int, ui.Image> _heads = {};

  /// Tapered trail with a soft glow band. Bright at the right edge (head
  /// side), transparent at the left tip (tail side). The core occupies the
  /// central ~42% of the height.
  static ui.Image tail(int colorIndex) => _tails.putIfAbsent(
    colorIndex,
    () =>
        _render(_buildTail(colorIndex), tailWidth.toInt(), tailHeight.toInt()),
  );

  /// Soft radial glow with a warm-white core and a faint baked glint cross.
  static ui.Image head(int colorIndex) => _heads.putIfAbsent(
    colorIndex,
    () => _render(_buildHead(colorIndex), headSize, headSize),
  );

  static ui.Image _render(ui.Picture picture, int width, int height) {
    final image = picture.toImageSync(width, height);
    picture.dispose();
    return image;
  }

  static ui.Picture _buildTail(int colorIndex) {
    final color = MeteorColors.values[colorIndex];
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const center = tailHeight / 2;
    final coreHalf = tailHeight * 0.21;
    final glowHalf = tailHeight * 0.46;
    final coreGradient = ui.Gradient.linear(
      const Offset(0, 0),
      const Offset(tailWidth, 0),
      [
        color.withValues(alpha: 0.0),
        color.withValues(alpha: 0.34),
        color.withValues(alpha: 0.95),
      ],
      const [0.0, 0.55, 1.0],
    );
    final glowGradient = ui.Gradient.linear(
      const Offset(0, 0),
      const Offset(tailWidth, 0),
      [
        color.withValues(alpha: 0.0),
        color.withValues(alpha: 0.10),
        color.withValues(alpha: 0.30),
      ],
      const [0.0, 0.55, 1.0],
    );
    // Soft outer glow: a wider, fainter copy of the taper.
    final glowPath = Path()
      ..moveTo(tailWidth, center - glowHalf)
      ..quadraticBezierTo(tailWidth * 0.45, center - glowHalf * 0.55, 0, center)
      ..quadraticBezierTo(
        tailWidth * 0.45,
        center + glowHalf * 0.55,
        tailWidth,
        center + glowHalf,
      )
      ..close();
    canvas.drawPath(glowPath, Paint()..shader = glowGradient);
    // Bright tapered core.
    final corePath = Path()
      ..moveTo(tailWidth, center - coreHalf)
      ..quadraticBezierTo(tailWidth * 0.52, center - coreHalf * 0.55, 0, center)
      ..quadraticBezierTo(
        tailWidth * 0.52,
        center + coreHalf * 0.55,
        tailWidth,
        center + coreHalf,
      )
      ..close();
    canvas.drawPath(corePath, Paint()..shader = coreGradient);
    // Bright spine just behind the head.
    final spine = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(tailWidth * 0.45, 0),
        const Offset(tailWidth, 0),
        [color.withValues(alpha: 0.0), color.withValues(alpha: 0.9)],
      )
      ..strokeWidth = coreHalf * 0.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      const Offset(tailWidth * 0.45, center),
      const Offset(tailWidth, center),
      spine,
    );
    return recorder.endRecording();
  }

  static ui.Picture _buildHead(int colorIndex) {
    final color = MeteorColors.values[colorIndex];
    final core = Color.lerp(color, const Color(0xFFFFFFFF), 0.6)!;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final center = const Offset(headSize / 2, headSize / 2);
    final radius = headSize * 0.5;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          radius,
          [
            core.withValues(alpha: 0.95),
            color.withValues(alpha: 0.55),
            color.withValues(alpha: 0.10),
            color.withValues(alpha: 0.0),
          ],
          const [0.0, 0.26, 0.62, 1.0],
        ),
    );
    // Faint baked glint cross for the "bright soft head" look.
    final glint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(center.dx - radius, center.dy),
        Offset(center.dx + radius, center.dy),
        [
          color.withValues(alpha: 0.0),
          color.withValues(alpha: 0.45),
          color.withValues(alpha: 0.0),
        ],
        const [0.0, 0.5, 1.0],
      )
      ..strokeWidth = headSize * 0.05
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(center.dx - radius * 0.8, center.dy),
      Offset(center.dx + radius * 0.8, center.dy),
      glint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - radius * 0.8),
      Offset(center.dx, center.dy + radius * 0.8),
      glint,
    );
    return recorder.endRecording();
  }
}

/// Draws the shower with two reused paints; the gradient work lives in the
/// cached sprites, so a frame allocates only the alpha modulate filters.
class MeteorShowerPainter extends SceneAnimatedPainter {
  MeteorShowerPainter({required super.animation});

  final Paint _spritePaint = Paint()..filterQuality = FilterQuality.medium;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    final visible = MeteorShower.visibleCount(size);
    for (final layer in MeteorLayer.values) {
      for (var i = 0; i < visible; i++) {
        final spec = MeteorShower.specs[i];
        if (spec.layer != layer) continue;
        final state = MeteorShower.stateAt(i, t, size);
        if (state == null) continue;
        _paintStream(canvas, state);
      }
    }
  }

  void _paintStream(Canvas canvas, MeteorState state) {
    final alpha = state.alpha;
    final tail = MeteorSprites.tail(state.colorIndex);
    _spritePaint.colorFilter = ColorFilter.mode(
      Color.fromRGBO(255, 255, 255, alpha),
      BlendMode.modulate,
    );
    canvas.save();
    canvas.translate(state.head.dx, state.head.dy);
    canvas.rotate(state.angle);
    // Sprite x runs tail-tip (0) to head (width); the head sits at the
    // origin, so the tail stretches into negative x.
    final destHeight = state.widthPx * 4.6;
    canvas.drawImageRect(
      tail,
      Rect.fromLTWH(0, 0, tail.width.toDouble(), tail.height.toDouble()),
      Rect.fromLTWH(
        -state.tailLengthPx,
        -destHeight / 2,
        state.tailLengthPx,
        destHeight,
      ),
      _spritePaint,
    );
    canvas.restore();
    final head = MeteorSprites.head(state.colorIndex);
    _spritePaint.colorFilter = ColorFilter.mode(
      Color.fromRGBO(255, 255, 255, alpha),
      BlendMode.modulate,
    );
    canvas.drawImageRect(
      head,
      Rect.fromLTWH(0, 0, head.width.toDouble(), head.height.toDouble()),
      Rect.fromCenter(
        center: state.head,
        width: state.glowPx,
        height: state.glowPx,
      ),
      _spritePaint,
    );
  }
}
