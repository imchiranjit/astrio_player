import 'package:material_ui/material_ui.dart';

import '../models/vtt_thumbnail_cue.dart';
import 'player_theme.dart';
import 'seek_bar.dart';
import 'transport_controls.dart';

class PlayerHud extends StatefulWidget {
  const PlayerHud({
    super.key,
    required this.title,
    required this.subtitle,
    this.inactiveContent,
    this.footerKey,
    this.onFooterSizeChanged,
    required this.hasActiveVideo,
    this.hideHeader = false,
    required this.playing,
    required this.buffering,
    this.completed = false,
    required this.muted,
    this.volume = 100,
    required this.locked,
    required this.isFullscreen,
    required this.showFullscreenToggle,
    required this.showBackButton,
    required this.showUrlSettings,
    required this.enableHoverPreview,
    this.isMobile = false,
    required this.videoFit,
    required this.position,
    this.bufferedPosition = Duration.zero,
    this.isLiveStream = false,
    this.isBehindLiveEdge = false,
    this.onJumpToLive,
    this.subtitleLoading = false,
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
    this.onOpenAudioSubtitles,
    required this.onToggleLock,
    required this.onToggleFullscreen,
    required this.onToggleVideoFit,
    required this.onTogglePlayPause,
    this.onReplay,
    required this.onToggleMute,
    this.onSetVolume,
    required this.onSeekBy,
    required this.onSeekPointerDown,
    required this.onSeekPointerMove,
    required this.onSeekPointerEnd,
    required this.onSeekPreview,
    required this.onHoverPreview,
    required this.onHoverExit,
    required this.onSeekTo,
    required this.onOpenSpeed,
    this.qualityButtonKey,
    this.audioSubtitlesButtonKey,
    this.speedButtonKey,
    this.qualityFocusNode,
    this.audioSubtitlesFocusNode,
    this.speedFocusNode,
  });

  final String title, subtitle;
  final Widget? inactiveContent;
  final Key? footerKey;
  final VoidCallback? onFooterSizeChanged;
  final bool hasActiveVideo;
  final bool hideHeader;
  final bool playing, buffering, completed;
  final bool muted;
  final double volume;
  final bool locked;
  final bool isFullscreen;
  final bool showFullscreenToggle;
  final bool showBackButton, showUrlSettings;
  final bool enableHoverPreview;
  final bool isMobile;
  final BoxFit videoFit;
  final Duration position, bufferedPosition;
  final bool isLiveStream, isBehindLiveEdge, subtitleLoading, captionsEnabled;
  final VoidCallback? onJumpToLive;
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
  final VoidCallback? onOpenAudioSubtitles;
  final VoidCallback onToggleLock;
  final VoidCallback onToggleFullscreen;
  final VoidCallback onToggleVideoFit;
  final VoidCallback onTogglePlayPause;
  final VoidCallback? onReplay;
  final VoidCallback onToggleMute;
  final ValueChanged<double>? onSetVolume;
  final ValueChanged<Duration> onSeekBy;
  final ValueChanged<PointerDownEvent> onSeekPointerDown;
  final ValueChanged<PointerMoveEvent> onSeekPointerMove;
  final ValueChanged<PointerEvent> onSeekPointerEnd;
  final ValueChanged<Duration> onSeekPreview;
  final ValueChanged<Duration> onHoverPreview;
  final VoidCallback onHoverExit;
  final ValueChanged<Duration> onSeekTo;
  final VoidCallback onOpenSpeed;
  final Key? qualityButtonKey;
  final Key? audioSubtitlesButtonKey;
  final Key? speedButtonKey;
  final FocusNode? qualityFocusNode;
  final FocusNode? audioSubtitlesFocusNode;
  final FocusNode? speedFocusNode;

  @override
  State<PlayerHud> createState() => _PlayerHudState();
}

class _PlayerHudState extends State<PlayerHud> {
  bool _showElapsedTotal = false;
  bool _volumeHovered = false;

