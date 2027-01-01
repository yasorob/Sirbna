import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../brand/flight.dart';
import '../brand/looks.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/layout.dart';
import '../widgets/member_pin.dart';
import '../widgets/motion.dart';
import '../widgets/option_row.dart';
import 'call_screen.dart';

/// The calls of the last 30 days, with the missed ones in red.
class CallsScreen extends StatefulWidget {
  const CallsScreen({super.key});

  @override
  State<CallsScreen> createState() => _CallsScreenState();
}

class _CallsScreenState extends State<CallsScreen> {
  bool _onlyMissed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Also when one comes in while the list is open.
    final calls = CallScope.of(context);
    final settings = AppScope.read(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && calls.missedSince(settings.callsSeen) > 0) {
        settings.callsSeen = DateTime.now();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final store = StoreScope.of(context);
    final calls = CallScope.of(context);
    final all = [
      for (final c in calls.log)
        if (store.memberById(c.otherId) != null &&
            (!_onlyMissed || c.outcome == CallOutcome.missed))
          c,
    ];
    return Scaffold(
      body: Column(
        children: [
          BrandHeader(title: s.callLog, canGoBack: true),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Segments<bool>(
              options: [(false, s.everyone), (true, s.callsMissed)],
              picked: _onlyMissed,
              onPick: (only) => setState(() => _onlyMissed = only),
            ),
          ),
          Expanded(
            child: all.isEmpty
                ? EmptyFlight(text: s.callsEmpty)
                : Narrow(
                    child: ListView(
                      padding: Gaps.page,
                      children: [
                        Appear(
                          child: OptionGroup(inset: 76, children: [
                            for (final call in all)
                              Builder(builder: (context) {
                        final index = store.members
                            .indexWhere((m) => m.id == call.otherId);
                        final member = store.members[index];
                        final length = call.length;
                        final (icon, word) = switch (call.outcome) {
                          CallOutcome.missed => (
                              Icons.call_missed_rounded,
                              s.callMissed,
                            ),
                          CallOutcome.noAnswer => (
                              Icons.call_missed_outgoing_rounded,
                              s.callNoAnswerShort,
                            ),
                          CallOutcome.declined => (
                              Icons.call_end_rounded,
                              s.callDeclinedShort,
                            ),
                          CallOutcome.talked => (
                              call.isIncoming
                                  ? Icons.call_received_rounded
                                  : Icons.call_made_rounded,
                              length == null ? '' : callTime(length),
                            ),
                        };
                        final missed = call.outcome == CallOutcome.missed;
                        final color =
                            missed ? SirbnaColors.danger : palette.muted;
                        final when =
                            '${s.day(call.at, store.now)} ${clock(call.at)}';
                        return ListTile(
                          minTileHeight: 72,
                          contentPadding:
                              const EdgeInsetsDirectional.fromSTEB(16, 0, 4, 0),
                          leading: MemberAvatar(
                            member: member,
                            color: lookColor(member.color, index),
                          ),
                          title: Text(
                            member.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleMedium
                                ?.copyWith(color: missed ? color : null),
                          ),
                          subtitle: Row(
                            children: [
                              Icon(icon, size: 17, color: color),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  word.isEmpty ? when : '$word · $when',
                                  style: text.bodySmall,
                                ),
                              ),
                            ],
                          ),
                          trailing: IconButton(
                            tooltip: s.callBack,
                            color: palette.accent,
                            icon: const Icon(Icons.call_rounded),
                            onPressed: calls.isBusy
                                ? null
                                : () => unawaited(calls.call(member.id)),
                          ),
                        );
                              }),
                          ]),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
