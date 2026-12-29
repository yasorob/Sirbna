import 'package:flutter/material.dart';

import '../theme.dart';

/// One of a row of round buttons with a word under each. Gray without [onTap].
class RoundAction extends StatelessWidget {
  const RoundAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final on = onTap != null;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          child: Column(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: on ? palette.accent : palette.card,
                foregroundColor: on ? palette.onAccent : palette.muted,
                child: Icon(icon),
              ),
              const SizedBox(height: 6),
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
    );
  }
}
