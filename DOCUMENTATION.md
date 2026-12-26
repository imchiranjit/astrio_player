# Astrio Player

Astrio Player 0.1.0 is a reusable Flutter widget for HTTP(S) HLS playback. It uses Flutter's `video_player` on native Android and iOS, and `media_kit` on Linux, macOS, Windows, and web (including mobile browsers). Both engines sit behind an internal playback adapter and share the same HUD, controls, HLS metadata parsing, source failover, and optional WebVTT seek previews. This guide covers the player package and its integration points.

## Contents

- [Install and embed](#install-and-embed)
- [Widget and configuration API](#widget-and-configuration-api)
- [Stream sources and HTTP headers](#stream-sources-and-http-headers)
- [Playback controls and layout](#playback-controls-and-layout)
- [Session lifecycle and recovery](#session-lifecycle-and-recovery)
- [HLS discovery and quality selection](#hls-discovery-and-quality-selection)
- [Audio and subtitles](#audio-and-subtitles)
- [Seek thumbnails](#seek-thumbnails)
- [Backend map and platform behavior](#backend-map-and-platform-behavior)
- [Public parser and model reference](#public-parser-and-model-reference)
- [Source map and validation](#source-map-and-validation)
- [Troubleshooting](#troubleshooting)

## Install and embed

The package declares Flutter `>=3.50.0` and Dart `>=3.14.0 <4.0.0`. It is private by default. Add it to a consuming Flutter app using a local path or a pinned private Git dependency.

```yaml
dependencies:
  flutter:
    sdk: flutter
  astrio_player:
    path: packages/astrio_player
```

Run `flutter pub get` in the host. The player declares `video_player`, `media_kit`, `media_kit_video`, `media_kit_libs_video`, `dio`, `flutter_fullscreen`, `material_ui`, and `web` in [pubspec.yaml](pubspec.yaml).

Initialize before mounting any player. Both initialization entry points share a cached future. They ensure Flutter binding, initialize `media_kit` on desktop and web (skipping it on native Android and iOS), then attempt fullscreen initialization. A fullscreen initialization exception is logged, and the widget can still play within its layout bounds.

```dart
import 'package:astrio_player/astrio_player.dart';
import 'package:flutter/widgets.dart';

Future<void> runPlaybackApp(Widget app) async {
  await AstrioPlayer.initialize();
  runApp(app);
}

Widget embeddedPlayer(String url) {
  return AspectRatio(
    aspectRatio: 16 / 9,
    child: AstrioPlayer(
      streamSource: StreamSource.fromUrl(url, title: 'Example stream'),
      config: const AstrioPlayerConfig(allowFullscreen: false),
    ),
  );
}
```

Mount the player under the app's themed widget tree with a `MediaQuery`, text direction and a navigator if using the built-in dialogs or back navigation. Provide finite width and height. In a scrollable layout, an `AspectRatio` within a bounded width or a sized container supplies the missing dimension. For a dedicated route, place the player within a bounded page body. `PlayerScreen` is a compatibility alias for `AstrioPlayer`. Use the package's `StreamSource` type in host integrations.

## Widget and configuration API

Import `package:astrio_player/astrio_player.dart`. The playback controllers are internal. The supported widget integration points are below.

| Argument or method | Type and behavior |
| --- | --- |
| `key` | Optional Flutter widget identity. Change it when the host wants a fresh player state. |
| `streamSource` | Required `StreamSource`. A valid source opens with playback requested. |
| `config` | `AstrioPlayerConfig`, default `const AstrioPlayerConfig()`. |
| `onBack` | Optional `VoidCallback`. Invoked by the player's back action after scheduling any fullscreen restoration. Otherwise the action calls the nearest navigator's `maybePop`, if present. |
| `onMessage` | Optional `ValueChanged<String>` for player notices such as rejected commands or unavailable tracks. The fallback uses a snackbar when a scaffold and messenger are available, or logs when there is no scaffold. Startup and terminal playback states are displayed in the player panel. |
| `playerFactory` | Optional `MediaPlayerFactory`, a zero-argument function returning `({Player player, VideoController controller})`. Supply a fresh pair on each invocation. The widget configures, opens, observes, and disposes the player it receives. The factory controls construction options. Passing `playerFactory` always routes to the `media_kit` adapter (including on Android and iOS) to preserve compatibility with existing custom integrations and tests. |
| `videoViewBuilder` | Optional `Widget Function(VideoController controller, BoxFit fit)`. Replaces the default `Video` surface on the `media_kit` backend (desktop, web, or when `playerFactory` is supplied) while retaining Astrio's UI. The custom surface should honor the supplied fit and owns its subtitle layout. Positive playback position can satisfy startup readiness on this path once the open operation completes. On the default mobile `video_player` path, there is no `media_kit_video` `VideoController`, so `videoViewBuilder` is not invoked. |
| `manifestFetcher` | Optional `HlsManifestFetcher`, defined as `Future<String?> Function(Uri uri, Map<String, String> headers)`. Replaces app-managed manifest fetching on both backends. It may receive the master and multiple variant media URLs. Returning `null` makes that metadata unavailable. Playback still opens separately through the active playback engine (`video_player` or `media_kit`). |
| `AstrioPlayer.initialize()` | Static `Future<void>` alias for the top-level `initializeAstrioPlayer()`. |

The default surface renders `VideoPlayer` beneath a `FittedBox` on native Android/iOS, or `Video` with `NoVideoControls` on `media_kit`. Astrio provides its own HUD across all platforms. Hosts can replace the source, handle messages and navigation, and inject the engine or surface on `media_kit` targets using the arguments above. The widget exposes no public imperative playback controller or position stream.

### Configuration fields

| Field | Type | Default | Effect |
| --- | --- | --- | --- |
| `accentColor` | `Color?` | `null` | Overrides the Astrio dark color scheme's accent for controls, indicators, and dialogs. |
| `showBackButton` | `bool` | `false` | Enables the back action in the header or compact settings menu. |
| `showUrlSettings` | `bool` | `false` | Enables the in-player URL editor and applicable empty-state actions. |
| `allowFullscreen` | `bool` | `true` | Enables fullscreen integration when the optional plugin initialized. |
| `fullscreenOnMobile` | `bool` | `false` | Requests landscape and immersive fullscreen at mount on native Android and iOS when fullscreen is enabled. |
| `restoreOrientations` | `List<DeviceOrientation>` | `[]` | Host orientation policy restored after a player-initiated mobile orientation change. |
| `restoreSystemUiMode` | `SystemUiMode` | `edgeToEdge` | System UI mode supplied when restoring fullscreen and mobile orientation. |
| `enableHardwareAcceleration` | `bool` | `true` | Enables the default video controller's acceleration preference. When disabled, decoder selection is forced to `no`. |
| `hwdec` | `String?` | `null` | Overrides the default decoder preference when acceleration is enabled. Defaults to `vaapi,vaapi-copy,auto-safe` on Linux and `auto-safe` elsewhere. |
| `cacheSizeBytes` | `int` | `128 * 1024 * 1024` | Positive native packet-cache limit in bytes per direction. |
| `enableAdaptiveBitrate` | `bool` | `true` | Enables the package's native desktop Auto bitrate logic. When `false` on native desktop `media_kit`, sets `options/hls-bitrate=min`. |
| `debugLogging` | `bool` | `false` | Default player uses MPV info logs and forwards the log stream when enabled. The default engine log level otherwise uses warning. |
| `diskCache` | Deprecated `bool` argument and getter | `false` | Legacy compatibility. The argument has no effect and the getter always returns `false`. |

Source comparison triggers an automatic reload. Updating configuration or an injected callback alone does not reopen the engine. Engine creation options are applied when a new player pair is created. Fullscreen registration and mobile startup fullscreen are evaluated at mount. Use a fresh key when a configuration change requires a new initialization lifecycle.

## Stream sources and HTTP headers

| `StreamSource` field | Type | Default |
| --- | --- | --- |
| `videoUri` | `Uri` | Required |
| `title`, `subtitle` | `String` | Empty strings |
| `vttUri`, `spriteUri` | `Uri?` | `null` |
| `alternativeHosts` | `List<String>` | Empty |
| `httpHeaders` | `Map<String, String>` | Empty |
| `httpHeadersByOrigin` | `Map<Uri, Map<String, String>>` | Empty |

`StreamSource.fromUrl(url, ...)` builds the same model with string `vttUrl` and `spriteUrl` arguments in place of the URI fields. It calls `Uri.parse` for supplied strings. The widget separately validates the video location using `parseHlsStreamUri`. URI validation requires HTTP(S), a host and empty user info. Any path suffix is accepted. Supply actual HLS content at the URL and use `parseHlsStreamUri` first when accepting arbitrary user input.

The widget compares video, VTT and sprite URIs, the ordered backup list, and the contents of both header maps when it receives a new source. Changing any of those values reloads the stream and refreshes preview discovery. A title or subtitle update refreshes the HUD without reopening media. Pass fresh collections for updates because the model retains the supplied references.

### Header lookup

`source.headersFor(uri)` looks for an explicit entry with the same scheme, host, and effective port. The first matching entry supplies the complete header set. An empty explicit set suppresses the default headers for that origin. When there is no explicit entry, `httpHeaders` applies only to the source video's origin. Other origins receive an empty map. Paths and query strings play no part in matching.

```dart
final source = StreamSource.fromUrl(
  'https://media.example.com/vod/master.m3u8',
  title: 'Example feature',
  subtitle: 'Episode 1',
  vttUrl: 'https://images.example.com/vod/preview.vtt',
  spriteUrl: 'https://images.example.com/vod/sprite.jpg',
  alternativeHosts: ['backup.example.com'],
  httpHeaders: {'Authorization': 'Bearer PRIMARY_TOKEN'},
  httpHeadersByOrigin: {
    Uri.parse('https://backup.example.com'): {
      'Authorization': 'Bearer BACKUP_TOKEN',
    },
    Uri.parse('https://images.example.com'): {
      'Authorization': 'Bearer PREVIEW_TOKEN',
    },
  },
);
```

Each backup can be a hostname, a host with port, or a full HTTP(S) origin. A host written without a scheme inherits the primary scheme. The player replaces the primary URI's scheme, host and port, preserving its media path, query and fragment. A backup without an explicit port uses its scheme's default. Invalid or empty entries and duplicate candidate URLs are skipped. Backup paths in full URLs do not override the media path. The same mechanism builds a separate candidate list for the thumbnail VTT.

### Request paths and redirects

| Request | Owner and behavior |
| --- | --- |
| Main playback open | On native Android and iOS, Astrio creates `VideoPlayerController.networkUrl(uri, formatHint: VideoFormat.hls, httpHeaders: source.headersFor(uri))`. On desktop and web, it supplies `Media(uri, httpHeaders: source.headersFor(uri))`. ExoPlayer, AVPlayer, mpv, or the browser handles nested playlist, segment, and rendition traffic. Headers are resolved again for each backup candidate. |
| Master and variant metadata | Uses the scoped HTTP client unless `manifestFetcher` is supplied. Built-in requests parse relative URLs against the effective response URI. |
| Custom manifest fetcher | Receives the headers for the requested URI and returns only text. Relative references resolve against the requested URI. The hook owns any redirect handling it performs. |
| Preview VTT and scoped subtitle text | Managed by Astrio's scoped HTTP client. |
| Seek-preview images | Headerless images use Flutter `NetworkImage`. Images with headers are fetched as bytes. That path scopes the image's selected headers to its own origin and sends an empty map after an origin change. |

The scoped client uses Dio with a 6-second connection timeout and a 10-second receive timeout. It accepts successful responses and follows HTTP 301, 302, 303, 307 and 308, up to five redirects on the manual redirect path. Each new URI must pass the HTTP(S) URI check, and headers are resolved again after each redirect. Text is decoded as UTF-8. On web, requests with app-supplied headers use browser fetch with redirects rejected and a 10-second abort timeout. Browser origin and CORS rules apply. Verify header propagation for authenticated nested media against the actual playback engine.

### In-player URL editor

When enabled, the editor shows the active URL and accepts a valid HTTP(S) replacement. If the origin of the original video has configured headers, a different origin requires a new `StreamSource` from the host. Loading from the dialog creates a single-candidate session. Changing the URI clears existing preview cues. The dialog changes only the internal session, so the widget still takes its title, subtitle and header policy from the host source. **Clear** retires the session, resets the active video and preview state, and displays the empty panel. **Cancel** leaves playback in place.

## Playback controls and layout

| Control | Behavior |
| --- | --- |
| Play / pause | Requests autoplay on a fresh open. The UI follows engine events while the controller tracks whether playback is intended, including during buffering and recovery. |
| Rewind / forward | Jumps 10 seconds when duration is positive. Compact layouts can move these actions into settings. |
| Seek bar | Displays elapsed position and buffered extent within the duration. A drag previews the target, and finishing commits the seek. Tapping can seek directly. |
| Time display | Shows remaining time at the right of the seek bar by default; tapping toggles between remaining and elapsed / total. Shows a red dot and `Live` for a classified live stream or when duration is unavailable. |
| Mute / volume | Toggles mute (restoring the previous non-zero volume). On desktop, hovering Mute reveals a continuous 0–100 volume slider. |
| Speed | Horizontal picker with `0.5×`, `1×`, `1.25×`, `1.5×`, and `2×` stops. The displayed selection follows the engine's rate event. |
| Audio, subtitles & quality | Desktop (`≥ 900 px`) exposes a combined two-column **Audio & subtitles** panel, speed button, and quality button in the bottom bar; Settings retains quality, audio, subtitles, speed, fill/fit, lock, URL settings, and displaced controls. Mobile landscape places Speed, Lock, and Audio & subtitles as labeled bottom actions. |
| Fill / fit | Toggles `BoxFit.cover` and `BoxFit.contain`. The default is contain. |
| Lock | Hides transport and settings and disables playback shortcuts and double taps. Tapping reveals only a bottom-center **Unlock** button. |
| Finished / Replay | When finite VOD playback completes, a centered **Replay** button restarts from `00:00`. |
| Fullscreen | Uses the initialized fullscreen plugin. Native mobile startup fullscreen hides the HUD's fullscreen toggle. A dedicated route is appropriate when the player should occupy the full window. |

Desktop pointer movement reveals the HUD. The cursor is hidden over the desktop player when the HUD is hidden. An unlocked mouse click on the video requests player focus and toggles play or pause. A touch tap toggles the HUD. Android and iOS target-platform layouts map left and right double taps to −10 and +10 seconds when duration is positive. Feedback lasts 650 ms. Other target platforms map a double tap to fullscreen when available.

The HUD starts visible and fades in over 150 ms / out over 300 ms (instant when reduced motion is enabled). Its four-second auto-hide timer is armed during playback and suspended during a seek pointer gesture, when locked, or when paused. Traditional keyboard focus within the HUD keeps it visible, and focused controls show a 2 px white ring. The player uses safe-area padding (32 px horizontal edge padding on wide desktop, 16 px on mobile), labels and tooltips, and a playback-position slider with time semantics (4 px track / 12 px dot resting, 6 px track / 18 px dot active, 48 px touch target).

Representative layout thresholds are in logical pixels. The header can be omitted below 154 px of active height, with optional back navigation available in settings. The slider requires at least 112 px of height and positive duration. Width below 600 px can use centered transport when height permits, with a 220 px height threshold or 258 px when scaled 12 px text exceeds 17 px. The dedicated quality control needs 720 px of width, or 860 px in that large-text layout. A dedicated captions toggle requires 360 px of width. Settings retains track pickers and conditionally offers back, skip, mute, and fullscreen when those controls are displaced.

### Keyboard shortcuts

Shortcuts require an active, unlocked player and focus within its widget subtree. Ctrl, Alt and Meta combinations are ignored. Arrow keys and Space require the player surface itself to hold primary focus, allowing focused HUD controls to retain their own key handling.

| Key | Action |
| --- | --- |
| Left / Right | Seek −5 / +5 seconds |
| J / L | Seek −10 / +10 seconds |
| Space / K | Play or pause |
| M | Toggle mute |
| C | Toggle captions, when available |
| F | Toggle fullscreen, when enabled |
| Escape | Exit fullscreen, when active and enabled |

Seek shortcuts accept repeats. Other shortcuts act on key-down. The seek controller clamps the target to the engine's duration and uses millisecond precision. It retains the latest pending target while a seek is running and bases consecutive relative seeks on the pending or in-flight position. A seek invalidates a waiting adaptive segment switch and clears a lingering quality transition. Drag previews on Android and iOS require horizontal movement beyond Flutter's touch slop. Desktop pointer hover can preview without changing the playhead.

### Fullscreen ownership

Fullscreen changes window, browser or system UI state through the plugin. The player still fills the constraints the host supplies. Keep fullscreen disabled for ordinary inline embeds if the containing page does not resize the player. Use one fullscreen-owning player at a time.

Native mobile startup fullscreen requests both landscape orientations and `immersiveSticky`. The controller records the plugin's initial fullscreen state, subscribes to fullscreen changes, and restores its initial fullscreen state when leaving via the player back action or disposal if it changed it. The host should supply its own restore orientation list and system UI mode. Flutter integration uses the provided restoration policy for those settings.

## Session lifecycle and recovery

1. **Accept the source.** The controller clears preview state, validates the URI and prepares an ordered candidate list. Thumbnail discovery can run independently.
2. **Create the session.** It retires the old player, increments the load generation, resets the current media state and starts the candidate's startup watchdog. It starts manifest discovery, creates a player and video controller, subscribes to engine streams, and applies engine settings.
3. **Open media.** Playback opens immediately in parallel with HLS manifest discovery so startup is not delayed by variant probing. A normal open requests playback. A recovery open starts paused while it rediscovers tracks and restores playback state.
4. **Reveal video.** The surface can mount during loading so the engine can render. The startup overlay clears after open completes and the first rendered frame is observed. A custom surface can qualify via positive playback position. Duration or video-track discovery alone extends the applicable startup budget but does not clear the overlay.
5. **Observe playback.** Playing, buffering, buffered position, position, duration, rate, track lists, selected tracks, errors and completion feed the UI or watchdog. Ordinary buffering can appear in the play control while the HUD is visible, or as a central indicator when the HUD is hidden or locked.
6. **Retire the session.** Replacement, disposal, clearing the URL or terminal failure invalidates the old generation. The controller cancels player subscriptions and timers, clears transient seek and quality state, then retires the engine after its outstanding commands finish.

Engine mutations are queued per session. A replacement receives a new queue immediately, so a blocked command on an old player does not hold up a new candidate. Native open and dispose use media_kit's unsynchronized native methods under that queue. Generation and player identity checks reject old engine events and async results. Preview loading has its own request generation. Pending picker selections are also ignored if their playback session has changed.

### Watchdogs and retry

| Condition | Current behavior |
| --- | --- |
| Media discovery with another candidate available | 45 seconds |
| Media discovery on the last or only candidate | 60 seconds |
| First frame after discovery | On an ordinary load with an active timer, the first positive duration or concrete video-track discovery starts a one-time 30-second grace period. A recovery open keeps its existing startup watchdog. |
| Playback stops progressing | After readiness, 20 seconds without qualifying progress while playback is intended can trigger recovery. An engine error marks the session for stall handling. |
| Normal pause or completion | An intentional pause cancels waiting timers. Clean completion cancels the stall watchdog. Completion following an error since the last progress can still be treated as a stall. |
| Open throws or deadline expires | The next configured candidate is attempted in order while showing a subtle `Switching to backup server…` pill. Exhaustion displays **Playback unavailable** with a classified reason (auth/401-403, not found/404, network/timeout, unsupported format/codec, or generic fallback) and a **Retry** action when a candidate list exists. During both **Loading stream…** and **Playback unavailable**, the top header bar is hidden and a **Go back** button is shown in the state panel when a back action is enabled. |
| App backgrounded | `WidgetsBindingObserver` pauses the stall watchdog and auto-hide timer while backgrounded/inactive and re-arms them on resume so backgrounding never triggers false failover. |
| Behind live edge | When a live stream exposes a positive DVR duration and position lags by more than 15 s, the `Live` badge dims and becomes tappable to jump straight back to the live edge. |
| Retry | Starts again at the primary URL as a fresh open. Invalid source URLs have no candidate list and use **Change URL** only if the editor is enabled. |

Startup watchdogs and demuxer discovery are separate from individual manifest HTTP timeouts. The HLS metadata fetch can fail while the playback engine still opens successfully. A playback snapshot is captured after startup readiness before failing over, or carried across attempts if recovery is already underway. It stores the pending seek target, in-flight target or last observed position in that order, plus intended play state, rate, selected tracks and the timeline classification. Current mute state is reapplied separately.

A recovery open listens for tracks and duration before issuing the paused open. Readiness can be established by concrete video tracks, video width, or a positive duration on web. When restoring a positive VOD position to another confirmed VOD stream, the new duration must also be known. The reopen readiness wait has a 45-second limit once started, and the outer candidate watchdog separately bounds the recovery attempt.

Only a confirmed VOD-to-VOD recovery can seek to the previous positive position. The seek is clamped to the new duration. Native mpv must report fully seekable media for this seek. Live or unclassified timelines start at the position selected by the engine. This matters for a moving live window, where the same numerical offset can refer to different content. Recovery applies the stored playback rate, current mute state and supported track selections before playing if the snapshot requested playback.

## HLS discovery and quality selection

The player parses `#EXT-X-STREAM-INF` for variants and `#EXT-X-MEDIA` for audio and subtitles. A media playlist is classified only when it has `#EXT-X-TARGETDURATION`. With `#EXT-X-ENDLIST` or `#EXT-X-PLAYLIST-TYPE:VOD` it is classified as VOD. Otherwise it is classified as live. A master with an unknown timeline can trigger a media playlist probe. The player prefers the lowest sorted variant with a known positive height, using the final sorted variant as a fallback. If metadata is missing, the player can still use engine-detected tracks, while timeline-dependent features may be unavailable.

### Manual quality

- **Mobile `video_player` picker (native Android & iOS).** Auto mode delegates HLS adaptation to the platform player (`selectVideoTrack(null)`), preserving the open master playlist. On Android, ExoPlayer exposes concrete video tracks and applies a track selection override; Astrio refreshes and verifies the backend's selected state before reporting a change. On iOS 15+, AVFoundation exposes `AVAssetVariant` tracks and applies `preferredPeakBitRate` (labeled `(preferred)`); tracks without positive bitrate metadata are refused rather than silently ignored, and iOS 13–14 exposes no variants. Manual switching never reopens a variant URL directly on mobile. When video track selection is unsupported or no variants are available, the **Quality** menu entry remains present showing `Auto` and tapping it displays a clear notice.
- **Native desktop track picker.** Astrio uses engine video tracks when no manifest preference is selected and either multiple concrete video tracks exist or the manifest variants are unavailable. It offers Auto plus the concrete tracks and uses `setVideoTrack` for a selection. Images and album art are filtered out. Duplicate heights can show bitrate alongside the resolution.
- **Native desktop manifest picker.** With manifest variants, Astrio can set mpv's `options/hls-bitrate`, verify the applied value, reset `vid` to Auto and reopen the master. Opening the master preserves access to separate audio and subtitle groups. Labels include `(preferred)` because this is an engine bitrate preference. The usable numeric range is 1 through 2,147,483,647 bits per second. Selecting Auto on this path restores the `max` preference and reopens.
- **Web manifest picker.** Selecting a variant opens that media playlist directly. Selecting Auto opens the master again and delegates selection to browser playback. The player refuses direct playlist switching when it has detected separate audio or subtitle renditions because those tracks can be lost.
- **Manual versus adaptive selection.** A concrete video track or a selected manifest preference suppresses Astrio's desktop adaptation. Auto can resume adaptation when all its other conditions hold.

A manual switch or emergency adaptive reopen snapshots playback and can retain the last image when the video output supports screenshots. The default transition deadline is 45 seconds. Reopens restore rate, mute and the eligible seek position. If a reopen fails, the controller attempts to restore the previous playback selection and snapshot. If the rollback fails, or the deadline expires, it hands recovery to the host watchdog. Manual transitions can show a spinner immediately. Adaptive transitions delay it 400 ms so short switches can finish without an indicator. For a resumed playing stream, the retained frame and transition UI can stay in place until position advances and buffering clears.

### Native Auto startup

On native desktop `media_kit`, fresh opens start immediately while manifest discovery runs in parallel so `mpv` begins fetching segments right away. Native desktop configures `stream-lavf-o=reconnect=1,reconnect_streamed=1,reconnect_delay_max=5` and `network-timeout=15` to recover from transient CDN drops and bound hung sockets, and warns instead of aborting if a `libmpv` build does not confirm `cache-on-disk=no`. Once playback is ready on a recognized VOD ladder, Auto adaptation adjusts quality during playback.

### Native Auto during playback

Adaptation samples every two seconds. It requires a recognized VOD ladder, startup readiness, intended playback, a current video selection of Auto and no manual manifest preference. It suspends sampling decisions during seeking, quality selection, completion, or an active quality transition. Before switching, it requires mpv to report `seekable=yes` without reporting partial seekability. It matches the active mpv `hls-bitrate` to a ladder entry and reads `demuxer-cache-state`. Buffer seconds are divided by the playback rate. An unchanged position between valid samples counts as stalled, and confirmed EOF near the end suppresses downgrade pressure.

| Decision | Rule |
| --- | --- |
| Downgrade one rung | Two consecutive low samples, defined as buffering or stalling, or buffer at most 2 seconds and draining by at least 0.35 seconds since the prior sample. |
| Upgrade one rung | Three consecutive healthy samples with at least 12 seconds buffered and no buffering or stall. The initial upgrade gate is 12 seconds from adaptation start. |
| Switch spacing | After an attempted change, the upgrade gate is 30 seconds. The downgrade gate is 6 seconds after success and 30 seconds after failure. |
| Upgrade backoff | An unsuccessful upgrade, or a successful downgrade within two minutes of an upgrade into that same rung, applies a per-rung retry delay of 2, 4, 8 or 16 minutes across repeated failures. |
| Emergency downgrade | When the engine is buffering or stalled, a downgrade can reopen the master immediately and restore the snapshot. The controller verifies the engine selected the requested bitrate. |

For ordinary in-playback switches, the player loads both finite segment timelines and looks ahead to a shared segment boundary. Timeline parsing accumulates positive finite `EXTINF` durations. It rejects gaps, discontinuities, missing end lists and incomplete segment entries. Candidate segment starts must match within 40 ms. The dispatch point starts 1,250 ms into the shared segment, with another 100 ms of room before its end. This gives the engine room for preroll. Fetching both timelines has a three-second switch-planning wait. The scheduled position wait uses playback rate and falls within two to 20 seconds. Pause, buffering, stalled progress, a seek, opening the quality picker, or session replacement can cancel the wait.

At the selected point, Astrio looks for unique engine tracks with the expected bitrate and compatible video codec. If multiple audio tracks exist and the selected audio belongs to the current bitrate, only a unique matching target audio in Auto mode can be switched alongside video. That match uses bitrate, language and codec. Astrio sets the track IDs, verifies the active selection and stores the new bitrate preference. A selection failure attempts to restore the previous IDs. An eight-second deadline covers the scheduled track switch. Without a viable segment or track match, a routine switch can be skipped. Live and unknown timelines and browser playback use engine quality selection instead of this adaptation loop.

## Audio and subtitles

Audio options consist of Auto and concrete engine tracks, deduplicated by track ID. HLS audio rendition metadata enriches their labels when an unambiguous match is available. The player uses title, language and channel metadata to match labels, and can show Mono, Stereo, 5.1, 7.1 or a channel count to distinguish similar tracks. Native Auto labels can show the concrete engine selection in parentheses when it can be identified.

The subtitle picker always includes **Off**. It lists concrete engine tracks first, then distinct manifest renditions with a usable URI that do not match an existing track. A native track with neither title nor language suppresses manifest additions when those additions could duplicate the unknown track. Subtitle labels favor the matched HLS name, then engine title, language, or track ID. The captions shortcut and toggle turn captions off and remember the prior choice within the current source, so the next toggle can restore it if available. Otherwise they select the first available caption.

### Mobile `video_player` audio and subtitle capabilities

The resolved `video_player` (`2.14.1` with `video_player_android 2.13.0` and `video_player_avfoundation 2.12.6`) exposes the following on native Android and iOS:

- **Audio tracks.** Both Android (ExoPlayer) and iOS (AVFoundation) expose `isAudioTrackSupportAvailable()`, `getAudioTracks()`, and `selectAudioTrack(trackId)` for concrete tracks. There is no API to reset audio back to Auto, so the mobile picker lists concrete backend tracks only and verifies the selected state from `getAudioTracks()` after switching. If audio track selection is unsupported or empty, the **Audio** menu entry stays in place showing `Unavailable` and displays a notice when tapped.
- **Subtitles and captions.** `video_player` has no API to discover or select embedded/in-band subtitle tracks. For `#EXT-X-MEDIA:TYPE=SUBTITLES` entries with a URI, Astrio fetches standalone `WEBVTT`/`SRT` files directly — and for **HLS WebVTT subtitle playlists** (`#EXTM3U`), it supports both:
  - **VOD playlists** (`#EXT-X-ENDLIST` or `#EXT-X-PLAYLIST-TYPE:VOD`): fetches segments with origin-scoped headers starting around the current playback position (emitting partial merged captions immediately so subtitles appear before the full movie finishes downloading), handles relative-timed `X-TIMESTAMP-MAP` offsets without double-shifting absolute-timed cues, merges/deduplicates cues, and caches the final result per session.
  - **Live playlists**: polls newly advertised segments using `#EXT-X-TARGETDURATION` (clamped 2–15 s) inside a bounded rolling cue window until turned off, replaced, or disposed.
  Fetching runs outside the playback command queue with a subtle loading spinner in the Audio & subtitles button, so play/pause/seek stay responsive. The same HLS WebVTT playlist loader also runs on web (`kIsWeb`). Encrypted or non-WebVTT playlists are rejected with a clear notice without reporting a selection change. When no URI-bearing subtitle renditions exist on mobile, the **Subtitles** menu entry remains visible showing `Unavailable` and displays a notice when tapped.

### Native desktop subtitle path

Engine-discovered subtitles are selected on the existing player. A manifest fallback can be registered as an external track. If either the subtitle URI or active media uses scoped headers, Astrio fetches the subtitle content itself and passes it in as subtitle data. A scoped fetch rejects an HLS playlist body because that path expects a standalone subtitle file. An unauthenticated native fallback can be passed as a URI to the engine. Astrio confirms an engine subtitle ID was assigned or changed after requesting the external subtitle, and restores the prior selection or Off if it cannot confirm it. Confirmed URI-to-ID mappings prevent duplicate registrations within the same open.

A native reopen matches previous track selections to their semantic metadata. For video restoration when requested, it requires a unique height and, when known, exact bitrate. Audio matching considers title, language, channels or URI identity. Subtitle matching uses title, language or URI identity and avoids switching a named forced or SDH track to another track solely on language. Unavailable audio falls back to Auto. An unavailable internal subtitle falls back to Off, while external URI or data tracks can be reapplied. The player reports a notice when previous selections cannot be matched.

### Web subtitle path

The fallback fetch expects standalone `WEBVTT` text. The browser adapter for media_kit's web player registers a hidden HTML text track, reads active cue text on cue changes and publishes it through media_kit's subtitle stream to the Flutter overlay. Text supplied as data is attached via a blob URL. Selecting Off or another track disables earlier caption tracks, removes prior external track elements, and revokes their blob URLs. Blob URLs are also registered for cleanup on player release. Web reopens skip native-style track restoration.

### Caption positioning

With the default video surface, Astrio measures the HUD footer after layout and sets subtitle/caption bottom padding to footer height plus the safe-area inset and 8 logical pixels (on both desktop `media_kit` and the mobile `video_player` standalone caption overlay). When the footer is absent it returns to the resting subtitle padding. A custom `videoViewBuilder` on `media_kit` controls subtitle placement for its own surface.

## Seek thumbnails

`vttUri` points to a separate time-to-image index. It is independent of playback subtitles. A cue can specify a full image, a relative sprite with crop coordinates, or coordinates alone when a `spriteUri` is supplied.

```vtt
WEBVTT

00:00:00.000 --> 00:00:05.000
sprite.jpg#xywh=0,0,160,90

00:00:05.000 --> 00:00:10.000
sprite.jpg#xywh=160,0,160,90

00:00:10.000 --> 00:00:15.000
preview-10.jpg
```

The parser recognizes hour-bearing and minute-bearing timestamps with three-digit milliseconds, using a period or comma separator. It reads the first nonempty payload line after a cue's timing line. It accepts `xywh=` and `xywh:` crop syntax. A complete crop needs nonnegative offsets and positive dimensions in source-image pixels. Without a valid crop, an accepted image is shown in full. Cues with an invalid time interval, invalid image URI or unapproved image origin are skipped. Accepted image origins must match the effective VTT origin or configured sprite origin. A sprite sharing the original VTT origin can be rewritten to the selected backup or redirect origin. A separately configured sprite CDN retains its own origin.

The thumbnail service tries candidate VTT endpoints in order and uses the first response yielding valid cues. Cues are sorted by start time and looked up by binary search over half-open intervals `[start, end)`. Produce non-overlapping cues for deterministic lookups. A gap shows the timestamp without a matching image. VTT or image failures are local to preview UI and do not interrupt video. Images are loaded on demand, and moving to another crop of the same sprite can reuse the resolved image. Image responses and listeners are managed independently of the video engine.

## Backend map and platform behavior

Astrio selects its internal `PlaybackAdapter` with an explicit web check (`!kIsWeb`) so mobile browsers keep the web `media_kit` path. Passing `playerFactory` always selects `media_kit`.

| Target | Playback backend | Notes |
| --- | --- | --- |
| Android (native) | `video_player` (`video_player_android` / ExoPlayer) | Uses `VideoFormat.hls` hint, origin-scoped HTTP headers, platform HLS ABR in Auto mode, ExoPlayer video/audio track selection, and standalone or VOD HLS WebVTT/SRT closed captions. Host must declare `android.permission.INTERNET`. Supports opt-in mobile orientation and immersive fullscreen. |
| iOS (native) | `video_player` (`video_player_avfoundation` / AVPlayer) | Uses origin-scoped HTTP headers, platform HLS ABR in Auto mode, AVFoundation `preferredPeakBitRate` quality selection on iOS 15+ (empty variant list on iOS 13–14), concrete audio track selection, and standalone or VOD HLS WebVTT/SRT closed captions. Use HTTPS with the host's app transport policy. Mobile orientation and immersive fullscreen are optional. |
| Linux | `media_kit` (libmpv) | Expects system libmpv. Default hardware decoder preference is `vaapi,vaapi-copy,auto-safe`. Retains native cache settings, HTTP reconnect/timeout options, adaptive quality switching, track selection, and recovery. |
| macOS | `media_kit` (libmpv) | For sandboxed hosts, include `com.apple.security.network.client`. Use HTTPS with the host's transport policy. Retains native cache settings, adaptive quality switching, track selection, and recovery. |
| Windows | `media_kit` (libmpv) | Uses the host's native Flutter runner and dependencies supplied through `media_kit_libs_video`. Retains native cache settings, adaptive quality switching, track selection, and recovery. |
| Web (including mobile browsers) | `media_kit` (web) | Explicit `kIsWeb` routing keeps browser playback on the existing web path. Browser HLS, codec, autoplay, CORS, and header rules apply. |

On native Android and iOS, `media_kit`-specific configuration (`cacheSizeBytes`, `enableHardwareAcceleration`, `hwdec`, `demuxer-lavf-*`, `sub-clear-on-seek`, and Astrio's desktop mpv adaptation loop) does not apply; buffering and hardware decoding are managed by ExoPlayer and AVPlayer.

### Desktop `media_kit` engine settings

Before opening native desktop media, the player disables mpv's disk cache and verifies the effective setting. When disk cache is off, it sets `demuxer-max-bytes` and `demuxer-max-back-bytes` to the configured budget and enables packet caching. Those limits are per direction and cover the packet cache. If the engine cannot confirm disk caching is off, Astrio tries to disable caching entirely and fails the open if that setting cannot be verified. The default web player receives a 32 MiB construction buffer value. Browser buffering remains under browser playback control.

The native desktop path attempts the following mpv settings.

| Setting | Value or purpose |
| --- | --- |
| `demuxer` | `lavf` |
| `demuxer-lavf-format` | `hls`, allowing native HLS to open URLs without HLS filename extensions |
| `demuxer-lavf-allow-mimetype` | `no` |
| `demuxer-lavf-o` | Disables extension-based pickiness for segment detection and restricts protocols to `http`, `https`, `tcp`, `tls` and `crypto`. |
| `sub-clear-on-seek` | `yes`, with an `options/` property fallback, to reduce replay of cached subtitle packets after a seek |

The demuxer and subtitle option blocks log failures and continue. Actual rendering, hardware decode, track support, and HLS compatibility depend on the platform's media engine, codecs and output device.

## Public parser and model reference

These are available from the main package import alongside the widget, its two callback typedefs, the initializer, `StreamSource` and `AstrioPlayerConfig`.

| Export | Inputs and returned information |
| --- | --- |
| `parseHlsStreamUri(String raw)` | Returns a parsed HTTP(S) URI or `null`. Trims surrounding whitespace and rejects empty host or nonempty user info. It checks URI syntax and eligibility without fetching the stream. |
| `parseHlsMasterPlaylist(String content, Uri baseUri)` | Returns `List<HlsVariant>` from stream entries. Resolves relative variant URLs against `baseUri`, filters out non-HTTP(S) schemes, and sorts descending by height then bandwidth. |
| `parseHlsAudioRenditions(String content)` | Returns `List<HlsAudioRendition>` for `TYPE=AUDIO` declarations in playlist order. |
| `parseHlsSubtitleRenditions(String content, {Uri? baseUri})` | Returns `List<HlsSubtitleRendition>` for `TYPE=SUBTITLES` declarations in playlist order. A relative subtitle URI needs a base URI. Missing or invalid URIs are represented by `null`. |
| `hlsSubtitleTracks(List<HlsSubtitleRendition> renditions)` | Converts URI-bearing renditions to media_kit `SubtitleTrack.uri` values. The first entry for each resolved URI wins. |
| `buildSubtitleOptions({required List<SubtitleTrack> detectedTracks, required List<HlsSubtitleRendition> hlsRenditions})` | Returns Off plus concrete engine tracks and unmatched HLS subtitle options. Track IDs, titles and languages participate in deduplication. |
| `parseVttThumbnailCues(String content, Uri vttUri, {Uri? spriteUri, Uri? originalVttUri})` | Returns an unmodifiable sorted `List<VttThumbnailCue>`. Uses `vttUri` as the effective document URL and `originalVttUri` to rewrite references from the primary VTT origin when applicable. |
| `ThumbnailService()` | Const construction. `fetch` takes required named arguments `primaryUri`, ordered `candidates`, nullable `primarySpriteUri`, and a `headersFor` resolver. Returns `Future<List<VttThumbnailCue>?>`, with `null` when no endpoint returns usable cues. `cueAt(cues, position)` returns a matching cue or `null`. |

| Exported value type | Fields and derived values |
| --- | --- |
| `HlsVariant` | Required `Uri uri`. Optional `int? width`, `height`, `bandwidth` and `String? name`, `codecs`. Its `label` favors positive height as `720p`, then nonempty name, then positive bandwidth as rounded kbps or one-decimal Mbps, then `Variant`. |
| `HlsAudioRendition` | Optional `String? groupId`, `name`, `language`, `channels`. The channels string retains the manifest value. |
| `HlsSubtitleRendition` | Optional `String? groupId`, `name`, `language`, and `Uri? uri`. |
| `VttThumbnailCue` | Required `Duration start`, `end`, and `Uri imageUri`. Optional `int? x`, `y`, `width`, `height`. `hasCrop` tests field presence. When constructing manually, supply valid coordinates and a positive size. |

The parsers extract metadata for playback UI and selection. The playback engine remains responsible for opening, decoding and validating playable media.

## Source map and validation

| Player area | Implementation |
| --- | --- |
| Export surface and initialization | [astrio_player.dart](lib/astrio_player.dart), [player_initialization.dart](lib/src/player_initialization.dart) |
| Widget lifecycle, video surface, layout and input | [player_screen.dart](lib/src/player_screen.dart) |
| Session state, media events, commands and source replacement | [player_controller.dart](lib/src/controllers/player_controller.dart) |
| Seek preview state and command coalescing | [seek_controller.dart](lib/src/controllers/seek_controller.dart) |
| Track selection, restoration and quality transitions | [track_controller.dart](lib/src/controllers/track_controller.dart) |
| Startup and stall watchdogs | [host_failover_service.dart](lib/src/services/host_failover_service.dart) |
| HLS metadata and adaptive selection | [hls_manifest_service.dart](lib/src/services/hls_manifest_service.dart), [hls_webvtt_subtitles.dart](lib/src/services/hls_webvtt_subtitles.dart), [hls_adaptation.dart](lib/src/services/hls_adaptation.dart), [hls_segments.dart](lib/src/services/hls_segments.dart) |
| URI validation and scoped requests | [stream_uri_service.dart](lib/src/services/stream_uri_service.dart), [scoped_http.dart](lib/src/services/scoped_http.dart), [scoped_http_web.dart](lib/src/services/scoped_http_web.dart) |
| Engine adapters and routing | [playback_backend.dart](lib/src/services/playback_backend.dart), [playback_adapter.dart](lib/src/services/playback_adapter.dart), [media_kit_playback_adapter.dart](lib/src/services/media_kit_playback_adapter.dart), [video_player_playback_adapter.dart](lib/src/services/video_player_playback_adapter.dart) |
| Engine behavior and browser captions | [native_player_properties.dart](lib/src/services/native_player_properties.dart), [native_player_properties_io.dart](lib/src/services/native_player_properties_io.dart), [web_caption_tracks_web.dart](lib/src/services/web_caption_tracks_web.dart) |
| Preview metadata and rendering | [thumbnail_service.dart](lib/src/services/thumbnail_service.dart), [thumbnail_preview.dart](lib/src/widgets/thumbnail_preview.dart) |
| Overlay, controls and dialogs | [player_hud.dart](lib/src/widgets/player_hud.dart), [player_theme.dart](lib/src/widgets/player_theme.dart), [transport_controls.dart](lib/src/widgets/transport_controls.dart), [seek_bar.dart](lib/src/widgets/seek_bar.dart), [player_state_panel.dart](lib/src/widgets/player_state_panel.dart), [track_picker.dart](lib/src/widgets/track_picker.dart), [stream_url_dialog.dart](lib/src/widgets/stream_url_dialog.dart) |

The controller parts and failover service share the screen library's private state. The view delegates actions to the session, track and seek controllers. The standalone services provide parsing, request and selection utilities without owning the widget lifecycle.

Run these checks from the package root with the declared SDK and resolved dependencies.

```bash
flutter pub get
dart analyze lib test tool
flutter test
```

- [Source](test/stream_source_test.dart) and [HTTP](test/scoped_http_test.dart) tests cover model defaults, origin matching and redirect header scope.
- [Timeline](test/hls_timeline_test.dart), [segment](test/hls_segments_test.dart) and [adaptation](test/hls_adaptation_test.dart) tests exercise the classification and switching rules independently of decoding.
- [Widget](test/player_widget_test.dart), [HUD](test/player_hud_test.dart) and [subtitle](test/player_subtitles_test.dart) tests cover invalid sources, compact controls and caption behavior.
- [Backend routing](test/playback_backend_test.dart) tests verify that only native Android and iOS select `video_player` while desktop, web (including mobile browsers), and explicit `media_kit` factories keep `media_kit`.
- [Mobile `video_player`](test/mobile_video_player_test.dart) tests exercise the `video_player` adapter and widget lifecycle using a fake `VideoPlayerPlatform` (headers, fit/fill, controls, failover, live completion guard, source replacement/disposal, track verification, unavailable menu states at compact/large-text sizes, and WebVTT thumbnail loading).
- [HLS WebVTT subtitles](test/hls_webvtt_subtitles_test.dart) tests cover VOD HLS subtitle playlist parsing, origin-scoped segment fetching, cue merging/deduplication, `WebVTTCaptionFile` compatibility, live/encrypted/master/non-WebVTT rejections, and cancellation.
- [Recovery](test/player_recovery_test.dart) tests exercise first-frame startup, live and VOD recovery, completion, stuck quality commands and backup URLs using injected players and manifest responses.
- [Parser checks](tool/player_parser_checks.dart) contain additional playlist, URI and thumbnail cases. Their current import chain requires Flutter's `dart:ui`, so invoking the file directly with standalone Dart fails before the checks run.

Real-device validation should use representative HLS fixtures on the target engine. For native playback, check first-frame rendering, GPU and software decoding, bitrate changes, audio and subtitle selection, recovery at a VOD offset and recovery inside a live window. For web, check browser HLS support, autoplay, CORS, redirected metadata, and a standalone WebVTT rendition. For embedded and fullscreen layouts, verify focus, keyboard shortcuts, touch gestures, caption padding and restoration of the host's system UI policy.

## Troubleshooting

| Symptom | What to inspect |
| --- | --- |
| Invalid stream URL | Use an absolute HTTP(S) URI with a nonempty host. Supply credentials through the source's header settings or use a delivery URL signed by your service. |
| The player is loading for a long time | Check engine discovery logs and whether the video surface renders a first frame. A parsed manifest or reported duration alone does not complete startup. Verify finite layout constraints and native engine availability. |
| Playback unavailable after trying backups | Check each candidate's derived path, query, port and assigned headers. Retry starts at the primary. Confirm each endpoint serves the actual HLS presentation. |
| A manifest succeeds but playback fails | Metadata and video open use separate network paths. Check the engine's access to variant playlists, segments and track renditions, as well as codec support. |
| Web playback stays paused or fails to open | Check target browser HLS and codec support, user-gesture requirements, CORS, mixed-content policy and whether the media delivery path expects arbitrary custom headers. |
| Custom manifest metadata is missing | Return the correct playlist body for each requested URI. Include variant media playlists when testing timeline classification or scheduled switching. |
| Auto quality stays at one bitrate | Verify native seekable VOD, two or more distinct valid bandwidth values, Auto selection, readable cache and active bitrate properties, and aligned finite media playlists. A healthy stable session may not meet a switch threshold. |
| A quality selection is unavailable on web | Separate audio or subtitle declarations disable the direct variant-switch path. Auto leaves the master open for the browser. |
| Caption option is missing or fails | Check engine track metadata, the manifest's subtitle URI, the requested origin's headers and the response body. On native Android/iOS (`video_player`), embedded/in-band subtitles are unavailable, and HLS subtitle playlists must be unencrypted VOD WebVTT (live, encrypted, or non-WebVTT playlists are rejected). On web and scoped desktop fallback fetches, a standalone subtitle resource is required. |
| Thumbnail time appears without an image | Verify the cue interval, URL resolution, allowed image origin, crop dimensions, and permissions on both the VTT and the image. Web redirects with custom headers are rejected. |
| Audio or subtitles reset after failover | Verify that the backup advertises unique matching metadata. Native recovery falls back when track identity cannot be established. Web reopens do not perform native-style restoration. |
| Fullscreen button is absent | Confirm initialization succeeded and fullscreen is enabled. Compact layouts may put it in settings. Native mobile startup fullscreen hides the toggle. |
| Fullscreen activates but the video stays small | Check the parent layout. The plugin changes window or system UI state, while the player still follows its widget constraints. |
| Linux video surface fails or hardware decode is unavailable | Check libmpv, graphics drivers and the host video plugin. Try `enableHardwareAcceleration: false` to isolate the hardware decode or rendering path. |
