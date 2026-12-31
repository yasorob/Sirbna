import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sirbna/data/alert_sounds.dart';

void main() {
  test('every tune is there, and none comes twice in a row', () {
    final sounds = AlertSounds();
    for (final kind in SoundKind.values) {
      for (final choice in soundChoices) {
        final heard = <String>{};
        String? last;
        for (var i = 0; i < 300; i++) {
          final tune = sounds.next(kind, choice);
          if (choice != classicSound) expect(tune, isNot(last));
          heard.add(last = tune);
        }
        expect(
          heard.length,
          switch (choice) {
            classicSound => 1,
            mixedSounds => instruments.length * kind.tunes,
            _ => kind.tunes,
          },
        );
        for (final tune in heard) {
          expect(File('assets/$tune').existsSync(), isTrue, reason: tune);
        }
      }
    }
  });

  test('the sounds for notifications are the same ones', () {
    final code = File(
      'android/app/src/main/kotlin/com/sirbna/sirbna/SoundProvider.kt',
    ).readAsStringSync();
    expect(code, contains('listOf(${instruments.map((b) => '"$b"').join(', ')})'));
    for (final kind in SoundKind.values) {
      expect(code, contains('"${kind.file}" -> ${kind.tunes} to'));
    }
  });
}
