import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'brand/splash.dart';
import 'data/alert_player.dart';
import 'data/app_settings.dart';
import 'data/background_watch.dart';
import 'data/call_controller.dart';
import 'data/family_store.dart';
import 'l10n/strings.dart';
import 'screens/intro_screen.dart';
import 'screens/shell_screen.dart';
import 'screens/welcome_screen.dart';
import 'theme.dart';
import 'widgets/layout.dart';

class SirbnaApp extends StatelessWidget {
  const SirbnaApp({
    super.key,
    required this.store,
    required this.settings,
    required this.calls,
    required this.alerts,
    this.watch,
    this.splash = false,
  });

  final FamilyStore store;
  final AppSettings settings;
  final CallController calls;
  final AlertPlayer alerts;
  final BackgroundWatch? watch;
  final bool splash;

  static final _noWatch = BackgroundWatch();

  @override
  Widget build(BuildContext context) {
    return AppScope(
      settings: settings,
      alerts: alerts,
      watch: watch ?? _noWatch,
      child: CallScope(
        calls: calls,
        child: StoreScope(
          store: store,
          child: ListenableBuilder(
            listenable: settings,
            builder: (context, _) => MaterialApp(
              onGenerateTitle: (context) => S.of(context).appName,
              debugShowCheckedModeBanner: false,
              theme: buildTheme(),
              darkTheme: buildTheme(Palette.night),
              themeMode: settings.themeMode,
              locale: settings.locale,
              supportedLocales: const [Locale('ar'), Locale('en')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              // Follows the phone's larger text, up to where pages still fit.
              builder: (context, child) => TopBar(
                isDark: Theme.of(context).brightness == Brightness.dark,
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.4,
                  child: child!,
                ),
              ),
              home: SplashGate(enabled: splash, child: const _Root()),
            ),
          ),
        ),
      ),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return switch (store.status) {
      StoreStatus.loading =>
        const Scaffold(body: Center(child: CircularProgressIndicator())),
      StoreStatus.offline => _Offline(store: store),
      StoreStatus.noFamily => AppScope.of(context).seenIntro
          ? const WelcomeScreen()
          : const IntroScreen(),
      StoreStatus.ready => const ShellScreen(),
    };
  }
}

class _Offline extends StatefulWidget {
  const _Offline({required this.store});

  final FamilyStore store;

  @override
  State<_Offline> createState() => _OfflineState();
}

class _OfflineState extends State<_Offline> {
  /// Opens by itself once the connection is back.
  late final _retry = Timer.periodic(
    const Duration(seconds: 6),
    (_) => widget.store.load(quietly: true),
  );

  @override
  void initState() {
    super.initState();
    _retry.isActive;
  }

  @override
  void dispose() {
    _retry.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                s.noConnection,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, height: 1.6),
              ),
              const SizedBox(height: 18),
              FilledButton(onPressed: widget.store.load, child: Text(s.retry)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Makes the [FamilyStore] available to every screen and rebuilds on change.
class StoreScope extends InheritedNotifier<FamilyStore> {
  const StoreScope({
    super.key,
    required FamilyStore store,
    required super.child,
  }) : super(notifier: store);

  static FamilyStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  static FamilyStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}

/// The same for the voice call.
class CallScope extends InheritedNotifier<CallController> {
  const CallScope({
    super.key,
    required CallController calls,
    required super.child,
  }) : super(notifier: calls);

  static CallController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CallScope>()!.notifier!;

  static CallController read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<CallScope>()!.notifier!;
}

/// The same for this phone's settings, and for its sounds and notifications.
class AppScope extends InheritedNotifier<AppSettings> {
  const AppScope({
    super.key,
    required AppSettings settings,
    required this.alerts,
    required this.watch,
    required super.child,
  }) : super(notifier: settings);

  final AlertPlayer alerts;
  final BackgroundWatch watch;

  static BackgroundWatch watchOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.watch;

  static AppSettings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppSettings read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AlertPlayer alertsOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.alerts;
}
