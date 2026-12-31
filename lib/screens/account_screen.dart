import 'package:flutter/material.dart';

import '../app.dart';
import '../brand/bird.dart';
import '../brand/looks.dart';
import '../data/family_store.dart';
import '../data/home_widgets.dart';
import '../data/update_check.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/layout.dart';
import '../widgets/member_pin.dart';
import '../widgets/option_row.dart';
import '../widgets/run_or_explain.dart';
import 'always_on_screen.dart';
import 'family_screen.dart';
import 'help_screen.dart';
import 'invite_screen.dart';
import 'profile_screen.dart';
import 'return_code_screen.dart';
import 'route_screen.dart';
import 'shell_screen.dart';
import 'sounds_screen.dart';
import 'widgets_screen.dart';

/// Me: my look, my sharing, the family, and this phone's settings.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  void _open(BuildContext context, Widget screen) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _leave(BuildContext context, FamilyStore store) async {
    final s = S.of(context);
    if (store.members.length == 1) return _leaveLast(context, store);
    final next = store.nextAdmin;
    final sure = await askFirst(
      context,
      title: s.leaveQuestion,
      note: [
        s.leaveNote,
        if (next != null) s.leaveAdmin(next.name),
      ].join('\n\n'),
      yes: s.leaveNow,
    );
    if (!sure || !context.mounted) return;
    await runOrExplain(context, store.leaveFamily);
  }

  /// The family goes with its last person, but not before a week, unless they
  /// want it gone.
  Future<void> _leaveLast(BuildContext context, FamilyStore store) async {
    final s = S.of(context);
    final settings = AppScope.read(context);
    final name = store.family?.name ?? '';
    final keep = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(s.leaveQuestion),
        content: Text(s.leaveLast),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.cancel),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: context.palette.danger,
            ),
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.eraseNow),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.leaveAndKeep),
          ),
        ],
      ),
    );
    if (keep == null || !context.mounted) return;
    await runOrExplain(context, () async {
      final code = await store.leaveFamily(keep: keep);
      if (code != null) settings.keepFamily(code, name);
    });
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
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        MemberAvatar(
                          member: me,
                          color: lookColor(me.color, index),
                          radius: 28,
                        ),
                        const PositionedDirectional(
                          end: -5,
                          bottom: -3,
                          child: CircleAvatar(
                            radius: 12,
                            backgroundColor: Colors.white,
                            foregroundColor: SirbnaColors.tealDark,
                            child: Icon(Icons.photo_camera_rounded, size: 15),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        Expanded(
          child: Narrow(child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
            children: [
              _FirstSteps(store: store, open: (screen) => _open(context, screen)),
              _SharingCard(store: store),
              const SizedBox(height: 14),
              OptionRow(
                icon: Icons.face_rounded,
                title: s.profile,
                onTap: () => _open(context, const ProfileScreen()),
              ),
              OptionRow(
                icon: Icons.route_rounded,
                title: s.dayRoute,
                onTap: () {
                  final id = store.me?.id;
                  if (id != null) _open(context, RouteScreen(memberId: id));
                },
              ),
              OptionRow(
                icon: Icons.replay_rounded,
                title: s.myReturnCode,
                onTap: () => _open(context, const ReturnCodeScreen()),
              ),
              _Title(s.familySettings),
              OptionRow(
                icon: Icons.groups_rounded,
                title: s.manageFamily,
                onTap: () => _open(context, const FamilyScreen()),
              ),
              OptionRow(
                icon: Icons.person_add_alt_1_rounded,
                title: s.inviteSomeone,
                onTap: () => _open(context, const InviteScreen()),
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
              const SizedBox(height: 10),
              OptionRow(
                icon: Icons.music_note_rounded,
                title: s.alertSounds,
                onTap: () => _open(context, const SoundsScreen()),
              ),
              if (HomeWidgets.isSupported)
                OptionRow(
                  icon: Icons.widgets_rounded,
                  title: s.widgets,
                  onTap: () => _open(context, const WidgetsScreen()),
                ),
              if (AppScope.watchOf(context).isSupported) ...[
                const SizedBox(height: 10),
                OptionRow(
                  icon: Icons.battery_saver_rounded,
                  title: s.alwaysOn,
                  onTap: () => _open(context, const AlwaysOnScreen()),
                ),
              ],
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
              OptionRow(
                icon: Icons.help_outline_rounded,
                title: s.howItWorks,
                onTap: () => _open(context, const HelpScreen()),
              ),
              OptionRow(
                icon: Icons.info_outline_rounded,
                title: s.about,
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: s.appName,
                  applicationVersion: appVersion,
                ),
              ),
              OptionRow(
                icon: Icons.logout_rounded,
                title: s.leave,
                color: palette.danger,
                onTap: () => _leave(context, store),
              ),
            ],
          )),
        ),
      ],
    );
  }
}

/// What is worth doing once, until it is done or closed.
class _FirstSteps extends StatelessWidget {
  const _FirstSteps({required this.store, required this.open});

  final FamilyStore store;
  final ValueChanged<Widget> open;

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context);
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final steps = [
      (
        store.me?.photo != null,
        s.stepPhoto,
        () => open(const ProfileScreen()),
      ),
      (
        store.members.length > 1,
        s.stepInvite,
        () => open(const InviteScreen()),
      ),
      (
        store.places.isNotEmpty,
        s.stepPlace,
        () => ShellScreen.around(context)?.openPlaces(),
      ),
      (
        settings.seenReturnCode,
        s.stepReturn,
        () => open(const ReturnCodeScreen()),
      ),
    ];
    final done = steps.where((step) => step.$1).length;
    if (store.me == null || settings.hideSteps || done == steps.length) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(18, 10, 8, 10),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(s.firstSteps, style: text.titleMedium)),
              // One bird for each step, colored in as they are done.
              for (var i = 0; i < steps.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Bird(
                    width: 20,
                    color: i < done ? palette.accent : palette.soft,
                  ),
                ),
              IconButton(
                tooltip: s.close,
                icon: const Icon(Icons.close_rounded, size: 20),
                color: palette.muted,
                onPressed: () => settings.hideSteps = true,
              ),
            ],
          ),
          for (final (isDone, label, go) in steps)
            if (!isDone)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: go,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Icon(
                        Icons.radio_button_off_rounded,
                        size: 21,
                        color: palette.accent,
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(label, style: text.bodyLarge)),
                      Icon(Icons.chevron_right_rounded, color: palette.muted),
                    ],
                  ),
                ),
              ),
        ],
      ),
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
