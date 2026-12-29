import 'package:flutter/material.dart';

import '../brand/flock_pattern.dart';
import '../theme.dart';

/// The teal top of a page, with the flock behind its title.
class BrandHeader extends StatelessWidget {
  const BrandHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.canGoBack = false,
  });

  final String title;
  final String? subtitle;
  final bool canGoBack;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final subtitle = this.subtitle;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      child: ColoredBox(
        color: SirbnaColors.teal,
        child: FlockPattern(
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(22, canGoBack ? 4 : 20, 22, 22),
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (canGoBack) const BackButton(color: Colors.white),
                    Text(
                      title,
                      style: text.headlineSmall?.copyWith(color: Colors.white),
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
