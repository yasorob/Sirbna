import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../data/models.dart';
import '../theme.dart';
import 'history_screen.dart';
import 'map_screen.dart';
import 'places_screen.dart';
import 'settings_screen.dart';

/// The four tabs, plus the messages that can appear over any of them.
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  final _subscriptions = <StreamSubscription<Object?>>[];
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    final store = StoreScope.read(context);
    _subscriptions
      ..add(store.alerts.listen(_showEvent))
      ..add(
        store.repository.watchReplies().listen(
              (r) => _show('${r.memberName}: ${r.text}', SirbnaColors.navy),
            ),
      );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await store.start();
      await store.shareMyLocation();
    });
  }

  @override
  void dispose() {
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
