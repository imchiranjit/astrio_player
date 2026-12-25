import 'package:flutter/foundation.dart';

import 'tizen_env_stub.dart'
    if (dart.library.io) 'tizen_env_io.dart'
    as tizen_env;

/// Supported playback engine backends.
enum PlaybackBackendKind { mediaKit, videoPlayer }

/// True for native Android, iOS, and Tizen (which use `video_player` instead
/// of `media_kit`). Mobile web browsers keep the web `media_kit` playback path.
bool usesMobileVideoPlayer({
  required bool isWeb,
  required TargetPlatform platform,
  bool? isTizen,
}) =>
    !isWeb &&
    ((isTizen ?? tizen_env.isTizenEnvironment) ||
        platform == TargetPlatform.android ||
        platform == TargetPlatform.iOS);

/// Selects the playback backend for the current target platform.
///
/// An explicit [hasMediaKitFactory] always routes to `media_kit` so host
/// integrations and tests injecting a [MediaPlayerFactory] keep working.
PlaybackBackendKind selectPlaybackBackend({
  required bool isWeb,
  required TargetPlatform platform,
  bool hasMediaKitFactory = false,
  bool? isTizen,
}) =>
    !hasMediaKitFactory &&
        usesMobileVideoPlayer(
          isWeb: isWeb,
          platform: platform,
          isTizen: isTizen,
        )
    ? PlaybackBackendKind.videoPlayer
    : PlaybackBackendKind.mediaKit;
