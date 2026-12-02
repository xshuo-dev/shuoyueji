import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../scene_accents.dart';
import '../scene_kind.dart';
import 'scene_accent.dart';

// ─────────────────────────────────────────────────────────────────────────────
// V016-E4 detail accents for 计划笔记「秋枫手札」 and 我们「星河赴约」.
//
// These are *additive* art passes: the Lead paints the base scene first and then
// runs these accents on top inside the same scene box (the scene is rendered at
// 70% logical size and upscaled, so every dimension below is a fraction of the
// passed-in `Size` — nothing depends on device pixels).
//
// Integration:
//
// ```dart
// CustomPaint(
//   painter: SceneAccentPainter(accents: autumnMapleAccents(), isDark: isDark),
// )
// ```
//
// placed directly after the static scene (and, if the Lead wants the crown to
// stay visible through the cream masthead scrim, after the animated layer but
// before the readability scrim). Both passes are static, deterministic and
// cheap enough for the cached layer: no images, no network, no timers, no
// engine screenshot dependency. All randomness uses fixed seeds, so the same
// size/brightness always paints the identical picture.
//
// Region discipline (content always wins):
// * Maple: new twig tips and leaf clusters live along the left trunk, the top
//   crown edge (x > 0.40) and one thin branch entering from the right edge
//   (y 0.09–0.22). The page's title block (x 0.04–0.38, y 0.03–0.10) and the
//   card body stay untouched; every mark is translucent so text keeps its
//   contrast if the page scrim is removed.
// * Galaxy: nothing is painted below 40% of the scene height. The extra nebulae
//   and sparkles stay inside the top band; the masthead area only receives very
//   low-contrast dust, never an opaque mass.
// ─────────────────────────────────────────────────────────────────────────────

/// Extra autumn details painted over the base 秋枫手札 scene.
///
/// Adds: tapered twig tips along the existing branches, layered palmate leaf
/// clusters with cast leaf shadows, and a warm paper-fibre grain that reads as
/// paper rather than as noise.
class AutumnMapleAccents extends SceneAccent {
  const AutumnMapleAccents();

