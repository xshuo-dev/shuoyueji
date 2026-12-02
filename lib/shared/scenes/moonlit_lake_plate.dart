import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/app_theme.dart';

/// 「月湖听风 · Moonlit Lake」— an original, fully procedural night plate for
/// the calendar scene.
///
/// The art is painted in normalised fractions so one 1080x2400 render serves
/// every device: a deep indigo-lavender sky, a large textured moon with a soft
/// halo resting on a far mist-blue ridge, a mid lavender-grey ridge and a dusky
/// near shore with pine silhouettes, thin mist bands between the layers, and a
/// calm lake carrying a broken vertical moonlight reflection plus fine
/// horizontal ripples. The old photographic plate
/// (`assets/scenes/calendar_moon_lake.webp`) is kept untouched for rollback.
///
/// Geometry contract (keep in sync with the animated overlay in
/// `RasterMoonWaterPainter` as mounted by `DreamySceneBackdrop`):
///  - moon centre  (0.70w, 0.085h), radius 0.086w
///  - water line    0.600h
///  - reflection fades out by ~0.92h
class MoonlitLakePlatePainter extends CustomPainter {
  MoonlitLakePlatePainter({required this.isDark});

  final bool isDark;

  static const double moonXF = 0.63;
  static const double moonYF = 0.085;
  static const double moonRadiusF = 0.086;
  static const double waterLineF = 0.600;

  @override
  void paint(Canvas canvas, Size size) {
    _paintSky(canvas, size);
    _paintStars(canvas, size);
    _paintClouds(canvas, size);
    _paintMoonHalo(canvas, size);
    _paintMoonDisc(canvas, size);
    _paintFarRidge(canvas, size);
    _paintMistBand(canvas, size, 0.335, 0.075, 0.24);
    _paintMidRidge(canvas, size);
    _paintMistBand(canvas, size, 0.470, 0.055, 0.55);
    _paintMidForeRidge(canvas, size);
    _paintMistBand(canvas, size, 0.505, 0.065, 0.66);
    _paintMistBand(canvas, size, 0.585, 0.030, 0.50);
    _paintNearShore(canvas, size);
    _paintLake(canvas, size);
    _paintHorizonGlow(canvas, size);
    _paintMountainReflections(canvas, size);
    _paintMoonReflectionColumn(canvas, size);
    _paintFineRipples(canvas, size);
    _paintMoonReflectionDashes(canvas, size);
    _paintBottomFade(canvas, size);
  }

  // ── sky ─────────────────────────────────────────────────────────────────

