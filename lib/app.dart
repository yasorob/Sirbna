import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'brand/splash.dart';
import 'data/alert_player.dart';
import 'data/app_settings.dart';
import 'data/call_controller.dart';
import 'data/family_store.dart';
import 'l10n/strings.dart';
import 'screens/intro_screen.dart';
import 'screens/shell_screen.dart';
import 'screens/welcome_screen.dart';
import 'theme.dart';

class SirbnaApp extends StatelessWidget {
  const SirbnaApp({
    super.key,
    required this.store,
    required this.settings,
    required this.calls,
    required this.alerts,
    this.splash = false,
  });

  final FamilyStore store;
  final AppSettings settings;
  final CallController calls;
  final AlertPlayer alerts;
  final bool splash;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      settings: settings,
      alerts: alerts,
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
      StoreStatus.offline => _Offline(onRetry: store.load),
      StoreStatus.noFamily => AppScope.of(context).seenIntro
          ? const WelcomeScreen()
          : const IntroScreen(),
      StoreStatus.ready => const ShellScreen(),
    };
  }
}

class _Offline extends StatelessWidget {
  const _Offline({required this.onRetry});

  final VoidCallback onRetry;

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
              FilledButton(onPressed: onRetry, child: Text(s.retry)),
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
    required super.child,
  }) : super(notifier: settings);

  final AlertPlayer alerts;

  static AppSettings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppSettings read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AlertPlayer alertsOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.alerts;
}