  @override
  void paint(Canvas canvas, Size size, {required bool isDark}) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width < 2 ||
        size.height < 2) {
      return;
    }
    final ink = _MapleInk.of(isDark);
    _paintPaperShade(canvas, size, ink);
    _paintTwigs(canvas, size, ink);
    _paintLeafClusters(canvas, size, ink);
    _paintPaperGrain(canvas, size, ink);
  }

  // ── Paper ─────────────────────────────────────────────────────────────────

  /// A soft warm bloom where the light already pools, so the new leaves sit in
  /// the same light instead of floating over a flat paper.
  void _paintPaperShade(Canvas canvas, Size size, _MapleInk ink) {
    final center = Offset(size.width * 0.30, size.height * 0.115);
    final radius = size.width * 0.60;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [ink.paperBloom, Colors.transparent],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  /// Sparse clumped fibres and warm flecks. Deliberately *not* a uniform noise
  /// field: fibres travel in short walks and gather near the light source.
  void _paintPaperGrain(Canvas canvas, Size size, _MapleInk ink) {
    final w = size.width;
    final h = size.height;
    final random = math.Random(0x5EA9A11);
    final fibre = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.55;
    final fleck = Paint();

    // Three loose fibre nests; each nest walks a few short fibres together.
    const nests = <Offset>[
      Offset(0.20, 0.21),
      Offset(0.62, 0.065),
      Offset(0.085, 0.47),
    ];
    for (final nest in nests) {
      for (var i = 0; i < 11; i++) {
        var x = w * (nest.dx + (random.nextDouble() - 0.5) * 0.085);
        var y = h * (nest.dy + (random.nextDouble() - 0.5) * 0.06);
        fibre.color = ink.fibre.withValues(
          alpha: ink.fibre.a * (0.45 + random.nextDouble() * 0.75),
        );
        for (var segment = 0; segment < 3; segment++) {
          final nextX = x + (random.nextDouble() - 0.5) * w * 0.012;
          final nextY = y + (random.nextDouble() - 0.5) * h * 0.0045;
          canvas.drawLine(Offset(x, y), Offset(nextX, nextY), fibre);
          x = nextX;
          y = nextY;
        }
      }
    }

    // Warm flecks gathering around the upper-left light and the crown.
    const fleckNests = <Offset>[
      Offset(0.26, 0.10),
      Offset(0.52, 0.045),
      Offset(0.10, 0.30),
      Offset(0.88, 0.13),
      Offset(0.46, 0.24),
    ];
    for (final nest in fleckNests) {
      final count = 8 + random.nextInt(5);
      for (var i = 0; i < count; i++) {
        final position = Offset(
          w * (nest.dx + (random.nextDouble() - 0.5) * 0.13),
          h * (nest.dy + (random.nextDouble() - 0.5) * 0.075),
        );
        fleck.color = ink.fleck.withValues(
          alpha: ink.fleck.a * (0.35 + random.nextDouble() * 0.9),
        );
        canvas.drawCircle(position, 0.35 + random.nextDouble() * 0.75, fleck);
      }
    }

    // A handful of loose flecks across the upper page keeps the grain alive.
    for (var i = 0; i < 14; i++) {
      fleck.color = ink.fleck.withValues(
        alpha: ink.fleck.a * (0.3 + random.nextDouble() * 0.6),
      );
      canvas.drawCircle(
        Offset(
          w * random.nextDouble(),
          h * (0.02 + random.nextDouble() * 0.48),
        ),
        0.3 + random.nextDouble() * 0.6,
        fleck,
      );
    }
  }

  // ── Twigs ─────────────────────────────────────────────────────────────────

  void _paintTwigs(Canvas canvas, Size size, _MapleInk ink) {
    final w = size.width;
    final h = size.height;
    final unit = w / 393;

    // ── Left crown spur ──
    // A slender extension of the crown into the empty upper-left corner. It
    // leaves the fork and curves away from the trunk instead of crossing it.
    final spur = _TaperedCurve(
      Offset(w * 0.118, h * 0.262),
      Offset(w * 0.080, h * 0.224),
      Offset(w * 0.044, h * 0.190),
      Offset(w * 0.010, h * 0.156),
    );
    _twigCurve(
      canvas,
      ink,
      spur,
      startWidth: 2.6 * unit,
      endWidth: 0.65 * unit,
    );
    final droop = _pointOnCubic(spur, 0.40);
    _twig(
      canvas,
      ink,
      from: droop,
      c1: droop + Offset(-w * 0.012, h * 0.016),
      c2: droop + Offset(-w * 0.024, h * 0.030),
      to: droop + Offset(-w * 0.034, h * 0.048),
      startWidth: 1.2 * unit,
      endWidth: 0.32 * unit,
    );
    final lift = _pointOnCubic(spur, 0.72);
    _twig(
      canvas,
      ink,
      from: lift,
      c1: lift + Offset(w * 0.004, -h * 0.024),
      c2: lift + Offset(w * 0.012, -h * 0.042),
      to: lift + Offset(w * 0.021, -h * 0.060),
      startWidth: 1.0 * unit,
      endWidth: 0.3 * unit,
    );

    // ── Crown terminals ──
    // Short second-order twigs between the painted crown leaves; they give the
    // canopy a visible branch structure without extra foliage weight.
    _twig(
      canvas,
      ink,
      from: Offset(w * 0.268, h * 0.198),
      c1: Offset(w * 0.296, h * 0.170),
      c2: Offset(w * 0.318, h * 0.144),
      to: Offset(w * 0.342, h * 0.120),
      startWidth: 1.8 * unit,
      endWidth: 0.45 * unit,
    );
    _twig(
      canvas,
      ink,
      from: Offset(w * 0.350, h * 0.152),
      c1: Offset(w * 0.382, h * 0.128),
      c2: Offset(w * 0.414, h * 0.112),
      to: Offset(w * 0.452, h * 0.104),
      startWidth: 1.6 * unit,
      endWidth: 0.4 * unit,
    );
    _twig(
      canvas,
      ink,
      from: Offset(w * 0.214, h * 0.150),
      c1: Offset(w * 0.236, h * 0.124),
      c2: Offset(w * 0.254, h * 0.104),
      to: Offset(w * 0.274, h * 0.090),
      startWidth: 1.4 * unit,
      endWidth: 0.34 * unit,
    );

    // ── Lower-left twiglet ──
    _twig(
      canvas,
      ink,
      from: Offset(w * 0.062, h * 0.442),
      c1: Offset(w * 0.038, h * 0.424),
      c2: Offset(w * 0.012, h * 0.410),
      to: Offset(w * -0.006, h * 0.396),
      startWidth: 1.5 * unit,
      endWidth: 0.35 * unit,
    );

    // Top-edge terminals: they leave the existing top branches and arch along
    // the top edge to the right of the title, so the crown feathering stays
    // airy without ever entering the title column.
    _twig(
      canvas,
      ink,
      from: Offset(w * 0.470, h * 0.075),
      c1: Offset(w * 0.524, h * 0.049),
      c2: Offset(w * 0.591, h * 0.032),
      to: Offset(w * 0.655, h * 0.044),
      startWidth: 2.2 * unit,
      endWidth: 0.45 * unit,
    );
    _twig(
      canvas,
      ink,
      from: Offset(w * 0.556, h * 0.046),
      c1: Offset(w * 0.611, h * 0.017),
      c2: Offset(w * 0.667, h * 0.005),
      to: Offset(w * 0.729, h * 0.013),
      startWidth: 1.5 * unit,
      endWidth: 0.4 * unit,
    );
    _twig(
      canvas,
      ink,
      from: Offset(w * 0.668, h * 0.030),
      c1: Offset(w * 0.704, h * 0.014),
      c2: Offset(w * 0.742, h * 0.006),
      to: Offset(w * 0.782, h * 0.012),
      startWidth: 1.0 * unit,
      endWidth: 0.28 * unit,
    );

    // A single slender spray entering from the right edge, below the masthead
    // buttons and above the first card. This side keeps the crown balanced.
    final branch = _TaperedCurve(
      Offset(w * 1.035, h * 0.132),
      Offset(w * 0.955, h * 0.136),
      Offset(w * 0.886, h * 0.156),
      Offset(w * 0.800, h * 0.196),
    );
    _twigCurve(
      canvas,
      ink,
      branch,
      startWidth: 2.4 * unit,
      endWidth: 0.6 * unit,
    );
    final forkPoint = _pointOnCubic(branch, 0.45);
    _twig(
      canvas,
      ink,
      from: forkPoint,
      c1: Offset(w * 0.912, h * 0.112),
      c2: Offset(w * 0.886, h * 0.096),
      to: Offset(w * 0.858, h * 0.086),
      startWidth: 1.2 * unit,
      endWidth: 0.34 * unit,
    );
    final droopPoint = _pointOnCubic(branch, 0.80);
    _twig(
      canvas,
      ink,
      from: droopPoint,
      c1: Offset(w * 0.842, h * 0.198),
      c2: Offset(w * 0.836, h * 0.216),
      to: Offset(w * 0.830, h * 0.234),
      startWidth: 1.0 * unit,
      endWidth: 0.3 * unit,
    );
  }

  void _twig(
    Canvas canvas,
    _MapleInk ink, {
    required Offset from,
    required Offset c1,
    required Offset c2,
    required Offset to,
    required double startWidth,
    required double endWidth,
  }) {
    _twigCurve(
      canvas,
      ink,
      _TaperedCurve(from, c1, c2, to),
      startWidth: startWidth,
      endWidth: endWidth,
    );
  }

  void _twigCurve(
    Canvas canvas,
    _MapleInk ink,
    _TaperedCurve curve, {
    required double startWidth,
    required double endWidth,
  }) {
    final body = _taperedCubic(
      curve,
      startWidth: startWidth,
      endWidth: endWidth,
    );

    canvas.save();
    canvas.translate(0.55, 0.85);
    canvas.drawPath(body, Paint()..color = ink.twigShadow);
    canvas.restore();
    canvas.drawPath(body, Paint()..color = ink.twig);

    // Ink core: a lighter hairline riding on the upper edge of the tapering.
    final core = _taperedCubic(
      curve,
      startWidth: startWidth * 0.26,
      endWidth: math.max(endWidth * 0.2, 0.15),
    );
    canvas.save();
    canvas.translate(-0.25, -0.45);
    canvas.drawPath(core, Paint()..color = ink.twigCore);
    canvas.restore();

    // A tiny warm bud / new-leaf dot at the terminal.
    final tip = curve.p3;
    canvas.drawCircle(
      tip,
      math.max(endWidth * 1.5, 0.45),
      Paint()..color = ink.bud,
    );
  }

  // ── Leaf clusters ─────────────────────────────────────────────────────────

  static final Path _leafBody = _palmateLeafBody();
  static final Path _leafMainVein = _palmateLeafMainVein();
  static final Path _leafSideVeins = _palmateLeafSideVeins();

  void _paintLeafClusters(Canvas canvas, Size size, _MapleInk ink) {
    final w = size.width;
    final unit = w / 393;
    final fills = _leafFillPaints(ink);

    // Distant clusters first, near clusters last, so the near crown overlaps.
    for (final cluster in _MapleAccents.clusters) {
      final random = math.Random(cluster.seed);
      final leaves = <_LeafPlacement>[];
      for (var i = 0; i < cluster.count; i++) {
        final angle = random.nextDouble() * math.pi * 2;
        final distance = math.sqrt(random.nextDouble());
        leaves.add(
          _LeafPlacement(
            center: Offset(
              w *
                  (cluster.centerX +
                      math.cos(angle) * cluster.spreadX * distance),
              size.height *
                  (cluster.centerY +
                      math.sin(angle) * cluster.spreadY * distance),
            ),
            size:
                w *
                (cluster.minSize +
                    random.nextDouble() * (cluster.maxSize - cluster.minSize)),
            rotation:
                cluster.rotationBase +
                (random.nextDouble() - 0.5) * cluster.rotationSpread,
            flip: random.nextBool(),
            tone: random.nextInt(3),
          ),
        );
      }
      // Larger, older leaves sit behind; smaller tips read as the front layer.
      leaves.sort((a, b) => b.size.compareTo(a.size));

      if (cluster.castShadow) {
        _paintClusterShadow(canvas, leaves, ink, unit);
      }
      for (final leaf in leaves) {
        _paintLeaf(canvas, leaf, cluster.grade, ink, fills);
      }
    }

    // Two leaves pressed under the paper at the very bottom edge — a stationery
    // detail that does not add to the visible crown weight.
    _paintPressedLeaf(
      canvas,
      Offset(w * 0.062, size.height * 0.905),
      w * 0.095,
      -0.55,
      ink,
      fills,
    );
    _paintPressedLeaf(
      canvas,
      Offset(w * 0.952, size.height * 0.842),
      w * 0.072,
      0.72,
      ink,
      fills,
    );
  }

  void _paintClusterShadow(
    Canvas canvas,
    List<_LeafPlacement> leaves,
    _MapleInk ink,
    double unit,
  ) {
    var left = double.infinity;
    var top = double.infinity;
    var right = -double.infinity;
    var bottom = -double.infinity;
    for (final leaf in leaves) {
      left = math.min(left, leaf.center.dx - leaf.size * 0.55);
      top = math.min(top, leaf.center.dy - leaf.size * 0.55);
      right = math.max(right, leaf.center.dx + leaf.size * 0.55);
      bottom = math.max(bottom, leaf.center.dy + leaf.size * 0.55);
    }
    final center = Offset((left + right) / 2, (top + bottom) / 2 + unit * 3.5);
    final radiusX = (right - left) * 0.62;
    final radiusY = (bottom - top) * 0.52;
    if (radiusX < 1 || radiusY < 1) return;
    canvas.drawOval(
      Rect.fromCenter(center: center, width: radiusX * 2, height: radiusY * 2),
      Paint()
        ..shader =
            RadialGradient(
              colors: [ink.leafShadow, Colors.transparent],
              stops: const [0.25, 1.0],
            ).createShader(
              Rect.fromCenter(
                center: center,
                width: radiusX * 2,
                height: radiusY * 2,
              ),
            ),
    );
  }

  void _paintLeaf(
    Canvas canvas,
    _LeafPlacement leaf,
    _LeafGrade grade,
    _MapleInk ink,
    List<List<Paint>> fills,
  ) {
    final detail = grade != _LeafGrade.far;
    canvas.save();
    canvas.translate(leaf.center.dx, leaf.center.dy);
    canvas.rotate(leaf.rotation);
    final scale = leaf.size;
    canvas.scale(leaf.flip ? -scale : scale, scale * 0.94);
    canvas.translate(-0.5, -0.5);

    if (grade == _LeafGrade.near) {
      // A slightly enlarged silhouette offset down-right reads as one leaf
      // shadowing the leaf beneath it.
      canvas.save();
      canvas.translate(0.035, 0.052);
      canvas.scale(1.05, 1.04);
      canvas.drawPath(_leafBody, Paint()..color = ink.leafShadow);
      canvas.restore();
    }
    // Slender petiole tucked behind the blade.
    canvas.drawPath(_leafPetiole, Paint()..color = ink.leafStem);
    canvas.drawPath(_leafBody, fills[grade.index][leaf.tone]);

    if (detail) {
      // Light catching the blade: a warm sheen clipped onto the upper-left
      // lobes, which is what makes the silhouette read as paper, not a flat
      // vector icon.
      canvas.save();
      canvas.clipPath(_leafBody);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 1, 1),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.center,
            colors: [ink.leafSheen, Colors.transparent],
          ).createShader(const Rect.fromLTWH(0, 0, 1, 1)),
      );
      canvas.restore();
      final outline = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = grade == _LeafGrade.near ? 0.011 : 0.008
        ..color = ink.leafOutline;
      canvas.drawPath(_leafBody, outline);
      canvas.drawPath(
        _leafMainVein,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = grade == _LeafGrade.near ? 0.016 : 0.012
          ..strokeCap = StrokeCap.round
          ..color = ink.leafVeinMain,
      );
      canvas.drawPath(
        _leafSideVeins,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = grade == _LeafGrade.near ? 0.009 : 0.007
          ..strokeCap = StrokeCap.round
          ..color = ink.leafVein,
      );
      if (grade == _LeafGrade.near) {
        // Rim light on the paper-cut edge.
        canvas.drawPath(
          _leafBody,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.009
            ..color = ink.leafRim,
        );
      }
    }
    canvas.restore();
  }

  void _paintPressedLeaf(
    Canvas canvas,
    Offset center,
    double leafSize,
    double rotation,
    _MapleInk ink,
    List<List<Paint>> fills,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);
    canvas.scale(leafSize, leafSize * 0.95);
    canvas.translate(-0.5, -0.5);
    // Pressed leaves sit under the paper: use the palest (far) gradient so they
    // read as a stationery ghost rather than more foliage.
    canvas.drawPath(_leafBody, fills[0][0]);
    canvas.drawPath(
      _leafSideVeins,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.007
        ..strokeCap = StrokeCap.round
        ..color = ink.pressedVein,
    );
    canvas.restore();
  }

  /// One gradient paint per (grade, tone); the shader is authored in the leaf's
  /// unit box, so it follows the per-leaf canvas transform for free.
  List<List<Paint>> _leafFillPaints(_MapleInk ink) {
    return [
      for (final grade in ink.leafGradients)
        [
          for (final stops in grade)
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: stops,
                stops: const [0.0, 0.55, 1.0],
              ).createShader(const Rect.fromLTWH(0, 0, 1, 1)),
        ],
    ];
  }
}

