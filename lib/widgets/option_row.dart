import 'package:flutter/material.dart';

import '../theme.dart';

/// A white card that lies on the page.
class Raised extends StatelessWidget {
  const Raised({
    super.key,
    this.color,
    this.radius = 24,
    this.padding = EdgeInsets.zero,
    this.margin = EdgeInsets.zero,
    required this.child,
  });

  final Color? color;
  final double radius;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final corners = BorderRadius.circular(radius);
    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: corners, boxShadow: palette.lift),
        child: Material(
          color: color ?? palette.raised,
          borderRadius: corners,
          clipBehavior: Clip.antiAlias,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Lines that belong together, on one card, with a thin line between them.
class OptionGroup extends StatelessWidget {
  const OptionGroup({super.key, this.title, this.inset = 66, required this.children});

  final String? title;

  /// Where the thin lines start, so that they line up with the words.
  final double inset;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title case final title?) GroupTitle(title),
          Raised(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, child) in children.indexed) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: inset,
                      color: palette.line,
                    ),
                  child,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class GroupTitle extends StatelessWidget {
  const GroupTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
        child: Text(
          text,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: 15,
                color: context.palette.muted,
              ),
        ),
      );
}

/// One line of an [OptionGroup] that leads somewhere.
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
    return ListTile(
      minTileHeight: 60,
      contentPadding: const EdgeInsetsDirectional.fromSTEB(14, 0, 12, 0),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: color?.withValues(alpha: 0.1) ?? palette.soft,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icon, size: 21, color: color ?? palette.accent),
      ),
      title: Text(
        title,
        style: Theme.of(context)
            .textTheme
            .titleMedium
            ?.copyWith(fontSize: 16, color: color ?? palette.ink),
      ),
      trailing: color != null
          ? null
          : Icon(
              Icons.chevron_right_rounded,
              size: 22,
              color: palette.muted.withValues(alpha: 0.6),
            ),
      onTap: onTap,
    );
  }
}
