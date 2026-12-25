import 'dart:convert';

import 'hls_manifest_service.dart';
import 'scoped_http.dart';
import 'stream_uri_service.dart';

const _maxSubtitleSegments = 2000;
const _subtitleFetchBatchSize = 8;

/// Parses segment URIs from a VOD HLS subtitle media playlist.
///
/// Throws [UnsupportedError] for live playlists, encrypted playlists, master
/// playlists, or playlists with no usable HTTP(S) segment URIs.
List<Uri> parseHlsVodSubtitleSegments(String content, Uri baseUri) {
  final lines = LineSplitter.split(content).map((line) => line.trim()).toList();
  if (lines.any((line) => line.startsWith('#EXT-X-STREAM-INF:'))) {
    throw UnsupportedError(
      'Subtitle playlist must be a media playlist, not a master playlist.',
    );
  }
  if (lines.any((line) => line.startsWith('#EXT-X-KEY:'))) {
    throw UnsupportedError(
      'Encrypted HLS subtitle playlists are not supported on mobile playback.',
    );
  }
  if (classifyHlsTimeline(content) != HlsTimeline.vod) {
    throw UnsupportedError(
      'Live HLS subtitle playlists are not supported on mobile playback.',
    );
  }

  final segments = <Uri>[];
  for (final line in lines) {
    if (line.isEmpty || line.startsWith('#')) continue;
    final parsed = Uri.tryParse(line);
    if (parsed == null) continue;
    final resolved = parsed.hasScheme ? parsed : baseUri.resolveUri(parsed);
    final valid = parseHlsStreamUri(resolved.toString());
    if (valid != null) segments.add(valid);
  }

  if (segments.isEmpty) {
    throw UnsupportedError(
      'This HLS subtitle playlist has no usable subtitle segments.',
    );
  }
  if (segments.length > _maxSubtitleSegments) {
    throw UnsupportedError(
      'This HLS subtitle playlist is too large to load on mobile playback.',
    );
  }
  return segments;
}

/// Extracts normalized WebVTT cue blocks from a single WebVTT document.
///
/// Returns `null` if [body] is not a WebVTT file.
List<({String timing, String text})>? extractWebVttCueBlocks(String body) {
  final trimmed = body.replaceFirst('\uFEFF', '').trimLeft();
  if (!trimmed.startsWith('WEBVTT')) return null;

  final cues = <({String timing, String text})>[];
  final lines = LineSplitter.split(trimmed).toList();
  final block = <String>[];

  void flush() {
    if (block.isEmpty) return;
    final firstToken = block[0].split(RegExp(r'\s+')).first;
    if (firstToken == 'WEBVTT' ||
        firstToken == 'NOTE' ||
        firstToken == 'REGION' ||
        firstToken == 'STYLE' ||
        firstToken == 'HEADER') {
      block.clear();
      return;
    }

    var timingIndex = -1;
    if (block[0].contains(' --> ')) {
      timingIndex = 0;
    } else if (block.length >= 2 && block[1].contains(' --> ')) {
      timingIndex = 1;
    }

    if (timingIndex >= 0 && timingIndex + 1 < block.length) {
      final rawTiming = block[timingIndex].trim();
      final arrowIndex = rawTiming.indexOf(' --> ');
      if (arrowIndex > 0) {
        final start = _normalizeWebVttTimestamp(
          rawTiming.substring(0, arrowIndex).trim(),
        );
        final endAndSettings = rawTiming.substring(arrowIndex + 5).trim();
        final endToken = endAndSettings.split(RegExp(r'\s+')).first;
        final end = _normalizeWebVttTimestamp(endToken);
        final text = block.sublist(timingIndex + 1).join('\n').trim();
        if (start != null && end != null && text.isNotEmpty) {
          cues.add((timing: '$start --> $end', text: text));
        }
      }
    }
    block.clear();
  }

  for (final line in lines) {
    if (line.trim().isEmpty) {
      flush();
    } else {
      block.add(line);
    }
  }
  flush();
  return cues;
}

String? _normalizeWebVttTimestamp(String raw) {
  final match = RegExp(
    r'^(?:(\d+):)?(\d{2}):(\d{2})[.,](\d{3})$',
  ).firstMatch(raw);
  if (match == null) return null;
  final hours = match.group(1);
  final minutes = match.group(2)!;
  final seconds = match.group(3)!;
  final millis = match.group(4)!;
  if (hours == null) return '$minutes:$seconds.$millis';
  return '${hours.padLeft(2, '0')}:$minutes:$seconds.$millis';
}

/// Fetches all segments of a VOD HLS WebVTT subtitle playlist using
/// origin-scoped headers and merges them into a single WebVTT document.
///
/// Calls [isCurrent] between batches so cancelled or replaced sessions stop
/// fetching immediately. Returns `null` if cancelled.
Future<String?> loadHlsVodWebVttSubtitle(
  String playlistBody,
  Uri playlistUri,
  Map<String, String> Function(Uri) headersFor, {
  bool Function()? isCurrent,
}) async {
  final segments = parseHlsVodSubtitleSegments(playlistBody, playlistUri);
  final http = ScopedHttp(headersFor);
  final seen = <String>{};
  final merged = <({String timing, String text})>[];
  var sawWebVtt = false;

  for (var i = 0; i < segments.length; i += _subtitleFetchBatchSize) {
    if (isCurrent != null && !isCurrent()) return null;
    final end = (i + _subtitleFetchBatchSize).clamp(0, segments.length);
    final batch = segments.sublist(i, end);
    final responses = await Future.wait(
      batch.map((uri) async {
        try {
          return await http.text(uri);
        } on Object {
          return null;
        }
      }),
    );
    if (isCurrent != null && !isCurrent()) return null;
    for (final response in responses) {
      if (response == null) continue;
      final cues = extractWebVttCueBlocks(response.body);
      if (cues == null) continue;
      sawWebVtt = true;
      for (final cue in cues) {
        if (seen.add('${cue.timing}\n${cue.text}')) {
          merged.add(cue);
        }
      }
    }
  }

  if (!sawWebVtt) {
    throw UnsupportedError(
      'This HLS subtitle playlist does not contain WebVTT captions.',
    );
  }

  // Sort deterministically by start timestamp then end timestamp.
  merged.sort((a, b) {
    final aStart = _parseDuration(a.timing.split(' --> ')[0]);
    final bStart = _parseDuration(b.timing.split(' --> ')[0]);
    final startCmp = aStart.compareTo(bStart);
    if (startCmp != 0) return startCmp;
    final aEnd = _parseDuration(a.timing.split(' --> ')[1]);
    final bEnd = _parseDuration(b.timing.split(' --> ')[1]);
    return aEnd.compareTo(bEnd);
  });

  final buffer = StringBuffer('WEBVTT\n');
  for (final cue in merged) {
    buffer
      ..write('\n')
      ..write(cue.timing)
      ..write('\n')
      ..write(cue.text)
      ..write('\n');
  }
  return buffer.toString();
}

Duration _parseDuration(String timestamp) {
  final parts = timestamp.split(':');
  final secondsParts = parts.last.split('.');
  final hours = parts.length == 3 ? int.parse(parts[0]) : 0;
  final minutes = parts.length == 3 ? int.parse(parts[1]) : int.parse(parts[0]);
  final seconds = int.parse(secondsParts[0]);
  final millis = int.parse(secondsParts[1]);
  return Duration(
    hours: hours,
    minutes: minutes,
    seconds: seconds,
    milliseconds: millis,
  );
}
