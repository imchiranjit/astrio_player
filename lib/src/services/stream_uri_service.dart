Uri? parseHlsStreamUri(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      !(uri.scheme == 'https' || uri.scheme == 'http')) {
    return null;
  }
  return uri;
}

bool sameUriOrigin(Uri first, Uri second) =>
    first.scheme == second.scheme &&
    first.host == second.host &&
    first.port == second.port;

Uri replaceUriOrigin(Uri uri, Uri source, Uri target) {
  if (!sameUriOrigin(uri, source)) return uri;
  return uri.replace(
    scheme: target.scheme,
    host: target.host,
    port: target.hasPort ? target.port : null,
  );
}
