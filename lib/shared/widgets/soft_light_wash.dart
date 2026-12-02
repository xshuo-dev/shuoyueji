import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import '../design/shuo_motion.dart';

/// A very soft radial light patch used to give a page a sense of depth.
///
/// Purely decorative: it never absorbs input, contributes no semantics and
/// stays in the 4-12% alpha range so it reads as "paper catching light" rather
/// than a coloured gradient panel.
class SoftLightWash extends StatelessWidget {
  const SoftLightWash({
    super.key,
    required this.alignment,
    this.color = AppTheme.blush,
    this.size = 420,
    this.opacity = 0.10,
    this.offset = Offset.zero,
  });

  final Alignment alignment;
  final Color color;
  final double size;
  final double opacity;
  final Offset offset;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Align(
          alignment: alignment,
          child: Transform.translate(
            offset: offset,
            child: SizedBox(
              width: size,
              height: size,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      color.withValues(alpha: opacity),
                      color.withValues(alpha: 0),
                    ],
                    stops: const [0.0, 1.0],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One-shot, very restrained entrance for cards on the journal pages.
///
/// 8 logical pixels of rise and a fade over ~260ms — enough to feel composed,
/// not enough to delay reading. Respects the system reduce-motion flag.
///
/// The animation belongs to this widget's own lifecycle, not to a widget tree
/// rebuild: a Realtime refresh replaces every card, and replaying the entrance
/// on each refresh made a live list feel like it was reloading itself. Only a
/// genuinely new card mounts a new [SoftRiseIn], so only that card rises.
class SoftRiseIn extends StatefulWidget {
  const SoftRiseIn({super.key, required this.child});

  final Widget child;

  @override
  State<SoftRiseIn> createState() => _SoftRiseInState();
}

class _SoftRiseInState extends State<SoftRiseIn>
    with SingleTickerProviderStateMixin {
  static const Duration _duration = Duration(milliseconds: 260);
  static const double _rise = 8;

  AnimationController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    if (shuoReduceMotion(context)) return;
    _controller = AnimationController(vsync: this, duration: _duration)
      ..forward();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return widget.child;
    final curve = CurvedAnimation(
      parent: controller,
      curve: Curves.easeOutCubic,
    );
    return AnimatedBuilder(
      animation: curve,
      builder: (context, child) => Opacity(
        opacity: curve.value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, _rise * (1 - curve.value)),
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}