enum _LeafGrade { far, mid, near }

class _LeafPlacement {
  const _LeafPlacement({
    required this.center,
    required this.size,
    required this.rotation,
    required this.flip,
    required this.tone,
  });

  final Offset center;
  final double size;
  final double rotation;
  final bool flip;
  final int tone;
}

class _LeafCluster {
  const _LeafCluster({
    required this.centerX,
    required this.centerY,
    required this.spreadX,
    required this.spreadY,
    required this.count,
    required this.minSize,
    required this.maxSize,
    required this.rotationBase,
    required this.rotationSpread,
    required this.seed,
    required this.grade,
    this.castShadow = true,
  });

  final double centerX;
  final double centerY;
  final double spreadX;
  final double spreadY;
  final int count;
  final double minSize;
  final double maxSize;
  final double rotationBase;
  final double rotationSpread;
  final int seed;
  final _LeafGrade grade;
  final bool castShadow;
}

abstract final class _MapleAccents {
  /// Hand-composed crown detail. Everything is in page fractions; clusters are
  /// painted far → near so the near crown sits on top of the distant foliage.
  static const clusters = <_LeafCluster>[
    // Right-edge corner: a distant leaf keeps the right margin from dying.
    _LeafCluster(
      centerX: 0.966,
      centerY: 0.098,
      spreadX: 0.022,
      spreadY: 0.024,
      count: 3,
      minSize: 0.026,
      maxSize: 0.040,
      rotationBase: 0.35,
      rotationSpread: 2.2,
      seed: 23,
      grade: _LeafGrade.far,
      castShadow: false,
    ),
    // Two leaves tucked where the right-edge spray forks.
    _LeafCluster(
      centerX: 0.860,
      centerY: 0.088,
      spreadX: 0.020,
      spreadY: 0.016,
      count: 2,
      minSize: 0.022,
      maxSize: 0.034,
      rotationBase: -0.4,
      rotationSpread: 2.4,
      seed: 37,
      grade: _LeafGrade.far,
      castShadow: false,
    ),
    // Crown feathering along the top edge, right of the title column.
    _LeafCluster(
      centerX: 0.612,
      centerY: 0.038,
      spreadX: 0.046,
      spreadY: 0.020,
      count: 4,
      minSize: 0.024,
      maxSize: 0.040,
      rotationBase: -0.25,
      rotationSpread: 2.6,
      seed: 17,
      grade: _LeafGrade.far,
    ),
    _LeafCluster(
      centerX: 0.492,
      centerY: 0.062,
      spreadX: 0.052,
      spreadY: 0.026,
      count: 5,
      minSize: 0.030,
      maxSize: 0.052,
      rotationBase: -0.1,
      rotationSpread: 3.0,
      seed: 13,
      grade: _LeafGrade.mid,
    ),
    // One small bridge sprig between crown and right spray.
    _LeafCluster(
      centerX: 0.700,
      centerY: 0.052,
      spreadX: 0.024,
      spreadY: 0.018,
      count: 2,
      minSize: 0.024,
      maxSize: 0.034,
      rotationBase: -0.5,
      rotationSpread: 2.4,
      seed: 41,
      grade: _LeafGrade.far,
      castShadow: false,
    ),
    // Right-edge spray: leaves are distributed along the new branch in three
    // small groups so it reads as a branch, not a bunch at the tip.
    _LeafCluster(
      centerX: 0.922,
      centerY: 0.148,
      spreadX: 0.020,
      spreadY: 0.018,
      count: 2,
      minSize: 0.030,
      maxSize: 0.044,
      rotationBase: 0.3,
      rotationSpread: 2.4,
      seed: 43,
      grade: _LeafGrade.mid,
    ),
    _LeafCluster(
      centerX: 0.864,
      centerY: 0.172,
      spreadX: 0.024,
      spreadY: 0.020,
      count: 3,
      minSize: 0.036,
      maxSize: 0.055,
      rotationBase: 0.5,
      rotationSpread: 2.8,
      seed: 47,
      grade: _LeafGrade.near,
    ),
    _LeafCluster(
      centerX: 0.806,
      centerY: 0.199,
      spreadX: 0.026,
      spreadY: 0.022,
      count: 4,
      minSize: 0.042,
      maxSize: 0.064,
      rotationBase: 0.2,
      rotationSpread: 3.0,
      seed: 53,
      grade: _LeafGrade.near,
    ),
    // Tip of the left crown spur: reaches the empty upper-left corner.
    _LeafCluster(
      centerX: 0.040,
      centerY: 0.175,
      spreadX: 0.028,
      spreadY: 0.026,
      count: 3,
      minSize: 0.036,
      maxSize: 0.058,
      rotationBase: 0.15,
      rotationSpread: 2.4,
      seed: 31,
      grade: _LeafGrade.mid,
    ),
    // Left edge: foliage hanging just off-screen, clipped by the page.
    _LeafCluster(
      centerX: 0.022,
      centerY: 0.372,
      spreadX: 0.026,
      spreadY: 0.036,
      count: 3,
      minSize: 0.055,
      maxSize: 0.090,
      rotationBase: 0.2,
      rotationSpread: 2.4,
      seed: 7,
      grade: _LeafGrade.near,
    ),
    // Hero crown cluster by the trunk fork: the richest layer.
    _LeafCluster(
      centerX: 0.098,
      centerY: 0.286,
      spreadX: 0.058,
      spreadY: 0.046,
      count: 6,
      minSize: 0.056,
      maxSize: 0.092,
      rotationBase: 0.0,
      rotationSpread: 3.2,
      seed: 5,
      grade: _LeafGrade.near,
    ),
  ];
}

