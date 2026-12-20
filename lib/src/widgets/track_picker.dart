import 'package:material_ui/material_ui.dart';

import 'player_theme.dart';

/// Generic picker; lifecycle and selection commands stay in TrackController.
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
      backgroundColor: const Color(0xff14181d),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => Theme(
        data: playerTheme(context, accentColor),
        child: Builder(
          builder: (context) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final option in options)
                          ListTile(
                            selected: isSelected(option),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            title: Text(
                              labelOf(option),
                              style: TextStyle(
                                color: isSelected(option)
                                    ? playerAccent(context)
                                    : Colors.white,
                                fontWeight: isSelected(option)
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                            trailing: isSelected(option)
                                ? Icon(
                                    Icons.check_rounded,
                                    color: playerAccent(context),
                                  )
                                : null,
                            onTap: () => Navigator.of(context).pop(option),
                          ),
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
}
