import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import '../design/shuo_motion.dart';
import '../design/shuo_accents.dart';
import '../scenes/scene_elapsed_animation.dart';

/// Shared ambient-drift system for the four main tabs.
///
/// One ticker + one [CustomPainter] serve every page; the pages differ only by
/// the [AmbientEffectConfig] they hand in. Nothing here absorbs gestures,
/// rebuilds the page, talks to the network, or runs while switched off.
///
/// V016-E3 rebuilds the visual vocabulary: every particle is a real vector
/// petal sprite (gradient fill, soft highlight, hairline rim) instead of a flat
/// ellipse, and each preset mixes a near layer with a far layer so the drift
/// gets depth instead of looking like identical confetti.
enum AmbientParticleType {
  rosePetal,
  cherryPetal,
  thinPetal,
  heart,
  paperSlip,
  glow,
}

/// Cream-rose family. Every entry stays inside the app palette; neon is out.
const List<Color> ambientTintPalette = <Color>[
  ShuoAccents.petalRose, // 玫瑰粉
  ShuoAccents.petalMist, // 浅雾粉
  ShuoAccents.petalCream, // 奶油粉
  ShuoAccents.roseDust, // 豆沙玫瑰
  ShuoAccents.champagneWarm, // 香槟暖金
];

class AmbientParticle {
  const AmbientParticle({
    required this.type,
    required this.lane,
    required this.size,
    required this.opacity,
    required this.fallSeconds,
    required this.swayAmplitude,
    required this.swayCycles,
    required this.spinTurns,
    required this.phase,
    required this.tintIndex,
    this.variant = 0,
    this.depth = 1.0,
    this.flutterAmplitude = 0.0,
    this.flutterCycles = 0.0,
    this.flipCycles = 0.0,
    this.tilt = 0.0,
    this.arcAmplitude = 0.0,
    this.windDrift = 0.0,
  });

  final AmbientParticleType type;

  /// Horizontal anchor in logical pixels.
  final double lane;
  final double size;
  final double opacity;
  final double fallSeconds;
  final double swayAmplitude;
  final double swayCycles;
  final double spinTurns;

  /// 0..1 head start, so the page opens mid-drift instead of with a burst.
  final double phase;
  final int tintIndex;

  /// Silhouette variant (0..2): mirrored / rounder outlines so petals never
  /// read as clones of one template.
  final int variant;

  /// 0 = far layer (small, soft, slow), 1 = near layer (large, clear).
  final double depth;
  final double flutterAmplitude;
  final double flutterCycles;

  /// Half-turns of a gentle edge-on flip across one fall.
  final double flipCycles;
  final double tilt;

  /// Sideways arc that lets a petal bow around the page edge.
  final double arcAmplitude;

  /// Slow constant horizontal lean (a breeze, not a loop).
  final double windDrift;

  Color get color => ambientTintPalette[tintIndex % ambientTintPalette.length];

  bool get isNear => depth >= 0.6;
}

/// Deterministic per-page recipe. The four tabs share the sprite painter and
/// ticker; only these numbers (and the accent shape) differ.
class AmbientEffectConfig {
  const AmbientEffectConfig({
    required this.overlayKey,
    required this.nearType,
    required this.nearCount,
    required this.nearSizeMin,
    required this.nearSizeMax,
    required this.nearOpacityMin,
    required this.nearOpacityMax,
    required this.farType,
    required this.farCount,
    required this.farSizeMin,
    required this.farSizeMax,
    required this.farOpacityMin,
    required this.farOpacityMax,
    required this.fallSecondsMin,
    required this.fallSecondsMax,
    required this.swayMin,
    required this.swayMax,
    required this.spinMin,
    required this.spinMax,
    this.midType,
    this.midCount = 0,
    this.midSizeMin = 14,
    this.midSizeMax = 20,
    this.midOpacityMin = 0.38,
    this.midOpacityMax = 0.58,
    this.travelFraction = 1.0,
    this.sideSweep = 0.0,
    this.silhouetteVariants = false,
    this.accentType,
    this.accentCountMin = 0,
    this.accentCountMax = 0,
    this.accentSizeMin = 8,
    this.accentSizeMax = 14,
    this.accentOpacityMin = 0.30,
    this.accentOpacityMax = 0.50,
  });

  /// Stable key for the paint layer; tests and golden baselines look it up.
  final String overlayKey;

  final AmbientParticleType nearType;
  final int nearCount;
  final double nearSizeMin;
  final double nearSizeMax;
  final double nearOpacityMin;
  final double nearOpacityMax;

  final AmbientParticleType farType;
  final int farCount;
  final double farSizeMin;
  final double farSizeMax;
  final double farOpacityMin;
  final double farOpacityMax;

