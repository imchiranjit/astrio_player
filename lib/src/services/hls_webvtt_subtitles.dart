import 'dart:convert';

import 'hls_manifest_service.dart';
import 'scoped_http.dart';
import 'stream_uri_service.dart';

const _maxSubtitleSegments = 2000;
const _subtitleFetchBatchSize = 8;
const _maxLiveSubtitleCues = 200;

/// One media segment entry parsed from an HLS subtitle media playlist.
class HlsSubtitleSegment {
  const HlsSubtitleSegment({
    required this.uri,
    required this.start,
    required this.duration,
  });

  final Uri uri;
  final Duration start;
  final Duration duration;
}

/// Parses `#EXT-X-TARGETDURATION` clamped to a safe polling range (2–15 s).
Duration parseHlsSubtitleTargetDuration(String content) {
  final match = RegExp(
    r'^#EXT-X-TARGETDURATION:(\d+(?:\.\d+)?)',
    multiLine: true,
  ).firstMatch(content);
  final seconds = match == null ? 6.0 : (double.tryParse(match.group(1)!) ?? 6.0);
  return Duration(milliseconds: (seconds.clamp(2.0, 15.0) * 1000).round());
}

void _validateSubtitlePlaylistHeader(List<String> lines) {
  if (lines.any((line) => line.startsWith('#EXT-X-STREAM-INF:'))) {
    throw UnsupportedError(
      'Subtitle playlist must be a media playlist, not a master playlist.',
    );
  }
  if (lines.any((line) => line.startsWith('#EXT-X-KEY:'))) {
    throw UnsupportedError(
      'Encrypted HLS subtitle playlists are not supported on this backend.',
    );
  }
}

List<HlsSubtitleSegment> _parseMediaSegments(
  List<String> lines,
  Uri baseUri,
) {
  final segments = <HlsSubtitleSegment>[];
  var elapsed = Duration.zero;
  Duration? pendingDuration;

  for (final line in lines) {
    if (line.isEmpty) continue;
    if (line.startsWith('#EXTINF:')) {
      final raw = line.substring('#EXTINF:'.length).split(',').first.trim();
      final seconds = double.tryParse(raw);
      pendingDuration = seconds != null && seconds.isFinite && seconds >= 0
          ? Duration(milliseconds: (seconds * 1000).round())
          : Duration.zero;
      continue;
    }
    if (line.startsWith('#')) continue;
    final parsed = Uri.tryParse(line);
    if (parsed == null) continue;
    final resolved = parsed.hasScheme ? parsed : baseUri.resolveUri(parsed);
    final valid = parseHlsStreamUri(resolved.toString());
    if (valid != null) {
      final dur = pendingDuration ?? Duration.zero;
      segments.add(HlsSubtitleSegment(uri: valid, start: elapsed, duration: dur));
      elapsed += dur;
    }
    pendingDuration = null;
  }
  return segments;
}

/// Parses segment URIs from a VOD HLS subtitle media playlist.
///
/// Throws [UnsupportedError] for live playlists, encrypted playlists, master
/// playlists, or playlists with no usable HTTP(S) segment URIs.
List<Uri> parseHlsVodSubtitleSegments(String content, Uri baseUri) =>
    parseHlsVodSubtitleSegmentEntries(
      content,
      baseUri,
    ).map((entry) => entry.uri).toList();

/// Parses segment entries with cumulative `#EXTINF` offsets from a VOD HLS
/// subtitle media playlist.
List<HlsSubtitleSegment> parseHlsVodSubtitleSegmentEntries(
  String content,
  Uri baseUri,
) {
  final lines = LineSplitter.split(content).map((line) => line.trim()).toList();
  _validateSubtitlePlaylistHeader(lines);
  if (classifyHlsTimeline(content) != HlsTimeline.vod) {
    throw UnsupportedError(
      'Live HLS subtitle playlists must use the live subtitle loader.',
    );
  }
  final segments = _parseMediaSegments(lines, baseUri);
  if (segments.isEmpty) {
    throw UnsupportedError(
      'This HLS subtitle playlist has no usable subtitle segments.',
    );
  }
  if (segments.length > _maxSubtitleSegments) {
    throw UnsupportedError(
      'This HLS subtitle playlist is too large to load on this backend.',
    );
  }
  return segments;
}

