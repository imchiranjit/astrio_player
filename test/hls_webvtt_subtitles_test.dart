import 'dart:io';

import 'package:astrio_player/src/services/hls_webvtt_subtitles.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';

void main() {
  test('parseHlsVodSubtitleSegments resolves relative URIs and enforces VOD', () {
    final base = Uri.parse('https://cdn.test/hls/subs/en/index.m3u8');
    final segments = parseHlsVodSubtitleSegments(
      '#EXTM3U\n'
      '#EXT-X-TARGETDURATION:10\n'
      '#EXT-X-PLAYLIST-TYPE:VOD\n'
      '#EXTINF:10.0,\n'
      'seg-0.vtt\n'
      '#EXTINF:10.0,\n'
      'https://other.test/seg-1.vtt\n'
      '#EXT-X-ENDLIST\n',
      base,
    );
    expect(segments, [
      Uri.parse('https://cdn.test/hls/subs/en/seg-0.vtt'),
      Uri.parse('https://other.test/seg-1.vtt'),
    ]);

    expect(
      () => parseHlsVodSubtitleSegments(
        '#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXTINF:6,\nseg.vtt\n',
        base,
      ),
      throwsUnsupportedError,
    );
    expect(
      () => parseHlsVodSubtitleSegments(
        '#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXT-X-KEY:METHOD=AES-128,URI="k"\n#EXTINF:6,\nseg.vtt\n#EXT-X-ENDLIST\n',
        base,
      ),
      throwsUnsupportedError,
    );
    expect(
      () => parseHlsVodSubtitleSegments(
        '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1000\nlow.m3u8\n',
        base,
      ),
      throwsUnsupportedError,
    );
  });

  test('loadHlsVodWebVttSubtitle merges, deduplicates, scopes headers, and parses with WebVTTCaptionFile', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final seenAuth = <String, String?>{};
    server.listen((request) {
      seenAuth[request.uri.path] = request.headers.value('authorization');
      request.response.headers.contentType = ContentType.text;
      switch (request.uri.path) {
        case '/subs/seg0.vtt':
          request.response.write(
            '\uFEFFWEBVTT\n'
            'X-TIMESTAMP-MAP=MPEGTS:900000,LOCAL:00:00:00.000\n\n'
            '1\n'
            '00:00:01.000 --> 00:00:04.000 align:center\n'
            'Hello world\n\n'
            'NOTE ignore this comment\n\n'
            '00:00:08.000 --> 00:00:12.000\n'
            'Shared cue\n',
          );
        case '/subs/seg1.vtt':
          request.response.write(
            'WEBVTT\n\n'
            '00:00:08.000 --> 00:00:12.000\n'
            'Shared cue\n\n'
            '00:00:15.500 --> 00:00:18.000\n'
            'Second segment\n',
          );
        default:
          request.response.statusCode = 404;
      }
      request.response.close();
    });

    final base = Uri.parse('http://127.0.0.1:${server.port}/subs/en.m3u8');
    final assembled = await loadHlsVodWebVttSubtitle(
      '#EXTM3U\n'
      '#EXT-X-TARGETDURATION:10\n'
      '#EXT-X-ENDLIST\n'
      '#EXTINF:10.0,\nseg0.vtt\n'
      '#EXTINF:10.0,\nseg1.vtt\n',
      base,
      (uri) => uri.port == server.port
          ? const {'Authorization': 'Bearer SUB_TOKEN'}
          : const {},
    );

    expect(assembled, isNotNull);
    expect(seenAuth, {
      '/subs/seg0.vtt': 'Bearer SUB_TOKEN',
      '/subs/seg1.vtt': 'Bearer SUB_TOKEN',
    });

    final parsed = WebVTTCaptionFile(assembled!);
    expect(parsed.captions, hasLength(3));
    expect(parsed.captions[0].text, 'Hello world');
    expect(parsed.captions[0].start, const Duration(seconds: 1));
    expect(parsed.captions[1].text, 'Shared cue');
    expect(parsed.captions[2].text, 'Second segment');
    expect(parsed.captions[2].start, const Duration(seconds: 15, milliseconds: 500));
  });

  test('loadHlsVodWebVttSubtitle rejects non-WebVTT playlists and honors cancellation', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((request) {
      request.response.write('NOT A VTT FILE');
      request.response.close();
    });
    final base = Uri.parse('http://127.0.0.1:${server.port}/subs/en.m3u8');
    const playlist =
        '#EXTM3U\n#EXT-X-TARGETDURATION:10\n#EXT-X-ENDLIST\n#EXTINF:10,\nseg0.m4s\n';

    await expectLater(
      loadHlsVodWebVttSubtitle(playlist, base, (_) => const {}),
      throwsUnsupportedError,
    );

    final cancelled = await loadHlsVodWebVttSubtitle(
      playlist,
      base,
      (_) => const {},
      isCurrent: () => false,
    );
    expect(cancelled, isNull);
  });

  test('priorityPosition emits partial progress and X-TIMESTAMP-MAP shifts only relative cues', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final requested = <String>[];
    server.listen((request) {
      requested.add(request.uri.path);
      request.response.headers.contentType = ContentType.text;
      final index = int.tryParse(request.uri.path.replaceAll(RegExp(r'\D'), '')) ?? 0;
      // 10-second segments starting at 0, 10, ..., 100.
      // Give segment 10 a relative cue (00:01) with shifted MPEGTS so it shifts to 101s.
      if (index == 10) {
        request.response.write(
          'WEBVTT\n'
          'X-TIMESTAMP-MAP=MPEGTS:9000000,LOCAL:00:00:00.000\n\n'
          '00:00:01.000 --> 00:00:03.000\nTarget window\n',
        );
      } else {
        final startSec = index * 10;
        final mm = (startSec ~/ 60).toString().padLeft(2, '0');
        final ss = (startSec % 60).toString().padLeft(2, '0');
        request.response.write(
          'WEBVTT\n'
          'X-TIMESTAMP-MAP=MPEGTS:0,LOCAL:00:00:00.000\n\n'
          '00:$mm:$ss.000 --> 00:$mm:${(startSec % 60 + 2).toString().padLeft(2, '0')}.000\n'
          'Cue $index\n',
        );
      }
      request.response.close();
    });

    final buf = StringBuffer(
      '#EXTM3U\n#EXT-X-TARGETDURATION:10\n#EXT-X-PLAYLIST-TYPE:VOD\n',
    );
    for (var i = 0; i < 12; i++) {
      buf.writeln('#EXTINF:10.0,');
      buf.writeln('seg$i.vtt');
    }
    buf.writeln('#EXT-X-ENDLIST');

    final progressSnapshots = <String>[];
    final base = Uri.parse('http://127.0.0.1:${server.port}/subs/en.m3u8');
    final assembled = await loadHlsVodWebVttSubtitle(
      buf.toString(),
      base,
      (_) => const {},
      priorityPosition: const Duration(seconds: 102),
      onProgress: progressSnapshots.add,
    );

    expect(progressSnapshots.length, greaterThanOrEqualTo(2));
    expect(requested.first, '/subs/seg10.vtt');
    final parsed = WebVTTCaptionFile(assembled!);
    final target = parsed.captions.singleWhere((c) => c.text == 'Target window');
    expect(target.start, const Duration(seconds: 101));
  });

  test('HlsLiveWebVttLoader polls incrementally and clamps target duration', () async {
    expect(
      parseHlsSubtitleTargetDuration('#EXTM3U\n#EXT-X-TARGETDURATION:1\n'),
      const Duration(seconds: 2),
    );
    expect(
      parseHlsSubtitleTargetDuration('#EXTM3U\n#EXT-X-TARGETDURATION:45\n'),
      const Duration(seconds: 15),
    );

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final hits = <String, int>{};
    server.listen((request) {
      hits[request.uri.path] = (hits[request.uri.path] ?? 0) + 1;
      request.response.headers.contentType = ContentType.text;
      if (request.uri.path == '/s1.vtt') {
        request.response.write('WEBVTT\n\n00:00:01.000 --> 00:00:03.000\nLive 1\n');
      } else {
        request.response.write('WEBVTT\n\n00:00:05.000 --> 00:00:07.000\nLive 2\n');
      }
      request.response.close();
    });

    final base = Uri.parse('http://127.0.0.1:${server.port}/live.m3u8');
    final loader = HlsLiveWebVttLoader((_) => const {});
    final first = await loader.ingestPlaylist(
      '#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXTINF:4,\ns1.vtt\n',
      base,
    );
    expect(first, contains('Live 1'));

    final second = await loader.ingestPlaylist(
      '#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXTINF:4,\ns1.vtt\n#EXTINF:4,\ns2.vtt\n',
      base,
    );
    expect(second, contains('Live 1'));
    expect(second, contains('Live 2'));
    // s1.vtt was not fetched a second time.
    expect(hits['/s1.vtt'], 1);
    expect(hits['/s2.vtt'], 1);
  });
}