  /// Optional middle-depth particles. Kept at zero by default so third-party
  /// presets do not change; the four product presets opt in explicitly.
  final AmbientParticleType? midType;
  final int midCount;
  final double midSizeMin;
  final double midSizeMax;
  final double midOpacityMin;
  final double midOpacityMax;

  final double fallSecondsMin;
  final double fallSecondsMax;

  /// Horizontal drift amplitude in logical pixels.
  final double swayMin;
  final double swayMax;

  /// Full rotations over one fall.
  final double spinMin;
  final double spinMax;

  /// Fraction of the viewport height a particle travels. Notes keeps its
  /// drift in the upper whitespace instead of crossing the whole list.
  final double travelFraction;

  /// 0 = lanes span the page, 1 = lanes live only in the side margins.
  final double sideSweep;

  /// Opt-in rose upgrade flag (UI 2.3.1): silhouette variants + the extended
  /// mid-layer tint pool. Keeps every other preset's random stream — and
  /// therefore its rendered drift — pixel-identical to the pre-upgrade look.
  final bool silhouetteVariants;

  final AmbientParticleType? accentType;
  final int accentCountMin;
  final int accentCountMax;
  final double accentSizeMin;
  final double accentSizeMax;
  final double accentOpacityMin;
  final double accentOpacityMax;

  int get petalCount => nearCount + midCount + farCount;

  int accentCountFor(math.Random random) {
    if (accentType == null || accentCountMax <= 0) return 0;
    return accentCountMin + random.nextInt(accentCountMax - accentCountMin + 1);
  }
}

/// The four page recipes. Presence order is home > us > notes > calendar.
abstract final class AmbientPreset {
  static const AmbientEffectConfig home = AmbientEffectConfig(
    overlayKey: 'petal-drift-overlay',
    nearType: AmbientParticleType.rosePetal,
    nearCount: 6,
    nearSizeMin: 44,
    nearSizeMax: 64,
    nearOpacityMin: 0.68,
    nearOpacityMax: 0.88,
    farType: AmbientParticleType.cherryPetal,
    farCount: 42,
    farSizeMin: 13,
    farSizeMax: 19,
    farOpacityMin: 0.36,
    farOpacityMax: 0.54,
    midType: AmbientParticleType.rosePetal,
    midCount: 22,
    midSizeMin: 22,
    midSizeMax: 36,
    midOpacityMin: 0.58,
    midOpacityMax: 0.74,
    fallSecondsMin: 16,
    fallSecondsMax: 22,
    swayMin: 18,
    swayMax: 42,
    spinMin: 0.5,
    spinMax: 1.6,
    silhouetteVariants: true,
  );

  static const AmbientEffectConfig calendar = AmbientEffectConfig(
    overlayKey: 'ambient-calendar-overlay',
    nearType: AmbientParticleType.cherryPetal,
    nearCount: 2,
    nearSizeMin: 13,
    nearSizeMax: 18,
    nearOpacityMin: 0.42,
    nearOpacityMax: 0.56,
    farType: AmbientParticleType.thinPetal,
    farCount: 1,
    farSizeMin: 7,
    farSizeMax: 11,
    farOpacityMin: 0.26,
    farOpacityMax: 0.38,
    midType: AmbientParticleType.thinPetal,
    midCount: 1,
    midSizeMin: 9,
    midSizeMax: 13,
    midOpacityMin: 0.30,
    midOpacityMax: 0.42,
    fallSecondsMin: 30,
    fallSecondsMax: 40,
    swayMin: 8,
    swayMax: 18,
    spinMin: 0.3,
    spinMax: 0.9,
    travelFraction: 0.92,
    sideSweep: 1.0,
    accentType: AmbientParticleType.glow,
    accentCountMin: 1,
    accentCountMax: 2,
    accentSizeMin: 26,
    accentSizeMax: 42,
    accentOpacityMin: 0.10,
    accentOpacityMax: 0.18,
  );

  static const AmbientEffectConfig notes = AmbientEffectConfig(
    overlayKey: 'ambient-notes-overlay',
    nearType: AmbientParticleType.thinPetal,
    nearCount: 2,
    nearSizeMin: 12,
    nearSizeMax: 19,
    nearOpacityMin: 0.48,
    nearOpacityMax: 0.66,
    farType: AmbientParticleType.thinPetal,
    farCount: 1,
    farSizeMin: 7,
    farSizeMax: 11,
    farOpacityMin: 0.28,
    farOpacityMax: 0.40,
    midType: AmbientParticleType.thinPetal,
    midCount: 1,
    midSizeMin: 9,
    midSizeMax: 14,
    midOpacityMin: 0.34,
    midOpacityMax: 0.48,
    fallSecondsMin: 19,
    fallSecondsMax: 27,
    swayMin: 10,
    swayMax: 22,
    spinMin: 0.5,
    spinMax: 1.3,
    travelFraction: 0.55,
    sideSweep: 0.4,
    accentType: AmbientParticleType.paperSlip,
    accentCountMin: 1,
    accentCountMax: 1,
    accentSizeMin: 10,
    accentSizeMax: 16,
    accentOpacityMin: 0.30,
    accentOpacityMax: 0.44,
  );

