import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Unified reduced-motion resolution for every **scene** surface in the app:
/// the romantic backgrounds, the ambient particle layer, page transitions.
///
/// Both sources are consulted and either one asking for less motion wins. The
/// platform flag matters because a synthetic [MediaQuery] cannot be trusted to
/// carry it; a MediaQuery that explicitly asks for reduced motion must win too.
///
/// Widget chrome (loading glyphs, small icons) is a different question: there
/// the nearest MediaQuery is authoritative, so a test can drive both branches.
/// Those call sites read `MediaQuery.disableAnimations` directly on purpose.
///
/// Keep this the single decision point for scenes: no surface may re-implement
/// its own reduce-motion check.
bool shuoReduceMotion(BuildContext context) {
  if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) return true;
  return SchedulerBinding
      .instance
      .platformDispatcher
      .accessibilityFeatures
      .disableAnimations;
}

/// Collapses [duration] to zero when the user asked for reduced motion, so a
/// caller can keep one code path and still respect the setting.
Duration shuoMotionDuration(BuildContext context, Duration duration) =>
    shuoReduceMotion(context) ? Duration.zero : duration;
