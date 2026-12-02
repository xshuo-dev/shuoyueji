import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import '../design/shuo_motion.dart';
import '../scenes/ambient_scene_art.dart';
import '../scenes/raster_scene_animations.dart';
import '../scenes/scene_art_assets.dart';
import '../scenes/scene_elapsed_animation.dart';
import '../scenes/scene_kind.dart';

/// Full-bleed, layered backgrounds for the home and calendar pages.
///
/// Static far/middle/near art is painted once inside a [RepaintBoundary]; the
/// environmental light, moon water and stardust are separate animated layers.
/// Every animated layer pauses in the background, on a hidden tab, when the
/// global switch is off, and when the platform asks for reduced motion.
enum DreamyScene { sunsetMeadow, moonLake, starryNight }

class DreamySceneBackdrop extends StatefulWidget {
  const DreamySceneBackdrop({
    super.key,
    required this.scene,
    this.child,
    this.motionEnabled = true,
  });

  final DreamyScene scene;
  final Widget? child;
  final bool motionEnabled;

  @override
  State<DreamySceneBackdrop> createState() => _DreamySceneBackdropState();
}

class _DreamySceneBackdropState extends State<DreamySceneBackdrop>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 30),
  );
  late final ElapsedSceneAnimation _elapsed = ElapsedSceneAnimation(
    _controller,
    maxFps: 30,
    cycleSeconds: 30,
  );

  /// Stardust and the milky-way sweep read the raw 0..1 phase; capping the
  /// phase view keeps them at the scene frame rate instead of the display rate.
  late final FpsCappedAnimation _phase = FpsCappedAnimation(
    _controller,
    maxFps: 30,
    cycleSeconds: 30,
  );
  bool _appActive = true;

  bool get _reduceMotion => shuoReduceMotion(context);

  bool get _shouldAnimate =>
      widget.motionEnabled &&
      !_reduceMotion &&
      _appActive &&
      TickerMode.valuesOf(context).enabled;

  SceneKind get _artKind => switch (widget.scene) {
    DreamyScene.sunsetMeadow => SceneKind.roseGarden,
    DreamyScene.moonLake => SceneKind.moonLake,
    DreamyScene.starryNight => SceneKind.milkyWay,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncTicker();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTicker();
  }

  @override
  void didUpdateWidget(DreamySceneBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    _syncTicker();
    if (mounted) setState(() {});
  }

  void _syncTicker() {
    if (!mounted) return;
    if (_shouldAnimate) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _phase.dispose();
    _elapsed.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: Image.asset(
                  SceneArtAssets.pathFor(_artKind),
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  filterQuality: FilterQuality.high,
                  gaplessPlayback: true,
                  errorBuilder: (context, error, stackTrace) => CustomPaint(
                    painter: AmbientSceneArt(kind: _artKind, isDark: isDark),
                    isComplex: true,
                    willChange: false,
                  ),
                ),
              ),
              if (isDark)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ColoredBox(
                      // The moonlit-lake plate is already a night scene
                      // authored for both themes; only a whisper of
                      // unification is needed in dark mode.
                      color: AppTheme.deepNight.withValues(alpha: 0.14),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (_shouldAnimate) ...[
          RepaintBoundary(
            child: CustomPaint(
              painter: AmbientEnvironmentPainter(
                scene: widget.scene == DreamyScene.sunsetMeadow
                    ? DreamyEnvironmentScene.sunset
                    : DreamyEnvironmentScene.moonlight,
                animation: _elapsed,
              ),
              isComplex: false,
              willChange: true,
            ),
          ),
          if (widget.scene == DreamyScene.moonLake) ...[
            RepaintBoundary(
              child: CustomPaint(
                painter: RasterMoonWaterPainter(
                  animation: _elapsed,
                  // Keep in sync with MoonlitLakePlatePainter: moon centre
                  // (0.63w, 0.085h), water line 0.60h.
                  moonXFraction: 0.63,
                  moonYFraction: 0.085,
                  waterTopFraction: 0.60,
                  reflectionBottomFraction: 0.92,
                ),
                isComplex: true,
                willChange: true,
              ),
            ),
            RepaintBoundary(
              child: CustomPaint(
                painter: StardustPainter(animation: _phase),
                isComplex: false,
                willChange: true,
              ),
            ),
          ],
          if (widget.scene == DreamyScene.starryNight)
            RepaintBoundary(
              child: CustomPaint(
                painter: RasterMilkyWayPainter(animation: _phase),
                isComplex: true,
                willChange: true,
              ),
            ),
        ],
        widget.child ?? const SizedBox.shrink(),
      ],
    );
  }
}
