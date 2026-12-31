import 'package:flutter_test/flutter_test.dart';
import 'package:sirbna/data/alert_player.dart';
import 'package:sirbna/data/watch_news.dart';
import 'package:sirbna/l10n/strings.dart';

void main() {
  const s = S(true);
  Map<String, dynamic> message(int id, String kind, String name, [String? body]) =>
      {'id': id, 'kind': kind, 'name': name, 'body': body, 'extra': null};
  Map<String, dynamic> news({List<Object> messages = const [], List<Object> events = const []}) => {
        'paused_until': null,
        'messages': messages,
        'events': events,
        'open_sos': <int>[],
        'call': null,
        'missed': <String>[],
      };

  test('a call for help comes first', () {
    final alerts = WatchNews.of(
      news(messages: [
        message(1, 'text', 'Dad', 'Hello'),
        message(2, 'sos', 'Sara'),
      ]),
    ).alerts(s, places: true, chat: true);
    expect(alerts.map((a) => a.kind), [AlertKind.sos, AlertKind.chat]);
    expect(alerts.first.title, 'SOS from Sara');
    expect(alerts.last, (kind: AlertKind.chat, title: 'Dad', body: 'Hello'));
  });

  test('several messages make one alert', () {
    final alerts = WatchNews.of(
      news(messages: [
        message(1, 'text', 'Dad', 'Hello'),
        message(2, 'reply', 'Sara', '#home'),
      ]),
    ).alerts(s, places: true, chat: true);
    expect(alerts.single.body, 'Dad: Hello\nSara: At home');
  });

  test('what was turned off stays quiet, but not SOS or a question', () {
    final all = news(
      messages: [
        message(1, 'text', 'Dad', 'Hello'),
        message(2, 'ask', 'Mom'),
        message(3, 'sos', 'Sara'),
      ],
      events: [
        {'id': 1, 'name': 'Sara', 'place': 'Home', 'type': 'arrived'},
      ],
    );
    final alerts = WatchNews.of(all).alerts(s, places: false, chat: false);
    expect(alerts.map((a) => (a.kind, a.title)), [
      (AlertKind.sos, 'SOS from Sara'),
      (AlertKind.chat, 'Mom'),
    ]);
  });

  test('a ringing call and the missed ones are read', () {
    final read = WatchNews.of({
      ...news(),
      'call': {'id': 'c', 'name': 'Dad'},
      'missed': ['Mom'],
      'open_sos': [4],
      'paused_until': '2026-12-29T18:00:00+00:00',
    });
    expect(read.call, (id: 'c', name: 'Dad'));
    expect(read.missed, ['Mom']);
    expect(read.isSosOpen, isTrue);
    expect(read.pausedUntil, isNotNull);
  });

  test('someone who has not arrived comes through with chat alerts off', () {
    final late = message(1, 'system', 'Sara', 'late')..['extra'] = 'School|07:30';
    final alerts = WatchNews.of(news(messages: [late, message(2, 'text', 'Dad', '📷')]))
        .alerts(s, places: true, chat: false);
    expect(alerts.single.body, contains('School'));
    final photo = WatchNews.of(news(messages: [message(2, 'text', 'Dad', '📷')]))
        .alerts(s, places: true, chat: true);
    expect(photo.single.body, '📷 Photo');
  });

  test('a private message says that it is private', () {
    final alerts = WatchNews.of({
      ...news(messages: [message(3, 'text', 'Dad', 'Hello')]),
      'direct': [
        {'id': 2, 'kind': 'text', 'name': 'Sara', 'body': 'Hi'},
      ],
    }).alerts(s, places: true, chat: true);
    expect(alerts.single.body, 'Sara (private): Hi\nDad: Hello');
  });
}
