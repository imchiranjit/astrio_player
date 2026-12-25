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
    this.bufferedPosition = Duration.zero,
    this.isLiveStream = false,
    this.onToggleCaptions,
    this.captionsEnabled = false,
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
  final Duration position, bufferedPosition;
  final bool isLiveStream, captionsEnabled;
  final VoidCallback? onToggleCaptions;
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
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          final short = height < 220;
          final largeText = MediaQuery.textScalerOf(context).scale(12) > 17;
          final centeredTransport =
              width < 600 && height >= (largeText ? 258 : 220);
          final showSkip = width >= (centeredTransport ? 200 : 520);
          final transport = TransportControls(
            isLive: duration <= Duration.zero || !showSkip,
            centered: centeredTransport,
            playing: playing,
            buffering: buffering,
            onSeekBy: onSeekBy,
            onTogglePlayPause: onTogglePlayPause,
          );
          return Column(
            children: [
              if (!hasActiveVideo || locked || height >= 154)
                _header(context, short: short),
              if (!hasActiveVideo || locked)
                Expanded(child: inactiveContent ?? const SizedBox.shrink())
              else ...[
                Expanded(
                  child: centeredTransport
                      ? Center(child: transport)
                      : const SizedBox.shrink(),
                ),
                NotificationListener<SizeChangedLayoutNotification>(
                  onNotification: (_) {
                    onFooterSizeChanged?.call();
                    return false;
                  },
                  child: SizeChangedLayoutNotifier(
                    child: _footer(
                      context,
                      width: width,
                      height: height,
                      transport: centeredTransport ? null : transport,
                      skipInMenu: !showSkip && duration > Duration.zero,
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

  Widget _header(BuildContext context, {required bool short}) {
    if (title.isEmpty &&
        subtitle.isEmpty &&
        !showBackButton &&
        !locked &&
        (hasActiveVideo || !showUrlSettings)) {
      return const SizedBox.shrink();
    }
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xf0091019), Color(0xd8091019), Color(0x00091019)],
          stops: [0, 0.66, 1],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, short ? 0 : 8, 8, short ? 0 : 20),
        child: Row(
          children: [
            if (!locked && showBackButton)
              IconButton(
                tooltip: 'Back',
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back_rounded),
              )
            else
              const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (title.isNotEmpty)
                      Text(
                        title,
                        semanticsLabel: short && subtitle.isNotEmpty
                            ? '$title, $subtitle'
                            : null,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          shadows: playerTextShadows,
                        ),
                      ),
                    if (subtitle.isNotEmpty && (!short || title.isEmpty))
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: playerSecondaryText,
                          shadows: playerTextShadows,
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
            else if (!hasActiveVideo && showUrlSettings)
              IconButton(
                tooltip: 'Stream URL settings',
                onPressed: onOpenSettings,
                icon: const Icon(Icons.link_rounded),
              ),
          ],
        ),
      ),
    );
  }

  Widget _time(BuildContext context, {bool elapsedOnly = false}) {
    final time = formatPlaybackTime(position);
    final total = formatPlaybackTime(duration);
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(
      color: Colors.white,
      fontFeatures: const [FontFeature.tabularFigures()],
      fontWeight: FontWeight.w600,
    );
    return Semantics(
      label: isLiveStream || duration <= Duration.zero
          ? 'Live stream'
          : '$time elapsed of $total',
      excludeSemantics: true,
      child: Text.rich(
        isLiveStream || duration <= Duration.zero
            ? TextSpan(
                children: [
                  TextSpan(
                    text: '●  ',
                    style: TextStyle(color: playerAccent(context)),
                  ),
                  const TextSpan(text: 'Live'),
                ],
              )
            : TextSpan(
                children: [
                  TextSpan(text: time),
                  if (!elapsedOnly)
                    TextSpan(
                      text: '  /  $total',
                      style: const TextStyle(color: playerSecondaryText),
                    ),
                ],
              ),
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _footer(
    BuildContext context, {
    required double width,
    required double height,
    required Widget? transport,
    required bool skipInMenu,
  }) {
    final largeText = MediaQuery.textScalerOf(context).scale(12) > 17;
    final showCaptions = onToggleCaptions != null && width >= 360;
    final showQuality = width >= (largeText ? 860 : 720);
    final showTimeInRow = width >= (largeText ? 396 : 296);
    final showTimeAbove = !showTimeInRow && height >= (largeText ? 204 : 168);
    final showMute = width >= 152;
    final showFullscreen = showFullscreenToggle && width >= 210;

    return DecoratedBox(
      key: footerKey,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00091019), Color(0xe8091019), Color(0xff090d14)],
          stops: [0, 0.46, 1],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          width < 280 ? 0 : 8,
          0,
          width < 280 ? 0 : 8,
          2,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showTimeAbove)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 16, end: 12),
                  child: _time(context),
                ),
              ),
            if (duration > Duration.zero && height >= 112)
              SeekBar(
                position: position,
                duration: duration,
                bufferedPosition: bufferedPosition,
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
                ?transport,
                if (showMute)
                  IconButton(
                    tooltip: muted ? 'Unmute' : 'Mute',
                    onPressed: onToggleMute,
                    icon: Icon(
                      muted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                    ),
                  ),
                Expanded(
                  child: showTimeInRow
                      ? Padding(
                          padding: const EdgeInsetsDirectional.only(start: 6),
                          child: _time(
                            context,
                            elapsedOnly: largeText && width < 470,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                if (showQuality)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 4),
                    child: Tooltip(
                      message: 'Video quality',
                      child: TextButton(
                        onPressed: onOpenQuality,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: const Color(0xff203247),
                          minimumSize: const Size(80, 36),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: const BorderSide(color: Color(0x558a9ab2)),
                          ),
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 144),
                          child: Text(
                            selectedQuality,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (showCaptions)
                  IconButton(
                    tooltip: captionsEnabled
                        ? 'Turn captions off'
                        : 'Turn captions on',
                    isSelected: captionsEnabled,
                    onPressed: onToggleCaptions,
                    icon: const Icon(Icons.closed_caption_outlined),
                    selectedIcon: Icon(
                      Icons.closed_caption_rounded,
                      color: playerAccent(context),
                    ),
                  ),
                _settingsMenu(
                  context,
                  skipInMenu: skipInMenu,
                  muteInMenu: !showMute,
                  fullscreenInMenu: showFullscreenToggle && !showFullscreen,
                  backInMenu: showBackButton && height < 154,
                ),
                if (showFullscreen)
                  IconButton(
                    tooltip: isFullscreen ? 'Exit full screen' : 'Full screen',
                    onPressed: onToggleFullscreen,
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
    );
  }

  Widget _settingsMenu(
    BuildContext context, {
    required bool skipInMenu,
    required bool muteInMenu,
    required bool fullscreenInMenu,
    required bool backInMenu,
  }) {
    return PopupMenuButton<_PlaybackSetting>(
      tooltip: 'Playback settings',
      icon: const Icon(Icons.settings_rounded),
      color: playerPanelColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      constraints: const BoxConstraints(minWidth: 192, maxWidth: 300),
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
          case _PlaybackSetting.mute:
            onToggleMute();
          case _PlaybackSetting.fullscreen:
            onToggleFullscreen();
          case _PlaybackSetting.back:
            onBack();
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
        if (muteInMenu)
          _menuItem(
            _PlaybackSetting.mute,
            muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            muted ? 'Unmute' : 'Mute',
          ),
        if (fullscreenInMenu)
          _menuItem(
            _PlaybackSetting.fullscreen,
            isFullscreen
                ? Icons.fullscreen_exit_rounded
                : Icons.fullscreen_rounded,
            isFullscreen ? 'Exit full screen' : 'Full screen',
          ),
        if (backInMenu)
          _menuItem(_PlaybackSetting.back, Icons.arrow_back_rounded, 'Back'),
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
                    style: const TextStyle(
                      color: playerSecondaryText,
                      fontSize: 12,
                    ),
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
  mute,
  fullscreen,
  back,
}
