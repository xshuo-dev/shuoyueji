import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import '../../shared/design/shuo_motion.dart';
import 'art/maple_galaxy_accents.dart';
import 'art/rose_moon_accents.dart';
import 'art/scene_accent.dart';
import 'ambient_scene_art.dart';
import 'raster_scene_animations.dart';
import 'scene_animated_painters.dart';
import 'scene_art_assets.dart';
import 'scene_config.dart';
import 'scene_elapsed_animation.dart';
import 'scene_kind.dart';
import 'scene_static_painters.dart';

/// V016-E4 unified scene layer.
///
/// Draws one of the four immersive backgrounds behind a page: a cached static
/// painting plus a single low-cost animated layer. The animated layer stops for
/// reduced motion, the global preference, an inactive bottom tab (the shell's
/// [TickerMode]) and when the app is in the background.
class RomanticSceneBackground extends StatefulWidget {
  const RomanticSceneBackground({
    super.key,
    required this.kind,
    this.animationEnabled = true,
    this.revealOnMount = true,
    this.useRasterArt = false,
    this.enableMotion = true,
  });

  final SceneKind kind;
  final bool animationEnabled;

  /// A short fade-in when the page first mounts (tab switches feel softer).
  final bool revealOnMount;

  /// E5: draw the authored raster plate instead of the legacy painter art.
  final bool useRasterArt;

  /// E5-01 keeps the static plate still until static visual acceptance.
  final bool enableMotion;

  @override
  State<RomanticSceneBackground> createState() =>
      _RomanticSceneBackgroundState();
}

class _RomanticSceneBackgroundState extends State<RomanticSceneBackground>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 30),
  );
  late final ElapsedSceneAnimation _throttled = ElapsedSceneAnimation(
    _controller,
    maxFps: 30,
    cycleSeconds: 30,
  );
  bool _appActive = true;

  bool get _shouldAnimate =>
      widget.enableMotion &&
      widget.animationEnabled &&
      !_reduceMotion &&
      _appActive;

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
  void didUpdateWidget(RomanticSceneBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    _syncTicker();
    // The animated layer is mounted in build; schedule a rebuild so it comes
    // back when the app returns to the foreground.
    if (mounted) setState(() {});
  }

  bool get _reduceMotion => shuoReduceMotion(context);

  void _syncTicker() {
    final shouldAnimate = _shouldAnimate;
    if (shouldAnimate) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      if (_controller.isAnimating) _controller.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _throttled.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sceneStack = Stack(
      key: ValueKey('scene-${widget.kind.name}'),
      fit: StackFit.expand,
      children: [
        if (widget.useRasterArt)
          _rasterStaticLayer(isDark)
        else
          RepaintBoundary(
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(
                  painter: staticScenePainter(widget.kind, isDark: isDark),
                  isComplex: true,
                  willChange: false,
                ),
                if (_accentsFor(widget.kind).isNotEmpty)
                  CustomPaint(
                    painter: SceneAccentPainter(
                      accents: _accentsFor(widget.kind),
                      isDark: isDark,
                    ),
                    isComplex: true,
                    willChange: false,
                  ),
              ],
            ),
          ),
        if (_shouldAnimate)
          LayoutBuilder(
            builder: (context, constraints) =>
                _buildAnimatedLayer(constraints.biggest),
          ),
        _readabilityScrim(widget.kind, isDark),
      ],
    );
    final scene = RepaintBoundary(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              // Soft painter art tolerates 70% raster; authored plates keep
              // their full resolution so fine texture survives.
              final scale = widget.useRasterArt ? 1.0 : 0.70;
              return FittedBox(
                fit: BoxFit.fill,
                child: SizedBox(
                  width: size.width * scale,
                  height: size.height * scale,
                  child: sceneStack,
                ),
              );
            },
          ),
        ),
      ),
    );
    if (!widget.revealOnMount) return scene;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 620),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(opacity: value, child: child),
      child: scene,
    );
  }

  /// Authored scene plate — the page's material identity.
  ///
  /// The watercolor plate (rose garden, moon lake, autumn maple, milky way) is
  /// what makes each tab feel like a place instead of a stack of cards; the
  /// ambient painters above it only add movement. Dark mode dims the same plate
  /// rather than re-drawing it, so both themes keep identical composition. The
  /// procedural art remains as the fallback when the bundle is missing.
  Widget _rasterStaticLayer(bool isDark) {
    final fallback = RepaintBoundary(
      child: CustomPaint(
        painter: AmbientSceneArt(kind: widget.kind, isDark: isDark),
        isComplex: true,
        willChange: false,
      ),
    );
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Image.asset(
              SceneArtAssets.pathFor(widget.kind),
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              filterQuality: FilterQuality.high,
              gaplessPlayback: true,
              errorBuilder: (context, error, stackTrace) => fallback,
            ),
          ),
          if (isDark)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: AppTheme.deepNight.withValues(alpha: 0.42),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The animated layer only needs the band where movement can be seen; a
  /// smaller raster layer cuts the per-frame fill for the moon and galaxy
  /// scenes without changing the painting itself.
  Widget _buildAnimatedLayer(Size size) {
    final inner = widget.useRasterArt
        ? rasterSceneAnimation(widget.kind, animation: _throttled)
        : animatedScenePainter(widget.kind, animation: _throttled);
    final band = widget.useRasterArt
        ? rasterAnimationBand(widget.kind)
        : SceneConfig.of(widget.kind).animatedBand;
    if (band == null) {
      return RepaintBoundary(
        child: CustomPaint(painter: inner, isComplex: true, willChange: true),
      );
    }
    final rect = Rect.fromLTWH(
      size.width * band.left,
      size.height * band.top,
      size.width * band.width,
      size.height * band.height,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fromRect(
          rect: rect,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _BandScenePainter(
                inner: inner,
                sceneSize: size,
                origin: rect.topLeft,
              ),
              isComplex: true,
              willChange: true,
            ),
          ),
        ),
      ],
    );
  }

  Widget _readabilityScrim(SceneKind kind, bool isDark) {
    if (isDark) return const SizedBox.shrink();
    final needsVeil =
        kind == SceneKind.moonLake || kind == SceneKind.roseGarden;
    if (!needsVeil) return const SizedBox.shrink();
    final painterStrength = kind == SceneKind.moonLake ? 0.82 : 0.72;
    final strength = widget.useRasterArt
        ? painterStrength * (kind == SceneKind.moonLake ? 0.42 : 0.24)
        : painterStrength;
    return Align(
      alignment: Alignment.topLeft,
      child: Container(
        height: 230,
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-1.15, -1.15),
            radius: 1.6,
            colors: [
              ScenePalette.roseCream.withValues(alpha: strength),
              ScenePalette.roseCream.withValues(alpha: strength * 0.72),
              ScenePalette.roseCream.withValues(alpha: 0.0),
            ],
            stops: const [0.0, 0.45, 1.0],
          ),
        ),
      ),
    );
  }
}

