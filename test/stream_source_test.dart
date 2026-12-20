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

  test('default configuration keeps disk caching and GPU acceleration', () {
    const config = AstrioPlayerConfig();
    expect(config.diskCache, isTrue);
    expect(config.enableHardwareAcceleration, isTrue);
    expect(config.cacheSizeBytes, 128 * 1024 * 1024);
    expect(config.fullscreenOnMobile, isFalse);
  });
}