  static const AmbientEffectConfig us = AmbientEffectConfig(
    overlayKey: 'ambient-us-overlay',
    nearType: AmbientParticleType.rosePetal,
    nearCount: 3,
    nearSizeMin: 18,
    nearSizeMax: 26,
    nearOpacityMin: 0.58,
    nearOpacityMax: 0.78,
    farType: AmbientParticleType.cherryPetal,
    farCount: 2,
    farSizeMin: 9,
    farSizeMax: 13,
    farOpacityMin: 0.32,
    farOpacityMax: 0.44,
    midType: AmbientParticleType.cherryPetal,
    midCount: 1,
    midSizeMin: 13,
    midSizeMax: 17,
    midOpacityMin: 0.40,
    midOpacityMax: 0.54,
    fallSecondsMin: 17,
    fallSecondsMax: 24,
    swayMin: 12,
    swayMax: 26,
    spinMin: 0.5,
    spinMax: 1.4,
    accentType: AmbientParticleType.heart,
    accentCountMin: 1,
    accentCountMax: 2,
    accentSizeMin: 8,
    accentSizeMax: 12,
    accentOpacityMin: 0.34,
    accentOpacityMax: 0.50,
  );
}

/// Builds a deterministic particle set for [config] over [viewport].
List<AmbientParticle> buildAmbientParticles(
  AmbientEffectConfig config, {
  required Size viewport,
  int seed = 20261023,
}) {
  final random = math.Random(seed);
  final particles = <AmbientParticle>[];

  double laneFor({required bool sideOnly, required bool near}) {
    final width = viewport.width;
    if (sideOnly) {
      final left = random.nextBool();
      // Keep side petals inside the outer margin (<=10% of the width) so they
      // brush the page edge instead of covering date text.
      final band = 0.02 + random.nextDouble() * 0.07;
      return left ? width * band : width * (1 - band);
    }
    // Near petals avoid the very edge so they never get half-cropped.
    final margin = near ? 0.10 : 0.03;
    return width * (margin + random.nextDouble() * (1 - margin * 2));
  }

  AmbientParticle make(ParticleLayer layer) {
    final near = layer == ParticleLayer.near;
    final mid = layer == ParticleLayer.mid;
    final size = switch (layer) {
      ParticleLayer.near =>
        config.nearSizeMin +
            random.nextDouble() * (config.nearSizeMax - config.nearSizeMin),
      ParticleLayer.mid =>
        config.midSizeMin +
            random.nextDouble() * (config.midSizeMax - config.midSizeMin),
      ParticleLayer.far =>
        config.farSizeMin +
            random.nextDouble() * (config.farSizeMax - config.farSizeMin),
    };
    final opacity = switch (layer) {
      ParticleLayer.near =>
        config.nearOpacityMin +
            random.nextDouble() * (config.nearOpacityMax - config.nearOpacityMin),
      ParticleLayer.mid =>
        config.midOpacityMin +
            random.nextDouble() * (config.midOpacityMax - config.midOpacityMin),
      ParticleLayer.far =>
        config.farOpacityMin +
            random.nextDouble() * (config.farOpacityMax - config.farOpacityMin),
    };
    final baseFall =
        config.fallSecondsMin +
        random.nextDouble() * (config.fallSecondsMax - config.fallSecondsMin);
    // Near / middle / far particles cross the viewport at different speeds.
    final fall = baseFall * (near ? 1.0 : (mid ? 1.24 : 1.55));
    final sway =
        (config.swayMin +
            random.nextDouble() * (config.swayMax - config.swayMin)) *
        (near ? 1.0 : (mid ? 0.80 : 0.62));
    final sideOnly =
        config.sideSweep >= 0.99 ||
        (config.sideSweep > 0 && random.nextDouble() < config.sideSweep * 0.5);
    final lane = laneFor(sideOnly: sideOnly, near: near);
    // A petal anchored near an edge bows around it; centre lanes drift straighter.
    final edgeFactor = (lane / viewport.width - 0.5).abs() * 2;
    return AmbientParticle(
      type: switch (layer) {
        ParticleLayer.near => config.nearType,
        ParticleLayer.mid => config.midType ?? config.farType,
        ParticleLayer.far => config.farType,
      },
      lane: lane,
      size: size,
      opacity: opacity,
      fallSeconds: fall,
      swayAmplitude: sway,
      swayCycles: 0.7 + random.nextDouble() * 0.9,
      spinTurns:
          config.spinMin +
          random.nextDouble() * (config.spinMax - config.spinMin),
      phase: random.nextDouble(),
      tintIndex: _tintFor(
        near: near,
        mid: mid,
        variants: config.silhouetteVariants,
        random: random,
      ),
      variant: config.silhouetteVariants
          ? random.nextInt(near || mid ? 3 : 2)
          : 0,
      depth: near ? 1.0 : (mid ? 0.55 : 0.25),
      flutterAmplitude: near ? 0.6 + random.nextDouble() * 1.2 : 0.0,
      flutterCycles: 0.8 + random.nextDouble() * 0.8,
      flipCycles: near ? 0.4 + random.nextDouble() * 0.9 : (mid ? 0.28 : 0.15),
      tilt: (random.nextDouble() - 0.5) * 0.5,
      arcAmplitude: (16 + edgeFactor * 46) * (random.nextBool() ? -1 : 1),
      windDrift: (random.nextDouble() - 0.35) * 26,
    );
  }

  for (var i = 0; i < config.nearCount; i++) {
    particles.add(make(ParticleLayer.near));
  }
  for (var i = 0; i < config.midCount; i++) {
    particles.add(make(ParticleLayer.mid));
  }
  for (var i = 0; i < config.farCount; i++) {
    particles.add(make(ParticleLayer.far));
  }

  final accentType = config.accentType;
  final accentCount = config.accentCountFor(random);
  for (var i = 0; i < accentCount; i++) {
    final size =
        config.accentSizeMin +
        random.nextDouble() * (config.accentSizeMax - config.accentSizeMin);
    final baseFall =
        config.fallSecondsMin +
        random.nextDouble() * (config.fallSecondsMax - config.fallSecondsMin);
    particles.add(
      AmbientParticle(
        type: accentType!,
        lane: laneFor(sideOnly: config.sideSweep >= 0.99, near: false),
        size: size,
        opacity:
            config.accentOpacityMin +
            random.nextDouble() *
                (config.accentOpacityMax - config.accentOpacityMin),
        fallSeconds: baseFall * 1.4,
        swayAmplitude: 6 + random.nextDouble() * 12,
        swayCycles: 0.5 + random.nextDouble() * 0.6,
        spinTurns: 0.2 + random.nextDouble() * 0.5,
        phase: random.nextDouble(),
        tintIndex: accentType == AmbientParticleType.glow
            ? 2 +
                  random.nextInt(2) // cream or champagne light
            : random.nextInt(ambientTintPalette.length),
        depth: 0.6,
        flutterAmplitude: accentType == AmbientParticleType.heart ? 1.2 : 0.0,
        flutterCycles: 1.0,
        flipCycles: 0.1,
        tilt: (random.nextDouble() - 0.5) * 0.4,
        arcAmplitude: (random.nextDouble() - 0.5) * 28,
        windDrift: (random.nextDouble() - 0.5) * 14,
      ),
    );
  }
  return particles;
}

