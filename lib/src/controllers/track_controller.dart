part of '../player_screen.dart';

const _reopenReadyTimeout = Duration(seconds: 45);

// Wrap nullable variants so selecting Auto is distinguishable from dismissal.
class _QualityChoice {
  const _QualityChoice(this.variant);
  final HlsVariant? variant;

  @override
  bool operator ==(Object other) =>
      other is _QualityChoice && other.variant?.uri == variant?.uri;

  @override
  int get hashCode => variant?.uri.hashCode ?? 0;
}

/// Owns track lists, semantic selection, quality switching and rollback.
class TrackController {
  TrackController(this._session);
  final PlayerController _session;

  bool _switchingQuality = false;
  bool _hasTracksEvent = false;
  bool _separateRenditions = false;
  bool _qualityPickerOpen = false;
  Timer? _adaptationTimer;
  VoidCallback? _cancelSegmentSwitch;
  final _segmentTimelines = <Uri, Future<List<Duration>?>>{};
  ui.Image? _switchFrame;
  Timer? _qualityBufferTimer;
  bool _qualitySwitchBuffering = false;
  Duration? _qualityResumePosition;
  VoidCallback? _cancelReadyWait;
  final Map<String, String> _externalSubtitleIds = {};
  final Map<String, String> _externalSubtitleData = {};
  bool _subtitleLoading = false;
  Timer? _liveSubtitleTimer;
  int _liveSubtitleGeneration = 0;
  Tracks _tracks = const Tracks();
  Track _selectedTrack = const Track();
  List<HlsVariant> _hlsVariants = const [];
  HlsVariant? _selectedVariant;
  HlsVariant? _adaptiveVariant;
  int _autoTrackLookupGeneration = 0;
  List<HlsAudioRendition> _hlsAudioRenditions = const [];
  List<HlsSubtitleRendition> _hlsSubtitleRenditions = const [];
  String? _autoVideoTrackId;
  String? _autoAudioTrackId;
  String? _autoSubtitleTrackId;
  SubtitleTrack? _preferredCaption;

  bool get _isVideoPlayer =>
      _session._adapter?.kind == PlaybackBackendKind.videoPlayer;

  bool get _hasMobileStandaloneSubtitles =>
      _hlsSubtitleRenditions.any((rendition) => rendition.uri != null);

  String get selectedQuality {
    if (_isVideoPlayer) {
      final video = _selectedTrack.video;
      if (video.id == 'auto') return 'Auto';
      final label = _videoTrackName(video);
      return _session._adapter?.usesBitratePreferenceQuality == true
          ? '$label (preferred)'
          : label;
    }
    return _selectedVariant != null
        ? (kIsWeb
              ? _selectedVariant!.label
              : '${_selectedVariant!.label} (preferred)')
        : _videoLabel(_selectedTrack.video);
  }

  String get selectedAudio {
    if (_isVideoPlayer) {
      final adapter = _session._adapter;
      if (adapter == null ||
          !adapter.supportsAudioTrackSelection ||
          _concreteAudioTracks.isEmpty) {
        return 'Unavailable';
      }
      final audio = _selectedTrack.audio;
      return audio.id == 'auto' || audio.id == 'no'
          ? 'Auto'
          : _audioTrackName(audio);
    }
    return _audioLabel(_selectedTrack.audio);
  }

  String get selectedSubtitle {
    if (_isVideoPlayer) {
      final subtitle = _selectedTrack.subtitle;
      if (subtitle.id != 'no' && subtitle.id != 'auto') {
        return _subtitleTrackName(subtitle);
      }
      return _hasMobileStandaloneSubtitles ? 'Off' : 'Unavailable';
    }
    return _subtitleLabel(_selectedTrack.subtitle);
  }

  bool get captionsAvailable => _isVideoPlayer
      ? _hasMobileStandaloneSubtitles
      : _availableSubtitleTracks.isNotEmpty ||
            _hlsSubtitleRenditions.any((rendition) => rendition.uri != null);
  bool get captionsEnabled => !_isSubtitleOptionSelected(SubtitleTrack.no());
  bool get subtitleLoading => _subtitleLoading;
  ui.Image? get switchFrame => _switchFrame;

  void _cancelLiveSubtitles() {
    _liveSubtitleGeneration++;
    _liveSubtitleTimer?.cancel();
    _liveSubtitleTimer = null;
  }

  void _setSubtitleLoading(bool loading) {
    if (_subtitleLoading == loading) return;
    _session._update(() => _subtitleLoading = loading);
  }

  Future<void> openQualityPicker() async {
    if (_qualityPickerOpen) return;
    _qualityPickerOpen = true;
    _cancelSegmentSwitch?.call();
    try {
      await _openQualityPicker();
    } finally {
      _qualityPickerOpen = false;
    }
  }

  /// Pause adaptive switching while an inline Quality menu is open.
  void setQualityPickerOpen(bool open) {
    _qualityPickerOpen = open;
    if (open) _cancelSegmentSwitch?.call();
  }

  Future<void> refreshTracksForMenu() async {
    final adapter = _session._adapter;
    final generation = _session._loadGeneration;
    if (adapter == null || !_isVideoPlayer) return;
    await adapter.refreshTracks();
    if (_session._current(generation, adapter)) {
      _session._update(() {});
    }
  }

  void notifyUnavailable(String message) => _session._notice(message);

  List<double> get speedMenuOptions => const [0.5, 1.0, 1.25, 1.5, 2.0];

  ({
    List<TrackMenuOption<Object?>> options,
    String? unavailableMessage,
    String? unavailableNotice,
  })
  get qualityMenuSnapshot {
    if (_isVideoPlayer) {
      final adapter = _session._adapter;
      if (adapter == null || !adapter.supportsVideoTrackSelection) {
        return (
          options: const [],
          unavailableMessage: 'Auto only on this device.',
          unavailableNotice:
              'Manual quality selection is unavailable on this device. Using automatic quality.',
        );
      }
      final options = _videoOptions;
      if (options.length <= 1) {
        return (
          options: const [],
          unavailableMessage: 'Auto only for this stream.',
          unavailableNotice:
              'Manual quality selection is unavailable for this stream. Using automatic quality.',
        );
      }
      return (
        options: [
          for (final t in options)
            TrackMenuOption<Object?>(
              value: t,
              label: t.id == 'auto'
                  ? 'Auto'
                  : (adapter.usesBitratePreferenceQuality
                        ? '${_videoTrackName(t)} (preferred)'
                        : _videoTrackName(t)),
              selected: t.id == _selectedTrack.video.id,
            ),
        ],
        unavailableMessage: null,
        unavailableNotice: null,
      );
    }

    final nativeOptions = _videoOptions;
    final useNative =
        !kIsWeb &&
        (_selectedVariant == null) &&
        (nativeOptions.length > 2 || _hlsVariants.isEmpty);
    if (useNative) {
      if (nativeOptions.length <= 1) {
        return (
          options: const [],
          unavailableMessage: 'No alternative qualities.',
          unavailableNotice: 'No alternative video qualities are available.',
        );
      }
      return (
        options: [
          for (final t in nativeOptions)
            TrackMenuOption<Object?>(
              value: t,
              label: _videoLabel(t),
              selected: t.id == _selectedTrack.video.id,
            ),
        ],
        unavailableMessage: null,
        unavailableNotice: null,
      );
    }
    if (_hlsVariants.isEmpty) {
      return (
        options: const [],
        unavailableMessage: 'No alternative qualities.',
        unavailableNotice: 'No alternative video qualities are available.',
      );
    }
    return (
      options: [
        TrackMenuOption<Object?>(
          value: const _QualityChoice(null),
          label: 'Auto',
          selected: _selectedVariant == null,
        ),
        for (final variant in _hlsVariants)
          TrackMenuOption<Object?>(
            value: _QualityChoice(variant),
            label: kIsWeb ? variant.label : '${variant.label} (preferred)',
            selected: variant.uri == _selectedVariant?.uri,
          ),
      ],
      unavailableMessage: null,
      unavailableNotice: null,
    );
  }

