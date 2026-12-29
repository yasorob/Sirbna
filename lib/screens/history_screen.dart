import 'package:flutter/material.dart';

import '../app.dart';
import '../brand/flight.dart';
import '../brand/looks.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/layout.dart';
import '../widgets/member_pin.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  /// Null for everyone.
  String? _only;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final only = store.memberById(_only)?.id;
    final events = [
      for (final e in store.events)
        if (only == null || e.memberId == only) e,
    ];
    return Column(
      children: [
        BrandHeader(title: s.history, subtitle: s.historyNote),
        if (store.members.length > 1)
          SizedBox(
            height: 62,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              children: [
                for (final (id, name) in [
                  (null, s.everyone),
                  for (final m in store.members) (m.id, m.name),
                ])
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      label: Text(name),
                      selected: id == only,
                      showCheckmark: false,
                      side: BorderSide.none,
                      backgroundColor: palette.card,
                      selectedColor: palette.accent,
                      labelStyle: TextStyle(
                        color: id == only ? palette.onAccent : palette.ink,
                      ),
                      onSelected: (_) => setState(() => _only = id),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: events.isEmpty
              ? EmptyFlight(text: s.historyEmpty)
              : Narrow(child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                  itemCount: events.length + 1,
                  itemBuilder: (context, i) {
                    if (i == events.length) {
                      return Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          s.historyKept(FamilyStore.historyDays),
                          textAlign: TextAlign.center,
                          style: text.bodySmall,
                        ),
                      );
                    }
                    final event = events[i];
                    final day = s.day(event.at, store.now);
                    final newDay =
                        i == 0 || s.day(events[i - 1].at, store.now) != day;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (newDay)
                          Padding(
                            padding: const EdgeInsets.only(top: 10, bottom: 4),
                            child: Text(
                              day,
                              style: text.titleMedium
                                  ?.copyWith(color: palette.accent),
                            ),
                          ),
                        _EventRow(store: store, event: event),
                      ],
                    );
                  },
                )),
        ),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.store, required this.event});

  final FamilyStore store;
  final FamilyEvent event;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final arrived = event.type == EventType.arrived;
    final index = store.members.indexWhere((m) => m.id == event.memberId);
    final member = index < 0 ? null : store.members[index];
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            height: 44,
            child: Stack(
              children: [
                if (member != null)
                  MemberAvatar(
                    member: member,
                    color: lookColor(member.color, index),
                    radius: 20,
                  ),
                PositionedDirectional(
                  end: 0,
                  bottom: 0,
                  child: CircleAvatar(
                    radius: 11,
                    backgroundColor: palette.surface,
                    child: CircleAvatar(
                      radius: 9,
                      backgroundColor:
                          arrived ? SirbnaColors.gold : palette.soft,
                      foregroundColor:
                          arrived ? SirbnaColors.navy : palette.ink,
                      child: Icon(
                        arrived
                            ? Icons.where_to_vote_rounded
                            : Icons.logout_rounded,
                        size: 12,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member?.name ?? event.memberName,
                  style: text.titleMedium,
                ),
                Text(s.eventShort(event), style: text.bodySmall),
              ],
            ),
          ),
          Text(
            clock(event.at),
            style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
    // The day as one path, from stop to stop.
    return Stack(
      children: [
        PositionedDirectional(
          start: 19,
          top: 0,
          bottom: 0,
          child: ColoredBox(
            color: palette.soft,
            child: const SizedBox(width: 2),
          ),
        ),
        row,
      ],
    );
  }
}
