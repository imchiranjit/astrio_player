import 'package:media_kit/media_kit.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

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

/// Configure the native playback engine before opening a source.
/// Web uses its browser playback engine instead.
Future<void> configureNativePlayer(
  Player player, {
  required bool Function() isCurrent,
  required bool diskCache,
}) async {
  // media_kit enables on-disk caching by default. libmpv may have
  // no implicit cache directory in embedded mode, so provide the
  // platform's writable application cache directory explicitly.
  // Do this for every native player before opening any media.
  if (!kIsWeb && player.platform is NativePlayer && !diskCache) {
    try {
      await setNativePlayerProperty(player, 'cache', 'yes');
      await setNativePlayerProperty(player, 'cache-on-disk', 'no');
    } on Object catch (error) {
      debugPrint('[Player] Memory cache configuration failed: $error');
    }
  }
  if (!kIsWeb && player.platform is NativePlayer && diskCache) {
    try {
      final cacheDir = await getApplicationCacheDirectory();
      await cacheDir.create(recursive: true);
      if (!isCurrent()) return;

      await setNativePlayerProperty(player, 'cache', 'yes');
      await setNativePlayerProperty(player, 'demuxer-cache-dir', cacheDir.path);
      await setNativePlayerProperty(player, 'cache-on-disk', 'yes');

      // NativePlayer.setProperty does not expose mpv's return code,
      // so check the actual configuration rather than assuming success.
      final diskCache = await readNativePlayerProperty(
        player,
        'options/cache-on-disk',
      );
      final configuredDir = await readNativePlayerProperty(
        player,
        'options/demuxer-cache-dir',
      );
      if (diskCache != 'yes' || configuredDir != cacheDir.path) {
        debugPrint(
          '[Player] Disk cache configuration could not be verified '
          '(enabled: $diskCache, directory: $configuredDir).',
        );
      } else {
        debugPrint('[Player] Disk cache configured: $configuredDir');
      }
    } on Object catch (error) {
      // Do not disable disk caching or stop playback solely because
      // the cache directory could not be configured.
      debugPrint('[Player] Disk cache configuration failed: $error');
    }
  }
  // This screen receives HLS URLs only. Their extensions (and the
  // extensions of nested playlists and media segments) may be arbitrary.
  // Select the HLS demuxer explicitly instead of guessing from the URL.
  if (!kIsWeb) {
    try {
      await setNativePlayerProperty(player, 'demuxer', 'lavf');
      await setNativePlayerProperty(player, 'demuxer-lavf-format', 'hls');
      await setNativePlayerProperty(
        player,
        'demuxer-lavf-allow-mimetype',
        'no',
      );

      // Use payload-based segment detection, not extension matching.
      // Restrict this remote HLS player to HTTP(S) and the protocols
      // needed for transport and standard encrypted HLS segments.
      // Retain FFmpeg's normal local-file extension restrictions.
      await setNativePlayerProperty(
        player,
        'demuxer-lavf-o',
        'extension_picky=0,'
            'protocol_whitelist=[http,https,tcp,tls,crypto]',
      );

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
