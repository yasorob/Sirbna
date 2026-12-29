import 'package:flutter/material.dart';

import '../brand/flock_pattern.dart';
import '../brand/sirbna_logo.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';

/// The moment the brand is about: someone has arrived. Returns true when the
/// person wants to send a greeting.
Future<bool?> showArrivalSheet(BuildContext context, FamilyEvent event) =>
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: SirbnaColors.teal,
      clipBehavior: Clip.antiAlias,
      builder: (context) => FlockPattern(
        color: const Color(0xFF1F9C93),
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
                  S.of(context).event(event),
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
                  child: Text(S.of(context).quick('#safe')),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: SirbnaColors.navy,
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: Text(S.of(context).ok),
                ),
              ],
            ),
          ),
        ),
      ),
    );
