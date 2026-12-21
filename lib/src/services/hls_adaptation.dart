/// Chooses the next HLS bitrate using the player's forward buffer.
///
/// mpv can spend long periods without reading when its cache is full. Using
/// buffer health avoids treating those idle periods as slow network reads.
class HlsAdaptation {
  HlsAdaptation(this.bitrates);

  /// Distinct positive bitrates in ascending order.
  final List<int> bitrates;
  double? _previousBuffer;
  int _lowSamples = 0;
  int _healthySamples = 0;
  Duration _nextDowngrade = Duration.zero;
  Duration _nextUpgrade = Duration.zero;

  void resetSamples() {
    _previousBuffer = null;
    _lowSamples = 0;
    _healthySamples = 0;
  }

  int? sample({
    required int activeBitrate,
    required Duration elapsed,
    required double? bufferedSeconds,
    required bool buffering,
    required bool endOfStream,
  }) {
    final index = bitrates.indexOf(activeBitrate);
    if (index == -1) {
      resetSamples();
      return null;
    }

    final previous = _previousBuffer;
    final draining =
        bufferedSeconds != null &&
        previous != null &&
        bufferedSeconds <= 2 &&
        previous - bufferedSeconds >= 0.35;
    _previousBuffer = bufferedSeconds;
    _lowSamples = !endOfStream && (buffering || draining) ? _lowSamples + 1 : 0;
    _healthySamples =
        !buffering && bufferedSeconds != null && bufferedSeconds >= 12
        ? _healthySamples + 1
        : 0;

    if (index > 0 && _lowSamples >= 2 && elapsed >= _nextDowngrade) {
      return bitrates[index - 1];
    }
    if (index < bitrates.length - 1 &&
        _healthySamples >= 3 &&
        elapsed >= _nextUpgrade) {
      return bitrates[index + 1];
    }
    return null;
  }

  void switched(Duration elapsed, {required bool success}) {
    resetSamples();
    _nextDowngrade = elapsed + Duration(seconds: success ? 6 : 30);
    _nextUpgrade = elapsed + const Duration(seconds: 30);
  }
}
