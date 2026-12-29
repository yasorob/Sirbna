import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/run_or_explain.dart';
import 'history_screen.dart';
import 'map_screen.dart';
import 'places_screen.dart';
import 'settings_screen.dart';
import 'sos_alert_screen.dart';

/// The four tabs, plus the messages that can appear over any of them.
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen>
    with WidgetsBindingObserver {
  final _subscriptions = <StreamSubscription<Object?>>[];
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    final store = StoreScope.read(context);
    _subscriptions
      ..add(store.alerts.listen(_showEvent))
      ..add(
        store.repository.watchMessages().listen(_onMessage),
      );
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await store.start();
      await store.shareMyLocation();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(StoreScope.read(context).refresh());
    }
  }

  void _onMessage(FamilyMessage message) {
    if (!mounted || message.isMine) return;
    switch (message.kind) {
      case MessageKind.reply:
        _show('${message.memberName}: ${message.text}', SirbnaColors.navy);
      case MessageKind.ask:
        unawaited(_answer(message));
      case MessageKind.sos:
        unawaited(
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (_) => SosAlertScreen(message: message),
            ),
          ),
        );
    }
  }

  static const _replies = ['بالبيت', 'بالدوام', 'بالطريق', 'كل شي تمام'];

  Future<void> _answer(FamilyMessage ask) async {
    final reply = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${ask.memberName}: وينكم؟',
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              for (final text in _replies)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, text),
                    child: Text(text),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (reply == null || !mounted) return;
    final repository = StoreScope.read(context).repository;
    await runOrExplain(context, () => repository.sendReply(reply));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    super.dispose();
  }

  void _showEvent(FamilyEvent event) {
    final arrived = event.type == EventType.arrived;
    _show(
      event.title,
      arrived ? SirbnaColors.gold : SirbnaColors.navy,
      textColor: arrived ? SirbnaColors.navy : Colors.white,
    );
  }

  void _show(String text, Color color, {Color textColor = Colors.white}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: color,
        content: Text(
          text,
          style: TextStyle(
            fontFamily: 'Alexandria',
            fontFamilyFallback: const ['AlexandriaLatin'],
            color: textColor,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: const [
          MapScreen(),
          PlacesScreen(),
          HistoryScreen(),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'الخريطة',
          ),
          NavigationDestination(
            icon: Icon(Icons.home_work_outlined),
            selectedIcon: Icon(Icons.home_work),
            label: 'الأماكن',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: 'السجل'),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'الإعدادات',
          ),
        ],
      ),
    );
  }
}
