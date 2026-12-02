import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../scene_accents.dart';
import '../scene_kind.dart';
import '../scene_static_painters.dart' show SceneShapes;
import 'scene_accent.dart';

// ─────────────────────────────────────────────────────────────────────────────
// V016-E4 · rose garden / moon lake detail accents
//
// These passes are strictly additive: the Lead paints them on top of the base
// static scene (and below the animated petals / ripples / scrim), so a missing
// or quiet accent can never break a page.
//
// The layer is deliberately small in vocabulary and short on ink:
//   · 首页玫瑰花庭 — closed rose buds on the trellis corners, curling vine
//     tendrils with thorns and leaflets, veined leaf fans and two or three
//     petals come to rest at the page foot.
//   · 日历月照湖心 — a quiet chromatic moon corona, two thin cloud banks and
//     a veil across the moon's lower half, plus a distant shore (ridge, reeds)
//     and water mist at the lake horizon.
//
// Hard rules baked into this file:
//   · pure Canvas vectors — no images, assets, network, timers or packages;
//   · one static pass per accent; nothing here touches a frame budget;
//   · every pass is clipped to the four page-edge bands in [accentEdgeBands],
//     so the central reading column (middle 60% of the page) stays untouched;
//   · low saturation, low alpha, and a real dark-mode palette instead of the
//     light palette with a different opacity.
// ─────────────────────────────────────────────────────────────────────────────

// ── Page geometry ────────────────────────────────────────────────────────────

/// The page middle reserved for copy, cards and controls: the central 60% of
/// the canvas, both horizontally and vertically.
Rect accentReadingZone(Size size) {
  final left = size.width * 0.20;
  final right = size.width * 0.80;
  final top = size.height * 0.20;
  final bottom = size.height * 0.80;
  return Rect.fromLTRB(left, top, right, bottom);
}

/// The four edge bands around [accentReadingZone] — the only area an accent is
/// allowed to paint into. The bands tile the page exactly, so clipping to them
/// never introduces a seam in the middle of the canvas.
List<Rect> accentEdgeBands(Size size) {
  // Reuse the exact same expressions as [accentReadingZone], so the bands touch
  // the zone instead of overlapping it by a floating-point hair.
  final left = size.width * 0.20;
  final right = size.width * 0.80;
  final top = size.height * 0.20;
  final bottom = size.height * 0.80;
  return <Rect>[
    Rect.fromLTRB(0, 0, left, size.height),
    Rect.fromLTRB(right, 0, size.width, size.height),
    Rect.fromLTRB(left, 0, right, top),
    Rect.fromLTRB(left, bottom, right, size.height),
  ];
}

/// Clips the current canvas to [accentEdgeBands]; callers pair this with a
/// single `canvas.save()` / `canvas.restore()`.
void _clipToEdgeBands(Canvas canvas, Size size) {
  final clip = Path();
  for (final band in accentEdgeBands(size)) {
    clip.addRect(band);
  }
  canvas.clipPath(clip, doAntiAlias: true);
}

/// Mirrors the base painter's moon placement, so the corona and clouds sit on
/// the same disc. Keep in sync with `MoonLakeStaticPainter`.
@visibleForTesting
Offset moonLakeMoonCenter(Size size) =>
    Offset(size.width * 0.60, size.height * 0.048);

/// Mirrors the base painter's moon radius (see `MoonLakeStaticPainter`).
@visibleForTesting
double moonLakeMoonRadius(Size size) => (size.width * 0.070).clamp(24.0, 32.0);

// ── Factories ────────────────────────────────────────────────────────────────

/// The home page's rose-garden detail pass, in paint order.
///
/// Paint after the static rose-garden painting and before the drifting petals;
/// use either this list or the single [RoseGardenAccents] pass, never both.
List<SceneAccent> roseGardenAccents() => const <SceneAccent>[
  RoseBudClusterAccent(),
  RoseTendrilAccent(),
  RoseCornerFoliageAccent(),
];

/// The calendar page's moon-lake detail pass, in paint order.
///
/// Paint after the static moon-lake painting and before the animated ripples;
/// use either this list or the single [MoonLakeAccents] pass, never both.
List<SceneAccent> moonLakeAccents() => const <SceneAccent>[
  MoonCoronaAccent(),
  MoonCloudBandAccent(),
  MoonShoreMistAccent(),
];

/// All rose-garden details as one [SceneAccent], for callers that prefer a
/// single pass. Equivalent to painting [roseGardenAccents] in order.
class RoseGardenAccents extends SceneAccent {
  const RoseGardenAccents();

  @override
  void paint(Canvas canvas, Size size, {required bool isDark}) {
    paintSceneAccents(canvas, size, roseGardenAccents(), isDark: isDark);
  }
}

/// All moon-lake details as one [SceneAccent]. Equivalent to painting
/// [moonLakeAccents] in order.
class MoonLakeAccents extends SceneAccent {
  const MoonLakeAccents();

