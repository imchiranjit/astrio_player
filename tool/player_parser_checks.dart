import 'dart:io';

import 'package:media_kit/media_kit.dart';
import 'package:astrio_player/src/services/stream_uri_service.dart';
import 'package:astrio_player/src/services/hls_manifest_service.dart';
import 'package:astrio_player/src/services/thumbnail_service.dart';

void expect(bool condition, String message) {
  if (!condition) throw StateError(message);
  stdout.writeln("PASS: $message");
}

void main() {
  final base = Uri.parse('https://example.test/master.jpg');
  expect(
    parseHlsStreamUri(base.toString()) == base,
    'arbitrary master extension accepted',
  );
  expect(parseHlsStreamUri('file:///etc/passwd') == null, 'local file refused');
  const manifest =
      '#EXTM3U\n#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio",NAME="English",LANGUAGE="en",URI="en.css"\n#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="sub",NAME="English",LANGUAGE="en",URI="en.png"\n#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="sub",NAME="Hindi",LANGUAGE="hi",URI="hi.js"\n#EXT-X-STREAM-INF:BANDWIDTH=1000000,RESOLUTION=1280x720\nvideo.css\n#EXT-X-STREAM-INF:BANDWIDTH=2000000,RESOLUTION=1920x1080\nvideo.png';
  final variants = parseHlsMasterPlaylist(manifest, base);
  expect(
    variants.length == 2 &&
        variants.first.height == 1080 &&
        variants.last.uri.path == '/video.css',
    'variant ordering and arbitrary suffixes',
  );
  expect(
    parseHlsAudioRenditions(manifest).single.language == 'en',
    'audio metadata',
  );
  final renditions = parseHlsSubtitleRenditions(manifest, baseUri: base);
  expect(
    renditions.length == 2 && renditions.first.uri?.path == '/en.png',
    'subtitle URL resolution',
  );
  final options = buildSubtitleOptions(
    detectedTracks: [const SubtitleTrack('1', 'English', 'en')],
    hlsRenditions: renditions,
  );
  expect(
    options.length == 3 &&
        options[0].id == 'no' &&
        options[1].id == '1' &&
        options[2].id.endsWith('hi.js'),
    'native English preferred, unmatched Hindi fallback retained',
  );
  final missing = buildSubtitleOptions(
    detectedTracks: [const SubtitleTrack('1', null, null)],
    hlsRenditions: renditions,
  );
  expect(
    missing.length == 2,
    'ambiguous native subtitle metadata does not create duplicates',
  );
  expect(
    buildSubtitleOptions(
          detectedTracks: [],
          hlsRenditions: renditions,
        ).length ==
        3,
    'fallback when no native subtitle',
  );
  final cues = parseVttThumbnailCues(
    'WEBVTT\n\n00:00:10.000 --> 00:00:20.000\nsprite.jpg#xywh=160,0,160,90\n\n00:00:00.000 --> 00:00:10.000\nsprite.jpg#xywh=0,0,160,90',
    base,
  );
  expect(
    cues.length == 2 && cues.first.x == 0 && cues.last.x == 160,
    'existing VTT sorting and crop',
  );
  const thumbnails = ThumbnailService();
  expect(
    thumbnails.cueAt(cues, Duration(seconds: 0)) == cues.first,
    'first cue lookup',
  );
  expect(
    thumbnails.cueAt(cues, Duration(seconds: 10)) == cues.last,
    'cue boundary lookup',
  );
  expect(
    thumbnails.cueAt(cues, Duration(seconds: 20)) == null,
    'cue end excluded',
  );
}
