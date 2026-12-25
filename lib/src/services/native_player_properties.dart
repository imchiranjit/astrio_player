import 'package:media_kit/media_kit.dart';
import 'package:flutter/foundation.dart';

import 'native_player_properties_stub.dart'
    if (dart.library.io) 'native_player_properties_io.dart'
    as platform;

Future<String> readNativePlayerProperty(Player player, String name) =>
    platform.readNativePlayerProperty(player, name);

Future<void> setNativePlayerProperty(
  Player player,
  String name,
  String value,
) => platform.setNativePlayerProperty(player, name, value);

/// The controller serializes operations for each player. Opening or retiring
/// one native player must not hold media_kit's lock for every other player.
Future<void> openPlayer(Player player, Media media, {bool play = true}) =>
    platform.openPlayer(player, media, play: play);

Future<void> disposePlayer(Player player) => platform.disposePlayer(player);

/// Configure the native playback engine before opening a source.
/// Web uses its browser playback engine instead.
Future<void> configureNativePlayer(
  Player player, {
  required int cacheSizeBytes,
}) async {
  if (!kIsWeb && player.platform is NativePlayer) {
    // media_kit defaults to mpv's append-only file cache. The demuxer limits
    // constrain packet queues in memory, but cannot constrain that file.
    await setNativePlayerProperty(player, 'cache-on-disk', 'no');
    final diskCache = await readNativePlayerProperty(
      player,
      'options/cache-on-disk',
    );
    if (diskCache == 'no') {
      final limit = cacheSizeBytes.toString();
      await Future.wait([
        setNativePlayerProperty(player, 'demuxer-max-bytes', limit),
        setNativePlayerProperty(player, 'demuxer-max-back-bytes', limit),
        setNativePlayerProperty(player, 'cache', 'yes'),
      ]);
    } else {
      // If an embedded build does not accept cache-on-disk, disable caching
      // before opening media rather than leaving its file cache active.
      await setNativePlayerProperty(player, 'cache', 'no');
      if (await readNativePlayerProperty(player, 'options/cache') != 'no') {
        debugPrint(
          '[Player] Warning: could not verify native disk cache is disabled',
        );
      } else {
        debugPrint('[Player] Native packet cache disabled');
      }
    }
  }
  // This screen receives HLS URLs only. Their extensions (and the
  // extensions of nested playlists and media segments) may be arbitrary.
  // Select the HLS demuxer explicitly instead of guessing from the URL.
  if (!kIsWeb) {
    try {
      await Future.wait([
        setNativePlayerProperty(player, 'demuxer', 'lavf'),
        setNativePlayerProperty(player, 'demuxer-lavf-format', 'hls'),
        setNativePlayerProperty(player, 'demuxer-lavf-allow-mimetype', 'no'),
        // Use payload-based segment detection, not extension matching.
        // Restrict this remote HLS player to HTTP(S) and the protocols
        // needed for transport and standard encrypted HLS segments.
        // Retain FFmpeg's normal local-file extension restrictions.
        setNativePlayerProperty(
          player,
          'demuxer-lavf-o',
          'extension_picky=0,'
              'protocol_whitelist=[http,https,tcp,tls,crypto]',
        ),
        // Recover from transient HTTP(S) drops instead of failing immediately,
        // and bound dead-socket hangs so failover can trigger promptly.
        setNativePlayerProperty(
          player,
          'stream-lavf-o',
          'reconnect=1,reconnect_streamed=1,reconnect_delay_max=5',
        ),
        setNativePlayerProperty(player, 'network-timeout', '15'),
      ]);

      final options = await readNativePlayerProperty(player, 'demuxer-lavf-o');
      debugPrint('[Player] HLS demuxer options: $options');
    } on Object catch (error) {
      debugPrint('[Player] HLS demuxer configuration failed: $error');
    }
  }

  // HLS/WebVTT can replay cached subtitle packets after a seek in libmpv.
  // Clear the subtitle cache across seeks (upstream mpv issue #17338).
  if (!kIsWeb) {
    try {
      await setNativePlayerProperty(player, 'sub-clear-on-seek', 'yes');

      // Some builds expose this option only via the options/ property.
      var enabled = await readNativePlayerProperty(
        player,
        'options/sub-clear-on-seek',
      );
      if (enabled != 'yes') {
        await setNativePlayerProperty(
          player,
          'options/sub-clear-on-seek',
          'yes',
        );
        enabled = await readNativePlayerProperty(
          player,
          'options/sub-clear-on-seek',
        );
      }
      debugPrint(
        '[Player] sub-clear-on-seek: ${enabled.isEmpty ? 'unavailable' : enabled}',
      );
    } on Object catch (error) {
      debugPrint('[Player] Subtitle cache option unavailable: $error');
    }
  }
}
