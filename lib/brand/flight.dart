import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'bird.dart';
import 'sirbna_logo.dart';

/// For a page with nothing on it yet: a bird flies its path once, and lands at
/// a gold pin.
class EmptyFlight extends StatelessWidget {
  const EmptyFlight({super.key, required this.text});

  static const _size = Size(250, 120);

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return LayoutBuilder(
      builder: (context, box) {
        // With little room, the words come first.
        final small = box.maxHeight < 280;
        return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(small ? 12 : 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!small)
            SizedBox.fromSize(
              size: _size,
              child: Stack(
                children: [
                  const Positioned(
                    left: 194,
                    top: 20,
                    child: SirbnaPin(height: 62, color: SirbnaColors.gold),
                  ),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 2600),
                    curve: Curves.easeInOutCubic,
                    builder: (context, t, _) => CustomPaint(
                      size: _size,
                      painter: _FlightPainter(
                        t,
                        palette.accent.withValues(alpha: 0.45),
                        palette.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!small) const SizedBox(height: 14),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodyLarge
                    ?.copyWith(color: palette.muted),
              ),
            ),
          ],
        ),
      ),
    );
      },
    );
  }
}

class _FlightPainter extends CustomPainter {
  const _FlightPainter(this.t, this.trail, this.bird);

  final double t;
  final Color trail;
  final Color bird;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(18, 100)
      ..cubicTo(70, 118, 74, 26, 118, 44)
      ..cubicTo(150, 57, 128, 96, 158, 88)
      ..cubicTo(178, 82, 176, 44, 180, 34);
    final ui.PathMetric line = path.computeMetrics().first;
    final flown = line.length * t;
    final dash = Paint()
      ..color = trail
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var at = 0.0; at < flown - 14; at += 11) {
      canvas.drawPath(line.extractPath(at, min(at + 4, flown - 14)), dash);
    }
    final spot = line.getTangentForOffset(flown);
    if (spot == null) return;
    canvas
      ..save()
      ..translate(spot.position.dx - 19, spot.position.dy - 15)
      ..scale(0.38)
      ..drawPath(
        birdPath(lift: (sin(t * pi * 10) * 0.5 + 0.5) * (1 - t)),
        Paint()..color = bird,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_FlightPainter old) => old.t != t || old.bird != bird;
}