/// Accent details composed on top of the cached static painting.
List<SceneAccent> _accentsFor(SceneKind kind) {
  return switch (kind) {
    SceneKind.roseGarden => roseGardenAccents(),
    SceneKind.moonLake => moonLakeAccents(),
    SceneKind.autumnMaple => autumnMapleAccents(),
    SceneKind.milkyWay => milkyWayAccents(),
  };
}

/// Static painting for a scene; cached by the caller's RepaintBoundary.
CustomPainter staticScenePainter(SceneKind kind, {required bool isDark}) {
  return switch (kind) {
    SceneKind.roseGarden => RoseGardenStaticPainter(isDark: isDark),
    SceneKind.moonLake => MoonLakeStaticPainter(isDark: isDark),
    SceneKind.autumnMaple => AutumnMapleStaticPainter(isDark: isDark),
    SceneKind.milkyWay => MilkyWayStaticPainter(isDark: isDark),
  };
}

/// Animated painting for a scene; driven by a single shared controller.
CustomPainter animatedScenePainter(
  SceneKind kind, {
  required Animation<double> animation,
}) {
  return switch (kind) {
    SceneKind.roseGarden => RoseGardenAnimatedPainter(animation: animation),
    SceneKind.moonLake => MoonLakeAnimatedPainter(animation: animation),
    SceneKind.autumnMaple => AutumnMapleAnimatedPainter(animation: animation),
    SceneKind.milkyWay => MilkyWayAnimatedPainter(animation: animation),
  };
}

/// Paints a full-scene animated painter into its own smaller layer.
class _BandScenePainter extends CustomPainter {
  _BandScenePainter({
    required this.inner,
    required this.sceneSize,
    required this.origin,
  }) : super(repaint: (inner as SceneAnimatedPainter).animation);

  final CustomPainter inner;
  final Size sceneSize;
  final Offset origin;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(-origin.dx, -origin.dy);
    inner.paint(canvas, sceneSize);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BandScenePainter oldDelegate) =>
      oldDelegate.inner != inner ||
      oldDelegate.sceneSize != sceneSize ||
      oldDelegate.origin != origin;
}
