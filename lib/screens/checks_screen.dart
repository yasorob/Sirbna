import 'package:flutter/material.dart';

import '../app.dart';
import '../brand/flight.dart';
import '../brand/looks.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../data/plans.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/layout.dart';
import '../widgets/member_pin.dart';
import '../widgets/run_or_explain.dart';

/// "Tell us if someone isn't there by a certain time."
class ChecksScreen extends StatelessWidget {
  const ChecksScreen({super.key, this.memberId});

  /// Who a new one is about, when the page was opened from someone's name.
  final String? memberId;

  Future<void> _edit(
    BuildContext context,
    FamilyStore store,
    ArrivalCheck? check,
  ) async {
    if (store.places.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(S.of(context).needPlaceFirst)),
      );
      return;
    }
    final next = await showModalBottomSheet<ArrivalCheck>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CheckEditor(
        check: check ??
            ArrivalCheck(
              memberId: memberId ??
                  store.members
                      .firstWhere((m) => !m.isMe, orElse: () => store.members.first)
                      .id,
              placeId: (store.places
                          .where((p) => placeIcon(p) == placeIcons['school'])
                          .firstOrNull ??
                      store.places.first)
                  .id,
              hour: 7,
              minute: 30,
              // The working week in Saudi Arabia.
              days: const {7, 1, 2, 3, 4},
            ),
      ),
    );
    if (next == null || !context.mounted) return;
    await runOrExplain(context, () => store.repository.saveCheck(next));
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final checks = store.plans.checks;
    final mayChange = store.can(Right.checks);
    return Scaffold(
      body: Column(
        children: [
          BrandHeader(
            title: s.checks,
            subtitle: s.checksNote,
            canGoBack: true,
          ),
          Expanded(
            child: Narrow(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                children: [
                  if (checks.isEmpty) EmptyFlight(text: s.checksEmpty),
                  for (final check in checks)
                    if (store.memberById(check.memberId) case final member?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Material(
                          color: palette.raised,
                          borderRadius: BorderRadius.circular(24),
                          child: ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                            contentPadding: const EdgeInsetsDirectional.fromSTEB(
                              14,
                              6,
                              6,
                              6,
                            ),
                            leading: MemberAvatar(
                              member: member,
                              color: lookColor(
                                member.color,
                                store.members.indexOf(member),
                              ),
                              radius: 24,
                            ),
                            title: Text(member.name, style: text.titleMedium),
                            subtitle: Text(
                              '${s.checkLine(
                                store.places
                                        .where((p) => p.id == check.placeId)
                                        .firstOrNull
                                        ?.name ??
                                    '',
                                check.time,
                              )}\n${s.days(check.days)}',
                              style: text.bodySmall,
                            ),
                            trailing: !mayChange ? null : IconButton(
                              tooltip: s.delete,
                              icon: const Icon(Icons.delete_outline_rounded),
                              onPressed: () => runOrExplain(
                                context,
                                () => store.repository.deleteCheck(check.id!),
                              ),
                            ),
                            onTap: mayChange
                                ? () => _edit(context, store, check)
                                : null,
                          ),
                        ),
                      ),
                  const SizedBox(height: 6),
                  Text(
                    s.checksSeen,
                    textAlign: TextAlign.center,
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          if (mayChange)
          SafeArea(
            top: false,
            child: Narrow(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _edit(context, store, null),
                    icon: const Icon(Icons.alarm_add_rounded),
                    label: Text(s.addCheck),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckEditor extends StatefulWidget {
  const _CheckEditor({required this.check});

  final ArrivalCheck check;

  @override
  State<_CheckEditor> createState() => _CheckEditorState();
}

class _CheckEditorState extends State<_CheckEditor> {
  late String _member = widget.check.memberId;
  late String _place = widget.check.placeId;
  late TimeOfDay _time =
      TimeOfDay(hour: widget.check.hour, minute: widget.check.minute);
  late final Set<int> _days = {...widget.check.days};

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    Widget part(String title, List<Widget> chips) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: text.titleMedium),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 4, children: chips),
            const SizedBox(height: 14),
          ],
        );
    ChoiceChip chip(String label, bool on, VoidCallback onTap) => ChoiceChip(
          label: Text(label),
          selected: on,
          showCheckmark: false,
          onSelected: (_) => setState(onTap),
        );
    final time = '${'${_time.hour}'.padLeft(2, '0')}:'
        '${'${_time.minute}'.padLeft(2, '0')}';
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            part(s.who, [
              for (final m in store.members)
                chip(
                  m.isMe ? s.mine(m.name) : m.name,
                  m.id == _member,
                  () => _member = m.id,
                ),
            ]),
            part(s.where, [
              for (final p in store.places)
                chip(p.name, p.id == _place, () => _place = p.id),
            ]),
            part(s.byWhen, [
              ActionChip(
                avatar: const Icon(Icons.schedule_rounded),
                label: Text(time),
                onPressed: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: _time,
                  );
                  if (picked != null && mounted) setState(() => _time = picked);
                },
              ),
            ]),
            part(s.whichDays, [
              for (final d in const [7, 1, 2, 3, 4, 5, 6])
                chip(
                  s.weekday(d),
                  _days.contains(d),
                  () => _days.contains(d) ? _days.remove(d) : _days.add(d),
                ),
            ]),
            FilledButton(
              onPressed: _days.isEmpty
                  ? null
                  : () => Navigator.pop(
                        context,
                        ArrivalCheck(
                          id: widget.check.id,
                          memberId: _member,
                          placeId: _place,
                          hour: _time.hour,
                          minute: _time.minute,
                          days: _days,
                        ),
                      ),
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
  }
}
