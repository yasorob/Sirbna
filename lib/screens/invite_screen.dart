import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../data/family_repository.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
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

  Future<void> _copy(String familyName, String code) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(
      ClipboardData(
        text: 'انضموا لـ«$familyName» على تطبيق سربنا.\nرمز الدعوة: $code',
      ),
    );
    messenger.showSnackBar(
      const SnackBar(content: Text('انتسخت الدعوة. الصقها بمحادثة العيلة.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final family = store.family;
    if (family == null) return const Scaffold();
    final expired = !family.inviteExpiresAt.isAfter(store.now);
    final days = family.inviteExpiresAt.difference(store.now).inDays;
    return Scaffold(
      body: Column(
        children: [
          const BrandHeader(title: 'دعوة للعيلة', canGoBack: true),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
          const Text(
            'أرسل الرمز لشخص من عيلتك. ينزّل التطبيق، يختار «عندي رمز»، ويكتبه.',
            style: TextStyle(fontSize: 16, height: 1.7),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 12),
            decoration: BoxDecoration(
              color: SirbnaColors.breeze,
              borderRadius: BorderRadius.circular(20),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SelectableText(
                expired ? 'انتهى الرمز' : family.inviteCode,
                textDirection:
                    expired ? TextDirection.rtl : TextDirection.ltr,
                style: const TextStyle(
                  color: SirbnaColors.tealDark,
                  letterSpacing: 2,
                  fontSize: 34,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (!expired)
            Text(
              switch (days) {
                < 1 => 'ينتهي اليوم.',
                1 => 'باقي له يوم واحد.',
                2 => 'باقي له يومين.',
                _ => 'باقي له $days أيام.',
              },
              style: const TextStyle(color: SirbnaColors.slate),
            ),
          const SizedBox(height: 8),
          const Text(
            'أي أحد معه الرمز يقدر يدخل ويشوف أماكنكم. لا تنشره.',
            style: TextStyle(color: SirbnaColors.slate, height: 1.6),
          ),
          const SizedBox(height: 20),
          if (!expired)
            FilledButton.icon(
              onPressed: () =>
                  unawaited(_copy(family.name, family.inviteCode)),
              icon: const Icon(Icons.copy),
              label: const Text('انسخ الدعوة'),
            ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => runOrExplain(context, store.renewInvite),
            child: const Text('رمز جديد يلغي القديم'),
          ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
