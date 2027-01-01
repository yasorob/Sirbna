import 'package:flutter/material.dart';

import '../theme.dart';
import 'option_row.dart';

/// Something few people need now: one line that opens when it is tapped.
class Fold extends StatelessWidget {
  const Fold({
    super.key,
    required this.title,
    this.icon,
    this.note,
    this.trailing,
    this.isFlat = false,
    this.padding = const EdgeInsets.fromLTRB(18, 0, 18, 18),
    required this.children,
  });

  final String title;
  final IconData? icon;

  /// What is set now, so that it need not be opened to be read.
  final String? note;
  final Widget? trailing;

  /// Without a card of its own, inside one or on a sheet.
  final bool isFlat;
  final EdgeInsetsGeometry padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final tile = ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      iconColor: palette.muted,
      collapsedIconColor: palette.muted,
      tilePadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      childrenPadding: padding,
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      leading: icon == null ? null : Icon(icon, color: palette.accent),
      title: Text(title, style: text.titleMedium?.copyWith(fontSize: 16)),
      subtitle: note == null ? null : Text(note!, style: text.bodySmall),
      trailing: trailing,
      children: children,
    );
    return isFlat ? tile : Raised(child: tile);
  }
}
