import 'package:flutter/material.dart';

import '../theme.dart';

/// The brand pattern: the bird from the pin, repeated as a flock. A rare gold
/// bird stands for the person who has just arrived.
class FlockPattern extends StatelessWidget {
  const FlockPattern({
    super.key,
    this.color = const Color(0xFF1F9C93),
    this.scale = 0.62,
    this.gold = false,
    this.quiet,
    this.child,
  });

  final Color color;
  final double scale;

  /// Off where text lies on top, so that it stays easy to read.
  final bool gold;

  /// The part of the area that is left empty, for a logo to breathe.
  final Rect Function(Size size)? quiet;
  final Widget? child;

  @override
  Widget build(BuildContext context) => ClipRect(
        child: CustomPaint(painter: _FlockPainter(color, scale, gold, quiet), child: child),
      );
}

/// Drawn in a 100 x 60 box.
Path _birdPath() => Path()
  ..moveTo(50, 60)
  ..cubicTo(44, 34, 26, 14, 0, 8)
  ..cubicTo(24, 0, 42, 8, 50, 24)
  ..cubicTo(58, 8, 76, 0, 100, 8)
  ..cubicTo(74, 14, 56, 34, 50, 60)
  ..close();

class _FlockPainter extends CustomPainter {
  _FlockPainter(this.color, this.scale, this.withGold, this.quiet);

  final Color color;
  final double scale;
  final bool withGold;
  final Rect Function(Size size)? quiet;

  @override
  void paint(Canvas canvas, Size size) {
    final bird = _birdPath();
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