  void _paintSky(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [
                  Color(
                    0xFF0B1029,
                  ), // matches SceneConfig.moonLake.topPlateDark
                  Color(0xFF161A38),
                  Color(0xFF1D1F42),
                  Color(0xFF2A2547),
                ]
              : const [
                  Color(0xFF2D2854), // matches topPlateLight
                  Color(0xFF4A4470),
                  Color(0xFF5E5480),
                  Color(0xFF6E5F82),
                ],
          stops: const [0.0, 0.34, 0.62, 1.0],
        ).createShader(rect),
    );
    // A wide luminous patch so the sky glows around the moon instead of
    // reading as a flat gradient.
    final moonPatch = Rect.fromCircle(
      center: _moonCenter(size),
      radius: size.width * 0.34,
    );
    canvas.drawCircle(
      _moonCenter(size),
      size.width * 0.34,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFF4E3C2).withValues(alpha: isDark ? 0.045 : 0.060),
            Colors.transparent,
          ],
        ).createShader(moonPatch),
    );
  }

  /// Moonlit cloud banks: soft stacked lobes with a faint lit upper edge,
  /// plus one wispy streak crossing just below the moon.
  void _paintClouds(Canvas canvas, Size size) {
    final random = math.Random(770311);
    final paint = Paint();

    void cloudBank(double x, double y, double w, double h, double alpha) {
      // Two stacked lobes per bank, the upper one slightly lighter (catches
      // moonlight from above).
      final body = Rect.fromCenter(center: Offset(x, y), width: w, height: h);
      paint.shader = RadialGradient(
        colors: [
          const Color(0xFFC9C4E0).withValues(alpha: alpha),
          Colors.transparent,
        ],
      ).createShader(body);
      canvas.drawOval(body, paint);
      final lit = Rect.fromCenter(
        center: Offset(x - w * 0.06, y - h * 0.28),
        width: w * 0.72,
        height: h * 0.52,
      );
      paint.shader = RadialGradient(
        colors: [
          const Color(0xFFEDE8F6).withValues(alpha: alpha * 0.75),
          Colors.transparent,
        ],
      ).createShader(lit);
      canvas.drawOval(lit, paint);
    }

    cloudBank(
      size.width * 0.24,
      size.height * 0.075,
      size.width * 0.46,
      size.height * 0.030,
      isDark ? 0.050 : 0.075,
    );
    cloudBank(
      size.width * 0.78,
      size.height * 0.115,
      size.width * 0.40,
      size.height * 0.026,
      isDark ? 0.045 : 0.068,
    );
    cloudBank(
      size.width * 0.42,
      size.height * 0.205,
      size.width * 0.52,
      size.height * 0.024,
      isDark ? 0.048 : 0.070,
    );
    // Wispy streak drifting past the moon's lower edge.
    cloudBank(
      size.width * 0.60,
      size.height * 0.168,
      size.width * 0.34,
      size.height * 0.012,
      isDark ? 0.060 : 0.085,
    );
    // A couple of tiny far cloud flecks for texture.
    for (var i = 0; i < 3; i++) {
      cloudBank(
        size.width * (0.08 + 0.84 * random.nextDouble()),
        size.height * (0.05 + 0.20 * random.nextDouble()),
        size.width * (0.10 + 0.10 * random.nextDouble()),
        size.height * 0.008,
        isDark ? 0.035 : 0.050,
      );
    }
  }

  void _paintStars(Canvas canvas, Size size) {
    // A quiet handful of stars, kept away from the moon halo.
    final random = math.Random(20261202);
    final moon = _moonCenter(size);
    final skip = _moonRadius(size) * 2.4;
    final paint = Paint();
    for (var i = 0; i < 14; i++) {
      final x = size.width * (0.04 + 0.92 * random.nextDouble());
      final y = size.height * (0.030 + 0.30 * random.nextDouble());
      // Skip stars sitting inside the moon halo.
      if ((Offset(x, y) - moon).distance < skip) continue;
      final radius = size.width * (0.0013 + 0.0012 * random.nextDouble());
      paint.color = const Color(
        0xFFF2EFE6,
      ).withValues(alpha: 0.22 + 0.22 * random.nextDouble());
      canvas.drawCircle(Offset(x, y), radius, paint);
    }
  }

  // ── moon ────────────────────────────────────────────────────────────────

  Offset _moonCenter(Size size) =>
      Offset(size.width * moonXF, size.height * moonYF);

  double _moonRadius(Size size) => size.width * moonRadiusF;

  void _paintMoonHalo(Canvas canvas, Size size) {
    final center = _moonCenter(size);
    final radius = _moonRadius(size);
    const haloColor = Color(0xFFF4E3C2);
    for (final layer in const [
      (1.9, 0.18),
      (2.9, 0.090),
      (4.1, 0.044),
      (5.8, 0.020),
    ]) {
      final r = radius * layer.$1;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              haloColor.withValues(alpha: layer.$2),
              haloColor.withValues(alpha: layer.$2 * 0.35),
              Colors.transparent,
            ],
            stops: const [0.0, 0.55, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: r)),
      );
    }
  }

  void _paintMoonDisc(Canvas canvas, Size size) {
    final center = _moonCenter(size);
    final radius = _moonRadius(size);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.22, -0.25),
          radius: 1.15,
          colors: isDark
              ? const [Color(0xFFFDFAF2), Color(0xFFF3E6CC), Color(0xFFE4D2AC)]
              : const [Color(0xFFFFFAF0), Color(0xFFF7EAD0), Color(0xFFEBD8B0)],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    // Quiet maria, visible but serene.
    final maria = Paint();
    final blotches = <(Offset, double, double)>[
      (const Offset(-0.28, -0.16), 0.20, 0.17),
      (const Offset(0.24, 0.26), 0.13, 0.13),
      (const Offset(-0.10, 0.42), 0.09, 0.12),
      (const Offset(0.34, -0.24), 0.07, 0.09),
      (const Offset(-0.44, 0.22), 0.06, 0.08),
    ];
    for (final (offset, scale, alpha) in blotches) {
      maria.color = const Color(0xFFD2BC94).withValues(alpha: alpha);
      canvas.drawCircle(
        center + Offset(offset.dx * radius, offset.dy * radius),
        radius * scale,
        maria,
      );
    }
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0xFFFFF6E4).withValues(alpha: 0.35),
    );
    // Thin bright rim along the upper-left arc — the lit limb of the moon.
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * 0.985),
      -2.45,
      1.5,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * 0.045
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFFFFBEE).withValues(alpha: 0.30),
    );
  }

  // ── ridges ──────────────────────────────────────────────────────────────

  /// Crisp-elegant ridgeline: irregular vertices joined with straight
  /// segments read as layered ink-brush mountains — pointed, varied, and
  /// never a single smooth cone. Each designed segment is subdivided with two
  /// seeded jittered sub-vertices so long facets never show as straight
  /// planes at full phone resolution.
  Path _ridgeLine(Size size, List<(double, double)> points, {int seed = 11}) {
    final random = math.Random(seed);
    final path = Path()
      ..moveTo(size.width * points.first.$1, size.height * points.first.$2);
    for (var i = 1; i < points.length; i++) {
      final previous = points[i - 1];
      final current = points[i];
      for (final t in const [0.34, 0.67]) {
        final x =
            previous.$1 +
            (current.$1 - previous.$1) * t +
            (random.nextDouble() - 0.5) * 0.016;
        final y =
            previous.$2 +
            (current.$2 - previous.$2) * t +
            (random.nextDouble() - 0.5) * 0.006;
        path.lineTo(size.width * x, size.height * y);
      }
      path.lineTo(size.width * current.$1, size.height * current.$2);
    }
    return path;
  }

  /// Fills below a ridgeline; the fill fades to transparent toward
  /// [bottomFraction] so the layer dissolves into the haze below it — no hard
  /// horizontal cut.
  void _paintRidge(
    Canvas canvas,
    Size size,
    List<(double, double)> points, {
    required Color top,
    required Color bottom,
    required double bottomFraction,
  }) {
    final line = _ridgeLine(size, points);
    final path = Path.from(line)
      ..lineTo(size.width * 1.05, size.height * bottomFraction)
      ..lineTo(-size.width * 0.05, size.height * bottomFraction)
      ..close();
    final fillTop = size.height * points.map((p) => p.$2).reduce(math.min);
    canvas.drawPath(
      path,
      Paint()
        ..shader =
            LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [top, bottom, bottom.withValues(alpha: 0.0)],
              stops: const [0.0, 0.55, 1.0],
            ).createShader(
              Rect.fromLTRB(
                0,
                fillTop,
                size.width,
                size.height * bottomFraction,
              ),
            ),
    );
  }

  void _paintFarRidge(Canvas canvas, Size size) {
    // Two overlapping far silhouettes: a lighter back ridge adds depth, the
    // front one carries the moon on its crest.
    _paintRidge(
      canvas,
      size,
      const [
        (-0.05, 0.330),
        (0.10, 0.286),
        (0.24, 0.305),
        (0.40, 0.252),
        (0.55, 0.272),
        (0.60, 0.212),
        (0.72, 0.196),
        (0.90, 0.238),
        (1.05, 0.282),
      ],
      top: isDark ? const Color(0xFF2E325C) : const Color(0xFF7B79A6),
      bottom: isDark ? const Color(0xFF20244A) : const Color(0xFF63628E),
      bottomFraction: 0.345,
    );
    _paintRidge(
      canvas,
      size,
      const [
        (-0.05, 0.300),
        (0.12, 0.258),
        (0.26, 0.282),
        (0.42, 0.222),
        (0.54, 0.240),
        (0.60, 0.168),
        (0.66, 0.124),
        (0.74, 0.146),
        (0.84, 0.164),
        (0.92, 0.184),
        (1.05, 0.240),
      ],
      top: isDark ? const Color(0xFF262A50) : const Color(0xFF6B69A0),
      bottom: isDark ? const Color(0xFF1A1D3C) : const Color(0xFF575586),
      bottomFraction: 0.340,
    );
    // Small warm glow where the crest meets the moon's lower edge.
    final contact = Offset(size.width * 0.63, size.height * 0.126);
    final glow = Rect.fromCircle(center: contact, radius: size.width * 0.085);
    canvas.drawCircle(
      contact,
      size.width * 0.085,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFEFC9).withValues(alpha: isDark ? 0.14 : 0.20),
            Colors.transparent,
          ],
        ).createShader(glow),
    );
  }

  void _paintMidRidge(Canvas canvas, Size size) {
    const midPoints = [
      (-0.05, 0.430),
      (0.12, 0.392),
      (0.24, 0.412),
      (0.38, 0.368),
      (0.50, 0.392),
      (0.64, 0.376),
      (0.78, 0.398),
      (0.90, 0.380),
      (1.05, 0.410),
    ];
    _paintRidge(
      canvas,
      size,
      midPoints,
      top: isDark ? const Color(0xFF191C3A) : const Color(0xFF4A4A76),
      bottom: isDark ? const Color(0xFF101230) : const Color(0xFF3E3F68),
      bottomFraction: 0.505,
    );
    // A whisper of moonlight along the crest so the ridge reads as land,
    // not a flat shape.
    canvas.drawPath(
      _ridgeLine(size, midPoints),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = const Color(
          0xFFCDC9E8,
        ).withValues(alpha: isDark ? 0.05 : 0.10),
    );
  }

  /// A closer mid-ground ridge (deeper violet) that separates the middle
  /// distance from the near shore.
  void _paintMidForeRidge(Canvas canvas, Size size) {
    const forePoints = [
      (-0.05, 0.498),
      (0.10, 0.470),
      (0.22, 0.486),
      (0.36, 0.452),
      (0.52, 0.472),
      (0.66, 0.446),
      (0.80, 0.468),
      (0.94, 0.456),
      (1.05, 0.478),
    ];
    _paintRidge(
      canvas,
      size,
      forePoints,
      top: isDark ? const Color(0xFF131536) : const Color(0xFF3B3C66),
      bottom: isDark ? const Color(0xFF0C0E2C) : const Color(0xFF30315A),
      bottomFraction: 0.545,
    );
  }

  void _paintNearShore(Canvas canvas, Size size) {
    _paintRidge(
      canvas,
      size,
      const [
        (-0.05, 0.578),
        (0.15, 0.556),
        (0.35, 0.574),
        (0.55, 0.560),
        (0.75, 0.576),
        (0.90, 0.562),
        (1.05, 0.574),
      ],
      top: isDark ? const Color(0xFF0F1130) : const Color(0xFF393A62),
      bottom: isDark ? const Color(0xFF0A0C24) : const Color(0xFF2C2D52),
      bottomFraction: waterLineF,
    );
    _paintPines(
      canvas,
      size,
      baseY: 0.560,
      anchors: [0.075, 0.105, 0.140],
      seed: 71,
    );
    _paintPines(
      canvas,
      size,
      baseY: 0.566,
      anchors: [0.800, 0.842, 0.878, 0.912],
      seed: 97,
    );
    _paintReeds(canvas, size, anchor: 0.052, seed: 131);
    _paintReeds(canvas, size, anchor: 0.955, seed: 149);
    _paintRocks(canvas, size);
  }

  /// Reed clusters at the lake edge: thin leaning strokes with seed heads.
  void _paintReeds(
    Canvas canvas,
    Size size, {
    required double anchor,
    required int seed,
  }) {
    final random = math.Random(seed);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.3
      ..color = isDark ? const Color(0xFF07091C) : const Color(0xFF1F2142);
    final baseX = size.width * anchor;
    for (var i = 0; i < 5; i++) {
      final x = baseX + (random.nextDouble() - 0.5) * size.width * 0.030;
      final base =
          size.height * (waterLineF - 0.006 + random.nextDouble() * 0.008);
      final top = base - size.height * (0.018 + random.nextDouble() * 0.016);
      final lean = (random.nextDouble() - 0.5) * size.width * 0.018;
      canvas.drawLine(Offset(x, base), Offset(x + lean, top), paint);
      // Seed head.
      paint.style = PaintingStyle.fill;
      canvas.drawCircle(Offset(x + lean, top), 1.6, paint);
      paint.style = PaintingStyle.stroke;
    }
  }

  /// A few low stones along the shoreline to break the straight water edge.
  void _paintRocks(Canvas canvas, Size size) {
    final paint = Paint();
    final rocks = <(double, double, double)>[
      (0.255, waterLineF - 0.002, 0.011),
      (0.635, waterLineF - 0.001, 0.008),
      (0.965, waterLineF - 0.003, 0.010),
    ];
    for (final (x, y, r) in rocks) {
      final rect = Rect.fromCenter(
        center: Offset(size.width * x, size.height * y),
        width: size.width * r * 2,
        height: size.height * 0.008,
      );
      paint.color = isDark ? const Color(0xFF06081B) : const Color(0xFF1B1D3E);
      canvas.drawOval(rect, paint);
      // Faint moonlit top.
      paint.color = const Color(0xFFB9B4D6).withValues(alpha: 0.10);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(rect.center.dx, rect.top + rect.height * 0.35),
          width: rect.width * 0.7,
          height: rect.height * 0.45,
        ),
        paint,
      );
    }
  }

  /// Tiny pine silhouettes on the near shore; irregular heights keep the
  /// ridgeline from looking mechanical.
  void _paintPines(
    Canvas canvas,
    Size size, {
    required double baseY,
    required List<double> anchors,
    required int seed,
  }) {
    final random = math.Random(seed);
    final paint = Paint()
      ..color = isDark ? const Color(0xFF080A1D) : const Color(0xFF232547);
    for (final anchor in anchors) {
      final x = size.width * anchor;
      final base = size.height * (baseY + 0.004 * random.nextDouble());
      final height = size.width * (0.012 + 0.010 * random.nextDouble());
      final halfWidth = height * 0.34;
      final path = Path()
        ..moveTo(x, base - height)
        ..lineTo(x + halfWidth, base)
        ..lineTo(x - halfWidth, base)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  // ── mist ────────────────────────────────────────────────────────────────

  void _paintMistBand(
    Canvas canvas,
    Size size,
    double yFraction,
    double heightFraction,
    double xDrift,
  ) {
    // Soft irregular lobes: full-width fog rects read as flat stripes.
    final random = math.Random(3301 + (yFraction * 1000).round());
    final paint = Paint();
    for (var i = 0; i < 7; i++) {
      final anchor = (0.08 + 0.84 * random.nextDouble() + xDrift * 0.15) % 1.0;
      final lobe = Rect.fromCenter(
        center: Offset(
          size.width * anchor,
          size.height *
              (yFraction + heightFraction * (0.3 + 0.5 * random.nextDouble())),
        ),
        width: size.width * (0.30 + random.nextDouble() * 0.34),
        height:
            size.height * heightFraction * (0.9 + 0.5 * random.nextDouble()),
      );
      paint.shader = RadialGradient(
        colors: [
          const Color(0xFFD6D2EA).withValues(alpha: isDark ? 0.060 : 0.115),
          Colors.transparent,
        ],
      ).createShader(lobe);
      canvas.drawOval(lobe, paint);
    }
  }

  // ── lake ────────────────────────────────────────────────────────────────

  void _paintLake(Canvas canvas, Size size) {
    final top = size.height * waterLineF;
    final rect = Rect.fromLTRB(0, top, size.width, size.height);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [
                  Color(0xFF10142C),
                  Color(0xFF0C0F24),
                  Color(0xFF080A1D),
                  Color(0xFF060817),
                ]
              : const [
                  Color(0xFF34386A),
                  Color(0xFF262A56),
                  Color(0xFF1A1D42),
                  Color(0xFF141536),
                ],
          stops: const [0.0, 0.30, 0.66, 1.0],
        ).createShader(rect),
    );
    // Horizon line: a faint lighter seam so the water edge reads clearly.
    canvas.drawLine(
      Offset(0, top),
      Offset(size.width, top),
      Paint()
        ..strokeWidth = 1.5
        ..color = const Color(
          0xFFB9B4D6,
        ).withValues(alpha: isDark ? 0.14 : 0.26),
    );
    // A dark band just under the shoreline seats the near shore on the
    // water instead of letting it float.
    final shoreBand = Rect.fromLTRB(
      0,
      top,
      size.width,
      top + size.height * 0.030,
    );
    canvas.drawRect(
      shoreBand,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            (isDark ? const Color(0xFF0A0C24) : const Color(0xFF2C2D52))
                .withValues(alpha: 0.35),
            (isDark ? const Color(0xFF0A0C24) : const Color(0xFF2C2D52))
                .withValues(alpha: 0.0),
          ],
        ).createShader(shoreBand),
    );
  }

  void _paintHorizonGlow(Canvas canvas, Size size) {
    final center = Offset(size.width * moonXF, size.height * waterLineF);
    final radius = size.width * 0.36;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFC99AA6).withValues(alpha: isDark ? 0.06 : 0.09),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  /// Thin inverted silhouette strips just below the horizon — a hint of the
  /// ridges in the water, quickly fading so the lake stays calm.
  void _paintMountainReflections(Canvas canvas, Size size) {
    final top = size.height * waterLineF;
    // Far ridge hint.
    final farPath = Path()
      ..moveTo(-size.width * 0.05, top)
      ..lineTo(size.width * 0.14, top + size.height * 0.030)
      ..lineTo(size.width * 0.30, top + size.height * 0.016)
      ..lineTo(size.width * 0.46, top + size.height * 0.034)
      ..lineTo(size.width * 0.62, top + size.height * 0.020)
      ..lineTo(size.width * 0.72, top + size.height * 0.030)
      ..lineTo(size.width * 0.88, top + size.height * 0.018)
      ..lineTo(size.width * 1.05, top + size.height * 0.026)
      ..lineTo(size.width * 1.05, top + size.height * 0.052)
      ..lineTo(-size.width * 0.05, top + size.height * 0.052)
      ..close();
    canvas.drawPath(
      farPath,
      Paint()
        ..shader =
            LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                (isDark ? const Color(0xFF23264A) : const Color(0xFF5B5A88))
                    .withValues(alpha: 0.13),
                Colors.transparent,
              ],
              stops: const [0.0, 0.9],
            ).createShader(
              Rect.fromLTRB(0, top, size.width, top + size.height * 0.055),
            ),
    );
    // Near shore hint, even thinner.
    final nearPath = Path()
      ..moveTo(-size.width * 0.05, top)
      ..lineTo(size.width * 0.20, top + size.height * 0.014)
      ..lineTo(size.width * 0.50, top + size.height * 0.020)
      ..lineTo(size.width * 0.80, top + size.height * 0.013)
      ..lineTo(size.width * 1.05, top + size.height * 0.018)
      ..lineTo(size.width * 1.05, top + size.height * 0.036)
      ..lineTo(-size.width * 0.05, top + size.height * 0.036)
      ..close();
    canvas.drawPath(
      nearPath,
      Paint()
        ..shader =
            LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                (isDark ? const Color(0xFF141631) : const Color(0xFF42446E))
                    .withValues(alpha: 0.11),
                Colors.transparent,
              ],
              stops: const [0.0, 0.85],
            ).createShader(
              Rect.fromLTRB(0, top, size.width, top + size.height * 0.04),
            ),
    );
  }

  void _paintMoonReflectionColumn(Canvas canvas, Size size) {
    final moonX = size.width * moonXF;
    final top = size.height * waterLineF;
    // Broad soft vertical glow under the moon.
    final column = Rect.fromCenter(
      center: Offset(moonX, top + size.height * 0.140),
      width: size.width * 0.17,
      height: size.height * 0.30,
    );
    canvas.drawOval(
      column,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFF5EBCF).withValues(alpha: isDark ? 0.09 : 0.12),
            Colors.transparent,
          ],
        ).createShader(column),
    );
    // Narrow brighter core so the reflection reads as moonlight, not haze.
    final core = Rect.fromCenter(
      center: Offset(moonX, top + size.height * 0.120),
      width: size.width * 0.075,
      height: size.height * 0.20,
    );
    canvas.drawOval(
      core,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFF9F1DA).withValues(alpha: isDark ? 0.10 : 0.14),
            Colors.transparent,
          ],
        ).createShader(core),
    );
  }

  void _paintFineRipples(Canvas canvas, Size size) {
    final random = math.Random(4600);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.0;
    final top = size.height * waterLineF;
    // Broad slow swells: wide, very faint bands that give the lake body.
    for (var i = 0; i < 4; i++) {
      final y = top + size.height * (0.05 + i * 0.085);
      paint.strokeWidth = 2.2 + i * 0.8;
      paint.color = const Color(
        0xFFC9C4E4,
      ).withValues(alpha: (isDark ? 0.030 : 0.045) * (1.0 - i * 0.18));
      final x = size.width * (0.04 + 0.10 * random.nextDouble());
      final width = size.width * (0.42 + random.nextDouble() * 0.34);
      canvas.drawLine(Offset(x, y), Offset(x + width, y), paint);
    }
    // Fine wind ripples.
    paint.strokeWidth = 1.0;
    for (var i = 0; i < 34; i++) {
      final depth = i / 34;
      final y = top + size.height * (0.010 + math.pow(depth, 1.6) * 0.34);
      final width = size.width * (0.07 + random.nextDouble() * 0.26);
      final x = size.width * random.nextDouble() * 0.94;
      paint.color = const Color(
        0xFFC9C4E4,
      ).withValues(alpha: (isDark ? 0.055 : 0.105) * (1.0 - depth * 0.55));
      canvas.drawLine(Offset(x, y), Offset(x + width, y), paint);
    }
  }

  void _paintMoonReflectionDashes(Canvas canvas, Size size) {
    final random = math.Random(8801);
    final moonX = size.width * moonXF;
    final top = size.height * waterLineF;
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 30; i++) {
      final depth = i / 30;
      final y = top + size.height * (0.014 + math.pow(depth, 1.5) * 0.32);
      final width =
          size.width * (0.074 - depth * 0.034) * (0.55 + random.nextDouble());
      final jitter =
          (math.sin(i * 1.7) * 0.5 + random.nextDouble() - 0.5) *
          size.width *
          0.032 *
          (0.4 + depth);
      final x = moonX + jitter - width / 2;
      final alpha =
          ((isDark ? 0.22 : 0.36) * (1.0 - depth) + 0.02) *
          (0.75 + 0.25 * random.nextDouble());
      paint.strokeWidth = 1.2 + (i % 3) * 0.6;
      paint.color = const Color(0xFFF7EFD8).withValues(alpha: alpha);
      canvas.drawLine(Offset(x, y), Offset(x + width, y), paint);
    }
    // Two brighter glints near the horizon — the spark of the reflection.
    for (final (dy, dx, w) in const [
      (0.020, -0.012, 0.052),
      (0.041, 0.018, 0.040),
    ]) {
      paint.strokeWidth = 1.6;
      paint.color = const Color(
        0xFFFDF6E0,
      ).withValues(alpha: isDark ? 0.40 : 0.55);
      final y = top + size.height * dy;
      final x = moonX + size.width * dx - w * size.width / 2;
      canvas.drawLine(Offset(x, y), Offset(x + w * size.width, y), paint);
    }
  }

  void _paintBottomFade(Canvas canvas, Size size) {
    final rect = Rect.fromLTRB(0, size.height * 0.86, size.width, size.height);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            (isDark ? AppTheme.deepNight : const Color(0xFF141230)).withValues(
              alpha: 0.0,
            ),
            (isDark ? AppTheme.deepNight : const Color(0xFF141230)).withValues(
              alpha: 0.45,
            ),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(MoonlitLakePlatePainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
