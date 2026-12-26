# Astrio Player

A reusable Flutter **package** (not an Android/iOS add-to-app Flutter module).
It uses Flutter's `video_player` on native Android and iOS, and `media_kit` on
Linux, macOS, Windows, and web (including mobile browsers). Both engines sit
behind an internal playback adapter and share the same HLS controllers,
services, models, and player UI.

Version 0.1.0. Private by default (`publish_to: none`). Use Flutter 3.50+
and Dart 3.14+ with the included dependency constraints. For full API,
lifecycle, and backend details, see [DOCUMENTATION.md](DOCUMENTATION.md).

## 1. Install in any Flutter project

Extract the archive so the package directory containing its pubspec.yaml
exists at a known path. Example:

```text
my_app/
├── lib/
├── pubspec.yaml
└── packages/
    └── astrio_player/
        ├── pubspec.yaml
        └── lib/
```

In the consuming application's pubspec.yaml:

```yaml
dependencies:
  flutter:
    sdk: flutter
  astrio_player:
    path: packages/astrio_player
```

Run `flutter pub get` in the consuming app. The player dependencies
(`video_player`, `media_kit`, `media_kit_video`, `media_kit_libs_video`, `dio`,
`flutter_fullscreen`, `material_ui`, and `web`) are resolved transitively. The
host does not need to copy any controller or widget files. On this Flutter SDK
the general-purpose `material_ui` package is the supported Material widget
library.

You can also push the package to a private Git repository and use a Git
dependency with a pinned tag/commit:

```yaml
dependencies:
  astrio_player:
    git:
      url: https://github.com/YOUR_USERNAME/astrio_player.git
      ref: v0.1.0
```

Replace the placeholder URL and tag after you create the repository.

## 2. Initialize once

```dart
import 'package:astrio_player/astrio_player.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  await AstrioPlayer.initialize();
  runApp(const MyApp());
}
```

The initializer calls `WidgetsFlutterBinding.ensureInitialized()`, runs
`MediaKit.ensureInitialized()` on desktop and web (skipping it on native
Android and iOS, which use `video_player`), and attempts to initialize the
optional fullscreen plugin. Call it before constructing the player. If
fullscreen is unavailable, normal bounded playback can still work.

## 3. Use the widget

```dart
AstrioPlayer(
  streamSource: StreamSource(
    title: 'Example video',
    subtitle: 'Episode 1',
    videoUri: Uri.parse('https://your-server.example/master.m3u8'),
    vttUri: Uri.parse('https://your-server.example/thumbnails.vtt'),
    spriteUri: Uri.parse('https://your-server.example/sprite.jpg'),
    httpHeaders: {
      'Authorization': 'Bearer YOUR_ACCESS_TOKEN',
    },
    alternativeHosts: [
      'backup.your-server.example',
    ],
  ),
  config: const AstrioPlayerConfig(
    showBackButton: true,
    fullscreenOnMobile: true,
    cacheSizeBytes: 128 * 1024 * 1024,
  ),
)
```

Use your actual authorized HLS source and headers. The simple form works
without a thumbnail or any special headers:

```dart
AstrioPlayer(
  streamSource: StreamSource.fromUrl('https://your-server.example/master.m3u8'),
)
```

To embed a player in a page, give it bounded constraints:

```dart
AspectRatio(
  aspectRatio: 16 / 9,
  child: AstrioPlayer(
    streamSource: source,
    config: const AstrioPlayerConfig(
      showBackButton: false,
      allowFullscreen: false,
    ),
  ),
)
```

For a dedicated page, put the player inside a Scaffold and use Navigator.push
or your preferred router. Optional onBack and onMessage callbacks let your
app handle navigation and player messages. Without onBack, the player attempts
Navigator.maybePop; it never navigates to a hardcoded route. Native fullscreen
affects the window/system UI rather than resizing an arbitrarily embedded
widget; keep it disabled for in-page players or provide a dedicated route.
Use only one fullscreen-owning player at a time.

## 4. API

### StreamSource

| Field | Type | Required/default |
|---|---|---|
| videoUri | Uri | Required; HTTP(S) HLS |
| title | String | Empty |
| subtitle | String | Empty |
| vttUri | Uri? | Optional |
| spriteUri | Uri? | Optional |
| httpHeaders | Map<String, String> | Empty |
| httpHeadersByOrigin | Map<Uri, Map<String, String>> | Empty |
| alternativeHosts | List<String> | Empty |

`httpHeaders` applies to the video's exact scheme, host, and port. To give a
backup, subtitle server, or thumbnail CDN its own headers, add an entry in
`httpHeadersByOrigin`. An explicit entry replaces the default headers for
that origin. For app-managed fetches, native redirects resolve the headers
again at each hop. On web, app-managed requests with custom headers require a
URL that responds directly. Nested media requests issued by ExoPlayer, AVPlayer, mpv, or browser playback
are governed by those engines. Use trusted playlist and media origins for
authenticated playback. Headers are resolved again when failing over to each
backup candidate.

Pass a new StreamSource to the existing widget to reload if the media URL,
thumbnail URLs, headers or host alternatives change. Changing only the title
or subtitle updates the HUD without reopening the stream. Treat the supplied
headers and hosts collections as immutable; do not mutate them in place.

