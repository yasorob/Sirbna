import 'package:flutter/material.dart';

import '../app.dart';
import '../brand/looks.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/fold.dart';
import '../widgets/layout.dart';
import '../widgets/member_pin.dart';
import '../widgets/option_row.dart';
import '../widgets/run_or_explain.dart';
import '../widgets/motion.dart';
import 'invite_screen.dart';
import 'member_sheet.dart';
import 'profile_screen.dart';

/// Who is in the family, who runs it, and what running it means.
class FamilyScreen extends StatelessWidget {
  const FamilyScreen({super.key});

  Future<void> _rename(BuildContext context, FamilyStore store) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(name: store.family?.name ?? ''),
    );
    if (name == null || name.isEmpty || !context.mounted) return;
    await runOrExplain(context, () => store.renameFamily(name));
  }

  Future<void> _stepDown(BuildContext context, FamilyStore store) async {
    final s = S.of(context);
    final id = store.me?.id;
    final sure = await askFirst(
      context,
      title: s.stepDownQuestion,
      note: s.stepDownNote,
      yes: s.stepDown,
    );
    if (!sure || id == null || !context.mounted) return;
    await runOrExplain(context, () => store.repository.setAdmin(id, false));
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final members = store.members;
    final iAmAdmin = store.me?.isAdmin ?? false;
    final onlyAdmin = members.where((m) => m.isAdmin).length == 1;
    void open(Widget screen) => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    return Scaffold(
      body: Column(
        children: [
          BrandHeader(
            title: store.family?.name ?? '',
            subtitle: s.people(members.length),
            canGoBack: true,
          ),
          Expanded(
            child: Narrow(
              child: ListView(
                padding: Gaps.page,
                children: [
                  Appear(child: OptionGroup(inset: 80, children: [
                  for (final (i, m) in members.indexed)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      leading: MemberAvatar(
                        member: m,
                        color: lookColor(m.color, i),
                        radius: 24,
                      ),
                      title: Text(
                        m.isMe ? s.mine(m.name) : m.name,
                        style: text.titleMedium,
                      ),
                      subtitle: Text(
                        whereabouts(s, store, m),
                        style: text.bodySmall,
                      ),
                      trailing: m.role == Role.member
                          ? null
                          : Tag(text: s.roleName(m.role)),
                      onTap: () => m.isMe
                          ? open(const ProfileScreen())
                          : showMemberSheet(context, m.id),
                    ),
                  ])),
                  Appear(order: 1, child: OptionGroup(children: [
                  if (store.can(Right.invite))
                  OptionRow(
                    icon: Icons.person_add_alt_1_rounded,
                    title: s.inviteSomeone,
                    onTap: () => open(const InviteScreen()),
                  ),
                  if (store.can(Right.family))
                    OptionRow(
                      icon: Icons.edit_rounded,
                      title: s.renameFamily,
                      onTap: () => _rename(context, store),
                    ),
                  if (iAmAdmin && !onlyAdmin)
                    OptionRow(
                      icon: Icons.shield_outlined,
                      title: s.stepDown,
                      onTap: () => _stepDown(context, store),
                    ),
                  ])),
                  Appear(order: 2, child: Raised(child: Column(children: [
                  Fold(
                    isFlat: true,
                    icon: Icons.speed_rounded,
                    title: s.speedAlerts,
                    note: switch (store.family?.speedLimit) {
                      null => s.noSpeedAlert,
                      final limit => s.kmh(limit),
                    },
                    children: [
                      Text(s.speedAlertsNote, style: text.bodySmall),
                      const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final limit in const [null, 80, 100, 120, 140])
                        ChoiceChip(
                          label: Text(
                            limit == null ? s.noSpeedAlert : s.kmh(limit),
                          ),
                          selected: store.family?.speedLimit == limit,
                          showCheckmark: false,
                          onSelected: store.can(Right.family)
                              ? (_) => runOrExplain(context, () async {
                                    await store.repository.setSpeedLimit(limit);
                                    await store.refreshFamily();
                                  })
                              : null,
                        ),
                    ],
                  ),
                    ],
                  ),
                  Divider(height: 1, indent: 56, color: context.palette.line),
                  Fold(
                    isFlat: true,
                    icon: Icons.help_outline_rounded,
                    title: s.adminCan,
                    children: [
                      Text(s.adminCanNote, style: text.bodyMedium),
                      if (iAmAdmin && onlyAdmin && members.length > 1) ...[
                        const SizedBox(height: 12),
                        Text(s.onlyAdmin, style: text.bodyMedium),
                      ],
                    ],
                  ),
                  ]))),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.name});

  final String name;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(s.renameFamily),
      content: TextField(controller: _name, autofocus: true, maxLength: 40),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _name.text.trim()),
          child: Text(s.save),
        ),
      ],
    );
  }
}
