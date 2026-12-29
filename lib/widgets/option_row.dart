import 'package:flutter/material.dart';

import '../theme.dart';

/// One line of a settings page that leads somewhere.
class OptionRow extends StatelessWidget {
  const OptionRow({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: palette.card,
        borderRadius: BorderRadius.circular(18),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          minTileHeight: 58,
          leading: Icon(icon, color: color ?? palette.accent),
          title: Text(
            title,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(color: color ?? palette.ink),
          ),
          trailing: Icon(Icons.chevron_right_rounded, color: palette.muted),
          onTap: onTap,
        ),
      ),
    );
  }
}
