import 'dart:typed_data';

Future<Uint8List> fetchWithoutRedirect(Uri uri, Map<String, String> headers) =>
    throw UnsupportedError('Browser fetch is unavailable');
