import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_fullscreen/flutter_fullscreen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'models/stream_source.dart';
import 'models/astrio_player_config.dart';
import 'player_initialization.dart';
import 'widgets/player_state_panel.dart';
import 'models/hls_variant.dart';
import 'models/hls_rendition.dart';
import 'models/vtt_thumbnail_cue.dart';
import 'services/hls_manifest_service.dart';
import 'services/hls_adaptation.dart';
import 'services/stream_uri_service.dart';
import 'services/thumbnail_service.dart';
import 'services/native_player_properties.dart';
import 'widgets/player_theme.dart';
import 'widgets/player_hud.dart';
import 'widgets/track_picker.dart';
import 'widgets/stream_url_dialog.dart';

export 'models/hls_variant.dart';
export 'models/hls_rendition.dart';
export 'models/vtt_thumbnail_cue.dart';
export 'services/hls_manifest_service.dart';
export 'services/stream_uri_service.dart' show parseHlsStreamUri;
export 'services/thumbnail_service.dart' show parseVttThumbnailCues;

part 'controllers/player_controller.dart';
part 'controllers/seek_controller.dart';
part 'controllers/track_controller.dart';
part 'services/host_failover_service.dart';

typedef MediaPlayerFactory =
    ({Player player, VideoController controller}) Function();

class AstrioPlayer extends StatefulWidget {
  const AstrioPlayer({
    super.key,
    required this.streamSource,
    this.playerFactory,
    this.videoViewBuilder,
    this.manifestFetcher,
    this.config = const AstrioPlayerConfig(),
    this.onBack,
    this.onMessage,
  });

  /// Initializes media_kit and the optional fullscreen integration.
  static Future<void> initialize() => initializeAstrioPlayer();

  final StreamSource streamSource;
  final AstrioPlayerConfig config;

  /// Optional navigation callback. Otherwise the nearest Navigator may pop.
  final VoidCallback? onBack;

  /// Optional host-level notification callback (e.g. for custom error UI).
  final ValueChanged<String>? onMessage;
  final MediaPlayerFactory? playerFactory;
  final Widget Function(VideoController controller, BoxFit fit)?
  videoViewBuilder;
  final HlsManifestFetcher? manifestFetcher;

  @override
  State<AstrioPlayer> createState() => _PlayerScreenState();
}

/// Compatibility name for existing Astrio integrations.
typedef PlayerScreen = AstrioPlayer;

class _PlayerScreenState extends State<AstrioPlayer> {
  late final PlayerController _controller;
  final _videoKey = GlobalKey<VideoState>();
  final _footerKey = GlobalKey();
  (VideoState, EdgeInsets)? _subtitleLayout;
  bool _subtitleLayoutPending = false;

  @override
  void initState() {
    super.initState();
    _controller = PlayerController(
      screen: () => widget,
      contextProvider: () => context,
      isMounted: () => mounted,
    );
    _controller.addListener(_refresh);
    _controller.initialize();
  }

