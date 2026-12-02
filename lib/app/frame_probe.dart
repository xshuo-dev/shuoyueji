import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Compile-time switch. Enabled only through
/// `--dart-define=UI23_FRAME_PROBE=true`, so a shipped build carries no probe
/// behaviour and pays nothing for it.
const bool _probeRequested = bool.fromEnvironment('UI23_FRAME_PROBE');

/// Frame budget of a 60 Hz display in microseconds.
const int _frameBudgetMicros = 16667;

/// Aggregated frame timings for one reporting window.
class FrameProbeWindow {
  FrameProbeWindow(this.label);

  final String label;
  final List<int> buildMicros = <int>[];
  final List<int> rasterMicros = <int>[];
  int overBudgetBuild = 0;
  int overBudgetRaster = 0;

  void add(FrameTiming timing) {
    final build = timing.buildDuration.inMicroseconds;
    final raster = timing.rasterDuration.inMicroseconds;
    buildMicros.add(build);
    rasterMicros.add(raster);
    if (build > _frameBudgetMicros) {
      overBudgetBuild++;
    }
    if (raster > _frameBudgetMicros) {
      overBudgetRaster++;
    }
  }

  static int _percentile(List<int> values, double p) {
    if (values.isEmpty) {
      return 0;
    }
    final sorted = List<int>.of(values)..sort();
    return sorted[((sorted.length - 1) * p).round()];
  }

  static String _ms(int micros) => (micros / 1000).toStringAsFixed(1);

  String summary() {
    if (buildMicros.isEmpty) {
      return '[frame-probe] $label frames=0';
    }
    final worstBuild = buildMicros.reduce((a, b) => a > b ? a : b);
    final worstRaster = rasterMicros.reduce((a, b) => a > b ? a : b);
    final count = buildMicros.length;
    final jankyBuild = (overBudgetBuild * 100 / count).toStringAsFixed(1);
    return '[frame-probe] $label frames=$count '
        'build_ms p50=${_ms(_percentile(buildMicros, 0.5))} '
        'p90=${_ms(_percentile(buildMicros, 0.9))} '
        'p99=${_ms(_percentile(buildMicros, 0.99))} '
        'max=${_ms(worstBuild)} '
        'raster_ms p50=${_ms(_percentile(rasterMicros, 0.5))} '
        'p90=${_ms(_percentile(rasterMicros, 0.9))} '
        'p99=${_ms(_percentile(rasterMicros, 0.99))} '
        'max=${_ms(worstRaster)} '
        'over_budget_build=$overBudgetBuild($jankyBuild%) '
        'over_budget_raster=$overBudgetRaster';
  }
}

/// Logs frame-timing summaries so a profile build can be measured with nothing
/// but `adb logcat`.
///
/// One integer pair is appended per frame; a single formatted line is printed
/// every [flushInterval] (or as soon as [maxWindow] frames accumulate), so the
/// reporter itself never shows up in the budget it measures.
void installFrameProbe({
  Duration flushInterval = const Duration(seconds: 3),
  int maxWindow = 600,
  String label = 'app',
}) {
  if (!_probeRequested) {
    return;
  }
  var window = FrameProbeWindow(label);
  final pending = <FrameProbeWindow>[];

  void flush() {
    if (window.buildMicros.isEmpty) {
      return;
    }
    pending.add(window);
    window = FrameProbeWindow(label);
    for (final entry in pending) {
      debugPrint(entry.summary());
    }
    pending.clear();
  }

  SchedulerBinding.instance.addTimingsCallback((List<FrameTiming> timings) {
    for (final timing in timings) {
      window.add(timing);
    }
    if (window.buildMicros.length >= maxWindow) {
      flush();
    }
  });

  Timer.periodic(flushInterval, (_) => flush());
  debugPrint('[frame-probe] installed (flush=${flushInterval.inSeconds}s, '
      'label=$label)');
}