/// Parses segment entries from a live HLS subtitle media playlist.
List<HlsSubtitleSegment> parseHlsLiveSubtitleSegmentEntries(
  String content,
  Uri baseUri,
) {
  final lines = LineSplitter.split(content).map((line) => line.trim()).toList();
  _validateSubtitlePlaylistHeader(lines);
  final segments = _parseMediaSegments(lines, baseUri);
  if (segments.isEmpty) {
    throw UnsupportedError(
      'This HLS subtitle playlist has no usable subtitle segments.',
    );
  }
  return segments;
}

/// Parsed `X-TIMESTAMP-MAP` values from a WebVTT header.
typedef WebVttTimestampMap = ({int? mpegts, Duration? local});

/// Parses `X-TIMESTAMP-MAP=MPEGTS:...,LOCAL:...` from a WebVTT header block.
WebVttTimestampMap? parseWebVttTimestampMap(String body) {
  final match = RegExp(
    r'^X-TIMESTAMP-MAP=(.+)$',
    multiLine: true,
    caseSensitive: false,
  ).firstMatch(body);
  if (match == null) return null;

  int? mpegts;
  Duration? local;
  for (final part in match.group(1)!.split(',')) {
    final kv = part.trim();
    final colon = kv.indexOf(':');
    if (colon <= 0) continue;
    final key = kv.substring(0, colon).trim().toUpperCase();
    final value = kv.substring(colon + 1).trim();
    if (key == 'MPEGTS') {
      mpegts = int.tryParse(value);
    } else if (key == 'LOCAL') {
      final normalized = _normalizeWebVttTimestamp(value);
      if (normalized != null) local = _parseDuration(normalized);
    }
  }
  return mpegts == null && local == null ? null : (mpegts: mpegts, local: local);
}

typedef _RawCue = ({Duration start, Duration end, String text});

