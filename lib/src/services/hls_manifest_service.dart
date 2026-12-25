import 'package:media_kit/media_kit.dart';

import '../models/hls_variant.dart';
import '../models/hls_rendition.dart';
import 'stream_uri_service.dart';
import 'scoped_http.dart';

Map<String, String> _parseHlsAttributes(String source) {
  final attributes = <String, String>{};
  var index = 0;
  while (index < source.length) {
    final equals = source.indexOf('=', index);
    if (equals < 0) break;
    final key = source.substring(index, equals).trim();
    index = equals + 1;
    if (index >= source.length) break;

    String value;
    if (source[index] == '"') {
      final endQuote = source.indexOf('"', index + 1);
      if (endQuote < 0) break;
      value = source.substring(index + 1, endQuote);
      index = endQuote + 1;
    } else {
      final comma = source.indexOf(',', index);
      final end = comma < 0 ? source.length : comma;
      value = source.substring(index, end).trim();
      index = end;
    }

    if (key.isNotEmpty) attributes[key] = value;
    final comma = source.indexOf(',', index);
    if (comma < 0) break;
    index = comma + 1;
  }
  return attributes;
}

List<HlsAudioRendition> parseHlsAudioRenditions(String content) {
  const prefix = '#EXT-X-MEDIA:';
  return [
    for (final line in content.split(RegExp(r'\r?\n')))
      if (line.trim().startsWith(prefix))
        if (_parseHlsAttributes(line.trim().substring(prefix.length))
            case final attributes when attributes['TYPE'] == 'AUDIO')
          HlsAudioRendition(
            groupId: attributes['GROUP-ID'],
            name: attributes['NAME'],
            language: attributes['LANGUAGE'],
            channels: attributes['CHANNELS'],
          ),
  ];
}

List<HlsSubtitleRendition> parseHlsSubtitleRenditions(
  String content, {
  Uri? baseUri,
}) {
  const prefix = '#EXT-X-MEDIA:';
  final renditions = <HlsSubtitleRendition>[];
  for (final line in content.split(RegExp(r'\r?\n'))) {
    final trimmed = line.trim();
    if (!trimmed.startsWith(prefix)) continue;
    final attributes = _parseHlsAttributes(trimmed.substring(prefix.length));
    if (attributes['TYPE'] != 'SUBTITLES') continue;

    Uri? subtitleUri;
    final rawUri = attributes['URI']?.trim();
    final parsedUri = rawUri == null || rawUri.isEmpty
        ? null
        : Uri.tryParse(rawUri);
    if (parsedUri != null && (parsedUri.hasScheme || baseUri != null)) {
      final resolvedUri = parsedUri.hasScheme
          ? parsedUri
          : baseUri!.resolveUri(parsedUri);
      subtitleUri = parseHlsStreamUri(resolvedUri.toString());
    }

    renditions.add(
      HlsSubtitleRendition(
        groupId: attributes['GROUP-ID'],
        name: attributes['NAME'],
        language: attributes['LANGUAGE'],
        uri: subtitleUri,
      ),
    );
  }
  return renditions;
}

List<SubtitleTrack> hlsSubtitleTracks(List<HlsSubtitleRendition> renditions) {
  final seenUris = <String>{};
  return [
    for (final rendition in renditions)
      if (rendition.uri case final uri? when seenUris.add(uri.toString()))
        SubtitleTrack.uri(
          uri.toString(),
          title: rendition.name,
          language: rendition.language,
        ),
  ];
}

List<SubtitleTrack> buildSubtitleOptions({
  required List<SubtitleTrack> detectedTracks,
  required List<HlsSubtitleRendition> hlsRenditions,
}) {
  final tracks = <String, SubtitleTrack>{
    for (final track in detectedTracks)
      if (track.id != 'auto' && track.id != 'no') track.id: track,
  };
  // Prefer all native tracks. Expose remaining manifest renditions only if
  // they cannot be matched to an existing engine track.
  String norm(String? value) => value?.trim().toLowerCase() ?? '';
  final ambiguousNative = tracks.values.any(
    (track) =>
        !track.uri && norm(track.language).isEmpty && norm(track.title).isEmpty,
  );
  for (final fallback in hlsSubtitleTracks(hlsRenditions)) {
    if (ambiguousNative) break;
    final matched = tracks.values.any((track) {
      if (track.id == fallback.id) return true;
      final leftLang = norm(track.language);
      final rightLang = norm(fallback.language);
      final leftTitle = norm(track.title);
      final rightTitle = norm(fallback.title);
      if (leftLang.isNotEmpty &&
          rightLang.isNotEmpty &&
          leftLang != rightLang) {
        return false;
      }
      if (leftTitle.isNotEmpty && rightTitle.isNotEmpty) {
        return leftTitle == rightTitle;
      }
      return leftLang.isNotEmpty && leftLang == rightLang;
    });
    if (!matched) tracks[fallback.id] = fallback;
  }
  return [SubtitleTrack.no(), ...tracks.values];
}

