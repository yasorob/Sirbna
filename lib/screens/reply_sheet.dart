import 'package:flutter/material.dart';

import '../theme.dart';

const _replies = [
  (Icons.home_rounded, 'بالبيت'),
  (Icons.work_rounded, 'بالدوام'),
  (Icons.directions_car_rounded, 'بالطريق'),
  (Icons.thumb_up_rounded, 'كل شي تمام'),
];

/// Someone asked "وينكم؟". Returns the reply that was picked, if any.
Future<String?> showReplySheet(BuildContext context, String askedBy) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final text = Theme.of(context).textTheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('سؤال من $askedBy: وينكم؟', style: text.titleLarge),
                Text(
                  'اختر ردّك، ويوصل للعيلة على طول.',
                  style: text.bodyMedium?.copyWith(color: SirbnaColors.slate),
                ),
                const SizedBox(height: 14),
                for (final (icon, reply) in _replies)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.pop(context, reply),
                      icon: Icon(icon, color: SirbnaColors.tealDark),
                      label: Text(reply),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