  @override
  void paint(Canvas canvas, Size size, {required bool isDark}) {
    paintSceneAccents(canvas, size, moonLakeAccents(), isDark: isDark);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 首页 · 玫瑰花庭 — buds
// ─────────────────────────────────────────────────────────────────────────────

/// Closed rose buds gathered in the two upper corners.
///
/// Painted in three size tiers (a thumb-sized lead bud, two supporting buds and
/// one small tip) on a cane that enters from the side, exactly as a climbing
/// rose would frame a page corner.
class RoseBudClusterAccent extends SceneAccent {
  const RoseBudClusterAccent();

  @override
  void paint(Canvas canvas, Size size, {required bool isDark}) {
    final ink = _RoseInk.of(isDark);
    final quiet = isDark ? 0.84 : 1.0;
    canvas.save();
    _clipToEdgeBands(canvas, size);
    _paintBudCorner(canvas, size, ink, quiet, mirrored: false);
    _paintBudCorner(canvas, size, ink, quiet * 0.90, mirrored: true);
    canvas.restore();
  }
}

void _paintBudCorner(
  Canvas canvas,
  Size size,
  _RoseInk ink,
  double quiet, {
  required bool mirrored,
}) {
  final w = size.width;
  final h = size.height;
  canvas.save();
  if (mirrored) {
    canvas.translate(w, 0);
    canvas.scale(-1, 1);
  }

  // The cane: grown from the side margin up into the corner.
  final cane = Path()
    ..moveTo(-w * 0.02, h * 0.200)
    ..cubicTo(w * 0.012, h * 0.158, w * 0.036, h * 0.100, w * 0.076, h * 0.062);
  canvas.drawPath(
    cane,
    _stroke(ink.line, 0.26 * quiet, math.max(0.9, w * 0.0034)),
  );

  // Short stems forking off to the two outer buds.
  canvas.drawPath(
    Path()
      ..moveTo(w * 0.048, h * 0.124)
      ..quadraticBezierTo(w * 0.036, h * 0.106, w * 0.030, h * 0.090),
    _stroke(ink.line, 0.22 * quiet, math.max(0.7, w * 0.0026)),
  );
  canvas.drawPath(
    Path()
      ..moveTo(w * 0.064, h * 0.082)
      ..quadraticBezierTo(w * 0.086, h * 0.100, w * 0.106, h * 0.128),
    _stroke(ink.line, 0.22 * quiet, math.max(0.7, w * 0.0026)),
  );

  // Leaves sit behind the buds; three sizes keep the cluster from reading flat.
  _paintRoseLeaf(
    canvas,
    base: Offset(w * 0.012, h * 0.176),
    length: w * 0.062,
    angle: 0.68,
    ink: ink,
    alpha: 0.80 * quiet,
  );
  _paintRoseLeaf(
    canvas,
    base: Offset(w * 0.053, h * 0.112),
    length: w * 0.054,
    angle: -0.62,
    ink: ink,
    alpha: 0.86 * quiet,
  );
  _paintRoseLeaf(
    canvas,
    base: Offset(w * 0.092, h * 0.088),
    length: w * 0.044,
    angle: 1.22,
    ink: ink,
    alpha: 0.74 * quiet,
  );

  // Buds, largest to smallest.
  _paintRoseBud(
    canvas,
    base: Offset(w * 0.076, h * 0.062),
    height: w * 0.090,
    tilt: 0.30,
    ink: ink,
    alpha: 0.95 * quiet,
  );
  _paintRoseBud(
    canvas,
    base: Offset(w * 0.030, h * 0.090),
    height: w * 0.062,
    tilt: -0.42,
    ink: ink,
    alpha: 0.88 * quiet,
  );
  _paintRoseBud(
    canvas,
    base: Offset(w * 0.012, h * 0.142),
    height: w * 0.046,
    tilt: -0.84,
    ink: ink,
    alpha: 0.78 * quiet,
  );
  _paintRoseBud(
    canvas,
    base: Offset(w * 0.106, h * 0.128),
    height: w * 0.040,
    tilt: 0.96,
    ink: ink,
    alpha: 0.70 * quiet,
  );

  // The quiet node where the cane forks.
  canvas.drawCircle(
    Offset(w * 0.048, h * 0.108),
    math.max(1.1, w * 0.0052),
    _fill(ink.leafShade, 0.20 * quiet),
  );
  canvas.restore();
}

// ─────────────────────────────────────────────────────────────────────────────
// 首页 · 玫瑰花庭 — tendrils
// ─────────────────────────────────────────────────────────────────────────────

/// Curling vine tendrils that extend the base trellis into the frame.
///
/// Each tendril is one stroke: a cubic cane that spirals into a tight curl at
/// the tip, with tiny thorns and one or two leaves along the open run.
class RoseTendrilAccent extends SceneAccent {
  const RoseTendrilAccent();

  @override
  void paint(Canvas canvas, Size size, {required bool isDark}) {
    final ink = _RoseInk.of(isDark);
    final w = size.width;
    final h = size.height;
    final lineAlpha = (isDark ? 0.27 : 0.23);
    final lineWidth = math.max(0.8, w * 0.0022);
    final leafAlpha = isDark ? 0.82 : 0.78;

    canvas.save();
    _clipToEdgeBands(canvas, size);

    // Upper frame: the two top corners curl inwards and stop before the copy.
    _paintTendril(
      canvas,
      ink: ink,
      start: Offset(-w * 0.020, h * 0.116),
      control1: Offset(w * 0.040, h * 0.100),
      control2: Offset(w * 0.056, h * 0.034),
      end: Offset(w * 0.100, h * 0.038),
      curlRadius: w * 0.030,
      turns: 1.35,
      direction: 1,
      color: ink.line,
      alpha: lineAlpha,
      width: lineWidth,
      leafLength: w * 0.036,
      leafAlpha: leafAlpha,
      leafSpots: const <double>[0.38, 0.70],
    );
    _paintTendril(
      canvas,
      ink: ink,
      start: Offset(w * 1.020, h * 0.108),
      control1: Offset(w * 0.960, h * 0.094),
      control2: Offset(w * 0.944, h * 0.032),
      end: Offset(w * 0.900, h * 0.040),
      curlRadius: w * 0.028,
      turns: 1.30,
      direction: -1,
      color: ink.line,
      alpha: lineAlpha,
      width: lineWidth,
      leafLength: w * 0.034,
      leafAlpha: leafAlpha,
      leafSpots: const <double>[0.40, 0.72],
    );

    // Page sides, mid height: a relaxed curl framing the reading column.
    _paintTendril(
      canvas,
      ink: ink,
      start: Offset(w * 1.020, h * 0.286),
      control1: Offset(w * 0.968, h * 0.272),
      control2: Offset(w * 0.950, h * 0.316),
      end: Offset(w * 0.924, h * 0.304),
      curlRadius: w * 0.022,
      turns: 1.15,
      direction: -1,
      color: ink.line,
      alpha: lineAlpha * 0.92,
      width: lineWidth,
      leafLength: w * 0.030,
      leafAlpha: leafAlpha * 0.9,
      leafSpots: const <double>[0.46],
    );
    _paintTendril(
      canvas,
      ink: ink,
      start: Offset(-w * 0.020, h * 0.660),
      control1: Offset(w * 0.020, h * 0.646),
      control2: Offset(w * 0.031, h * 0.702),
      end: Offset(w * 0.058, h * 0.688),
      curlRadius: w * 0.023,
      turns: 1.10,
      direction: 1,
      color: ink.line,
      alpha: lineAlpha * 0.92,
      width: lineWidth,
      leafLength: w * 0.030,
      leafAlpha: leafAlpha * 0.9,
      leafSpots: const <double>[0.48],
    );

    // Page foot: the vines trail down out of the lower corners.
    _paintTendril(
      canvas,
      ink: ink,
      start: Offset(w * 0.020, h * 1.020),
      control1: Offset(w * 0.055, h * 0.974),
      control2: Offset(w * 0.090, h * 0.996),
      end: Offset(w * 0.116, h * 0.948),
      curlRadius: w * 0.026,
      turns: 1.20,
      direction: 1,
      color: ink.line,
      alpha: lineAlpha * 0.96,
      width: lineWidth,
      leafLength: w * 0.032,
      leafAlpha: leafAlpha * 0.9,
      leafSpots: const <double>[0.42, 0.72],
    );
    _paintTendril(
      canvas,
      ink: ink,
      start: Offset(w * 0.986, h * 1.020),
      control1: Offset(w * 0.946, h * 0.972),
      control2: Offset(w * 0.906, h * 0.992),
      end: Offset(w * 0.878, h * 0.942),
      curlRadius: w * 0.026,
      turns: 1.15,
      direction: -1,
      color: ink.line,
      alpha: lineAlpha * 0.96,
      width: lineWidth,
      leafLength: w * 0.032,
      leafAlpha: leafAlpha * 0.9,
      leafSpots: const <double>[0.45, 0.74],
    );

    canvas.restore();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 首页 · 玫瑰花庭 — foliage corners
// ─────────────────────────────────────────────────────────────────────────────

/// Leaf fans over the base painters' soft foliage masses, plus the petals that
/// have come to rest along the page foot.
///
/// The base scene already grounds the bottom corners with translucent leaf
/// blobs; this pass adds the veinwork, sheen and cast shadows that turn those
/// blobs into leaves, without adding another layer of mass.
class RoseCornerFoliageAccent extends SceneAccent {
  const RoseCornerFoliageAccent();

  @override
  void paint(Canvas canvas, Size size, {required bool isDark}) {
    final ink = _RoseInk.of(isDark);
    final w = size.width;
    final h = size.height;
    final quiet = isDark ? 0.88 : 1.0;

    canvas.save();
    _clipToEdgeBands(canvas, size);

    _paintLeafFan(canvas, size, ink, quiet, mirrored: false);
    _paintLeafFan(canvas, size, ink, quiet * 0.94, mirrored: true);

    // A few loose petals rest on the ground line, each with a soft shadow.
    _paintFallenPetal(
      canvas,
      center: Offset(w * 0.126, h * 0.960),
      size: w * 0.052,
      rotation: -0.55,
      ink: ink,
      alpha: 0.86 * quiet,
    );
    _paintFallenPetal(
      canvas,
      center: Offset(w * 0.192, h * 0.986),
      size: w * 0.040,
      rotation: 0.82,
      ink: ink,
      alpha: 0.72 * quiet,
      slim: true,
    );
    _paintFallenPetal(
      canvas,
      center: Offset(w * 0.884, h * 0.968),
      size: w * 0.048,
      rotation: 2.30,
      ink: ink,
      alpha: 0.82 * quiet,
    );
    _paintFallenPetal(
      canvas,
      center: Offset(w * 0.812, h * 0.990),
      size: w * 0.036,
      rotation: -1.10,
      ink: ink,
      alpha: 0.68 * quiet,
      slim: true,
    );

    // Leaf tips continue the frame up the side margins.
    _paintRoseLeaf(
      canvas,
      base: Offset(w * 0.006, h * 0.660),
      length: w * 0.062,
      angle: 0.88,
      ink: ink,
      alpha: 0.66 * quiet,
    );
    _paintRoseLeaf(
      canvas,
      base: Offset(w * 0.004, h * 0.642),
      length: w * 0.052,
      angle: 1.12,
      ink: ink,
      alpha: 0.58 * quiet,
    );
    _paintRoseLeaf(
      canvas,
      base: Offset(w * 0.994, h * 0.526),
      length: w * 0.060,
      angle: -0.90,
      ink: ink,
      alpha: 0.64 * quiet,
    );
    _paintRoseLeaf(
      canvas,
      base: Offset(w * 0.996, h * 0.612),
      length: w * 0.050,
      angle: -1.14,
      ink: ink,
      alpha: 0.56 * quiet,
    );

    canvas.restore();
  }
}

void _paintLeafFan(
  Canvas canvas,
  Size size,
  _RoseInk ink,
  double quiet, {
  required bool mirrored,
}) {
  final w = size.width;
  final h = size.height;
  canvas.save();
  if (mirrored) {
    canvas.translate(w, 0);
    canvas.scale(-1, 1);
  }
  // Leaves radiate up and inwards from the foot of the page.
  const specs = <List<double>>[
    <double>[0.020, 0.985, 0.128, 0.95],
    <double>[0.040, 0.998, 0.118, 0.62],
    <double>[0.058, 0.990, 0.104, 0.30],
    <double>[0.030, 0.975, 0.094, 0.02],
    <double>[0.070, 1.004, 0.086, 1.28],
    <double>[0.056, 0.982, 0.074, -0.28],
  ];
  for (var i = 0; i < specs.length; i++) {
    final spec = specs[i];
    _paintRoseLeaf(
      canvas,
      base: Offset(w * spec[0], h * spec[1]),
      length: w * spec[2],
      angle: spec[3],
      ink: ink,
      alpha: (0.72 + (i % 3) * 0.06) * quiet,
    );
  }
  canvas.restore();
}

// ─────────────────────────────────────────────────────────────────────────────
// 日历 · 月照湖心 — moon corona
// ─────────────────────────────────────────────────────────────────────────────

/// A quiet chromatic corona around the moon: two hairline colour rings and
/// eight very soft halo lobes. Not a lens flare — moonlight, not a spotlight.
class MoonCoronaAccent extends SceneAccent {
  const MoonCoronaAccent();

  @override
  void paint(Canvas canvas, Size size, {required bool isDark}) {
    final ink = _MoonInk.of(isDark);
    final center = moonLakeMoonCenter(size);
    final radius = moonLakeMoonRadius(size);
    final ringWidth = math.max(0.8, size.width * 0.0022);

    canvas.save();
    _clipToEdgeBands(canvas, size);

    _paintHaloRing(
      canvas,
      center: center,
      radius: radius * 2.30,
      width: ringWidth,
      first: ink.cool,
      second: ink.warm,
      alpha: isDark ? 0.22 : 0.26,
      rotation: -0.70,
    );
    _paintHaloRing(
      canvas,
      center: center,
      radius: radius * 1.66,
      width: ringWidth * 0.85,
      first: ink.warm,
      second: ink.cool,
      alpha: isDark ? 0.17 : 0.21,
      rotation: 1.50,
    );

    // Eight soft petals of light, alternating cool and warm, arranged like a
    // diffraction corona instead of a symmetric star.
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4 + 0.24;
      final distance = radius * (1.65 + (i % 3) * 0.24);
      _paintSoftLobe(
        canvas,
        center: center + Offset(math.cos(angle), math.sin(angle)) * distance,
        width: radius * (1.70 + (i % 2) * 0.50),
        height: radius * (0.42 + (i % 3) * 0.09),
        rotation: angle,
        color: i.isEven ? ink.cool : ink.warm,
        alpha: isDark ? 0.075 : 0.058,
      );
    }

    // A breath of warm bloom just past the disc.
    final bloomRadius = radius * 1.45;
    final bloomRect = Rect.fromCircle(center: center, radius: bloomRadius);
    canvas.drawCircle(
      center,
      bloomRadius,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            ink.warm.withValues(alpha: isDark ? 0.10 : 0.12),
            ink.warm.withValues(alpha: 0),
          ],
        ).createShader(bloomRect),
    );

    canvas.restore();
  }
}

void _paintHaloRing(
  Canvas canvas, {
  required Offset center,
  required double radius,
  required double width,
  required Color first,
  required Color second,
  required double alpha,
  required double rotation,
}) {
  final rect = Rect.fromCircle(center: center, radius: radius);
  canvas.drawCircle(
    center,
    radius,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      // A hairline ring is an artefact; a blurred one is a halo. The blur is
      // in canvas pixels because the ring is drawn in page space.
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.15)
      ..shader = SweepGradient(
        transform: GradientRotation(rotation),
        colors: <Color>[
          first.withValues(alpha: 0),
          first.withValues(alpha: alpha),
          second.withValues(alpha: alpha * 0.62),
          first.withValues(alpha: 0),
          second.withValues(alpha: alpha * 0.48),
          first.withValues(alpha: 0),
        ],
        stops: const <double>[0.0, 0.16, 0.32, 0.55, 0.74, 1.0],
      ).createShader(rect),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// 日历 · 月照湖心 — clouds
// ─────────────────────────────────────────────────────────────────────────────

/// Two thin cloud banks in the upper sky plus a gossamer veil over the moon's
/// lower half. Low alpha and soft gradients keep the moon readable.
class MoonCloudBandAccent extends SceneAccent {
  const MoonCloudBandAccent();

  @override
  void paint(Canvas canvas, Size size, {required bool isDark}) {
    final ink = _MoonInk.of(isDark);
    final w = size.width;
    final h = size.height;
    final moon = moonLakeMoonCenter(size);
    final moonRadius = moonLakeMoonRadius(size);

    canvas.save();
    _clipToEdgeBands(canvas, size);

    // Left bank, below the moon's shoulder: a lit top edge, no hard ends.
    _paintCloudBand(
      canvas,
      rect: Rect.fromLTRB(-0.070 * w, 0.052 * h, 0.520 * w, 0.098 * h),
      body: isDark ? SceneAccents.sky37 : SceneAccents.amber52,
      rim: isDark ? ink.cloudEdge : ScenePalette.moonWhite,
      bodyAlpha: isDark ? 0.13 : 0.20,
      rimAlpha: isDark ? 0.11 : 0.16,
    );
    // Right bank drifting under the moon.
    _paintCloudBand(
      canvas,
      rect: Rect.fromLTRB(0.220 * w, 0.112 * h, 1.060 * w, 0.170 * h),
      body: isDark ? SceneAccents.sky35 : SceneAccents.amber43,
      rim: isDark ? ink.cloudEdge : ScenePalette.moonWhite,
      bodyAlpha: isDark ? 0.12 : 0.17,
      rimAlpha: isDark ? 0.12 : 0.15,
    );
    // The veil: a cool, almost weightless wisp crossing the moon's lower half.
    _paintCloudBand(
      canvas,
      rect: Rect.fromLTRB(0.300 * w, 0.050 * h, 0.960 * w, 0.086 * h),
      body: isDark ? SceneAccents.sky34 : SceneAccents.neutral15,
      rim: ink.warm,
      bodyAlpha: isDark ? 0.10 : 0.11,
      rimAlpha: isDark ? 0.09 : 0.10,
    );

    // Moonlight pooling on the top of the lower bank.
    _paintSoftLobe(
      canvas,
      center: Offset(moon.dx, h * 0.116),
      width: moonRadius * 3.2,
      height: moonRadius * 0.62,
      rotation: 0,
      color: isDark ? ink.warm : ScenePalette.moonGlow,
      alpha: isDark ? 0.10 : 0.13,
    );

    canvas.restore();
  }
}

void _paintCloudBand(
  Canvas canvas, {
  required Rect rect,
  required Color body,
  required Color rim,
  required double bodyAlpha,
  required double rimAlpha,
}) {
  final unit = Matrix4.identity()
    ..translateByDouble(rect.left, rect.top, 0, 1)
    ..scaleByDouble(rect.width, rect.height, 1, 1);
  final outline = _cloudOutline().transform(unit.storage);

  // The body: a horizontal gradient fades both ends, a small blur softens the
  // lobed silhouette so the bank never ends on a vector edge.
  canvas.drawPath(
    outline,
    Paint()
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        math.max(1.2, rect.height * 0.26),
      )
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: <Color>[
          body.withValues(alpha: 0),
          body.withValues(alpha: bodyAlpha),
          body.withValues(alpha: bodyAlpha * 0.92),
          body.withValues(alpha: 0),
        ],
        stops: const <double>[0.0, 0.18, 0.82, 1.0],
      ).createShader(rect),
  );