// ── Maple path helpers ───────────────────────────────────────────────────────

/// A hand-shaped palmate maple silhouette authored in a unit box: five broad
/// lobes with rounded shoulders, narrow concave sinuses and a petiole. The
/// blade sits slightly wider than tall, like a real Acer leaf, so the shape
/// reads as a maple and never as a five-pointed star.
Path _palmateLeafBody() {
  const base = Offset(0.50, 0.820);
  const angles = [-118.0, -62.0, 0.0, 62.0, 118.0];
  const radii = [0.52, 0.92, 1.0, 0.92, 0.52];
  const radiusX = 0.55;
  const radiusY = 0.72;

  Offset pointAt(double angleDeg, double radius) {
    final angle = angleDeg * math.pi / 180;
    return base +
        Offset(
          math.sin(angle) * radiusX * radius,
          -math.cos(angle) * radiusY * radius,
        );
  }

  Offset direction(Offset from, Offset to, double length) {
    final delta = to - from;
    final distance = delta.distance;
    if (distance < 1e-6) return Offset.zero;
    return delta / distance * length;
  }

  final tips = <Offset>[
    for (var i = 0; i < angles.length; i++) pointAt(angles[i], radii[i]),
  ];
  final notches = <Offset>[
    for (var i = 0; i < angles.length - 1; i++)
      pointAt(
        (angles[i] + angles[i + 1]) / 2,
        math.min(radii[i], radii[i + 1]) * 0.70,
      ),
  ];

  final path = Path()..moveTo(base.dx, base.dy);
  // Basal edge, slightly tucked under the blade.
  final firstControl =
      Offset.lerp(base, tips.first, 0.55)! + const Offset(-0.05, 0.02);
  path.quadraticBezierTo(
    firstControl.dx,
    firstControl.dy,
    tips.first.dx,
    tips.first.dy,
  );
  for (var i = 0; i < notches.length; i++) {
    final previousTip = tips[i];
    final nextTip = tips[i + 1];
    final notch = notches[i];
    // Narrow concave sinus: the control is pulled towards the leaf centre so
    // the notch is a curved slit between two broad shoulders.
    final sinusMid = Offset.lerp(previousTip, notch, 0.52)!;
    final inward = direction(sinusMid, base, 0.11);
    path.quadraticBezierTo(
      sinusMid.dx + inward.dx,
      sinusMid.dy + inward.dy,
      notch.dx,
      notch.dy,
    );
    // Broad shoulder on the way out…
    final shoulder = Offset.lerp(notch, nextTip, 0.36)!;
    final shoulderMid = Offset.lerp(notch, shoulder, 0.60)!;
    final shoulderOutward = direction(base, shoulderMid, 0.11);
    path.quadraticBezierTo(
      shoulderMid.dx + shoulderOutward.dx,
      shoulderMid.dy + shoulderOutward.dy,
      shoulder.dx,
      shoulder.dy,
    );
    // …then a sharp point at the tip.
    final tipOutward = direction(base, nextTip, 0.10);
    final tipApproach = Offset.lerp(shoulder, nextTip, 0.62)!;
    path.quadraticBezierTo(
      tipApproach.dx + tipOutward.dx,
      tipApproach.dy + tipOutward.dy,
      nextTip.dx,
      nextTip.dy,
    );
  }
  final lastControl =
      Offset.lerp(tips.last, base, 0.55)! + const Offset(0.05, 0.02);
  path.quadraticBezierTo(lastControl.dx, lastControl.dy, base.dx, base.dy);
  return path..close();
}

/// The main midrib: petiole, then the central vein up into the top lobe.
Path _palmateLeafMainVein() {
  const base = Offset(0.50, 0.820);
  return Path()
    ..moveTo(0.50, 0.985)
    ..lineTo(base.dx, base.dy)
    ..lineTo(0.500, 0.170);
}

