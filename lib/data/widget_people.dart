import '../brand/looks.dart';
import '../l10n/strings.dart';
import 'family_store.dart';
import 'home_widgets.dart';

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
          line: _line(
            s,
            paused: p['paused'] == true,
            at: DateTime.tryParse('${p['at']}'),
            way: p['way'] as String?,
            place: p['place'] as String?,
          ),
        ),
    ];

/// The same from the open app.
List<WidgetPerson> widgetPeopleOf(S s, FamilyStore store) => [
      for (final (i, m) in store.members.indexed)
        WidgetPerson(
          id: m.id,
          name: m.isMe ? s.me : m.name,
          letters: m.initials,
          color: lookColor(m.color, i).toARGB32(),
          battery: m.battery,
          line: _line(
            s,
            paused: m.isPausedAt(store.now),
            at: m.updatedAt,
            way: store.plans.tripOf(m.id)?.name,
            place: store.placeOf(m)?.name,
          ),
        ),
    ];
