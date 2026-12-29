import 'package:flutter/material.dart';

import '../app.dart';
import '../brand/looks.dart';
import '../data/family_store.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/member_pin.dart';
import '../widgets/run_or_explain.dart';
import 'help_screen.dart';
import 'invite_screen.dart';
import 'profile_screen.dart';
import 'return_code_screen.dart';

/// Me: my look, my sharing, the family, and this phone's settings.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  void _open(BuildContext context, Widget screen) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _leave(BuildContext context, FamilyStore store) async {
    final s = S.of(context);
    final last = store.members.length == 1;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.leaveQuestion),
        content: Text(last ? '${s.leaveNote}\n\n${s.leaveLast}' : s.leaveNote),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.leaveNow),
          ),
        ],
      ),
    );
    if (!(sure ?? false) || !context.mounted) return;
    await runOrExplain(context, store.leaveFamily);
  }

  Future<void> _rename(BuildContext context, FamilyStore store) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(name: store.family?.name ?? ''),
    );
    if (name == null || name.isEmpty || !context.mounted) return;
    await runOrExplain(context, () => store.renameFamily(name));
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final settings = AppScope.of(context);
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final me = store.me;
    final index = me == null ? 0 : store.members.indexOf(me);
    return Column(
      children: [
        BrandHeader(
          title: me?.name ?? s.account,
          subtitle: store.family?.name,
          trailing: me == null
              ? null
              : InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _open(context, const ProfileScreen()),
                  child: CircleAvatar(
                    radius: 31,
                    backgroundColor: Colors.white,
                    child: MemberAvatar(
                      member: me,
                      color: lookColor(me.color, index),
                      radius: 28,
                    ),
                  ),
                ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
            children: [
              _SharingCard(store: store),
              const SizedBox(height: 14),
              _Row(
                icon: Icons.face_rounded,
                title: s.profile,
                onTap: () => _open(context, const ProfileScreen()),
              ),
              _Row(
                icon: Icons.replay_rounded,
                title: s.myReturnCode,
                onTap: () => _open(context, const ReturnCodeScreen()),
              ),
              _Title(s.familySettings),
              _Row(
                icon: Icons.person_add_alt_1_rounded,
                title: s.inviteSomeone,
                onTap: () => _open(context, const InviteScreen()),
              ),
              if (me?.isAdmin ?? false)
                _Row(
                  icon: Icons.edit_rounded,
                  title: s.renameFamily,
                  onTap: () => _rename(context, store),
                ),
              _Title(s.alerts),
              for (final (label, value, set) in [
                (
                  s.alertsPlaces,
                  settings.placeAlerts,
                  (bool on) => settings.placeAlerts = on,
                ),
                (
                  s.alertsChat,
                  settings.chatAlerts,
                  (bool on) => settings.chatAlerts = on,
                ),
                (
                  s.alertsSounds,
                  settings.sounds,
                  (bool on) => settings.sounds = on,
                ),
              ])
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  title: Text(label, style: text.titleMedium),
                  value: value,
                  onChanged: set,
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text(s.alertsAlways, style: text.bodySmall),
              ),
              _Title(s.appearance),
              _Choice<ThemeMode>(
                options: [
                  (ThemeMode.light, s.light),
                  (ThemeMode.dark, s.dark),
                  (ThemeMode.system, s.auto),
                ],
                picked: settings.themeMode,
                onPick: (mode) => settings.themeMode = mode,
              ),
              _Title(s.language),
              _Choice<bool>(
                options: const [(false, 'العربية'), (true, 'English')],
                picked: settings.isEnglish,
                onPick: (en) => settings.language = en ? 'en' : 'ar',
              ),
              const SizedBox(height: 20),
              _Row(
                icon: Icons.help_outline_rounded,
                title: s.howItWorks,
                onTap: () => _open(context, const HelpScreen()),
              ),
              _Row(
                icon: Icons.info_outline_rounded,
                title: s.about,
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: s.appName,
                  applicationVersion: '0.4.0',
                ),
              ),
              _Row(
                icon: Icons.logout_rounded,
                title: s.leave,
                color: palette.danger,
                onTap: () => _leave(context, store),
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

  /// Until I resume it myself.
  static const _open = Duration(days: 365 * 50);

  final FamilyStore store;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final until = store.me?.pausedUntil;
    final paused = store.me?.isPausedAt(store.now) ?? false;
    final soon =
        until != null && until.difference(store.now) < const Duration(days: 2);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.soft,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            !paused
                ? s.visible
                : soon
                    ? s.pausedUntil(clock(until))
                    : s.pausedOpen,
            style: text.titleLarge?.copyWith(fontSize: 19),
          ),
          Text(s.pauseNote, style: text.bodyMedium),
          const SizedBox(height: 14),
          if (paused)
            FilledButton(
              onPressed: () => runOrExplain(
                context,
                () => store.setPausedUntil(null),
              ),
              child: Text(s.resume),
            )
          else ...[
            Text(s.pauseFor, style: text.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, time) in [
                  (s.pauseHour, const Duration(hours: 1)),
                  (s.pauseFour, const Duration(hours: 4)),
                  (s.pauseOpen, _open),
                ])
                  ActionChip(
                    label: Text(label),
                    backgroundColor: palette.surface,
                    side: BorderSide.none,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    onPressed: () => runOrExplain(
                      context,
                      () => store.setPausedUntil(store.now.add(time)),
                    ),
                  ),
              ],
            ),
          ],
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

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
        child: Text(
          text,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(color: context.palette.accent),
        ),
      );
}

class _Choice<T extends Object> extends StatelessWidget {
  const _Choice({
    required this.options,
    required this.picked,
    required this.onPick,
  });

  final List<(T, String)> options;
  final T picked;
  final ValueChanged<T> onPick;

  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
        showSelectedIcon: false,
        segments: [
          for (final (value, label) in options)
            ButtonSegment(value: value, label: Text(label)),
        ],
        selected: {picked},
        onSelectionChanged: (choice) => onPick(choice.first),
      );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: palette.card,
        borderRadius: BorderRadius.circular(18),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          minTileHeight: 58,
          leading: Icon(icon, color: color ?? palette.accent),
          title: Text(
            title,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(color: color ?? palette.ink),
          ),
          trailing: Icon(Icons.chevron_right_rounded, color: palette.muted),
          onTap: onTap,
        ),
      ),
    );
  }
}
