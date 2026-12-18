import 'package:material_ui/material_ui.dart';

abstract final class Layout {
  static const rail = 840.0, expanded = 1130.0;
  static double inset(double width) => width < 550
      ? 18
      : width < 900
      ? 26
      : 36;
}

extension ColorsOf on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get type => Theme.of(this).textTheme;
  bool get dark => colors.brightness == Brightness.dark;
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final c =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff6750a4),
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xffcbb5ff) : const Color(0xff6242b5),
        surface: dark ? const Color(0xff17151f) : const Color(0xfff4f3fa),
        surfaceContainerLowest: dark ? const Color(0xff100f17) : Colors.white,
        surfaceContainerLow: dark
            ? const Color(0xff201e2b)
            : const Color(0xfff8f7fc),
        onSurface: dark ? const Color(0xfff5f3ff) : const Color(0xff211d32),
        onSurfaceVariant: dark
            ? const Color(0xffbdb8ce)
            : const Color(0xff656078),
        outlineVariant: dark
            ? const Color(0xff393548)
            : const Color(0xffe5e2ee),
      );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: c,
    fontFamily: 'Inter',
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: c.outlineVariant),
  );
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineMedium: base.textTheme.headlineMedium!.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -1,
      ),
      titleLarge: base.textTheme.titleLarge!.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -.5,
      ),
      titleMedium: base.textTheme.titleMedium!.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -.3,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surfaceContainerLowest,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: c.primary, width: 2),
      ),
      errorMaxLines: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        side: BorderSide(color: c.outlineVariant),
      ),
    ),
  );
}
