import 'package:flutter/material.dart';

import '../theme.dart';
import 'motion.dart';

/// One of a row of round buttons with a word under each. Gray without [onTap].
class RoundAction extends StatelessWidget {
  const RoundAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.isMain = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  /// The one most come for.
  final bool isMain;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final on = onTap != null;
    return Expanded(
      child: Pressable(
        child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          child: Column(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: on && isMain
                    ? palette.accent
                    : on
                        ? palette.soft
                        : palette.card,
                foregroundColor: on
                    ? (isMain ? palette.onAccent : palette.ink)
                    : palette.muted.withValues(alpha: 0.6),
                child: Icon(icon),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: on ? palette.ink : palette.muted,
                    ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
