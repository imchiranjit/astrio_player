import 'package:material_ui/material_ui.dart';

ThemeData playerTheme(BuildContext context, Color? accent) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFFA33D14),
    brightness: Brightness.dark,
  );
  return Theme.of(context).copyWith(
    colorScheme: accent == null
        ? scheme
        : scheme.copyWith(
            primary: accent,
            onPrimary:
                ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
                ? Colors.white
                : Colors.black,
          ),
  );
}

Color playerAccent(BuildContext context) =>
    Theme.of(context).colorScheme.primary;
ColorScheme playerAccentScheme(BuildContext context) =>
    Theme.of(context).colorScheme;
