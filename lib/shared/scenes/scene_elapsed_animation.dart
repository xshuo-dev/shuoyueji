import 'package:flutter/material.dart';

/// Time-based frame budget shared by every scene clock.
///
/// Scene painters only need ~30 samples a second, but the host controller ticks
/// at the display refresh rate (60, 90 or 120Hz). Capping here keeps the motion
/// identical while cutting the repaint budget by half to three quarters on the
/// high-refresh devices that hurt most.
///
/// The budget is fed with animation time, never a wall clock, so a widget test
/// that pumps a frame gets the same sample it would get on a device.
class SceneFrameGate {
  SceneFrameGate({this.maxFps = 30}) : _step = 1 / maxFps;

  final int maxFps;
  final double _step;
  double _accrued = 0;

  /// Accrues [seconds] and reports whether a sample is due.
  bool accrue(double seconds) {
    _accrued += seconds;
    if (_accrued < _step) return false;
    _accrued -= _step;
    // A long stall (hidden tab, debugger pause, app resume) must not release a
    // burst of frames afterwards; drop the backlog instead.
    if (_accrued > _step * 4) _accrued = 0;
    return true;
  }

  /// Clears the backlog; call when the underlying ticker restarts from zero.
  void reset() => _accrued = 0;
}

/// Converts a 0..1 phase delta into elapsed seconds for [SceneFrameGate].
mixin _PhaseTime {
  double get cycleSeconds;

  double _lastSource = 0;
  bool _hasSource = false;

  /// Returns the elapsed seconds carried by the current phase tick.
  double phaseDelta(double next) {
    if (!_hasSource) {
      _hasSource = true;
      _lastSource = next;
      return 0;
    }
    var delta = next - _lastSource;
    if (delta < 0) delta += 1;
    _lastSource = next;
    return delta * cycleSeconds;
  }
}

/// Forwards [source]'s value but emits at most [maxFps] times per second.
///
/// Use this for painters that read the raw 0..1 phase: they keep the exact same
/// phase, they simply get sampled at the scene frame rate instead of the
/// display frame rate.
class FpsCappedAnimation extends Animation<double> with _PhaseTime {
  FpsCappedAnimation(this._source, {this.maxFps = 30, this.cycleSeconds = 30})
    : _gate = SceneFrameGate(maxFps: maxFps) {
    _source.addListener(_onSourceTick);
  }

  final Animation<double> _source;
  final int maxFps;

  /// Seconds the source needs for one 0..1 cycle. Only used to turn a phase
  /// delta into real time for the frame budget.
  @override
  final double cycleSeconds;

  final SceneFrameGate _gate;
  final ValueNotifier<double> _value = ValueNotifier<double>(0);

  @override
  double get value => _value.value;

  @override
  AnimationStatus get status => _source.status;

  void _onSourceTick() {
    if (!_gate.accrue(phaseDelta(_source.value))) return;
    _value.value = _source.value;
  }

  @override
  void addListener(VoidCallback listener) => _value.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _value.removeListener(listener);

  @override
  void addStatusListener(AnimationStatusListener listener) =>
      _source.addStatusListener(listener);

  @override
  void removeStatusListener(AnimationStatusListener listener) =>
      _source.removeStatusListener(listener);

  void dispose() {
    _source.removeListener(_onSourceTick);
    _value.dispose();
  }
}

/// Monotonic, FPS-capped scene time in seconds.
///
/// [AnimationController.repeat] exposes a 0..1 phase, while the scene painters
/// use physical seconds for speed, twinkle periods and particle life cycles.
/// This adapter unwraps the phase into continuous seconds and caps the repaint
/// rate at [maxFps], so no scene jumps at the controller seam either.
class ElapsedSceneAnimation extends Animation<double> with _PhaseTime {
  ElapsedSceneAnimation(this._source, {this.maxFps = 30, this.cycleSeconds = 30})
    : _gate = SceneFrameGate(maxFps: maxFps) {
    _source.addListener(_onSourceTick);
  }

  final Animation<double> _source;
  final int maxFps;

  /// Seconds one full 0..1 sweep of the source takes. Keeping it explicit stops
  /// a controller duration change from silently rescaling every scene speed.
  @override
  final double cycleSeconds;

  final SceneFrameGate _gate;
  final ValueNotifier<double> _value = ValueNotifier<double>(0);
  double _elapsed = 0;

  @override
  double get value => _value.value;

  @override
  AnimationStatus get status => _source.status;

  void _onSourceTick() {
    final seconds = phaseDelta(_source.value);
    _elapsed += seconds;
    if (!_gate.accrue(seconds)) return;
    _value.value = _elapsed;
  }

  @override
  void addListener(VoidCallback listener) => _value.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _value.removeListener(listener);

  @override
  void addStatusListener(AnimationStatusListener listener) =>
      _source.addStatusListener(listener);

  @override
  void removeStatusListener(AnimationStatusListener listener) =>
      _source.removeStatusListener(listener);

  void dispose() {
    _source.removeListener(_onSourceTick);
    _value.dispose();
  }
}
