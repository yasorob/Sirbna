import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../app.dart';
import '../brand/looks.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../data/place_search.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/fold.dart';
import '../widgets/code_card.dart';
import '../widgets/member_pin.dart';
import '../widgets/open_link.dart';
import '../widgets/round_action.dart';
import '../widgets/run_or_explain.dart';
import 'checks_screen.dart';
import 'plan_sheets.dart';
import 'profile_screen.dart';
import 'rights_screen.dart';
import 'route_screen.dart';
import 'search_screen.dart';
import 'shell_screen.dart';

/// Where someone is, in a few words.
String whereabouts(S s, FamilyStore store, Member member) {
  if (member.isPausedAt(store.now)) return s.sharingPaused;
  final updatedAt = member.updatedAt;
  if (updatedAt == null) return s.noLocationYet;
  if (store.plans.tripOf(member.id) case final trip?) {
    return tripLine(s, store, member, trip);
  }
  final distance = member.isMe ? null : store.distanceTo(member);
  final where = store.placeOf(member)?.name ??
      (distance == null ? null : s.distance(distance));
  final ago = s.ago(updatedAt, store.now);
  return where == null ? ago : '$where · $ago';
}

/// The same in a word or two, for under a face. How long ago is only said once
/// it matters.
String whereShort(S s, FamilyStore store, Member member) {
  if (member.isPausedAt(store.now)) return s.pausedShort;
  final updatedAt = member.updatedAt;
  if (updatedAt == null) return s.noLocationShort;
  if (store.plans.tripOf(member.id) != null) return s.quick('#road');
  final old = store.now.difference(updatedAt).inMinutes >= 30;
  final ago = s.ago(updatedAt, store.now);
  if (old) return ago;
  final distance = member.isMe ? null : store.distanceTo(member);
  return store.placeOf(member)?.name ??
      (distance == null ? ago : s.distance(distance));
}

/// Everything about one person, and everything to do with them.
Future<void> showMemberSheet(
  BuildContext context,
  String memberId, {
  /// The map behind it shows where they are, and stays clear.
  bool overMap = false,
}) {
  final shell = ShellScreen.around(context);
  return showModalBottomSheet<void>(
    barrierColor: overMap ? const Color(0x1412304A) : null,
    context: context,
    isScrollControlled: true,
    builder: (_) => _MemberSheet(memberId: memberId, shell: shell),
  );
}

/// The people under one pin, to pick from.
Future<void> showPeopleSheet(BuildContext context, List<Member> people) async {
  final picked = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      final store = StoreScope.of(context);
      final s = S.of(context);
      final text = Theme.of(context).textTheme;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 22, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(s.sameSpot, style: text.titleLarge),
              ),
              for (final (i, member) in store.members.indexed)
                if (people.any((p) => p.id == member.id))
                  ListTile(
                    leading: MemberAvatar(
                      member: member,
                      color: lookColor(member.color, i),
                    ),
                    title: Text(
                      member.isMe ? s.mine(member.name) : member.name,
                      style: text.titleMedium,
                    ),
                    subtitle: Text(
                      whereabouts(s, store, member),
                      style: text.bodySmall,
                    ),
                    onTap: () => Navigator.pop(context, member.id),
                  ),
            ],
          ),
        ),
      );
    },
  );
  if (picked != null && context.mounted) {
    await showMemberSheet(context, picked);
  }
}

class _MemberSheet extends StatelessWidget {
  const _MemberSheet({required this.memberId, required this.shell});

  final String memberId;

  /// Null on a page that isn't one of the tabs.
  final ShellScreenState? shell;

  Future<void> _remove(
    BuildContext context,
    FamilyStore store,
    Member member,
  ) async {
    final s = S.of(context);
    final navigator = Navigator.of(context);
    final sure = await askFirst(
      context,
      title: s.removeQuestion(member.name),
      note: s.removeNote,
      yes: s.removeFromFamily,
    );
    if (!sure || !context.mounted) return;
    final done = await runOrExplain(
      context,
      () => store.repository.removeMember(member.id),
    );
    if (done) navigator.pop();
  }

