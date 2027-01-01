import 'package:flutter/material.dart';

import '../app.dart';
import '../brand/looks.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/member_pin.dart';
import '../widgets/layout.dart';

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
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: SheetLines(child: SingleChildScrollView(
        padding: Gaps.sheet,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.asked, style: text.titleLarge),
            Text(
              s.askedNote,
              style: text.bodyMedium?.copyWith(color: context.palette.muted),
            ),
            const SizedBox(height: 12),
            for (final (i, member) in store.members.indexed)
              if (!member.isMe)
                _Answer(
                  member: member,
                  color: lookColor(member.color, i),
                  reply: store.replies[member.id]?.text,
                ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(s.ok),
            ),
          ],
        ),
      )),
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
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final answered = reply != null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          MemberAvatar(member: member, color: color),
          const SizedBox(width: 12),
          Expanded(child: Text(member.name, style: text.titleMedium)),
          // At the end of the line, and as wide as its words.
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 190),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: answered ? palette.accent : palette.card,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                answered ? s.quick(reply!) : s.waiting,
                style: text.bodyMedium?.copyWith(
                  color: answered ? palette.onAccent : palette.muted,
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
