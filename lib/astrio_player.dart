/// Reusable, authorized HLS playback widget and source/configuration models.
library;

export 'src/models/stream_source.dart';
export 'src/models/astrio_player_config.dart';
export 'src/player_initialization.dart' show initializeAstrioPlayer;
export 'src/player_screen.dart'
    show AstrioPlayer, PlayerScreen, MediaPlayerFactory, HlsManifestFetcher;
export 'src/models/hls_variant.dart';
export 'src/models/hls_rendition.dart';
export 'src/models/vtt_thumbnail_cue.dart';
export 'src/services/hls_manifest_service.dart'
    show
        parseHlsMasterPlaylist,
        parseHlsAudioRenditions,
        parseHlsSubtitleRenditions,
        buildSubtitleOptions,
        hlsSubtitleTracks;
export 'src/services/stream_uri_service.dart' show parseHlsStreamUri;
export 'src/services/thumbnail_service.dart'
    show parseVttThumbnailCues, ThumbnailService;