/// Side veins and small lobe branchlets for the silhouette; they stay inside
/// the lobes so the leaf never turns into a dark asterisk.
Path _palmateLeafSideVeins() {
  const base = Offset(0.50, 0.820);
  final path = Path();
  for (final end in <Offset>[
    const Offset(0.118, 0.545),
    const Offset(0.882, 0.545),
    const Offset(0.238, 0.972),
    const Offset(0.762, 0.972),
  ]) {
    path.moveTo(base.dx, base.dy);
    path.lineTo(end.dx, end.dy);
  }
  for (final branch in <Offset>[
    const Offset(0.278, 0.660),
    const Offset(0.722, 0.660),
    const Offset(0.330, 0.845),
    const Offset(0.670, 0.845),
  ]) {
    final origin = Offset.lerp(base, branch, 0.44)!;
    path.moveTo(origin.dx, origin.dy);
    path.lineTo(branch.dx, branch.dy);
  }
  // Tiny lobe branchlets: they suggest the curled leaf edge without drawing
  // an outline that would read as a star point.
  for (final pair in <List<Offset>>[
    [const Offset(0.310, 0.520), const Offset(0.238, 0.470)],
    [const Offset(0.690, 0.520), const Offset(0.762, 0.470)],
    [const Offset(0.372, 0.735), const Offset(0.310, 0.800)],
    [const Offset(0.628, 0.735), const Offset(0.690, 0.800)],
  ]) {
    path.moveTo(pair[0].dx, pair[0].dy);
    path.lineTo(pair[1].dx, pair[1].dy);
  }
  return path;
}

/// Slender petiole behind the blade.
final Path _leafPetiole = Path()
  ..moveTo(0.50, 0.820)
  ..cubicTo(0.492, 0.872, 0.506, 0.920, 0.50, 0.985);

class _MapleInk {
  const _MapleInk({
    required this.paperBloom,
    required this.twig,
    required this.twigCore,
    required this.twigShadow,
    required this.bud,
    required this.leafShadow,
    required this.leafStem,
    required this.leafOutline,
    required this.leafVein,
    required this.leafVeinMain,
    required this.leafRim,
    required this.leafSheen,
    required this.pressedVein,
    required this.fibre,
    required this.fleck,
    required this.leafGradients,
  });

  final Color paperBloom;
  final Color twig;
  final Color twigCore;
  final Color twigShadow;
  final Color bud;
  final Color leafShadow;
  final Color leafStem;
  final Color leafOutline;
  final Color leafVein;
  final Color leafVeinMain;
  final Color leafRim;
  final Color leafSheen;
  final Color pressedVein;
  final Color fibre;
  final Color fleck;

  /// [grade][tone][gradient stop], grade order: far, mid, near.
  final List<List<List<Color>>> leafGradients;

  static _MapleInk of(bool isDark) => isDark ? _dark : _light;

  static const _light = _MapleInk(
    paperBloom: SceneAccents.amber10,
    twig: SceneAccents.rose16,
    twigCore: SceneAccents.sand09,
    twigShadow: SceneAccents.wine07,
    bud: SceneAccents.clay28,
    leafShadow: SceneAccents.rose11,
    leafStem: SceneAccents.rose06,
    leafOutline: SceneAccents.rose01,
    leafVein: SceneAccents.rose08,
    leafVeinMain: SceneAccents.rose07,
    leafRim: SceneAccents.amber47,
    leafSheen: SceneAccents.amber55,
    pressedVein: SceneAccents.rose09,
    fibre: SceneAccents.clay04,
    fleck: SceneAccents.amber57,
    leafGradients: [
      // far — hazy, bleached by distance
      [
        [SceneAccents.amber19, SceneAccents.clay31, SceneAccents.sand06],
        [SceneAccents.amber27, SceneAccents.amber03, SceneAccents.clay22],
        [SceneAccents.amber14, SceneAccents.clay29, SceneAccents.sand05],
      ],
      // mid
      [
        [SceneAccents.amber15, SceneAccents.clay23, SceneAccents.sand04],
        [SceneAccents.amber20, SceneAccents.clay25, SceneAccents.rose45],
        [SceneAccents.amber11, SceneAccents.clay20, SceneAccents.rose41],
      ],
      // near — the hand-drawn crown layer
      [
        [SceneAccents.amber06, SceneAccents.clay07, SceneAccents.rose30],
        [SceneAccents.amber09, SceneAccents.clay15, SceneAccents.rose28],
        [SceneAccents.amber05, SceneAccents.clay11, SceneAccents.rose20],
      ],
    ],
  );

  static const _dark = _MapleInk(
    paperBloom: SceneAccents.clay19,
    twig: SceneAccents.sand07,
    twigCore: SceneAccents.clay43,
    twigShadow: SceneAccents.wine01,
    bud: SceneAccents.clay37,
    leafShadow: SceneAccents.wine02,
    leafStem: SceneAccents.sand08,
    leafOutline: SceneAccents.wine03,
    leafVein: SceneAccents.amber23,
    leafVeinMain: SceneAccents.amber22,
    leafRim: SceneAccents.amber35,
    leafSheen: SceneAccents.amber36,
    pressedVein: SceneAccents.amber21,
    fibre: SceneAccents.clay36,
    fleck: SceneAccents.amber34,
    leafGradients: [
      // far
      [
        [SceneAccents.amber12, SceneAccents.clay12, SceneAccents.rose33],
        [SceneAccents.amber17, SceneAccents.clay18, SceneAccents.rose38],
        [SceneAccents.clay38, SceneAccents.clay10, SceneAccents.rose26],
      ],
      // mid
      [
        [SceneAccents.amber08, SceneAccents.clay06, SceneAccents.rose27],
        [SceneAccents.clay39, SceneAccents.clay13, SceneAccents.rose31],
        [SceneAccents.clay32, SceneAccents.clay06, SceneAccents.rose19],
      ],
      // near
      [
        [SceneAccents.clay40, SceneAccents.clay05, SceneAccents.rose32],
        [SceneAccents.amber18, SceneAccents.clay17, SceneAccents.rose39],
        [SceneAccents.amber07, SceneAccents.clay14, SceneAccents.rose18],
      ],
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Milky way accents
// ─────────────────────────────────────────────────────────────────────────────

/// Extra 星河赴约 detail: distant two-tone nebulae, a dark dust lane that gives
/// the star band depth, density-varied star knots and a few four-point sparkles.
///
/// Everything is confined to the top 40% of the scene (the design's night band)
/// and stays translucent, so the masthead and the hero card keep their contrast.
class MilkyWayAccents extends SceneAccent {
  const MilkyWayAccents();

  /// Galaxy accents never paint below this fraction of the scene height.
  static const double maxExtentFraction = 0.40;

  @override
  void paint(Canvas canvas, Size size, {required bool isDark}) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width < 2 ||
        size.height < 2) {
      return;
    }
    final maxY = size.height * maxExtentFraction;
    _paintSkyDepth(canvas, size, isDark, maxY);
    _paintNebulae(canvas, size, isDark, maxY);
    _paintBandHaze(canvas, size, isDark);
    _paintDustLane(canvas, size, isDark);
    _paintStarField(canvas, size, isDark, maxY);
    _paintBrightStars(canvas, size, isDark, maxY);
    _paintSparkles(canvas, size, isDark, maxY);
  }

  // ── sky depth ────────────────────────────────────────────────────────────

  /// Slightly deeper corners and a darker top rim: the night reads as air with
  /// depth instead of a flat gradient.
  void _paintSkyDepth(Canvas canvas, Size size, bool isDark, double maxY) {
    final deep = isDark ? SceneAccents.sky04 : SceneAccents.sky22;
    final vignetteAlpha = isDark ? 0.26 : 0.14;
    for (final center in <Offset>[
      Offset(-size.width * 0.06, -size.height * 0.02),
      Offset(size.width * 1.06, -size.height * 0.02),
    ]) {
      final radius = size.width * 0.52;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              deep.withValues(alpha: vignetteAlpha),
              deep.withValues(alpha: vignetteAlpha * 0.35),
              deep.withValues(alpha: 0.0),
            ],
            stops: const [0.0, 0.55, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
    final rim = Rect.fromLTWH(0, 0, size.width, maxY * 0.42);
    canvas.drawRect(
      rim,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            deep.withValues(alpha: isDark ? 0.18 : 0.10),
            deep.withValues(alpha: 0.0),
          ],
        ).createShader(rim),
    );
  }

