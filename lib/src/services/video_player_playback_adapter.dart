import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart'
    show AudioTrack, SubtitleTrack, Track, Tracks, VideoTrack;
import 'package:media_kit_video/media_kit_video.dart'
    show VideoController, VideoState;
import 'package:video_player/video_player.dart' as vp;

import 'playback_adapter.dart';
import 'playback_backend.dart';

/// Adapter wrapping Flutter's `video_player` plugin for native Android and iOS.
///
/// Capability summary for `video_player` 2.14.1:
/// - Video quality: supported on Android (ExoPlayer track override) and iOS 15+
///   (AVFoundation `preferredPeakBitRate`). Auto delegates to platform HLS ABR.
/// - Audio tracks: supported for concrete tracks on Android and iOS. No API is
///   exposed to reset audio back to Auto.
/// - Subtitles: no embedded/HLS subtitle discovery or selection API exists.
///   Standalone WebVTT and SRT caption files are supported through
///   `setClosedCaptionFile` and rendered above the HUD footer.
class VideoPlayerPlaybackAdapter extends PlaybackAdapter {
  VideoPlayerPlaybackAdapter({
    this.enableLogs = false,
    @visibleForTesting this._targetPlatformOverride,
  });

  final bool enableLogs;
  final TargetPlatform? _targetPlatformOverride;

  TargetPlatform get _platform =>
      _targetPlatformOverride ?? defaultTargetPlatform;

  bool get _isIos => _platform == TargetPlatform.iOS;

  final _controllerNotifier = ValueNotifier<vp.VideoPlayerController?>(null);
  vp.VideoPlayerController? _controller;
  VoidCallback? _valueListener;
  int _controllerGeneration = 0;
  bool _disposed = false;

  // Cached plugin objects so selections pass the exact backend instances.
  final Map<String, vp.VideoTrack> _vpVideoTracks = {};
  final Map<String, vp.VideoAudioTrack> _vpAudioTracks = {};

  bool _supportsVideoTracks = false;
  bool _supportsAudioTracks = false;
  bool _playing = false;
  bool _buffering = false;
  bool _completed = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _buffered = Duration.zero;
  double _rate = 1.0;
  double _volume = 100.0;
  int? _videoWidth;
  String? _lastError;
  Tracks _tracks = const Tracks();
  Track _selectedTrack = const Track();
  Completer<void>? _firstFrameCompleter;

  final _playingController = StreamController<bool>.broadcast();
  final _bufferingController = StreamController<bool>.broadcast();
  final _bufferController = StreamController<Duration>.broadcast();
  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration>.broadcast();
  final _rateController = StreamController<double>.broadcast();
  final _tracksController = StreamController<Tracks>.broadcast();
  final _trackController = StreamController<Track>.broadcast();
  final _errorController = StreamController<String>.broadcast();
  final _completedController = StreamController<bool>.broadcast();

  static final _srtCuePattern = RegExp(
    r'\d{1,2}:\d{2}:\d{2},\d{3}\s*-->\s*\d{1,2}:\d{2}:\d{2},\d{3}',
  );

  @override
  PlaybackBackendKind get kind => PlaybackBackendKind.videoPlayer;

  @override
  bool get isNativeMediaKit => false;

  @override
  bool get supportsQualityAdaptation => false;

  @override
  bool get supportsVideoTrackSelection => _supportsVideoTracks;

  @override
  bool get supportsAudioTrackSelection => _supportsAudioTracks;

  @override
  bool get supportsAudioAuto => false;

  @override
  bool get supportsEmbeddedSubtitles => false;

  @override
  bool get supportsStandaloneCaptions => true;

  @override
  bool get usesBitratePreferenceQuality => _isIos;

  @override
  bool get preservesMasterPlaylistOnQualitySwitch => true;

  @override
  bool get supportsScreenshot => false;

  @override
  bool get playing => _playing;

  @override
  bool get buffering => _buffering;

  @override
  bool get completed => _completed;

  @override
  Duration get position => _position;

  @override
  Duration get duration => _duration;

