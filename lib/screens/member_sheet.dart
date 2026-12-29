import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../brand/looks.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/code_card.dart';
import '../widgets/member_pin.dart';
import '../widgets/open_link.dart';
import '../widgets/run_or_explain.dart';

/// Where someone is, in a few words.
String whereabouts(S s, FamilyStore store, Member member) {
  if (member.isPausedAt(store.now)) return s.sharingPaused;
  final updatedAt = member.updatedAt;
  if (updatedAt == null) return s.noLocationYet;
  final distance = member.isMe ? null : store.distanceTo(member);
  final where = store.placeOf(member)?.name ??
      (distance == null ? null : s.distance(distance));
  final ago = s.ago(updatedAt, store.now);
  return where == null ? ago : '$where · $ago';
}

/// Everything about one person, and everything to do with them.
Future<void> showMemberSheet(BuildContext context, String memberId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _MemberSheet(memberId: memberId),
    );

class _MemberSheet extends StatelessWidget {
  const _MemberSheet({required this.memberId});

  final String memberId;

  Future<void> _remove(
    BuildContext context,
    FamilyStore store,
    Member member,
  ) async {
    final s = S.of(context);
    final navigator = Navigator.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.removeQuestion(member.name)),
        content: Text(s.removeNote),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.removeFromFamily),
          ),
        ],
      ),
    );
    if (!(sure ?? false) || !context.mounted) return;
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
              const SizedBox(height: 14),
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
    final alone = member.isMe;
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
                          if (member.isAdmin) ...[
                            const SizedBox(width: 8),
                            _Tag(text: s.admin),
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
            if (!alone) ...[
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Action(
                    icon: Icons.headset_mic_rounded,
                    label: s.callHere,
                    onTap: () {
                      final calls = CallScope.read(context);
                      Navigator.pop(context);
                      unawaited(calls.call(member.id));
                    },
                  ),
                  _Action(
                    icon: Icons.call_rounded,
                    label: s.phoneCall,
                    onTap: phone == null
                        ? null
                        : () => openLink(context, phoneLink(phone)),
                  ),
                  _Action(
                    icon: Icons.chat_rounded,
                    label: s.whatsApp,
                    onTap: phone == null
                        ? null
                        : () => openLink(context, whatsAppLink(phone)),
                  ),
                  _Action(
                    icon: Icons.directions_rounded,
                    label: s.directions,
                    onTap: position == null
                        ? null
                        : () => openLink(context, directionsLink(position)),
                  ),
                ],
              ),
              if (phone == null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    s.noNumber,
                    textAlign: TextAlign.center,
                    style: text.bodySmall,
                  ),
                ),
              const SizedBox(height: 14),
              ListTile(
                leading: const Icon(Icons.replay_rounded),
                title: Text(s.makeReturnCode),
                subtitle: Text(s.returnHint),
                onTap: () => _returnCode(context, store, member),
              ),
              if (iAmAdmin) ...[
                ListTile(
                  leading: const Icon(Icons.shield_outlined),
                  title: Text(member.isAdmin ? s.removeAdmin : s.makeAdmin),
                  onTap: () => runOrExplain(
                    context,
                    () => store.repository.setAdmin(member.id, !member.isAdmin),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.person_remove_rounded),
                  iconColor: context.palette.danger,
                  textColor: context.palette.danger,
                  title: Text(s.removeFromFamily),
                  onTap: () => _remove(context, store, member),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        decoration: BoxDecoration(
          color: context.palette.soft,
          borderRadius: BorderRadius.circular(10),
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

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final on = onTap != null;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          child: Column(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: on ? palette.accent : palette.card,
                foregroundColor: on ? palette.onAccent : palette.muted,
                child: Icon(icon),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: on ? palette.ink : palette.muted,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