List<HlsVariant> parseHlsMasterPlaylist(String content, Uri baseUri) {
  final lines = content.split(RegExp(r'\r?\n'));
  final variants = <HlsVariant>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (!line.startsWith('#EXT-X-STREAM-INF:')) continue;
    final attrs = line.substring('#EXT-X-STREAM-INF:'.length);
    final resMatch = RegExp(r'RESOLUTION=(\d+)x(\d+)').firstMatch(attrs);
    final bwMatch = RegExp(r'(?:^|,)BANDWIDTH=(\d+)').firstMatch(attrs);
    final nameMatch = RegExp(r'NAME="([^"]+)"').firstMatch(attrs);

    String? nextUriLine;
    for (var j = i + 1; j < lines.length; j++) {
      final candidate = lines[j].trim();
      if (candidate.isEmpty) continue;
      if (candidate.startsWith('#')) continue;
      nextUriLine = candidate;
      i = j;
      break;
    }
    if (nextUriLine == null) continue;
    final resolved = Uri.tryParse(nextUriLine);
    if (resolved == null) continue;
    final uri = resolved.hasScheme ? resolved : baseUri.resolveUri(resolved);
    if (!(uri.scheme == 'http' || uri.scheme == 'https')) continue;

    variants.add(
      HlsVariant(
        uri: uri,
        width: resMatch != null ? int.tryParse(resMatch.group(1)!) : null,
        height: resMatch != null ? int.tryParse(resMatch.group(2)!) : null,
        bandwidth: bwMatch != null ? int.tryParse(bwMatch.group(1)!) : null,
        name: nameMatch?.group(1),
        codecs: _parseHlsAttributes(attrs)['CODECS'],
      ),
    );
  }
  variants.sort((a, b) {
    final hCmp = (b.height ?? 0).compareTo(a.height ?? 0);
    if (hCmp != 0) return hCmp;
    return (b.bandwidth ?? 0).compareTo(a.bandwidth ?? 0);
  });
  return variants;
}

typedef HlsManifestFetcher = Future<String?> Function(
  Uri uri,
  Map<String, String> headers,
);

enum HlsTimeline { unknown, live, vod }

/// A master playlist does not describe the lifetime of its media playlists.
HlsTimeline classifyHlsTimeline(String content) {
  final lines = content.split(RegExp(r'\r?\n')).map((line) => line.trim());
  if (!lines.any((line) => line.startsWith('#EXT-X-TARGETDURATION:'))) {
    return HlsTimeline.unknown;
  }
  return lines.any(
        (line) =>
            line == '#EXT-X-ENDLIST' || line == '#EXT-X-PLAYLIST-TYPE:VOD',
      )
      ? HlsTimeline.vod
      : HlsTimeline.live;
}

/// Fetches manifests without owning player state. Parsing also works offline.
class HlsManifestService {
  const HlsManifestService();

  Future<String?> fetch(
    Uri uri,
    Map<String, String> headers, {
    HlsManifestFetcher? fetcher,
  }) async {
    final result = await fetchResolved(
      uri,
      (target) => sameUriOrigin(uri, target) ? headers : const {},
      fetcher: fetcher,
    );
    return result?.body;
  }

  Future<({String body, Uri uri})?> fetchResolved(
    Uri uri,
    Map<String, String> Function(Uri) headersFor, {
    HlsManifestFetcher? fetcher,
  }) async {
    if (fetcher != null) {
      final body = await fetcher(uri, headersFor(uri));
      return body == null ? null : (body: body, uri: uri);
    }
    return ScopedHttp(headersFor).text(uri);
  }
}
