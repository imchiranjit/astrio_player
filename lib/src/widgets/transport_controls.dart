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
    this.completed = false,
    this.onReplay,
    this.iconSize = 28,
    this.centerSpacing = 16,
  });

  final bool isLive, centered, playing, buffering, completed;
  final double iconSize;
  final double centerSpacing;
  final ValueChanged<Duration> onSeekBy;
  final VoidCallback onTogglePlayPause;
  final VoidCallback? onReplay;

  @override
  Widget build(BuildContext context) {
    final scheme = playerAccentScheme(context);
    final showReplay = completed && !isLive && onReplay != null;
    final skipStyle = playerFocusRingStyle(
      foregroundColor: Colors.white,
      backgroundColor: centered ? const Color(0x99181818) : null,
      minimumSize: const Size.square(48),
      shape: const CircleBorder(),
    );
    final rewind = IconButton(
      style: skipStyle,
      tooltip: 'Rewind 10 seconds',
      icon: Icon(Icons.replay_10_rounded, size: centered ? 28 : iconSize),
      onPressed: () => onSeekBy(const Duration(seconds: -10)),
    );
    final forward = IconButton(
      style: skipStyle,
      tooltip: 'Forward 10 seconds',
      icon: Icon(Icons.forward_10_rounded, size: centered ? 28 : iconSize),
      onPressed: () => onSeekBy(const Duration(seconds: 10)),
    );

    final primaryButton = IconButton(
      style: playerFocusRingStyle(
        minimumSize: Size.square(centered ? 64 : 48),
        backgroundColor: centered ? const Color(0xb3181818) : null,
        foregroundColor: Colors.white,
        padding: EdgeInsets.zero,
        shape: const CircleBorder(),
      ),
      tooltip: showReplay
          ? 'Replay'
          : playing
          ? 'Pause'
          : 'Play',
      icon: SizedBox.square(
        dimension: centered ? 52 : iconSize + 10,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (buffering)
              Positioned.fill(
                child: CircularProgressIndicator(
                  color: scheme.primary,
                  strokeWidth: 2.5,
                  padding: EdgeInsets.zero,
                  semanticsLabel: 'Buffering stream',
                ),
              ),
            Icon(
              showReplay
                  ? Icons.replay_rounded
                  : playing
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              size: centered ? 36 : iconSize,
            ),
          ],
        ),
      ),
      onPressed: showReplay ? onReplay : onTogglePlayPause,
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!isLive && centered) ...[rewind, SizedBox(width: centerSpacing)],
        primaryButton,
        if (!isLive && centered) ...[SizedBox(width: centerSpacing), forward],
        if (!isLive && !centered) ...[rewind, forward],
      ],
    );
  }
}
