import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../widgets/brand_header.dart';
import '../widgets/fold.dart';
import '../widgets/layout.dart';
import '../widgets/motion.dart';

/// Explains the parts that aren't obvious.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static IconData _icon(IconKey key) => switch (key) {
        IconKey.home => Icons.map_rounded,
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
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
              children: [
                for (final (i, (icon, title, body)) in s.help.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Appear(
                      order: i,
                      child: Fold(
                        icon: _icon(icon),
                        title: title,
                        children: [Text(body, style: text.bodyLarge)],
                      ),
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
