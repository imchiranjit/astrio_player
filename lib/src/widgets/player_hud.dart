import 'package:material_ui/material_ui.dart';

import '../models/vtt_thumbnail_cue.dart';
import 'player_theme.dart';
import 'seek_bar.dart';
import 'transport_controls.dart';

class PlayerHud extends StatelessWidget {
  const PlayerHud({
    super.key,
    required this.title,
    required this.subtitle,
    required this.activeUri,
    required this.hasActiveVideo,
    required this.playing,
    required this.muted,
    required this.locked,
    required this.isFullscreen,
    required this.showFullscreenToggle,
    required this.showBackButton,
    required this.showUrlSettings,
    required this.enableHoverPreview,
    required this.videoFit,
    required this.position,
    required this.duration,
    required this.previewPosition,
    required this.seekPreviewCue,
    required this.thumbnailError,
    required this.thumbnailHeaders,
    required this.rate,
    required this.selectedQuality,
    required this.selectedAudio,
    required this.selectedSubtitle,
    required this.onBack,
    required this.onOpenSettings,
    required this.onOpenQuality,
    required this.onOpenAudio,
    required this.onOpenSubtitles,
    required this.onToggleLock,
    required this.onToggleFullscreen,
    required this.onToggleVideoFit,
    required this.onTogglePlayPause,
    required this.onToggleMute,
    required this.onSeekBy,
    required this.onSeekPointerDown,
    required this.onSeekPointerMove,
    required this.onSeekPointerEnd,
    required this.onSeekPreview,
    required this.onHoverPreview,
    required this.onHoverExit,
    required this.onSeekTo,
    required this.onSelectRate,
  });

  final String title, subtitle;
  final Uri? activeUri;
  final bool hasActiveVideo;
  final bool playing;
  final bool muted;
  final bool locked;
  final bool isFullscreen;
  final bool showFullscreenToggle;
  final bool showBackButton, showUrlSettings;
  final bool enableHoverPreview;
  final BoxFit videoFit;
  final Duration position;
  final Duration duration;
  final Duration? previewPosition;
  final VttThumbnailCue? seekPreviewCue;
  final String? thumbnailError;
  final Map<String, String> thumbnailHeaders;
  final double rate;
  final String selectedQuality;
  final String selectedAudio;
  final String selectedSubtitle;
  final VoidCallback onBack;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenQuality;
  final VoidCallback onOpenAudio;
  final VoidCallback onOpenSubtitles;
  final VoidCallback onToggleLock;
  final VoidCallback onToggleFullscreen;
  final VoidCallback onToggleVideoFit;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onToggleMute;
  final ValueChanged<Duration> onSeekBy;
  final ValueChanged<PointerDownEvent> onSeekPointerDown;
  final ValueChanged<PointerMoveEvent> onSeekPointerMove;
  final ValueChanged<PointerEvent> onSeekPointerEnd;
  final ValueChanged<Duration> onSeekPreview;
  final ValueChanged<Duration> onHoverPreview;
  final VoidCallback onHoverExit;
  final ValueChanged<Duration> onSeekTo;
  final ValueChanged<double> onSelectRate;