  @override
  void didUpdateWidget(covariant AstrioPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.streamSource;
    final next = widget.streamSource;
    if (old.videoUri != next.videoUri ||
        old.vttUri != next.vttUri ||
        old.spriteUri != next.spriteUri ||
        !listEquals(old.alternativeHosts, next.alternativeHosts) ||
        !mapEquals(old.httpHeaders, next.httpHeaders)) {
      _controller.replaceSource();
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_refresh);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: playerTheme(context, widget.config.accentColor),
      child: Material(
        color: Colors.black,
        child: Builder(builder: _buildPlayer),
      ),
    );
  }

  Widget _buildPlayer(BuildContext context) {
    final hasActiveVideo = _controller.hasActiveVideo;
    final showHud = _controller.hudVisible || !hasActiveVideo;
    final buffering = hasActiveVideo && _controller.buffering;
    final previewPosition = _controller.seek.previewPosition;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    if (hasActiveVideo && widget.videoViewBuilder == null) {
      _scheduleSubtitleLayout(bottomInset);
    } else {
      _subtitleLayout = null;
    }

    return ColoredBox(
      color: Colors.black,
      child: MouseRegion(
        cursor: _controller.isMobilePlatform
            ? MouseCursor.defer
            : _controller.hudVisible
            ? SystemMouseCursors.basic
            : SystemMouseCursors.none,
        onEnter: _controller.isMobilePlatform
            ? null
            : (_) => _controller.interact(),
        onHover: _controller.isMobilePlatform
            ? null
            : (_) => _controller.interact(),
        onExit: _controller.isMobilePlatform
            ? null
            : (_) => _controller.scheduleAutoHide(),
        child: LayoutBuilder(
          builder: (context, constraints) => SizedBox(
            width: constraints.maxWidth,
            height: constraints.maxHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (hasActiveVideo) _buildVideoSurface(context),
                if (hasActiveVideo)
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: _controller.toggleHud,
                          onDoubleTap:
                              !_controller.isMobilePlatform ||
                                  _controller.locked
                              ? null
                              : () => _controller.seek.seekBy(
                                  const Duration(seconds: -10),
                                ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: _controller.toggleHud,
                          onDoubleTap:
                              !_controller.isMobilePlatform ||
                                  _controller.locked
                              ? null
                              : () => _controller.seek.seekBy(
                                  const Duration(seconds: 10),
                                ),
                        ),
                      ),
                    ],
                  ),
                if (buffering && (!showHud || _controller.locked))
                  IgnorePointer(
                    child: Center(
                      child: CircularProgressIndicator(
                        color: playerAccent(context),
                        semanticsLabel: 'Buffering stream',
                      ),
                    ),
                  ),
                if (showHud)
                  Focus(
                    canRequestFocus: false,
                    onFocusChange: _controller.setHudFocus,
                    child: PlayerHud(
                      title: widget.streamSource.title,
                      subtitle: widget.streamSource.subtitle,
                      inactiveContent: hasActiveVideo
                          ? null
                          : _buildVideoSurface(context),
                      hasActiveVideo: hasActiveVideo,
                      playing: _controller.playing,
                      buffering: buffering,
                      footerKey: _footerKey,
                      onFooterSizeChanged: widget.videoViewBuilder == null
                          ? () => _scheduleSubtitleLayout(bottomInset)
                          : null,
                      muted: _controller.muted,
                      locked: _controller.locked,
                      isFullscreen: _controller.isFullscreen,
                      showBackButton: widget.config.showBackButton,
                      showUrlSettings: widget.config.showUrlSettings,
                      showFullscreenToggle:
                          _controller.fullscreenEnabled &&
                          !(_controller.isMobileTarget &&
                              widget.config.fullscreenOnMobile),
                      enableHoverPreview: !_controller.isMobilePlatform,
                      videoFit: _controller.videoFit,
                      position: _controller.seek.displayPosition,
                      duration: _controller.duration,
                      previewPosition: previewPosition,
                      seekPreviewCue: previewPosition == null
                          ? null
                          : _controller.thumbnailCueAt(previewPosition),
                      thumbnailError: previewPosition == null
                          ? null
                          : _controller.thumbnailError,
                      thumbnailHeaders: widget.streamSource.httpHeaders,
                      rate: _controller.rate,
                      selectedQuality: _controller.tracks.selectedQuality,
                      selectedAudio: _controller.tracks.selectedAudio,
                      selectedSubtitle: _controller.tracks.selectedSubtitle,
                      onBack: _controller.back,
                      onOpenSettings: _controller.openUrlSettings,
                      onOpenQuality: _controller.tracks.openQualityPicker,
                      onOpenAudio: _controller.tracks.openAudioPicker,
                      onOpenSubtitles: _controller.tracks.openSubtitlePicker,
                      onToggleLock: _controller.toggleLock,
                      onToggleFullscreen: _controller.toggleFullscreen,
                      onToggleVideoFit: _controller.toggleVideoFit,
                      onTogglePlayPause: _controller.togglePlayPause,
                      onToggleMute: _controller.toggleMute,
                      onSeekBy: _controller.seek.seekBy,
                      onSeekPointerDown: _controller.seek.pointerDown,
                      onSeekPointerMove: _controller.seek.pointerMove,
                      onSeekPointerEnd: _controller.seek.pointerEnd,
                      onSeekPreview: _controller.seek.preview,
                      onHoverPreview: _controller.seek.hoverPreview,
                      onHoverExit: _controller.seek.hoverExit,
                      onSeekTo: (target) =>
                          unawaited(_controller.seek.seekTo(target)),
                      onOpenSpeed: _controller.tracks.openSpeedPicker,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _scheduleSubtitleLayout(double bottomInset) {
    if (_subtitleLayoutPending) return;
    _subtitleLayoutPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _subtitleLayoutPending = false;
      if (mounted) _positionSubtitles(bottomInset);
    });
  }

  void _positionSubtitles(double bottomInset) {
    final video = _videoKey.currentState;
    if (video == null) return;

    final restingPadding = const SubtitleViewConfiguration().padding;
    final footerHeight = _footerKey.currentContext?.size?.height;
    final padding = footerHeight == null
        ? restingPadding
        : restingPadding.copyWith(bottom: bottomInset + footerHeight + 8);
    if (_subtitleLayout == (video, padding)) return;

    _subtitleLayout = (video, padding);
    video.setSubtitleViewPadding(padding, duration: Duration.zero);
  }

  Widget _buildVideoSurface(BuildContext context) {
    if (!_controller.hasActiveVideo) {
      final loading = _controller.loading;
      final error = _controller.error;
      final canEditUrl = widget.config.showUrlSettings;
      final canRetry = error != null && _controller.canRetry;
      return LayoutBuilder(
        builder: (context, constraints) => Center(
          child: SingleChildScrollView(
            child: PlayerStatePanel(
              compact: constraints.maxHeight < 210,
              icon: loading
                  ? null
                  : error != null
                  ? Icons.error_outline_rounded
                  : Icons.link_rounded,
              title: loading
                  ? 'Loading stream…'
                  : error != null
                  ? 'Playback unavailable'
                  : 'No stream loaded',
              message:
                  error ??
                  (loading ? null : 'Open an HLS stream to start watching.'),
              action: loading
                  ? null
                  : canRetry
                  ? 'Retry'
                  : canEditUrl
                  ? (error == null ? 'Enter stream URL' : 'Change URL')
                  : null,
              onAction: canRetry
                  ? _controller.retry
                  : _controller.openUrlSettings,
            ),
          ),
        ),
      );
    }

    final controller = _controller.videoController!;
    return widget.videoViewBuilder?.call(controller, _controller.videoFit) ??
        Video(
          key: _videoKey,
          controller: controller,
          fit: _controller.videoFit,
          controls: NoVideoControls,
        );
  }
}