  ({
    List<TrackMenuOption<Object?>> options,
    String? unavailableMessage,
    String? unavailableNotice,
  })
  get audioMenuSnapshot {
    final adapter = _session._adapter;
    final unavailable =
        _isVideoPlayer &&
            (adapter == null ||
                !adapter.supportsAudioTrackSelection ||
                _concreteAudioTracks.isEmpty);
    if (unavailable) {
      return (
        options: const [],
        unavailableMessage: 'Not available for this stream.',
        unavailableNotice:
            'Audio track selection is unavailable for this stream.',
      );
    }
    final items = _isVideoPlayer
        ? [
            for (final track in _concreteAudioTracks)
              TrackMenuOption<Object?>(
                value: track,
                label: _audioTrackName(track),
                selected: track.id == _selectedTrack.audio.id,
              ),
          ]
        : [
            for (final track in _audioOptions)
              TrackMenuOption<Object?>(
                value: track,
                label: _audioLabel(track),
                selected: track.id == _selectedTrack.audio.id,
              ),
          ];
    return (
      options: items,
      unavailableMessage: null,
      unavailableNotice: null,
    );
  }

  ({
    List<TrackMenuOption<Object?>> options,
    String? unavailableMessage,
    String? unavailableNotice,
  })
  get subtitleMenuSnapshot {
    if (_isVideoPlayer && !_hasMobileStandaloneSubtitles) {
      return (
        options: const [],
        unavailableMessage: _hlsSubtitleRenditions.isNotEmpty
            ? 'Embedded HLS subtitles unavailable on mobile.'
            : 'Not available for this stream.',
        unavailableNotice: _hlsSubtitleRenditions.isNotEmpty
            ? 'Embedded HLS subtitle selection is unavailable on mobile playback.'
            : 'Subtitles are unavailable for this stream on mobile playback.',
      );
    }
    final subtitleSource = _isVideoPlayer
        ? buildSubtitleOptions(
            detectedTracks: const [],
            hlsRenditions: _hlsSubtitleRenditions,
          )
        : _subtitleOptions;
    return (
      options: [
        for (final track in subtitleSource)
          TrackMenuOption<Object?>(
            value: track,
            label: _subtitleLabel(track),
            selected: _isSubtitleOptionSelected(track),
          ),
      ],
      unavailableMessage: null,
      unavailableNotice: null,
    );
  }

  Future<bool> selectQualityOption(Object? value) async {
    if (value is _QualityChoice) {
      return _switchHlsVariant(value.variant);
    }
    if (value is VideoTrack) {
      return _selectVideoWithResult(value);
    }
    return false;
  }

  Future<bool> selectAudioOption(Object? value) async {
    if (value is! AudioTrack) return false;
    return _selectAudioWithResult(value);
  }

  Future<bool> selectSubtitleOption(Object? value) async {
    if (value is! SubtitleTrack) return false;
    return _selectSubtitleWithResult(value);
  }

  void _stopAdaptation() {
    _adaptationTimer?.cancel();
    _adaptationTimer = null;
    _cancelSegmentSwitch?.call();
    _cancelLiveSubtitles();
    _subtitleLoading = false;
    _segmentTimelines.clear();
    _adaptiveVariant = null;
    _clearQualityTransition();
  }

  void _beginQualityTransition({bool immediate = false}) {
    _qualityResumePosition = null;
    if (immediate) {
      _qualityBufferTimer?.cancel();
      _qualityBufferTimer = null;
      _session._update(() => _qualitySwitchBuffering = true);
      return;
    }
    if (_qualitySwitchBuffering || _qualityBufferTimer != null) return;
    // Fast switches can finish between frames and do not need a spinner.
    _qualityBufferTimer = Timer(const Duration(milliseconds: 400), () {
      _qualityBufferTimer = null;
      _session._update(() => _qualitySwitchBuffering = true);
    });
  }

  void _clearQualityTransition() {
    _qualityBufferTimer?.cancel();
    _qualityBufferTimer = null;
    _qualitySwitchBuffering = false;
    _qualityResumePosition = null;
    _switchFrame?.dispose();
    _switchFrame = null;
  }

  Future<ui.Image?> _captureSwitchFrame(PlaybackAdapter adapter) =>
      adapter.captureFrame();

  Future<void> _holdSwitchFrame(PlaybackAdapter adapter, int generation) async {
    if (_switchFrame != null || !adapter.supportsScreenshot) return;
    final frame = await _captureSwitchFrame(adapter);
    if (frame == null) return;
    if (!_session._current(generation, adapter)) {
      frame.dispose();
      return;
    }
    _session._update(() => _switchFrame = frame);
    // Paint the retained picture before asking the engine to change video.
    await WidgetsBinding.instance.endOfFrame.timeout(
      const Duration(milliseconds: 150),
      onTimeout: () {},
    );
  }

  Timer _startQualityDeadline(
    PlaybackAdapter adapter,
    int generation,
    _PlaybackSnapshot Function() snapshot, {
    Duration timeout = _reopenReadyTimeout,
  }) {
    _session._host._hostTimeoutTimer?.cancel();
    _session._host._cancelStall();
    final deadline = Timer(timeout, () {
      if (!_session._current(generation, adapter) || !_switchingQuality) return;
      _switchingQuality = false;
      _session._host._startupReady = false;
      _session._host._recovery = snapshot();
      _session._host._handleFailure(
        generation,
        reason: 'Quality change did not finish before its deadline',
      );
    });
    _session._host._hostTimeoutTimer = deadline;
    return deadline;
  }

  void _finishQualityTransition(
    PlaybackAdapter adapter,
    int generation,
    Duration before, {
    required bool changedVideo,
  }) {
    if (!_session._current(generation, adapter)) return;
    _session._update(() {
      _switchingQuality = false;
      if (changedVideo && _session._wantPlaying && !adapter.completed) {
        // A seek can report its target before a new frame is ready.
        final position = adapter.position;
        _qualityResumePosition = position > before ? position : before;
      } else {
        _clearQualityTransition();
      }
    });
    if (!_session._host._startupReady && _session._wantPlaying) {
      _session._host._startHostTimeout(generation);
    }
    _session._host._watchStall(generation);
    _session._scheduleAutoHide();
  }

  bool _canAdapt(PlaybackAdapter adapter, int generation) =>
      _session._current(generation, adapter) &&
      adapter.supportsQualityAdaptation &&
      _session._timeline == HlsTimeline.vod &&
      _session._host._startupReady &&
      _session._wantPlaying &&
      !_session._loading &&
      !adapter.completed &&
      !_session._seek._isSeekDragging &&
      _session._seek._pendingSeek == null &&
      _session._seek._inFlightSeek == null &&
      !_qualityPickerOpen &&
      !_switchingQuality &&
      _selectedVariant == null &&
      adapter.selectedTrack.video.id == 'auto';

  Map<int, HlsVariant> get _adaptiveVariants {
    final variants = <int, HlsVariant>{};
    for (final variant in _hlsVariants) {
      final bitrate = variant.bandwidth;
      if (bitrate != null && bitrate > 0 && bitrate <= 2147483647) {
        variants.putIfAbsent(bitrate, () => variant);
      }
    }
    return {
      for (final bitrate in variants.keys.toList()..sort())
        bitrate: variants[bitrate]!,
    };
  }

