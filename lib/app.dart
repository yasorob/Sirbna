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
    return store.familyName == null
        ? const WelcomeScreen()
        : const ShellScreen();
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
