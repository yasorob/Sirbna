import 'package:flutter/material.dart';

/// The bird that cuts through the logo's pin. Drawn in a 100 x 60 box.
///
/// [lift] moves the wings: 0 is the logo's shape, 1 is wings raised.
Path birdPath({double lift = 0}) {
  final tip = 8 - lift * 16;
  final bend = lift * 7;
  return Path()
    ..moveTo(50, 60)
    ..cubicTo(44, 34 - bend / 2, 26, 14 - bend, 0, tip)
    ..cubicTo(24, -bend, 42, 8 - bend / 2, 50, 24)
    ..cubicTo(58, 8 - bend / 2, 76, -bend, 100, tip)
    ..cubicTo(74, 14 - bend, 56, 34 - bend / 2, 50, 60)
    ..close();
}

class Bird extends StatelessWidget {
  const Bird({super.key, required this.width, required this.color});

  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size(width, width * 0.6),
        painter: _BirdPainter(color),
      );
}

class _BirdPainter extends CustomPainter {
  const _BirdPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..scale(size.width / 100)
    ..drawPath(birdPath(), Paint()..color = color);

  @override
  bool shouldRepaint(_BirdPainter old) => old.color != color;
}
