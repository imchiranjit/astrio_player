import 'package:material_ui/material_ui.dart';

import 'player_theme.dart';

/// Represents one option inside a column of the combined Audio & Subtitles panel.
class TrackMenuOption<T> {
  const TrackMenuOption({
    required this.value,
    required this.label,
    required this.selected,
  });

  final T value;
  final String label;
  final bool selected;
}

/// Picker overlays styled with Astrio's design tokens (`player_ui_ux_design.md`).
class TrackPicker {
  const TrackPicker._();

  static Future<T?> show<T>({
    required BuildContext context,
    required String title,
    required Color? accentColor,
    required List<T> options,
    required String Function(T) labelOf,
    required bool Function(T) isSelected,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      backgroundColor: playerPanelColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => Theme(
        data: playerTheme(context, accentColor),
        child: Builder(
          builder: (context) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: playerMenuHeadingStyle),
                  const SizedBox(height: 12),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: options.length,
                      itemBuilder: (context, index) {
                        final option = options[index];
                        final selected = isSelected(option);
                        return _PickerRow(
                          label: labelOf(option),
                          selected: selected,
                          onTap: () => Navigator.of(context).pop(option),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Horizontal row of speed stops (`0.5×`, `1×`, `1.25×`, `1.5×`, `2×`).
  static Future<double?> showSpeed({
    required BuildContext context,
    required Color? accentColor,
    required List<double> options,
    required double currentRate,
  }) {
    return showModalBottomSheet<double>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      backgroundColor: playerPanelColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => Theme(
        data: playerTheme(context, accentColor),
        child: Builder(
          builder: (context) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Playback speed', style: playerMenuHeadingStyle),
                  const SizedBox(height: 16),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < options.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          _SpeedStopButton(
                            rate: options[i],
                            selected: options[i] == currentRate,
                            onTap: () => Navigator.of(context).pop(options[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Combined two-column **Audio & subtitles** panel.
  ///
  /// On desktop (`!isMobile && width >= 600`), opens as a compact panel anchored
  /// near the bottom right (max 480 px wide). On mobile, opens as a full-screen
  /// dark sheet with a close button, side-by-side in landscape and stacked in
  /// portrait.
  static Future<void> showAudioSubtitles<A, S>({
    required BuildContext context,
    required Color? accentColor,
    required bool isMobile,
    required List<TrackMenuOption<A>> audioOptions,
    required String? audioUnavailableMessage,
    required Future<void> Function(A) onSelectAudio,
    required VoidCallback onAudioUnavailable,
    required List<TrackMenuOption<S>> subtitleOptions,
    required String? subtitleUnavailableMessage,
    required Future<void> Function(S) onSelectSubtitle,
    required VoidCallback onSubtitleUnavailable,
  }) {
    final size = MediaQuery.sizeOf(context);
    final useDesktopPanel = !isMobile && size.width >= 600;

    Widget buildContent(BuildContext sheetContext, {required bool stacked}) {
      final audioColumn = _TrackColumn<A>(
        heading: 'Audio',
        options: audioOptions,
        unavailableMessage: audioUnavailableMessage,
        onSelect: (value) async {
          Navigator.of(sheetContext).pop();
          await onSelectAudio(value);
        },
        onUnavailable: () {
          Navigator.of(sheetContext).pop();
          onAudioUnavailable();
        },
      );
      final subtitleColumn = _TrackColumn<S>(
        heading: 'Subtitles',
        options: subtitleOptions,
        unavailableMessage: subtitleUnavailableMessage,
        onSelect: (value) async {
          Navigator.of(sheetContext).pop();
          await onSelectSubtitle(value);
        },
        onUnavailable: () {
          Navigator.of(sheetContext).pop();
          onSubtitleUnavailable();
        },
      );

      if (stacked) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            audioColumn,
            const SizedBox(height: 24),
            subtitleColumn,
          ],
        );
      }

      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: SingleChildScrollView(child: audioColumn)),
          const SizedBox(width: 24),
          Expanded(child: SingleChildScrollView(child: subtitleColumn)),
        ],
      );
    }

    if (useDesktopPanel) {
      return showDialog<void>(
        context: context,
        barrierColor: const Color(0x55000000),
        builder: (dialogContext) => Theme(
          data: playerTheme(dialogContext, accentColor),
          child: Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 32, 88),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 480,
                  maxHeight: (size.height - 120).clamp(160.0, 440.0),
                ),
                child: Material(
                  color: playerPanelColor,
                  elevation: 16,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: Color(0x26ffffff)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: buildContent(dialogContext, stacked: false),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final stacked = size.height >= size.width;
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close audio and subtitles',
      barrierColor: const Color(0x99000000),
      transitionDuration: playerReducedMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      pageBuilder: (sheetContext, _, _) => Theme(
        data: playerTheme(sheetContext, accentColor),
        child: Material(
          color: playerPanelColor,
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Audio & subtitles',
                          style: playerMenuHeadingStyle,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0x26ffffff)),
                Expanded(
                  child: stacked
                      ? buildContent(sheetContext, stacked: true)
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                          child: buildContent(sheetContext, stacked: false),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TrackColumn<T> extends StatelessWidget {
  const _TrackColumn({
    required this.heading,
    required this.options,
    required this.unavailableMessage,
    required this.onSelect,
    required this.onUnavailable,
  });

  final String heading;
  final List<TrackMenuOption<T>> options;
  final String? unavailableMessage;
  final Future<void> Function(T) onSelect;
  final VoidCallback onUnavailable;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(heading, style: playerMenuHeadingStyle),
        ),
        if (unavailableMessage != null)
          _PickerRow(
            label: 'Unavailable',
            secondaryLabel: unavailableMessage,
            selected: false,
            onTap: onUnavailable,
          )
        else
          for (final option in options)
            _PickerRow(
              label: option.label,
              selected: option.selected,
              onTap: () => onSelect(option.value),
            ),
      ],
    );
  }
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.secondaryLabel,
  });

  final String label;
  final String? secondaryLabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0x24ffffff) : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        focusColor: const Color(0x33ffffff),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  child: selected
                      ? Icon(
                          Icons.check_rounded,
                          size: 20,
                          color: playerAccent(context),
                        )
                      : null,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: playerMenuItemStyle.copyWith(
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: secondaryLabel != null
                              ? playerSecondaryText
                              : Colors.white,
                        ),
                      ),
                      if (secondaryLabel != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            secondaryLabel!,
                            style: playerMenuItemStyle.copyWith(
                              fontSize: 12,
                              color: playerSecondaryText,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SpeedStopButton extends StatelessWidget {
  const _SpeedStopButton({
    required this.rate,
    required this.selected,
    required this.onTap,
  });

  final double rate;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = playerAccent(context);
    final label = rate == rate.roundToDouble() ? '${rate.round()}×' : '$rate×';
    return Semantics(
      selected: selected,
      button: true,
      label: 'Playback speed $label',
      child: OutlinedButton(
        onPressed: onTap,
        style:
            playerFocusRingStyle(
              foregroundColor: selected ? Colors.white : playerSecondaryText,
              backgroundColor: selected
                  ? accent.withValues(alpha: 0.22)
                  : const Color(0x14ffffff),
              minimumSize: const Size(64, 48),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ).copyWith(
              side: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused)) {
                  return const BorderSide(color: Colors.white, width: 2);
                }
                return BorderSide(
                  color: selected ? accent : const Color(0x33ffffff),
                );
              }),
            ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Icon(Icons.check_rounded, size: 16, color: accent),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: playerMenuItemStyle.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? Colors.white : playerSecondaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
