import '../services/stream_uri_service.dart';

/// Describes an authorized HTTP(S) HLS stream and optional preview images.
///
/// Headers are supplied by the host app. No service-specific headers are
/// assumed. Headers are scoped to the video origin by default. Use
/// [httpHeadersByOrigin] to supply separate headers to other origins.
class StreamSource {
  const StreamSource({
    this.title = '',
    this.subtitle = '',
    required this.videoUri,
    this.vttUri,
    this.spriteUri,
    this.alternativeHosts = const [],
    this.httpHeaders = const {},
    this.httpHeadersByOrigin = const {},
  });

  factory StreamSource.fromUrl(
    String url, {
    String title = '',
    String subtitle = '',
    String? vttUrl,
    String? spriteUrl,
    List<String> alternativeHosts = const [],
    Map<String, String> httpHeaders = const {},
    Map<Uri, Map<String, String>> httpHeadersByOrigin = const {},
  }) => StreamSource(
    title: title,
    subtitle: subtitle,
    videoUri: Uri.parse(url),
    vttUri: vttUrl == null ? null : Uri.parse(vttUrl),
    spriteUri: spriteUrl == null ? null : Uri.parse(spriteUrl),
    alternativeHosts: alternativeHosts,
    httpHeaders: httpHeaders,
    httpHeadersByOrigin: httpHeadersByOrigin,
  );

  final String title, subtitle;
  final Uri videoUri;
  final Uri? vttUri, spriteUri;
  final List<String> alternativeHosts;
  final Map<String, String> httpHeaders;
  final Map<Uri, Map<String, String>> httpHeadersByOrigin;

  Map<String, String> headersFor(Uri uri) {
    for (final entry in httpHeadersByOrigin.entries) {
      if (sameUriOrigin(entry.key, uri)) return entry.value;
    }
    return sameUriOrigin(videoUri, uri) ? httpHeaders : const {};
  }
}
