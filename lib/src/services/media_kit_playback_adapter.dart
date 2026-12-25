import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'native_player_properties.dart';
import 'playback_adapter.dart';
import 'playback_backend.dart';
import 'web_caption_tracks.dart';

/// Adapter wrapping `media_kit`'s [Player] and [VideoController] for desktop
/// (Linux, macOS, Windows), web (including mobile browsers), and explicit
/// [MediaPlayerFactory] integrations.
class MediaKitPlaybackAdapter extends PlaybackAdapter {
  MediaKitPlaybackAdapter({
    required this.player,
    required this.videoController,
    this.enableLogs = false,
  });

  final Player player;
  final VideoController videoController;
  final bool enableLogs;

  @override
  PlaybackBackendKind get kind => PlaybackBackendKind.mediaKit;

  @override
  bool get isNativeMediaKit => !kIsWeb && player.platform is NativePlayer;

  @override
  bool get supportsQualityAdaptation => isNativeMediaKit;

  @override
  bool get supportsVideoTrackSelection => true;

  @override
  bool get supportsAudioTrackSelection => true;

  @override
  bool get supportsAudioAuto => true;

  @override
  bool get supportsEmbeddedSubtitles => true;

  @override
  bool get supportsStandaloneCaptions => true;

  @override
  bool get usesBitratePreferenceQuality => !kIsWeb;

  @override
  bool get preservesMasterPlaylistOnQualitySwitch => !kIsWeb;

  @override
  bool get supportsScreenshot => true;

  @override
  bool get playing => player.state.playing;

  @override
  bool get buffering => player.state.buffering;

  @override
  bool get completed => player.state.completed;

  @override
  Duration get position => player.state.position;

  @override
  Duration get duration => player.state.duration;

  @override
  Duration get bufferedPosition => player.state.buffer;

  @override
  double get rate => player.state.rate;

  @override
  int? get videoWidth => player.state.width;

  @override
  Tracks get tracks => player.state.tracks;

  @override
  Track get selectedTrack => player.state.track;

  @override
  Stream<bool> get playingStream => player.stream.playing;

  @override
  Stream<bool> get bufferingStream => player.stream.buffering;

  @override
  Stream<Duration> get bufferStream => player.stream.buffer;

  @override
  Stream<Duration> get positionStream => player.stream.position;

  @override
  Stream<Duration> get durationStream => player.stream.duration;

  @override
  Stream<double> get rateStream => player.stream.rate;

  @override
  Stream<Tracks> get tracksStream => player.stream.tracks;

  @override
  Stream<Track> get trackStream => player.stream.track;

  @override
  Stream<String> get errorStream => player.stream.error;

  @override
  Stream<bool> get completedStream => player.stream.completed;

  @override
  Stream<String> get logStream => enableLogs
      ? player.stream.log.map((log) => '[${log.prefix}] ${log.level}: ${log.text}')
      : const Stream.empty();

  @override
  Future<void> configure({required int cacheSizeBytes}) =>
      configureNativePlayer(player, cacheSizeBytes: cacheSizeBytes);

  @override
  Future<void> open(
    Uri uri, {
    required Map<String, String> headers,
    bool play = true,
  }) => openPlayer(
    player,
    Media(uri.toString(), httpHeaders: headers),
    play: play,
  );

  @override
  Future<void> play() => player.play();

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> setVolume(double volume) {
    final clamped = volume.clamp(0.0, 100.0);
    return isNativeMediaKit
        ? setNativePlayerProperty(player, 'volume', clamped.round().toString())
        : player.setVolume(clamped);
  }

  @override
  Future<void> setRate(double rate) => player.setRate(rate);

  @override
  Future<void> waitUntilFirstFrameRendered() =>
      videoController.waitUntilFirstFrameRendered;

  @override
  Future<bool> isFullySeekable() async {
    if (kIsWeb || !isNativeMediaKit) return true;
    return await readNativePlayerProperty(player, 'seekable') == 'yes' &&
        await readNativePlayerProperty(player, 'partially-seekable') != 'yes';
  }

  @override
  Future<bool> selectVideoTrack(VideoTrack track) async {
    await player.setVideoTrack(track);
    return true;
  }

  @override
  Future<bool> selectAudioTrack(AudioTrack track) async {
    await player.setAudioTrack(track);
    return true;
  }

  @override
  Future<void> setSubtitleTrack(SubtitleTrack track) => kIsWeb
      ? setWebCaptionTrack(player, track)
      : player.setSubtitleTrack(track);

  @override
  Future<ui.Image?> captureFrame() async {
    try {
      final bytes = await player.screenshot();
      if (bytes == null || bytes.isEmpty) return null;
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } on Object {
      // Some video outputs cannot capture a frame. Keep the surface attached.
      return null;
    }
  }

  @override
  Future<void> dispose() => disposePlayer(player);

  @override
  Widget buildView({
    required GlobalKey<VideoState> videoKey,
    required BoxFit fit,
    Widget Function(VideoController controller, BoxFit fit)? videoViewBuilder,
    EdgeInsets captionPadding = EdgeInsets.zero,
  }) =>
      videoViewBuilder?.call(videoController, fit) ??
      Video(
        key: videoKey,
        controller: videoController,
        fit: fit,
        controls: NoVideoControls,
      );
}
