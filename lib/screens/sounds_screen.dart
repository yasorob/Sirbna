import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../brand/bird.dart';
import '../data/bird_sounds.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/layout.dart';

/// Which bird sings for a message, an arrival and a call. Tapping one plays it.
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
          BrandHeader(title: s.birdSounds, subtitle: s.birdSoundsNote, canGoBack: true),
          Expanded(
            child: Narrow(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final kind in SoundKind.values)
                        ChoiceChip(
                          label: Text(s.soundFor(kind)),
                          selected: kind == _kind,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _kind = kind),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  for (final choice in soundChoices)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Semantics(
                        selected: choice == picked,
                        child: Material(
                          color: choice == picked ? palette.soft : palette.card,
                          borderRadius: BorderRadius.circular(18),
                          child: ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                            minTileHeight: 62,
                            leading: SizedBox(
                              width: 34,
                              child: Center(
                                child: choice == classicSound
                                    ? Icon(
                                        Icons.music_note_rounded,
                                        color: palette.accent,
                                      )
                                    : Bird(width: 30, color: palette.accent),
                              ),
                            ),
                            title: Text(
                              s.soundName(choice),
                              style: text.titleMedium,
                            ),
                            subtitle: choice == mixedBirds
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
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(s.sosSoundNote, style: text.bodySmall),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