### AstrioPlayerConfig

| Field | Default | Meaning |
|---|---|---|
| accentColor | null | Use original Astrio dark accent; override with your own Color |
| showBackButton | false | Show optional route navigation |
| showUrlSettings | false | Show in-player URL editor; host can own source changes |
| allowFullscreen | true | Enable optional fullscreen control |
| fullscreenOnMobile | false | Opt into immersive landscape on opening a mobile player |
| restoreOrientations | [] | Orientation policy to restore |
| restoreSystemUiMode | edgeToEdge | System UI mode to restore |
| enableHardwareAcceleration | true | Prefer hardware renderer/decoder (`media_kit` only) |
| hwdec | null | Override `media_kit` decoder; default Linux `vaapi,vaapi-copy,auto-safe`, elsewhere `auto-safe` |
| cacheSizeBytes | 134217728 | In-memory forward and backward packet cache limits in bytes per direction (desktop `media_kit`) |
| enableAdaptiveBitrate | true | Astrio adaptive quality loop for native desktop `media_kit` Auto mode; when `false` on desktop, sets `options/hls-bitrate=min` (mobile uses platform ABR) |
| debugLogging | false | Enable detailed player diagnostics |

### Injection hooks

- `manifestFetcher`: used on all backends for HLS master/variant metadata.
- `playerFactory`: always routes to the `media_kit` adapter (including on Android and iOS) to keep existing custom integrations and tests compatible.
- `videoViewBuilder`: replaces the default `Video` surface on the `media_kit` backend only; it is not invoked on the default mobile `video_player` path.

Configuration settings related to native engine initialization apply on a
new source/player; use widget replacement/key if you need to recreate the
player with different engine or fullscreen settings. A custom orientation
policy should be supplied by the host because Flutter does not expose an
arbitrary previous orientation list for automatic restoration.

### PlayerScreen compatibility

`PlayerScreen` remains an alias for `AstrioPlayer`. To migrate the existing
Astrio app, replace its previous stream model with this re-export (or import
the package model directly) so Dart does not create two unrelated StreamSource
types:

```dart
export 'package:astrio_player/astrio_player.dart' show StreamSource;
```

Also replace old player screen imports with
`package:astrio_player/astrio_player.dart`, pass the original app's authorized
headers explicitly, and enable mobile fullscreen/back button if desired.
The package does not contain your catalog backend or old /home route.

## 5. Platform backends and integration

| Platform | Backend | Notes |
|---|---|---|
| Android (native) | `video_player` (`video_player_android` / ExoPlayer) | Requires `INTERNET` permission (included in example). Uses `VideoFormat.hls` hint, origin-scoped HTTP headers, platform HLS ABR in Auto mode, ExoPlayer track overrides, and standalone or VOD HLS WebVTT captions. |
| iOS (native) | `video_player` (`video_player_avfoundation` / AVPlayer) | HTTPS recommended. Uses origin-scoped HTTP headers, platform HLS ABR in Auto mode, `preferredPeakBitRate` quality selection on iOS 15+, concrete audio tracks, and standalone or VOD HLS WebVTT captions. |
| Linux | `media_kit` (libmpv) | Install `sudo apt install libmpv-dev mpv` if absent. Default `hwdec` is `vaapi,vaapi-copy,auto-safe`. |
| macOS | `media_kit` (libmpv) | Enable `com.apple.security.network.client` in DebugProfile and Release entitlements (included in example). HTTPS recommended. |
| Windows | `media_kit` (libmpv) | Uses standard Flutter runner and `media_kit_libs_video`. |
| Web (including mobile browsers) | `media_kit` (web) | Explicit `!kIsWeb` routing keeps mobile browsers on the existing web playback path. |

### Mobile `video_player` behavior (Android & iOS)

With the resolved `video_player` (`2.14.1` with `video_player_android 2.13.0`
and `video_player_avfoundation 2.12.6`):

- **Quality**: **Auto** delegates HLS adaptation to ExoPlayer/AVPlayer and keeps the master playlist open. Android applies ExoPlayer track overrides and verifies the selected state via `getVideoTracks()`. iOS 15+ applies `preferredPeakBitRate` (labeled `(preferred)`) and refuses bitrate-less tracks; iOS 13–14 exposes no variants. When unavailable, the menu keeps **Quality** showing `Auto` and notifies on tap.
- **Audio**: concrete tracks only (no Auto reset API); selections are verified against `getAudioTracks()`. When unsupported or empty, the menu keeps **Audio** showing `Unavailable` and notifies on tap.
- **Subtitles**: `video_player` has no API for embedded/in-band subtitle selection. For `#EXT-X-MEDIA:TYPE=SUBTITLES` entries with a URI, Astrio loads standalone `WEBVTT`/`SRT` files and also fetches/merges **VOD HLS WebVTT subtitle playlists** (`#EXTM3U` with `#EXT-X-ENDLIST` or `#EXT-X-PLAYLIST-TYPE:VOD`) with origin-scoped headers, caching assembled captions per session and rendering them above the HUD footer. Live, encrypted, or non-WebVTT playlists show a clear notice. When no URI-bearing subtitle renditions exist, the menu keeps **Subtitles** showing `Unavailable` and notifies on tap.
- **Recovery**: confirmed VOD-to-VOD failover preserves and restores the previous playback position; live failover starts at the backend's live position.
- **Desktop options**: `cacheSizeBytes`, `enableHardwareAcceleration`, `hwdec`, mpv demuxer flags, and Astrio's desktop adaptation loop do not apply on mobile `video_player`.

