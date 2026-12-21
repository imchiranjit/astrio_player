part of '../player_screen.dart';

/// Owns the active media session and serial operation queue. The view listens
/// for changes; subordinate controllers share the same session lifetime.
class PlayerController extends ChangeNotifier with FullScreenListener {
  PlayerController({
    required this.screen,
    required this.contextProvider,
    required this.isMounted,
  });

  final PlayerScreen Function() screen;
  final BuildContext Function() contextProvider;
  final bool Function() isMounted;

  PlayerScreen get widget => screen();
  BuildContext get context => contextProvider();
  bool get mounted => isMounted();

  late final SeekController _seek = SeekController(this);
  late final TrackController _track = TrackController(this);
  late final HostFailoverService _host = HostFailoverService(this);

  // View-facing state: the screen does not mutate session internals.
  SeekController get seek => _seek;
  TrackController get tracks => _track;
  VideoController? get videoController => _videoController;
  bool get hasActiveVideo =>
      _videoController != null &&
      _activeUri != null &&
      !_loading &&
      _error == null;
  bool get loading => _loading;
  bool get buffering => _buffering;
  bool get playing => _playing;
  bool get muted => _muted;
  bool get locked => _locked;
  bool get hudVisible => _hudVisible;
  bool get isFullscreen => _isFullscreen;
  bool get fullscreenEnabled =>
      widget.config.allowFullscreen && _fullscreenListening;
  bool get isMobilePlatform => _isMobilePlatform;
  bool get isMobileTarget => _isMobileTarget;
  BoxFit get videoFit => _videoFit;
  Duration get duration => _duration;
  double get rate => _rate;
  String? get error => _error;
  String? get thumbnailError => _thumbnailError;
  bool get canRetry => _host._candidateUris.isNotEmpty;

  VttThumbnailCue? thumbnailCueAt(Duration position) =>
      _thumbnailCueAt(position);
  void back() => _back();
  void interact() => _interact();
  void scheduleAutoHide() => _scheduleAutoHide();
  void toggleHud() => _toggleHud();

  void setHudFocus(bool hasFocus) {
    if (_closing) return;
    _hudHasFocus = hasFocus;
    _scheduleAutoHide();
  }

  Future<void> openUrlSettings() => _openUrlSettingsDialog();
  Future<void> togglePlayPause() => _togglePlayPause();
  Future<void> toggleMute() => _toggleMute();

  void toggleLock() => _update(() {
    _locked = !_locked;
    if (_locked) {
      _hideTimer?.cancel();
    } else {
      _scheduleAutoHide();
    }
  });

  void toggleFullscreen() {
    _interact();
    _toggleFullscreen();
  }

  void toggleVideoFit() {
    _interact();
    _update(
      () => _videoFit = _videoFit == BoxFit.contain
          ? BoxFit.cover
          : BoxFit.contain,
    );
  }

  Future<void> selectRate(double rate) {
    _interact();
    return _command((p) => p.setRate(rate), 'Could not change playback speed.');
  }

  Future<void> retry() async {
    if (!canRetry) return;
    _host._candidateIndex = 0;
    await _loadStream(_host._candidateUris.first, resetCandidates: false);
  }

  void _update(VoidCallback change) {
    if (!mounted || _closing) return;
    change();
    notifyListeners();
  }

  Player? _player;
  VideoController? _videoController;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Future<void> _operations = Future<void>.value();
  bool _closing = false;
  bool _wantPlaying = true;
  Uri? _activeUri;
  bool _loading = false;
  bool _playing = false;
  bool _buffering = false;
  bool _muted = false;
  bool _hudVisible = true;
  bool _locked = false;
  bool _isFullscreen = false;
  bool _fullscreenListening = false;
  bool _initialFullscreen = false;
  bool _changedFullscreen = false;
  bool _orientationChanged = false;
  bool _mobileFullscreenRequested = false;
  BoxFit _videoFit = BoxFit.contain;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _rate = 1.0;
  List<VttThumbnailCue> _thumbnailCues = const [];
  String? _thumbnailError;
  String? _error;
  int _loadGeneration = 0;
  int _thumbnailRequestGeneration = 0;
  Timer? _hideTimer;
  bool _hudHasFocus = false;

