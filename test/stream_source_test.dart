import 'package:astrio_player/astrio_player.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('source supports a simple HLS URL without thumbnails or headers', () {
    final source = StreamSource.fromUrl('https://example.test/master.jpg');
    expect(source.videoUri.path, '/master.jpg');
    expect(source.vttUri, isNull);
    expect(source.spriteUri, isNull);
    expect(source.httpHeaders, isEmpty);
  });

  test('source accepts caller headers and optional sprite URLs', () {
    final source = StreamSource.fromUrl(
      'https://example.test/master.css',
      vttUrl: 'https://example.test/thumbs.vtt',
      spriteUrl: 'https://example.test/sprite.png',
      httpHeaders: {'Authorization': 'Bearer test-token'},
    );
    expect(source.vttUri?.path, '/thumbs.vtt');
    expect(source.spriteUri?.path, '/sprite.png');
    expect(source.httpHeaders['Authorization'], 'Bearer test-token');
  });

  test('default configuration keeps the cache budget and GPU acceleration', () {
    const config = AstrioPlayerConfig();
    expect(config.enableHardwareAcceleration, isTrue);
    expect(config.cacheSizeBytes, 128 * 1024 * 1024);
    expect(config.fullscreenOnMobile, isFalse);
  });

  test('request headers match the exact configured scheme, host, and port', () {
    final source = StreamSource.fromUrl(
      'https://video.test/master.m3u8',
      httpHeaders: const {'X-Origin': 'video'},
      httpHeadersByOrigin: {
        Uri.parse('https://cdn.test:8443'): const {'X-Origin': 'cdn'},
      },
    );
    expect(source.headersFor(Uri.parse('https://video.test/chunk.ts')), {
      'X-Origin': 'video',
    });
    expect(source.headersFor(Uri.parse('https://cdn.test:8443/chunk.ts')), {
      'X-Origin': 'cdn',
    });
    expect(source.headersFor(Uri.parse('http://video.test/chunk.ts')), isEmpty);
    expect(source.headersFor(Uri.parse('https://cdn.test/chunk.ts')), isEmpty);
    expect(
      source.headersFor(Uri.parse('https://other.video.test/chunk.ts')),
      isEmpty,
    );
  });
}