  // ── nebulae ──────────────────────────────────────────────────────────────

  void _paintNebulae(Canvas canvas, Size size, bool isDark, double maxY) {
    final w = size.width;
    final h = size.height;
    final boost = isDark ? 1.18 : 1.0;
    // A broad, almost invisible dust wash that unifies the band.
    _mist(
      canvas,
      center: Offset(w * 0.48, h * 0.135),
      radiusX: w * 0.40,
      radiusY: h * 0.060,
      rotation: -0.22,
      colors: [
        SceneAccents.violet10.withValues(alpha: 0.085 * boost),
        SceneAccents.violet08.withValues(alpha: 0.040 * boost),
      ],
    );

    // Distant clouds are elongated along the band and offset from the base
    // scene's big nebulae, so they add depth instead of duplicating blobs.
    _mistCloud(
      canvas,
      center: Offset(w * 0.135, h * 0.055),
      radiusX: w * 0.135,
      radiusY: h * 0.022,
      rotation: -0.34,
      outer: SceneAccents.sky42,
      inner: SceneAccents.violet11,
      alpha: 0.062 * boost,
      maxY: maxY,
    );
    _mistCloud(
      canvas,
      center: Offset(w * 0.400, h * 0.188),
      radiusX: w * 0.150,
      radiusY: h * 0.034,
      rotation: -0.36,
      outer: SceneAccents.sky43,
      inner: SceneAccents.violet14,
      alpha: 0.096 * boost,
      maxY: maxY,
    );
    _mistCloud(
      canvas,
      center: Offset(w * 0.635, h * 0.112),
      radiusX: w * 0.135,
      radiusY: h * 0.030,
      rotation: -0.38,
      outer: SceneAccents.plum04,
      inner: SceneAccents.rose55,
      alpha: 0.088 * boost,
      maxY: maxY,
    );
    _mistCloud(
      canvas,
      center: Offset(w * 0.925, h * 0.088),
      radiusX: w * 0.100,
      radiusY: h * 0.026,
      rotation: -0.32,
      outer: SceneAccents.clay34,
      inner: SceneAccents.amber30,
      alpha: 0.075 * boost,
      maxY: maxY,
    );

    // Two faint glow pockets that suggest unresolved starlight far away.
    _mist(
      canvas,
      center: Offset(w * 0.455, h * 0.058),
      radiusX: w * 0.090,
      radiusY: h * 0.030,
      rotation: -0.18,
      colors: [
        SceneAccents.amber56.withValues(alpha: 0.12 * boost),
        SceneAccents.amber56.withValues(alpha: 0.0),
      ],
    );
    _mist(
      canvas,
      center: Offset(w * 0.640, h * 0.170),
      radiusX: w * 0.080,
      radiusY: h * 0.030,
      rotation: -0.28,
      colors: [
        SceneAccents.clay44.withValues(alpha: 0.09 * boost),
        SceneAccents.clay44.withValues(alpha: 0.0),
      ],
    );
  }

  void _mistCloud(
    Canvas canvas, {
    required Offset center,
    required double radiusX,
    required double radiusY,
    required double rotation,
    required Color outer,
    required Color inner,
    required double alpha,
    required double maxY,
  }) {
    if (center.dy - radiusY > maxY) return;
    _mist(
      canvas,
      center: center,
      radiusX: radiusX,
      radiusY: radiusY,
      rotation: rotation,
      colors: [
        outer.withValues(alpha: alpha),
        outer.withValues(alpha: alpha * 0.42),
      ],
    );
    _mist(
      canvas,
      center: center + Offset(-radiusX * 0.12, radiusY * 0.18),
      radiusX: radiusX * 0.60,
      radiusY: radiusY * 0.60,
      rotation: rotation - 0.08,
      colors: [
        inner.withValues(alpha: alpha * 0.82),
        inner.withValues(alpha: 0.0),
      ],
    );
    // A third tiny wisp breaks the oval silhouette, so the mist reads as
    // drifting dust rather than a soft circular blob.
    _mist(
      canvas,
      center: center + Offset(radiusX * 0.26, -radiusY * 0.22),
      radiusX: radiusX * 0.42,
      radiusY: radiusY * 0.46,
      rotation: rotation + 0.10,
      colors: [
        inner.withValues(alpha: alpha * 0.52),
        inner.withValues(alpha: 0.0),
      ],
    );
  }

  void _mist(
    Canvas canvas, {
    required Offset center,
    required double radiusX,
    required double radiusY,
    required double rotation,
    required List<Color> colors,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: radiusX * 2,
      height: radiusY * 2,
    );
    // Three stops make the fade read as mist; a two-stop radial gradient
    // leaves a visible oval edge on the dark sky.
    final outer = colors.first;
    final inner = colors.length > 1 ? colors[1] : Colors.transparent;
    canvas.drawOval(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            outer,
            outer.withValues(alpha: outer.a * 0.45),
            inner,
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );
    canvas.restore();
  }

  // ── star band ────────────────────────────────────────────────────────────

