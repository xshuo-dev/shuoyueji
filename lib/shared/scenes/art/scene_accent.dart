import 'package:flutter/material.dart';

/// A small, self-contained decorative pass that can be composed on top of a
/// scene painting without editing the shared painters.
///
/// V016-E4 accent layers are intentionally additive and optional: the Lead
/// composes them after the base scene, so a missing/rough accent can never
/// break the page. Implementations must be pure (no timers, no async work) and
/// must resize cleanly — [paint] is called with the current canvas size.
abstract class SceneAccent {
  const SceneAccent();

  /// Paints at most one accent pass. [isDark] matches the app brightness.
  void paint(Canvas canvas, Size size, {required bool isDark});
}

/// Convenience: paint a list of accents in order.
void paintSceneAccents(
  Canvas canvas,
  Size size,
  List<SceneAccent> accents, {
  required bool isDark,
}) {
  for (final accent in accents) {
    accent.paint(canvas, size, isDark: isDark);
  }
}
