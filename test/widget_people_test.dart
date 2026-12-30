import 'package:flutter_test/flutter_test.dart';
import 'package:sirbna/data/widget_people.dart';
import 'package:sirbna/l10n/strings.dart';

void main() {
  test('the family widget says where each one is, and since when', () {
    final at = DateTime(2027, 1, 1, 14, 5);
    Map<String, Object?> person(Map<String, Object?> more) => {
          'id': 'x', 'name': 'Sara', 'color': null, 'battery': 14,
          'me': false, 'at': at.toUtc().toIso8601String(), 'paused': false,
          'way': null, 'place': null, ...more,
        };
    final lines = widgetPeople(const S(true), {
      'name': 'The Khalids',
      'people': [
        person({'place': 'Home', 'me': true}),
        person({'place': 'Home', 'way': 'School'}),
        person({'paused': true}),
        person({}),
        person({'at': null}),
      ],
    });
    expect(lines.map((p) => p.line), [
      'Home · 14:05',
      'On the way to School · 14:05',
      'Sharing is paused',
      'Last seen 14:05',
      'No location yet',
    ]);
    expect((lines.first.name, lines.first.letters), ('Me', 'Sa'));
    expect(widgetPeople(const S(true), const {}), isEmpty);
  });
}
