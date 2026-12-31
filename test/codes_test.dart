import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sirbna/data/codes.dart';
import 'package:sirbna/data/update_check.dart';
import 'package:sirbna/l10n/strings.dart';

void main() {
  test('a code is read the way people write it', () {
    for (final typed in [
      'AB12CD34EF',
      'ab12 cd34 ef',
      ' AB12-CD34-EF ',
      'ab١٢ cd٣٤ ef',
      const S(false).inviteText('عائلة خالد', 'AB12CD34EF'),
      const S(true).inviteText('The Khalids', 'AB12CD34EF'),
    ]) {
      expect(readCode(typed), 'AB12CD34EF', reason: typed);
    }
    expect(readCode('1234 abcd 5678 ef90'), '1234ABCD5678EF90');
    expect(readCode('رمزي 1234ABCD5678EF90 لا يضيع'), '1234ABCD5678EF90');
    expect(readCode('hello'), 'HELLO');
  });

  test('the version the app reports is the one that is built', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('version: $appVersion+$appBuild\n'));
  });

  test('only a newer version is worth telling, until it is closed', () {
    final updates = UpdateCheck()..report(appBuild);
    expect(updates.isOut, isFalse);
    updates.report(appBuild + 1);
    expect(updates.isOut, isTrue);
    updates.close();
    updates.report(appBuild + 1);
    expect(updates.isOut, isFalse);
    updates.report(appBuild + 2);
    expect(updates.isOut, isTrue);
    expect(UpdateCheck.readBuild('{"build_number":"41"}'), 41);
  });
}
