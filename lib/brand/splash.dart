import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../theme.dart';
import 'bird.dart';
import 'brand_paths.dart';

/// The opening. It starts exactly like Android's own start screen, a white pin
/// on teal, so the two read as one. A flock flies in and gathers at the pin,
/// the pin takes its place in the logo, and the name appears.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  late bool _done = !widget.enabled;

  @override
  void initState() {
    super.initState();
    if (_done) return;
    _time.addStatusListener((status) {
      if (status == AnimationStatus.completed) setState(() => _done = true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_done || _time.isAnimating) return;
    // Someone who asked their phone for less motion goes straight in.
    if (MediaQuery.disableAnimationsOf(context)) {
      _done = true;
    } else {
      _time.forward();
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (!_done)
          GestureDetector(
            // Nobody has to wait for it.
            onTap: () => setState(() => _done = true),
            child: AnimatedBuilder(
              animation: _time,
              builder: (context, _) => SplashFrame(progress: _time.value),
            ),
          ),
      ],
    );
  }
}

/// One moment of the opening, from 0 to 1.
class SplashFrame extends StatelessWidget {
  const SplashFrame({super.key, required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final line = _part(progress, 0.62, 0.76);
    return Opacity(
      opacity: 1 - _part(progress, 0.92, 1),
      child: Material(
        color: SirbnaColors.teal,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: _SplashPainter(progress)),
            Align(
              alignment: const Alignment(0, 0.26),
              child: Opacity(
                opacity: line,
                child: Text(
                  S.of(context).tagline,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How far through the stretch from [from] to [to] this moment is.
double _part(double t, double from, double to, [Curve curve = Curves.easeOut]) =>
    curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

class _SplashPainter extends CustomPainter {
  const _SplashPainter(this.t);

  final double t;

  /// Where each bird comes from, as an angle and a head start.
  static const _birds = [
    (-0.35, 0.00),
    (0.55, 0.02),
    (1.35, 0.05),
    (2.45, 0.01),
    (3.15, 0.06),
    (3.85, 0.03),
    (4.55, 0.08),
    (5.35, 0.04),
    (-0.95, 0.09),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final logoWidth = math.min(size.width * 0.66, 300).toDouble();
    final scale = logoWidth / logoBounds.width;
    final logoTopLeft = center -
        Offset(logoWidth / 2, logoBounds.height * scale / 2 + size.height * 0.04);

    // The pin, from the middle of the screen to its place in the logo.
    final pin = logoPinPath();
    final from = pin.getBounds();
    final target = Rect.fromLTWH(
      logoTopLeft.dx + (from.left - logoBounds.left) * scale,
      logoTopLeft.dy + (from.top - logoBounds.top) * scale,
      from.width * scale,
      from.height * scale,
    );
    const startHeight = 150.0;
    final start = Rect.fromCenter(
      center: center,
      width: startHeight * from.width / from.height,
      height: startHeight,
    );
    final move = _part(t, 0.42, 0.60, Curves.easeInOutCubic);
    // It gives a little as the flock lands.
    final bump = math.sin(_part(t, 0.34, 0.46, Curves.linear) * math.pi) * 0.12;
    final place = Rect.lerp(start, target, move)!;
    final white = Paint()..color = Colors.white;
    canvas
      ..save()
      ..translate(place.center.dx, place.center.dy)
      ..scale(place.height / from.height * (1 + bump))
      ..translate(-from.center.dx, -from.center.dy)
      ..drawPath(pin, white)
      ..restore();

    // The name follows, sliding out from behind the pin.
    final words = _part(t, 0.50, 0.68);
    if (words > 0) {
      canvas
        ..save()
        ..translate(logoTopLeft.dx - (1 - words) * 24, logoTopLeft.dy)
        ..scale(scale)
        ..translate(-logoBounds.left, -logoBounds.top)
        ..drawPath(
          logoWordsPath(),
          Paint()..color = Colors.white.withValues(alpha: words),
        )
        ..restore();
    }

    for (final (i, (angle, wait)) in _birds.indexed) {
      final fly = _part(t, 0.02 + wait, 0.36 + wait * 0.6, Curves.easeInOutSine);
      if (fly <= 0 || fly >= 1) continue;
      final far = size.longestSide * 0.62;
      // A curved way in, so that they bank like birds.
      final turn = angle + (1 - fly) * 0.9;
      final distance = far * (1 - fly);
      final at = center +
          Offset(math.cos(turn), math.sin(turn)) * distance +
          Offset(0, math.sin(fly * 7 + i) * 9 * (1 - fly));
      final width = 26 + 42 * (1 - fly);
      final lift = (math.sin(t * 58 + i * 1.7) + 1) / 2;
      // One is gold: the person who has just arrived.
      final color = i == 4 ? SirbnaColors.gold : Colors.white;
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..scale(width / 100)
        ..translate(-50, -30)
        ..drawPath(
          birdPath(lift: lift),
          Paint()
            ..color = color.withValues(
              alpha: (fly * 6).clamp(0.0, 1.0) * (fly > 0.9 ? (1 - fly) * 10 : 1),
            ),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_SplashPainter old) => old.t != t;
}
