import 'package:flutter/material.dart';

import '../app.dart';
import '../data/family_store.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/run_or_explain.dart';
import '../widgets/time_label.dart';
import 'help_screen.dart';
import 'invite_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _confirmLeave(BuildContext context, FamilyStore store) async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تطلع من العيلة؟'),
        content: const Text(
          'نحذف مكانك وسجلك، وتحتاج رمز جديد لترجع. لو كنت آخر واحد، تنحذف العيلة كلها.',
        ),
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

  void _open(BuildContext context, Widget screen) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return Column(
      children: [
        BrandHeader(
          title: store.me?.name ?? 'الإعدادات',
          subtitle: store.family?.name,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
            children: [
              _SharingCard(store: store),
              const SizedBox(height: 14),
              _Row(
                icon: Icons.person_add_alt_1_rounded,
                title: 'ادعُ أحد للعيلة',
                onTap: () => _open(context, const InviteScreen()),
              ),
              _Row(
                icon: Icons.help_outline_rounded,
                title: 'كيف يشتغل سربنا؟',
                onTap: () => _open(context, const HelpScreen()),
              ),
              _Row(
                icon: Icons.info_outline_rounded,
                title: 'عن سربنا والتراخيص',
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'سربنا',
                  applicationVersion: '0.3.0',
                ),
              ),
              _Row(
                icon: Icons.logout_rounded,
                title: 'الخروج من العيلة',
                color: SirbnaColors.danger,
                onTap: () => _confirmLeave(context, store),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SharingCard extends StatelessWidget {
  const _SharingCard({required this.store});

  final FamilyStore store;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final until = store.me?.pausedUntil;
    final paused = store.me?.isPausedAt(store.now) ?? false;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: SirbnaColors.breeze,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            paused && until != null
                ? 'مشاركتك متوقفة لين ${clockLabel(until)}'
                : 'مكانك ظاهر للعيلة',
            style: text.titleLarge?.copyWith(fontSize: 19),
          ),
          Text(
            'لما توقفها، العيلة تشوف إنها متوقفة، وما يوصلهم مكانك.',
            style: text.bodyMedium,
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
              style: OutlinedButton.styleFrom(backgroundColor: Colors.white),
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
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.onTap,
    this.color = SirbnaColors.navy,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: SirbnaColors.mist,
        borderRadius: BorderRadius.circular(18),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          minTileHeight: 60,
          leading: Icon(icon, color: color),
          title: Text(
            title,
            style:
                Theme.of(context).textTheme.titleMedium?.copyWith(color: color),
          ),
          trailing: const Icon(
            Icons.chevron_right_rounded,
            color: SirbnaColors.slate,
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}
