import 'package:flutter/material.dart';

import '../theme.dart';

/// Whether the phone asks for less movement.
bool isStill(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Lets a part of a page settle in, a little after the one above it.
class Appear extends StatefulWidget {
  const Appear({
    super.key,
    this.order = 0,
    this.from = const Offset(0, 14),
    required this.child,
  });

  /// Its place on the page. From the seventh on they come together.
  final int order;
  final Offset from;
  final Widget child;

  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  static const _length = 380;
  static const _step = 40;

  late final int _wait = widget.order.clamp(0, 6) * _step;
  late final _time = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _length + _wait),
  );
  late final _move = CurvedAnimation(
    parent: _time,
    curve: Interval(_wait / (_length + _wait), 1, curve: Curves.easeOutCubic),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_time.isDismissed) isStill(context) ? _time.value = 1 : _time.forward();
  }

  @override
  void dispose() {
    _move.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _move,
        child: AnimatedBuilder(
          animation: _move,
          builder: (context, child) => Transform.translate(
            offset: widget.from * (1 - _move.value),
            child: child,
          ),
          child: widget.child,
        ),
      );
}

/// Softens the change from one tab to the next. The pages stay alive.
class TabFade extends StatefulWidget {
  const TabFade({super.key, required this.tab, required this.child});

  final int tab;
  final Widget child;

  @override
  State<TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<TabFade> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: 1,
  );
  late final _move = CurvedAnimation(parent: _time, curve: Curves.easeOutCubic);

  @override
  void didUpdateWidget(TabFade old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab && !isStill(context)) _time.forward(from: 0);
  }

  @override
  void dispose() {
    _move.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _move,
        child: AnimatedBuilder(
          animation: _move,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, 10 * (1 - _move.value)),
            child: child,
          ),
          child: widget.child,
        ),
      );
}

/// Gives a little under the finger.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child});

  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool down) {
    if (mounted && _down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down ? 0.96 : 1,
          duration: const Duration(milliseconds: 130),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      );
}

/// Rings that leave a round thing slowly, while something is waited for.
class Halo extends StatefulWidget {
  const Halo({
    super.key,
    required this.color,
    required this.radius,
    this.isOn = true,
    required this.child,
  });

  final Color color;

  /// Of what is inside. The rings go half as far again.
  final double radius;
  final bool isOn;
  final Widget child;

  @override
  State<Halo> createState() => _HaloState();
}

class _HaloState extends State<Halo> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );

  void _run() {
    if (widget.isOn && !isStill(context)) {
      if (!_time.isAnimating) _time.repeat();
    } else {
      _time
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(Halo old) {
    super.didUpdateWidget(old);
    _run();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _Rings(_time, widget.color, widget.radius, widget.isOn),
        child: widget.child,
      );
}

class _Rings extends CustomPainter {
  _Rings(this.time, this.color, this.radius, this.isOn) : super(repaint: time);

  final Animation<double> time;
  final Color color;
  final double radius;
  final bool isOn;

  @override
  void paint(Canvas canvas, Size size) {
    if (!isOn) return;
    for (final start in const [0.0, 0.5]) {
      final t = (time.value + start) % 1;
      canvas.drawCircle(
        size.center(Offset.zero),
        radius * (1 + 0.5 * Curves.easeOut.transform(t)),
        Paint()..color = color.withValues(alpha: 0.22 * (1 - t)),
      );
    }
  }

  @override
  bool shouldRepaint(_Rings old) =>
      old.color != color || old.radius != radius || old.isOn != isOn;
}

/// A few choices in one row. The mark slides to the picked one.
class Segments<T extends Object> extends StatelessWidget {
  const Segments({
    super.key,
    required this.options,
    required this.picked,
    required this.onPick,
  });

  final List<(T, String)> options;
  final T picked;
  final ValueChanged<T> onPick;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final at = options.indexWhere((o) => o.$1 == picked);
    final still = isStill(context);
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (at >= 0)
            AnimatedAlign(
              duration: Duration(milliseconds: still ? 0 : 260),
              curve: Curves.easeOutCubic,
              alignment: AlignmentDirectional(
                options.length < 2 ? 0 : -1 + 2 * at / (options.length - 1),
                0,
              ),
              child: FractionallySizedBox(
                widthFactor: 1 / options.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? palette.soft
                        : palette.surface,
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ),
          Row(
            children: [
              for (final (value, label) in options)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: value == picked,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () => onPick(value),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 200),
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium!
                                  .copyWith(
                                    fontSize: 14,
                                    color: value == picked
                                        ? palette.ink
                                        : palette.muted,
                                  ),
                              child: Text(label, maxLines: 1),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
