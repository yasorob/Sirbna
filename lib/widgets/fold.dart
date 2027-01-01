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
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 16),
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
      // On a sheet it starts where the other lines do.
      tilePadding: isFlat
          ? (ListTileTheme.of(context).contentPadding == EdgeInsets.zero
              ? EdgeInsets.zero
              : const EdgeInsetsDirectional.fromSTEB(16, 0, 12, 0))
          : const EdgeInsetsDirectional.fromSTEB(16, 4, 12, 4),
      childrenPadding: padding,
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      leading: icon == null ? null : Icon(icon, color: palette.muted),
      title: Text(title, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w500)),
      subtitle: note == null ? null : Text(note!, style: text.bodySmall),
      trailing: trailing,
      children: children,
    );
    return isFlat ? tile : Raised(child: tile);
  }
}
