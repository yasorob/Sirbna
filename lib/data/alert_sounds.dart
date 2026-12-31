import 'dart:math';

/// What a sound is for. A call for help has its own, which nobody can change:
/// it must never be taken for something else.
enum SoundKind {
  chat('chat', 4, 'sounds/chat.wav'),
  place('place', 4, 'sounds/arrival.wav'),
  ring('ring', 2, 'sounds/ring.wav');

  const SoundKind(this.file, this.tunes, this.classic);

  final String file;

  /// How many tunes each instrument has for it. See tool/make_sounds.py.
  final int tunes;
  final String classic;
}

const instruments = ['harp', 'marimba', 'piano', 'bell'];

/// Another instrument each time.
const mixedSounds = 'mix';

/// The tones from the first versions.
const classicSound = 'classic';

const soundChoices = [mixedSounds, ...instruments, classicSound];

/// Picks a tune, and never the same one twice in a row. SoundProvider.kt does
/// the same for notifications.
class AlertSounds {
  AlertSounds([Random? random]) : _random = random ?? Random();

  final Random _random;
  final _last = <SoundKind, String>{};

  String next(SoundKind kind, String choice) {
    if (choice == classicSound) return kind.classic;
    final from = instruments.contains(choice) ? [choice] : instruments;
    final tunes = [
      for (final instrument in from)
        for (var i = 1; i <= kind.tunes; i++)
          'sounds/soft/${instrument}_${kind.file}_$i.mp3',
    ]..remove(_last[kind]);
    return _last[kind] = tunes[_random.nextInt(tunes.length)];
  }
}
