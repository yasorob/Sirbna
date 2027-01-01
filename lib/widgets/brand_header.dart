import 'package:flutter/material.dart';

import '../theme.dart';
import 'layout.dart';

/// The top of every page: its name in large letters on the page itself, and a
/// little smaller next to the arrow on those that lead back.
class BrandHeader extends StatelessWidget {
  const BrandHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.canGoBack = false,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final bool canGoBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final palette = context.palette;
    final short = isShort(context);
    final subtitle = short ? null : this.subtitle;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: canGoBack
            ? EdgeInsetsDirectional.fromSTEB(8, short ? 0 : 8, 16, 4)
            : EdgeInsetsDirectional.fromSTEB(16, short ? 4 : 12, 16, 8),
        child: Row(
          crossAxisAlignment:
              canGoBack ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: [
            if (canGoBack) ...[
              BackButton(color: palette.ink),
              const SizedBox(width: 4),
            ],
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: canGoBack ? 8 : 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: canGoBack ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: canGoBack ? text.titleLarge : text.headlineSmall,
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodyMedium?.copyWith(color: palette.muted),
                      ),
                  ],
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
