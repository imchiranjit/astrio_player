import 'package:material_ui/material_ui.dart';

/// Astrio Player visual tokens (`player_ui_ux_design.md`).
const playerBackgroundColor = Color(0xff000000);
const playerPanelColor = Color(0xf5181818); // #181818 at 96%
const playerSecondaryText = Color(0xffb3b3b3);
const playerDefaultAccent = Color(0xffe5484d);
const playerTrackBuffered = Color(0x73ffffff); // white 45%
const playerTrackEmpty = Color(0x40ffffff); // white 25%
const playerScrimTopColors = [Color(0xb3000000), Color(0x00000000)]; // 70% -> 0%
const playerScrimBottomColors = [
  Color(0xd9000000),
  Color(0x00000000),
]; // 85% -> 0%
const playerTextShadows = [Shadow(color: Color(0xcc000000), blurRadius: 6)];

const playerTitleStyle = TextStyle(
  color: Colors.white,
  fontSize: 18,
  fontWeight: FontWeight.w600,
  shadows: playerTextShadows,
);

const playerEpisodeStyle = TextStyle(
  color: playerSecondaryText,
  fontSize: 14,
  fontWeight: FontWeight.w400,
  shadows: playerTextShadows,
);

const playerMenuHeadingStyle = TextStyle(
  color: Colors.white,
  fontSize: 16,
  fontWeight: FontWeight.w700,
);

const playerMenuItemStyle = TextStyle(
  color: Colors.white,
  fontSize: 14,
  fontWeight: FontWeight.w400,
);

const playerTimeStyle = TextStyle(
  color: Colors.white,
  fontSize: 13,
  fontWeight: FontWeight.w500,
  fontFeatures: [FontFeature.tabularFigures()],
);

bool playerReducedMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

ButtonStyle playerFocusRingStyle({
  Color? foregroundColor,
  Color? backgroundColor,
  Size? minimumSize,
  EdgeInsetsGeometry? padding,
  OutlinedBorder? shape,
}) => ButtonStyle(
  foregroundColor: foregroundColor == null
      ? null
      : WidgetStatePropertyAll(foregroundColor),
  backgroundColor: backgroundColor == null
      ? null
      : WidgetStatePropertyAll(backgroundColor),
  minimumSize: minimumSize == null
      ? null
      : WidgetStatePropertyAll(minimumSize),
  padding: padding == null ? null : WidgetStatePropertyAll(padding),
  shape: shape == null ? null : WidgetStatePropertyAll(shape),
  side: WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.focused)
        ? const BorderSide(color: Colors.white, width: 2)
        : BorderSide.none,
  ),
);

ThemeData playerTheme(BuildContext context, Color? accent) {
  final effectiveAccent = accent ?? playerDefaultAccent;
  final scheme = ColorScheme.fromSeed(
    seedColor: effectiveAccent,
    brightness: Brightness.dark,
  );
  final onAccent = effectiveAccent.computeLuminance() < 0.179
      ? Colors.white
      : Colors.black;
  final colors = scheme.copyWith(
    primary: effectiveAccent,
    onPrimary: onAccent,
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
      style: playerFocusRingStyle(
        foregroundColor: Colors.white,
        minimumSize: const Size.square(48),
      ).copyWith(visualDensity: VisualDensity.standard),
    ),
    materialTapTargetSize: MaterialTapTargetSize.padded,
    colorScheme: colors,
    focusColor: const Color(0x33ffffff),
  );
}

Color playerAccent(BuildContext context) =>
    Theme.of(context).colorScheme.primary;
ColorScheme playerAccentScheme(BuildContext context) =>
    Theme.of(context).colorScheme;
