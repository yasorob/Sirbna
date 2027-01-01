import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app.dart';
import '../data/background_watch.dart';
import '../data/location_service.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/layout.dart';

/// What the phone has to allow for Sirbna to work while it is closed.
class AlwaysOnScreen extends StatefulWidget {
  const AlwaysOnScreen({super.key});

  @override
  State<AlwaysOnScreen> createState() => _AlwaysOnScreenState();
}

class _AlwaysOnScreenState extends State<AlwaysOnScreen> {
  WatchNeed? _asking;

  @override
  void initState() {
    super.initState();
    AppScope.watchOf(context).check();
  }

  Future<void> _fix(BackgroundWatch watch, WatchNeed need) async {
    setState(() => _asking = need);
    await watch.fix(need);
    if (mounted) setState(() => _asking = null);
  }

  @override
  Widget build(BuildContext context) {
    final watch = AppScope.watchOf(context);
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: Column(
        children: [
          BrandHeader(title: s.alwaysOn, canGoBack: true),
          Expanded(
            child: Narrow(
              child: ListenableBuilder(
                listenable: watch,
                builder: (context, _) => ListView(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                  children: [
                    Text(
                      watch.missing.isEmpty
                          ? s.alwaysOnDone
                          : kIsWeb
                              ? s.alwaysOnWebNote
                              : s.alwaysOnNote,
                      style: text.bodyLarge,
                    ),
                    const SizedBox(height: 16),
                    for (final need in watch.offered)
                      _Need(
                        need: need,
                        isMissing: watch.missing.contains(need),
                        isNext: need ==
                            watch.offered
                                .where(watch.missing.contains)
                                .firstOrNull,
                        isAsking: _asking == need,
                        onFix: () => _fix(watch, need),
                      ),
                    const SizedBox(height: 8),
                    Text(
                      kIsWeb ? s.alwaysOnWeb : s.alwaysOnPhones,
                      style: text.bodyMedium?.copyWith(color: palette.muted),
                    ),
                    if (!kIsWeb)
                    TextButton(
                      onPressed: () => StoreScope.read(context)
                          .location
                          .openSettings(LocationAccess.blocked),
                      child: Text(s.openSettings),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Need extends StatelessWidget {
  const _Need({
    required this.need,
    required this.isMissing,
    required this.isNext,
    required this.isAsking,
    required this.onFix,
  });

  final WatchNeed need;
  final bool isMissing;
  final bool isNext;
  final bool isAsking;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final (icon, title, note) = switch (need) {
      WatchNeed.notifications => (
          Icons.notifications_active_rounded,
          s.needNotifications,
          s.needNotificationsNote,
        ),
      WatchNeed.location => (
          Icons.my_location_rounded,
          s.needLocation,
          s.needLocationNote,
        ),
      WatchNeed.battery => (
          Icons.battery_charging_full_rounded,
          s.needBattery,
          s.needBatteryNote,
        ),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.raised,
        boxShadow: palette.lift,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: palette.accent),
              const SizedBox(width: 12),
              Expanded(child: Text(title, style: text.titleMedium)),
              if (!isMissing)
                Icon(Icons.check_circle_rounded, color: palette.accent),
            ],
          ),
          if (isMissing) ...[
            const SizedBox(height: 4),
            Text(note, style: text.bodyMedium),
            const SizedBox(height: 12),
            // One clear next step. The others wait their turn.
            if (isNext)
              FilledButton(
                onPressed: isAsking ? null : onFix,
                child: Text(s.allow),
              )
            else
              OutlinedButton(
                onPressed: isAsking ? null : onFix,
                child: Text(s.allow),
              ),
          ],
        ],
      ),
    );
  }
}
