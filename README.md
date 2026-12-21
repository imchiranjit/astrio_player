# Astrio Player

A reusable Flutter **package** (not an Android/iOS add-to-app Flutter module).
The package includes the refactored Astrio HLS playback engine, controllers,
services, models and player UI.

Version 0.1.0. Private by default (`publish_to: none`). Use Flutter 3.50+
and Dart 3.14+ with the included dependency constraints.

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

Run `flutter pub get` in the consuming app. The player dependencies (media_kit,
media_kit_video, media_kit_libs_video, dio, flutter_fullscreen, material_ui and
path_provider) are resolved transitively. The host does not need to copy any
controller or widget files. On this Flutter SDK the general-purpose material_ui
package is the supported Material widget library.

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

The initializer calls WidgetsFlutterBinding.ensureInitialized(),
MediaKit.ensureInitialized(), and attempts to initialize the optional
fullscreen plugin. Call it before constructing the player. If fullscreen
is unavailable, normal bounded playback can still work.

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
    diskCache: true,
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
| alternativeHosts | List<String> | Empty |

The attached original model is retained in name and field structure. The two
thumbnail URIs are nullable and no third-party Origin/Referer/User-Agent
defaults are built in. The host may pass its own headers explicitly,
including authorized bearer tokens or cookies. Use HTTPS, provide only
trusted backup/CDN/thumbnail origins, and avoid exposing sensitive headers
in logs. Browsers cannot set all headers on HTML media elements: CORS,
browser-managed headers, credentials and autoplay policies still apply.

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
| enableHardwareAcceleration | true | Prefer hardware renderer/decoder |
| hwdec | null | Override decoder; default Linux vaapi-copy, elsewhere auto-safe |
| diskCache | true | Store native packet cache in the application cache directory |
| cacheSizeBytes | 134217728 | Forward and backward cache limits each, bytes |
| enableAdaptiveBitrate | true | Adjust quality during native HLS playback in Auto mode |
| debugLogging | false | Enable detailed native player diagnostics |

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

## 5. Native platform integration

- Android: the consuming app requires INTERNET permission in
  android/app/src/main/AndroidManifest.xml (included in example).
- Linux Ubuntu/Debian: media_kit uses system libmpv. Install with
  `sudo apt install libmpv-dev mpv` if it is absent.
- Linux newer Flutter/Wayland: the existing EGL-context rendering patch is
  an upstream media_kit_video dependency issue, not something this Dart
  package can repair. Your existing Astrio project already has a patched
  plugin. To reuse that patch in another host or the example, add a local
  **host-app-level** pubspec_overrides.yaml:
  ```yaml
  dependency_overrides:
    media_kit_video:
      path: /absolute/path/to/media-kit-egl-test/media_kit_video
  ```
  Change the path to your own clone. The archive does not redistribute the
  patched plugin or contain machine-specific dependency overrides.
- macOS: enable com.apple.security.network.client in DebugProfile and Release
  entitlements (included in example). iOS/macOS HTTPS is recommended;
  insecure HTTP may be blocked by platform transport security.
- Windows/iOS/Android/macOS: use normal Flutter platform setup; their native
  media dependencies are supplied by media_kit_libs_video.
- Web: playback depends on browser/media_kit's HTML media path. Native FFmpeg
  demuxer settings, packet disk caching, VAAPI and arbitrary custom headers
  do not apply to web. HLS with unusual URL suffixes / separate tracks may
  need browser-compatible server delivery. Do not weaken browser security.

Native behaviors depend on the version of libmpv/FFmpeg, supported codecs,
graphics device and platform permissions. Disk caching stores temporary
player packets, not a permanent offline download. MPV's automatic quality
selection chooses the starting quality. During playback, **Auto** lowers
quality when the buffer is draining or playback stalls and raises it after
the buffer stays healthy. This works on seekable native HLS streams with
multiple advertised bitrates and bitrate metadata exposed by mpv.
Each switch reopens the master playlist, resumes at the previous position,
and reapplies available track selections. You may see a brief interruption.
Choosing a quality manually pauses adaptation. Set
`AstrioPlayerConfig(enableAdaptiveBitrate: false)`
to use mpv's default selection without adaptive switching. On web, **Auto**
uses the browser's HLS playback behavior.

Official references:
- https://docs.flutter.dev/packages-and-plugins/developing-packages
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
dart --packages=.dart_tool/package_config.json tool/player_parser_checks.dart
```

Validation performed: independent offline dependency resolution and static
analysis of the package and example; 12 standalone parser regression checks.
Widget and model tests are included; the Flutter test runner was blocked
by the sandbox denying its localhost server socket, so these tests could not
execute. Actual live playback, hardware acceleration,
track switches, disk cache writes and platform runner builds need to be
verified on a device. No integration with the original project was attempted
or applied.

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
└── README.md
```

The controller parts share an internal library so the single serialized
native command queue, load-generation identity and private session state stay
coordinated. Public consumers import only
`package:astrio_player/astrio_player.dart`. Do not import controller parts
directly; their implementation is internal.
