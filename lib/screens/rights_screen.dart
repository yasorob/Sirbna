import 'package:flutter/material.dart';

import '../app.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../widgets/brand_header.dart';
import '../widgets/layout.dart';
import '../widgets/run_or_explain.dart';
import '../theme.dart';
import '../widgets/option_row.dart';

const roleIcons = {
  Role.admin: Icons.shield_rounded,
  Role.deputy: Icons.support_agent_rounded,
  Role.member: Icons.person_rounded,
  Role.child: Icons.child_care_rounded,
};

/// What someone is in the family and may do. Only an admin can change it;
/// everyone can read their own.
class RightsScreen extends StatelessWidget {
  const RightsScreen({super.key, required this.memberId});

  final String memberId;

  Future<void> _setRole(BuildContext context, Member member, Role role) async {
    if (role == member.role) return;
    final s = S.of(context);
    final repository = StoreScope.read(context).repository;
    // An admin can only be moved by another one, so this needs a second look.
    if (role == Role.admin &&
        !await askFirst(
          context,
          title: s.makeAdminQuestion(member.name),
          note: s.adminCanNote,
          yes: s.makeAdmin,
        )) {
      return;
    }
    if (!context.mounted) return;
    await runOrExplain(context, () => repository.setRole(member.id, role));
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final member = store.memberById(memberId);
    if (member == null) return const Scaffold();
    final mayChange = (store.me?.isAdmin ?? false) && !member.isMe;
    final rights = member.rights;
    return Scaffold(
      body: Column(
        children: [
          BrandHeader(
            title: member.isMe ? s.myRights : member.name,
            subtitle: member.isMe ? s.myRightsNote : s.roleAndRights,
            canGoBack: true,
          ),
          Expanded(
            child: Narrow(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
                  for (final role in Role.values)
                    if (mayChange || role == member.role)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: role == member.role
                              ? palette.soft
                              : palette.raised,
                          borderRadius: BorderRadius.circular(22),
                          child: ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(22),
                            ),
                            leading:
                                Icon(roleIcons[role], color: palette.accent),
                            title: Text(
                              s.roleName(role),
                              style: text.titleMedium,
                            ),
                            subtitle:
                                Text(s.roleNote(role), style: text.bodySmall),
                            trailing: role == member.role
                                ? Icon(
                                    Icons.check_circle_rounded,
                                    color: palette.accent,
                                  )
                                : null,
                            onTap: mayChange
                                ? () => _setRole(context, member, role)
                                : null,
                          ),
                        ),
                      ),
                  const SizedBox(height: 8),
                  OptionGroup(inset: 18, children: [
                  for (final right in Right.values)
                    if (right != Right.leave || member.role == Role.child)
                      SwitchListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 18),
                        title: Text(s.rightName(right), style: text.titleMedium?.copyWith(fontSize: 16)),
                        value: rights.contains(right),
                        onChanged: mayChange && !member.isAdmin
                            ? (on) => runOrExplain(
                                  context,
                                  () => store.repository.setRights(
                                    member.id,
                                    on
                                        ? {...rights, right}
                                        : ({...rights}..remove(right)),
                                  ),
                                )
                            : null,
                      ),
                  ]),
                  if (mayChange && member.ownRights != null)
                    TextButton(
                      onPressed: () => runOrExplain(
                        context,
                        () => store.repository.setRights(member.id, null),
                      ),
                      child: Text(s.rightsBack),
                    ),
                  if (mayChange)
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(s.rightsTold, style: text.bodySmall),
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