List<_RawCue>? _extractRawWebVttCues(String body) {
  final trimmed = body.replaceFirst('\uFEFF', '').trimLeft();
  if (!trimmed.startsWith('WEBVTT')) return null;

  final cues = <_RawCue>[];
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
        final startNorm = _normalizeWebVttTimestamp(
          rawTiming.substring(0, arrowIndex).trim(),
        );
        final endAndSettings = rawTiming.substring(arrowIndex + 5).trim();
        final endToken = endAndSettings.split(RegExp(r'\s+')).first;
        final endNorm = _normalizeWebVttTimestamp(endToken);
        final text = block.sublist(timingIndex + 1).join('\n').trim();
        if (startNorm != null && endNorm != null && text.isNotEmpty) {
          cues.add((
            start: _parseDuration(startNorm),
            end: _parseDuration(endNorm),
            text: text,
          ));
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

/// Extracts normalized WebVTT cue blocks from a single WebVTT document.
///
/// Returns `null` if [body] is not a WebVTT file.
List<({String timing, String text})>? extractWebVttCueBlocks(String body) {
  final raw = _extractRawWebVttCues(body);
  if (raw == null) return null;
  return [
    for (final cue in raw)
      (
        timing: '${_formatTimestamp(cue.start)} --> ${_formatTimestamp(cue.end)}',
        text: cue.text,
      ),
  ];
}

Duration _computeTimestampOffset({
  required String body,
  required List<_RawCue> cues,
  required Duration segmentStart,
  required int? baseMpegts,
}) {
  if (cues.isEmpty || baseMpegts == null) return Duration.zero;
  final map = parseWebVttTimestampMap(body);
  final mpegts = map?.mpegts;
  if (mpegts == null || mpegts == baseMpegts) return Duration.zero;

  // Only shift when cues look segment-relative (avoid double-shifting streams
  // whose WebVTT cues already carry absolute presentation timestamps).
  final firstStart = cues.first.start;
  if (segmentStart <= const Duration(seconds: 2) ||
      firstStart >= segmentStart - const Duration(seconds: 2)) {
    return Duration.zero;
  }

  final mpegtsDelta = Duration(
    microseconds: (((mpegts - baseMpegts) * 1000000) / 90000).round(),
  );
  final localOffset = map?.local ?? Duration.zero;
  final offset = mpegtsDelta - localOffset;
  return offset.isNegative ? Duration.zero : offset;
}

String _serializeWebVtt(List<_RawCue> cues) {
  cues.sort((a, b) {
    final startCmp = a.start.compareTo(b.start);
    return startCmp != 0 ? startCmp : a.end.compareTo(b.end);
  });
  final buffer = StringBuffer('WEBVTT\n');
  for (final cue in cues) {
    buffer
      ..write('\n')
      ..write(_formatTimestamp(cue.start))
      ..write(' --> ')
      ..write(_formatTimestamp(cue.end))
      ..write('\n')
      ..write(cue.text)
      ..write('\n');
  }
  return buffer.toString();
}

String _formatTimestamp(Duration value) {
  final clamped = value.isNegative ? Duration.zero : value;
  final hours = clamped.inHours.toString().padLeft(2, '0');
  final minutes = clamped.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = clamped.inSeconds.remainder(60).toString().padLeft(2, '0');
  final millis = clamped.inMilliseconds.remainder(1000).toString().padLeft(3, '0');
  return '$hours:$minutes:$seconds.$millis';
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

List<HlsSubtitleSegment> _prioritizeAroundPosition(
  List<HlsSubtitleSegment> segments,
  Duration position,
) {
  if (position <= Duration.zero || segments.length <= _subtitleFetchBatchSize) {
    return segments;
  }
  var anchor = 0;
  for (var i = 0; i < segments.length; i++) {
    final seg = segments[i];
    if (seg.start <= position) {
      anchor = i;
    } else {
      break;
    }
  }
  final ordered = <HlsSubtitleSegment>[segments[anchor]];
  if (anchor != 0) ordered.add(segments.first);
  var left = anchor - 1;
  var right = anchor + 1;
  // Seed with the active window around `anchor` first, then expand outward.
  while (left >= 1 || right < segments.length) {
    if (right < segments.length &&
        (left < 1 || ordered.length % 2 == 1 || right - anchor <= 4)) {
      ordered.add(segments[right++]);
    } else if (left >= 1) {
      ordered.add(segments[left--]);
    }
  }
  return ordered;
}

/// Fetches all segments of a VOD HLS WebVTT subtitle playlist using
/// origin-scoped headers and merges them into a single WebVTT document.
///
/// When [priorityPosition] is positive, segments around that playback offset
/// are fetched first. When [onProgress] is provided, partial merged WebVTT
/// documents are delivered after each batch that yields new cues so captions
/// appear immediately on long videos.
///
/// Calls [isCurrent] between batches so cancelled or replaced sessions stop
/// fetching immediately. Returns `null` if cancelled.
Future<String?> loadHlsVodWebVttSubtitle(
  String playlistBody,
  Uri playlistUri,
  Map<String, String> Function(Uri) headersFor, {
  Duration priorityPosition = Duration.zero,
  bool Function()? isCurrent,
  void Function(String partialVtt)? onProgress,
}) async {
  final rawSegments = parseHlsVodSubtitleSegmentEntries(playlistBody, playlistUri);
  final segments = _prioritizeAroundPosition(rawSegments, priorityPosition);
  final http = ScopedHttp(headersFor);
  final seen = <String>{};
  final merged = <_RawCue>[];
  var sawWebVtt = false;
  int? baseMpegts;

  // Establish baseline MPEGTS from the chronological first segment when known.
  final firstOrdered = rawSegments.first;
  for (var i = 0; i < segments.length; i += _subtitleFetchBatchSize) {
    if (isCurrent != null && !isCurrent()) return null;
    final end = (i + _subtitleFetchBatchSize).clamp(0, segments.length);
    final batch = segments.sublist(i, end);
    final responses = await Future.wait(
      batch.map((seg) async {
        try {
          return (seg: seg, response: await http.text(seg.uri));
        } on Object {
          return (seg: seg, response: null);
        }
      }),
    );
    if (isCurrent != null && !isCurrent()) return null;

    // Process chronological order within the batch so segment 0 establishes
    // baseMpegts before shifted segments are evaluated.
    final orderedResponses = responses.toList()
      ..sort((a, b) => a.seg.start.compareTo(b.seg.start));
    var added = false;
    for (final item in orderedResponses) {
      final response = item.response;
      if (response == null) continue;
      final cues = _extractRawWebVttCues(response.body);
      if (cues == null) continue;
      sawWebVtt = true;
      if (baseMpegts == null && item.seg.uri == firstOrdered.uri) {
        baseMpegts = parseWebVttTimestampMap(response.body)?.mpegts;
      }
      final offset = _computeTimestampOffset(
        body: response.body,
        cues: cues,
        segmentStart: item.seg.start,
        baseMpegts: baseMpegts,
      );
      for (final cue in cues) {
        final shifted = (
          start: cue.start + offset,
          end: cue.end + offset,
          text: cue.text,
        );
        final key = '${shifted.start.inMilliseconds}-${shifted.end.inMilliseconds}\n${shifted.text}';
        if (seen.add(key)) {
          merged.add(shifted);
          added = true;
        }
      }
    }

    if (added && onProgress != null) {
      onProgress(_serializeWebVtt(merged));
    }
  }

  if (!sawWebVtt) {
    throw UnsupportedError(
      'This HLS subtitle playlist does not contain WebVTT captions.',
    );
  }
  return _serializeWebVtt(merged);
}

/// Incrementally fetches and merges new WebVTT segments from a live rolling
/// HLS subtitle playlist.
class HlsLiveWebVttLoader {
  HlsLiveWebVttLoader(this.headersFor);

  final Map<String, String> Function(Uri) headersFor;
  final Set<String> _fetchedSegmentUris = {};
  final Set<String> _seenCueKeys = {};
  final List<_RawCue> _cues = [];
  int? _baseMpegts;
  bool _sawWebVtt = false;

  /// Fetches any newly advertised segments from [playlistBody].
  /// Returns an updated WebVTT document when new cues are added, or `null`
  /// if no new cues arrived or if [isCurrent] turned `false`.
  Future<String?> ingestPlaylist(
    String playlistBody,
    Uri playlistUri, {
    bool Function()? isCurrent,
  }) async {
    final segments = parseHlsLiveSubtitleSegmentEntries(playlistBody, playlistUri);
    final pending = segments
        .where((seg) => _fetchedSegmentUris.add(seg.uri.toString()))
        .toList();
    if (pending.isEmpty) return null;

    final http = ScopedHttp(headersFor);
    var added = false;
    for (final seg in pending) {
      if (isCurrent != null && !isCurrent()) return null;
      try {
        final response = await http.text(seg.uri);
        if (isCurrent != null && !isCurrent()) return null;
        final cues = _extractRawWebVttCues(response.body);
        if (cues == null) continue;
        _sawWebVtt = true;
        _baseMpegts ??= parseWebVttTimestampMap(response.body)?.mpegts;
        final offset = _computeTimestampOffset(
          body: response.body,
          cues: cues,
          segmentStart: seg.start,
          baseMpegts: _baseMpegts,
        );
        for (final cue in cues) {
          final shifted = (
            start: cue.start + offset,
            end: cue.end + offset,
            text: cue.text,
          );
          final key =
              '${shifted.start.inMilliseconds}-${shifted.end.inMilliseconds}\n${shifted.text}';
          if (_seenCueKeys.add(key)) {
            _cues.add(shifted);
            added = true;
          }
        }
      } on Object {
        // Keep the live subtitle loop running if one segment times out.
      }
    }

    if (!_sawWebVtt) {
      throw UnsupportedError(
        'This live HLS subtitle playlist does not contain WebVTT captions.',
      );
    }
    if (!added) return null;

    _cues.sort((a, b) {
      final startCmp = a.start.compareTo(b.start);
      return startCmp != 0 ? startCmp : a.end.compareTo(b.end);
    });
    if (_cues.length > _maxLiveSubtitleCues) {
      _cues.removeRange(0, _cues.length - _maxLiveSubtitleCues);
    }
    return _serializeWebVtt(_cues);
  }
}
