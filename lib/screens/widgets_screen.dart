import 'package:flutter/material.dart';

import '../data/home_widgets.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/layout.dart';

/// The home screen widgets, each with a button that adds it.
class WidgetsScreen extends StatelessWidget {
  const WidgetsScreen({super.key});

  Future<void> _add(BuildContext context, HomeWidgetKind kind) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!await HomeWidgets.add(kind)) {
      messenger.showSnackBar(SnackBar(content: Text(s.widgetByHand)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: Column(
        children: [
          BrandHeader(
            title: s.widgets,
            subtitle: s.widgetsNote,
            canGoBack: true,
          ),
          Expanded(
            child: Narrow(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                children: [
                  for (final kind in HomeWidgetKind.values)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: palette.raised,
                        boxShadow: palette.lift,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: kind == HomeWidgetKind.sos
                                ? SirbnaColors.fazaa
                                : palette.accent,
                            foregroundColor: kind == HomeWidgetKind.sos
                                ? Colors.white
                                : palette.onAccent,
                            child: Icon(
                              switch (kind) {
                                HomeWidgetKind.family => Icons.groups_rounded,
                                HomeWidgetKind.ask =>
                                  Icons.question_answer_rounded,
                                HomeWidgetKind.sos => Icons.campaign_rounded,
                                HomeWidgetKind.fine =>
                                  Icons.check_circle_rounded,
                                HomeWidgetKind.call => Icons.call_rounded,
                                HomeWidgetKind.chat => Icons.chat_rounded,
                                HomeWidgetKind.bar => Icons.apps_rounded,
                              },
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.widgetName(kind),
                                  style: text.titleMedium,
                                ),
                                Text(
                                  s.widgetNote(kind),
                                  style: text.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () => _add(context, kind),
                            child: Text(s.addWidget),
                          ),
                        ],
                      ),
                    ),
                  Text(s.widgetPrivacy, style: text.bodySmall),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