  /// The unresolved glow of the band: a soft warm ridge along the diagonal,
  /// offset a touch above the dust lane.
  void _paintBandHaze(Canvas canvas, Size size, bool isDark) {
    final path = Path()
      ..moveTo(-size.width * 0.05, size.height * 0.212)
      ..cubicTo(
        size.width * 0.22,
        size.height * 0.196,
        size.width * 0.47,
        size.height * 0.148,
        size.width * 0.66,
        size.height * 0.110,
      )
      ..cubicTo(
        size.width * 0.82,
        size.height * 0.078,
        size.width * 0.96,
        size.height * 0.052,
        size.width * 1.05,
        size.height * 0.040,
      );
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.height * 0.042
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * 0.020)
      ..color = SceneAccents.amber56.withValues(
        alpha: isDark ? 0.11 : 0.075,
      );
    canvas.drawPath(path, glow);
    glow
      ..strokeWidth = size.height * 0.016
      ..color = SceneAccents.amber46.withValues(alpha: isDark ? 0.07 : 0.05);
    canvas.drawPath(path, glow);
  }

  /// Dark dust lane below the bright ridge — the single most important depth
  /// cue between "flat dots" and a galaxy.
  void _paintDustLane(Canvas canvas, Size size, bool isDark) {
    final path = Path()
      ..moveTo(-size.width * 0.06, size.height * 0.244)
      ..cubicTo(
        size.width * 0.24,
        size.height * 0.228,
        size.width * 0.50,
        size.height * 0.172,
        size.width * 0.68,
        size.height * 0.134,
      )
      ..cubicTo(
        size.width * 0.84,
        size.height * 0.102,
        size.width * 0.96,
        size.height * 0.074,
        size.width * 1.06,
        size.height * 0.060,
      );
    final lane = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.height * 0.042
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * 0.021)
      ..color = SceneAccents.sky11.withValues(alpha: isDark ? 0.20 : 0.11);
    canvas.drawPath(path, lane);
    lane
      ..strokeWidth = size.height * 0.020
      ..color = SceneAccents.sky06.withValues(alpha: isDark ? 0.24 : 0.13);
    canvas.drawPath(path, lane);

    // A second, thinner rift branch makes the lane feel organic, not a stripe.
    final fork = Path()
      ..moveTo(size.width * 0.28, size.height * 0.214)
      ..cubicTo(
        size.width * 0.39,
        size.height * 0.202,
        size.width * 0.47,
        size.height * 0.192,
        size.width * 0.58,
        size.height * 0.178,
      );
    final forkPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.height * 0.014
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * 0.011)
      ..color = SceneAccents.sky11.withValues(
        alpha: isDark ? 0.16 : 0.085,
      );
    canvas.drawPath(fork, forkPaint);

    // A short side rift near the right edge keeps the lane from looking ruled.
    final sideRift = Path()
      ..moveTo(size.width * 0.700, size.height * 0.134)
      ..cubicTo(
        size.width * 0.800,
        size.height * 0.114,
        size.width * 0.900,
        size.height * 0.092,
        size.width * 0.990,
        size.height * 0.080,
      );
    forkPaint
      ..strokeWidth = size.height * 0.010
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * 0.009)
      ..color = SceneAccents.sky11.withValues(alpha: isDark ? 0.13 : 0.07);
    canvas.drawPath(sideRift, forkPaint);
  }

  // ── stars ────────────────────────────────────────────────────────────────

  static const _knots = <_StarKnot>[
    _StarKnot(0.055, 9, 0.58, 0.62),
    _StarKnot(0.265, 16, 0.84, 0.88),
    _StarKnot(0.500, 30, 1.0, 1.0),
    _StarKnot(0.715, 18, 0.86, 0.94),
    _StarKnot(0.930, 10, 0.60, 0.70),
  ];

  void _paintStarField(Canvas canvas, Size size, bool isDark, double maxY) {
    final w = size.width;
    final h = size.height;
    final scale = w / 393;
    final glow = isDark ? 1.0 : 0.92;
    final star = Paint();
    final halo = Paint();

    void paintStar(Offset position, double radius, double alpha, Color tint) {
      if (alpha <= 0.02 || position.dy > maxY) return;
      if (alpha > 0.5) {
        halo.color = tint.withValues(alpha: alpha * 0.10 * glow);
        canvas.drawCircle(position, radius * 2.9, halo);
      }
      star.color = tint.withValues(alpha: alpha * glow);
      canvas.drawCircle(position, radius, star);
    }

    Color tintFor(double roll) {
      if (roll < 0.68) return ScenePalette.starWarm;
      if (roll < 0.86) return SceneAccents.sky46;
      return SceneAccents.rose56;
    }

    for (var knotIndex = 0; knotIndex < _knots.length; knotIndex++) {
      final knot = _knots[knotIndex];
      final random = math.Random(0x570A2 + knotIndex * 131);
      final spread =
          h * (0.050 + 0.036 * math.sin(math.pi * knot.t)) * knot.spread;
      for (var i = 0; i < knot.count; i++) {
        final t = (knot.t + _gauss(random) * 0.055).clamp(0.0, 1.0);
        final base = _bandPoint(size, t);
        final position =
            base +
            Offset(
              (random.nextDouble() - 0.5) * w * 0.045,
              _gauss(random) * spread * 0.62,
            );
        final radius =
            (0.34 + math.pow(random.nextDouble(), 2.3) * 1.45) *
            scale *
            knot.size;
        paintStar(
          position,
          radius,
          0.20 + random.nextDouble() * 0.62,
          tintFor(random.nextDouble()),
        );
      }
    }

    // Wider, sparser field: keeps the band from ending in a hard edge.
    final field = math.Random(0x31A7C);
    for (var i = 0; i < 38; i++) {
      final t = field.nextDouble();
      final base = _bandPoint(size, t);
      final position =
          base +
          Offset(
            (field.nextDouble() - 0.5) * w * 0.10,
            _gauss(field) * h * (0.055 + 0.030 * math.sin(math.pi * t)),
          );
      paintStar(
        position,
        (0.28 + field.nextDouble() * 0.62) * scale,
        0.10 + field.nextDouble() * 0.34,
        tintFor(field.nextDouble()),
      );
    }
  }

  void _paintBrightStars(Canvas canvas, Size size, bool isDark, double maxY) {
    final scale = size.width / 393;
    const stars = <_BrightStar>[
      _BrightStar(0.520, 0.040, 1.0),
      _BrightStar(0.680, 0.072, 0.86),
      _BrightStar(0.955, 0.138, 0.70),
      _BrightStar(0.030, 0.168, 0.64),
      _BrightStar(0.905, 0.205, 0.74),
      _BrightStar(0.598, 0.118, 0.60),
    ];
    final boost = isDark ? 1.08 : 1.0;
    for (var i = 0; i < stars.length; i++) {
      final spec = stars[i];
      final position = Offset(size.width * spec.x, size.height * spec.y);
      if (position.dy > maxY) continue;
      final core = (1.5 + 0.9 * spec.scale) * scale;
      final haloRadius = core * (3.4 + (i.isEven ? 0.9 : 0.0));
      canvas.drawCircle(
        position,
        haloRadius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              ScenePalette.starWarm.withValues(
                alpha: (isDark ? 0.13 : 0.10) * boost,
              ),
              ScenePalette.starWarm.withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromCircle(center: position, radius: haloRadius)),
      );
      canvas.drawCircle(
        position,
        core,
        Paint()..color = ScenePalette.starWarm.withValues(alpha: 0.88),
      );
      canvas.drawCircle(
        position + Offset(-core * 0.22, -core * 0.22),
        core * 0.45,
        Paint()..color = Colors.white.withValues(alpha: 0.65),
      );
      if (i.isEven) {
        final ray = Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = math.max(0.7 * scale, 0.45)
          ..color = ScenePalette.starWarm.withValues(alpha: 0.30 * boost);
        final length = core * 2.1;
        canvas.drawLine(
          position - Offset(length, 0),
          position + Offset(length, 0),
          ray,
        );
        canvas.drawLine(
          position - Offset(0, length * 1.15),
          position + Offset(0, length * 1.15),
          ray,
        );
      }
    }
  }

  // ── four-point sparkles ──────────────────────────────────────────────────

  void _paintSparkles(Canvas canvas, Size size, bool isDark, double maxY) {
    final scale = size.width / 393;
    const sparkles = <_Sparkle>[
      _Sparkle(0.735, 0.078, 0.020, 1.0),
      _Sparkle(0.362, 0.030, 0.013, 0.78),
      _Sparkle(0.958, 0.178, 0.011, 0.66),
      _Sparkle(0.118, 0.208, 0.010, 0.60),
    ];
    final boost = isDark ? 1.0 : 0.88;
    for (final spec in sparkles) {
      final center = Offset(size.width * spec.x, size.height * spec.y);
      if (center.dy > maxY) continue;
      final length = size.width * spec.length * spec.scale * 1.35;
      final glowRadius = length * 2.6;
      canvas.drawCircle(
        center,
        glowRadius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              ScenePalette.starWarm.withValues(alpha: 0.16 * boost),
              ScenePalette.starWarm.withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: glowRadius)),
      );

      // Horizontal / vertical rays fade to nothing at their tips.
      void ray(double dx, double dy, double alpha) {
        final start = center - Offset(dx, dy);
        final end = center + Offset(dx, dy);
        final rect = Rect.fromPoints(start, end).inflate(math.max(1.0, scale));
        final paint = Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = math.max(0.85 * scale, 0.5)
          ..shader = LinearGradient(
            colors: [
              ScenePalette.starWarm.withValues(alpha: 0.0),
              ScenePalette.starWarm.withValues(alpha: alpha * boost),
              ScenePalette.starWarm.withValues(alpha: 0.0),
            ],
          ).createShader(rect);
        canvas.drawLine(start, end, paint);
      }

      ray(length, 0, 0.80);
      ray(0, length * 0.76, 0.66);
      // Short diagonal rays; solid, they only need to suggest the star cross.
      final diagonal = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = math.max(0.7 * scale, 0.4)
        ..color = ScenePalette.starWarm.withValues(alpha: 0.26 * boost);
      final d = length * 0.30;
      canvas.drawLine(center - Offset(d, d), center + Offset(d, d), diagonal);
      canvas.drawLine(center - Offset(d, -d), center + Offset(d, -d), diagonal);
      canvas.drawCircle(
        center,
        math.max(1.05 * scale, 0.7),
        Paint()..color = Colors.white.withValues(alpha: 0.85 * boost),
      );
    }
  }

  static Offset _bandPoint(Size size, double t) => Offset(
    size.width * (-0.10 + t * 1.20),
    size.height * (0.255 - t * 0.220),
  );

  /// Cheap approximately-gaussian value in ~[-1.5, 1.5] from three uniforms.
  static double _gauss(math.Random random) =>
      random.nextDouble() + random.nextDouble() + random.nextDouble() - 1.5;
}

