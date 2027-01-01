import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../data/alert_sounds.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/layout.dart';
import '../widgets/motion.dart';
import '../widgets/option_row.dart';

/// The sound for a message, an arrival and a call. Tapping one plays it.
class SoundsScreen extends StatefulWidget {
  const SoundsScreen({super.key});

  @override
  State<SoundsScreen> createState() => _SoundsScreenState();
}

class _SoundsScreenState extends State<SoundsScreen> {
  SoundKind _kind = SoundKind.chat;

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context);
    final alerts = AppScope.alertsOf(context);
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final picked = settings.soundOf(_kind);
    return Scaffold(
      body: Column(
        children: [
          BrandHeader(title: s.alertSounds, subtitle: s.alertSoundsNote, canGoBack: true),
          Expanded(
            child: Narrow(
              child: ListView(
                padding: Gaps.page,
                children: [
                  Segments<SoundKind>(
                    options: [
                      for (final kind in SoundKind.values)
                        (kind, s.soundFor(kind)),
                    ],
                    picked: _kind,
                    onPick: (kind) => setState(() => _kind = kind),
                  ),
                  const SizedBox(height: 16),
                  OptionGroup(inset: 64, children: [
                  for (final choice in soundChoices)
                      Semantics(
                        selected: choice == picked,
                        child: ListTile(
                            minTileHeight: 62,
                            leading: SizedBox(
                              width: 34,
                              child: Center(
                                child: Icon(
                                  choice == mixedSounds
                                      ? Icons.shuffle_rounded
                                      : Icons.music_note_rounded,
                                  color: palette.accent,
                                ),
                              ),
                            ),
                            title: Text(
                              s.soundName(choice),
                              style: text.titleMedium,
                            ),
                            subtitle: choice == mixedSounds
                                ? Text(s.mixedNote, style: text.bodySmall)
                                : null,
                            trailing: Icon(
                              choice == picked
                                  ? Icons.check_circle_rounded
                                  : Icons.play_circle_outline_rounded,
                              color: choice == picked
                                  ? palette.accent
                                  : palette.muted,
                            ),
                            onTap: () {
                              settings.setSound(_kind, choice);
                              unawaited(alerts.preview(_kind, choice));
                            },
                          ),
                      ),
                  ]),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(s.sosSoundNote, style: text.bodySmall),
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