  @override
  Duration get bufferedPosition => _buffered;

  @override
  double get rate => _rate;

  @override
  int? get videoWidth => _videoWidth;

  @override
  Tracks get tracks => _tracks;

  @override
  Track get selectedTrack => _selectedTrack;

  @override
  Stream<bool> get playingStream => _playingController.stream;

  @override
  Stream<bool> get bufferingStream => _bufferingController.stream;

  @override
  Stream<Duration> get bufferStream => _bufferController.stream;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<Duration> get durationStream => _durationController.stream;

  @override
  Stream<double> get rateStream => _rateController.stream;

  @override
  Stream<Tracks> get tracksStream => _tracksController.stream;

  @override
  Stream<Track> get trackStream => _trackController.stream;

  @override
  Stream<String> get errorStream => _errorController.stream;

  @override
  Stream<bool> get completedStream => _completedController.stream;

  bool _isCurrent(int generation, vp.VideoPlayerController controller) =>
      !_disposed &&
      generation == _controllerGeneration &&
      identical(_controller, controller);

  void _emit<T>(StreamController<T> controller, T event) {
    if (!_disposed && !controller.isClosed) {
      controller.add(event);
    }
  }

  @override
  Future<void> configure({required int cacheSizeBytes}) async {
    // Platform video_player manages its own buffering and decoder pipeline.
  }

  void _detachCurrentController(vp.VideoPlayerController? previous) {
    final listener = _valueListener;
    _valueListener = null;
    if (previous != null && listener != null) {
      previous.removeListener(listener);
    }
  }

  Future<void> _disposeControllerSafely(
    vp.VideoPlayerController? controller,
  ) async {
    if (controller == null) return;
    try {
      await controller.dispose();
    } on Object catch (error) {
      if (enableLogs) {
        debugPrint('[video_player] dispose failed: ${error.runtimeType}');
      }
    }
  }