  String get _speedLabel => widget.rate == widget.rate.roundToDouble()
      ? '${widget.rate.round()}×'
      : '${widget.rate}×';

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final fullWidth = constraints.maxWidth;
        final fullHeight = constraints.maxHeight;
        final width = (fullWidth - insets.horizontal).clamp(0.0, fullWidth);
        final height = (fullHeight - insets.vertical).clamp(0.0, fullHeight);
        final short = height < 220;
        final largeText = MediaQuery.textScalerOf(context).scale(12) > 17;
        final isDesktop = !widget.isMobile;
        final isMobileLandscape =
            widget.isMobile &&
            width > height &&
            width >= 600 &&
            height >= (largeText ? 258 : 220);
        final edgePadding = width < 280
            ? 4.0
            : (isDesktop && width >= 600 ? 32.0 : 16.0);
        final iconSize = isDesktop ? 32.0 : 28.0;

        if (widget.hasActiveVideo && widget.locked) {
          return _lockedOverlay(
            context,
            edgePadding: edgePadding,
            insets: insets,
          );
        }

        final centeredTransport =
            isMobileLandscape ||
            (width < 600 && height >= (largeText ? 258 : 220));
        final showSkip = width >= (centeredTransport ? 200 : 520);
        final centerSpacing = isMobileLandscape
            ? ((width - 200) / 2).clamp(16.0, 72.0)
            : 16.0;
        final transport = TransportControls(
          isLive: widget.duration <= Duration.zero || !showSkip,
          centered: centeredTransport,
          playing: widget.playing,
          buffering: widget.buffering,
          completed: centeredTransport && widget.completed,
          iconSize: iconSize,
          centerSpacing: centerSpacing,
          onSeekBy: widget.onSeekBy,
          onTogglePlayPause: widget.onTogglePlayPause,
          onReplay: widget.onReplay,
        );

        final showHeader =
            !widget.hideHeader && (!widget.hasActiveVideo || height >= 154);
        final showTitleInHeader = widget.isMobile || !widget.hasActiveVideo;
        final skipInMenu = !showSkip && widget.duration > Duration.zero;
        final showMute = width >= 152 && !isMobileLandscape;
        final showFullscreen = widget.showFullscreenToggle && width >= 210;
        final showQuality = width >= (largeText ? 860 : 720);
        final showAudioSubtitles = width >= 360;
        final showSpeed = isDesktop && width >= (largeText ? 480 : 360);

