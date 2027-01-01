import 'package:flutter/material.dart';

import '../app.dart';
import '../l10n/strings.dart';
import '../widgets/brand_header.dart';
import '../widgets/layout.dart';
import '../widgets/motion.dart';
import '../widgets/option_row.dart';
import 'always_on_screen.dart';
import 'sounds_screen.dart';

/// What reaches this phone, and how it sounds.
class AlertsScreen extends StatelessWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context);
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    void open(Widget page) => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    return Scaffold(
      body: Column(
        children: [
          BrandHeader(
            title: s.alertsPage,
            subtitle: s.alertsPageNote,
            canGoBack: true,
          ),
          Expanded(
            child: Narrow(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
                children: [
                  Appear(
                    child: OptionGroup(
                      inset: 18,
                      children: [
                        for (final (label, value, set) in [
                          (
                            s.alertsPlaces,
                            settings.placeAlerts,
                            (bool on) => settings.placeAlerts = on,
                          ),
                          (
                            s.alertsChat,
                            settings.chatAlerts,
                            (bool on) => settings.chatAlerts = on,
                          ),
                          (
                            s.alertsSounds,
                            settings.sounds,
                            (bool on) => settings.sounds = on,
                          ),
                        ])
                          SwitchListTile(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 18),
                            title: Text(
                              label,
                              style: text.titleMedium?.copyWith(fontSize: 16),
                            ),
                            value: value,
                            onChanged: set,
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                    child: Text(s.alertsAlways, style: text.bodySmall),
                  ),
                  Appear(
                    order: 1,
                    child: OptionGroup(
                      children: [
                        OptionRow(
                          icon: Icons.music_note_rounded,
                          title: s.alertSounds,
                          onTap: () => open(const SoundsScreen()),
                        ),
                        if (AppScope.watchOf(context).isSupported)
                          OptionRow(
                            icon: Icons.battery_saver_rounded,
                            title: s.alwaysOn,
                            onTap: () => open(const AlwaysOnScreen()),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Day or night, and the language.
class LookScreen extends StatelessWidget {
  const LookScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context);
    final s = S.of(context);
    return Scaffold(
      body: Column(
        children: [
          BrandHeader(title: s.lookPage, canGoBack: true),
          Expanded(
            child: Narrow(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
                children: [
                  GroupTitle(s.appearance),
                  Segments<ThemeMode>(
                    options: [
                      (ThemeMode.light, s.light),
                      (ThemeMode.dark, s.dark),
                      (ThemeMode.system, s.auto),
                    ],
                    picked: settings.themeMode,
                    onPick: (mode) => settings.themeMode = mode,
                  ),
                  const SizedBox(height: 28),
                  GroupTitle(s.language),
                  Segments<bool>(
                    options: const [(false, 'العربية'), (true, 'English')],
                    picked: settings.isEnglish,
                    onPick: (en) => settings.language = en ? 'en' : 'ar',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