  // A cooler moonlit edge along the top of the bank.
  canvas.drawPath(
    outline,
    Paint()
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        math.max(0.9, rect.height * 0.14),
      )
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.center,
        colors: <Color>[
          rim.withValues(alpha: rimAlpha),
          rim.withValues(alpha: 0),
        ],
      ).createShader(rect),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// 日历 · 月照湖心 — shore and mist
// ─────────────────────────────────────────────────────────────────────────────

/// A distant shore at the lake horizon: a hazy far ridge, a darker near bank
/// with a few reeds, horizon mist and three or four water glints — only in the
/// page's side margins, where the calendar cards do not sit.
class MoonShoreMistAccent extends SceneAccent {
  const MoonShoreMistAccent();

  @override
  void paint(Canvas canvas, Size size, {required bool isDark}) {
    final ink = _MoonInk.of(isDark);
    final w = size.width;
    final h = size.height;

    canvas.save();
    _clipToEdgeBands(canvas, size);

    _paintShore(canvas, size, ink, isDark, mirrored: false);
    _paintShore(canvas, size, ink, isDark, mirrored: true);

    // Horizon mist, kept inside the side margins so no seam is ever clipped.
    final mistAlpha = isDark ? 0.10 : 0.16;
    _paintSoftLobe(
      canvas,
      center: Offset(w * 0.020, h * 0.548),
      width: w * 0.360,
      height: h * 0.056,
      rotation: 0,
      color: ink.mist,
      alpha: mistAlpha,
    );
    _paintSoftLobe(
      canvas,
      center: Offset(w * 0.100, h * 0.666),
      width: w * 0.200,
      height: h * 0.036,
      rotation: 0,
      color: ink.mist,
      alpha: mistAlpha * 0.88,
    );
    _paintSoftLobe(
      canvas,
      center: Offset(w * 0.980, h * 0.552),
      width: w * 0.360,
      height: h * 0.052,
      rotation: 0,
      color: ink.mist,
      alpha: mistAlpha * 0.96,
    );
    _paintSoftLobe(
      canvas,
      center: Offset(w * 0.900, h * 0.570),
      width: w * 0.200,
      height: h * 0.034,
      rotation: 0,
      color: ink.mist,
      alpha: mistAlpha * 0.84,
    );
    // Faint vapour drifting along the lower page edges.
    _paintSoftLobe(
      canvas,
      center: Offset(-w * 0.005, h * 0.720),
      width: w * 0.400,
      height: h * 0.120,
      rotation: -0.05,
      color: ink.mist,
      alpha: mistAlpha * 0.52,
    );
    _paintSoftLobe(
      canvas,
      center: Offset(w * 1.005, h * 0.760),
      width: w * 0.400,
      height: h * 0.110,
      rotation: 0.05,
      color: ink.mist,
      alpha: mistAlpha * 0.48,
    );

    _paintWaterGlints(canvas, size, ink, isDark);

    canvas.restore();
  }
}

