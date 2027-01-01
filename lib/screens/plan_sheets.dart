import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../app.dart';
import '../brand/looks.dart';
import '../data/family_repository.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../data/place_search.dart';
import '../data/plans.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/base_map.dart';
import '../widgets/member_pin.dart';
import '../widgets/open_link.dart';
import '../widgets/round_action.dart';
import '../widgets/run_or_explain.dart';
import 'search_screen.dart';

String _short(String name, int most) =>
    name.length > most ? name.substring(0, most) : name;

/// Somewhere to go to: a saved place, or anywhere on the map.
typedef Goal = ({String name, LatLng position, double radius});

/// Sets off to [goal], after asking where when it isn't given.
Future<void> goThere(BuildContext context, {FoundPlace? spot}) async {
  final s = S.of(context);
  final store = StoreScope.read(context);
  final goal = spot != null
      ? _goalOf(s, spot)
      : await _pickGoal(context, title: s.whereTo, note: s.whereToNote);
  if (goal == null || !context.mounted) return;
  await runOrExplain(
    context,
    () => store.repository
        .startTrip(_short(goal.name, 80), goal.position, radius: goal.radius),
  );
}

/// Calls the family together, after asking where and when.
Future<void> planMeetup(BuildContext context, {FoundPlace? spot}) async {
  final s = S.of(context);
  final store = StoreScope.read(context);
  final goal = spot != null
      ? _goalOf(s, spot)
      : await _pickGoal(context, title: s.whereMeet, canBeHere: true);
  if (goal == null || !context.mounted) return;
  final picked = await showModalBottomSheet<({DateTime? at})>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _WhenSheet(place: goal.name),
  );
  if (picked == null || !context.mounted) return;
  await runOrExplain(
    context,
    () => store.repository
        .setMeetup(_short(goal.name, 60), goal.position, picked.at),
  );
}

Goal _goalOf(S s, FoundPlace spot) => (
      name: spot.name.isEmpty ? s.thisSpot : spot.name,
      position: spot.position,
      radius: 120,
    );

Future<Goal?> _pickGoal(
  BuildContext context, {
  required String title,
  String? note,
  bool canBeHere = false,
}) async {
  final s = S.of(context);
  final store = StoreScope.read(context);
  final navigator = Navigator.of(context);
  final here = store.myPosition ?? store.me?.position;
  final picked = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      final palette = context.palette;
      final text = Theme.of(context).textTheme;
      Widget line(IconData icon, Color color, String label, Object value) =>
          ListTile(
            leading: CircleAvatar(
              backgroundColor: color,
              foregroundColor: Colors.white,
              child: Icon(icon, size: 21),
            ),
            title: Text(label, style: text.titleMedium),
            onTap: () => Navigator.pop(context, value),
          );
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 22, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: text.titleLarge),
                    if (note != null) Text(note, style: text.bodyMedium),
                  ],
                ),
              ),
              for (final place in store.places)
                line(placeIcon(place), lookColor(place.color, 0), place.name, place),
              if (canBeHere && here != null)
                line(Icons.my_location_rounded, palette.accent, s.whereIAm, here),
              line(
                Icons.search_rounded,
                SirbnaColors.slate,
                s.searchOther,
                'search',
              ),
            ],
          ),
        ),
      );
    },
  );
  switch (picked) {
    case final Place place:
      return (name: place.name, position: place.center, radius: place.radius);
    case final LatLng point:
      // A name that means something to the others too.
      final me = store.me;
      final place = store.places
          .where((p) => metersBetween(p.center, point) <= p.radius)
          .firstOrNull;
      return (
        name: place?.name ?? s.atPerson(me?.name ?? ''),
        position: point,
        radius: 120.0,
      );
    case 'search':
      final found = await navigator.push(
        MaterialPageRoute<Object>(
          builder: (_) =>
              SearchScreen(near: here ?? defaultCenter, onlyPlaces: true),
        ),
      );
      return found is FoundPlace ? _goalOf(s, found) : null;
  }
  return null;
}

class _WhenSheet extends StatefulWidget {
  const _WhenSheet({required this.place});

  final String place;

  @override
  State<_WhenSheet> createState() => _WhenSheetState();
}

class _WhenSheetState extends State<_WhenSheet> {
  DateTime? _at;

  Future<void> _pick() async {
    final now = DateTime.now();
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
    );
    if (time == null || !mounted) return;
    var at = DateTime(now.year, now.month, now.day, time.hour, time.minute);
    // An hour that has passed today means tomorrow.
    if (at.isBefore(now)) {
      at = DateTime(now.year, now.month, now.day + 1, time.hour, time.minute);
    }
    setState(() => _at = at);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final at = _at;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.place, style: text.titleLarge),
            const SizedBox(height: 4),
            Text(s.when, style: text.titleMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ChoiceChip(
                  label: Text(s.rightNow),
                  selected: at == null,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _at = null),
                ),
                ChoiceChip(
                  label: Text(
                    at == null
                        ? s.pickTime
                        : '${s.weekday(at.weekday)} ${clock(at)}',
                  ),
                  selected: at != null,
                  showCheckmark: false,
                  onSelected: (_) => _pick(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context, (at: at)),
              child: Text(s.tellFamily),
            ),
          ],
        ),
      ),
    );
  }
}

/// Who is coming to the meeting point, and how far away each one is.
Future<void> showMeetup(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _MeetupSheet(),
    );

class _MeetupSheet extends StatelessWidget {
  const _MeetupSheet();

