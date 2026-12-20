import 'dart:async';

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
    final previewPosition = _controller.seek.previewPosition;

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
                _buildVideoSurface(context),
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
                if (_controller.hudVisible || !hasActiveVideo)
                  PlayerHud(
                    title: widget.streamSource.title,
                    subtitle: widget.streamSource.subtitle,
                    activeUri: _controller.activeUri,
                    hasActiveVideo: hasActiveVideo,
                    playing: _controller.playing,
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
                    onSelectRate: _controller.selectRate,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVideoSurface(BuildContext context) {
    if (_controller.loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(
              color: playerAccent(context),
              semanticsLabel: 'Loading HLS stream',
            ),
            SizedBox(height: 16),
            Text(
              'Loading stream…',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }

    if (_controller.error != null) {
      return Center(
        child: PlayerStatePanel(
          icon: Icons.error_outline_rounded,
          title: 'Playback unavailable',
          message: _controller.error,
          action: _controller.canRetry
              ? 'Retry'
              : (widget.config.showUrlSettings ? 'Change URL' : null),
          onAction: _controller.canRetry
              ? _controller.retry
              : (widget.config.showUrlSettings
                    ? _controller.openUrlSettings
                    : null),
        ),
      );
    }

    final controller = _controller.videoController;
    if (controller == null || _controller.activeUri == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: playerAccent(context).withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: playerAccent(context).withValues(alpha: 0.45),
                    ),
                  ),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    size: 36,
                    color: playerAccent(context),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'No stream loaded',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Supply an authorized HTTP(S) HLS stream to begin playback.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 22),
                if (widget.config.showUrlSettings)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: playerAccent(context),
                      foregroundColor: playerAccentScheme(context).onPrimary,
                    ),
                    onPressed: _controller.openUrlSettings,
                    icon: const Icon(Icons.settings_rounded, size: 18),
                    label: const Text('Enter stream URL'),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child:
              widget.videoViewBuilder?.call(controller, _controller.videoFit) ??
              Video(
                controller: controller,
                fit: _controller.videoFit,
                controls: NoVideoControls,
              ),
        ),
        if (_controller.buffering)
          CircularProgressIndicator(
            color: playerAccent(context),
            semanticsLabel: 'Buffering stream',
          ),
      ],
    );
  }
}