void _paintShore(
  Canvas canvas,
  Size size,
  _MoonInk ink,
  bool isDark, {
  required bool mirrored,
}) {
  final w = size.width;
  final h = size.height;
  final lakeTop = h * 0.660;

  canvas.save();
  if (mirrored) {
    canvas.translate(w, 0);
    canvas.scale(-1, 1);
  }

  // Far ridge: low, hazy, a shade cooler than the sky. It tapers back into the
  // water before the edge band ends, so clipping never leaves a vertical seam.
  final far = Path()
    ..moveTo(-w * 0.020, lakeTop + h * 0.034)
    ..lineTo(-w * 0.020, lakeTop - h * 0.004)
    ..cubicTo(
      w * 0.045,
      lakeTop - h * 0.019,
      w * 0.105,
      lakeTop - h * 0.021,
      w * 0.150,
      lakeTop - h * 0.012,
    )
    ..cubicTo(
      w * 0.176,
      lakeTop - h * 0.007,
      w * 0.192,
      lakeTop + h * 0.002,
      w * 0.198,
      lakeTop + h * 0.034,
    )
    ..close();
  canvas.drawPath(far, _fill(ink.ridgeFar, isDark ? 0.34 : 0.20));

  // Near bank: closer and darker, with a slight lift where the reeds grow.
  final near = Path()
    ..moveTo(-w * 0.020, lakeTop + h * 0.012)
    ..cubicTo(
      w * 0.030,
      lakeTop + h * 0.004,
      w * 0.070,
      lakeTop + h * 0.006,
      w * 0.098,
      lakeTop + h * 0.015,
    )
    ..cubicTo(
      w * 0.118,
      lakeTop + h * 0.021,
      w * 0.135,
      lakeTop + h * 0.027,
      w * 0.146,
      lakeTop + h * 0.036,
    )
    ..lineTo(w * 0.146, lakeTop + h * 0.058)
    ..lineTo(-w * 0.020, lakeTop + h * 0.058)
    ..close();
  canvas.drawPath(near, _fill(ink.ridgeNear, isDark ? 0.48 : 0.26));

  // Reeds: a handful of pale curved blades, tall enough to read as a shore.
  const reeds = <List<double>>[
    <double>[0.016, 0.072, 0.012],
    <double>[0.030, 0.050, -0.008],
    <double>[0.044, 0.062, 0.014],
    <double>[0.057, 0.042, -0.006],
    <double>[0.070, 0.056, 0.011],
    <double>[0.084, 0.038, -0.010],
    <double>[0.098, 0.050, 0.009],
    <double>[0.112, 0.033, -0.007],
  ];
  final reedPaint = _stroke(
    ink.ridgeNear,
    isDark ? 0.52 : 0.30,
    math.max(0.7, w * 0.0018),
  );
  for (final reed in reeds) {
    final root = Offset(w * reed[0], lakeTop + h * 0.020);
    final tip = Offset(
      w * (reed[0] + reed[2]),
      lakeTop + h * 0.020 - h * reed[1],
    );
    final bend = Offset(
      w * (reed[0] + reed[2] * 0.25),
      lakeTop + h * 0.020 - h * reed[1] * 0.55,
    );
    canvas.drawPath(
      Path()
        ..moveTo(root.dx, root.dy)
        ..quadraticBezierTo(bend.dx, bend.dy, tip.dx, tip.dy),
      reedPaint,
    );
  }

  canvas.restore();
}