        return Column(
          children: [
            if (showHeader)
              _header(
                context,
                short: short,
                edgePadding: edgePadding,
                insets: insets,
                iconSize: iconSize,
                showTitle: showTitleInHeader,
                skipInMenu: skipInMenu,
                muteInMenu: !showMute,
                qualityInMenu: !showQuality,
                fullscreenInMenu:
                    widget.showFullscreenToggle && !showFullscreen,
                backInMenu: widget.showBackButton && !showHeader,
              ),
            if (!widget.hasActiveVideo)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    left: insets.left,
                    right: insets.right,
                    top: showHeader ? 0 : insets.top,
                    bottom: insets.bottom,
                  ),
                  child: widget.inactiveContent ?? const SizedBox.shrink(),
                ),
              )
            else ...[
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    left: insets.left,
                    right: insets.right,
                    top: showHeader ? 0 : insets.top,
                  ),
                  child: centeredTransport
                      ? Center(child: transport)
                      : widget.completed &&
                            !widget.isLiveStream &&
                            widget.duration > Duration.zero &&
                            widget.onReplay != null
                      ? Center(child: _replayButton(context))
                      : const SizedBox.shrink(),
                ),
              ),
              NotificationListener<SizeChangedLayoutNotification>(
                onNotification: (_) {
                  widget.onFooterSizeChanged?.call();
                  return false;
                },
                child: SizeChangedLayoutNotifier(
                  child: _footer(
                    context,
                    width: width,
                    height: height,
                    edgePadding: edgePadding,
                    insets: insets,
                    iconSize: iconSize,
                    isDesktop: isDesktop,
                    isMobileLandscape: isMobileLandscape,
                    largeText: largeText,
                    transport: centeredTransport ? null : transport,
                    showSkipInMenu: skipInMenu,
                    showMute: showMute,
                    showQuality: showQuality,
                    showSpeed: showSpeed,
                    showAudioSubtitles: showAudioSubtitles,
                    showFullscreen: showFullscreen,
                    backInMenu: widget.showBackButton && !showHeader,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _lockedOverlay(
    BuildContext context, {
    required double edgePadding,
    required EdgeInsets insets,
  }) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          insets.left + edgePadding,
          0,
          insets.right + edgePadding,
          insets.bottom + 20,
        ),
        child: FilledButton.icon(
          onPressed: widget.onToggleLock,
          style: playerFocusRingStyle(
            backgroundColor: playerPanelColor,
            foregroundColor: Colors.white,
            minimumSize: const Size(128, 48),
            shape: const StadiumBorder(),
          ),
          icon: const Icon(Icons.lock_rounded),
          label: const Text('Unlock'),
        ),
      ),
    );
  }

  Widget _replayButton(BuildContext context) {
    return IconButton(
      tooltip: 'Replay',
      onPressed: widget.onReplay,
      style: playerFocusRingStyle(
        minimumSize: const Size.square(72),
        backgroundColor: const Color(0xb3181818),
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
      ),
      icon: const Icon(Icons.replay_rounded, size: 42),
    );
  }

  Widget _header(
    BuildContext context, {
    required bool short,
    required double edgePadding,
    required EdgeInsets insets,
    required double iconSize,
    required bool showTitle,
    required bool skipInMenu,
    required bool muteInMenu,
    required bool qualityInMenu,
    required bool fullscreenInMenu,
    required bool backInMenu,
  }) {
    final hasAnyContent =
        (showTitle && (widget.title.isNotEmpty || widget.subtitle.isNotEmpty)) ||
        widget.showBackButton ||
        widget.hasActiveVideo ||
        widget.showUrlSettings;
    if (!hasAnyContent) return const SizedBox.shrink();

    final titleBlock = !showTitle
        ? const SizedBox.shrink()
        : widget.isMobile && widget.title.isNotEmpty && widget.subtitle.isNotEmpty
        ? Text(
            '${widget.title} · ${widget.subtitle}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: playerTitleStyle.copyWith(fontSize: short ? 15 : 18),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.title.isNotEmpty)
                Text(
                  widget.title,
                  semanticsLabel: short && widget.subtitle.isNotEmpty
                      ? '${widget.title}, ${widget.subtitle}'
                      : null,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: playerTitleStyle.copyWith(fontSize: short ? 15 : 18),
                ),
              if (widget.subtitle.isNotEmpty &&
                  (!short || widget.title.isEmpty))
                Text(
                  widget.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: playerEpisodeStyle,
                ),
            ],
          );

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: 120 + insets.top),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: playerScrimTopColors,
          ),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            insets.left + edgePadding,
            insets.top + (short ? 0 : 8),
            insets.right + edgePadding,
            short ? 0 : 20,
          ),
          child: Row(
            children: [
              if (widget.showBackButton)
                IconButton(
                  tooltip: 'Back',
                  onPressed: widget.onBack,
                  icon: Icon(Icons.arrow_back_rounded, size: iconSize),
                )
              else
                const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: titleBlock,
                ),
              ),
              if (!widget.hasActiveVideo && widget.showUrlSettings)
                IconButton(
                  tooltip: 'Stream URL settings',
                  onPressed: widget.onOpenSettings,
                  icon: Icon(Icons.link_rounded, size: iconSize),
                )
              else if (widget.hasActiveVideo)
                _settingsMenu(
                  context,
                  iconSize: iconSize,
                  skipInMenu: skipInMenu,
                  muteInMenu: muteInMenu,
                  qualityInMenu: qualityInMenu,
                  fullscreenInMenu: fullscreenInMenu,
                  backInMenu: backInMenu,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _timeWidget(BuildContext context, {bool elapsedOnly = false}) {
    final live = widget.isLiveStream || widget.duration <= Duration.zero;
    final elapsed = formatPlaybackTime(widget.position);
    final total = formatPlaybackTime(widget.duration);
    final remaining = formatPlaybackTime(
      widget.duration > widget.position
          ? widget.duration - widget.position
          : Duration.zero,
    );

    if (live) {
      final canJump = widget.isBehindLiveEdge && widget.onJumpToLive != null;
      final dotColor = canJump ? playerSecondaryText : playerAccent(context);
      final badge = Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '●  ',
              style: TextStyle(color: dotColor),
            ),
            TextSpan(text: 'Live', style: TextStyle(color: canJump ? playerSecondaryText : Colors.white)),
          ],
        ),
        style: playerTimeStyle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
      if (!canJump) {
        return Semantics(
          label: 'Live stream',
          excludeSemantics: true,
          child: badge,
        );
      }
      return Semantics(
        button: true,
        label: 'Behind live edge. Tap to jump to live',
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: widget.onJumpToLive,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: badge,
          ),
        ),
      );
    }

    final display = elapsedOnly
        ? elapsed
        : _showElapsedTotal
        ? '$elapsed / $total'
        : remaining;
    final semantics = _showElapsedTotal
        ? '$elapsed elapsed of $total. Tap to show remaining time'
        : '$remaining remaining. Tap to show elapsed and total time';

    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => setState(() => _showElapsedTotal = !_showElapsedTotal),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Text(
            display,
            style: playerTimeStyle.copyWith(
              color: _showElapsedTotal ? playerSecondaryText : Colors.white,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }

  Widget _volumeControl(BuildContext context, {required double iconSize}) {
    final icon = IconButton(
      tooltip: widget.muted ? 'Unmute' : 'Mute',
      onPressed: widget.onToggleMute,
      icon: Icon(
        widget.muted || widget.volume <= 0
            ? Icons.volume_off_rounded
            : widget.volume < 50
            ? Icons.volume_down_rounded
            : Icons.volume_up_rounded,
        size: iconSize,
      ),
    );

    if (widget.isMobile || widget.onSetVolume == null) return icon;

    return MouseRegion(
      onEnter: (_) => setState(() => _volumeHovered = true),
      onExit: (_) => setState(() => _volumeHovered = false),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          AnimatedSize(
            duration: playerReducedMotion(context)
                ? Duration.zero
                : const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            child: _volumeHovered
                ? SizedBox(
                    width: 88,
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        activeTrackColor: Colors.white,
                        inactiveTrackColor: playerTrackEmpty,
                        thumbColor: Colors.white,
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 12,
                        ),
                      ),
                      child: Semantics(
                        label: 'Volume',
                        child: Slider(
                          value: (widget.muted ? 0.0 : widget.volume).clamp(
                            0.0,
                            100.0,
                          ),
                          max: 100,
                          onChanged: widget.onSetVolume,
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _audioSubtitlesButton(BuildContext context, {double? iconSize}) {
    final handler = widget.onOpenAudioSubtitles ?? widget.onOpenSubtitles;
    final tooltip = widget.subtitleLoading
        ? 'Loading subtitles…'
        : widget.captionsEnabled
        ? 'Audio & subtitles (captions on)'
        : 'Audio & subtitles';
    return IconButton(
      key: widget.audioSubtitlesButtonKey,
      focusNode: widget.audioSubtitlesFocusNode,
      tooltip: tooltip,
      isSelected: widget.captionsEnabled,
      onPressed: handler,
      icon: widget.subtitleLoading
          ? SizedBox.square(
              dimension: (iconSize ?? 24) * 0.75,
              child: const CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
                semanticsLabel: 'Loading subtitles',
              ),
            )
          : Icon(Icons.subtitles_outlined, size: iconSize),
      selectedIcon: widget.subtitleLoading
          ? SizedBox.square(
              dimension: (iconSize ?? 24) * 0.75,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: playerAccent(context),
                semanticsLabel: 'Loading subtitles',
              ),
            )
          : Icon(
              Icons.subtitles_rounded,
              size: iconSize,
              color: playerAccent(context),
            ),
    );
  }

  Widget _labeledBottomAction(
    BuildContext context, {
    Key? buttonKey,
    FocusNode? focusNode,
    required IconData icon,
    required String label,
    String? tooltip,
    required VoidCallback onPressed,
    bool highlighted = false,
  }) {
    final button = TextButton.icon(
      key: buttonKey,
      focusNode: focusNode,
      onPressed: onPressed,
      style: playerFocusRingStyle(
        foregroundColor: highlighted ? playerAccent(context) : Colors.white,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      ),
      icon: Icon(icon, size: 20),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: playerMenuItemStyle.copyWith(
          fontWeight: FontWeight.w500,
          color: highlighted ? playerAccent(context) : Colors.white,
        ),
      ),
    );
    return Expanded(
      child: tooltip == null
          ? button
          : Tooltip(message: tooltip, child: button),
    );
  }

  Widget _footer(
    BuildContext context, {
    required double width,
    required double height,
    required double edgePadding,
    required EdgeInsets insets,
    required double iconSize,
    required bool isDesktop,
    required bool isMobileLandscape,
    required bool largeText,
    required Widget? transport,
    required bool showSkipInMenu,
    required bool showMute,
    required bool showQuality,
    required bool showSpeed,
    required bool showAudioSubtitles,
    required bool showFullscreen,
    required bool backInMenu,
  }) {
    final showSeekBar = widget.duration > Duration.zero && height >= 112;
    final showTimeInline = width >= (largeText ? 340 : 250);
    final showTimeAbove = !showTimeInline && height >= (largeText ? 204 : 168);

    final bottomContent = isMobileLandscape
        ? Row(
            children: [
              _labeledBottomAction(
                context,
                buttonKey: widget.speedButtonKey,
                focusNode: widget.speedFocusNode,
                icon: Icons.speed_rounded,
                label: '$_speedLabel Speed',
                tooltip: 'Playback speed',
                onPressed: widget.onOpenSpeed,
              ),
              _labeledBottomAction(
                context,
                icon: Icons.lock_outline_rounded,
                label: 'Lock',
                onPressed: widget.onToggleLock,
              ),
              if (showQuality)
                _labeledBottomAction(
                  context,
                  buttonKey: widget.qualityButtonKey,
                  focusNode: widget.qualityFocusNode,
                  icon: Icons.high_quality_outlined,
                  label: widget.selectedQuality,
                  tooltip: 'Video quality',
                  onPressed: widget.onOpenQuality,
                ),
              _labeledBottomAction(
                context,
                buttonKey: widget.audioSubtitlesButtonKey,
                focusNode: widget.audioSubtitlesFocusNode,
                icon: widget.captionsEnabled
                    ? Icons.subtitles_rounded
                    : Icons.subtitles_outlined,
                label: widget.subtitleLoading
                    ? 'Loading captions…'
                    : 'Audio & subtitles',
                tooltip: widget.subtitleLoading
                    ? 'Loading subtitles…'
                    : widget.captionsEnabled
                    ? 'Audio & subtitles (captions on)'
                    : 'Audio & subtitles',
                highlighted: widget.captionsEnabled,
                onPressed:
                    widget.onOpenAudioSubtitles ?? widget.onOpenSubtitles,
              ),
              if (showFullscreen)
                IconButton(
                  tooltip: widget.isFullscreen
                      ? 'Exit full screen'
                      : 'Full screen',
                  onPressed: widget.onToggleFullscreen,
                  icon: Icon(
                    widget.isFullscreen
                        ? Icons.fullscreen_exit_rounded
                        : Icons.fullscreen_rounded,
                    size: iconSize,
                  ),
                ),
            ],
          )
        : Row(
            children: [
              ?transport,
              if (showMute) _volumeControl(context, iconSize: iconSize),
              Expanded(
                child:
                    isDesktop &&
                        widget.title.isNotEmpty &&
                        (showSeekBar || width < (largeText ? 396 : 296))
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: widget.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                              if (widget.subtitle.isNotEmpty)
                                TextSpan(
                                  text: '  ${widget.subtitle}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w400,
                                    color: playerSecondaryText,
                                  ),
                                ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 15),
                        ),
                      )
                    : !showSeekBar && width >= (largeText ? 396 : 296)
                    ? Padding(
                        padding: const EdgeInsetsDirectional.only(start: 6),
                        child: _timeWidget(
                          context,
                          elapsedOnly: largeText && width < 470,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              if (showAudioSubtitles)
                _audioSubtitlesButton(context, iconSize: iconSize),
              if (showSpeed)
                Tooltip(
                  message: 'Playback speed',
                  child: TextButton(
                    key: widget.speedButtonKey,
                    focusNode: widget.speedFocusNode,
                    onPressed: widget.onOpenSpeed,
                    style: playerFocusRingStyle(
                      foregroundColor: Colors.white,
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(
                      _speedLabel,
                      style: playerMenuItemStyle.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              if (showQuality)
                Tooltip(
                  message: 'Video quality',
                  child: TextButton(
                    key: widget.qualityButtonKey,
                    focusNode: widget.qualityFocusNode,
                    onPressed: widget.onOpenQuality,
                    style: playerFocusRingStyle(
                      foregroundColor: Colors.white,
                      minimumSize: const Size(56, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 144),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.high_quality_outlined,
                            size: iconSize - 6,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              widget.selectedQuality,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: playerMenuItemStyle.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (height < 154)
                _settingsMenu(
                  context,
                  iconSize: iconSize,
                  skipInMenu: showSkipInMenu,
                  muteInMenu: !showMute,
                  qualityInMenu: !showQuality,
                  fullscreenInMenu:
                      widget.showFullscreenToggle && !showFullscreen,
                  backInMenu: backInMenu,
                ),
              if (showFullscreen)
                IconButton(
                  tooltip: widget.isFullscreen
                      ? 'Exit full screen'
                      : 'Full screen',
                  onPressed: widget.onToggleFullscreen,
                  icon: Icon(
                    widget.isFullscreen
                        ? Icons.fullscreen_exit_rounded
                        : Icons.fullscreen_rounded,
                    size: iconSize,
                  ),
                ),
            ],
          );

    return DecoratedBox(
      key: widget.footerKey,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: playerScrimBottomColors,
        ),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: 180 + insets.bottom),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            insets.left + edgePadding,
            0,
            insets.right + edgePadding,
            insets.bottom + 6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showTimeAbove)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 6),
                    child: _timeWidget(context),
                  ),
                ),
              if (showSeekBar)
                Row(
                  children: [
                    Expanded(
                      child: SeekBar(
                        position: widget.position,
                        duration: widget.duration,
                        bufferedPosition: widget.bufferedPosition,
                        previewPosition: widget.previewPosition,
                        seekPreviewCue: widget.seekPreviewCue,
                        thumbnailError: widget.thumbnailError,
                        thumbnailHeaders: widget.thumbnailHeaders,
                        enableHoverPreview: widget.enableHoverPreview,
                        onSeekPointerDown: widget.onSeekPointerDown,
                        onSeekPointerMove: widget.onSeekPointerMove,
                        onSeekPointerEnd: widget.onSeekPointerEnd,
                        onSeekPreview: widget.onSeekPreview,
                        onHoverPreview: widget.onHoverPreview,
                        onHoverExit: widget.onHoverExit,
                        onSeekTo: widget.onSeekTo,
                      ),
                    ),
                    if (showTimeInline) ...[
                      const SizedBox(width: 8),
                      _timeWidget(context),
                    ],
                  ],
                ),
              bottomContent,
            ],
          ),
        ),
      ),
    );
  }

  Widget _settingsMenu(
    BuildContext context, {
    required double iconSize,
    required bool skipInMenu,
    required bool muteInMenu,
    required bool qualityInMenu,
    required bool fullscreenInMenu,
    required bool backInMenu,
  }) {
    return PopupMenuButton<_PlaybackSetting>(
      tooltip: 'Playback settings',
      icon: Icon(Icons.settings_rounded, size: iconSize),
      color: playerPanelColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0x26ffffff)),
      ),
      constraints: const BoxConstraints(minWidth: 192, maxWidth: 300),
      onSelected: (setting) async {
        switch (setting) {
          case _PlaybackSetting.quality:
            widget.onOpenQuality();
          case _PlaybackSetting.audio:
            widget.onOpenAudio();
          case _PlaybackSetting.subtitles:
            widget.onOpenSubtitles();
          case _PlaybackSetting.speed:
            widget.onOpenSpeed();
          case _PlaybackSetting.fit:
            widget.onToggleVideoFit();
          case _PlaybackSetting.lock:
            widget.onToggleLock();
          case _PlaybackSetting.url:
            widget.onOpenSettings();
          case _PlaybackSetting.rewind:
            widget.onSeekBy(const Duration(seconds: -10));
          case _PlaybackSetting.forward:
            widget.onSeekBy(const Duration(seconds: 10));
          case _PlaybackSetting.mute:
            widget.onToggleMute();
          case _PlaybackSetting.fullscreen:
            widget.onToggleFullscreen();
          case _PlaybackSetting.back:
            widget.onBack();
        }
      },
      itemBuilder: (context) => [
        if (qualityInMenu)
          _menuItem(
            _PlaybackSetting.quality,
            Icons.high_quality_outlined,
            'Quality',
            widget.selectedQuality,
          ),
        _menuItem(
          _PlaybackSetting.audio,
          Icons.audiotrack_rounded,
          'Audio',
          widget.selectedAudio,
        ),
        _menuItem(
          _PlaybackSetting.subtitles,
          Icons.subtitles_outlined,
          'Subtitles',
          widget.selectedSubtitle,
        ),
        _menuItem(
          _PlaybackSetting.speed,
          Icons.speed_rounded,
          'Playback speed',
          _speedLabel,
        ),
        _menuItem(
          _PlaybackSetting.fit,
          Icons.fit_screen_rounded,
          widget.videoFit == BoxFit.contain ? 'Fill screen' : 'Fit to screen',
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
            widget.muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            widget.muted ? 'Unmute' : 'Mute',
          ),
        if (fullscreenInMenu)
          _menuItem(
            _PlaybackSetting.fullscreen,
            widget.isFullscreen
                ? Icons.fullscreen_exit_rounded
                : Icons.fullscreen_rounded,
            widget.isFullscreen ? 'Exit full screen' : 'Full screen',
          ),
        if (backInMenu)
          _menuItem(_PlaybackSetting.back, Icons.arrow_back_rounded, 'Back'),
        _menuItem(
          _PlaybackSetting.lock,
          Icons.lock_outline_rounded,
          'Lock controls',
        ),
        if (widget.showUrlSettings)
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
                Text(label, style: playerMenuItemStyle),
                if (value != null)
                  Text(
                    value,
                    style: playerMenuItemStyle.copyWith(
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
