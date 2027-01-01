import 'package:flutter/material.dart';

import '../brand/flock_pattern.dart';
import '../brand/sirbna_logo.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/member_pin.dart';
import '../widgets/layout.dart';

/// The moment the brand is about: someone has arrived. Returns true when the
/// person wants to send a greeting.
Future<bool?> showArrivalSheet(
  BuildContext context,
  FamilyEvent event, {
  Member? member,
}) =>
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: SirbnaColors.teal,
      clipBehavior: Clip.antiAlias,
      builder: (context) => FlockPattern(
        color: const Color(0xFF1F9C93),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: Gaps.sheet,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      SirbnaPin(
                        height: 104,
                        color: SirbnaColors.gold,
                        solid: member?.photo != null,
                      ),
                      if (member?.photo case final photo?)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: PersonPhoto(photo: photo, size: 62),
                        ),
                    ],
                  ),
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
                const SizedBox(height: 24),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: SirbnaColors.tealDark,
                  ),
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(S.of(context).quick('#safe')),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: SirbnaColors.navy,
                    foregroundColor: Colors.white,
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
