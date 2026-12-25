import 'package:material_ui/material_ui.dart';

const playerPanelColor = Color(0xff192331);
const playerSecondaryText = Color(0xffc4cfdd);
const playerTextShadows = [Shadow(color: Color(0xff050910), blurRadius: 5)];

ThemeData playerTheme(BuildContext context, Color? accent) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFFA33D14),
    brightness: Brightness.dark,
  );
  final colors = scheme.copyWith(
    surface: playerPanelColor,
    onSurface: Colors.white,
    onSurfaceVariant: playerSecondaryText,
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
        ? colors
        : colors.copyWith(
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
