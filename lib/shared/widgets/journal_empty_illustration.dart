import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import 'page_visual_language.dart';
import '../design/shuo_accents.dart';

/// A small paper keepsake, drawn locally without implying a user photograph.
class JournalEmptyIllustration extends StatelessWidget {
  const JournalEmptyIllustration({
    super.key,
    this.icon = Icons.favorite_border,
  });

  /// Slightly lifted maroon so the envelope reads on a night surface.
  ///
  /// The light palette draws it in blushMist, which has plenty of separation
  /// from paper; the old dark fill sat almost on the card colour and the
  /// illustration disappeared.
  static const Color envelopeFillDark = ShuoAccents.envelopeFillDark;

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(
      child: SizedBox(
        width: 128,
        height: 101,
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Positioned(
              right: 1,
              top: 1,
              child: BotanicalSprig(size: 86, opacity: 0.6),
            ),
            Positioned(
              top: 8,
              child: Transform.rotate(
                angle: -0.12,
                child: Container(
                  width: 64,
                  height: 72,
                  decoration: BoxDecoration(
                    color: dark ? AppTheme.nightElevated : AppTheme.paper,
                    border: Border.all(
                      color: dark ? AppTheme.nightBorder : AppTheme.hairline,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Icon(
                    icon,
                    size: 24,
                    color: dark ? AppTheme.darkBlushAccent : AppTheme.rose,
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 2,
              child: CustomPaint(
                size: const Size(102, 58),
                painter: _EnvelopePainter(dark),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EnvelopePainter extends CustomPainter {
  const _EnvelopePainter(this.dark);
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(5),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..color = dark
            ? JournalEmptyIllustration.envelopeFillDark
            : AppTheme.blushMist,
    );
    final line = Paint()
      ..color = (dark ? AppTheme.darkBlushAccent : AppTheme.blush).withValues(
        alpha: dark ? 0.95 : 0.8,
      )
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawRRect(rect, line);
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height * 0.62)
        ..lineTo(size.width, 0),
      line,
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height)
        ..lineTo(size.width * 0.35, size.height * 0.45),
      line,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width, size.height)
        ..lineTo(size.width * 0.65, size.height * 0.45),
      line,
    );
  }

  @override
  bool shouldRepaint(_EnvelopePainter oldDelegate) => oldDelegate.dark != dark;
}