class _StarKnot {
  const _StarKnot(this.t, this.count, this.spread, this.size);

  final double t;
  final int count;
  final double spread;
  final double size;
}

class _BrightStar {
  const _BrightStar(this.x, this.y, this.scale);

  final double x;
  final double y;
  final double scale;
}

class _Sparkle {
  const _Sparkle(this.x, this.y, this.length, this.scale);

  final double x;
  final double y;
  final double length;
  final double scale;
}

// ─────────────────────────────────────────────────────────────────────────────
// Public factories
// ─────────────────────────────────────────────────────────────────────────────

/// Accent layers for 计划笔记「秋枫手札」 — compose after the maple static scene.
///
/// The returned list is a canonicalised `const` list, so rebuilding the scene
/// widget every frame does not invalidate the cached scene painting.
List<SceneAccent> autumnMapleAccents() => const <SceneAccent>[
  AutumnMapleAccents(),
];

/// Accent layers for 我们「星河赴约」 — compose after the galaxy static scene.
///
/// The returned list is a canonicalised `const` list, so rebuilding the scene
/// widget every frame does not invalidate the cached scene painting.
List<SceneAccent> milkyWayAccents() => const <SceneAccent>[MilkyWayAccents()];

/// Paints a list of [SceneAccent]s as a [CustomPainter], so the scenes can opt
/// into the extra detail without touching the shared static painters:
///
/// ```dart
/// CustomPaint(
///   painter: SceneAccentPainter(accents: autumnMapleAccents(), isDark: isDark),
/// )
/// ```
class SceneAccentPainter extends CustomPainter {
  const SceneAccentPainter({required this.accents, required this.isDark});

  final List<SceneAccent> accents;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) =>
      paintSceneAccents(canvas, size, accents, isDark: isDark);

  @override
  bool shouldRepaint(SceneAccentPainter oldDelegate) =>
      oldDelegate.isDark != isDark || !identical(oldDelegate.accents, accents);
}

// ─────────────────────────────────────────────────────────────────────────────
// Geometry helpers
// ─────────────────────────────────────────────────────────────────────────────

Offset _pointOnCubic(_TaperedCurve curve, double t) {
  final mt = 1 - t;
  return Offset(
    mt * mt * mt * curve.p0.dx +
        3 * mt * mt * t * curve.c1.dx +
        3 * mt * t * t * curve.c2.dx +
        t * t * t * curve.p3.dx,
    mt * mt * mt * curve.p0.dy +
        3 * mt * mt * t * curve.c1.dy +
        3 * mt * t * t * curve.c2.dy +
        t * t * t * curve.p3.dy,
  );
}

Offset _tangentOnCubic(_TaperedCurve curve, double t) {
  final mt = 1 - t;
  return Offset(
    3 * mt * mt * (curve.c1.dx - curve.p0.dx) +
        6 * mt * t * (curve.c2.dx - curve.c1.dx) +
        3 * t * t * (curve.p3.dx - curve.c2.dx),
    3 * mt * mt * (curve.c1.dy - curve.p0.dy) +
        6 * mt * t * (curve.c2.dy - curve.c1.dy) +
        3 * t * t * (curve.p3.dy - curve.c2.dy),
  );
}

/// Builds a filled outline of a cubic stroke whose width tapers from
/// [startWidth] to [endWidth]. This is what keeps the new twigs looking inked
/// instead of like uniform vector lines.
Path _taperedCubic(
  _TaperedCurve curve, {
  required double startWidth,
  required double endWidth,
  int steps = 10,
}) {
  final left = <Offset>[];
  final right = <Offset>[];
  for (var i = 0; i <= steps; i++) {
    final t = i / steps;
    final point = _pointOnCubic(curve, t);
    final tangent = _tangentOnCubic(curve, t);
    final length = tangent.distance;
    final normal = length < 1e-6
        ? const Offset(0, -1)
        : Offset(-tangent.dy / length, tangent.dx / length);
    final halfWidth = (startWidth + (endWidth - startWidth) * t) / 2;
    left.add(point + normal * halfWidth);
    right.add(point - normal * halfWidth);
  }
  final path = Path()..moveTo(left.first.dx, left.first.dy);
  for (var i = 1; i < left.length; i++) {
    path.lineTo(left[i].dx, left[i].dy);
  }
  for (var i = right.length - 1; i >= 0; i--) {
    path.lineTo(right[i].dx, right[i].dy);
  }
  return path..close();
}

class _TaperedCurve {
  const _TaperedCurve(this.p0, this.c1, this.c2, this.p3);

  final Offset p0;
  final Offset c1;
  final Offset c2;
  final Offset p3;
}
