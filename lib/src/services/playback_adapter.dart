import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart'
    show AudioTrack, SubtitleTrack, Track, Tracks, VideoTrack;
import 'package:media_kit_video/media_kit_video.dart'
    show VideoController, VideoState;

import 'playback_backend.dart';

/// Internal engine abstraction shared by the session controller, seek
/// controller, track controller, failover service, and video surface builder.
///
/// Track DTOs (`VideoTrack`, `AudioTrack`, `SubtitleTrack`, `Tracks`, `Track`)
/// reuse `media_kit`'s lightweight immutable models so the public HLS helpers
/// and existing picker logic remain compatible without duplicate types.
abstract class PlaybackAdapter {
  PlaybackBackendKind get kind;

  /// True only for native (non-web) `media_kit` backed by libmpv.
  bool get isNativeMediaKit;

  /// True when the backend supports Astrio's desktop mpv adaptation loop.
  bool get supportsQualityAdaptation;

  /// True when the backend exposes manual video quality selection.
  bool get supportsVideoTrackSelection;

  /// True when the backend exposes manual audio track selection.
  bool get supportsAudioTrackSelection;

  /// True when the backend allows resetting audio back to Auto.
  bool get supportsAudioAuto;

  /// True when the backend exposes embedded/HLS subtitle track selection.
  bool get supportsEmbeddedSubtitles;

  /// True when the backend can render standalone WebVTT/SRT captions.
  bool get supportsStandaloneCaptions;

  /// True when manual video quality selection sets a bitrate preference
  /// rather than hard-locking a track (native mpv manifest picker or iOS
  /// `preferredPeakBitRate`).
  bool get usesBitratePreferenceQuality;

  /// True when quality changes must keep the master playlist open so separate
  /// audio/subtitle renditions are not lost.
  bool get preservesMasterPlaylistOnQualitySwitch;

  /// True when the backend can capture the current frame for switch smoothing.
  bool get supportsScreenshot;

  /// Current engine state snapshot.
  bool get playing;
  bool get buffering;
  bool get completed;
  Duration get position;
  Duration get duration;
  Duration get bufferedPosition;
  double get rate;
  int? get videoWidth;
  Tracks get tracks;
  Track get selectedTrack;

  /// Engine event streams.
  Stream<bool> get playingStream;
  Stream<bool> get bufferingStream;
  Stream<Duration> get bufferStream;
  Stream<Duration> get positionStream;
  Stream<Duration> get durationStream;
  Stream<double> get rateStream;
  Stream<Tracks> get tracksStream;
  Stream<Track> get trackStream;
  Stream<String> get errorStream;
  Stream<bool> get completedStream;

  /// Optional engine log stream (only emitted when `debugLogging` is enabled
  /// and supported by the backend).
  Stream<String> get logStream => const Stream.empty();

  /// Applies engine configuration before opening media.
  Future<void> configure({required int cacheSizeBytes});

  /// Opens [uri] with origin-scoped [headers].
  Future<void> open(
    Uri uri, {
    required Map<String, String> headers,
    bool play = true,
  });

  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);

  /// Sets volume on a `0.0` (muted) to `100.0` (full) scale.
  Future<void> setVolume(double volume);

  Future<void> setRate(double rate);

  /// Completes once a frame is ready to display beneath the HUD.
  Future<void> waitUntilFirstFrameRendered();

  /// Whether the backend confirms the active stream is fully seekable.
  Future<bool> isFullySeekable();

  /// Re-queries backend track lists (e.g. after initialization or selection).
  Future<void> refreshTracks() async {}

  /// Selects a video track (or `VideoTrack.auto()` for Auto).
  /// Returns `true` if the backend accepted/performed the selection.
  Future<bool> selectVideoTrack(VideoTrack track);

  /// Selects an audio track (or `AudioTrack.auto()` when supported).
  /// Returns `true` if the backend accepted/performed the selection.
  Future<bool> selectAudioTrack(AudioTrack track);

  /// Selects a subtitle track, external caption data, or `SubtitleTrack.no()`.
  Future<void> setSubtitleTrack(SubtitleTrack track);

  /// Captures the current rendered frame when [supportsScreenshot] is `true`.
  Future<ui.Image?> captureFrame() async => null;

  /// Disposes the underlying engine and cancels all internal listeners.
  Future<void> dispose();

  /// Builds the video surface mounted beneath the shared HUD.
  Widget buildView({
    required GlobalKey<VideoState> videoKey,
    required BoxFit fit,
    Widget Function(VideoController controller, BoxFit fit)? videoViewBuilder,
    EdgeInsets captionPadding = EdgeInsets.zero,
  });
}
