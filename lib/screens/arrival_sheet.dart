import 'package:flutter/material.dart';

import '../brand/flock_pattern.dart';
import '../brand/sirbna_logo.dart';
import '../data/models.dart';
import '../theme.dart';

/// The moment the brand is about: someone has arrived. Returns true when the
/// person wants to say "الحمد لله على السلامة".
Future<bool?> showArrivalSheet(BuildContext context, FamilyEvent event) =>
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: SirbnaColors.teal,
      clipBehavior: Clip.antiAlias,
      builder: (context) => FlockPattern(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 30, 24, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(
                  child: SirbnaPin(height: 104, color: SirbnaColors.gold),
                ),
                const SizedBox(height: 16),
                Text(
                  event.title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: SirbnaColors.tealDark,
                  ),
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('الحمد لله على السلامة'),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: SirbnaColors.navy,
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('تمام'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
