import 'package:flutter/foundation.dart';

/// Lightweight startup probe.
///
/// `perfStart` is captured when the isolate starts running [main]; the
/// marks below are printed to logcat so a cold start can be timed on a
/// device without shipping any user-visible instrumentation. Logs are
/// plain [debugPrint] lines, they carry no personal data and are ignored
/// by the UI.
///
/// Usage: `adb logcat -s flutter | grep '\[Perf\]'`.
final DateTime perfStart = DateTime.now();

void perfMark(String label) {
  final ms = DateTime.now().difference(perfStart).inMilliseconds;
  debugPrint('[Perf] $label=${ms}ms');
}
