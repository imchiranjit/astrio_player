import 'package:astrio_player/src/services/hls_segments.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'conservative startup requires a viable upgrade from the lowest tier',
    () {
      const aligned = [Duration(seconds: 2), Duration(seconds: 4)];
      const short = [Duration(seconds: 1), Duration(seconds: 2)];
      expect(
        canStartAtLowestHlsVariant(
          aligned,
          aligned,
          'avc1.42001e,mp4a.40.2',
          'avc1.640028,mp4a.40.2',
        ),
        isTrue,
      );
      expect(canStartAtLowestHlsVariant(short, short, null, null), isFalse);
      expect(
        canStartAtLowestHlsVariant(aligned, aligned, 'avc1', 'hvc1'),
        isFalse,
      );
      expect(canStartAtLowestHlsVariant(aligned, null, null, null), isFalse);
    },
  );

  test('uses EXTINF durations and waits for the next aligned segment', () {
    final timeline = parseHlsSegmentTimeline('''
#EXTM3U
#EXTINF:2.002,
a.ts
#EXTINF:3.3,
b.ts
#EXTINF:2.1,
c.ts
#EXT-X-ENDLIST
''')!;
    final point = nextHlsSwitchPoint(
      timeline,
      timeline,
      const Duration(milliseconds: 800),
    );
    expect(point?.start, const Duration(milliseconds: 2002));
    expect(point?.at, const Duration(milliseconds: 3252));
    expect(point?.end, const Duration(milliseconds: 5302));
  });

  test('skips misaligned boundaries and segments shorter than mpv preroll', () {
    const current = [
      Duration(seconds: 2),
      Duration(seconds: 3),
      Duration(seconds: 5),
      Duration(seconds: 7),
    ];
    const target = [
      Duration(milliseconds: 2100),
      Duration(seconds: 3),
      Duration(seconds: 5),
      Duration(seconds: 7),
    ];
    final point = nextHlsSwitchPoint(current, target, Duration.zero);
    expect(point?.start, const Duration(seconds: 3));
    expect(
      nextHlsSwitchPoint(current, target, const Duration(seconds: 5)),
      isNull,
    );
    expect(
      nextHlsSwitchPoint(
        const [Duration(seconds: 1), Duration(seconds: 2)],
        const [Duration(seconds: 1), Duration(seconds: 2)],
        Duration.zero,
      ),
      isNull,
    );
  });

  test(
    'does not schedule finite-timeline switches through discontinuities',
    () {
      expect(
        parseHlsSegmentTimeline(
          '#EXTINF:2,\na.ts\n#EXT-X-DISCONTINUITY\n#EXTINF:2,\nb.ts\n#EXT-X-ENDLIST',
        ),
        isNull,
      );
    },
  );
}
