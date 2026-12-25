import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Configuration for a player instance; the parent app owns navigation and
/// system UI. Native engine settings apply when a new source is opened.
@immutable
class AstrioPlayerConfig {
  const AstrioPlayerConfig({
    this.accentColor,
    this.showBackButton = false,
    this.showUrlSettings = false,
    this.allowFullscreen = true,
    this.fullscreenOnMobile = false,
    this.restoreOrientations = const [],
    this.restoreSystemUiMode = SystemUiMode.edgeToEdge,
    this.enableHardwareAcceleration = true,
    this.hwdec,
    @Deprecated('Packet caching always uses memory. Remove this argument.')
    bool diskCache = false,
    this.cacheSizeBytes = 128 * 1024 * 1024,
    this.enableAdaptiveBitrate = true,
    this.debugLogging = false,
  }) : assert(cacheSizeBytes > 0);

  /// If omitted, derive the player accent from Astrio's original dark scheme.
  final Color? accentColor;
  final bool showBackButton;
  final bool showUrlSettings;
  final bool allowFullscreen;

  /// Opt in to landscape and immersive fullscreen upon opening on mobile.
  final bool fullscreenOnMobile;

  /// Orientation policy to restore on leaving player-requested mobile fullscreen.
  final List<DeviceOrientation> restoreOrientations;
  final SystemUiMode restoreSystemUiMode;
  final bool enableHardwareAcceleration;

  /// Override media_kit hwdec, e.g. 'vaapi-copy', 'auto-safe' or 'no'.
  final String? hwdec;
  @Deprecated('Packet caching always uses memory.')
  bool get diskCache => false;

  /// Native forward and backward in-memory demuxer limits, in bytes, each.
  final int cacheSizeBytes;

  /// Adapt native HLS quality when the player is set to Auto.
  final bool enableAdaptiveBitrate;

  final bool debugLogging;
}
