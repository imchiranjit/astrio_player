import 'package:astrio_player/src/services/hls_manifest_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only an ending media playlist has a stable timeline', () {
    expect(
      classifyHlsTimeline(
        '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=400000\nlow.m3u8',
      ),
      HlsTimeline.unknown,
    );
    const live = '#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXT-X-MEDIA-SEQUENCE:80\n';
    expect(classifyHlsTimeline(live), HlsTimeline.live);
    expect(classifyHlsTimeline('$live#EXT-X-ENDLIST\n'), HlsTimeline.vod);
  });
}
