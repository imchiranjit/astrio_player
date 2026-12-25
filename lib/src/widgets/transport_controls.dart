import 'package:material_ui/material_ui.dart';

import 'player_theme.dart';

class TransportControls extends StatelessWidget {
  const TransportControls({
    super.key,
    required this.isLive,
    required this.centered,
    required this.playing,
    required this.buffering,
    required this.onSeekBy,
    required this.onTogglePlayPause,
  });

  final bool isLive, centered, playing, buffering;
  final ValueChanged<Duration> onSeekBy;
  final VoidCallback onTogglePlayPause;

  @override
  Widget build(BuildContext context) {
    final scheme = playerAccentScheme(context);
    final skipStyle = IconButton.styleFrom(
      minimumSize: const Size.square(48),
      backgroundColor: centered ? const Color(0xe6192331) : null,
      foregroundColor: Colors.white,
    );
    final rewind = IconButton(
      style: skipStyle,
      tooltip: 'Rewind 10 seconds',
      icon: const Icon(Icons.replay_10_rounded),
      onPressed: () => onSeekBy(const Duration(seconds: -10)),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!isLive && centered) ...[rewind, const SizedBox(width: 16)],
        IconButton(
          style: IconButton.styleFrom(
            minimumSize: Size.square(centered ? 64 : 48),
            backgroundColor: centered ? scheme.primary : null,
            foregroundColor: centered ? scheme.onPrimary : scheme.onSurface,
            padding: EdgeInsets.zero,
          ),
          tooltip: playing ? 'Pause' : 'Play',
          icon: SizedBox.square(
            dimension: centered ? 50 : 38,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (buffering)
                  Positioned.fill(
                    child: CircularProgressIndicator(
                      color: centered ? scheme.onPrimary : scheme.primary,
                      strokeWidth: 2,
                      padding: EdgeInsets.zero,
                      semanticsLabel: 'Buffering stream',
                    ),
                  ),
                Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: centered ? 32 : 28,
                ),
              ],
            ),
          ),
          onPressed: onTogglePlayPause,
        ),
        if (!isLive && centered) const SizedBox(width: 16),
        if (!isLive && !centered) rewind,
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
