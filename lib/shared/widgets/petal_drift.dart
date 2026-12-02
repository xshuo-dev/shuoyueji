import 'package:flutter/material.dart';

import 'ambient_effect.dart';
import '../design/shuo_accents.dart';

/// Cream-rose petal drifting over a page.
///
/// The home page recipe now lives in [AmbientPreset.home]; this file keeps the
/// original petal-facing API so existing callers and tests stay stable while
/// the four tabs share one painter and ticker.
const Color petalBaseColor = ShuoAccents.petalRose;

/// Slightly lighter/darker variants in the same rose family; neon pink is
/// explicitly out of scope.
const List<Color> petalTintPalette = ambientTintPalette;

class PetalParticle {
  const PetalParticle({
    required this.lane,
    required this.size,
    required this.opacity,
    required this.fallSeconds,
    required this.swayAmplitude,
    required this.swayCycles,
    required this.spinTurns,
    required this.phase,
    required this.tintIndex,
  });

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

  Color get color => petalTintPalette[tintIndex % petalTintPalette.length];

  AmbientParticle toAmbient([
    AmbientParticleType type = AmbientParticleType.rosePetal,
  ]) => AmbientParticle(
    type: type,
    lane: lane,
    size: size,
    opacity: opacity,
    fallSeconds: fallSeconds,
    swayAmplitude: swayAmplitude,
    swayCycles: swayCycles,
    spinTurns: spinTurns,
    phase: phase,
    tintIndex: tintIndex,
  );
}

AmbientParticle _toAmbient(PetalParticle petal) => petal.toAmbient();

PetalParticle _fromAmbient(AmbientParticle particle) => PetalParticle(
  lane: particle.lane,
  size: particle.size,
  opacity: particle.opacity,
  fallSeconds: particle.fallSeconds,
  swayAmplitude: particle.swayAmplitude,
  swayCycles: particle.swayCycles,
  spinTurns: particle.spinTurns,
  phase: particle.phase,
  tintIndex: particle.tintIndex,
);

/// Builds a deterministic set of home petals for [viewport].
List<PetalParticle> buildPetals({required Size viewport, int seed = 20261023}) {
  return buildAmbientParticles(
    AmbientPreset.home,
    viewport: viewport,
    seed: seed,
  ).map(_fromAmbient).toList();
}

/// Position of the petal centre at [elapsed] seconds. Loops forever.
Offset petalPosition({
  required PetalParticle petal,
  required Size viewport,
  required double elapsed,
}) => ambientPosition(
  particle: _toAmbient(petal),
  viewport: viewport,
  elapsed: elapsed,
);

double petalRotation({required PetalParticle petal, required double elapsed}) =>
    ambientRotation(particle: _toAmbient(petal), elapsed: elapsed);

bool shouldAnimatePetals({
  required bool enabled,
  required bool reduceMotion,
  required bool visible,
}) => shouldAnimateAmbient(
  enabled: enabled,
  reduceMotion: reduceMotion,
  visible: visible,
);

/// Non-interactive petal layer for the home page.
///
/// Place it as a top-most [Positioned.fill] child. It never absorbs a gesture
/// and only repaints its own layer.
class PetalDriftOverlay extends StatelessWidget {
  const PetalDriftOverlay({super.key, required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) =>
      AmbientEffectOverlay(config: AmbientPreset.home, enabled: enabled);
}