  Future<void> _returnCode(
    BuildContext context,
    FamilyStore store,
    Member member,
  ) async {
    final s = S.of(context);
    String? code;
    await runOrExplain(context, () async {
      code = await store.repository.makeReturnCode(member.id);
    });
    final made = code;
    if (made == null || !context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.returnFor(member.name)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CodeCard(code: made),
              const SizedBox(height: 16),
              Text(s.returnForNote),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.ok),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final index = store.members.indexWhere((m) => m.id == memberId);
    if (index < 0) return const SizedBox(height: 80);
    final member = store.members[index];
    final position = member.position;
    final phone = member.phone;
    final battery = member.battery;
    final iAmAdmin = store.me?.isAdmin ?? false;
    // A deputy can't act against the ones who run the family.
    final mayRemove = store.can(Right.people) &&
        (iAmAdmin || member.role.index > Role.deputy.index);
    final alone = member.isMe;
    void instead(Widget page) => Navigator.of(context)
        .pushReplacement(MaterialPageRoute<void>(builder: (_) => page));
    void showOnMap() {
      Navigator.pop(context);
      shell?.showMember(member.id);
    }

    Widget line(IconData icon, String title, VoidCallback onTap) => ListTile(
          leading: Icon(icon),
          title: Text(title),
          onTap: onTap,
        );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                MemberAvatar(
                  member: member,
                  color: lookColor(member.color, index),
                  radius: 32,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              member.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.titleLarge,
                            ),
                          ),
                          if (member.role != Role.member) ...[
                            const SizedBox(width: 8),
                            Tag(text: s.roleName(member.role)),
                          ],
                        ],
                      ),
                      Text(
                        whereabouts(s, store, member),
                        style: text.bodyMedium
                            ?.copyWith(color: context.palette.muted),
                      ),
                      if (battery != null)
                        Text(s.battery(battery), style: text.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            if (!alone)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (shell != null)
                    RoundAction(
                      icon: Icons.chat_bubble_rounded,
                      label: s.message,
                      isMain: true,
                      onTap: () {
                        Navigator.pop(context);
                        shell?.openChat(member.id);
                      },
                    ),
                  RoundAction(
                    icon: Icons.headset_mic_rounded,
                    label: s.callShort,
                    onTap: () {
                      final calls = CallScope.read(context);
                      Navigator.pop(context);
                      unawaited(calls.call(member.id));
                    },
                  ),
                  RoundAction(
                    icon: Icons.directions_rounded,
                    label: s.directions,
                    onTap: position == null
                        ? null
                        : () => openLink(context, directionsLink(position)),
                  ),
                  if (shell != null)
                    RoundAction(
                      icon: Icons.map_rounded,
                      label: s.map,
                      onTap: position == null ? null : showOnMap,
                    ),
                ],
              ),
            const SizedBox(height: 12),
            if (position != null && shell != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: NearbyRow(
                  title: alone ? s.nearMe : s.nearWhom(member.name),
                  onPick: (kind) {
                    Navigator.pop(context);
                    shell?.showNear(member.id, kind);
                  },
                ),
              ),
            if (alone && position != null && shell != null)
              line(Icons.map_rounded, s.showOnMap, showOnMap),
            if (member.isMe && store.plans.tripOf(member.id) != null)
              ListTile(
                leading: const Icon(Icons.wrong_location_rounded),
                title: Text(s.endTrip),
                subtitle: Text(s.etaNote),
                onTap: () async {
                  final navigator = Navigator.of(context);
                  final ended =
                      await runOrExplain(context, store.repository.stopTrip);
                  if (ended) navigator.pop();
                },
              ),
            if (position != null)
              _Address(key: ValueKey(member.id), position: position),
            line(
              Icons.route_rounded,
              s.dayRoute,
              () => instead(RouteScreen(memberId: member.id)),
            ),
            if (alone)
              line(
                Icons.photo_camera_rounded,
                s.profile,
                () => instead(const ProfileScreen()),
              )
            else ...[
              // Rarely needed, and nothing to tap by mistake.
              Fold(
                isFlat: true,
                title: s.moreOptions,
                icon: Icons.tune_rounded,
                padding: EdgeInsets.zero,
                children: [
                  line(
                    Icons.alarm_rounded,
                    s.checks,
                    () => instead(ChecksScreen(memberId: member.id)),
                  ),
                  if (phone != null) ...[
                    line(
                      Icons.call_rounded,
                      s.phoneCall,
                      () => openLink(context, phoneLink(phone)),
                    ),
                    line(
                      Icons.chat_rounded,
                      s.whatsApp,
                      () => openLink(context, whatsAppLink(phone)),
                    ),
                  ],
                  if (store.me?.role != Role.child || store.can(Right.people))
                    ListTile(
                      leading: const Icon(Icons.replay_rounded),
                      title: Text(s.makeReturnCode),
                      subtitle: Text(s.returnHint),
                      onTap: () => _returnCode(context, store, member),
                    ),
                  if (iAmAdmin)
                    ListTile(
                      leading: const Icon(Icons.shield_outlined),
                      title: Text(s.roleAndRights),
                      subtitle: Text(s.roleName(member.role)),
                      onTap: () => instead(RightsScreen(memberId: member.id)),
                    ),
                  if (mayRemove)
                    ListTile(
                      leading: const Icon(Icons.person_remove_rounded),
                      iconColor: context.palette.danger,
                      textColor: context.palette.danger,
                      title: Text(s.removeFromFamily),
                      onTap: () => _remove(context, store, member),
                    ),
                  if (phone == null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Text(s.noNumber, style: text.bodySmall),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class Tag extends StatelessWidget {
  const Tag({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        decoration: BoxDecoration(
          color: context.palette.soft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          text,
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: context.palette.ink),
        ),
      );
}

/// Looked up only when asked for, because the point goes to the map's search.
/// It goes alone, without a name.
class _Address extends StatefulWidget {
  const _Address({super.key, required this.position});

  final LatLng position;

  @override
  State<_Address> createState() => _AddressState();
}

class _AddressState extends State<_Address> {
  String? _found;
  bool _busy = false;

  Future<void> _look() async {
    final s = S.of(context);
    setState(() => _busy = true);
    String found;
    try {
      final here =
          await PlaceSearch.shared.at(widget.position, english: s.en);
      found = [here?.name ?? '', here?.address ?? '']
          .where((part) => part.isNotEmpty)
          .join(' · ');
      if (found.isEmpty) found = s.noAddress;
    } on SearchFailed {
      found = s.searchFailed;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _found = found;
    });
  }

  @override
  void didUpdateWidget(_Address old) {
    super.didUpdateWidget(old);
    if (old.position != widget.position) _found = null;
  }

  @override
  Widget build(BuildContext context) => ListTile(
        leading: const Icon(Icons.signpost_rounded),
        title: Text(_found ?? S.of(context).whatAddress),
        trailing: _busy
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : null,
        onTap: _busy ? null : _look,
      );
}
