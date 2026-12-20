import 'package:material_ui/material_ui.dart';

class TransportControls extends StatelessWidget {
  const TransportControls({
    super.key,
    required this.isLive,
    required this.playing,
    required this.onSeekBy,
    required this.onTogglePlayPause,
  });
  final bool isLive, playing;
  final ValueChanged<Duration> onSeekBy;
  final VoidCallback onTogglePlayPause;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      if (!isLive) ...[
        _TransportCircle(
          tooltip: 'Rewind 10 seconds',
          icon: Icons.replay_10_rounded,
          size: 52,
          iconSize: 28,
          onPressed: () => onSeekBy(const Duration(seconds: -10)),
        ),
        const SizedBox(width: 28),
      ],
      _TransportCircle(
        tooltip: playing ? 'Pause' : 'Play',
        icon: playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
        size: 72,
        iconSize: 42,
        onPressed: onTogglePlayPause,
      ),
      if (!isLive) ...[
        const SizedBox(width: 28),
        _TransportCircle(
          tooltip: 'Forward 10 seconds',
          icon: Icons.forward_10_rounded,
          size: 52,
          iconSize: 28,
          onPressed: () => onSeekBy(const Duration(seconds: 10)),
        ),
      ],
    ],
  );
}

class _TransportCircle extends StatelessWidget {
  const _TransportCircle({
    required this.tooltip,
    required this.icon,
    required this.size,
    required this.iconSize,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final double size;
  final double iconSize;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0x88000000),
        shape: const CircleBorder(side: BorderSide(color: Colors.white24)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox.square(
            dimension: size,
            child: Icon(icon, size: iconSize, color: Colors.white),
          ),
        ),
      ),
    );
  }
}