  void _failPendingFirstFrame() {
    final completer = _firstFrameCompleter;
    _firstFrameCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.completeError(StateError('Video session ended'));
    }
  }

  void _completeFirstFrame() {
    final completer = _firstFrameCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  @override
  Future<void> open(
    Uri uri, {
    required Map<String, String> headers,
    bool play = true,
  }) async {
    if (_disposed) return;

    final generation = ++_controllerGeneration;
    final previous = _controller;
    _controller = null;
    _detachCurrentController(previous);
    _controllerNotifier.value = null;
    _vpVideoTracks.clear();
    _vpAudioTracks.clear();
    _tracks = const Tracks();
    _selectedTrack = const Track();
    _playing = false;
    _buffering = false;
    _completed = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    _buffered = Duration.zero;
    _videoWidth = null;
    _lastError = null;
    // Preserve an initial pending completer created by waitUntilFirstFrameRendered()
    // before the first open() begins; only allocate a fresh one if absent or done.
    if (_firstFrameCompleter == null || _firstFrameCompleter!.isCompleted) {
      _firstFrameCompleter = Completer<void>();
    }
    final firstFrame = _firstFrameCompleter!;

    if (previous != null) {
      await _disposeControllerSafely(previous);
      if (_disposed || generation != _controllerGeneration) {
        if (!firstFrame.isCompleted) {
          firstFrame.completeError(StateError('Video session replaced'));
        }
        return;
      }
    }

    final controller = vp.VideoPlayerController.networkUrl(
      uri,
      formatHint: vp.VideoFormat.hls,
      httpHeaders: Map<String, String>.from(headers),
    );
    _controller = controller;
    _supportsVideoTracks = controller.isVideoTrackSupportAvailable();
    _supportsAudioTracks = controller.isAudioTrackSupportAvailable();
    void listener() => _onValueChanged(generation, controller);
    _valueListener = listener;
    controller.addListener(listener);
    _controllerNotifier.value = controller;

    if (enableLogs) {
      debugPrint('[video_player] Opening $uri (play=$play)');
    }

    try {
      await controller.initialize();
    } on Object catch (error) {
      if (!_isCurrent(generation, controller)) {
        controller.removeListener(listener);
        await _disposeControllerSafely(controller);
        return;
      }
      _lastError = error.toString();
      _emit(_errorController, _lastError!);
      rethrow;
    }

    if (!_isCurrent(generation, controller)) {
      controller.removeListener(listener);
      await _disposeControllerSafely(controller);
      return;
    }

    if (controller.value.hasError) {
      final message =
          controller.value.errorDescription ?? 'Playback initialization failed';
      _lastError = message;
      _emit(_errorController, message);
      throw StateError(message);
    }

    _syncFromValue(controller.value);

    // Reapply volume and desired playback rate once initialized.
    await controller.setVolume((_volume / 100.0).clamp(0.0, 1.0));
    if (!_isCurrent(generation, controller)) return;

    if (_rate > 0 && _rate != 1.0) {
      try {
        await controller.setPlaybackSpeed(_rate);
      } on Object catch (error) {
        if (enableLogs) {
          debugPrint('[video_player] setPlaybackSpeed failed: $error');
        }
      }
      if (!_isCurrent(generation, controller)) return;
    }

    await refreshTracks();
    if (!_isCurrent(generation, controller)) return;

    if (play) {
      await controller.play();
      if (!_isCurrent(generation, controller)) return;
      _syncFromValue(controller.value);
    }
  }

  void _onValueChanged(int generation, vp.VideoPlayerController controller) {
    if (!_isCurrent(generation, controller)) return;
    _syncFromValue(controller.value);
  }

  Duration _maxBufferedEnd(List<vp.DurationRange> ranges) {
    var maxMs = 0;
    for (final range in ranges) {
      maxMs = math.max(maxMs, range.end.inMilliseconds);
    }
    return Duration(milliseconds: maxMs);
  }

  void _syncFromValue(vp.VideoPlayerValue value) {
    final errorMessage = value.errorDescription;
    if (errorMessage != null &&
        errorMessage.isNotEmpty &&
        errorMessage != _lastError) {
      _lastError = errorMessage;
      _emit(_errorController, errorMessage);
    }
    // video_player replaces value with VideoPlayerValue.erroneous(...) on error,
    // which resets position, duration, and isInitialized. Preserve the last
    // valid playback state so VOD failover snapshots keep the resume offset.
    if (value.hasError) return;

    final nextWidth = value.size.width > 0 ? value.size.width.round() : null;
    if (nextWidth != _videoWidth) _videoWidth = nextWidth;

    final nextDuration = value.duration;
    if (nextDuration != _duration) {
      _duration = nextDuration;
      _emit(_durationController, nextDuration);
    }

    final nextBuffered = _maxBufferedEnd(value.buffered);
    if (nextBuffered != _buffered) {
      _buffered = nextBuffered;
      _emit(_bufferController, nextBuffered);
    }

    final nextPosition = value.position;
    if (nextPosition != _position) {
      _position = nextPosition;
      _emit(_positionController, nextPosition);
    }

    final nextPlaying = value.isPlaying;
    if (nextPlaying != _playing) {
      _playing = nextPlaying;
      _emit(_playingController, nextPlaying);
    }

    final nextBuffering = value.isBuffering;
    if (nextBuffering != _buffering) {
      _buffering = nextBuffering;
      _emit(_bufferingController, nextBuffering);
    }

    final nextRate = value.playbackSpeed;
    if (nextRate > 0 && nextRate != _rate) {
      _rate = nextRate;
      _emit(_rateController, nextRate);
    }

    // video_player 2.14.x sets `isCompleted = (position == duration)`, which
    // triggers falsely on live streams reporting duration == Duration.zero.
    final nextCompleted = value.isCompleted && value.duration > Duration.zero;
    if (nextCompleted != _completed) {
      _completed = nextCompleted;
      if (nextCompleted) _emit(_completedController, true);
    }

    if (value.isInitialized &&
        !value.hasError &&
        ((value.size.width > 0 && value.size.height > 0) ||
            value.position > Duration.zero)) {
      _completeFirstFrame();
    }
  }

  @override
  Future<void> play() async {
    final controller = _controller;
    if (_disposed || controller == null || !controller.value.isInitialized) {
      return;
    }
    await controller.play();
  }

  @override
  Future<void> pause() async {
    final controller = _controller;
    if (_disposed || controller == null || !controller.value.isInitialized) {
      return;
    }
    await controller.pause();
  }

  @override
  Future<void> seek(Duration position) async {
    final controller = _controller;
    if (_disposed || controller == null || !controller.value.isInitialized) {
      return;
    }
    await controller.seekTo(position);
  }

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 100.0);
    final controller = _controller;
    if (_disposed || controller == null || !controller.value.isInitialized) {
      return;
    }
    await controller.setVolume(_volume / 100.0);
  }

  @override
  Future<void> setRate(double rate) async {
    if (rate <= 0) {
      throw ArgumentError.value(rate, 'rate', 'Playback rate must be positive');
    }
    _rate = rate;
    final controller = _controller;
    if (_disposed || controller == null || !controller.value.isInitialized) {
      return;
    }
    await controller.setPlaybackSpeed(rate);
  }

  @override
  Future<void> waitUntilFirstFrameRendered() {
    if (_disposed) return Future.error(StateError('Adapter disposed'));
    final completer = _firstFrameCompleter;
    if (completer != null) return completer.future;
    final controller = _controller;
    if (controller != null &&
        controller.value.isInitialized &&
        ((controller.value.size.width > 0 &&
                controller.value.size.height > 0) ||
            controller.value.position > Duration.zero)) {
      return Future.value();
    }
    final next = Completer<void>();
    _firstFrameCompleter = next;
    return next.future;
  }

  @override
  Future<bool> isFullySeekable() async {
    final controller = _controller;
    return !_disposed &&
        controller != null &&
        controller.value.isInitialized &&
        controller.value.duration > Duration.zero;
  }

  @override
  Future<void> refreshTracks() async {
    final controller = _controller;
    final generation = _controllerGeneration;
    if (_disposed || controller == null || !controller.value.isInitialized) {
      return;
    }

    final videoSupported = controller.isVideoTrackSupportAvailable();
    final audioSupported = controller.isAudioTrackSupportAvailable();
    _supportsVideoTracks = videoSupported;
    _supportsAudioTracks = audioSupported;

    List<vp.VideoTrack> rawVideo = const [];
    if (videoSupported) {
      try {
        rawVideo = await controller.getVideoTracks();
      } on Object catch (error) {
        if (enableLogs) {
          debugPrint('[video_player] getVideoTracks failed: $error');
        }
      }
      if (!_isCurrent(generation, controller)) return;
    }

    List<vp.VideoAudioTrack> rawAudio = const [];
    if (audioSupported) {
      try {
        rawAudio = await controller.getAudioTracks();
      } on Object catch (error) {
        if (enableLogs) {
          debugPrint('[video_player] getAudioTracks failed: $error');
        }
      }
      if (!_isCurrent(generation, controller)) return;
    }

    _vpVideoTracks
      ..clear()
      ..addEntries(rawVideo.map((t) => MapEntry(t.id, t)));
    _vpAudioTracks
      ..clear()
      ..addEntries(rawAudio.map((t) => MapEntry(t.id, t)));

    final mappedVideo = [
      for (final track in rawVideo)
        VideoTrack(
          track.id,
          track.label,
          null,
          w: track.width,
          h: track.height,
          bitrate: track.bitrate,
          fps: track.frameRate,
          codec: track.codec,
        ),
    ];

    final mappedAudio = [
      for (final track in rawAudio)
        AudioTrack(
          track.id,
          track.label,
          track.language,
          channelscount: track.channelCount,
          bitrate: track.bitrate,
          samplerate: track.sampleRate,
          codec: track.codec,
        ),
    ];

    _tracks = Tracks(video: mappedVideo, audio: mappedAudio);
    _emit(_tracksController, _tracks);

    // Sync selected audio directly from backend state.
    final activeVpAudio = rawAudio.where((t) => t.isSelected).firstOrNull;
    final nextAudio = activeVpAudio == null
        ? _selectedTrack.audio
        : mappedAudio
              .where((t) => t.id == activeVpAudio.id)
              .firstOrNull ??
          _selectedTrack.audio;

    // On video selection, keep Auto unless a concrete selection is active and
    // still present in the backend's track list.
    VideoTrack nextVideo = _selectedTrack.video;
    if (nextVideo.id != 'auto' &&
        !mappedVideo.any((t) => t.id == nextVideo.id)) {
      nextVideo = VideoTrack.auto();
    } else if (!_isIos && nextVideo.id != 'auto') {
      final selectedVpVideo = rawVideo.where((t) => t.isSelected).firstOrNull;
      if (selectedVpVideo != null && selectedVpVideo.id != nextVideo.id) {
        nextVideo =
            mappedVideo.where((t) => t.id == selectedVpVideo.id).firstOrNull ??
            VideoTrack.auto();
      }
    }

    final updated = Track(
      video: nextVideo,
      audio: nextAudio,
      subtitle: _selectedTrack.subtitle,
    );
    if (updated != _selectedTrack) {
      _selectedTrack = updated;
      _emit(_trackController, updated);
    }
  }

  @override
  Future<bool> selectVideoTrack(VideoTrack track) async {
    final controller = _controller;
    final generation = _controllerGeneration;
    if (_disposed ||
        controller == null ||
        !controller.value.isInitialized ||
        !_supportsVideoTracks) {
      return false;
    }

    if (track.id == 'auto') {
      await controller.selectVideoTrack(null);
      if (!_isCurrent(generation, controller)) return false;
      _selectedTrack = Track(
        video: VideoTrack.auto(),
        audio: _selectedTrack.audio,
        subtitle: _selectedTrack.subtitle,
      );
      _emit(_trackController, _selectedTrack);
      await refreshTracks();
      return true;
    }

    final vpTrack = _vpVideoTracks[track.id];
    if (vpTrack == null) return false;

    // video_player_avfoundation silently ignores tracks without a bitrate.
    if (_isIos && (vpTrack.bitrate == null || vpTrack.bitrate! <= 0)) {
      return false;
    }

    await controller.selectVideoTrack(vpTrack);
    if (!_isCurrent(generation, controller)) return false;

    if (_isIos) {
      // AVFoundation applies preferredPeakBitRate asynchronously as a ceiling
      // and does not report an exact locked variant immediately.
      _selectedTrack = Track(
        video: track,
        audio: _selectedTrack.audio,
        subtitle: _selectedTrack.subtitle,
      );
      _emit(_trackController, _selectedTrack);
      await refreshTracks();
      return true;
    }

    // Android ExoPlayer emits VideoTrackChangedEvent; verify the backend
    // actually selected the requested track before claiming success.
    await refreshTracks();
    if (!_isCurrent(generation, controller)) return false;
    final confirmed = _vpVideoTracks[track.id]?.isSelected == true;
    if (confirmed) {
      _selectedTrack = Track(
        video: track,
        audio: _selectedTrack.audio,
        subtitle: _selectedTrack.subtitle,
      );
      _emit(_trackController, _selectedTrack);
      return true;
    }
    return false;
  }

  @override
  Future<bool> selectAudioTrack(AudioTrack track) async {
    final controller = _controller;
    final generation = _controllerGeneration;
    if (_disposed ||
        controller == null ||
        !controller.value.isInitialized ||
        !_supportsAudioTracks ||
        track.id == 'auto' ||
        track.id == 'no' ||
        !_vpAudioTracks.containsKey(track.id)) {
      return false;
    }

    await controller.selectAudioTrack(track.id);
    if (!_isCurrent(generation, controller)) return false;

    await refreshTracks();
    if (!_isCurrent(generation, controller)) return false;
    return _vpAudioTracks[track.id]?.isSelected == true;
  }

  @override
  Future<void> setSubtitleTrack(SubtitleTrack track) async {
    final controller = _controller;
    final generation = _controllerGeneration;
    if (_disposed || controller == null || !controller.value.isInitialized) {
      throw StateError('Video player is not initialized');
    }

    if (track.id == 'no') {
      await controller.setClosedCaptionFile(null);
      if (!_isCurrent(generation, controller)) return;
      _selectedTrack = Track(
        video: _selectedTrack.video,
        audio: _selectedTrack.audio,
        subtitle: SubtitleTrack.no(),
      );
      _emit(_trackController, _selectedTrack);
      return;
    }

    if (!track.data) {
      throw UnsupportedError(
        'Embedded subtitle selection is unavailable on mobile playback.',
      );
    }

    final raw = track.id.trimLeft();
    if (raw.startsWith('#EXTM3U')) {
      throw UnsupportedError(
        'This subtitle requires a standalone WebVTT or SRT file.',
      );
    }

    final vp.ClosedCaptionFile file;
    if (raw.startsWith('WEBVTT')) {
      file = vp.WebVTTCaptionFile(raw);
    } else if (_srtCuePattern.hasMatch(raw)) {
      file = vp.SubRipCaptionFile(raw);
    } else {
      throw UnsupportedError('Unsupported standalone subtitle format.');
    }

    await controller.setClosedCaptionFile(Future.value(file));
    if (!_isCurrent(generation, controller)) return;
    _selectedTrack = Track(
      video: _selectedTrack.video,
      audio: _selectedTrack.audio,
      subtitle: track,
    );
    _emit(_trackController, _selectedTrack);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _controllerGeneration++;
    final controller = _controller;
    _controller = null;
    _detachCurrentController(controller);
    _controllerNotifier.value = null;
    _failPendingFirstFrame();
    await _disposeControllerSafely(controller);
    _controllerNotifier.dispose();
    await Future.wait([
      _playingController.close(),
      _bufferingController.close(),
      _bufferController.close(),
      _positionController.close(),
      _durationController.close(),
      _rateController.close(),
      _tracksController.close(),
      _trackController.close(),
      _errorController.close(),
      _completedController.close(),
    ]);
  }

  @override
  Widget buildView({
    required GlobalKey<VideoState> videoKey,
    required BoxFit fit,
    Widget Function(VideoController controller, BoxFit fit)? videoViewBuilder,
    EdgeInsets captionPadding = EdgeInsets.zero,
  }) => _VideoPlayerSurface(
    controllerNotifier: _controllerNotifier,
    fit: fit,
    captionPadding: captionPadding,
  );
}

