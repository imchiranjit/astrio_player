import 'package:material_ui/material_ui.dart';

ThemeData playerTheme(BuildContext context, Color? accent) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFFA33D14),
    brightness: Brightness.dark,
  );
  final inherited = Theme.of(context);
  return inherited.copyWith(
    textTheme: inherited.textTheme.apply(
      bodyColor: Colors.white,
      displayColor: Colors.white,
    ),
    iconTheme: const IconThemeData(color: Colors.white),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: Colors.white,
        minimumSize: const Size.square(48),
        visualDensity: VisualDensity.standard,
      ),
    ),
    materialTapTargetSize: MaterialTapTargetSize.padded,
    colorScheme: accent == null
        ? scheme
        : scheme.copyWith(
            primary: accent,
            onPrimary: accent.computeLuminance() < 0.179
                ? Colors.white
                : Colors.black,
          ),
  );
}

Color playerAccent(BuildContext context) =>
    Theme.of(context).colorScheme.primary;
ColorScheme playerAccentScheme(BuildContext context) =>
    Theme.of(context).colorScheme;
