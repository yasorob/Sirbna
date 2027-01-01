import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../data/family_repository.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/code_card.dart';
import '../widgets/layout.dart';
import '../widgets/open_link.dart';
import '../widgets/run_or_explain.dart';

/// Shows the code that lets someone into the family.
class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key});

  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> {
  @override
  void initState() {
    super.initState();
    final store = StoreScope.read(context);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await store.refreshFamily();
      } on FamilyException {
        // The code already on the screen stays.
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: context.palette.muted);
    final family = store.family;
    if (family == null) return const Scaffold();
    final expired = !family.inviteExpiresAt.isAfter(store.now);
    final days = family.inviteExpiresAt.difference(store.now).inDays;
    final invite = s.inviteText(family.name, family.inviteCode);
    return Scaffold(
      body: Column(
        children: [
          BrandHeader(title: s.invite, canGoBack: true),
          Expanded(
            child: Narrow(child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(s.inviteNote, style: text.bodyLarge),
                const SizedBox(height: 16),
                if (expired)
                  Text(
                    s.codeExpired,
                    textAlign: TextAlign.center,
                    style: text.titleLarge,
                  )
                else ...[
                  CodeCard(code: family.inviteCode, canCopy: false),
                  const SizedBox(height: 12),
                  Text(s.codeLeft(days), style: muted),
                ],
                const SizedBox(height: 4),
                Text(s.codeCare, style: muted),
                const SizedBox(height: 24),
                if (!expired) ...[
                  FilledButton.icon(
                    onPressed: () => openLink(context, whatsAppShare(invite)),
                    icon: const Icon(Icons.send_rounded),
                    label: Text(s.sendWhatsApp),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      await Clipboard.setData(ClipboardData(text: invite));
                      messenger.showSnackBar(
                        SnackBar(content: Text(s.copied)),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded),
                    label: Text(s.copyInvite),
                  ),
                  const SizedBox(height: 12),
                ],
                TextButton(
                  onPressed: () => runOrExplain(context, store.renewInvite),
                  child: Text(s.newCode),
                ),
              ],
            )),
          ),
        ],
      ),
    );
  }
}