enum ParticleLayer { near, mid, far }

/// Near petals use the saturated rose/champagne end of the palette so they read
/// against the cream page; far petals stay in the pale, misty range.
int _tintFor({
  required bool near,
  required bool mid,
  required bool variants,
  required math.Random random,
}) {
  // Near petals stay in the true rose range so they read as petals rather
  // than white confetti; champagne and cream are reserved for accents.
  const nearTints = [0, 3];
  const farTints = [0, 1];
  final pool = near
      ? nearTints
      // The rose-dust option is a home-upgrade touch (silhouetteVariants
      // presets); other presets keep the pale misty mid layer.
      : mid && variants
          ? const [0, 1, 3]
          // Far drift for the upgrade preset gains cream so the dense layer
          // does not read as one flat pink wash.
          : (variants ? const [0, 1, 2] : farTints);
  return pool[random.nextInt(pool.length)];
}

/// Position of the particle centre at [elapsed] seconds. Loops forever.
Offset ambientPosition({
  required AmbientParticle particle,
  required Size viewport,
  required double elapsed,
  double travelFraction = 1.0,
}) {
  final progress = ((elapsed / particle.fallSeconds) + particle.phase) % 1.0;
  final travel = (viewport.height + particle.size * 6) * travelFraction;
  final flutter = particle.flutterAmplitude == 0
      ? 0.0
      : math.sin(
              progress * 2 * math.pi * particle.flutterCycles +
                  particle.phase * 2 * math.pi,
            ) *
            particle.flutterAmplitude;
  final y = -particle.size * 3 + progress * travel + flutter;
  final primary =
      math.sin(
        progress * 2 * math.pi * particle.swayCycles +
            particle.phase * 2 * math.pi,
      ) *
      particle.swayAmplitude;
  final secondary =
      math.sin(
        progress * 2 * math.pi * particle.swayCycles * 0.37 +
            particle.phase * 3.1,
      ) *
      particle.swayAmplitude *
      0.35;
  final arc = math.sin(progress * math.pi) * particle.arcAmplitude;
  final wind = progress * particle.windDrift;
  return Offset(particle.lane + primary + secondary + arc + wind, y);
}

