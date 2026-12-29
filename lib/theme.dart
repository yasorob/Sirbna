import 'package:flutter/material.dart';

/// Brand colors, from the Sirbna identity.
abstract final class SirbnaColors {
  static const teal = Color(0xFF0A8F86);

  /// Darker teal for buttons and small text, so white on it stays readable.
  static const tealDark = Color(0xFF077A72);
  static const navy = Color(0xFF12304A);
  static const breeze = Color(0xFFDDF0EE);
  static const mist = Color(0xFFF5F8F9);

  /// Gold is only for arrivals and alerts.
  static const gold = Color(0xFFF2A93B);
  static const slate = Color(0xFF4F6577);
  static const danger = Color(0xFFB3261E);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: SirbnaColors.teal).copyWith(
    primary: SirbnaColors.tealDark,
    onPrimary: Colors.white,
    secondary: SirbnaColors.navy,
    onSecondary: Colors.white,
    surface: Colors.white,
    onSurface: SirbnaColors.navy,
    error: SirbnaColors.danger,
  );
  const buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(16)),
  );
  const buttonText = TextStyle(
    fontFamily: 'Alexandria',
    fontFamilyFallback: ['AlexandriaLatin'],
    fontSize: 17,
    fontWeight: FontWeight.w600,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.white,
    fontFamily: 'Alexandria',
    fontFamilyFallback: const ['AlexandriaLatin'],
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: SirbnaColors.navy,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Alexandria',
        fontFamilyFallback: ['AlexandriaLatin'],
        color: SirbnaColors.navy,
        fontSize: 24,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: SirbnaColors.breeze,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: SirbnaColors.mist,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        borderSide: BorderSide.none,
      ),
    ),
  );
}
