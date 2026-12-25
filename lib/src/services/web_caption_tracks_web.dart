import 'dart:js_interop';

import 'package:media_kit/media_kit.dart';
// The non-web WebPlayer stub has no DOM element.
// ignore: implementation_imports
import 'package:media_kit/src/player/web/player/real.dart' as browser;
import 'package:web/web.dart' as web;

Future<void> setWebCaptionTrack(Player player, SubtitleTrack track) async {
  final platform = player.platform;
  if (platform is! browser.WebPlayer) {
    await player.setSubtitleTrack(track);
    return;
  }
  await platform.waitForPlayerInitialization;
  if (platform.disposed) return;
  final off = track.id == 'no' || track.id == 'auto';
  if (!off && !track.uri && !track.data) {
    throw UnsupportedError('Web captions require a WebVTT URI or text');
  }

  final textTracks = platform.element.textTracks;
  for (var i = 0; i < textTracks.length; i++) {
    final existing = textTracks[i];
    if (existing.kind == 'captions' || existing.kind == 'subtitles') {
      existing.oncuechange = null;
      existing.mode = 'disabled';
    }
  }
  final external = platform.element.querySelectorAll(
    'track[kind="captions"], track[kind="subtitles"]',
  );
  for (var i = 0; i < external.length; i++) {
    final existing = external.item(i) as web.HTMLTrackElement;
    if (existing.src.startsWith('blob:')) web.URL.revokeObjectURL(existing.src);
    existing.remove();
  }
  platform.state = platform.state.copyWith(
    track: platform.state.track.copyWith(subtitle: track),
  );
  // Publish to media_kit's streams so the Flutter caption overlay and track
  // picker observe the same state as the browser.
  // ignore: invalid_use_of_protected_member
  platform.trackController.add(platform.state.track);
  _publishCaptions(platform, ['', '']);
  if (off) return;

  final source = track.data
      ? web.URL.createObjectURL(
          web.Blob([track.id.toJS].toJS, web.BlobPropertyBag(type: 'text/vtt')),
        )
      : track.id;
  final element = web.HTMLTrackElement()
    ..kind = 'subtitles'
    ..label = track.title ?? ''
    ..srclang = track.language ?? ''
    ..src = source;
  if (track.data) {
    // A removed or failed track may never finish loading.
    platform.release.add(() async => web.URL.revokeObjectURL(source));
  }
  platform.element.appendChild(element);
  final captions = element.track;
  // media_kit 1.2.6 assigns a Dart closure to this DOM property. Export
  // a JS callback and listen on this specific track instead.
  captions.oncuechange = ((web.Event _) {
    if (platform.disposed || captions.mode == 'disabled') return;
    final cues = captions.activeCues;
    final lines = [
      if (cues != null)
        for (var i = 0; i < cues.length; i++)
          (cues[i] as web.VTTCue).getCueAsHTML().textContent?.trim() ?? '',
    ];
    _publishCaptions(platform, [
      lines.firstOrNull ?? '',
      lines.skip(1).join('\n'),
    ]);
  }).toJS;
  captions.mode = 'hidden';
}

void _publishCaptions(browser.WebPlayer platform, List<String> cues) {
  platform.state = platform.state.copyWith(subtitle: cues);
  // ignore: invalid_use_of_protected_member
  platform.subtitleController.add(cues);
}
