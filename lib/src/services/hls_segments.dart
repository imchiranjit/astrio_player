/// An interval in the rendition that can start with a new media segment.
typedef HlsSwitchPoint = ({Duration start, Duration at, Duration end});

bool canStartAtLowestHlsVariant(
  List<Duration>? current,
  List<Duration>? target,
  String? currentCodecs,
  String? targetCodecs,
) {
  if (current == null || target == null) return false;
  if (currentCodecs != null && targetCodecs != null) {
    List<String> families(String codecs) =>
        codecs
            .split(',')
            .map((codec) => codec.trim().toLowerCase().split('.').first)
            .toList()
          ..sort();
    if (families(currentCodecs).join(',') != families(targetCodecs).join(',')) {
      return false;
    }
  }
  return nextHlsSwitchPoint(current, target, Duration.zero) != null;
}

/// Reads the segment timeline of a finite media playlist.
///
/// A discontinuity can change the relationship between MPV's clock and the
/// sum of EXTINF durations, so it is excluded from scheduled switching.
List<Duration>? parseHlsSegmentTimeline(String playlist) {
  final lines = playlist.split(RegExp(r'\r?\n')).map((line) => line.trim());
  final ends = <Duration>[];
  var elapsed = 0.0;
  double? duration;
  var ended = false;
  for (final line in lines) {
    if (line == '#EXT-X-ENDLIST') {
      ended = true;
    } else if (line == '#EXT-X-DISCONTINUITY' || line == '#EXT-X-GAP') {
      return null;
    } else if (line.startsWith('#EXTINF:')) {
      if (duration != null) return null;
      duration = double.tryParse(line.substring(8).split(',').first.trim());
      if (duration == null || !duration.isFinite || duration <= 0) return null;
    } else if (line.isNotEmpty && !line.startsWith('#')) {
      if (duration == null) return null;
      elapsed += duration;
      if (!elapsed.isFinite) return null;
      ends.add(Duration(microseconds: (elapsed * 1000000).round()));
      duration = null;
    }
  }
  return ended && duration == null && ends.isNotEmpty ? ends : null;
}

HlsSwitchPoint? nextHlsSwitchPoint(
  List<Duration> current,
  List<Duration> target,
  Duration position,
) {
  const alignmentTolerance = Duration(milliseconds: 40);
  // mpv refreshes a newly selected demuxer track with a one-second overlap.
  // Give it headroom inside the new segment so the preceding one is not read.
  const preroll = Duration(milliseconds: 1250);
  const dispatchMargin = Duration(milliseconds: 100);
  var targetIndex = 0;
  for (var index = 0; index < current.length - 1; index++) {
    final start = current[index];
    if (start <= position) continue;
    while (targetIndex < target.length - 1 &&
        target[targetIndex] < start - alignmentTolerance) {
      targetIndex++;
    }
    if (targetIndex >= target.length - 1) return null;
    final targetStart = target[targetIndex];
    if ((targetStart - start).abs() > alignmentTolerance) continue;
    final alignedStart = start > targetStart ? start : targetStart;
    final currentEnd = current[index + 1];
    final targetEnd = target[targetIndex + 1];
    final end = currentEnd < targetEnd ? currentEnd : targetEnd;
    final at = alignedStart + preroll;
    if (at + dispatchMargin < end) {
      return (start: alignedStart, at: at, end: end);
    }
  }
  return null;
}
