import 'package:flutter/material.dart';

import '../brand/bird.dart';
import '../brand/looks.dart';
import '../theme.dart';

/// The brand's colors as a row of circles.
class ColorPicker extends StatelessWidget {
  const ColorPicker({super.key, required this.picked, required this.onPick});

  final int picked;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final (i, color) in lookColors.indexed)
          Semantics(
            button: true,
            selected: i == picked,
            label: '${i + 1}',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => onPick(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: i == picked
                        ? context.palette.ink
                        : context.palette.soft,
                    width: i == picked ? 3 : 1,
                  ),
                ),
                child: i == picked
                    ? const Icon(Icons.check_rounded, color: Colors.white)
                    : null,
              ),
            ),
          ),
      ],
    );
  }
}

/// A grid of icons. With [letters], the first choice is the person's initials.
class IconPicker extends StatelessWidget {
  const IconPicker({
    super.key,
    required this.icons,
    required this.picked,
    required this.color,
    required this.onPick,
    this.letters,
  });

  final Map<String, IconData> icons;
  final String? picked;
  final Color color;
  final ValueChanged<String?> onPick;
  final String? letters;

  @override
  Widget build(BuildContext context) {
    final letters = this.letters;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (letters != null)
          _choice(
            context,
            null,
            (tint) => Text(
              letters,
              style: TextStyle(
                color: tint,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        for (final MapEntry(:key, :value) in icons.entries)
          _choice(
            context,
            key,
            (tint) => key == birdAvatar
                ? Bird(width: 28, color: tint)
                : Icon(value, color: tint, size: 25),
          ),
      ],
    );
  }

  Widget _choice(
    BuildContext context,
    String? key,
    Widget Function(Color tint) draw,
  ) {
    final on = key == picked;
    return Semantics(
      button: true,
      selected: on,
      label: key ?? letters,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => onPick(key),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? color : context.palette.card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: draw(on ? Colors.white : context.palette.muted),
        ),
      ),
    );
  }
}
