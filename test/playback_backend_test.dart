import 'package:astrio_player/src/services/playback_backend.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('usesMobileVideoPlayer matches only native Android and iOS', () {
    expect(
      usesMobileVideoPlayer(isWeb: false, platform: TargetPlatform.android),
      isTrue,
    );
    expect(
      usesMobileVideoPlayer(isWeb: false, platform: TargetPlatform.iOS),
      isTrue,
    );

    for (final platform in const [
      TargetPlatform.linux,
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.fuchsia,
    ]) {
      expect(
        usesMobileVideoPlayer(isWeb: false, platform: platform),
        isFalse,
        reason: 'Desktop/other platform $platform must stay on media_kit',
      );
    }

    for (final platform in TargetPlatform.values) {
      expect(
        usesMobileVideoPlayer(isWeb: true, platform: platform),
        isFalse,
        reason: 'Web ($platform) must keep the existing web backend',
      );
    }
  });

  test('selectPlaybackBackend respects web check and media_kit factory', () {
    expect(
      selectPlaybackBackend(isWeb: false, platform: TargetPlatform.android),
      PlaybackBackendKind.videoPlayer,
    );
    expect(
      selectPlaybackBackend(isWeb: false, platform: TargetPlatform.iOS),
      PlaybackBackendKind.videoPlayer,
    );
    expect(
      selectPlaybackBackend(isWeb: true, platform: TargetPlatform.android),
      PlaybackBackendKind.mediaKit,
    );
    expect(
      selectPlaybackBackend(isWeb: true, platform: TargetPlatform.iOS),
      PlaybackBackendKind.mediaKit,
    );
    expect(
      selectPlaybackBackend(isWeb: false, platform: TargetPlatform.linux),
      PlaybackBackendKind.mediaKit,
    );
    expect(
      selectPlaybackBackend(isWeb: false, platform: TargetPlatform.macOS),
      PlaybackBackendKind.mediaKit,
    );
    expect(
      selectPlaybackBackend(isWeb: false, platform: TargetPlatform.windows),
      PlaybackBackendKind.mediaKit,
    );
    expect(
      selectPlaybackBackend(
        isWeb: false,
        platform: TargetPlatform.android,
        hasMediaKitFactory: true,
      ),
      PlaybackBackendKind.mediaKit,
    );
    expect(
      selectPlaybackBackend(
        isWeb: false,
        platform: TargetPlatform.iOS,
        hasMediaKitFactory: true,
      ),
      PlaybackBackendKind.mediaKit,
    );
  });
}
