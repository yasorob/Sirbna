import 'package:flutter_test/flutter_test.dart';
import 'package:sirbna/brand/looks.dart';
import 'package:sirbna/data/family_repository.dart';
import 'package:sirbna/data/models.dart';
import 'package:sirbna/l10n/strings.dart';

void main() {
  const ar = S(false);
  const en = S(true);
  final arabic = RegExp('[\u0600-\u06ff]');

  test('each language stays in its own', () {
    for (final (inArabic, inEnglish) in [
      for (final e in FamilyError.values) (ar.error(e), en.error(e)),
      for (final code in ['#home', '#work', '#road', '#fine', '#safe', '#ok'])
        (ar.quick(code), en.quick(code)),
      for (final on in AlertOn.values) (ar.alertOn(on), en.alertOn(on)),
      for (var i = 0; i < ar.help.length; i++) (ar.help[i].$3, en.help[i].$3),
      for (var i = 0; i < ar.intro.length; i++)
        (ar.intro[i].$2, en.intro[i].$2),
    ]) {
      expect(inArabic, matches(arabic));
      expect(inEnglish, isNot(matches(arabic)));
    }
  });

  test('every line the server writes has words', () {
    for (final code in [
      'joined',
      'left',
      'removed',
      'returned',
      'renamed',
      'return_code',
      'battery',
      'admin_on',
      'admin_off',
      'going',
      'going_off',
      'got_there',
      'meet',
      'meet_off',
      'late',
      'late_unknown',
      'speed',
    ]) {
      final line = FamilyMessage(
        id: 1,
        kind: MessageKind.system,
        memberName: 'Sara',
        at: DateTime(2027),
        text: code,
        extra: '15',
      );
      expect(ar.system(line), isNotEmpty);
      expect(en.system(line), isNotEmpty);
    }
  });

  test('late alerts and meetings read well', () {
    FamilyMessage line(String code, String about) => FamilyMessage(
          id: 1,
          kind: MessageKind.system,
          memberName: 'Sara',
          at: DateTime(2027),
          text: code,
          extra: about,
        );
    expect(
      en.system(line('late', 'School|07:30')),
      'Sara isn’t at School yet. Expected by 07:30',
    );
    final at = DateTime(2027, 1, 1, 17);
    expect(
      en.system(line('meet', 'Park | gate|${at.millisecondsSinceEpoch ~/ 1000}')),
      'Sara: let’s meet at Park | gate Fri 17:00',
    );
    expect(en.system(line('meet', 'Park|')), 'Sara: let’s meet at Park');
    expect(en.days({7, 1, 2, 3, 4}), 'Sun, Mon, Tue, Wed, Thu');
    expect(en.duration(const Duration(minutes: 75)), '1 h 15 min');
  });

  test('place names suggest a fitting icon', () {
    expect(guessPlaceIcon('البيت'), 'home');
    expect(guessPlaceIcon('بيت جدتي'), 'grandma');
    expect(guessPlaceIcon('المسجد'), 'mosque');
    expect(guessPlaceIcon('جامعة الملك سعود'), 'school');
    expect(guessPlaceIcon('Office'), 'work');
    expect(guessPlaceIcon('أي مكان'), 'pin');
  });
}
