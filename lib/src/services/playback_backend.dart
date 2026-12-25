import 'package:flutter/foundation.dart';

/// Supported playback engine backends.
enum PlaybackBackendKind { mediaKit, videoPlayer }

/// True only for native Android and iOS. Mobile web browsers keep the web
/// `media_kit` playback path.
bool usesMobileVideoPlayer({
  required bool isWeb,
  required TargetPlatform platform,
}) =>
    !isWeb &&
    (platform == TargetPlatform.android || platform == TargetPlatform.iOS);

/// Selects the playback backend for the current target platform.
///
/// An explicit [hasMediaKitFactory] always routes to `media_kit` so host
/// integrations and tests injecting a [MediaPlayerFactory] keep working.
PlaybackBackendKind selectPlaybackBackend({
  required bool isWeb,
  required TargetPlatform platform,
  bool hasMediaKitFactory = false,
}) =>
    !hasMediaKitFactory &&
        usesMobileVideoPlayer(isWeb: isWeb, platform: platform)
    ? PlaybackBackendKind.videoPlayer
    : PlaybackBackendKind.mediaKit;