double ambientRotation({
  required AmbientParticle particle,
  required double elapsed,
}) {
  final progress = ((elapsed / particle.fallSeconds) + particle.phase) % 1.0;
  final wobble =
      math.sin(
        progress * 2 * math.pi * particle.swayCycles * 0.55 +
            particle.phase * math.pi,
      ) *
      0.35;
  return particle.tilt + progress * particle.spinTurns * 2 * math.pi + wobble;
}

/// Horizontal squash that fakes the petal turning edge-on in the air.
double ambientFlip({
  required AmbientParticle particle,
  required double elapsed,
}) {
  if (particle.flipCycles <= 0) return 1.0;
  final progress = ((elapsed / particle.fallSeconds) + particle.phase) % 1.0;
  final wave = math.cos(
    progress * 2 * math.pi * particle.flipCycles + particle.phase * math.pi,
  );
  return 0.62 + 0.38 * (wave * 0.5 + 0.5);
}

bool shouldAnimateAmbient({
  required bool enabled,
  required bool reduceMotion,
  required bool visible,
}) {
  return enabled && !reduceMotion && visible;
}

/// Non-interactive ambient layer.
///
/// Place it as a [Positioned.fill] child. It never absorbs a gesture, pauses
/// with the app (not just with [TickerMode]), and only repaints its own layer.
class AmbientEffectOverlay extends StatefulWidget {
  const AmbientEffectOverlay({
    super.key,
    required this.config,
    required this.enabled,
  });

  final AmbientEffectConfig config;
  final bool enabled;

  @override
  State<AmbientEffectOverlay> createState() => _AmbientEffectOverlayState();
}

class _AmbientEffectOverlayState extends State<AmbientEffectOverlay>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _AmbientClock _clock = _AmbientClock();
  Ticker? _ticker;
  double _startOffsetSeconds = 0;
  // The display ticks at 60-120Hz; the drift only needs 30 samples a second.
  final SceneFrameGate _frameGate = SceneFrameGate(maxFps: 30);
  double _lastTickSeconds = 0;
  bool _appActive = true;
  List<AmbientParticle>? _particles;
  Size? _particleViewport;
  AmbientEffectConfig? _particleConfig;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_onTick);
  }

  void _onTick(Duration elapsed) {
    final seconds = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final delta = seconds - _lastTickSeconds;
    _lastTickSeconds = seconds;
    if (!_frameGate.accrue(delta)) return;
    _clock.seconds = _startOffsetSeconds + seconds;
  }

  /// A synthetic MediaQuery can mask the platform flag, so the shared helper
  /// consults both sources; either one asking for reduced motion wins.
  bool get _reduceMotion => shuoReduceMotion(context);

  bool get _shouldAnimate {
    return shouldAnimateAmbient(
      enabled: widget.enabled,
      reduceMotion: _reduceMotion,
      visible: TickerMode.valuesOf(context).enabled && _appActive,
    );
  }

  void _syncTicker() {
    final ticker = _ticker;
    if (ticker == null) return;
    if (_shouldAnimate) {
      if (!ticker.isActive) {
        _startOffsetSeconds = _clock.seconds;
        // Ticker.start() restarts elapsed at zero, so the gate must too.
        _lastTickSeconds = 0;
        _frameGate.reset();
        ticker.start();
      }
    } else if (ticker.isActive) {
      ticker.stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    _syncTicker();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTicker();
  }

  @override
  void didUpdateWidget(AmbientEffectOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config != widget.config) {
      _particles = null;
      _particleConfig = null;
      _particleViewport = null;
    }
    _syncTicker();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    if (!widget.enabled || _reduceMotion) {
      return const SizedBox.shrink();
    }
    final size = media?.size ?? const Size(375, 812);
    // Reuse the immutable particle set across lifecycle rebuilds; only a new
    // viewport or preset may create another one. Frames never allocate petals.
    if (_particles == null ||
        _particleViewport != size ||
        _particleConfig != widget.config) {
      _particles = buildAmbientParticles(widget.config, viewport: size);
      _particleViewport = size;
      _particleConfig = widget.config;
    }
    final particles = _particles!;

    return IgnorePointer(
      child: RepaintBoundary(
        child: SizedBox.expand(
          child: CustomPaint(
            key: ValueKey(widget.config.overlayKey),
            painter: _AmbientPainter(
              config: widget.config,
              particles: particles,
              viewport: size,
              clock: _clock,
              animate: _ticker?.isActive ?? false,
            ),
          ),
        ),
      ),
    );
  }
}

class _AmbientClock extends ChangeNotifier {
  double _seconds = 0;

  double get seconds => _seconds;

  set seconds(double value) {
    if (_seconds == value) return;
    _seconds = value;
    notifyListeners();
  }
}

