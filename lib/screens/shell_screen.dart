import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../widgets/run_or_explain.dart';
import 'arrival_sheet.dart';
import 'history_screen.dart';
import 'map_screen.dart';
import 'places_screen.dart';
import 'reply_sheet.dart';
import 'settings_screen.dart';
import 'sos_alert_screen.dart';

/// The four tabs, plus what can appear over any of them: calls for help,
/// questions, replies and arrivals.
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen>
    with WidgetsBindingObserver {
  final _subscriptions = <StreamSubscription<Object?>>[];
  late final FamilyStore _store = StoreScope.read(context);
  int _tab = 0;
  bool _sosOpen = false;
  bool _sheetOpen = false;

  @override
  void initState() {
    super.initState();
    _subscriptions
      ..add(_store.alerts.listen(_onEvent))
      ..add(_store.repository.watchMessages().listen(_onMessage));
    _store.addListener(_showSos);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _store.start();
      await _store.shareMyLocation();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store.removeListener(_showSos);
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_store.refresh());
  }

  /// Shows one call at a time. Closing it closes it for good on this phone.
  Future<void> _showSos() async {
    if (_sosOpen || !mounted) return;
    final call = _store.pendingSos.firstOrNull;
    if (call == null) return;
    _sosOpen = true;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => SosAlertScreen(message: call),
      ),
    );
    _sosOpen = false;
    await _store.dismissSos(call.id);
  }

  void _onMessage(FamilyMessage message) {
    if (!mounted || message.isMine) return;
    if (message.kind == MessageKind.ask) {
      unawaited(_reply(message));
    } else {
      _show('${message.memberName}: ${message.text}');
    }
  }

  Future<void> _reply(FamilyMessage ask) async {
    if (_sheetOpen) return;
    _sheetOpen = true;
    final reply = await showReplySheet(context, ask.memberName);
    _sheetOpen = false;
    if (reply != null) await _send(reply);
  }

  Future<void> _onEvent(FamilyEvent event) async {
    if (!mounted) return;
    if (event.type == EventType.left || _sheetOpen || _sosOpen) {
      _show(event.title);
      return;
    }
    _sheetOpen = true;
    final greet = await showArrivalSheet(context, event);
    _sheetOpen = false;
    if (greet ?? false) await _send('الحمد لله على السلامة');
  }

  Future<void> _send(String text) async {
    if (!mounted) return;
    final sent = await runOrExplain(
      context,
      () => _store.repository.sendReply(text),
    );
    if (sent) _show('وصل ردّك للعيلة');
  }

  void _show(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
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
            selectedIcon: Icon(Icons.map_rounded),
            label: 'الخريطة',
          ),
          NavigationDestination(
            icon: Icon(Icons.home_work_outlined),
            selectedIcon: Icon(Icons.home_work_rounded),
            label: 'الأماكن',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_rounded),
            label: 'السجل',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'الإعدادات',
          ),
        ],
      ),
    );
  }
}