void _paintWaterGlints(Canvas canvas, Size size, _MoonInk ink, bool isDark) {
  final w = size.width;
  final h = size.height;
  final alpha = isDark ? 0.20 : 0.34;
  final glints = <List<double>>[
    <double>[0.020, 0.618, 0.068, 1.6],
    <double>[0.076, 0.642, 0.044, 1.2],
    <double>[0.014, 0.668, 0.052, 1.3],
    <double>[0.936, 0.614, 0.062, 1.5],
    <double>[0.900, 0.640, 0.048, 1.2],
    <double>[0.952, 0.672, 0.040, 1.1],
  ];
  for (final glint in glints) {
    final start = Offset(glint[0] * w, glint[1] * h);
    final end = start + Offset(glint[2] * w, 0);
    canvas.drawLine(
      start,
      end,
      Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = glint[3]
        ..shader = LinearGradient(
          colors: <Color>[
            ink.glint.withValues(alpha: 0),
            ink.glint.withValues(alpha: alpha),
            ink.glint.withValues(alpha: 0),
          ],
          stops: const <double>[0.0, 0.45, 1.0],
        ).createShader(Rect.fromPoints(start, end)),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Palettes
// ─────────────────────────────────────────────────────────────────────────────

/// Rose-shop ink for the garden details: brand rose, a muted sage leaf and warm
/// champagne light. Dark mode is a dusk garden, not the light palette dimmed.
class _RoseInk {
  const _RoseInk({
    required this.line,
    required this.leaf,
    required this.leafShade,
    required this.leafSheen,
    required this.petalLight,
    required this.petalMid,
    required this.petalDeep,
    required this.sheen,
    required this.shadow,
  });

  final Color line;
  final Color leaf;
  final Color leafShade;
  final Color leafSheen;
  final Color petalLight;
  final Color petalMid;
  final Color petalDeep;
  final Color sheen;
  final Color shadow;

  static _RoseInk of(bool isDark) => isDark ? dark : light;

  static const light = _RoseInk(
    line: ScenePalette.roseInkVignette,
    leaf: AppTheme.sage,
    leafShade: ScenePalette.roseInkVignette,
    leafSheen: ScenePalette.roseChampagne,
    petalLight: ScenePalette.roseSoft,
    petalMid: ScenePalette.roseMid,
    petalDeep: ScenePalette.roseInkVignette,
    sheen: SceneAccents.amber59,
    shadow: ScenePalette.roseInkVignette,
  );

  static const dark = _RoseInk(
    line: AppTheme.champagne,
    leaf: SceneAccents.neutral11,
    leafShade: AppTheme.deepNight,
    leafSheen: AppTheme.goldSoft,
    petalLight: SceneAccents.rose35,
    petalMid: SceneAccents.rose43,
    petalDeep: SceneAccents.rose03,
    sheen: AppTheme.warmWhite90,
    shadow: AppTheme.deepNight,
  );
}

/// Moon-lake ink for the calendar details: moon white, lilac night and the
/// blue-grey lake. Dark mode keeps the same hue family, deeper and cooler.
class _MoonInk {
  const _MoonInk({
    required this.warm,
    required this.cool,
    required this.cloudEdge,
    required this.ridgeFar,
    required this.ridgeNear,
    required this.mist,
    required this.glint,
  });

  final Color warm;
  final Color cool;
  final Color cloudEdge;
  final Color ridgeFar;
  final Color ridgeNear;
  final Color mist;
  final Color glint;

  static _MoonInk of(bool isDark) => isDark ? dark : light;

  static const light = _MoonInk(
    warm: ScenePalette.moonGlow,
    cool: ScenePalette.lilac,
    cloudEdge: ScenePalette.moonWhite,
    ridgeFar: SceneAccents.sky40,
    ridgeNear: SceneAccents.sky38,
    mist: SceneAccents.amber38,
    glint: ScenePalette.moonWhite,
  );

  static const dark = _MoonInk(
    warm: SceneAccents.amber24,
    cool: SceneAccents.lilac04,
    cloudEdge: SceneAccents.amber33,
    ridgeFar: SceneAccents.sky32,
    ridgeNear: SceneAccents.sky08,
    mist: SceneAccents.neutral13,
    glint: SceneAccents.amber53,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Rose drawing helpers
// ─────────────────────────────────────────────────────────────────────────────

/// Paints a closed rose bud with its base at [base], growing up [height] pixels
/// before being tilted by [tilt] radians.
void _paintRoseBud(
  Canvas canvas, {
  required Offset base,
  required double height,
  required double tilt,
  required _RoseInk ink,
  required double alpha,
}) {
  final width = height * 0.88;
  final matrix = Matrix4.identity()
    ..translateByDouble(base.dx, base.dy, 0, 1)
    ..rotateZ(tilt)
    ..translateByDouble(-width * 0.5, -height, 0, 1)
    ..scaleByDouble(width, height, 1, 1);

  final outer = _roseBudOutline().transform(matrix.storage);
  final bounds = outer.getBounds();

  // A quiet cast shadow gives the bud its roundness.
  canvas.drawPath(
    outer.shift(Offset(height * 0.05, height * 0.06)),
    _fill(ink.shadow, 0.08 * alpha),
  );

  // Outer cup.
  canvas.drawPath(
    outer,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          ink.petalLight.withValues(alpha: 0.26 * alpha),
          ink.petalMid.withValues(alpha: 0.20 * alpha),
          ink.petalDeep.withValues(alpha: 0.14 * alpha),
        ],
        stops: const <double>[0.0, 0.55, 1.0],
      ).createShader(bounds),
  );

  // The front petal fold: what makes it read as a rose and not a teardrop.
  canvas.drawPath(
    _roseBudFold().transform(matrix.storage),
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          ink.petalMid.withValues(alpha: 0.17 * alpha),
          ink.petalDeep.withValues(alpha: 0.22 * alpha),
        ],
      ).createShader(bounds),
  );

  // The rolled heart of the bud, as a single spiral stroke.
  canvas.drawPath(
    _roseBudSpiral().transform(matrix.storage),
    _stroke(ink.petalDeep, 0.34 * alpha, math.max(0.55, height * 0.024)),
  );

  // A sliver of light down the left curl.
  canvas.drawPath(
    (Path()..addOval(
          Rect.fromCenter(
            center: const Offset(0.40, 0.30),
            width: 0.15,
            height: 0.34,
          ),
        ))
        .transform(matrix.storage),
    _fill(ink.sheen, 0.14 * alpha),
  );

  // Sepals hugging the base of the cup.
  final sepalPaint = _stroke(
    ink.leafShade,
    0.30 * alpha,
    math.max(0.55, height * 0.020),
  );
  for (final sepal in _roseBudSepals()) {
    canvas.drawPath(sepal.transform(matrix.storage), sepalPaint);
  }

  // A short stem dropping into the cluster cane.
  final down = Offset(-math.sin(tilt), math.cos(tilt));
  canvas.drawLine(
    base,
    base + down * (height * 0.32),
    _stroke(ink.line, 0.30 * alpha, math.max(0.65, height * 0.036)),
  );
}

/// Paints an ovate, softly serrated rose leaf.
///
/// [base] is where the leaf joins the stem, [length] its length in pixels and
/// [angle] its rotation (0 points up, positive turns clockwise).
void _paintRoseLeaf(
  Canvas canvas, {
  required Offset base,
  required double length,
  required double angle,
  required _RoseInk ink,
  required double alpha,
  bool withShadow = true,
  bool withVeins = true,
}) {
  final width = length * 0.64;
  final matrix = Matrix4.identity()
    ..translateByDouble(base.dx, base.dy, 0, 1)
    ..rotateZ(angle)
    ..translateByDouble(-width * 0.5, -length, 0, 1)
    ..scaleByDouble(width, length, 1, 1);
  final leaf = _roseLeafOutline().transform(matrix.storage);
  final bounds = leaf.getBounds();

  if (withShadow) {
    canvas.drawPath(
      leaf.shift(Offset(length * 0.05, length * 0.06)),
      _fill(ink.shadow, 0.08 * alpha),
    );
  }

  canvas.drawPath(
    leaf,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          ink.leaf.withValues(alpha: 0.22 * alpha),
          ink.leaf.withValues(alpha: 0.14 * alpha),
          ink.leafShade.withValues(alpha: 0.10 * alpha),
        ],
        stops: const <double>[0.0, 0.55, 1.0],
      ).createShader(bounds),
  );

  if (withVeins) {
    final hairline = math.max(0.45, length * 0.016);
    canvas.drawPath(
      _roseLeafMidrib().transform(matrix.storage),
      _stroke(ink.leafSheen, 0.30 * alpha, hairline),
    );
    final sidePaint = _stroke(ink.leafSheen, 0.20 * alpha, hairline * 0.72);
    for (final vein in _roseLeafSideVeins()) {
      canvas.drawPath(vein.transform(matrix.storage), sidePaint);
    }
    // A little sheen catching the upper edge.
    canvas.drawPath(
      (Path()..addOval(
            Rect.fromCenter(
              center: const Offset(0.60, 0.30),
              width: 0.26,
              height: 0.10,
            ),
          ))
          .transform(matrix.storage),
      _fill(ink.sheen, 0.13 * alpha),
    );
  }

  // Petiole.
  final down = Offset(-math.sin(angle), math.cos(angle));
  canvas.drawLine(
    base,
    base + down * (length * 0.09),
    _stroke(ink.line, 0.20 * alpha, math.max(0.5, length * 0.018)),
  );
}