  @override
  Widget build(BuildContext context) {
    final subtitleIsActive = selectedSubtitle != 'Off';
    final topBar = Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xd9000000), Color(0x00000000)],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      child: Row(
        children: [
          if (!locked && showBackButton)
            IconButton(
              tooltip: 'Back',
              onPressed: onBack,
              color: Colors.white,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                // if (activeUri != null)
                //   Text(
                //     activeUri!.host,
                //     maxLines: 1,
                //     overflow: TextOverflow.ellipsis,
                //     style: const TextStyle(color: Colors.white70, fontSize: 12),
                //   ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
              ],
            ),
          ),
          if (hasActiveVideo && !locked) ...[
            IconButton(
              tooltip: 'Subtitles ($selectedSubtitle)',
              onPressed: onOpenSubtitles,
              color: subtitleIsActive ? playerAccent(context) : Colors.white,
              icon: Icon(
                subtitleIsActive
                    ? Icons.subtitles_rounded
                    : Icons.subtitles_outlined,
              ),
            ),
            IconButton(
              tooltip: 'Audio ($selectedAudio)',
              onPressed: onOpenAudio,
              color: Colors.white,
              icon: const Icon(Icons.audiotrack_rounded),
            ),
            IconButton(
              tooltip: 'Quality ($selectedQuality)',
              onPressed: onOpenQuality,
              color: Colors.white,
              icon: const Icon(Icons.hd_outlined),
            ),
          ],
          if (hasActiveVideo)
            IconButton(
              tooltip: locked ? 'Unlock controls' : 'Lock controls',
              onPressed: onToggleLock,
              color: locked ? playerAccent(context) : Colors.white,
              icon: Icon(locked ? Icons.lock_rounded : Icons.lock_open_rounded),
            ),
          if (!locked && showUrlSettings)
            IconButton(
              tooltip: 'Stream URL settings',
              onPressed: onOpenSettings,
              color: Colors.white,
              icon: const Icon(Icons.settings_rounded),
            ),
        ],
      ),
    );

    if (!hasActiveVideo || locked) {
      return Column(children: [topBar, const Spacer()]);
    }

    final isLive = duration <= Duration.zero;
    return Column(
      children: [
        topBar,
        const Spacer(),
        TransportControls(
          isLive: isLive,
          playing: playing,
          onSeekBy: onSeekBy,
          onTogglePlayPause: onTogglePlayPause,
        ),
        const Spacer(),
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Color(0xe6000000), Color(0x00000000)],
            ),
          ),
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isLive)
                SeekBar(
                  position: position,
                  duration: duration,
                  previewPosition: previewPosition,
                  seekPreviewCue: seekPreviewCue,
                  thumbnailError: thumbnailError,
                  thumbnailHeaders: thumbnailHeaders,
                  enableHoverPreview: enableHoverPreview,
                  onSeekPointerDown: onSeekPointerDown,
                  onSeekPointerMove: onSeekPointerMove,
                  onSeekPointerEnd: onSeekPointerEnd,
                  onSeekPreview: onSeekPreview,
                  onHoverPreview: onHoverPreview,
                  onHoverExit: onHoverExit,
                  onSeekTo: onSeekTo,
                ),
              Row(
                children: [
                  if (isLive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.circle,
                            size: 8,
                            color: playerAccent(context),
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'LIVE',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  IconButton(
                    tooltip: muted ? 'Unmute' : 'Mute',
                    onPressed: onToggleMute,
                    color: Colors.white,
                    icon: Icon(
                      muted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                    ),
                  ),
                  PopupMenuButton<double>(
                    tooltip: 'Playback speed',
                    initialValue: rate,
                    onSelected: onSelectRate,
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 0.5, child: Text('0.5x')),
                      PopupMenuItem(value: 1.0, child: Text('1.0x')),
                      PopupMenuItem(value: 1.25, child: Text('1.25x')),
                      PopupMenuItem(value: 1.5, child: Text('1.5x')),
                      PopupMenuItem(value: 2.0, child: Text('2.0x')),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Text(
                        '${rate}x',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: videoFit == BoxFit.contain
                        ? 'Fit video: Contain'
                        : 'Fit video: Cover',
                    onPressed: onToggleVideoFit,
                    color: Colors.white,
                    icon: Icon(
                      videoFit == BoxFit.contain
                          ? Icons.fit_screen_rounded
                          : Icons.crop_free_rounded,
                    ),
                  ),
                  if (showFullscreenToggle)
                    IconButton(
                      tooltip: isFullscreen
                          ? 'Exit full screen'
                          : 'Full screen',
                      onPressed: onToggleFullscreen,
                      color: Colors.white,
                      icon: Icon(
                        isFullscreen
                            ? Icons.fullscreen_exit_rounded
                            : Icons.fullscreen_rounded,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
