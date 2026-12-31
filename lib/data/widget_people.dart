import '../brand/looks.dart';
import '../l10n/strings.dart';
import 'family_store.dart';
import 'home_widgets.dart';
import 'models.dart';

String _line(
  S s, {
  required bool paused,
  required DateTime? at,
  String? way,
  String? place,
}) {
  if (paused) return s.sharingPaused;
  if (at == null) return s.noLocationYet;
  final where = way != null ? s.wayTo(way) : place;
  // A time of day, because "5 min ago" would be wrong a minute later.
  final since = clock(at.toLocal());
  return where == null ? s.lastSeen(since) : '$where · $since';
}

String _letters(String name) => name.length <= 2 ? name : name.substring(0, 2);

/// The family as the server tells it to a closed phone.
List<WidgetPerson> widgetPeople(S s, Map<String, dynamic> family) => [
      for (final (i, p) in (family['people'] as List? ?? const [])
          .cast<Map<String, dynamic>>()
          .indexed)
        WidgetPerson(
          id: p['id'] as String,
          name: p['me'] == true ? s.me : p['name'] as String,
          letters: _letters(p['name'] as String),
          color: lookColor(p['color'] as int?, i).toARGB32(),
          battery: p['battery'] as int?,
          isMe: p['me'] == true,
          line: _line(
            s,
            paused: p['paused'] == true,
            at: DateTime.tryParse('${p['at']}'),
            way: p['way'] as String?,
            place: p['place'] as String?,
          ),
        ),
    ];

WidgetLine? _chatLine(S s, FamilyMessage m) {
  final text = m.isDeleted ? '' : s.messageLine(m);
  if (text.isEmpty) return null;
  return (
    name: m.kind == MessageKind.system
        ? s.appName
        : m.isMine
            ? s.me
            : m.memberName,
    text: text,
    at: m.at.toLocal(),
  );
}

/// The last lines of the family chat, as the server tells a closed phone.
List<WidgetLine> widgetLines(S s, Map<String, dynamic> family) => [
      for (final m in (family['lines'] as List? ?? const [])
          .cast<Map<String, dynamic>>())
        ?_chatLine(
          s,
          FamilyMessage(
            id: m['id'] as int,
            kind: MessageKind.values.asNameMap()[m['kind']] ??
                MessageKind.system,
            memberName: m['name'] as String,
            at: DateTime.parse(m['at'] as String),
            isMine: m['mine'] == true,
            text: m['body'] as String?,
            extra: m['extra'] as String?,
          ),
        ),
    ];

/// The same from the open app, the oldest of them first.
List<WidgetLine> widgetLinesOf(S s, FamilyStore store) {
  final chat = [...store.chat]..sort((a, b) => a.at.compareTo(b.at));
  final lines = [for (final m in chat) ?_chatLine(s, m)];
  return lines.length > 4 ? lines.sublist(lines.length - 4) : lines;
}

/// The same from the open app.
List<WidgetPerson> widgetPeopleOf(S s, FamilyStore store) => [
      for (final (i, m) in store.members.indexed)
        WidgetPerson(
          id: m.id,
          name: m.isMe ? s.me : m.name,
          letters: m.initials,
          color: lookColor(m.color, i).toARGB32(),
          battery: m.battery,
          isMe: m.isMe,
          line: _line(
            s,
            paused: m.isPausedAt(store.now),
            at: m.updatedAt,
            way: store.plans.tripOf(m.id)?.name,
            place: store.placeOf(m)?.name,
          ),
        ),
    ];
