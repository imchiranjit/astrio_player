import 'dart:io';

import 'package:astrio_player/src/services/scoped_http.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'redirects use the headers configured for each request origin',
    () async {
      final original = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => original.close(force: true));
      final destination = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(() => destination.close(force: true));

      final start = Uri.http('127.0.0.1:${original.port}', '/original');
      final target = Uri.http('127.0.0.1:${destination.port}', '/target');
      String? originalLabel;
      String? destinationLabel;
      destination.listen((request) {
        destinationLabel = request.headers.value('X-Request-Label');
        request.response.write('playlist');
        request.response.close();
      });
      original.listen((request) {
        originalLabel = request.headers.value('X-Request-Label');
        request.response.redirect(target);
      });

      final result = await ScopedHttp(
        (uri) => uri.origin == start.origin
            ? const {'X-Request-Label': 'original'}
            : const {},
      ).text(start);

      expect(originalLabel, 'original');
      expect(destinationLabel, isNull);
      expect(result.uri, target);
      expect(result.body, 'playlist');
    },
  );
}