/// One pre-built petal sprite: unit-scale path plus gradient/rim/highlight.
class _PetalSprite {
  _PetalSprite({
    required this.path,
    required this.highlight,
    required this.bounds,
    required this.tint,
    required this.rimColor,
    this.foldLine,
    this.veins,
    this.edgeLight,
  });

  final Path path;
  final Path highlight;
  final Rect bounds;
  final Color tint;
  final Color rimColor;
  final Path? foldLine;
  final Path? veins;

  /// Lifted tint used for the translucent-edge stroke.
  final Color? edgeLight;
}

class _AmbientPainter extends CustomPainter {
  _AmbientPainter({
    required this.config,
    required this.particles,
    required this.viewport,
    required this.clock,
    required this.animate,
  }) : super(repaint: animate ? clock : null) {
    _sprites = _buildSprites();
  }

  final AmbientEffectConfig config;
  final List<AmbientParticle> particles;
  final Size viewport;
  final _AmbientClock clock;
  final bool animate;

  late final Map<String, _PetalSprite> _sprites;
  final Paint _scratch = Paint();

  // A petal's fill gradient never changes, so its shader is built once.
  // Rebuilding a LinearGradient shader for every particle on every frame was
  // the most expensive thing this layer did.
  final Map<AmbientParticle, Shader> _fillShaders =
      Map<AmbientParticle, Shader>.identity();
  final Map<AmbientParticle, Paint> _glowPaints =
      Map<AmbientParticle, Paint>.identity();

