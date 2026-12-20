import 'package:material_ui/material_ui.dart';

import 'player_theme.dart';

class TransportControls extends StatelessWidget {
  const TransportControls({
    super.key,
    required this.isLive,
    required this.compact,
    required this.playing,
    required this.buffering,
    required this.onSeekBy,
    required this.onTogglePlayPause,
  });

  final bool isLive, compact, playing, buffering;
  final ValueChanged<Duration> onSeekBy;
  final VoidCallback onTogglePlayPause;

  @override
  Widget build(BuildContext context) {
    final scheme = playerAccentScheme(context);
    final skipStyle = IconButton.styleFrom(
      minimumSize: const Size.square(48),
      backgroundColor: compact ? null : const Color(0xc9000000),
      foregroundColor: Colors.white,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!isLive)
          IconButton(
            style: skipStyle,
            tooltip: 'Rewind 10 seconds',
            icon: const Icon(Icons.replay_10_rounded),
            onPressed: () => onSeekBy(const Duration(seconds: -10)),
          ),
        if (!isLive && !compact) const SizedBox(width: 12),
        IconButton(
          style: IconButton.styleFrom(
            minimumSize: Size.square(compact ? 48 : 64),
            backgroundColor: scheme.primary,
            foregroundColor: scheme.onPrimary,
            padding: EdgeInsets.zero,
          ),
          tooltip: playing ? 'Pause' : 'Play',
          icon: SizedBox.square(
            dimension: compact ? 38 : 50,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (buffering)
                  Positioned.fill(
                    child: CircularProgressIndicator(
                      color: scheme.onPrimary,
                      strokeWidth: 2,
                      padding: EdgeInsets.zero,
                      semanticsLabel: 'Buffering stream',
                    ),
                  ),
                Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: compact ? 24 : 28,
                ),
              ],
            ),
          ),
          onPressed: onTogglePlayPause,
        ),
        if (!isLive && !compact) const SizedBox(width: 12),
        if (!isLive)
          IconButton(
            style: skipStyle,
            tooltip: 'Forward 10 seconds',
            icon: const Icon(Icons.forward_10_rounded),
            onPressed: () => onSeekBy(const Duration(seconds: 10)),
          ),
      ],
    );
  }
}
