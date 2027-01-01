import 'package:flutter/material.dart';

import '../app.dart';
import '../data/family_repository.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../widgets/base_map.dart';
import '../widgets/round_action.dart';
import '../widgets/run_or_explain.dart';
import 'checks_screen.dart';
import 'invite_screen.dart';
import 'place_editor.dart';
import 'plan_sheets.dart';
import 'route_screen.dart';
import 'shell_screen.dart';

Future<void> _push(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

Future<void> openInvite(BuildContext context) =>
    StoreScope.read(context).can(Right.invite)
        ? _push(context, const InviteScreen())
        : runOrExplain(
            context,
            () async => throw const FamilyException(FamilyError.notAllowed),
          );

/// What is done from the map now and then, so that the map itself stays calm.
Future<void> showMoreSheet(BuildContext context) async {
  final s = S.of(context);
  final store = StoreScope.read(context);
  final me = store.me;
  final shell = ShellScreen.around(context);
  final actions = <(IconData, String, VoidCallback)>[
    (Icons.navigation_rounded, s.onMyWay, () => goThere(context)),
    if (store.can(Right.meet) || store.plans.meetup != null)
      (
        Icons.flag_rounded,
        s.meetUp,
        () => store.plans.meetup == null
            ? planMeetup(context)
            : showMeetup(context),
      ),
    if (store.can(Right.places))
      (
        Icons.add_location_alt_rounded,
        s.addPlace,
        () => _push(
              context,
              PlaceEditor(
                place: Place(
                  id: '',
                  name: '',
                  center: store.myPosition ?? me?.position ?? defaultCenter,
                ),
              ),
            ),
      ),
    if (store.places.isNotEmpty)
      (Icons.alarm_rounded, s.checks, () => _push(context, const ChecksScreen())),
    if (me != null)
      (
        Icons.route_rounded,
        s.dayRoute,
        () => _push(context, RouteScreen(memberId: me.id)),
      ),
    if (shell != null) (Icons.history_rounded, s.history, shell.openHistory),
    if (store.can(Right.invite))
      (
        Icons.person_add_alt_1_rounded,
        s.inviteSomeone,
        () => openInvite(context),
      ),
  ];
  final picked = await showModalBottomSheet<VoidCallback>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                s.moreTitle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 16),
            for (var row = 0; row < actions.length; row += 3)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = row; i < row + 3; i++)
                      if (i < actions.length)
                        RoundAction(
                          icon: actions[i].$1,
                          label: actions[i].$2,
                          onTap: () => Navigator.pop(context, actions[i].$3),
                        )
                      else
                        const Expanded(child: SizedBox.shrink()),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
  if (picked != null && context.mounted) picked();
}
