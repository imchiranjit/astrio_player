import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'scoped_http_stub.dart'
    if (dart.library.js_interop) 'scoped_http_web.dart'
    as platform;
import 'stream_uri_service.dart';

/// Resolves request headers again at every redirect, including scheme changes.
class ScopedHttp {
  const ScopedHttp(this.headersFor);

  final Map<String, String> Function(Uri) headersFor;

  Future<({String body, Uri uri})> text(Uri uri) async {
    final result = await bytes(uri);
    return (body: utf8.decode(result.bytes), uri: result.uri);
  }

  Future<({Uint8List bytes, Uri uri})> bytes(Uri uri) async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 10),
      ),
    );
    try {
      for (var i = 0; i <= 5; i++) {
        final headers = headersFor(uri);
        if (kIsWeb && headers.isNotEmpty) {
          // Browsers do not expose cross-origin redirect destinations to Dart.
          // Reject redirects on requests carrying app-supplied headers.
          return (
            bytes: await platform.fetchWithoutRedirect(uri, headers),
            uri: uri,
          );
        }
        final response = await dio.getUri<List<int>>(
          uri,
          options: Options(
            headers: headers,
            responseType: ResponseType.bytes,
            followRedirects: false,
            validateStatus: (status) =>
                status != null &&
                (status >= 200 && status < 300 ||
                    const [301, 302, 303, 307, 308].contains(status)),
          ),
        );
        final location = response.headers.value('location');
        if (response.statusCode! < 300) {
          return (
            bytes: Uint8List.fromList(response.data!),
            uri: response.realUri,
          );
        }
        final next = location == null
            ? null
            : parseHlsStreamUri(uri.resolve(location).toString());
        if (next == null) throw StateError('Invalid redirect destination');
        uri = next;
      }
      throw StateError('Too many redirects');
    } finally {
      dio.close(force: true);
    }
  }
}
