import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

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
import 'services/hls_webvtt_subtitles.dart';
import 'services/hls_adaptation.dart';
import 'services/hls_segments.dart';
import 'services/scoped_http.dart';
import 'services/stream_uri_service.dart';
import 'services/thumbnail_service.dart';
import 'services/native_player_properties.dart';
import 'services/playback_backend.dart';
import 'services/playback_adapter.dart';
import 'services/media_kit_playback_adapter.dart';
import 'services/video_player_playback_adapter.dart';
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

  /// Initializes the platform media engine (when needed) and optional fullscreen.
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

class _PlayerScreenState extends State<AstrioPlayer>
    with WidgetsBindingObserver {
  late final PlayerController _controller;
  final _videoKey = GlobalKey<VideoState>();
  final _footerKey = GlobalKey();
  final _playerStackKey = GlobalKey();
  final _qualityButtonKey = GlobalKey();
  final _audioSubtitlesButtonKey = GlobalKey();
  final _speedButtonKey = GlobalKey();
  final _playerFocus = FocusNode(debugLabel: 'Video player');
  final _qualityFocus = FocusNode(debugLabel: 'Quality button');
  final _audioSubtitlesFocus = FocusNode(debugLabel: 'Audio & subtitles button');
  final _speedFocus = FocusNode(debugLabel: 'Speed button');
  PlayerMenuKind? _activeMenu;
  PlayerMenuKind? _lastClosedMenu;
  Object? _pendingPrimaryValue;
  Object? _pendingSecondaryValue;
  int _menuRequestId = 0;
  Timer? _seekFeedbackTimer;
  bool? _seekFeedbackForward;
  bool _hudMounted = true;
  (VideoState, EdgeInsets)? _subtitleLayout;
  EdgeInsets _captionPadding = const SubtitleViewConfiguration().padding;
  bool _subtitleLayoutPending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
        !mapEquals(old.httpHeaders, next.httpHeaders) ||
        old.httpHeadersByOrigin.length != next.httpHeadersByOrigin.length ||
        old.httpHeadersByOrigin.entries.any(
          (entry) =>
              !mapEquals(entry.value, next.httpHeadersByOrigin[entry.key]),
        )) {
      _controller.replaceSource();
    }
  }

  void _refresh() {
    if (!mounted) return;
    if (_activeMenu != null &&
        (!_controller.hasActiveVideo || _controller.locked)) {
      _closeMenu(restoreFocus: false);
      return;
    }
    setState(() {});
  }

  FocusNode? _focusNodeForMenu(PlayerMenuKind kind) => switch (kind) {
    PlayerMenuKind.quality => _qualityFocus,
    PlayerMenuKind.audioSubtitles => _audioSubtitlesFocus,
    PlayerMenuKind.speed => _speedFocus,
  };

  GlobalKey _anchorKeyForMenu(PlayerMenuKind kind) => switch (kind) {
    PlayerMenuKind.quality => _qualityButtonKey,
    PlayerMenuKind.audioSubtitles => _audioSubtitlesButtonKey,
    PlayerMenuKind.speed => _speedButtonKey,
  };

  Rect? _anchorRectForMenu(PlayerMenuKind kind) {
    final stackBox =
        _playerStackKey.currentContext?.findRenderObject() as RenderBox?;
    final buttonBox =
        _anchorKeyForMenu(kind).currentContext?.findRenderObject()
            as RenderBox?;
    if (stackBox == null ||
        buttonBox == null ||
        !stackBox.hasSize ||
        !buttonBox.hasSize) {
      return null;
    }
    final topLeft = stackBox.globalToLocal(
      buttonBox.localToGlobal(Offset.zero),
    );
    return topLeft & buttonBox.size;
  }

  void _openMenu(PlayerMenuKind kind) {
    if (!_controller.hasActiveVideo || _controller.locked) return;
    if (_activeMenu == kind) {
      _closeMenu(restoreFocus: true);
      return;
    }
    if (_activeMenu == PlayerMenuKind.quality && kind != PlayerMenuKind.quality) {
      _controller.tracks.setQualityPickerOpen(false);
    }
    if (kind == PlayerMenuKind.quality) {
      _controller.tracks.setQualityPickerOpen(true);
    }
    final requestId = ++_menuRequestId;
    setState(() {
      _activeMenu = kind;
      _pendingPrimaryValue = null;
      _pendingSecondaryValue = null;
    });
    _controller.setMenuOpen(true);
    if (kind == PlayerMenuKind.quality ||
        kind == PlayerMenuKind.audioSubtitles) {
      unawaited(
        _controller.tracks.refreshTracksForMenu().then((_) {
          if (mounted && _menuRequestId == requestId) setState(() {});
        }),
      );
    }
  }

  void _closeMenu({bool restoreFocus = true}) {
    final closed = _activeMenu;
    if (closed == null) return;
    _lastClosedMenu = closed;
    _menuRequestId++;
    if (closed == PlayerMenuKind.quality) {
      _controller.tracks.setQualityPickerOpen(false);
    }
    setState(() {
      _activeMenu = null;
      _pendingPrimaryValue = null;
      _pendingSecondaryValue = null;
    });
    _controller.setMenuOpen(false);
    if (restoreFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _activeMenu != null) return;
        final target = _focusNodeForMenu(_lastClosedMenu!);
        if (target != null && target.canRequestFocus && target.context != null) {
          target.requestFocus();
        } else {
          _playerFocus.requestFocus();
        }
      });
    }
  }

  Future<void> _selectQuality(Object? value) async {
    final requestId = _menuRequestId;
    setState(() => _pendingPrimaryValue = value);
    final ok = await _controller.tracks.selectQualityOption(value);
    if (!mounted || _menuRequestId != requestId) return;
    setState(() => _pendingPrimaryValue = null);
    if (ok && _activeMenu == PlayerMenuKind.quality) {
      _closeMenu(restoreFocus: true);
    }
  }

  Future<void> _selectAudio(Object? value) async {
    final requestId = _menuRequestId;
    setState(() => _pendingPrimaryValue = value);
    await _controller.tracks.selectAudioOption(value);
    if (!mounted || _menuRequestId != requestId) return;
    setState(() => _pendingPrimaryValue = null);
    // Audio & subtitles stays open so both tracks can be set.
  }

  Future<void> _selectSubtitle(Object? value) async {
    final requestId = _menuRequestId;
    setState(() => _pendingSecondaryValue = value);
    await _controller.tracks.selectSubtitleOption(value);
    if (!mounted || _menuRequestId != requestId) return;
    setState(() => _pendingSecondaryValue = null);
    // Audio & subtitles stays open so both tracks can be set.
  }

  Future<void> _selectSpeed(Object? value) async {
    if (value is! num) return;
    final requestId = _menuRequestId;
    setState(() => _pendingPrimaryValue = value);
    final ok = await _controller.selectRateWithResult(value.toDouble());
    if (!mounted || _menuRequestId != requestId) return;
    setState(() => _pendingPrimaryValue = null);
    if (ok && _activeMenu == PlayerMenuKind.speed) {
      _closeMenu(restoreFocus: true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _controller.onAppLifecycleChanged(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _seekFeedbackTimer?.cancel();
    _playerFocus.dispose();
    _qualityFocus.dispose();
    _audioSubtitlesFocus.dispose();
    _speedFocus.dispose();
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
        child: Builder(
          builder: (context) => Focus(
            focusNode: _playerFocus,
            onFocusChange: (hasFocus) {
              if (hasFocus && _playerFocus.hasPrimaryFocus) {
                _controller.interact();
              }
            },
            onKeyEvent: _handlePlayerKey,
            child: _buildPlayer(context),
          ),
        ),
      ),
    );
  }

  KeyEventResult _handlePlayerKey(FocusNode node, KeyEvent event) {
    if (_activeMenu != null) {
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.escape) {
        _closeMenu(restoreFocus: true);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (!_controller.hasActiveVideo ||
        _controller.locked ||
        event is KeyUpEvent ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.keyJ ||
        key == LogicalKeyboardKey.keyL) {
      final arrow =
          key == LogicalKeyboardKey.arrowLeft ||
          key == LogicalKeyboardKey.arrowRight;
      if (arrow && !node.hasPrimaryFocus) return KeyEventResult.ignored;
      final seconds = arrow ? 5 : 10;
      final forward =
          key == LogicalKeyboardKey.arrowRight ||
          key == LogicalKeyboardKey.keyL;
      unawaited(
        _controller.seek.seekBy(
          Duration(seconds: forward ? seconds : -seconds),
        ),
      );
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    switch (key) {
      case LogicalKeyboardKey.space when node.hasPrimaryFocus:
      case LogicalKeyboardKey.keyK:
        unawaited(_controller.togglePlayPause());
      case LogicalKeyboardKey.keyM:
        unawaited(_controller.toggleMute());
      case LogicalKeyboardKey.keyF when _controller.fullscreenEnabled:
      case LogicalKeyboardKey.escape
          when _controller.fullscreenEnabled && _controller.isFullscreen:
        _controller.toggleFullscreen();
      case LogicalKeyboardKey.keyC when _controller.tracks.captionsAvailable:
        unawaited(_controller.tracks.toggleCaptions());
      default:
        return KeyEventResult.ignored;
    }
    _controller.interact();
    return KeyEventResult.handled;
  }

  Widget _videoGestureZone({required bool forward}) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapUp: (details) {
          if (details.kind == PointerDeviceKind.mouse && !_controller.locked) {
            _playerFocus.requestFocus();
            _controller.interact();
            unawaited(_controller.togglePlayPause());
          } else {
            _controller.toggleHud();
          }
        },
        onDoubleTap: _controller.locked
            ? null
            : _controller.isMobilePlatform
            ? (_controller.duration > Duration.zero
                  ? () => _showTouchSeek(forward)
                  : null)
            : _controller.fullscreenEnabled
            ? _controller.toggleFullscreen
            : null,
      ),
    );
  }

  void _showTouchSeek(bool forward) {
    if (_controller.duration <= Duration.zero) return;
    _seekFeedbackTimer?.cancel();
    setState(() => _seekFeedbackForward = forward);
    _seekFeedbackTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _seekFeedbackForward = null);
    });
    unawaited(_controller.seek.seekBy(Duration(seconds: forward ? 10 : -10)));
  }

  Widget _touchSeekFeedback(BuildContext context, bool forward) {
    final reducedMotion = playerReducedMotion(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Align(
          alignment: Alignment(forward ? 0.62 : -0.62, 0),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: playerPanelColor,
              borderRadius: BorderRadius.circular(reducedMotion ? 12 : 24),
              border: Border.all(color: const Color(0x26ffffff)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    forward
                        ? Icons.forward_10_rounded
                        : Icons.replay_10_rounded,
                  ),
                  const Text('10 seconds'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlayer(BuildContext context) {
    final hasActiveVideo = _controller.hasActiveVideo;
    final showHud = _controller.hudVisible || !hasActiveVideo;
    if (showHud) _hudMounted = true;
    final reducedMotion = playerReducedMotion(context);
    final switchFrame = _controller.tracks.switchFrame;
    final qualitySwitchBuffering =
        hasActiveVideo && _controller.qualitySwitchBuffering;
    final buffering = hasActiveVideo && _controller.buffering;
    final previewPosition = _controller.seek.previewPosition;
    final previewCue = previewPosition == null
        ? null
        : _controller.thumbnailCueAt(previewPosition);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final usesCustomMediaKitView =
        widget.videoViewBuilder != null && _controller.isMediaKitBackend;
    if (hasActiveVideo && !usesCustomMediaKitView) {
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
              key: _playerStackKey,
              fit: StackFit.expand,
              children: [
                if (_controller.hasVideoSurface) _buildVideoSurface(),
                if (hasActiveVideo && switchFrame != null)
                  IgnorePointer(
                    child: RawImage(
                      image: switchFrame,
                      fit: _controller.videoFit,
                    ),
                  ),
                if (hasActiveVideo)
                  Row(
                    children: [
                      _videoGestureZone(forward: false),
                      _videoGestureZone(forward: true),
                    ],
                  ),
                if (showHud || _hudMounted)
                  IgnorePointer(
                    ignoring: !showHud,
                    child: AnimatedOpacity(
                      opacity: showHud ? 1 : 0,
                      duration: reducedMotion
                          ? Duration.zero
                          : Duration(milliseconds: showHud ? 150 : 300),
                      curve: showHud ? Curves.easeOut : Curves.easeIn,
                      onEnd: () {
                        if (!mounted) return;
                        final visibleNow =
                            _controller.hudVisible ||
                            !_controller.hasActiveVideo;
                        if (!visibleNow && _hudMounted) {
                          setState(() => _hudMounted = false);
                        }
                      },
                      child: Focus(
                        canRequestFocus: false,
                        onFocusChange: _controller.setHudFocus,
                        child: PlayerHud(
                          title: widget.streamSource.title,
                          subtitle: widget.streamSource.subtitle,
                          inactiveContent: hasActiveVideo
                              ? null
                              : _buildInactivePanel(context),
                          hasActiveVideo: hasActiveVideo,
                          hideHeader:
                              !hasActiveVideo &&
                              (_controller.error != null ||
                                  _controller.loading),
                          playing: _controller.playing,
                          buffering: buffering && !qualitySwitchBuffering,
                          completed: _controller.completed,
                          footerKey: _footerKey,
                          onFooterSizeChanged: !usesCustomMediaKitView
                              ? () => _scheduleSubtitleLayout(bottomInset)
                              : null,
                          muted: _controller.muted,
                          volume: _controller.volume,
                          locked: _controller.locked,
                          isFullscreen: _controller.isFullscreen,
                          showBackButton: widget.config.showBackButton,
                          showUrlSettings: widget.config.showUrlSettings,
                          showFullscreenToggle:
                              _controller.fullscreenEnabled &&
                              !(_controller.isMobileTarget &&
                                  widget.config.fullscreenOnMobile),
                          enableHoverPreview: !_controller.isMobilePlatform,
                          isMobile: _controller.isMobilePlatform,
                          videoFit: _controller.videoFit,
                          position: _controller.seek.displayPosition,
                          duration: _controller.duration,
                          bufferedPosition: _controller.bufferedPosition,
                          isLiveStream: _controller.isLiveStream,
                          isBehindLiveEdge: _controller.isBehindLiveEdge,
                          onJumpToLive: _controller.jumpToLive,
                          subtitleLoading: _controller.tracks.subtitleLoading,
                          previewPosition: previewPosition,
                          seekPreviewCue: previewCue,
                          thumbnailError: previewPosition == null
                              ? null
                              : _controller.thumbnailError,
                          thumbnailHeaders: previewCue == null
                              ? const {}
                              : widget.streamSource.headersFor(
                                  previewCue.imageUri,
                                ),
                          rate: _controller.rate,
                          selectedQuality: _controller.tracks.selectedQuality,
                          selectedAudio: _controller.tracks.selectedAudio,
                          selectedSubtitle: _controller.tracks.selectedSubtitle,
                          onBack: _controller.back,
                          onOpenSettings: _controller.openUrlSettings,
                          onOpenQuality: () => _openMenu(PlayerMenuKind.quality),
                          onOpenAudio: () =>
                              _openMenu(PlayerMenuKind.audioSubtitles),
                          onOpenSubtitles: () =>
                              _openMenu(PlayerMenuKind.audioSubtitles),
                          onOpenAudioSubtitles: () =>
                              _openMenu(PlayerMenuKind.audioSubtitles),
                          qualityButtonKey: _qualityButtonKey,
                          audioSubtitlesButtonKey: _audioSubtitlesButtonKey,
                          speedButtonKey: _speedButtonKey,
                          qualityFocusNode: _qualityFocus,
                          audioSubtitlesFocusNode: _audioSubtitlesFocus,
                          speedFocusNode: _speedFocus,
                          onToggleLock: _controller.toggleLock,
                          onToggleFullscreen: _controller.toggleFullscreen,
                          onToggleVideoFit: _controller.toggleVideoFit,
                          onTogglePlayPause: _controller.togglePlayPause,
                          onReplay: _controller.replay,
                          onToggleMute: _controller.toggleMute,
                          onSetVolume: _controller.setVolume,
                          onSeekBy: _controller.seek.seekBy,
                          onSeekPointerDown: _controller.seek.pointerDown,
                          onSeekPointerMove: _controller.seek.pointerMove,
                          onSeekPointerEnd: _controller.seek.pointerEnd,
                          onSeekPreview: _controller.seek.preview,
                          onHoverPreview: _controller.seek.hoverPreview,
                          onHoverExit: _controller.seek.hoverExit,
                          onSeekTo: (target) =>
                              unawaited(_controller.seek.seekTo(target)),
                          onOpenSpeed: () => _openMenu(PlayerMenuKind.speed),
                          captionsEnabled: _controller.tracks.captionsEnabled,
                          onToggleCaptions: _controller.tracks.captionsAvailable
                              ? _controller.tracks.toggleCaptions
                              : null,
                        ),
                      ),
                    ),
                  ),
                if (hasActiveVideo && _activeMenu != null)
                  _buildActiveMenu(
                    context,
                    menu: _activeMenu!,
                    playerSize: Size(
                      constraints.maxWidth,
                      constraints.maxHeight,
                    ),
                  ),
                if (hasActiveVideo && _seekFeedbackForward != null)
                  _touchSeekFeedback(context, _seekFeedbackForward!),
                if (_controller.isSwitchingHost && _controller.error == null)
                  IgnorePointer(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: SafeArea(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: playerPanelColor,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0x26ffffff),
                              ),
                            ),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox.square(
                                    dimension: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Switching to backup server…',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (qualitySwitchBuffering ||
                    (buffering && (!showHud || _controller.locked)))
                  IgnorePointer(
                    child: Center(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: qualitySwitchBuffering
                              ? const Color(0xdd000000)
                              : Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(
                            qualitySwitchBuffering ? 12 : 0,
                          ),
                          child: CircularProgressIndicator(
                            color: qualitySwitchBuffering
                                ? Colors.white
                                : playerAccent(context),
                            semanticsLabel: 'Buffering stream',
                          ),
                        ),
                      ),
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
    final restingPadding = const SubtitleViewConfiguration().padding;
    final footerHeight = _footerKey.currentContext?.size?.height;
    // The footer scrim already includes the bottom safe-area inset.
    final padding = footerHeight == null
        ? restingPadding.copyWith(bottom: restingPadding.bottom + bottomInset)
        : restingPadding.copyWith(bottom: footerHeight + 8);

    if (!_controller.isMediaKitBackend) {
      if (_captionPadding != padding && mounted) {
        setState(() => _captionPadding = padding);
      }
      return;
    }

    final video = _videoKey.currentState;
    if (video == null) return;
    if (_subtitleLayout == (video, padding)) return;

    _subtitleLayout = (video, padding);
    video.setSubtitleViewPadding(padding, duration: Duration.zero);
  }

  Widget _buildInactivePanel(BuildContext context) {
    final loading = _controller.loading;
    final error = _controller.error;
    final canEditUrl = widget.config.showUrlSettings;
    final canRetry = error != null && _controller.canRetry;
    final showGoBack =
        (loading || error != null) &&
        (widget.config.showBackButton || widget.onBack != null);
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
            secondaryAction: showGoBack ? 'Go back' : null,
            onSecondaryAction: showGoBack ? _controller.back : null,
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

  Widget _buildActiveMenu(
    BuildContext context, {
    required PlayerMenuKind menu,
    required Size playerSize,
  }) {
    final anchorRect = _anchorRectForMenu(menu);
    switch (menu) {
      case PlayerMenuKind.quality:
        final snapshot = _controller.tracks.qualityMenuSnapshot;
        return PlayerMenuOverlay(
          kind: menu,
          isMobile: _controller.isMobilePlatform,
          playerSize: playerSize,
          anchorRect: anchorRect,
          onClose: () => _closeMenu(restoreFocus: true),
          primaryHeading: 'Quality',
          primaryOptions: snapshot.options,
          primaryUnavailableMessage: snapshot.unavailableMessage,
          onPrimaryUnavailable: snapshot.unavailableNotice == null
              ? null
              : () {
                  _controller.tracks.notifyUnavailable(
                    snapshot.unavailableNotice!,
                  );
                  _closeMenu(restoreFocus: true);
                },
          onSelectPrimary: (value) => unawaited(_selectQuality(value)),
          pendingPrimaryValue: _pendingPrimaryValue,
        );
      case PlayerMenuKind.audioSubtitles:
        final audio = _controller.tracks.audioMenuSnapshot;
        final subtitles = _controller.tracks.subtitleMenuSnapshot;
        return PlayerMenuOverlay(
          kind: menu,
          isMobile: _controller.isMobilePlatform,
          playerSize: playerSize,
          anchorRect: anchorRect,
          onClose: () => _closeMenu(restoreFocus: true),
          primaryHeading: 'Audio',
          primaryOptions: audio.options,
          primaryUnavailableMessage: audio.unavailableMessage,
          onPrimaryUnavailable: audio.unavailableNotice == null
              ? null
              : () => _controller.tracks.notifyUnavailable(
                  audio.unavailableNotice!,
                ),
          onSelectPrimary: (value) => unawaited(_selectAudio(value)),
          pendingPrimaryValue: _pendingPrimaryValue,
          secondaryHeading: 'Subtitles',
          secondaryOptions: subtitles.options,
          secondaryUnavailableMessage: subtitles.unavailableMessage,
          onSecondaryUnavailable: subtitles.unavailableNotice == null
              ? null
              : () => _controller.tracks.notifyUnavailable(
                  subtitles.unavailableNotice!,
                ),
          onSelectSecondary: (value) => unawaited(_selectSubtitle(value)),
          pendingSecondaryValue: _pendingSecondaryValue,
        );
      case PlayerMenuKind.speed:
        final options = [
          for (final rate in _controller.tracks.speedMenuOptions)
            TrackMenuOption<Object?>(
              value: rate,
              label: rate == rate.roundToDouble()
                  ? '${rate.round()}×'
                  : '$rate×',
              selected: rate == _controller.rate,
            ),
        ];
        return PlayerMenuOverlay(
          kind: menu,
          isMobile: _controller.isMobilePlatform,
          playerSize: playerSize,
          anchorRect: anchorRect,
          onClose: () => _closeMenu(restoreFocus: true),
          primaryHeading: 'Playback speed',
          primaryOptions: options,
          horizontalPrimary: true,
          onSelectPrimary: (value) => unawaited(_selectSpeed(value)),
          pendingPrimaryValue: _pendingPrimaryValue,
        );
    }
  }

  Widget _buildVideoSurface() {
    final adapter = _controller.adapter!;
    return adapter.buildView(
      videoKey: _videoKey,
      fit: _controller.videoFit,
      videoViewBuilder: widget.videoViewBuilder,
      captionPadding: _captionPadding,
    );
  }
}
