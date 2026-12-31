import 'package:flutter/material.dart';

import '../brand/flock_pattern.dart';
import '../theme.dart';
import 'layout.dart';

/// The top of a page: teal with the flock for the main ones, and quiet for
/// those that lead back.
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
    final short = isShort(context);
    final subtitle = short ? null : this.subtitle;
    if (canGoBack) {
      final palette = context.palette;
      return SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(8, short ? 0 : 6, 16, 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BackButton(color: palette.ink),
              const SizedBox(width: 4),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleLarge,
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle,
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
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      child: ColoredBox(
        color: context.palette.header,
        child: FlockPattern(
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: short
                  ? const EdgeInsets.fromLTRB(22, 6, 22, 8)
                  : const EdgeInsets.fromLTRB(22, 18, 22, 20),
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: text.headlineSmall
                                ?.copyWith(color: Colors.white),
                          ),
                        ),
                        ?trailing,
                      ],
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: text.bodyMedium?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
