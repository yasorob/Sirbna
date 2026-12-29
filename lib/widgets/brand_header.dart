import 'package:flutter/material.dart';

import '../brand/flock_pattern.dart';
import '../theme.dart';
import 'layout.dart';

/// The teal top of a page, with the flock behind its title.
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
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      child: ColoredBox(
        color: context.palette.header,
        child: FlockPattern(
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: short
                  ? const EdgeInsets.fromLTRB(22, 6, 22, 8)
                  : EdgeInsets.fromLTRB(22, canGoBack ? 4 : 20, 22, 22),
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (canGoBack && !short)
                      const BackButton(color: Colors.white),
                    Row(
                      children: [
                        if (canGoBack && short)
                          const BackButton(color: Colors.white),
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
                        style: text.bodyLarge?.copyWith(color: Colors.white),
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