/// Paints a petal that has come to rest on the ground.
void _paintFallenPetal(
  Canvas canvas, {
  required Offset center,
  required double size,
  required double rotation,
  required _RoseInk ink,
  required double alpha,
  bool slim = false,
}) {
  // Soft contact shadow first.
  canvas.drawOval(
    Rect.fromCenter(
      center: center + Offset(size * 0.10, size * 0.30),
      width: size * 0.96,
      height: size * 0.20,
    ),
    Paint()
      ..color = ink.shadow.withValues(alpha: 0.10 * alpha)
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        math.max(1.0, size * 0.16),
      ),
  );

  final matrix = Matrix4.identity()
    ..translateByDouble(center.dx, center.dy, 0, 1)
    ..rotateZ(rotation)
    ..scaleByDouble(size, size, 1, 1)
    ..translateByDouble(-0.5, -0.5, 0, 1);
  final petal = (slim ? SceneShapes.slimPetal() : SceneShapes.rosePetal())
      .transform(matrix.storage);
  final bounds = petal.getBounds();

  canvas.drawPath(
    petal,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          ink.petalLight.withValues(alpha: 0.24 * alpha),
          ink.petalMid.withValues(alpha: 0.19 * alpha),
          ink.petalDeep.withValues(alpha: 0.14 * alpha),
        ],
        stops: const <double>[0.0, 0.55, 1.0],
      ).createShader(bounds),
  );
  canvas.drawPath(
    petal,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.45, size * 0.012)
      ..color = ink.petalDeep.withValues(alpha: 0.16 * alpha),
  );
  // One vein and a highlight so it is a petal, not a pink blob.
  canvas.drawPath(
    (Path()
          ..moveTo(0.50, 0.86)
          ..quadraticBezierTo(0.43, 0.55, 0.50, 0.16))
        .transform(matrix.storage),
    _stroke(ink.sheen, 0.28 * alpha, math.max(0.45, size * 0.018)),
  );
  canvas.drawPath(
    (Path()..addOval(
          Rect.fromCenter(
            center: const Offset(0.62, 0.46),
            width: 0.28,
            height: 0.14,
          ),
        ))
        .transform(matrix.storage),
    _fill(ink.sheen, 0.14 * alpha),
  );
}

