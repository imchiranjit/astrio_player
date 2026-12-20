import 'package:material_ui/material_ui.dart';

import '../models/vtt_thumbnail_cue.dart';
import 'seek_bar.dart';
import 'transport_controls.dart';

class PlayerHud extends StatelessWidget {
  const PlayerHud({
    super.key,
    required this.title,
    required this.subtitle,
    this.inactiveContent,
    this.footerKey,
    this.onFooterSizeChanged,
    required this.hasActiveVideo,
    required this.playing,
    required this.buffering,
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
    required this.onOpenSpeed,
  });

  final String title, subtitle;
  final Widget? inactiveContent;
  final Key? footerKey;
  final VoidCallback? onFooterSizeChanged;
  final bool hasActiveVideo;
  final bool playing, buffering;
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
  final VoidCallback onOpenSpeed;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.symmetric(horizontal: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final short = constraints.maxHeight < 232;
          final showSkip = constraints.maxWidth >= (short ? 240 : 184);
          final isLive = duration <= Duration.zero;
          final transport = TransportControls(
            isLive: isLive || !showSkip,
            compact: short,
            playing: playing,
            buffering: buffering,
            onSeekBy: onSeekBy,
            onTogglePlayPause: onTogglePlayPause,
          );
          return Column(
            children: [
              _header(context, short: short, skipInMenu: !showSkip),
              if (!hasActiveVideo || locked)
                Expanded(child: inactiveContent ?? const SizedBox.shrink())
              else ...[
                Expanded(
                  child: short
                      ? const SizedBox.shrink()
                      : Center(child: transport),
                ),
                NotificationListener<SizeChangedLayoutNotification>(
                  onNotification: (_) {
                    onFooterSizeChanged?.call();
                    return false;
                  },
                  child: SizeChangedLayoutNotifier(
                    child: _footer(
                      context,
                      isLive: isLive,
                      inlineTransport: short ? transport : null,
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _header(
    BuildContext context, {
    required bool short,
    required bool skipInMenu,
  }) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xef000000), Color(0xbe000000)],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
      ),
      child: Row(
        children: [
          if (!locked && showBackButton)
            IconButton(
              tooltip: 'Back',
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back_rounded),
            )
          else
            const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    semanticsLabel: short && subtitle.isNotEmpty
                        ? '$title, $subtitle'
                        : null,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (!short && subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (locked)
            IconButton(
              tooltip: 'Unlock controls',
              onPressed: onToggleLock,
              icon: const Icon(Icons.lock_rounded),
            )
          else if (hasActiveVideo)
            _settingsMenu(
              context,
              skipInMenu: skipInMenu && duration > Duration.zero,
            )
          else if (showUrlSettings)
            IconButton(
              tooltip: 'Stream URL settings',
              onPressed: onOpenSettings,
              icon: const Icon(Icons.link_rounded),
            )
          else
            const SizedBox(width: 12, height: 48),
        ],
      ),
    );
  }

  Widget _footer(
    BuildContext context, {
    required bool isLive,
    Widget? inlineTransport,
  }) {
    final short = inlineTransport != null;
    final time = Semantics(
      label: isLive
          ? 'Live stream'
          : '${formatPlaybackTime(position)} elapsed of ${formatPlaybackTime(duration)}',
      excludeSemantics: true,
      child: Text(
        isLive
            ? '●  LIVE'
            : short
            ? '${formatPlaybackTime(position)}\n${formatPlaybackTime(duration)}'
            : '${formatPlaybackTime(position)} / ${formatPlaybackTime(duration)}',
        textAlign: short ? TextAlign.end : TextAlign.start,
        maxLines: short ? 2 : 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
      ),
    );
    final seekBar = isLive
        ? null
        : SeekBar(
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
          );
    return DecoratedBox(
      key: footerKey,
      decoration: const BoxDecoration(
        color: Color(0xe6000000),
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (seekBar != null)
            if (short)
              Row(
                children: [
                  Expanded(flex: 3, child: seekBar),
                  Expanded(
                    flex: 2,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 12),
                      child: time,
                    ),
                  ),
                ],
              )
            else
              seekBar,
          Row(
            children: [
              ?inlineTransport,
              IconButton(
                tooltip: muted ? 'Unmute' : 'Mute',
                onPressed: onToggleMute,
                icon: Icon(
                  muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                ),
              ),
              Expanded(
                child: short && !isLive ? const SizedBox.shrink() : time,
              ),
              if (showFullscreenToggle)
                IconButton(
                  tooltip: isFullscreen ? 'Exit full screen' : 'Full screen',
                  onPressed: onToggleFullscreen,
                  icon: Icon(
                    isFullscreen
                        ? Icons.fullscreen_exit_rounded
                        : Icons.fullscreen_rounded,
                  ),
                )
              else
                const SizedBox(width: 12),
            ],
          ),
        ],
      ),
    );
  }

  Widget _settingsMenu(BuildContext context, {required bool skipInMenu}) {
    return PopupMenuButton<_PlaybackSetting>(
      tooltip: 'Playback settings',
      icon: const Icon(Icons.settings_rounded),
      position: PopupMenuPosition.under,
      onSelected: (setting) async {
        switch (setting) {
          case _PlaybackSetting.quality:
            onOpenQuality();
          case _PlaybackSetting.audio:
            onOpenAudio();
          case _PlaybackSetting.subtitles:
            onOpenSubtitles();
          case _PlaybackSetting.speed:
            onOpenSpeed();
          case _PlaybackSetting.fit:
            onToggleVideoFit();
          case _PlaybackSetting.lock:
            onToggleLock();
          case _PlaybackSetting.url:
            onOpenSettings();
          case _PlaybackSetting.rewind:
            onSeekBy(const Duration(seconds: -10));
          case _PlaybackSetting.forward:
            onSeekBy(const Duration(seconds: 10));
        }
      },
      itemBuilder: (context) => [
        _menuItem(
          _PlaybackSetting.quality,
          Icons.high_quality_outlined,
          'Quality',
          selectedQuality,
        ),
        _menuItem(
          _PlaybackSetting.audio,
          Icons.audiotrack_rounded,
          'Audio',
          selectedAudio,
        ),
        _menuItem(
          _PlaybackSetting.subtitles,
          Icons.subtitles_outlined,
          'Subtitles',
          selectedSubtitle,
        ),
        _menuItem(
          _PlaybackSetting.speed,
          Icons.speed_rounded,
          'Playback speed',
          '$rate×',
        ),
        _menuItem(
          _PlaybackSetting.fit,
          Icons.fit_screen_rounded,
          videoFit == BoxFit.contain ? 'Fill screen' : 'Fit to screen',
        ),
        if (skipInMenu) ...[
          _menuItem(
            _PlaybackSetting.rewind,
            Icons.replay_10_rounded,
            'Rewind 10 seconds',
          ),
          _menuItem(
            _PlaybackSetting.forward,
            Icons.forward_10_rounded,
            'Forward 10 seconds',
          ),
        ],
        _menuItem(
          _PlaybackSetting.lock,
          Icons.lock_outline_rounded,
          'Lock controls',
        ),
        if (showUrlSettings)
          _menuItem(
            _PlaybackSetting.url,
            Icons.link_rounded,
            'Stream URL settings',
          ),
      ],
    );
  }

  PopupMenuItem<_PlaybackSetting> _menuItem(
    _PlaybackSetting setting,
    IconData icon,
    String label, [
    String? value,
  ]) => PopupMenuItem(
    value: setting,
    child: Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label),
                if (value != null)
                  Text(
                    value,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

enum _PlaybackSetting {
  quality,
  audio,
  subtitles,
  speed,
  fit,
  lock,
  url,
  rewind,
  forward,
}
