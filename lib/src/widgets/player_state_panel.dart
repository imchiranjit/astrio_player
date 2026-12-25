import 'package:material_ui/material_ui.dart';

import 'player_theme.dart';

class PlayerStatePanel extends StatelessWidget {
  const PlayerStatePanel({
    super.key,
    required this.icon,
    required this.title,
    required this.compact,
    this.message,
    this.action,
    this.onAction,
  });
  final IconData? icon;
  final String title;
  final bool compact;
  final String? message, action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final actionButton = onAction == null || action == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 12),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: playerAccent(context),
                foregroundColor: playerAccentScheme(context).onPrimary,
              ),
              onPressed: onAction,
              child: Text(action!),
            ),
          );
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: compact ? 8 : 12,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon == null)
                SizedBox.square(
                  dimension: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: playerAccent(context),
                  ),
                )
              else if (!compact)
                ExcludeSemantics(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: playerPanelColor,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x26ffffff)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Icon(icon, size: 26, color: playerAccent(context)),
                    ),
                  ),
                ),
              if (icon == null || !compact) const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style:
                      (compact
                              ? theme.textTheme.titleMedium
                              : theme.textTheme.titleLarge)
                          ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (compact) ?actionButton,
              if (message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    message!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (!compact) ?actionButton,
            ],
          ),
        ),
      ),
    );
  }
}