class _VideoPlayerSurface extends StatelessWidget {
  const _VideoPlayerSurface({
    required this.controllerNotifier,
    required this.fit,
    required this.captionPadding,
  });

  final ValueNotifier<vp.VideoPlayerController?> controllerNotifier;
  final BoxFit fit;
  final EdgeInsets captionPadding;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<vp.VideoPlayerController?>(
      valueListenable: controllerNotifier,
      builder: (context, controller, _) {
        if (controller == null) return const SizedBox.expand();
        return ValueListenableBuilder<vp.VideoPlayerValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final size = value.size;
            final hasSize =
                value.isInitialized && size.width > 0 && size.height > 0;
            final rotated = value.rotationCorrection % 180 != 0;
            final displaySize = rotated ? Size(size.height, size.width) : size;
            final caption = value.caption.text;

            return Stack(
              fit: StackFit.expand,
              children: [
                if (hasSize)
                  ClipRect(
                    child: FittedBox(
                      fit: fit,
                      clipBehavior: Clip.hardEdge,
                      child: SizedBox(
                        width: displaySize.width,
                        height: displaySize.height,
                        child: vp.VideoPlayer(controller),
                      ),
                    ),
                  )
                else
                  const SizedBox.expand(),
                if (caption.isNotEmpty)
                  IgnorePointer(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: captionPadding,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xb8000000),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Text(
                              caption,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xffffffff),
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}