  String _line(S s, FamilyStore store, Meetup meetup, Member member) {
    final position =
        member.isMe ? store.myPosition ?? member.position : member.position;
    final fresh = position != null && !store.isStale(member);
    final far = fresh ? metersBetween(position, meetup.position) : null;
    if (far != null && far < 150) return s.isThere;
    final answer = switch (meetup.answers[member.id]) {
      true => s.isComing,
      false => s.notComing,
      null => s.noAnswerYet,
    };
    if (far == null || meetup.answers[member.id] == false) return answer;
    return '$answer · ${s.km(far)}';
  }

  Future<void> _end(
    BuildContext context,
    FamilyStore store,
    Meetup meetup,
  ) async {
    final s = S.of(context);
    final navigator = Navigator.of(context);
    final sure = await askFirst(
      context,
      title: s.endMeetQuestion(meetup.name),
      note: s.endMeetNote,
      yes: s.endMeet,
    );
    if (!sure || !context.mounted) return;
    if (await runOrExplain(context, store.repository.endMeetup)) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final meetup = store.plans.meetup;
    if (meetup == null) {
      return Padding(
        padding: const EdgeInsets.all(28),
        child: Text(s.error(FamilyError.meetupOver), style: text.titleMedium),
      );
    }
    final me = store.me;
    final mine = meetup.answers[me?.id];
    final canEnd = (me?.isAdmin ?? false) ||
        me?.role == Role.deputy ||
        meetup.madeBy == null ||
        meetup.madeBy == me?.id;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  radius: 24,
                  backgroundColor: SirbnaColors.gold,
                  foregroundColor: SirbnaColors.navy,
                  child: Icon(Icons.flag_rounded),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    s.meetAt(meetup.name, meetup.at, store.now),
                    style: text.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final (i, member) in store.members.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: MemberAvatar(
                  member: member,
                  color: lookColor(member.color, i),
                ),
                title: Text(
                  member.isMe ? s.mine(member.name) : member.name,
                  style: text.titleMedium,
                ),
                subtitle: Text(
                  _line(s, store, meetup, member),
                  style: text.bodySmall,
                ),
                trailing: switch (meetup.answers[member.id]) {
                  true => Icon(Icons.check_circle_rounded, color: palette.accent),
                  false => Icon(Icons.cancel_rounded, color: palette.muted),
                  null => null,
                },
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final (coming, label) in [
                  (true, s.imComing),
                  (false, s.cantCome),
                ]) ...[
                  if (!coming) const SizedBox(width: 12),
                  Expanded(
                    child: mine == coming
                        ? FilledButton(onPressed: () {}, child: Text(label))
                        : OutlinedButton(
                            onPressed: () => runOrExplain(
                              context,
                              () => store.repository.answerMeetup(coming),
                            ),
                            child: Text(label),
                          ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RoundAction(
                  icon: Icons.directions_rounded,
                  label: s.directions,
                  onTap: () =>
                      openLink(context, directionsLink(meetup.position)),
                ),
                RoundAction(
                  icon: Icons.navigation_rounded,
                  label: s.onMyWay,
                  onTap: () async {
                    final navigator = Navigator.of(context);
                    final went = await runOrExplain(context, () async {
                      if (mine != true) {
                        await store.repository.answerMeetup(true);
                      }
                      await store.repository
                          .startTrip(meetup.name, meetup.position);
                    });
                    if (went) navigator.pop();
                  },
                ),
                if (canEnd)
                  RoundAction(
                    icon: Icons.close_rounded,
                    label: s.endMeet,
                    onTap: () => _end(context, store, meetup),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// What is going on, over the map: the meeting point, and who is on the way.
class PlanChips extends StatelessWidget {
  const PlanChips({super.key, required this.store, required this.onTrip});

  final FamilyStore store;
  final ValueChanged<Trip> onTrip;

  static bool isEmpty(FamilyStore store) =>
      store.plans.meetup == null && store.plans.trips.isEmpty;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final meetup = store.plans.meetup;
    Widget chip(IconData icon, String label, VoidCallback onTap, {bool gold = false}) =>
        Material(
          color: gold ? SirbnaColors.gold : palette.surface,
          elevation: 2,
          shadowColor: const Color(0x6612304A),
          borderRadius: BorderRadius.circular(24),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 19,
                    color: gold ? SirbnaColors.navy : palette.accent,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: gold ? SirbnaColors.navy : palette.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Row(
        spacing: 8,
        children: [
          if (meetup != null)
            chip(
              Icons.flag_rounded,
              '${s.meetAt(meetup.name, meetup.at, store.now)} · '
              '${s.comingCount(meetup.coming)}',
              () => showMeetup(context),
              gold: true,
            ),
          for (final trip in store.plans.trips)
            if (store.memberById(trip.memberId) case final member?)
              chip(
                Icons.navigation_rounded,
                '${member.isMe ? s.me : member.name}: '
                '${tripLine(s, store, member, trip)}',
                () => onTrip(trip),
              ),
        ],
      ),
    );
  }
}

/// "On the way to school · about 12 min", when there is something to go by.
String tripLine(S s, FamilyStore store, Member member, Trip trip) {
  final at = member.isMe ? store.myPosition ?? member.position : member.position;
  final way = s.wayTo(trip.name);
  final updated = member.updatedAt;
  final fresh = member.isMe ||
      updated != null && store.now.difference(updated).inMinutes < 10;
  if (at == null || !fresh) return way;
  return '$way · ${s.roughly(trip.timeLeft(at, store.now))}';
}
