import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/layout.dart';

/// Codes that S.quick puts into words.
const _replies = [
  (Icons.home_rounded, '#home'),
  (Icons.work_rounded, '#work'),
  (Icons.directions_car_rounded, '#road'),
  (Icons.thumb_up_rounded, '#fine'),
];

/// Someone asked "وينكم؟". Returns the reply that was picked, if any.
Future<String?> showReplySheet(BuildContext context, String askedBy) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final s = S.of(context);
        final text = Theme.of(context).textTheme;
        return SafeArea(
          child: SingleChildScrollView(
            padding: Gaps.sheet,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(s.asksWhere(askedBy), style: text.titleLarge),
                Text(
                  s.pickAnswer,
                  style: text.bodyMedium?.copyWith(color: context.palette.muted),
                ),
                const SizedBox(height: 16),
                for (final (icon, reply) in _replies)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.pop(context, reply),
                      icon: Icon(icon, color: context.palette.accent),
                      label: Text(s.quick(reply)),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
