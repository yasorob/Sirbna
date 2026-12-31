import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/layout.dart';

/// Explains the parts that aren't obvious.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static IconData _icon(IconKey key) => switch (key) {
        IconKey.ask => Icons.question_answer_rounded,
        IconKey.sos => Icons.campaign_rounded,
        IconKey.comeBack => Icons.replay_rounded,
        IconKey.places => Icons.add_location_alt_rounded,
        IconKey.private => Icons.lock_person_rounded,
        IconKey.call => Icons.headset_mic_rounded,
        IconKey.map => Icons.search_rounded,
        IconKey.way => Icons.navigation_rounded,
        IconKey.gps => Icons.gps_fixed_rounded,
        IconKey.admin => Icons.shield_outlined,
        IconKey.battery => Icons.battery_saver_rounded,
        IconKey.iphone => Icons.phone_iphone_rounded,
        IconKey.bell => Icons.notifications_active_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: Column(
        children: [
          BrandHeader(title: s.howItWorks, canGoBack: true),
          Expanded(
            child: Narrow(child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              children: [
                for (final (icon, title, body) in s.help)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 22),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 23,
                          backgroundColor: context.palette.soft,
                          foregroundColor: context.palette.accent,
                          child: Icon(_icon(icon)),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: text.titleMedium),
                              Text(body, style: text.bodyLarge),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            )),
          ),
        ],
      ),
    );
  }
}
