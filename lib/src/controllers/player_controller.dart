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
  PlaybackAdapter? get adapter => _adapter;
  bool get isMediaKitBackend => _adapter?.kind == PlaybackBackendKind.mediaKit;
  bool get hasVideoSurface =>
      _adapter != null && _activeUri != null && _error == null;
  bool get hasActiveVideo => hasVideoSurface && !_loading;
  bool get loading => _loading;
  bool get buffering => _buffering;
  bool get qualitySwitchBuffering =>
      (_wantPlaying || _track._switchingQuality) &&
      _track._qualitySwitchBuffering;
  bool get playing => _playing;
  bool get completed =>
      _adapter?.completed == true && !isLiveStream && _duration > Duration.zero;
  bool get muted => _muted;
  double get volume => _volume;
  bool get locked => _locked;
  bool get hudVisible => _hudVisible;
  bool get isFullscreen => _isFullscreen;
  bool get fullscreenEnabled =>
      widget.config.allowFullscreen && _fullscreenListening;
  bool get isMobilePlatform => _isMobilePlatform;
  bool get isMobileTarget => _isMobileTarget;
  BoxFit get videoFit => _videoFit;
  Duration get duration => _duration;
  Duration get bufferedPosition => _adapter?.bufferedPosition ?? Duration.zero;
  bool get isLiveStream => _timeline == HlsTimeline.live;
  bool get isBehindLiveEdge =>
      isLiveStream &&
      _duration > Duration.zero &&
      (_duration - _position) > const Duration(seconds: 15);
  bool get isSwitchingHost => _host._switchingHost;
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

  void setMenuOpen(bool open) {
    if (_closing || _menuOpen == open) return;
    _menuOpen = open;
    if (open) {
      if (!_hudVisible) _update(() => _hudVisible = true);
      _hideTimer?.cancel();
    } else {
      _scheduleAutoHide();
    }
  }

  Future<void> openUrlSettings() => _openUrlSettingsDialog();
  Future<void> togglePlayPause() => _togglePlayPause();
  Future<void> replay() => _replay();
  Future<void> jumpToLive() => _jumpToLive();
  Future<void> toggleMute() => _toggleMute();
  Future<void> setVolume(double volume) => _setVolume(volume);

  void onAppLifecycleChanged(AppLifecycleState state) {
    if (_closing) return;
    final backgrounded =
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached;
    if (_appBackgrounded == backgrounded) return;
    _appBackgrounded = backgrounded;
    if (backgrounded) {
      _host._cancelStall();
      _hideTimer?.cancel();
    } else if (_wantPlaying && _host._startupReady) {
      _host._watchStall(_loadGeneration);
      _scheduleAutoHide();
    }
  }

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
    return _command(
      (adapter) => adapter.setRate(rate),
      'Could not change playback speed.',
    );
  }

  Future<bool> selectRateWithResult(double rate) {
    _interact();
    return _commandWithResult(
      (adapter) async {
        await adapter.setRate(rate);
        return true;
      },
      'Could not change playback speed.',
    );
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

  PlaybackAdapter? _adapter;
  Player? get _mediaKitPlayer => switch (_adapter) {
    final MediaKitPlaybackAdapter mediaKit => mediaKit.player,
    _ => null,
  };
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Future<void> _operations = Future<void>.value();
  bool _closing = false;
  bool _appBackgrounded = false;
  bool _wantPlaying = true;
  Uri? _activeUri;
  bool _loading = false;
  bool _openComplete = false;
  bool _firstFrameReady = false;
  bool _playing = false;
  bool _buffering = false;
  bool _muted = false;
  double _volume = 100.0;
  double _lastNonZeroVolume = 100.0;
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
  HlsTimeline _timeline = HlsTimeline.unknown;
  double _rate = 1.0;
  List<VttThumbnailCue> _thumbnailCues = const [];
  String? _thumbnailError;
  String? _error;
  int _loadGeneration = 0;
  int _thumbnailRequestGeneration = 0;
  Timer? _hideTimer;
  bool _hudHasFocus = false;
  bool _menuOpen = false;

  bool _current(int generation, [PlaybackAdapter? adapter]) =>
      mounted &&
      !_closing &&
      generation == _loadGeneration &&
      (adapter == null || identical(_adapter, adapter));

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
    _timeline,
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
    // The old engine can still be waiting inside open() or dispose().
    // Retire its queue with it so a replacement can start independently.
    final retiredOperations = _operations;
    _operations = Future<void>.value();
    unawaited(_disposePlayer(retiredOperations));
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
    _track._preferredCaption = null;
    _update(() {
      _thumbnailCues = const [];
      _thumbnailError = null;
    });
    final uri = parseHlsStreamUri(widget.streamSource.videoUri.toString());
    if (uri == null) {
      ++_loadGeneration;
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
    super.dispose();
  }

  Future<void> _disposePlayer(Future<void> retiredOperations) async {
    final subs = List<StreamSubscription<dynamic>>.of(_subscriptions);
    _subscriptions.clear();
    final adapter = _adapter;
    _adapter = null;
    _track._externalSubtitleIds.clear();
    _track._externalSubtitleData.clear();
    final cancelSubs = Future.wait(
      subs.map((sub) async {
        try {
          await sub.cancel();
        } on Object {
          /* continue cleanup */
        }
      }),
    );
    if (adapter != null) {
      try {
        // media_kit must finish its unsynchronized open() before dispose().
        // video_player detaches its listener synchronously and waits only on
        // controller creation internally.
        if (adapter.kind == PlaybackBackendKind.mediaKit) {
          await cancelSubs;
          await retiredOperations;
        }
        await adapter.dispose();
      } on Object catch (e) {
        debugPrint('[Player] Dispose failed: ${e.runtimeType}');
      }
    }
    await cancelSubs;
  }

  void _scheduleAutoHide() {
    _hideTimer?.cancel();
    if (_adapter == null ||
        !_playing ||
        _locked ||
        _menuOpen ||
        _seek._seekPointer != null) {
      return;
    }
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted &&
          _playing &&
          !_menuOpen &&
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

  Future<void> _observeFirstFrame(
    PlaybackAdapter adapter,
    int generation,
  ) async {
    try {
      await adapter.waitUntilFirstFrameRendered();
      if (!_current(generation, adapter)) return;
      _firstFrameReady = true;
      _showFirstFrame(generation);
    } on Object {
      // A custom video view can report playback progress without a texture,
      // and session disposal cancels any pending mobile first-frame wait.
    }
  }

  void _showFirstFrame(int generation) {
    if (!_current(generation) ||
        !_loading ||
        !_openComplete ||
        !_firstFrameReady) {
      return;
    }
    _host._progress(generation);
    _update(() => _loading = false);
  }

  void _attachStreams(PlaybackAdapter adapter, int generation) {
    _subscriptions.addAll([
      adapter.playingStream.listen((playing) {
        if (!_current(generation, adapter)) return;
        _update(() {
          _playing = playing;
        });
        if (playing) {
          _host._watchStall(generation);
          _scheduleAutoHide();
        } else {
          _hideTimer?.cancel();
        }
      }),
      adapter.bufferingStream.listen((buffering) {
        if (!_current(generation, adapter)) return;
        _update(() => _buffering = buffering);
      }),
      adapter.bufferStream.listen((_) {
        if (_current(generation, adapter)) notifyListeners();
      }),
      adapter.positionStream.listen((position) {
        if (!_current(generation, adapter)) return;
        final advanced = position > Duration.zero && position != _position;
        if (advanced &&
            _loading &&
            widget.videoViewBuilder != null &&
            isMediaKitBackend &&
            _wantPlaying &&
            _openComplete) {
          _firstFrameReady = true;
          _showFirstFrame(generation);
        } else if (advanced &&
            !_loading &&
            !_track._switchingQuality &&
            _wantPlaying) {
          _host._progress(generation);
        }
        _update(() {
          _position = position;
          final switchPosition = _track._qualityResumePosition;
          if (!_track._switchingQuality &&
              switchPosition != null &&
              position > switchPosition &&
              !adapter.buffering) {
            _track._clearQualityTransition();
          }
        });
      }),
      adapter.durationStream.listen((duration) {
        if (!_current(generation, adapter)) return;
        if (duration > Duration.zero) _host._mediaDiscovered(generation);

        _update(() => _duration = duration);
      }),
      adapter.rateStream.listen((rate) {
        if (!_current(generation, adapter)) return;
        _update(() => _rate = rate);
      }),
      adapter.tracksStream.listen((tracks) {
        if (!_current(generation, adapter)) return;
        final hasVideo = tracks.video.any(
          (t) => t.id != 'auto' && t.id != 'no',
        );
        if (hasVideo) _host._mediaDiscovered(generation);
        _update(() {
          _track._hasTracksEvent = true;
          _track._tracks = tracks;
        });
        unawaited(_track._refreshAutoTrackIds(generation));
      }),
      adapter.trackStream.listen((track) {
        if (!_current(generation, adapter)) return;
        _update(() => _track._selectedTrack = track);
        unawaited(_track._refreshAutoTrackIds(generation));
      }),
      adapter.errorStream.listen((message) {
        if (!_current(generation, adapter) || message.isEmpty) return;
        _host._playbackError(generation, message);
      }),
      adapter.completedStream.listen((completed) {
        if (!_current(generation, adapter) || !completed) return;
        if (!_track._switchingQuality &&
            _track._qualityResumePosition != null) {
          _update(_track._clearQualityTransition);
        }
        _host._completed(generation);
      }),
    ]);
  }

  PlaybackAdapter _createAdapter() {
    final backend = selectPlaybackBackend(
      isWeb: kIsWeb,
      platform: defaultTargetPlatform,
      hasMediaKitFactory: widget.playerFactory != null,
    );
    if (backend == PlaybackBackendKind.videoPlayer) {
      return VideoPlayerPlaybackAdapter(enableLogs: widget.config.debugLogging);
    }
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
                            ? 'vaapi,vaapi-copy,auto-safe'
                            : 'auto-safe'),
              enableHardwareAcceleration:
                  widget.config.enableHardwareAcceleration,
            ),
          );
          return (player: player, controller: controller);
        }();
    return MediaKitPlaybackAdapter(
      player: created.player,
      videoController: created.controller,
      enableLogs: widget.config.debugLogging && widget.playerFactory == null,
    );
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
      _host._switchingHost = false;
      _host._lastErrorDetail = null;
    }
    final generation = ++_loadGeneration;
    _hideTimer?.cancel();
    _invalidateOperations();
    _host._recovery = resume;
    _wantPlaying = resume?.playing ?? true;
    _host._startupReady = false;
    _host._startupMediaDiscovered = false;
    _host._errorSinceProgress = false;
    _track._switchingQuality = false;
    _update(() {
      _activeUri = uri;
      _loading = true;
      _openComplete = false;
      _firstFrameReady = false;
      _playing = false;
      _buffering = false;
      _position = Duration.zero;
      _seek._seekPreviewPosition = null;
      _seek._hoverPreviewPosition = null;
      _seek._isSeekDragging = false;
      _seek._seekPointer = null;
      _duration = Duration.zero;
      _timeline = HlsTimeline.unknown;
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
      _host._startHostTimeout(generation);
      final manifest = resetVariants
          ? _fetchHlsVariants(uri, generation)
          : null;

      try {
        final adapter = _createAdapter();
        _update(() => _adapter = adapter);
        _attachStreams(adapter, generation);
        unawaited(_observeFirstFrame(adapter, generation));
        if (widget.config.debugLogging && widget.playerFactory == null) {
          _subscriptions.add(
            adapter.logStream.listen((line) => debugPrint(line)),
          );
        }
        await adapter.configure(cacheSizeBytes: widget.config.cacheSizeBytes);
        if (!_current(generation, adapter)) return;
        await adapter.setVolume(_muted ? 0 : _volume);
        if (!_current(generation, adapter)) return;
        final initialVariant = bitratePreference;
        if (adapter.isNativeMediaKit) {
          final nativePlayer = _mediaKitPlayer!;
          if (initialVariant != null) {
            try {
              await _track._setBitrate(nativePlayer, initialVariant);
            } on Object {
              if (_current(generation, adapter)) {
                _update(() => _track._selectedVariant = null);
              }
            }
          } else if (!widget.config.enableAdaptiveBitrate) {
            try {
              await setNativePlayerProperty(
                nativePlayer,
                'options/hls-bitrate',
                'min',
              );
            } on Object catch (error) {
              debugPrint('[Player] Could not set hls-bitrate=min: $error');
            }
          }
        }
        if (!_current(generation, adapter)) return;
        if (resume == null) {
          await adapter.open(
            uri,
            headers: widget.streamSource.headersFor(uri),
          );
        } else {
          await _track._openAtSnapshot(
            adapter,
            uri,
            resume,
            generation,
            timelineReady: resume.timeline == HlsTimeline.vod ? manifest : null,
          );
          if (!_current(generation, adapter)) return;
        }
        if (!_current(generation, adapter)) return;
        _openComplete = true;
        if (widget.videoViewBuilder != null &&
            isMediaKitBackend &&
            _wantPlaying &&
            _position > Duration.zero) {
          _firstFrameReady = true;
        }
        _showFirstFrame(generation);
        _track._startAdaptation(generation);
        unawaited(_track._refreshAutoTrackIds(generation));
        _scheduleAutoHide();
      } on Object catch (error) {
        if (!_current(generation)) return;
        debugPrint('[Player] Load failed: ${error.runtimeType}');
        _host._handleFailure(
          generation,
          reason: 'Open or recovery command failed',
          errorDetail: error.toString(),
        );
      }
    });
  }

  Future<void> _clearStream() async {
    _hideTimer?.cancel();
    ++_loadGeneration;
    _invalidateOperations();
    _thumbnailRequestGeneration++;
    _update(() {
      _host._candidateUris = const [];
      _host._candidateIndex = 0;
      _host._switchingHost = false;
      _host._lastErrorDetail = null;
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
        if (widget.streamSource
                .headersFor(widget.streamSource.videoUri)
                .isNotEmpty &&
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
    Future<void> Function(PlaybackAdapter) action,
    String failure,
  ) => _commandWithResult((adapter) async {
    await action(adapter);
    return true;
  }, failure);

  Future<bool> _commandWithResult(
    Future<bool> Function(PlaybackAdapter) action,
    String failure,
  ) async {
    final generation = _loadGeneration;
    final adapter = _adapter;
    if (adapter == null ||
        _track._switchingQuality ||
        _loading ||
        _error != null) {
      return false;
    }
    var succeeded = false;
    await _enqueue(() async {
      if (!_current(generation, adapter) ||
          _track._switchingQuality ||
          _error != null) {
        return;
      }
      try {
        succeeded = await action(adapter);
      } on UnsupportedError catch (error) {
        if (_current(generation, adapter)) {
          _notice(error.message ?? failure);
        }
      } on Object {
        if (_current(generation, adapter)) _notice(failure);
      }
    });
    return succeeded;
  }

  Future<void> _togglePlayPause() => _command((adapter) async {
    final generation = _loadGeneration;
    final pause = _wantPlaying && !adapter.completed;
    if (pause) {
      await adapter.pause();
    } else {
      await adapter.play();
    }
    if (!_current(generation, adapter)) return;
    _update(() => _wantPlaying = !pause);
    if (pause) {
      _host._hostTimeoutTimer?.cancel();
      _host._cancelStall();
    } else if (!_host._startupReady) {
      _host._startHostTimeout(generation);
    } else {
      _host._watchStall(generation);
    }
  }, 'Could not change playback state.');

  Future<void> _replay() => _command((adapter) async {
    final generation = _loadGeneration;
    await adapter.seek(Duration.zero);
    if (!_current(generation, adapter)) return;
    await adapter.play();
    if (!_current(generation, adapter)) return;
    _update(() {
      _position = Duration.zero;
      _wantPlaying = true;
    });
    _host._watchStall(generation);
    _scheduleAutoHide();
  }, 'Could not replay this stream.');

  Future<void> _jumpToLive() => _command((adapter) async {
    final generation = _loadGeneration;
    if (!isLiveStream || _duration <= Duration.zero) return;
    await adapter.seek(_duration);
    if (!_current(generation, adapter)) return;
    await adapter.play();
    if (!_current(generation, adapter)) return;
    _update(() {
      _position = _duration;
      _wantPlaying = true;
    });
    _host._watchStall(generation);
    _scheduleAutoHide();
  }, 'Could not jump to live.');

  Future<void> _toggleMute() async {
    _interact();
    final target = _muted ? _lastNonZeroVolume : 0.0;
    await _setVolume(target);
  }

  Future<void> _setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 100.0);
    await _command((adapter) async {
      final generation = _loadGeneration;
      await adapter.setVolume(clamped);
      if (!_current(generation, adapter)) return;
      _update(() {
        _volume = clamped;
        _muted = clamped <= 0;
        if (clamped > 0) _lastNonZeroVolume = clamped;
      });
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
      headersFor: widget.streamSource.headersFor,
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
      final manifest = await const HlsManifestService().fetchResolved(
        uri,
        widget.streamSource.headersFor,
        fetcher: widget.manifestFetcher,
      );
      if (!_current(generation) || manifest == null) return;
      final body = manifest.body;
      final parsed = parseHlsMasterPlaylist(body, manifest.uri);
      final audioRenditions = parseHlsAudioRenditions(body);
      final subtitleRenditions = parseHlsSubtitleRenditions(
        body,
        baseUri: manifest.uri,
      );
      _update(() {
        _track._hlsVariants = parsed;
        _track._separateRenditions =
            audioRenditions.isNotEmpty || subtitleRenditions.isNotEmpty;
        _track._hlsAudioRenditions = audioRenditions;
        _track._hlsSubtitleRenditions = subtitleRenditions;
      });
      _track._startAdaptation(generation);
      final timeline = classifyHlsTimeline(body);
      if (timeline != HlsTimeline.unknown) {
        _setTimeline(generation, timeline);
      } else if (parsed.isNotEmpty) {
        final media = parsed.reversed.firstWhere(
          (variant) => (variant.height ?? 0) > 0,
          orElse: () => parsed.last,
        );
        await _fetchTimeline(media.uri, generation);
      }
    } on Object {
      // If manifest prefetch fails, fall back to media_kit's detected tracks.
    }
  }

  Future<void> _fetchTimeline(Uri uri, int generation) async {
    try {
      final manifest = await const HlsManifestService().fetchResolved(
        uri,
        widget.streamSource.headersFor,
        fetcher: widget.manifestFetcher,
      );
      if (_current(generation) && manifest != null) {
        _track._segmentTimelines.putIfAbsent(
          uri,
          () => Future.value(parseHlsSegmentTimeline(manifest.body)),
        );
        _setTimeline(generation, classifyHlsTimeline(manifest.body));
      }
    } on Object {
      // The player can still play when the timeline cannot be classified.
    }
  }

  void _setTimeline(int generation, HlsTimeline timeline) {
    if (_current(generation) && timeline != HlsTimeline.unknown) {
      _update(() => _timeline = timeline);
    }
  }
}

class _PlaybackSnapshot {
  const _PlaybackSnapshot(
    this.position,
    this.playing,
    this.rate,
    this.track,
    this.timeline,
  );
  final Duration position;
  final bool playing;
  final double rate;
  final Track track;
  final HlsTimeline timeline;
}
