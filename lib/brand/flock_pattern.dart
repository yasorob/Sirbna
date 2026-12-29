import 'package:flutter/material.dart';

import '../theme.dart';
import 'bird.dart';

/// The brand pattern: the bird from the pin, repeated as a flock. A rare gold
/// bird stands for the person who has just arrived.
class FlockPattern extends StatelessWidget {
  const FlockPattern({
    super.key,
    this.color,
    this.scale = 0.62,
    this.gold = false,
    this.quiet,
    this.child,
  });

  /// Defaults to the pattern on the theme's header color.
  final Color? color;
  final double scale;

  /// Off where text lies on top, so that it stays easy to read.
  final bool gold;

  /// The part of the area that is left empty, for a logo to breathe.
  final Rect Function(Size size)? quiet;
  final Widget? child;

  @override
  Widget build(BuildContext context) => ClipRect(
        child: CustomPaint(
          painter: _FlockPainter(
            color ?? context.palette.headerBird,
            scale,
            gold,
            quiet,
          ),
          child: child,
        ),
      );
}

class _FlockPainter extends CustomPainter {
  _FlockPainter(this.color, this.scale, this.withGold, this.quiet);

  final Color color;
  final double scale;
  final bool withGold;
  final Rect Function(Size size)? quiet;

  @override
  void paint(Canvas canvas, Size size) {
    final bird = birdPath();
    final plain = Paint()..color = color;
    final gold = Paint()..color = SirbnaColors.gold;
    final empty = quiet?.call(size);
    final across = 170 * scale;
    final down = 112 * scale;
    var row = 0;
    for (var y = -30 * scale; y < size.height; y += down, row++) {
      var column = 0;
      final start = -60 * scale + (row.isOdd ? across / 2 : 0);
      for (var x = start; x < size.width; x += across, column++) {
        final box = Rect.fromLTWH(x, y, 100 * scale, 60 * scale);
        if (empty != null && box.overlaps(empty)) continue;
        canvas
          ..save()
          ..translate(x, y)
          ..scale(scale)
          ..drawPath(
            bird,
            withGold && (row * 5 + column * 3) % 17 == 4 ? gold : plain,
          )
          ..restore();
      }
    }
  }

  @override
  bool shouldRepaint(_FlockPainter old) =>
      old.color != color ||
      old.scale != scale ||
      old.withGold != withGold;
}