/// Paints one curling tendril: a cubic cane that spirals at the tip, with
/// thorns and leaves along the open run.
void _paintTendril(
  Canvas canvas, {
  required _RoseInk ink,
  required Offset start,
  required Offset control1,
  required Offset control2,
  required Offset end,
  required double curlRadius,
  required double turns,
  required int direction,
  required Color color,
  required double alpha,
  required double width,
  required double leafLength,
  required double leafAlpha,
  required List<double> leafSpots,
}) {
  final tangent = _tangentOnCubic(start, control1, control2, end, 1.0);
  final phi0 = math.atan2(-tangent.dx * direction, tangent.dy * direction);
  final center = end - Offset(math.cos(phi0), math.sin(phi0)) * curlRadius;

  final path = Path()
    ..moveTo(start.dx, start.dy)
    ..cubicTo(
      control1.dx,
      control1.dy,
      control2.dx,
      control2.dy,
      end.dx,
      end.dy,
    );
  const steps = 26;
  var angle = phi0;
  for (var i = 1; i <= steps; i++) {
    final t = i / steps;
    angle += direction * (2 * math.pi * turns / steps);
    final radius = curlRadius * (1.0 - 0.90 * t);
    final point = center + Offset(math.cos(angle), math.sin(angle)) * radius;
    path.lineTo(point.dx, point.dy);
  }
  canvas.drawPath(path, _stroke(color, alpha, width));

  // A few thorns on the open run.
  final thornPaint = _fill(ink.line, alpha * 0.82);
  for (final t in const <double>[0.30, 0.56, 0.82]) {
    final point = _pointOnCubic(start, control1, control2, end, t);
    final tangentAt = _tangentOnCubic(start, control1, control2, end, t);
    final side = t == 0.56 ? -1.0 : 1.0;
    final normal = Offset(-tangentAt.dy, tangentAt.dx) * side;
    final baseA = point - tangentAt * (width * 1.3);
    final baseB = point + tangentAt * (width * 1.3);
    final tip = point + normal * (width * 3.4);
    canvas.drawPath(
      Path()
        ..moveTo(baseA.dx, baseA.dy)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(baseB.dx, baseB.dy)
        ..close(),
      thornPaint,
    );
  }

  // Leaves fanning off the cane.
  for (var i = 0; i < leafSpots.length; i++) {
    final t = leafSpots[i];
    final point = _pointOnCubic(start, control1, control2, end, t);
    final tangentAt = _tangentOnCubic(start, control1, control2, end, t);
    final stemAngle = math.atan2(tangentAt.dy, tangentAt.dx);
    final side = i.isEven ? 1.0 : -1.0;
    _paintRoseLeaf(
      canvas,
      base: point,
      length: leafLength * (i.isEven ? 1.0 : 0.86),
      angle: stemAngle + math.pi / 2 + side * (math.pi / 2 + 0.24),
      ink: ink,
      alpha: leafAlpha,
      withShadow: false,
      withVeins: i == 0,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Rose paths (unit box, 0..1)
// ─────────────────────────────────────────────────────────────────────────────

Path _roseBudOutline() => Path()
  ..moveTo(0.50, 0.01)
  ..cubicTo(0.63, 0.02, 0.76, 0.14, 0.78, 0.30)
  ..cubicTo(0.80, 0.46, 0.75, 0.62, 0.66, 0.74)
  ..cubicTo(0.61, 0.84, 0.56, 0.94, 0.50, 1.00)
  ..cubicTo(0.42, 0.94, 0.34, 0.84, 0.31, 0.72)
  ..cubicTo(0.24, 0.58, 0.22, 0.42, 0.26, 0.28)
  ..cubicTo(0.30, 0.13, 0.38, 0.02, 0.50, 0.01)
  ..close();

Path _roseBudFold() => Path()
  ..moveTo(0.52, 0.05)
  ..cubicTo(0.67, 0.10, 0.77, 0.30, 0.74, 0.47)
  ..cubicTo(0.71, 0.63, 0.63, 0.79, 0.53, 0.89)
  ..cubicTo(0.59, 0.71, 0.61, 0.52, 0.57, 0.36)
  ..cubicTo(0.55, 0.23, 0.53, 0.13, 0.52, 0.05)
  ..close();

Path _roseBudSpiral() => Path()
  ..moveTo(0.50, 0.20)
  ..cubicTo(0.60, 0.26, 0.61, 0.40, 0.52, 0.47)
  ..cubicTo(0.45, 0.53, 0.45, 0.63, 0.51, 0.69);

List<Path> _roseBudSepals() => <Path>[
  Path()
    ..moveTo(0.50, 0.99)
    ..quadraticBezierTo(0.36, 0.86, 0.29, 0.60),
  Path()
    ..moveTo(0.50, 0.99)
    ..quadraticBezierTo(0.50, 0.80, 0.50, 0.55),
  Path()
    ..moveTo(0.50, 0.99)
    ..quadraticBezierTo(0.64, 0.86, 0.72, 0.63),
];

Path _roseLeafOutline() => Path()
  ..moveTo(0.50, 0.00)
  ..cubicTo(0.66, 0.08, 0.78, 0.22, 0.74, 0.36)
  ..quadraticBezierTo(0.72, 0.44, 0.78, 0.50)
  ..cubicTo(0.74, 0.66, 0.64, 0.82, 0.50, 0.96)
  ..cubicTo(0.36, 0.82, 0.26, 0.66, 0.22, 0.50)
  ..quadraticBezierTo(0.28, 0.44, 0.26, 0.36)
  ..cubicTo(0.22, 0.22, 0.34, 0.08, 0.50, 0.00)
  ..close();

Path _roseLeafMidrib() => Path()
  ..moveTo(0.50, 0.94)
  ..quadraticBezierTo(0.47, 0.55, 0.50, 0.10);

List<Path> _roseLeafSideVeins() => <Path>[
  Path()
    ..moveTo(0.50, 0.72)
    ..quadraticBezierTo(0.40, 0.64, 0.32, 0.56),
  Path()
    ..moveTo(0.50, 0.55)
    ..quadraticBezierTo(0.40, 0.48, 0.31, 0.41),
  Path()
    ..moveTo(0.50, 0.38)
    ..quadraticBezierTo(0.41, 0.31, 0.35, 0.24),
  Path()
    ..moveTo(0.50, 0.72)
    ..quadraticBezierTo(0.60, 0.64, 0.68, 0.56),
  Path()
    ..moveTo(0.50, 0.55)
    ..quadraticBezierTo(0.60, 0.48, 0.69, 0.41),
  Path()
    ..moveTo(0.50, 0.38)
    ..quadraticBezierTo(0.59, 0.31, 0.65, 0.24),
];

// ─────────────────────────────────────────────────────────────────────────────
// Moon / cloud paths (unit box, 0..1)
// ─────────────────────────────────────────────────────────────────────────────

/// A lobed thin-cloud silhouette: three soft puffs on top, a flatter base.
Path _cloudOutline() => Path()
  ..moveTo(0.00, 0.62)
  ..cubicTo(0.04, 0.34, 0.12, 0.22, 0.22, 0.34)
  ..cubicTo(0.27, 0.12, 0.38, 0.08, 0.46, 0.26)
  ..cubicTo(0.53, 0.06, 0.66, 0.10, 0.68, 0.32)
  ..cubicTo(0.79, 0.18, 0.89, 0.28, 0.90, 0.46)
  ..cubicTo(0.97, 0.42, 1.00, 0.50, 1.00, 0.58)
  ..lineTo(1.00, 0.66)
  ..cubicTo(0.86, 0.82, 0.70, 0.76, 0.56, 0.80)
  ..cubicTo(0.40, 0.84, 0.24, 0.80, 0.12, 0.84)
  ..cubicTo(0.05, 0.86, 0.01, 0.78, 0.00, 0.62)
  ..close();

// ─────────────────────────────────────────────────────────────────────────────
// Shared paint helpers
// ─────────────────────────────────────────────────────────────────────────────

Paint _stroke(Color color, double alpha, double width) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeWidth = width
  ..color = color.withValues(alpha: alpha);

Paint _fill(Color color, double alpha) =>
    Paint()..color = color.withValues(alpha: alpha);

/// A soft elliptical wash that fades to nothing at its edge.
void _paintSoftLobe(
  Canvas canvas, {
  required Offset center,
  required double width,
  required double height,
  required double rotation,
  required Color color,
  required double alpha,
}) {
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.rotate(rotation);
  final rect = Rect.fromCenter(
    center: Offset.zero,
    width: width,
    height: height,
  );
  canvas.drawOval(
    rect,
    Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          color.withValues(alpha: alpha),
          color.withValues(alpha: 0),
        ],
      ).createShader(rect),
  );
  canvas.restore();
}

Offset _pointOnCubic(Offset p0, Offset p1, Offset p2, Offset p3, double t) {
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

Offset _tangentOnCubic(Offset p0, Offset p1, Offset p2, Offset p3, double t) {
  final mt = 1 - t;
  final dx =
      3 * mt * mt * (p1.dx - p0.dx) +
      6 * mt * t * (p2.dx - p1.dx) +
      3 * t * t * (p3.dx - p2.dx);
  final dy =
      3 * mt * mt * (p1.dy - p0.dy) +
      6 * mt * t * (p2.dy - p1.dy) +
      3 * t * t * (p3.dy - p2.dy);
  final length = math.sqrt(dx * dx + dy * dy);
  if (length < 0.0001) return const Offset(0, -1);
  return Offset(dx / length, dy / length);
}
