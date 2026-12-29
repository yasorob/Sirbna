import 'package:flutter/material.dart';

import '../app.dart';
import '../data/family_store.dart';
import '../theme.dart';
import '../widgets/run_or_explain.dart';
import '../widgets/time_label.dart';
import 'invite_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _confirmLeave(BuildContext context, FamilyStore store) async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تطلع من العيلة؟'),
        content: const Text('نحذف مكانك وسجلك، وتحتاج رمز جديد لترجع. لو كنت آخر واحد، تنحذف العيلة كلها.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('اطلع واحذف'),
          ),
        ],
      ),
    );
    if (!(leave ?? false) || !context.mounted) return;
    await runOrExplain(context, store.leaveFamily);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final until = store.me?.pausedUntil;
    final paused = store.me?.isPausedAt(store.now) ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Card(
            elevation: 0,
            color: SirbnaColors.breeze,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    paused && until != null
                        ? 'مشاركتك متوقفة لين ${clockLabel(until)}'
                        : 'مكانك ظاهر للعيلة',
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'لما توقفها، العيلة تشوف إنها متوقفة، وما يوصلهم مكانك.',
                    style: TextStyle(height: 1.6),
                  ),
                  const SizedBox(height: 14),
                  if (paused)
                    FilledButton(
                      onPressed: () => runOrExplain(
                        context,
                        () => store.setPausedUntil(null),
                      ),
                      child: const Text('رجّع المشاركة'),
                    )
                  else
                    OutlinedButton(
                      onPressed: () => runOrExplain(
                        context,
                        () => store.setPausedUntil(
                          store.now.add(const Duration(hours: 1)),
                        ),
                      ),
                      child: const Text('وقّفها ساعة'),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            leading: const Icon(Icons.person_add_alt),
            title: const Text('ادعُ أحد للعيلة'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const InviteScreen()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('الخروج من العيلة'),
            onTap: () => _confirmLeave(context, store),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('عن سربنا والتراخيص'),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'سربنا',
              applicationVersion: '0.2.0',
            ),
          ),
        ],
      ),
    );
  }
}
