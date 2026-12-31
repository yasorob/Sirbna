import '../l10n/strings.dart';
import 'alert_player.dart';
import 'models.dart';

typedef WatchAlert = ({AlertKind kind, String title, String body});

/// What device_sync answers, and what is worth telling about it.
class WatchNews {
  WatchNews.of(Map<String, dynamic> json)
      : pausedUntil = DateTime.tryParse('${json['paused_until']}'),
        isSosOpen = (json['open_sos'] as List? ?? const []).isNotEmpty,
        call = switch (json['call']) {
          {'id': final String id, 'name': final String name} => (
              id: id,
              name: name,
            ),
          _ => null,
        },
        missed = [for (final n in json['missed'] as List? ?? const []) '$n'],
        _messages = [
          for (final m in json['messages'] as List? ?? const [])
            _message(m as Map<String, dynamic>),
          for (final m in json['direct'] as List? ?? const [])
            _message(m as Map<String, dynamic>, private: true),
        ]..sort((a, b) => a.id.compareTo(b.id)),
        _events = [
          for (final e in json['events'] as List? ?? const [])
            _event(e as Map<String, dynamic>),
        ];

  final DateTime? pausedUntil;
  final bool isSosOpen;
  final ({String id, String name})? call;

  /// The names of those who called in vain.
  final List<String> missed;
  final List<FamilyMessage> _messages;
  final List<FamilyEvent> _events;

  static FamilyMessage _message(
    Map<String, dynamic> m, {
    bool private = false,
  }) =>
      FamilyMessage(
        id: m['id'] as int,
        kind: MessageKind.values.asNameMap()[m['kind']] ?? MessageKind.system,
        memberName: m['name'] as String,
        at: DateTime.now(),
        text: m['body'] as String?,
        extra: m['extra'] as String?,
        // Who with doesn't matter here, only that it is private.
        withId: private ? '' : null,
      );

  static FamilyEvent _event(Map<String, dynamic> e) => FamilyEvent(
        id: e['id'] as int,
        memberId: '',
        memberName: e['name'] as String,
        placeName: e['place'] as String,
        type: EventType.values.byName(e['type'] as String),
        at: DateTime.now(),
      );

  /// At most one of each kind, the most urgent first.
  List<WatchAlert> alerts(S s, {required bool places, required bool chat}) {
    final sos = _messages.where((m) => m.kind == MessageKind.sos).lastOrNull;
    final lines = [
      for (final m in _messages)
        // A question waits for an answer, so it always comes through.
        // So does someone who hasn't arrived, or drives too fast.
        if (m.kind != MessageKind.sos &&
            (chat || m.kind == MessageKind.ask || isWarning(m)))
          if (s.messageLine(m) case final line when line.isNotEmpty) (m, line),
    ];
    String nameOf(FamilyMessage m) =>
        m.withId == null ? m.memberName : s.privately(m.memberName);
    final (first, firstLine) = lines.firstOrNull ?? (null, '');
    return [
      if (sos != null)
        (
          kind: AlertKind.sos,
          title: s.sosFrom(sos.memberName),
          body: s.sosCallNow,
        ),
      if (places && _events.isNotEmpty)
        (
          kind: AlertKind.place,
          title: s.event(_events.last),
          body: _events.length == 1
              ? s.appName
              : [for (final e in _events) s.event(e)].join('\n'),
        ),
      if (first != null && lines.length == 1)
        (
          kind: AlertKind.chat,
          title: first.kind == MessageKind.system ? s.appName : nameOf(first),
          body: firstLine,
        )
      else if (lines.isNotEmpty)
        (
          kind: AlertKind.chat,
          title: s.appName,
          body: [
            for (final (m, line) in lines.skip(
              lines.length > 6 ? lines.length - 6 : 0,
            ))
              m.kind == MessageKind.system ? line : '${nameOf(m)}: $line',
          ].join('\n'),
        ),
    ];
  }
}

/// Lines that come through even when chat alerts are off.
bool isWarning(FamilyMessage m) =>
    m.kind == MessageKind.system &&
    const {'late', 'late_unknown', 'speed'}.contains(m.text);
