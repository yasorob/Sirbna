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
        backgroundColor: SirbnaColors.breeze,
        foregroundColor: SirbnaColors.navy,
        side: BorderSide.none,
      ),
    ),
    textTheme: const TextTheme(
      headlineSmall: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        height: 1.5,
      ),
      titleLarge: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        height: 1.5,
      ),
      titleMedium: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        height: 1.5,
      ),
      bodyLarge: TextStyle(fontSize: 16, height: 1.7),
      bodyMedium: TextStyle(fontSize: 14, height: 1.6),
      bodySmall: TextStyle(
        fontSize: 13,
        height: 1.5,
        color: SirbnaColors.slate,
      ),
    ),
    dividerColor: SirbnaColors.breeze,
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: SirbnaColors.navy,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
      contentTextStyle: buttonText.copyWith(fontSize: 15, color: Colors.white),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(26)),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: SirbnaColors.tealDark,
        selectedForegroundColor: Colors.white,
        backgroundColor: SirbnaColors.mist,
        foregroundColor: SirbnaColors.navy,
        side: BorderSide.none,
        minimumSize: const Size.fromHeight(46),
        textStyle: buttonText.copyWith(fontSize: 15),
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
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      elevation: 0,
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: SirbnaColors.breeze,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 25,
          color: states.contains(WidgetState.selected)
              ? SirbnaColors.tealDark
              : SirbnaColors.slate,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => buttonText.copyWith(
          fontSize: 12.5,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w400,
          color: states.contains(WidgetState.selected)
              ? SirbnaColors.tealDark
              : SirbnaColors.slate,
        ),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: SirbnaColors.mist,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        borderSide: BorderSide(color: SirbnaColors.teal, width: 2),
      ),
    ),
  );
}
