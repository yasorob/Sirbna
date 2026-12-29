import 'package:flutter/material.dart';

import '../theme.dart';
import 'brand_paths.dart';

/// The full logo: pin, سربنا and Sirbna.
class SirbnaLogo extends StatelessWidget {
  const SirbnaLogo({
    super.key,
    required this.width,
    this.pinColor = SirbnaColors.teal,
    this.wordColor = SirbnaColors.navy,
  });

  final double width;
  final Color pinColor;
  final Color wordColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'سربنا',
      image: true,
      child: CustomPaint(
        size: Size(width, width * logoBounds.height / logoBounds.width),
        painter: _LogoPainter(pinColor, wordColor),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.pinColor, this.wordColor);

  final Color pinColor;
  final Color wordColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / logoBounds.width);
    canvas.translate(-logoBounds.left, -logoBounds.top);
    canvas.drawPath(logoPinPath(), Paint()..color = pinColor);
    canvas.drawPath(logoWordsPath(), Paint()..color = wordColor);
  }

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.pinColor != pinColor || old.wordColor != wordColor;
}

/// The pin on its own. With [solid], the bird is left out so that a letter
/// can sit inside it.
class SirbnaPin extends StatelessWidget {
  const SirbnaPin({
    super.key,
    required this.height,
    required this.color,
    this.solid = false,
    this.raised = false,
  });

  final double height;
  final Color color;
  final bool solid;

  /// Adds a white edge and a soft shadow, to stand out on a map.
  final bool raised;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(height * 200 / 281, height),
      painter: _PinPainter(color, solid, raised),
    );
  }
}

class _PinPainter extends CustomPainter {
  _PinPainter(this.color, this.solid, this.raised);

  final Color color;
  final bool solid;
  final bool raised;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.height / 281);
    if (raised) {
      final outline = solidPinPath();
      canvas
        ..drawShadow(outline, SirbnaColors.navy, 5, true)
        ..drawPath(
          outline,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 18
            ..strokeJoin = StrokeJoin.round,
        );
    }
    canvas.drawPath(
      solid ? solidPinPath() : birdPinPath(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_PinPainter old) =>
      old.color != color || old.solid != solid || old.raised != raised;
}
