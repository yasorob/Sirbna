import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/family_store.dart';
import 'screens/shell_screen.dart';
import 'screens/welcome_screen.dart';
import 'theme.dart';

class SirbnaApp extends StatelessWidget {
  const SirbnaApp({super.key, required this.store});

  final FamilyStore store;

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: store,
      child: MaterialApp(
        title: 'سربنا',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const _Root(),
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
      StoreStatus.noFamily => const WelcomeScreen(),
      StoreStatus.ready => const ShellScreen(),
    };
  }
}

class _Offline extends StatelessWidget {
  const _Offline({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'ما قدرنا نوصل للسيرفر. تأكد من النت.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, height: 1.6),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: onRetry,
                child: const Text('جرّب مرة ثانية'),
              ),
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