### Desktop & web `media_kit` integration

- Linux newer Flutter/Wayland: the existing EGL-context rendering patch is
  an upstream `media_kit_video` dependency issue, not something this Dart
  package can repair. Your existing Astrio project already has a patched
  plugin. To reuse that patch in another host or the example, add a local
  **host-app-level** `pubspec_overrides.yaml`:
  ```yaml
  dependency_overrides:
    media_kit_video:
      path: /absolute/path/to/media-kit-egl-test/media_kit_video
  ```
  Change the path to your own clone. The archive does not redistribute the
  patched plugin or contain machine-specific dependency overrides.
- Web: playback depends on browser/`media_kit`'s HTML media path. Native FFmpeg
  demuxer settings, packet caching, VAAPI and arbitrary custom headers
  do not apply to web. HLS with unusual URL suffixes / separate tracks may
  need browser-compatible server delivery. Do not weaken browser security.

On desktop (`media_kit`), behaviors depend on the version of libmpv/FFmpeg,
supported codecs, graphics device and platform permissions. Desktop HLS packet
caching uses memory, so there is no playback cache file that grows during a long
session.
The default budget is 128 MiB per direction. Hosts can reduce
`cacheSizeBytes` to trade cache size for memory use. The legacy
`diskCache` argument is deprecated. For seekable native HLS
VOD with a recognized bitrate ladder, **Auto** starts at the lowest bitrate
when the first two renditions support an aligned switch. It starts in the
middle of the ladder when that check fails. Auto lowers quality as the buffer
drains and waits longer before retrying a quality that caused another stall.
During normal playback, Auto switches compatible renditions at the next
aligned segment without reopening the master playlist. The change is
scheduled inside that segment to account for mpv's preroll. If playback is
already stalled, Auto can downgrade immediately by reopening the stream
and holding the last picture when the video output can capture it.
A custom `manifestFetcher` must supply both the master and variant media
playlists for scheduled switches.
Live streams use the playback engine's selection. When recovering a live
stream, the player opens at the engine's default live position because the
old DVR offset may refer to different content in the new window.
Choosing a quality manually pauses adaptation. Set
`AstrioPlayerConfig(enableAdaptiveBitrate: false)`
to use mpv's default selection without adaptive switching. On web, **Auto**
uses the browser's HLS playback behavior.

Official references:
- https://docs.flutter.dev/packages-and-plugins/developing-packages
- https://pub.dev/packages/video_player
- https://pub.dev/packages/media_kit
- https://mpv.io/manual/stable/

## 6. Example and tests

The example has Flutter-generated runner projects for Linux, Android,
Windows, macOS, iOS and web. Its source editor accepts a stream URL/title,
optional thumbnail URLs, editable HTTP header JSON and trusted backup hosts.

```bash
cd astrio_player/example
flutter pub get
flutter run -d linux
```

No example content or credentials are bundled. Enter your own authorized
stream. For other platforms select the corresponding Flutter device.

From the package root:

```bash
flutter pub get
dart analyze lib test tool
flutter test
```

Validation performed: `dart analyze lib test tool` reports no issues, and
`flutter test` passes all 41 tests (including backend routing, mobile
`video_player` adapter/widget regression tests, VOD HLS WebVTT subtitle
assembly, recovery, HUD compact/large-text layout, subtitles, HTTP header
scoping, and HLS adaptation/timeline/segment tests). Real-device playback,
hardware acceleration, authenticated nested HLS requests, platform track
switching, and browser HLS/CORS behavior still need verification on target
Android, iOS, desktop, and web devices.

Note: `tool/player_parser_checks.dart` imports Flutter's `dart:ui` indirectly
and cannot be invoked with standalone Dart.

## 7. Directory structure

```text
astrio_player/
├── lib/
│   ├── astrio_player.dart          # public import
│   └── src/
│       ├── player_screen.dart
│       ├── player_initialization.dart
│       ├── controllers/
│       ├── models/
│       ├── services/
│       └── widgets/
├── example/
├── test/
├── tool/
├── pubspec.yaml
├── DOCUMENTATION.md
└── README.md
```

Key internal files include the playback backend router and adapters
(`services/playback_backend.dart`, `services/playback_adapter.dart`,
`services/media_kit_playback_adapter.dart`,
`services/video_player_playback_adapter.dart`) and the VOD HLS WebVTT subtitle
loader (`services/hls_webvtt_subtitles.dart`). The controller parts share an
internal library so the single serialized command queue, load-generation
identity and private session state stay coordinated. Public consumers import
only `package:astrio_player/astrio_player.dart`. Do not import controller parts
directly; their implementation is internal.
