import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Brand colors, from the Sirbna identity.
abstract final class SirbnaColors {
  static const teal = Color(0xFF0A8F86);

  /// Darker teal for buttons and small text, so white on it stays readable.
  static const tealDark = Color(0xFF077A72);
  static const tealLight = Color(0xFF3CC9BC);
  static const navy = Color(0xFF12304A);
  static const breeze = Color(0xFFDDF0EE);
  static const mist = Color(0xFFF5F8F9);

  /// Gold is only for arrivals and alerts.
  static const gold = Color(0xFFF2A93B);
  static const slate = Color(0xFF4F6577);
  static const danger = Color(0xFFB3261E);

  /// Asking the family for help: warm, not frightening.
  static const fazaa = Color(0xFFBF4F38);
  static const fazaaSoft = Color(0xFFFFEFE7);
}

/// The colors that change between day and night.
///
/// Day is white and breeze with navy text. Night is the brand's other
/// approved pairing: light teal on navy.
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.surface,
    required this.page,
    required this.raised,
    required this.line,
    required this.lift,
    required this.card,
    required this.soft,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.header,
    required this.headerBird,
    required this.danger,
    required this.map,
    required this.chatBird,
  });

  static const day = Palette(
    surface: Colors.white,
    page: Color(0xFFF4F8F9),
    raised: Colors.white,
    line: Color(0xFFEDF2F4),
    lift: [
      BoxShadow(color: Color(0x0D12304A), blurRadius: 18, offset: Offset(0, 4)),
    ],
    card: Color(0xFFEBF1F3),
    soft: SirbnaColors.breeze,
    ink: SirbnaColors.navy,
    muted: SirbnaColors.slate,
    accent: SirbnaColors.tealDark,
    onAccent: Colors.white,
    header: SirbnaColors.teal,
    headerBird: Color(0xFF1F9C93),
    danger: SirbnaColors.danger,
    map: Color(0xFFEDF5F4),
    chatBird: Color(0xFFF0F6F6),
  );

  static const night = Palette(
    surface: Color(0xFF0C2233),
    page: Color(0xFF0C2233),
    raised: Color(0xFF132F45),
    line: Color(0xFF1C3D57),
    lift: [],
    card: Color(0xFF132F45),
    soft: Color(0xFF17405A),
    ink: Color(0xFFEAF4F4),
    muted: Color(0xFF9DB4C0),
    accent: SirbnaColors.tealLight,
    onAccent: Color(0xFF0C2233),
    header: SirbnaColors.navy,
    headerBird: Color(0xFF1B4360),
    danger: Color(0xFFFF8A80),
    map: Color(0xFF0F2A3F),
    chatBird: Color(0xFF112A3E),
  );

  /// Sheets, bars and what lies over the map.
  final Color surface;

  /// Behind the cards of a page.
  final Color page;
  final Color raised;

  /// Between the lines of a card.
  final Color line;

  /// The shadow of a card. There is none at night.
  final List<BoxShadow> lift;

  /// Fields, and what isn't picked.
  final Color card;

  /// Behind icons and quiet buttons.
  final Color soft;
  final Color ink;
  final Color muted;

  /// Buttons, links and what is selected.
  final Color accent;
  final Color onAccent;
  final Color header;
  final Color headerBird;

  /// For text and icons. The emergency screens keep the full red.
  final Color danger;

  /// Behind the map while it loads. The same color as the map's land.
  final Color map;
  final Color chatBird;

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) => t < 0.5 || other == null ? this : other;
}

extension PaletteContext on BuildContext {
  Palette get palette => Theme.of(this).extension<Palette>() ?? Palette.day;
}

ThemeData buildTheme([Palette palette = Palette.day]) {
  final brightness =
      palette == Palette.night ? Brightness.dark : Brightness.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: SirbnaColors.teal,
    brightness: brightness,
  ).copyWith(
    primary: palette.accent,
    onPrimary: palette.onAccent,
    secondary: palette.ink,
    onSecondary: palette.surface,
    surface: palette.surface,
    onSurface: palette.ink,
    onSurfaceVariant: palette.muted,
    error: palette.danger,
    // What is picked among several, such as a day.
    secondaryContainer: palette.accent,
    onSecondaryContainer: palette.onAccent,
  );
  const buttonShape = StadiumBorder();
  const buttonText = TextStyle(
    fontFamily: 'Alexandria',
    fontFamilyFallback: ['AlexandriaLatin'],
    fontSize: 17,
    fontWeight: FontWeight.w600,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: brightness,
    extensions: [palette],
    scaffoldBackgroundColor: palette.page,
    splashFactory: InkSparkle.splashFactory,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        TargetPlatform.android: const PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.iOS: const CupertinoPageTransitionsBuilder(),
        for (final other in const [
          TargetPlatform.macOS,
          TargetPlatform.windows,
          TargetPlatform.linux,
        ])
          other: FadeForwardsPageTransitionsBuilder(
            backgroundColor: palette.page,
          ),
      },
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide.none,
      backgroundColor: palette.card,
      disabledColor: palette.card,
      selectedColor: palette.accent,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      labelStyle: buttonText.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: palette.ink,
      ),
      secondaryLabelStyle: buttonText.copyWith(
        fontSize: 14,
        color: palette.onAccent,
      ),
    ),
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
        backgroundColor: palette.soft,
        foregroundColor: palette.ink,
        side: BorderSide.none,
      ),
    ),
    textTheme: TextTheme(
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
        color: palette.muted,
      ),
    ),
    dividerColor: palette.soft,
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: palette.ink,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
      contentTextStyle:
          buttonText.copyWith(fontSize: 15, color: palette.surface),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(26)),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: palette.page,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      foregroundColor: palette.ink,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Alexandria',
        fontFamilyFallback: ['AlexandriaLatin'],
        color: palette.ink,
        fontSize: 21,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      elevation: 0,
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: palette.soft,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 25,
          color: states.contains(WidgetState.selected)
              ? palette.accent
              : palette.muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => buttonText.copyWith(
          fontSize: 12.5,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w400,
          color: states.contains(WidgetState.selected)
              ? palette.accent
              : palette.muted,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
        borderSide: BorderSide(color: palette.accent, width: 2),
      ),
    ),
  );
}