  Shader _fillShader(AmbientParticle particle, _PetalSprite sprite) {
    return _fillShaders.putIfAbsent(particle, () {
      final opacity = particle.opacity;
      // Rose-upgrade contrast (UI 2.3.1) only applies to presets that opted
      // in; every other preset keeps the pre-upgrade gradient constants so
      // its golden baseline stays pixel-identical.
      final roseDetail = config.silhouetteVariants;
      final light = Color.lerp(sprite.tint, Colors.white, roseDetail ? 0.10 : 0.18)!;
      final deep = Color.lerp(
        sprite.tint,
        ShuoAccents.roseDeepInk,
        roseDetail
            ? (particle.isNear ? 0.72 : 0.62)
            : (particle.isNear ? 0.66 : 0.50),
      )!;
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          light.withValues(alpha: opacity),
          sprite.tint.withValues(alpha: opacity),
          deep.withValues(alpha: opacity),
        ],
        stops: const [0.0, 0.30, 1.0],
      ).createShader(sprite.bounds);
    });
  }

  Map<String, _PetalSprite> _buildSprites() {
    final sprites = <String, _PetalSprite>{};
    for (final particle in particles) {
      final key = '${particle.type.index}:${particle.tintIndex}:${particle.variant}';
      sprites.putIfAbsent(key, () => _spriteFor(particle));
    }
    return sprites;
  }

  _PetalSprite _spriteFor(AmbientParticle particle) {
    final tint = particle.color;
    final roseUpgrade = config.silhouetteVariants;
    // Legacy rose outline for presets that did not opt into the upgrade (us
    // keeps its pre-2.3.1 silhouette); variants 0..2 are the upgrade shapes.
    final path = _pathFor(
      particle.type,
      roseUpgrade ? particle.variant : (particle.variant == 0 ? -1 : particle.variant),
    );
    final bounds = path.getBounds();
    final deep = Color.lerp(tint, ShuoAccents.roseDeepInk, 0.34)!;
    final highlight = _highlightFor(particle.type, path);
    final isRose = particle.type == AmbientParticleType.rosePetal;
    return _PetalSprite(
      path: path,
      highlight: highlight,
      bounds: bounds,
      tint: tint,
      rimColor: deep.withValues(alpha: 0.62),
      // Translucent rim light: a wide, faint stroke in a lifted tint that
      // reads as light passing through the petal edge.
      edgeLight: Color.lerp(tint, Colors.white, 0.5),
      veins: isRose && roseUpgrade ? _roseVeins(particle.variant) : null,
      foldLine: particle.type == AmbientParticleType.paperSlip
          ? (Path()
              ..moveTo(0.24, -0.50)
              ..lineTo(0.24, -0.30)
              ..lineTo(0.44, -0.30))
          : isRose && roseUpgrade
          ? _roseBaseFold()
          : null,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (particles.isEmpty) return;
    final elapsed = clock.seconds;
    for (final particle in particles) {
      final center = ambientPosition(
        particle: particle,
        viewport: viewport,
        elapsed: elapsed,
        travelFraction: config.travelFraction,
      );
      if (center.dy < -particle.size * 4 ||
          center.dy > viewport.height + particle.size * 4) {
        continue;
      }
      if (center.dx < -particle.size * 4 ||
          center.dx > viewport.width + particle.size * 4) {
        continue;
      }
      canvas.save();
      canvas.translate(center.dx, center.dy);
      if (particle.type == AmbientParticleType.glow) {
        _drawGlow(canvas, particle);
        canvas.restore();
        continue;
      }
      canvas.rotate(ambientRotation(particle: particle, elapsed: elapsed));
      final flip = ambientFlip(particle: particle, elapsed: elapsed);
      canvas.scale(particle.size * flip, particle.size);
      final sprite =
          _sprites['${particle.type.index}:${particle.tintIndex}:${particle.variant}']!;
      final edgeNorm = ((center.dx / viewport.width) - 0.5).abs() * 2;
      // Petals bowing past the page margin dissolve instead of popping out.
      final roseDetail = config.silhouetteVariants;
      final opacity = roseDetail
          ? particle.opacity *
                (1.0 - ((edgeNorm - 0.86) / 0.16).clamp(0.0, 1.0))
          : particle.opacity;
      // A whisper of a shadow keeps the near petals from looking pasted flat.
      if (particle.isNear) {
        _scratch
          ..color = ShuoAccents.roseDeepShade.withValues(alpha: 0.14 * opacity)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.06);
        canvas.save();
        canvas.translate(0.02, 0.05);
        canvas.drawPath(sprite.path, _scratch);
        canvas.restore();
        _scratch.maskFilter = null;
      }
      // Alpha is baked into the gradient itself: a ColorFilter-modulate pass
      // left this fill effectively transparent on device.
      _scratch
        ..shader = _fillShader(particle, sprite)
        ..colorFilter = null
        ..maskFilter = null;
      canvas.drawPath(sprite.path, _scratch);
      _scratch.shader = null;
      // Inner light along the upper edge.
      _scratch
        ..color = Colors.white.withValues(alpha: 0.14 * opacity)
        ..style = PaintingStyle.fill;
      canvas.drawPath(sprite.highlight, _scratch);
      // Hairline rim keeps the silhouette crisp on cream.
      _scratch
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.030
        ..color = sprite.rimColor.withValues(alpha: opacity);
      canvas.drawPath(sprite.path, _scratch);
      final fold = sprite.foldLine;
      if (fold != null) {
        _scratch
          ..color = Colors.white
              .withValues(alpha: (roseDetail ? 0.42 : 0.34) * opacity)
          ..strokeWidth = 0.02;
        canvas.drawPath(fold, _scratch);
      }
      // Fine veins read as the petal's inner structure on the near layer.
      final veins = sprite.veins;
      if (veins != null) {
        _scratch
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.016
          ..color = sprite.rimColor.withValues(alpha: 0.55 * opacity);
        canvas.drawPath(veins, _scratch);
      }
      if (roseDetail) {
        // A wide, very faint light stroke outside the rim = translucency.
        _scratch
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.060
          ..color = sprite.edgeLight!.withValues(alpha: 0.18 * opacity);
        canvas.drawPath(sprite.path, _scratch);
      }
      _scratch.style = PaintingStyle.fill;
      canvas.restore();
    }
  }

  void _drawGlow(Canvas canvas, AmbientParticle particle) {
    final paint = _glowPaints.putIfAbsent(particle, () {
      return Paint()
        ..shader = RadialGradient(
          colors: [
            particle.color.withValues(alpha: particle.opacity),
            particle.color.withValues(alpha: 0),
          ],
        ).createShader(
          Rect.fromCircle(center: Offset.zero, radius: particle.size),
        );
    });
    canvas.drawCircle(Offset.zero, particle.size, paint);
  }

  Path _highlightFor(AmbientParticleType type, Path path) {
    final matrix = Matrix4.identity()
      ..translateByDouble(-0.02, -0.16, 0, 1)
      ..scaleByDouble(0.62, 0.20, 1, 1);
    final transformed = path.transform(matrix.storage);
    return transformed;
  }

  Path _pathFor(AmbientParticleType type, int variant) {
    switch (type) {
      case AmbientParticleType.rosePetal:
        // Legacy pre-2.3.1 outline (variant -1): kept verbatim so presets
        // that did not opt into the upgrade render pixel-identically.
        if (variant == -1) {
          return Path()
            ..moveTo(0.02, -0.54)
            ..cubicTo(0.28, -0.54, 0.50, -0.34, 0.50, -0.08)
            ..cubicTo(0.50, 0.18, 0.30, 0.44, 0.06, 0.52)
            ..cubicTo(0.00, 0.55, -0.06, 0.53, -0.09, 0.47)
            ..cubicTo(-0.20, 0.24, -0.50, 0.10, -0.52, -0.12)
            ..cubicTo(-0.54, -0.36, -0.26, -0.54, 0.02, -0.54)
            ..close();
        }
        // Three silhouettes so petals never read as clones: v0 curled and
        // asymmetric, v1 its mirror, v2 a rounder fan with a shorter tip.
        final path = switch (variant) {
          2 => Path()
            ..moveTo(0.00, -0.46)
            ..cubicTo(0.26, -0.44, 0.50, -0.24, 0.52, 0.02)
            ..cubicTo(0.54, 0.24, 0.36, 0.46, 0.10, 0.54)
            ..cubicTo(0.02, 0.56, -0.04, 0.56, -0.10, 0.52)
            ..cubicTo(-0.34, 0.42, -0.52, 0.20, -0.50, -0.02)
            ..cubicTo(-0.48, -0.26, -0.28, -0.44, 0.00, -0.46)
            ..close(),
          _ => Path()
            ..moveTo(0.05, -0.56)
            ..cubicTo(0.30, -0.50, 0.50, -0.28, 0.49, -0.02)
            ..cubicTo(0.48, 0.14, 0.42, 0.24, 0.36, 0.34)
            ..cubicTo(0.30, 0.44, 0.18, 0.54, 0.03, 0.56)
            ..cubicTo(-0.12, 0.54, -0.22, 0.44, -0.27, 0.32)
            ..cubicTo(-0.32, 0.20, -0.46, 0.12, -0.49, -0.06)
            ..cubicTo(-0.52, -0.30, -0.30, -0.50, 0.05, -0.56)
            ..close(),
        };
        return variant == 1 ? _mirrorPath(path) : path;
      case AmbientParticleType.cherryPetal:
        final path = Path()
          ..moveTo(0, 0.52)
          ..cubicTo(-0.30, 0.36, -0.48, 0.00, -0.34, -0.30)
          ..cubicTo(-0.24, -0.50, -0.06, -0.46, -0.02, -0.28)
          ..quadraticBezierTo(0, -0.22, 0.02, -0.28)
          ..cubicTo(0.06, -0.46, 0.24, -0.50, 0.34, -0.30)
          ..cubicTo(0.48, 0.00, 0.30, 0.36, 0, 0.52)
          ..close();
        return variant.isOdd ? _mirrorPath(path) : path;
      case AmbientParticleType.thinPetal:
        return Path()
          ..moveTo(0, 0.55)
          ..cubicTo(-0.10, 0.20, -0.20, -0.10, -0.06, -0.42)
          ..cubicTo(-0.02, -0.52, 0.07, -0.52, 0.09, -0.42)
          ..cubicTo(0.17, -0.10, 0.09, 0.20, 0, 0.55)
          ..close();
      case AmbientParticleType.heart:
        return Path()
          ..moveTo(0, 0.35)
          ..cubicTo(-0.55, 0.02, -0.42, -0.42, -0.12, -0.30)
          ..cubicTo(-0.04, -0.26, 0.00, -0.20, 0, -0.14)
          ..cubicTo(0.00, -0.20, 0.04, -0.26, 0.12, -0.30)
          ..cubicTo(0.42, -0.42, 0.55, 0.02, 0, 0.35)
          ..close();
      case AmbientParticleType.paperSlip:
        return Path()
          ..moveTo(-0.42, -0.50)
          ..lineTo(0.24, -0.50)
          ..lineTo(0.44, -0.30)
          ..lineTo(0.44, 0.50)
          ..lineTo(-0.42, 0.50)
          ..close();
      case AmbientParticleType.glow:
        return Path()..addOval(const Rect.fromLTWH(-0.5, -0.5, 1, 1));
    }
  }

  /// Mirrored silhouette, so the tucked edge alternates sides.
  Path _mirrorPath(Path path) {
    final matrix = Matrix4.identity()..scaleByDouble(-1.0, 1.0, 1.0, 1.0);
    return path.transform(matrix.storage);
  }

  /// Hairline inner structure for rose petals: a midrib plus two soft side
  /// veins curving toward the shoulders.
  Path _roseVeins(int variant) {
    final path = Path()
      ..moveTo(0.02, -0.42)
      ..quadraticBezierTo(0.07, -0.04, 0.02, 0.42)
      ..moveTo(0.04, -0.08)
      ..quadraticBezierTo(0.22, -0.12, 0.36, -0.24)
      ..moveTo(0.00, 0.08)
      ..quadraticBezierTo(-0.20, 0.04, -0.34, -0.10);
    return variant == 1 ? _mirrorPath(path) : path;
  }

  /// A faint light crescent where the petal curls at its base.
  Path _roseBaseFold() => Path()
    ..moveTo(-0.16, 0.30)
    ..quadraticBezierTo(0.02, 0.44, 0.20, 0.30)
    ..quadraticBezierTo(0.02, 0.50, -0.16, 0.30)
    ..close();

  @override
  bool shouldRepaint(_AmbientPainter oldDelegate) {
    return oldDelegate.animate != animate ||
        oldDelegate.particles != particles ||
        oldDelegate.viewport != viewport ||
        oldDelegate.config != config;
  }
}