  void _startAdaptation(int generation) {
    final adapter = _session._adapter;
    final player = _session._mediaKitPlayer;
    if (!_session.widget.config.enableAdaptiveBitrate ||
        _adaptationTimer != null ||
        adapter == null ||
        player == null ||
        !adapter.supportsQualityAdaptation) {
      return;
    }
    final variants = _adaptiveVariants;
    if (variants.length < 2) return;

    final adaptation = HlsAdaptation(variants.keys.toList());
    final clock = Stopwatch()..start();
    var sampling = false;
    Duration? previousPosition;
    _adaptationTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (sampling) return;
      if (!_canAdapt(adapter, generation)) {
        adaptation.resetSamples();
        previousPosition = null;
        return;
      }
      sampling = true;
      try {
        final active = await _readActiveBitrate(player);
        final cache = await readNativePlayerProperty(
          player,
          'demuxer-cache-state',
        );
        if (!_canAdapt(adapter, generation) || active == null) {
          adaptation.resetSamples();
          previousPosition = null;
          return;
        }
        final stats = cache.isEmpty ? null : jsonDecode(cache);
        final buffer = stats is Map ? stats['cache-duration'] : null;
        final position = player.state.position;
        final stalled = previousPosition == position;
        previousPosition = position;
        final next = adaptation.sample(
          activeBitrate: active,
          elapsed: clock.elapsed,
          bufferedSeconds: buffer is num
              ? buffer.toDouble() / player.state.rate
              : null,
          buffering: player.state.buffering || stalled,
          endOfStream:
              stats is Map &&
              stats['eof'] == true &&
              player.state.duration - position < const Duration(seconds: 2),
        );
        if (next == null) return;

        final seekable = await readNativePlayerProperty(player, 'seekable');
        final partial = await readNativePlayerProperty(
          player,
          'partially-seekable',
        );
        if (seekable != 'yes' ||
            partial == 'yes' ||
            !_canAdapt(adapter, generation)) {
          return;
        }
        final from = variants[active]!;
        final target = variants[next]!;
        // A stalled segment may never finish. Recover immediately in that
        // case, but schedule normal changes at a future aligned segment.
        final emergency = next < active && (player.state.buffering || stalled);
        final success = emergency
            ? await _switchHlsVariant(target, adaptiveFrom: from)
            : await _switchAtNextSegment(
                adapter,
                player,
                generation,
                from,
                target,
              );
        if (success == null) return;
        adaptation.switched(
          clock.elapsed,
          from: active,
          to: next,
          success: success,
        );
        previousPosition = null;
      } on Object {
        // Cache and track properties can be missing during a native transition.
        adaptation.resetSamples();
        previousPosition = null;
      } finally {
        sampling = false;
      }
    });
  }

  Future<List<Duration>?> _segmentTimeline(Uri uri) {
    return _segmentTimelines.putIfAbsent(uri, () async {
      try {
        final manifest = await const HlsManifestService().fetchResolved(
          uri,
          _session.widget.streamSource.headersFor,
          fetcher: _session.widget.manifestFetcher,
        );
        return manifest == null ? null : parseHlsSegmentTimeline(manifest.body);
      } on Object {
        return null;
      }
    });
  }

  Future<bool?> _switchAtNextSegment(
    PlaybackAdapter adapter,
    Player player,
    int generation,
    HlsVariant from,
    HlsVariant target,
  ) async {
    final timelines = await Future.wait([
      _segmentTimeline(from.uri),
      _segmentTimeline(target.uri),
    ]).timeout(const Duration(seconds: 3), onTimeout: () => [null, null]);
    final current = timelines.first;
    final next = timelines.last;
    if (current == null || next == null || !_canAdapt(adapter, generation)) {
      return null;
    }
    final point = nextHlsSwitchPoint(current, next, player.state.position);
    if (point == null || !await _waitForSegment(player, point)) return null;

    bool? changed;
    await _session._enqueue(() async {
      if (!_canAdapt(adapter, generation) ||
          player.state.buffering ||
          player.state.position < point.at ||
          player.state.position >= point.end) {
        return;
      }
      _switchingQuality = true;
      final before = _session._snapshot();
      final deadline = _startQualityDeadline(
        adapter,
        generation,
        () => before,
        timeout: const Duration(seconds: 8),
      );
      try {
        changed = await _selectAdaptiveTracks(
          adapter,
          player,
          generation,
          from,
          target,
          point,
        );
      } finally {
        deadline.cancel();
        _finishQualityTransition(
          adapter,
          generation,
          before.position,
          changedVideo: changed != null,
        );
      }
    });
    if (changed == true && _session._current(generation, adapter)) {
      unawaited(_refreshAutoTrackIds(generation));
    }
    return changed;
  }

  Future<bool> _waitForSegment(Player player, HlsSwitchPoint point) async {
    final reached = Completer<bool>();
    void finish(bool success) {
      if (!reached.isCompleted) reached.complete(success);
    }

    void cancel() => finish(false);
    _cancelSegmentSwitch = cancel;
    final positions = player.stream.position.listen((position) {
      if (position >= point.at) finish(position < point.end);
    });
    final buffering = player.stream.buffering.listen((value) {
      if (value) cancel();
    });
    final playing = player.stream.playing.listen((value) {
      if (!value) cancel();
    });
    var position = player.state.position;
    final progress = Timer.periodic(const Duration(seconds: 2), (_) {
      final current = player.state.position;
      if (current == position) cancel();
      position = current;
    });
    final remaining = (point.at - player.state.position).inMilliseconds;
    final wait = Duration(
      milliseconds: (remaining / player.state.rate + 2000).round().clamp(
        2000,
        20000,
      ),
    );
    try {
      return await reached.future.timeout(wait, onTimeout: () => false);
    } finally {
      if (identical(_cancelSegmentSwitch, cancel)) _cancelSegmentSwitch = null;
      progress.cancel();
      await positions.cancel();
      await buffering.cancel();
      await playing.cancel();
    }
  }

  Future<bool?> _selectAdaptiveTracks(
    PlaybackAdapter adapter,
    Player player,
    int generation,
    HlsVariant from,
    HlsVariant target,
    HlsSwitchPoint point,
  ) async {
    final raw = await readNativePlayerProperty(player, 'track-list');
    if (!_session._current(generation, adapter) || raw.isEmpty) return null;
    final tracks = jsonDecode(raw);
    if (tracks is! List) return null;
    final video = tracks.whereType<Map<String, dynamic>>().where(
      (track) => track['type'] == 'video' && track['image'] != true,
    );
    final oldVideo = _unique(video.where((track) => track['selected'] == true));
    final newVideo = _unique(
      video.where((track) => track['hls-bitrate'] == target.bandwidth),
    );
    if (oldVideo?['hls-bitrate'] != from.bandwidth ||
        oldVideo?['id'] is! int ||
        newVideo?['id'] is! int ||
        newVideo?['codec'] != oldVideo?['codec']) {
      return null;
    }
    final audio = tracks.whereType<Map<String, dynamic>>().where(
      (track) => track['type'] == 'audio',
    );
    final oldAudio = _unique(audio.where((track) => track['selected'] == true));
    Map<String, dynamic>? newAudio;
    if (audio.length > 1 && oldAudio?['hls-bitrate'] == from.bandwidth) {
      if (player.state.track.audio.id != 'auto') return null;
      newAudio = _unique(
        audio.where(
          (track) =>
              track['hls-bitrate'] == target.bandwidth &&
              track['lang'] == oldAudio?['lang'] &&
              track['codec'] == oldAudio?['codec'],
        ),
      );
      if (oldAudio?['id'] is! int || newAudio?['id'] is! int) return null;
    }
    if (player.state.position >= point.end) return null;

    _beginQualityTransition();
    try {
      await setNativePlayerProperty(player, 'vid', '${newVideo!['id']}');
      if (!_session._current(generation, adapter)) return null;
      if (newAudio != null) {
        await setNativePlayerProperty(player, 'aid', '${newAudio['id']}');
      }
      if (await _readActiveBitrate(player) != target.bandwidth ||
          (newAudio != null &&
              await readNativePlayerProperty(
                    player,
                    'current-tracks/audio/id',
                  ) !=
                  '${newAudio['id']}')) {
        throw StateError('The engine did not select the adaptive tracks');
      }
      if (!_session._current(generation, adapter)) return null;
      await _setBitratePreference(player, target);
      if (!_session._current(generation, adapter)) return null;
      _adaptiveVariant = target;
      return true;
    } on Object {
      if (_session._current(generation, adapter)) {
        await setNativePlayerProperty(player, 'vid', '${oldVideo!['id']}');
        if (newAudio != null) {
          await setNativePlayerProperty(player, 'aid', '${oldAudio!['id']}');
        }
      }
      return false;
    }
  }

  Future<int?> _readActiveBitrate(Player player) async {
    final value = await readNativePlayerProperty(
      player,
      'current-tracks/video/hls-bitrate',
    );
    return int.tryParse(value.trim());
  }

  Future<void> openAudioPicker() async {
    if (_isVideoPlayer) {
      final adapter = _session._adapter;
      final generation = _session._loadGeneration;
      if (adapter == null) return;
      await adapter.refreshTracks();
      if (!_session._current(generation, adapter)) return;
      if (!adapter.supportsAudioTrackSelection ||
          _concreteAudioTracks.isEmpty) {
        _session._notice('Audio track selection is unavailable for this stream.');
        return;
      }
      await _openTrackPicker<AudioTrack>(
        title: 'Audio',
        options: _concreteAudioTracks,
        labelOf: _audioTrackName,
        isSelected: (t) => t.id == _selectedTrack.audio.id,
        onSelected: _selectAudio,
      );
      return;
    }
    await _openTrackPicker<AudioTrack>(
      title: 'Audio',
      options: _audioOptions,
      labelOf: _audioLabel,
      isSelected: (t) => t.id == _selectedTrack.audio.id,
      onSelected: _selectAudio,
    );
  }

  Future<void> openSubtitlePicker() async {
    if (_isVideoPlayer && !_hasMobileStandaloneSubtitles) {
      _session._notice(
        _hlsSubtitleRenditions.isNotEmpty
            ? 'Embedded HLS subtitle selection is unavailable on mobile playback.'
            : 'Subtitles are unavailable for this stream on mobile playback.',
      );
      return;
    }
    await _openTrackPicker<SubtitleTrack>(
      title: 'Subtitles',
      options: _isVideoPlayer
          ? buildSubtitleOptions(
              detectedTracks: const [],
              hlsRenditions: _hlsSubtitleRenditions,
            )
          : _subtitleOptions,
      labelOf: _subtitleLabel,
      isSelected: _isSubtitleOptionSelected,
      onSelected: _selectSubtitle,
    );
  }

  Future<void> toggleCaptions() async {
    final sourceOptions = _isVideoPlayer
        ? buildSubtitleOptions(
            detectedTracks: const [],
            hlsRenditions: _hlsSubtitleRenditions,
          )
        : _subtitleOptions;
    final options = sourceOptions.where((track) => track.id != 'no');
    if (captionsEnabled) {
      _preferredCaption =
          options.where(_isSubtitleOptionSelected).firstOrNull ??
          _preferredCaption;
      await _selectSubtitle(SubtitleTrack.no());
      return;
    }
    final preferred = _preferredCaption;
    final next = preferred == null
        ? options.firstOrNull
        : options.where((track) => track.id == preferred.id).firstOrNull ??
              options.firstOrNull;
    if (next != null) await _selectSubtitle(next);
  }

  Future<void> openAudioSubtitlesPicker() async {
    final adapter = _session._adapter;
    final generation = _session._loadGeneration;
    if (adapter == null || _switchingQuality) return;
    _session._hideTimer?.cancel();

    final dialogContext = _session.context;
    if (_isVideoPlayer) {
      await adapter.refreshTracks();
      if (!_session._current(generation, adapter) || !dialogContext.mounted) {
        return;
      }
    }

    final audioUnavailable =
        _isVideoPlayer &&
            (!adapter.supportsAudioTrackSelection ||
                _concreteAudioTracks.isEmpty)
        ? 'Not available for this stream.'
        : null;
    final audioItems = _isVideoPlayer
        ? [
            for (final track in _concreteAudioTracks)
              TrackMenuOption<AudioTrack>(
                value: track,
                label: _audioTrackName(track),
                selected: track.id == _selectedTrack.audio.id,
              ),
          ]
        : [
            for (final track in _audioOptions)
              TrackMenuOption<AudioTrack>(
                value: track,
                label: _audioLabel(track),
                selected: track.id == _selectedTrack.audio.id,
              ),
          ];

    final subtitleUnavailable =
        _isVideoPlayer && !_hasMobileStandaloneSubtitles
        ? (_hlsSubtitleRenditions.isNotEmpty
              ? 'Embedded HLS subtitles unavailable on mobile.'
              : 'Not available for this stream.')
        : null;
    final subtitleSource = _isVideoPlayer
        ? buildSubtitleOptions(
            detectedTracks: const [],
            hlsRenditions: _hlsSubtitleRenditions,
          )
        : _subtitleOptions;
    final subtitleItems = [
      for (final track in subtitleSource)
        TrackMenuOption<SubtitleTrack>(
          value: track,
          label: _subtitleLabel(track),
          selected: _isSubtitleOptionSelected(track),
        ),
    ];

    await TrackPicker.showAudioSubtitles<AudioTrack, SubtitleTrack>(
      context: dialogContext,
      accentColor: _session.widget.config.accentColor,
      isMobile: _session._isMobilePlatform,
      audioOptions: audioItems,
      audioUnavailableMessage: audioUnavailable,
      onSelectAudio: _selectAudio,
      onAudioUnavailable: () => _session._notice(
        'Audio track selection is unavailable for this stream.',
      ),
      subtitleOptions: subtitleItems,
      subtitleUnavailableMessage: subtitleUnavailable,
      onSelectSubtitle: _selectSubtitle,
      onSubtitleUnavailable: () => _session._notice(
        _hlsSubtitleRenditions.isNotEmpty
            ? 'Embedded HLS subtitle selection is unavailable on mobile playback.'
            : 'Subtitles are unavailable for this stream on mobile playback.',
      ),
    );
    if (_session._current(generation, adapter)) _session._scheduleAutoHide();
  }

  Future<void> openSpeedPicker() async {
    if (_switchingQuality) return;
    final generation = _session._loadGeneration;
    final adapter = _session._adapter;
    _session._hideTimer?.cancel();
    final choice = await TrackPicker.showSpeed(
      context: _session.context,
      accentColor: _session.widget.config.accentColor,
      options: const [0.5, 1, 1.25, 1.5, 2],
      currentRate: _session.rate,
    );
    if (!_session._current(generation, adapter)) return;
    if (choice != null) await _session.selectRate(choice);
    if (_session._current(generation, adapter)) _session._scheduleAutoHide();
  }

  Future<void> _refreshAutoTrackIds(int generation) async {
    final lookupGeneration = ++_autoTrackLookupGeneration;
    final adapter = _session._adapter;
    final player = _session._mediaKitPlayer;
    if (adapter == null ||
        player == null ||
        !adapter.isNativeMediaKit ||
        (!_session._host._startupReady &&
            !_session._host._startupMediaDiscovered)) {
      return;
    }
    // Run read-only track probes off the command queue so play/pause/seek
    // never stall behind native property lookups.
    if (!_session._current(generation, adapter) ||
        lookupGeneration != _autoTrackLookupGeneration) {
      return;
    }
    try {
      final ids = await Future.wait([
        readNativePlayerProperty(player, 'current-tracks/video/id'),
        readNativePlayerProperty(player, 'current-tracks/audio/id'),
        readNativePlayerProperty(player, 'current-tracks/sub/id'),
      ]);
      if (!_session._current(generation, adapter) ||
          lookupGeneration != _autoTrackLookupGeneration) {
        return;
      }
      final nextVideoId = ids[0].trim();
      final nextAudioId = ids[1].trim();
      final nextSubtitleId = ids[2].trim();
      if (_autoVideoTrackId != nextVideoId ||
          _autoAudioTrackId != nextAudioId ||
          _autoSubtitleTrackId != nextSubtitleId) {
        _session._update(() {
          _autoVideoTrackId = nextVideoId;
          _autoAudioTrackId = nextAudioId;
          _autoSubtitleTrackId = nextSubtitleId;
        });
      }
    } on Object {
      // A stale lookup may complete after the underlying player is disposed.
    }
  }

  // A newly emitted list is authoritative, even if shorter than its predecessor.
  Tracks get _currentTracks => _hasTracksEvent
      ? _tracks
      : (_session._adapter?.tracks ?? const Tracks());

  List<VideoTrack> get _videoOptions {
    final concrete = _concreteVideoTracks
      ..sort((a, b) {
        final h = (b.h ?? 0).compareTo(a.h ?? 0);
        return h != 0 ? h : (b.bitrate ?? 0).compareTo(a.bitrate ?? 0);
      });
    return [VideoTrack.auto(), ...concrete];
  }

  List<AudioTrack> get _audioOptions => [
    AudioTrack.auto(),
    ..._concreteAudioTracks,
  ];

  List<SubtitleTrack> get _subtitleOptions => buildSubtitleOptions(
    detectedTracks: _availableSubtitleTracks,
    hlsRenditions: _hlsSubtitleRenditions
        .where(
          (r) => !_availableSubtitleTracks.any(
            (t) => t.id == _externalSubtitleIds[r.uri?.toString()],
          ),
        )
        .toList(),
  );

  List<SubtitleTrack> get _availableSubtitleTracks => {
    for (final track in _currentTracks.subtitle)
      if (track.id != 'auto' && track.id != 'no') track.id: track,
  }.values.toList();

  String _videoLabel(VideoTrack track) {
    if (track.id == 'auto') {
      final activeTrack = _concreteVideoTracks.where(
        (item) => item.id == _autoVideoTrackId,
      );
      return activeTrack.isEmpty
          ? 'Auto'
          : 'Auto (${_videoTrackName(activeTrack.first)})';
    }
    return _videoTrackName(track);
  }

  String _videoTrackName(VideoTrack track) {
    if (track.h != null && track.h! > 0) {
      final hasDuplicateHeight =
          _concreteVideoTracks.where((t) => t.h == track.h).length > 1;
      if (hasDuplicateHeight && track.bitrate != null && track.bitrate! > 0) {
        final mbps = (track.bitrate! / 1000000).toStringAsFixed(1);
        return '${track.h}p · $mbps Mbps';
      }
      return '${track.h}p';
    }
    if (track.title?.isNotEmpty == true) return track.title!;
    if (track.bitrate != null && track.bitrate! > 0) {
      return '${(track.bitrate! / 1000000).toStringAsFixed(1)} Mbps';
    }
    return track.id;
  }

  List<VideoTrack> get _concreteVideoTracks => {
    for (final track in _currentTracks.video)
      if (track.id != 'auto' &&
          track.id != 'no' &&
          track.image != true &&
          track.albumart != true)
        track.id: track,
  }.values.toList();

  // Select tracks by semantic metadata after a reopen rather than reusing
  // numeric IDs that can point to a different language in the new file.
  String _normalized(String? value) => value?.trim().toLowerCase() ?? '';

  T? _unique<T>(Iterable<T> values) {
    final list = values.toList();
    return list.length == 1 ? list.single : null;
  }

  AudioTrack? _matchAudio(AudioTrack previous, List<AudioTrack> available) {
    if (previous.id == 'auto' || previous.id == 'no') return previous;
    final candidates = available.where((t) {
      if (t.id == 'auto' || t.id == 'no') return false;
      if (previous.uri) return t.uri && t.id == previous.id;
      if (_normalized(previous.language).isNotEmpty &&
          _normalized(t.language) != _normalized(previous.language)) {
        return false;
      }
      if (previous.channelscount != null &&
          t.channelscount != null &&
          previous.channelscount != t.channelscount) {
        return false;
      }
      return _normalized(previous.language).isNotEmpty ||
          _normalized(previous.title).isNotEmpty;
    }).toList();
    final title = _normalized(previous.title);
    if (title.isNotEmpty) {
      final sameTitle = _unique(
        candidates.where((t) => _normalized(t.title) == title),
      );
      if (sameTitle != null) return sameTitle;
      // Do not guess between similarly named or same-language tracks.
      if (_normalized(previous.language).isEmpty ||
          candidates.any((t) => _normalized(t.title).isNotEmpty)) {
        return null;
      }
    }
    return _unique(candidates);
  }

  SubtitleTrack? _matchSubtitle(
    SubtitleTrack previous,
    List<SubtitleTrack> available,
  ) {
    if (previous.id == 'auto' || previous.id == 'no') return previous;
    final candidates = available.where((t) {
      if (t.id == 'auto' || t.id == 'no') return false;
      if (previous.uri) return t.uri && t.id == previous.id;
      return _normalized(previous.language).isNotEmpty &&
          _normalized(t.language) == _normalized(previous.language);
    }).toList();
    final title = _normalized(previous.title);
    if (title.isNotEmpty) {
      final named = _unique(
        available.where(
          (t) =>
              t.id != 'auto' &&
              t.id != 'no' &&
              _normalized(t.title) == title &&
              (_normalized(previous.language).isEmpty ||
                  _normalized(t.language) == _normalized(previous.language)),
        ),
      );
      if (named != null) return named;
      // A named forced/SDH subtitle should not silently swap to another kind.
      return null;
    }
    return _unique(candidates);
  }

  Future<void> _restoreTracks(
    PlaybackAdapter adapter,
    _PlaybackSnapshot snapshot,
    int generation, {
    bool restoreVideo = false,
  }) async {
    if (kIsWeb || !_session._current(generation, adapter)) return;
    final tracks = _currentTracks;
    final isVideoPlayer = adapter.kind == PlaybackBackendKind.videoPlayer;
    if (isVideoPlayer) {
      if (adapter.supportsAudioTrackSelection) {
        final audio = _matchAudio(snapshot.track.audio, tracks.audio);
        if (audio != null && audio.id != 'auto' && audio.id != 'no') {
          await adapter.selectAudioTrack(audio);
        }
      }
      if (!_session._current(generation, adapter)) return;
      if (snapshot.track.subtitle.uri || snapshot.track.subtitle.data) {
        try {
          await _applySubtitle(adapter, snapshot.track.subtitle);
        } on Object {
          if (_session._current(generation, adapter)) {
            _session._notice(
              'Some previous tracks are unavailable on this stream.',
            );
          }
        }
      }
      return;
    }
    final audio = _matchAudio(snapshot.track.audio, tracks.audio);
    final subtitle = _matchSubtitle(snapshot.track.subtitle, tracks.subtitle);
    bool unavailable = false;
    if (restoreVideo && snapshot.track.video.id != 'auto') {
      final expected = snapshot.track.video;
      final video = _unique(
        tracks.video.where(
          (t) =>
              t.id != 'auto' &&
              t.id != 'no' &&
              expected.h != null &&
              t.h == expected.h &&
              (expected.bitrate == null || t.bitrate == expected.bitrate),
        ),
      );
      if (video != null) {
        await adapter.selectVideoTrack(video);
      } else {
        unavailable = true;
      }
    }
    if (!_session._current(generation, adapter)) return;
    if (audio != null) {
      await adapter.selectAudioTrack(audio);
    } else {
      await adapter.selectAudioTrack(AudioTrack.auto());
      unavailable = true;
    }
    if (!_session._current(generation, adapter)) return;
    if (subtitle != null) {
      await adapter.setSubtitleTrack(subtitle);
    } else if (snapshot.track.subtitle.uri || snapshot.track.subtitle.data) {
      await _applySubtitle(adapter, snapshot.track.subtitle);
    } else {
      await adapter.setSubtitleTrack(SubtitleTrack.no());
      unavailable = true;
    }
    if (_session._current(generation, adapter) && unavailable) {
      _session._notice('Some previous tracks are unavailable on this stream.');
    }
  }

  Future<void> _openAtSnapshot(
    PlaybackAdapter adapter,
    Uri uri,
    _PlaybackSnapshot snapshot,
    int generation, {
    bool restoreVideo = true,
    Future<void>? timelineReady,
  }) async {
    // Install listeners before open: native open() returns before demuxing.
    // New generation/disposal cancels this wait immediately.
    final ready = Completer<bool>();
    var opened = false;
    var duration = Duration.zero;
    var tracks = const Tracks();
    final isVideoPlayer = adapter.kind == PlaybackBackendKind.videoPlayer;
    void check() {
      if (!opened || ready.isCompleted) return;
      if (!_session._current(generation, adapter)) {
        ready.complete(false);
        return;
      }
      final hasVideo = tracks.video.any((t) => t.id != 'auto' && t.id != 'no');
      if (snapshot.timeline == HlsTimeline.vod &&
          _session._timeline == HlsTimeline.vod &&
          snapshot.position > Duration.zero &&
          duration <= Duration.zero) {
        return;
      }
      if (hasVideo ||
          (kIsWeb && duration > Duration.zero) ||
          (isVideoPlayer && duration > Duration.zero) ||
          adapter.videoWidth != null) {
        ready.complete(true);
      }
    }

    void cancel() {
      if (!ready.isCompleted) ready.complete(false);
    }

    _cancelReadyWait = cancel;
    final durationSub = adapter.durationStream.listen((value) {
      duration = value;
      check();
    });
    final tracksSub = adapter.tracksStream.listen((value) {
      tracks = value;
      check();
    });
    try {
      _externalSubtitleIds.clear();
      _hasTracksEvent = false;
      _tracks = const Tracks();
      await adapter.open(
        uri,
        headers: _session.widget.streamSource.headersFor(uri),
        play: false,
      );
      if (!_session._current(generation, adapter)) return;
      if (timelineReady != null && _session._timeline == HlsTimeline.unknown) {
        // Keep the backup paused until its timeline is known. Source
        // invalidation also releases this wait through the readiness completer.
        await Future.any<void>([timelineReady, ready.future.then((_) {})]);
        if (!_session._current(generation, adapter)) return;
      }
      opened = true;
      if (duration <= Duration.zero) duration = adapter.duration;
      if (!tracks.video.any((t) => t.id != 'auto' && t.id != 'no')) {
        tracks = adapter.tracks;
      }
      check();
      if (!await ready.future.timeout(
        _reopenReadyTimeout,
        onTimeout: () => false,
      )) {
        if (!_session._current(generation, adapter)) return;
        throw StateError('Media did not become ready');
      }
      if (!_session._current(generation, adapter)) return;
      await _restoreTracks(
        adapter,
        snapshot,
        generation,
        restoreVideo: restoreVideo,
      );
      if (!_session._current(generation, adapter)) return;
      await adapter.setRate(snapshot.rate);
      if (!_session._current(generation, adapter)) return;
      await adapter.setVolume(_session._muted ? 0 : _session._volume);
      if (!_session._current(generation, adapter)) return;
      final restorePosition =
          snapshot.timeline == HlsTimeline.vod &&
          _session._timeline == HlsTimeline.vod &&
          snapshot.position > Duration.zero &&
          duration > Duration.zero;
      final canSeek = restorePosition && await adapter.isFullySeekable();
      if (!_session._current(generation, adapter)) return;
      if (canSeek) {
        await adapter.seek(
          snapshot.position > duration ? duration : snapshot.position,
        );
      }
      if (!_session._current(generation, adapter)) return;
      if (snapshot.playing) await adapter.play();
    } finally {
      if (identical(_cancelReadyWait, cancel)) _cancelReadyWait = null;
      await durationSub.cancel();
      await tracksSub.cancel();
    }
  }

  Future<void> _setBitratePreference(Player player, HlsVariant? variant) async {
    final bitrate = variant?.bandwidth;
    if (variant != null &&
        (bitrate == null || bitrate <= 0 || bitrate > 2147483647)) {
      throw StateError('Variant has no supported bandwidth');
    }
    final value =
        bitrate?.toString() ??
        (_session.widget.config.enableAdaptiveBitrate ? 'max' : 'min');
    await setNativePlayerProperty(player, 'options/hls-bitrate', value);
    final actual = await readNativePlayerProperty(
      player,
      'options/hls-bitrate',
    );
    if (actual.trim() != value) {
      throw StateError('HLS bitrate option unavailable');
    }
  }

  Future<void> _setBitrate(Player player, HlsVariant? variant) async {
    await _setBitratePreference(player, variant);
    await setNativePlayerProperty(player, 'vid', 'auto');
  }

  Future<bool> _switchHlsVariant(
    HlsVariant? variant, {
    HlsVariant? adaptiveFrom,
  }) async {
    final adaptive = adaptiveFrom != null;
    final adapter = _session._adapter;
    final player = _session._mediaKitPlayer;
    final master = _session._activeUri;
    final generation = _session._loadGeneration;
    if (adapter == null ||
        player == null ||
        master == null ||
        _switchingQuality ||
        (!adaptive &&
            variant?.uri == _selectedVariant?.uri &&
            (variant != null || _selectedTrack.video.id == 'auto'))) {
      return false;
    }
    if (kIsWeb && _separateRenditions) {
      _session._notice(
        'Changing the playlist directly would lose separate audio or subtitles on web.',
      );
      return false;
    }
    if (!kIsWeb && variant != null && (variant.bandwidth ?? 0) <= 0) {
      _session._notice('This quality has no usable bandwidth metadata.');
      return false;
    }
    // Mark synchronously, before the first await, to prevent duplicate switches.
    _switchingQuality = true;
    var before = _session._snapshot();
    final deadline = _startQualityDeadline(adapter, generation, () => before);
    final previous = adaptiveFrom ?? _selectedVariant ?? _adaptiveVariant;
    var changed = false;
    _beginQualityTransition(immediate: !adaptive);
    await _session._enqueue(() async {
      if (!_session._current(generation, adapter)) return;
      bool reopened = false;
      try {
        await _holdSwitchFrame(adapter, generation);
        if (!_session._current(generation, adapter)) return;
        before = _session._snapshot();
        if (!kIsWeb) await _setBitrate(player, variant);
        if (!_session._current(generation, adapter)) return;
        reopened = true;
        // On native, always reopen the master. mpv's bitrate preference chooses
        // a default rendition without dropping the master audio/subtitle groups.
        final target = kIsWeb ? (variant?.uri ?? master) : master;
        await _openAtSnapshot(
          adapter,
          target,
          before,
          generation,
          restoreVideo: false,
        );
        if (!_session._current(generation, adapter)) return;
        if (adaptive &&
            await _readActiveBitrate(player) != variant?.bandwidth) {
          throw StateError('Native player did not select the adaptive bitrate');
        }
        if (!_session._current(generation, adapter)) return;
        _session._update(() {
          _adaptiveVariant = adaptive ? variant : null;
          if (!adaptive) _selectedVariant = variant;
        });
        changed = true;
        _session._host._ready(generation);
      } on Object {
        if (!_session._current(generation, adapter)) return;
        if (!reopened) {
          // No media was changed; do not interrupt healthy playback.
          if (!adaptive) {
            _session._notice(
              'This playback engine cannot select that quality safely.',
            );
          }
        } else {
          try {
            if (!kIsWeb) await _setBitrate(player, previous);
            if (!_session._current(generation, adapter)) return;
            await _openAtSnapshot(
              adapter,
              kIsWeb ? (previous?.uri ?? master) : master,
              before,
              generation,
              restoreVideo: true,
            );
            if (!_session._current(generation, adapter)) return;
            _session._host._ready(generation);
            if (!adaptive) {
              _session._notice(
                'Quality change failed. Previous playback restored.',
              );
            }
          } on Object {
            if (!_session._current(generation, adapter)) return;
            _switchingQuality = false;
            _session._host._startupReady = false;
            _session._host._startupMediaDiscovered = false;
            _session._host._recovery = before;
            _session._host._handleFailure(
              generation,
              reason: 'Quality switch and rollback failed',
            );
          }
        }
      } finally {
        deadline.cancel();
        _finishQualityTransition(
          adapter,
          generation,
          before.position,
          changedVideo: reopened,
        );
      }
    });
    return changed;
  }

  Future<void> _selectVideo(VideoTrack track) async {
    await _selectVideoWithResult(track);
  }

  Future<bool> _selectVideoWithResult(VideoTrack track) =>
      _session._commandWithResult((adapter) async {
        final generation = _session._loadGeneration;
        if (!_videoOptions.any((t) => t.id == track.id)) {
          throw StateError('Video track no longer available');
        }
        if (track.id == _selectedTrack.video.id && track.id != 'auto') {
          return true;
        }
        if (adapter.kind == PlaybackBackendKind.videoPlayer) {
          if (adapter.usesBitratePreferenceQuality &&
              track.id != 'auto' &&
              (track.bitrate == null || track.bitrate! <= 0)) {
            throw UnsupportedError(
              'This quality cannot be selected because it has no bitrate metadata.',
            );
          }
          final changed = await adapter.selectVideoTrack(track);
          if (!_session._current(generation, adapter)) return false;
          if (!changed) {
            _session._notice('Could not select that video quality.');
            return false;
          }
          _session._update(() => _selectedVariant = null);
          return true;
        }
        _switchingQuality = true;
        var before = _session._snapshot();
        final deadline = _startQualityDeadline(
          adapter,
          generation,
          () => before,
        );
        var changed = false;
        _beginQualityTransition(immediate: true);
        try {
          await _holdSwitchFrame(adapter, generation);
          if (!_session._current(generation, adapter)) return false;
          before = _session._snapshot();
          await adapter.selectVideoTrack(track);
          if (_session._current(generation, adapter)) {
            changed = true;
            _session._update(() => _selectedVariant = null);
          }
        } finally {
          deadline.cancel();
          _finishQualityTransition(
            adapter,
            generation,
            before.position,
            changedVideo: changed,
          );
        }
        return changed;
      }, 'Could not select that video quality.');

  Future<void> _openQualityPicker() async {
    if (_isVideoPlayer) {
      final adapter = _session._adapter;
      final generation = _session._loadGeneration;
      if (adapter == null) return;
      await adapter.refreshTracks();
      if (!_session._current(generation, adapter)) return;
      if (!adapter.supportsVideoTrackSelection) {
        _session._notice(
          'Manual quality selection is unavailable on this device. Using automatic quality.',
        );
        return;
      }
      final options = _videoOptions;
      if (options.length <= 1) {
        _session._notice(
          'Manual quality selection is unavailable for this stream. Using automatic quality.',
        );
        return;
      }
      await _openTrackPicker<VideoTrack>(
        title: 'Video quality',
        options: options,
        labelOf: (t) {
          if (t.id == 'auto') return 'Auto';
          final name = _videoTrackName(t);
          return adapter.usesBitratePreferenceQuality
              ? '$name (preferred)'
              : name;
        },
        isSelected: (t) => t.id == _selectedTrack.video.id,
        onSelected: _selectVideo,
      );
      return;
    }
    final nativeOptions = _videoOptions;
    final useNative =
        !kIsWeb &&
        (_selectedVariant == null) &&
        (nativeOptions.length > 2 || _hlsVariants.isEmpty);
    if (useNative) {
      await _openTrackPicker<VideoTrack>(
        title: 'Video quality',
        options: nativeOptions,
        labelOf: _videoLabel,
        isSelected: (t) => t.id == _selectedTrack.video.id,
        onSelected: _selectVideo,
      );
      return;
    }
    if (_hlsVariants.isEmpty) {
      _session._notice('No alternative video qualities are available.');
      return;
    }
    final options = <_QualityChoice>[
      const _QualityChoice(null),
      for (final variant in _hlsVariants) _QualityChoice(variant),
    ];
    await _openTrackPicker<_QualityChoice>(
      title: 'Video quality',
      options: options,
      labelOf: (choice) => choice.variant == null
          ? 'Auto'
          : (kIsWeb
                ? choice.variant!.label
                : '${choice.variant!.label} (preferred)'),
      isSelected: (choice) => choice.variant?.uri == _selectedVariant?.uri,
      onSelected: (choice) => _switchHlsVariant(choice.variant),
    );
  }

  Future<void> _selectAudio(AudioTrack track) async {
    await _selectAudioWithResult(track);
  }

  Future<bool> _selectAudioWithResult(AudioTrack track) =>
      _session._commandWithResult((adapter) async {
        final generation = _session._loadGeneration;
        if (adapter.kind == PlaybackBackendKind.videoPlayer) {
          if (!_concreteAudioTracks.any((t) => t.id == track.id)) {
            throw StateError('Audio track no longer available');
          }
          if (track.id == _selectedTrack.audio.id) return true;
          final changed = await adapter.selectAudioTrack(track);
          if (!_session._current(generation, adapter)) return false;
          if (!changed) {
            _session._notice('Could not select that audio track.');
            return false;
          }
          return true;
        }
        if (!_audioOptions.any((t) => t.id == track.id)) {
          throw StateError('Audio track no longer available');
        }
        if (track.id == _selectedTrack.audio.id) return true;
        await adapter.selectAudioTrack(track);
        return true;
      }, 'Could not select that audio track.');

  Future<void> _applySubtitle(
    PlaybackAdapter adapter,
    SubtitleTrack track,
  ) async {
    final isVideoPlayer = adapter.kind == PlaybackBackendKind.videoPlayer;
    _cancelLiveSubtitles();
    if (!track.uri) {
      _setSubtitleLoading(false);
      await adapter.setSubtitleTrack(track);
      return;
    }
    // A fallback URI can already have been loaded by sub-add. Reuse the
    // engine-assigned ID instead of adding a duplicate external subtitle.
    if (!isVideoPlayer) {
      final knownId = _externalSubtitleIds[track.id];
      if (knownId != null &&
          _availableSubtitleTracks.any((t) => t.id == knownId)) {
        await adapter.setSubtitleTrack(
          _availableSubtitleTracks.firstWhere((t) => t.id == knownId),
        );
        return;
      }
    }
    final generation = _session._loadGeneration;
    final uri = Uri.parse(track.id);
    final activeUri = _session._activeUri;
    final source = _session.widget.streamSource;
    var subtitle = track;
    if (kIsWeb ||
        isVideoPlayer ||
        source.headersFor(uri).isNotEmpty ||
        (activeUri != null && source.headersFor(activeUri).isNotEmpty)) {
      final usePlaylistLoader = isVideoPlayer || kIsWeb;
      String content;
      if (usePlaylistLoader && _externalSubtitleData.containsKey(track.id)) {
        content = _externalSubtitleData[track.id]!;
      } else {
        _setSubtitleLoading(true);
        try {
          final response = await ScopedHttp(source.headersFor).text(uri);
          final rawBody = response.body.replaceFirst('\uFEFF', '').trimLeft();
          if (usePlaylistLoader && rawBody.startsWith('#EXTM3U')) {
            final timeline = classifyHlsTimeline(rawBody);
            if (timeline == HlsTimeline.live) {
              final liveGen = _liveSubtitleGeneration;
              final loader = HlsLiveWebVttLoader(source.headersFor);
              bool stillActive() =>
                  _session._current(generation, adapter) &&
                  liveGen == _liveSubtitleGeneration;
              final initial = await loader.ingestPlaylist(
                rawBody,
                response.uri,
                isCurrent: stillActive,
              );
              if (!stillActive()) return;
              if (initial != null) {
                final sub = SubtitleTrack.data(
                  initial,
                  title: track.title,
                  language: track.language,
                );
                await adapter.setSubtitleTrack(sub);
                if (stillActive()) _externalSubtitleIds[track.id] = sub.id;
              }
              final interval = parseHlsSubtitleTargetDuration(rawBody);
              _liveSubtitleTimer = Timer.periodic(interval, (_) async {
                if (!stillActive()) {
                  _cancelLiveSubtitles();
                  return;
                }
                try {
                  final nextPlaylist = await ScopedHttp(
                    source.headersFor,
                  ).text(uri);
                  if (!stillActive()) return;
                  final updated = await loader.ingestPlaylist(
                    nextPlaylist.body,
                    nextPlaylist.uri,
                    isCurrent: stillActive,
                  );
                  if (updated != null && stillActive()) {
                    final sub = SubtitleTrack.data(
                      updated,
                      title: track.title,
                      language: track.language,
                    );
                    await adapter.setSubtitleTrack(sub);
                    if (stillActive()) _externalSubtitleIds[track.id] = sub.id;
                  }
                } on Object {
                  // Continue polling live subtitle playlists after transient errors.
                }
              });
              return;
            }

            final subGen = _liveSubtitleGeneration;
            bool stillActive() =>
                _session._current(generation, adapter) &&
                subGen == _liveSubtitleGeneration;
            final assembled = await loadHlsVodWebVttSubtitle(
              rawBody,
              response.uri,
              source.headersFor,
              priorityPosition: _session._position,
              isCurrent: stillActive,
              onProgress: (partialVtt) {
                if (!stillActive()) return;
                final partial = SubtitleTrack.data(
                  partialVtt,
                  title: track.title,
                  language: track.language,
                );
                _externalSubtitleIds[track.id] = partial.id;
                unawaited(
                  adapter.setSubtitleTrack(partial).catchError((Object _) {}),
                );
              },
            );
            if (assembled == null || !stillActive()) return;
            content = assembled;
            _externalSubtitleData[track.id] = content;
          } else if (rawBody.startsWith('#EXTM3U') ||
              (kIsWeb && !rawBody.startsWith('WEBVTT'))) {
            throw UnsupportedError(
              'This subtitle requires a standalone text rendition',
            );
          } else {
            content = rawBody;
            if (usePlaylistLoader) _externalSubtitleData[track.id] = content;
          }
        } finally {
          if (_session._current(generation, adapter)) {
            _setSubtitleLoading(false);
          }
        }
      }
      subtitle = SubtitleTrack.data(
        content,
        title: track.title,
        language: track.language,
      );
      if (!_session._current(generation, adapter)) return;
      if (kIsWeb || isVideoPlayer) {
        await adapter.setSubtitleTrack(subtitle);
        if (_session._current(generation, adapter)) {
          _externalSubtitleIds[track.id] = subtitle.id;
        }
        return;
      }
    }
    final player = (adapter as MediaKitPlaybackAdapter).player;
    final before = (await readNativePlayerProperty(
      player,
      'current-tracks/sub/id',
    )).trim();
    if (!_session._current(generation, adapter)) return;
    await adapter.setSubtitleTrack(subtitle);
    final id = (await readNativePlayerProperty(
      player,
      'current-tracks/sub/id',
    )).trim();
    if (!_session._current(generation, adapter)) return;
    if (id.isEmpty || id == 'no' || id == 'auto' || id == before) {
      final previous = _availableSubtitleTracks
          .where((t) => t.id == before)
          .firstOrNull;
      await adapter.setSubtitleTrack(previous ?? SubtitleTrack.no());
      throw StateError('External subtitle could not be confirmed');
    }
    _externalSubtitleIds[track.id] = id;
  }

  Future<void> _selectSubtitle(SubtitleTrack track) async {
    await _selectSubtitleWithResult(track);
  }

  Future<bool> _selectSubtitleWithResult(SubtitleTrack track) async {
    final adapter = _session._adapter;
    final generation = _session._loadGeneration;
    if (adapter == null || _switchingQuality || _session._loading) {
      return false;
    }
    if (track.id == _selectedTrack.subtitle.id ||
        (track.id != 'no' && _isSubtitleOptionSelected(track))) {
      return true;
    }
    final isVideoPlayer = adapter.kind == PlaybackBackendKind.videoPlayer;
    final available = isVideoPlayer
        ? buildSubtitleOptions(
            detectedTracks: const [],
            hlsRenditions: _hlsSubtitleRenditions,
          )
        : _subtitleOptions;
    if (!available.any((t) => t.id == track.id)) {
      _session._notice('Could not select that subtitle track.');
      return false;
    }

    // Fetch segmented/remote subtitles outside the playback command queue so
    // play, pause, and seek stay instant while segments download.
    if (track.uri && (isVideoPlayer || kIsWeb)) {
      try {
        await _applySubtitle(adapter, track);
        if (!_session._current(generation, adapter)) return false;
        if (track.id != 'no') _preferredCaption = track;
        return true;
      } on UnsupportedError catch (error) {
        if (_session._current(generation, adapter)) {
          _session._notice(
            error.message ?? 'Could not select that subtitle track.',
          );
        }
        return false;
      } on Object {
        if (_session._current(generation, adapter)) {
          _session._notice('Could not select that subtitle track.');
        }
        return false;
      }
    }

    return _session._commandWithResult((active) async {
      final activeGen = _session._loadGeneration;
      await _applySubtitle(active, track);
      if (!_session._current(activeGen, active)) return false;
      if (track.id != 'no') _preferredCaption = track;
      return true;
    }, 'Could not select that subtitle track.');
  }

  String _audioLabel(AudioTrack track) {
    if (track.id == 'auto') {
      final activeTrack = _concreteAudioTracks.where(
        (item) => item.id == _autoAudioTrackId,
      );
      return activeTrack.isEmpty
          ? 'Auto'
          : 'Auto (${_audioTrackName(activeTrack.first)})';
    }
    return _audioTrackName(track);
  }

  String _audioTrackName(AudioTrack track) {
    final rendition = _hlsAudioRenditionFor(track);
    final renditionName = rendition?.name?.trim();
    final name = track.title?.trim();
    final language = track.language?.trim();
    final renditionLanguage = rendition?.language?.trim();
    final label = renditionName != null && renditionName.isNotEmpty
        ? renditionName
        : name != null && name.isNotEmpty
        ? name
        : language != null && language.isNotEmpty
        ? language
        : renditionLanguage;
    if (label != null && label.isNotEmpty) {
      final renditionLabel = renditionName != null && renditionName.isNotEmpty
          ? renditionName
          : renditionLanguage;
      final hasDuplicateLabel =
          renditionLabel != null &&
          _hlsAudioRenditions.where((item) {
                final itemName = item.name?.trim();
                return (itemName != null && itemName.isNotEmpty
                        ? itemName
                        : item.language?.trim()) ==
                    renditionLabel;
              }).length >
              1;
      if (hasDuplicateLabel) {
        final channels = _formatHlsChannels(rendition?.channels);
        if (channels != null) return '$label ($channels)';
      }
      if (_concreteAudioTracks
                  .where(
                    (item) =>
                        item.language?.toLowerCase() ==
                        track.language?.toLowerCase(),
                  )
                  .length >
              1 &&
          rendition == null) {
        final channels = track.channelscount;
        final suffix = channels == 2
            ? 'Stereo'
            : channels == 6
            ? '5.1'
            : channels == 8
            ? '7.1'
            : channels == 1
            ? 'Mono'
            : 'Track ${track.id}';
        return '$label ($suffix)';
      }
      return label;
    }
    return track.id;
  }

  List<AudioTrack> get _concreteAudioTracks => {
    for (final track in _currentTracks.audio)
      if (track.id != 'auto' && track.id != 'no') track.id: track,
  }.values.toList();

  HlsAudioRendition? _hlsAudioRenditionFor(AudioTrack track) {
    final title = _normalized(track.title);
    final language = _normalized(track.language);
    final channels = track.channelscount ?? int.tryParse(track.channels ?? '');
    final candidates = _hlsAudioRenditions.where(
      (r) =>
          (language.isEmpty ||
              _normalized(r.language).isEmpty ||
              _normalized(r.language) == language) &&
          (channels == null ||
              _hlsChannelCount(r.channels) == null ||
              _hlsChannelCount(r.channels) == channels),
    );
    if (title.isNotEmpty) {
      final named = _unique(
        candidates.where((r) => _normalized(r.name) == title),
      );
      if (named != null) return named;
    }
    return language.isEmpty
        ? null
        : _unique(candidates.where((r) => _normalized(r.language) == language));
  }

  int? _hlsChannelCount(String? channels) {
    final match = channels == null
        ? null
        : RegExp(r'^(\d+)').firstMatch(channels.trim());
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  String? _formatHlsChannels(String? channels) {
    final count = _hlsChannelCount(channels);
    if (count == null) return null;
    return switch (count) {
      1 => 'Mono',
      2 => 'Stereo',
      6 => '5.1',
      8 => '7.1',
      _ => '$count ch',
    };
  }

  String _subtitleLabel(SubtitleTrack track) {
    if (track.id == 'no') return 'Off';
    if (track.id == 'auto') {
      final activeTrack = _concreteSubtitleTracks.where(
        (item) => item.id == _autoSubtitleTrackId,
      );
      return activeTrack.isEmpty
          ? 'Off'
          : _subtitleTrackName(activeTrack.first);
    }
    return _subtitleTrackName(track);
  }

  bool _isSubtitleOptionSelected(SubtitleTrack track) {
    if (_selectedTrack.subtitle.id != 'auto') {
      return track.id == _selectedTrack.subtitle.id ||
          _externalSubtitleIds[_selectedTrack.subtitle.id] == track.id ||
          _externalSubtitleIds[track.id] == _selectedTrack.subtitle.id;
    }
    final activeId = _autoSubtitleTrackId;
    if (activeId != null && activeId.isNotEmpty && activeId != 'no') {
      return track.id == activeId;
    }
    return track.id == 'no';
  }

  String _subtitleTrackName(SubtitleTrack track) {
    final rendition = _hlsSubtitleRenditionFor(track);
    final renditionName = rendition?.name?.trim();
    if (renditionName != null && renditionName.isNotEmpty) {
      return renditionName;
    }
    final name = track.title?.trim();
    if (name != null && name.isNotEmpty) return name;
    final language = track.language?.trim();
    if (language != null && language.isNotEmpty) return language;
    final renditionLanguage = rendition?.language?.trim();
    if (renditionLanguage != null && renditionLanguage.isNotEmpty) {
      return renditionLanguage;
    }
    return track.id;
  }

  List<SubtitleTrack> get _concreteSubtitleTracks {
    return _availableSubtitleTracks;
  }

  HlsSubtitleRendition? _hlsSubtitleRenditionFor(SubtitleTrack track) {
    final title = _normalized(track.title);
    final language = _normalized(track.language);
    final candidates = _hlsSubtitleRenditions.where(
      (r) =>
          language.isEmpty ||
          _normalized(r.language).isEmpty ||
          _normalized(r.language) == language,
    );
    if (track.uri) {
      return _unique(candidates.where((r) => r.uri?.toString() == track.id));
    }
    if (title.isNotEmpty) {
      final named = _unique(
        candidates.where((r) => _normalized(r.name) == title),
      );
      if (named != null) return named;
    }
    return language.isEmpty
        ? null
        : _unique(candidates.where((r) => _normalized(r.language) == language));
  }

  Future<void> _openTrackPicker<T>({
    required String title,
    required List<T> options,
    required String Function(T) labelOf,
    required bool Function(T) isSelected,
    required Future<void> Function(T) onSelected,
  }) async {
    if (_switchingQuality) return;
    final generation = _session._loadGeneration;
    final adapter = _session._adapter;
    _session._hideTimer?.cancel();
    final choice = await TrackPicker.show<T>(
      context: _session.context,
      accentColor: _session.widget.config.accentColor,
      title: title,
      options: options,
      labelOf: labelOf,
      isSelected: isSelected,
    );
    if (!_session._current(generation, adapter)) return;
    if (choice != null) await onSelected(choice);
    if (_session._current(generation, adapter)) _session._scheduleAutoHide();
  }
}
