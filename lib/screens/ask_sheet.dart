import 'package:flutter/material.dart';

import '../app.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/member_pin.dart';

/// After "وينكم؟": shows who has answered so far, and what they said.
Future<void> showAskSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _AskSheet(),
    );

class _AskSheet extends StatelessWidget {
  const _AskSheet();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('سألنا العيلة: وينكم؟', style: text.titleLarge),
            Text(
              'طلع لهم سؤالك، ويختارون الرد بضغطة. الردود تظهر هنا أول ما توصل.',
              style: text.bodyMedium?.copyWith(color: SirbnaColors.slate),
            ),
            const SizedBox(height: 12),
            for (final (i, member) in store.members.indexed)
              if (!member.isMe)
                _Answer(
                  member: member,
                  color: memberColor(i),
                  reply: store.replies[member.id]?.text,
                ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('تمام'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Answer extends StatelessWidget {
  const _Answer({
    required this.member,
    required this.color,
    required this.reply,
  });

  final Member member;
  final Color color;
  final String? reply;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final answered = reply != null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          MemberAvatar(member: member, color: color),
          const SizedBox(width: 12),
          Expanded(child: Text(member.name, style: text.titleMedium)),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: answered ? SirbnaColors.tealDark : SirbnaColors.mist,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                reply ?? 'ننتظر الرد...',
                style: text.bodyMedium?.copyWith(
                  color: answered ? Colors.white : SirbnaColors.slate,
                  fontWeight: answered ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
