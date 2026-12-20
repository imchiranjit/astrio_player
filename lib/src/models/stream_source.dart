/// Describes an authorized HTTP(S) HLS stream and optional preview images.
///
/// Headers are supplied by the host app. No service-specific headers are
/// assumed. The same headers are forwarded to manifest/thumbnail requests
/// and to the native media engine (subject to browser restrictions on web).
class StreamSource {
  const StreamSource({
    this.title = '',
    this.subtitle = '',
    required this.videoUri,
    this.vttUri,
    this.spriteUri,
    this.alternativeHosts = const [],
    this.httpHeaders = const {},
  });

  factory StreamSource.fromUrl(
    String url, {
    String title = '',
    String subtitle = '',
    String? vttUrl,
    String? spriteUrl,
    List<String> alternativeHosts = const [],
    Map<String, String> httpHeaders = const {},
  }) => StreamSource(
    title: title,
    subtitle: subtitle,
    videoUri: Uri.parse(url),
    vttUri: vttUrl == null ? null : Uri.parse(vttUrl),
    spriteUri: spriteUrl == null ? null : Uri.parse(spriteUrl),
    alternativeHosts: alternativeHosts,
    httpHeaders: httpHeaders,
  );

  final String title, subtitle;
  final Uri videoUri;
  final Uri? vttUri, spriteUri;
  final List<String> alternativeHosts;
  final Map<String, String> httpHeaders;
}