  bool _current(int generation, [Player? player]) =>
      mounted &&
      !_closing &&
      generation == _loadGeneration &&
      (player == null || identical(_player, player));

  // Serialize native mutations and disposal; keep the queue usable on failure.
  Future<void> _enqueue(Future<void> Function() action) {
    final next = _operations.then((_) => action());
    _operations = next.catchError((Object e, StackTrace st) {
      debugPrint('[Player] Operation failed: ${e.runtimeType}');
    });
    return next;
  }

  void _notice(String message) {
    if (!mounted || _closing) return;
    final callback = widget.onMessage;
    if (callback != null) {
      callback(message);
    } else if (Scaffold.maybeOf(context) != null) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(message)));
    } else {
      debugPrint('[AstrioPlayer] $message');
    }
  }

  _PlaybackSnapshot _snapshot() => _PlaybackSnapshot(
    _duration > Duration.zero
        ? (_seek._pendingSeek ?? _seek._inFlightSeek ?? _position)
        : Duration.zero,
    _wantPlaying,
    _rate,
    _track._selectedTrack,
  );

  void _invalidateOperations() {
    _track._stopAdaptation();
    _track._cancelReadyWait?.call();
    _host._hostTimeoutTimer?.cancel();
    _host._stallTimer?.cancel();
    _host._stallTimer = null;
    _seek._seekEpoch++;
    _seek._seekQueued = false;
    _seek._pendingSeek = null;
    _seek._inFlightSeek = null;
  }

  void initialize() {
    if (fullscreenAvailable && widget.config.allowFullscreen) {
      FullScreen.addListener(this);
      _fullscreenListening = true;
      _initialFullscreen = _isFullscreen = FullScreen.isFullScreen;
      if (_isMobileTarget && widget.config.fullscreenOnMobile) {
        _mobileFullscreenRequested = true;
        unawaited(_enterMobileFullscreen());
      }
    }
    replaceSource();
  }

  /// Reload when the host changes the media URL, thumbnails or request headers.
  void replaceSource() {
    if (_closing || !mounted) return;
    _thumbnailRequestGeneration++;
    _update(() {
      _thumbnailCues = const [];
      _thumbnailError = null;
    });
    final uri = parseHlsStreamUri(widget.streamSource.videoUri.toString());
    if (uri == null) {
      final generation = ++_loadGeneration;
      _invalidateOperations();
      _host._candidateUris = const [];
      _host._candidateIndex = 0;
      _update(() {
        _activeUri = null;
        _loading = false;
        _playing = false;
        _buffering = false;
        _hudVisible = true;
        _error = 'Enter a valid HTTP(S) HLS stream URL.';
      });
      unawaited(
        _enqueue(() async {
          if (_current(generation)) await _disposePlayer();
        }),
      );
      return;
    }
    unawaited(_fetchVttThumbnails());
    _host._candidateUris = _host._buildCandidateUris(
      uri,
      widget.streamSource.alternativeHosts,
    );
    _host._candidateIndex = 0;
    unawaited(_loadStream(_host._candidateUris.first, resetCandidates: false));
  }

  @override
  void dispose() {
    if (_fullscreenListening) FullScreen.removeListener(this);
    _hideTimer?.cancel();
    _closing = true;
    _loadGeneration++;
    _invalidateOperations();
    _thumbnailRequestGeneration++;
    if (_changedFullscreen ||
        _orientationChanged ||
        _mobileFullscreenRequested) {
      unawaited(_restoreSystemUi());
    }
    unawaited(_enqueue(_disposePlayer));
    super.dispose();
  }

  Future<void> _disposePlayer() async {
    final subs = List<StreamSubscription<dynamic>>.of(_subscriptions);
    _subscriptions.clear();
    final player = _player;
    _player = null;
    _videoController = null;
    _track._externalSubtitleIds.clear();
    for (final sub in subs) {
      try {
        await sub.cancel();
      } on Object {
        /* continue cleanup */
      }
    }
    if (player != null) {
      try {
        await player.dispose();
      } on Object catch (e) {
        debugPrint('[Player] Dispose failed: ${e.runtimeType}');
      }
    }
  }

  void _scheduleAutoHide() {
    _hideTimer?.cancel();
    if (_player == null || !_playing || _locked || _seek._seekPointer != null) {
      return;
    }
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted &&
          _playing &&
          !(_hudHasFocus &&
              FocusManager.instance.highlightMode ==
                  FocusHighlightMode.traditional)) {
        _update(() => _hudVisible = false);
      }
    });
  }

  void _toggleHud() {
    _update(() => _hudVisible = !_hudVisible);
    if (_hudVisible) {
      _scheduleAutoHide();
    } else {
      _hideTimer?.cancel();
    }
  }

  void _interact() {
    if (!_hudVisible) {
      _update(() => _hudVisible = true);
    }
    _scheduleAutoHide();
  }

  bool get _isMobilePlatform =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  bool get _isMobileTarget => !kIsWeb && _isMobilePlatform;

  void _toggleFullscreen() {
    if (!fullscreenEnabled) return;
    _changedFullscreen = true;
    FullScreen.setFullScreen(
      !_isFullscreen,
      systemUiMode: SystemUiMode.immersiveSticky,
    );
  }

  Future<void> _enterMobileFullscreen() async {
    final restore = widget.config.restoreOrientations;
    _orientationChanged = true;
    try {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      if (!mounted || _closing || !_mobileFullscreenRequested) {
        // Disposal may race with the orientation platform call.
        await SystemChrome.setPreferredOrientations(restore);
        return;
      }
      _changedFullscreen = true;
      FullScreen.setFullScreen(
        true,
        systemUiMode: SystemUiMode.immersiveSticky,
      );
    } catch (error) {
      debugPrint(
        '[AstrioPlayer] Mobile fullscreen failed: ${error.runtimeType}',
      );
    }
  }

  Future<void> _restoreSystemUi() async {
    _mobileFullscreenRequested = false;
    final config = widget.config;
    if (_changedFullscreen && _fullscreenListening) {
      _changedFullscreen = false;
      FullScreen.setFullScreen(
        _initialFullscreen,
        systemUiMode: config.restoreSystemUiMode,
      );
    }
    if (_orientationChanged) {
      _orientationChanged = false;
      try {
        await SystemChrome.setPreferredOrientations(config.restoreOrientations);
        await SystemChrome.setEnabledSystemUIMode(config.restoreSystemUiMode);
      } catch (error) {
        debugPrint(
          '[AstrioPlayer] System UI restoration failed: ${error.runtimeType}',
        );
      }
    }
  }

  @override
  void onFullScreenChanged(bool enabled, SystemUiMode? systemUiMode) {
    if (!mounted || _isFullscreen == enabled) return;
    _update(() => _isFullscreen = enabled);
  }

  void _attachStreams(Player player, int generation) {
    _subscriptions.addAll([
      player.stream.playing.listen((playing) {
        if (!_current(generation, player)) return;
        if (!playing && (!_wantPlaying || player.state.completed)) {
          _host._cancelStall();
        }
        _update(() {
          _playing = playing;
        });
        if (playing) {
          if (_buffering) _host._watchStall(generation);
          _scheduleAutoHide();
        } else {
          _hideTimer?.cancel();
        }
      }),
      player.stream.buffering.listen((buffering) {
        if (!_current(generation, player)) return;
        _update(() => _buffering = buffering);
        if (buffering) {
          _host._watchStall(generation);
        } else {
          _host._cancelStall();
        }
      }),
      player.stream.position.listen((position) {
        if (!_current(generation, player)) return;
        if (position > Duration.zero && !_track._switchingQuality) {
          _host._ready(generation);
          if (position != _position) {
            _host._cancelStall();
            if (_buffering) _host._watchStall(generation);
          }
          _host._recovery = null;
        }
        _update(() {
          _position = position;
          if (position > Duration.zero && !_track._switchingQuality) {
            _loading = false;
          }
        });
      }),
      player.stream.duration.listen((duration) {
        if (!_current(generation, player)) return;
        if (duration > Duration.zero) _host._mediaDiscovered(generation);

        _update(() {
          _duration = duration;
          if (duration > Duration.zero && !_track._switchingQuality) {
            _loading = false;
          }
        });
      }),
      player.stream.rate.listen((rate) {
        if (!_current(generation, player)) return;
        _update(() => _rate = rate);
      }),
      player.stream.tracks.listen((tracks) {
        if (!_current(generation, player)) return;
        final hasVideo = tracks.video.any(
          (t) => t.id != 'auto' && t.id != 'no',
        );
        if (hasVideo) _host._mediaDiscovered(generation);
        _update(() {
          _track._hasTracksEvent = true;
          _track._tracks = tracks;
          if (!_track._switchingQuality && hasVideo) {
            _loading = false;
          }
        });
        unawaited(_track._refreshAutoTrackIds(generation));
      }),
      player.stream.track.listen((track) {
        if (!_current(generation, player)) return;
        _update(() => _track._selectedTrack = track);
        unawaited(_track._refreshAutoTrackIds(generation));
      }),
      player.stream.error.listen((message) {
        if (!_current(generation, player) || message.isEmpty) return;
        // Native errors may be recoverable probe/decoder/network diagnostics.
        // Give startup or playback a chance to recover before failing over.
        if (!_track._switchingQuality) _host._watchStall(generation);
      }),
    ]);
  }

  Future<void> _loadStream(
    Uri uri, {
    bool resetVariants = true,
    bool resetCandidates = true,
    _PlaybackSnapshot? resume,
    HlsVariant? bitratePreference,
  }) async {
    if (_closing || !mounted) return;
    if (resetCandidates) {
      _host._candidateUris = [uri];
      _host._candidateIndex = 0;
    }
    final generation = ++_loadGeneration;
    _hideTimer?.cancel();
    _invalidateOperations();
    _host._recovery = resume;
    _wantPlaying = resume?.playing ?? true;
    _host._startupReady = false;
    _host._startupMediaDiscovered = false;
    _track._switchingQuality = false;
    _update(() {
      _activeUri = uri;
      _loading = true;
      _playing = false;
      _buffering = false;
      _position = Duration.zero;
      _seek._seekPreviewPosition = null;
      _seek._hoverPreviewPosition = null;
      _seek._isSeekDragging = false;
      _seek._seekPointer = null;
      _duration = Duration.zero;
      _track._tracks = const Tracks();
      _track._hasTracksEvent = false;
      _track._selectedTrack = const Track();
      _rate = resume?.rate ?? 1.0;
      _track._autoVideoTrackId = null;
      _track._autoAudioTrackId = null;
      _track._autoSubtitleTrackId = null;
      if (resetVariants) {
        _track._hlsVariants = const [];
        _track._separateRenditions = false;
        _track._hlsAudioRenditions = const [];
        _track._hlsSubtitleRenditions = const [];
        _track._selectedVariant = bitratePreference;
      }
      _error = null;
      _hudVisible = true;
    });
    await _enqueue(() async {
      if (!_current(generation)) return;
      await _disposePlayer();
      if (!_current(generation)) return;
      if (resetVariants) {
        unawaited(_fetchHlsVariants(uri, generation));
      }

      try {
        final created =
            widget.playerFactory?.call() ??
            () {
              final player = Player(
                configuration: PlayerConfiguration(
                  // Avoid hundreds of per-texture OpenGL probe lines while
                  // keeping first-frame, decoder and native error diagnostics.
                  logLevel: widget.config.debugLogging
                      ? MPVLogLevel.info
                      : MPVLogLevel.warn,
                  // Keep forward/backward demuxer cache limits at 128 MiB
                  // on native platforms; leave browser behavior unchanged.
                  bufferSize: kIsWeb
                      ? 32 * 1024 * 1024
                      : widget.config.cacheSizeBytes,
                ),
              );
              final controller = VideoController(
                player,
                configuration: VideoControllerConfiguration(
                  hwdec: !widget.config.enableHardwareAcceleration
                      ? 'no'
                      : widget.config.hwdec ??
                            (defaultTargetPlatform == TargetPlatform.linux
                                ? 'vaapi-copy'
                                : 'auto-safe'),
                  enableHardwareAcceleration:
                      widget.config.enableHardwareAcceleration,
                ),
              );
              return (player: player, controller: controller);
            }();
        _player = created.player;
        _videoController = created.controller;
        _attachStreams(created.player, generation);
        if (widget.config.debugLogging && widget.playerFactory == null) {
          _subscriptions.add(
            created.player.stream.log.listen((log) {
              debugPrint('[${log.prefix}] ${log.level}: ${log.text}');
            }),
          );
        }
        await configureNativePlayer(
          created.player,
          diskCache: widget.config.diskCache,
          isCurrent: () => _current(generation, created.player),
        );
        if (!_current(generation, created.player)) return;
        await created.player.setVolume(_muted ? 0 : 100);
        if (!_current(generation, created.player)) return;
        if (!kIsWeb && bitratePreference != null) {
          try {
            await _track._setBitrate(created.player, bitratePreference);
          } on Object {
            if (_current(generation, created.player)) {
              _update(() => _track._selectedVariant = null);
            }
          }
        }
        if (!_current(generation, created.player)) return;
        _host._startHostTimeout(generation);
        if (resume == null) {
          await created.player.open(
            Media(uri.toString(), httpHeaders: _headers),
          );
        } else {
          await _track._openAtSnapshot(created.player, uri, resume, generation);
          if (!_current(generation, created.player)) return;
          _host._ready(generation);
          _host._recovery = null;
        }
        if (!_current(generation, created.player)) return;
        _update(() => _loading = false);
        _track._startAdaptation(generation);
        unawaited(_track._refreshAutoTrackIds(generation));
        _scheduleAutoHide();
      } on Object catch (error) {
        if (!_current(generation)) return;
        debugPrint('[Player] Load failed: ${error.runtimeType}');
        _host._handleFailure(
          generation,
          reason: 'Open or recovery command failed',
        );
      }
    });
  }

  Map<String, String>? get _headers => widget.streamSource.httpHeaders.isEmpty
      ? null
      : widget.streamSource.httpHeaders;

  Future<void> _clearStream() async {
    _hideTimer?.cancel();
    final generation = ++_loadGeneration;
    _invalidateOperations();
    _thumbnailRequestGeneration++;
    await _enqueue(() async {
      if (_current(generation)) await _disposePlayer();
    });
    if (!_current(generation)) return;
    _update(() {
      _host._candidateUris = const [];
      _host._candidateIndex = 0;
      _thumbnailCues = const [];
      _thumbnailError = null;
      _host._recovery = null;
      _track._hasTracksEvent = false;
      _track._switchingQuality = false;
      _activeUri = null;
      _loading = false;
      _playing = false;
      _buffering = false;
      _position = Duration.zero;
      _seek._seekPreviewPosition = null;
      _seek._hoverPreviewPosition = null;
      _seek._isSeekDragging = false;
      _seek._seekPointer = null;
      _duration = Duration.zero;
      _track._tracks = const Tracks();
      _track._selectedTrack = const Track();
      _track._autoVideoTrackId = null;
      _track._autoAudioTrackId = null;
      _track._autoSubtitleTrackId = null;
      _track._hlsVariants = const [];
      _track._hlsAudioRenditions = const [];
      _track._hlsSubtitleRenditions = const [];
      _track._selectedVariant = null;
      _error = null;
      _locked = false;
      _hudVisible = true;
    });
  }

  Future<void> _openUrlSettingsDialog() async {
    _hideTimer?.cancel();
    final generation = _loadGeneration;
    final result = await showDialog<UrlDialogAction>(
      context: context,
      builder: (context) => Theme(
        data: playerTheme(context, widget.config.accentColor),
        child: StreamUrlDialog(
          initialUrl: _activeUri?.toString() ?? '',
          canClear: _activeUri != null,
        ),
      ),
    );
    if (!_current(generation)) return;
    if (result == null) {
      _scheduleAutoHide();
      return;
    }
    switch (result) {
      case UrlDialogLoad(:final uri):
        // Do not send existing credentials/headers to an unrelated host
        // merely because someone typed a new URL in the optional editor.
        if (widget.streamSource.httpHeaders.isNotEmpty &&
            !sameUriOrigin(uri, widget.streamSource.videoUri)) {
          _notice(
            'For a different origin, supply a new StreamSource with the correct headers.',
          );
          _scheduleAutoHide();
          return;
        }
        if (uri != _activeUri) {
          _thumbnailRequestGeneration++;
          _update(() {
            _thumbnailCues = const [];
            _thumbnailError = null;
          });
        }
        await _loadStream(uri);
      case UrlDialogClear():
        await _clearStream();
    }
  }

  Future<void> _command(
    Future<void> Function(Player) action,
    String failure,
  ) async {
    final generation = _loadGeneration;
    final player = _player;
    if (player == null ||
        _track._switchingQuality ||
        _loading ||
        _error != null) {
      return;
    }
    await _enqueue(() async {
      if (!_current(generation, player) ||
          _track._switchingQuality ||
          _error != null) {
        return;
      }
      try {
        await action(player);
      } on Object {
        if (_current(generation, player)) _notice(failure);
      }
    });
  }

  Future<void> _togglePlayPause() => _command((player) async {
    final generation = _loadGeneration;
    final wasPlaying = _playing;
    await player.playOrPause();
    if (!_current(generation, player)) return;
    _wantPlaying = !wasPlaying;
    if (wasPlaying) {
      _host._hostTimeoutTimer?.cancel();
      _host._cancelStall();
    } else if (!_host._startupReady) {
      _host._startHostTimeout(generation);
    }
  }, 'Could not change playback state.');

  Future<void> _toggleMute() async {
    _interact();
    await _command((player) async {
      final generation = _loadGeneration;
      final muted = !_muted;
      await player.setVolume(muted ? 0 : 100);
      if (_current(generation, player)) _update(() => _muted = muted);
    }, 'Could not change volume.');
  }

  void _back() {
    if (_changedFullscreen ||
        _orientationChanged ||
        _mobileFullscreenRequested) {
      unawaited(_restoreSystemUi());
    }
    final callback = widget.onBack;
    if (callback != null) {
      callback();
    } else {
      final navigator = Navigator.maybeOf(context);
      if (navigator != null) unawaited(navigator.maybePop());
    }
  }

  Future<void> _fetchVttThumbnails() async {
    final generation = ++_thumbnailRequestGeneration;
    final vtt = widget.streamSource.vttUri;
    if (vtt == null) return;
    final primaryUri = parseHlsStreamUri(vtt.toString());
    if (primaryUri == null) return;
    final candidates = _host._buildCandidateUris(
      primaryUri,
      widget.streamSource.alternativeHosts,
    );
    final sprite = widget.streamSource.spriteUri;
    final primarySpriteUri = sprite == null
        ? null
        : parseHlsStreamUri(sprite.toString());

    final cues = await const ThumbnailService().fetch(
      primaryUri: primaryUri,
      candidates: candidates,
      primarySpriteUri: primarySpriteUri,
      headers: widget.streamSource.httpHeaders,
    );
    if (!mounted || generation != _thumbnailRequestGeneration) return;
    _update(() {
      _thumbnailCues = cues ?? const [];
      _thumbnailError = cues == null
          ? 'Preview thumbnails are unavailable.'
          : null;
    });
  }

  VttThumbnailCue? _thumbnailCueAt(Duration position) =>
      const ThumbnailService().cueAt(_thumbnailCues, position);

  Future<void> _fetchHlsVariants(Uri uri, int generation) async {
    try {
      final body = await const HlsManifestService().fetch(
        uri,
        widget.streamSource.httpHeaders,
        fetcher: widget.manifestFetcher,
      );
      if (!mounted || generation != _loadGeneration || body == null) return;
      final parsed = parseHlsMasterPlaylist(body, uri);
      final audioRenditions = parseHlsAudioRenditions(body);
      final subtitleRenditions = parseHlsSubtitleRenditions(body, baseUri: uri);
      _update(() {
        _track._hlsVariants = parsed;
        _track._separateRenditions =
            audioRenditions.isNotEmpty || subtitleRenditions.isNotEmpty;
        _track._hlsAudioRenditions = audioRenditions;
        _track._hlsSubtitleRenditions = subtitleRenditions;
      });
      _track._startAdaptation(generation);
    } on Object {
      // If manifest prefetch fails, fall back to media_kit's detected tracks.
    }
  }
}

class _PlaybackSnapshot {
  const _PlaybackSnapshot(this.position, this.playing, this.rate, this.track);
  final Duration position;
  final bool playing;
  final double rate;
  final Track track;
}
