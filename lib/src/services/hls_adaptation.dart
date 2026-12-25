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
  Duration _nextUpgrade = const Duration(seconds: 12);
  final Map<int, int> _upgradeFailures = {};
  final Map<int, Duration> _retryAfter = {};
  (int, Duration)? _lastUpgrade;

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
    if (index == bitrates.length - 1) return null;
    final next = bitrates[index + 1];
    if (_healthySamples >= 3 &&
        elapsed >= _nextUpgrade &&
        elapsed >= (_retryAfter[next] ?? Duration.zero)) {
      return next;
    }
    return null;
  }

  void switched(
    Duration elapsed, {
    required int from,
    required int to,
    required bool success,
  }) {
    resetSamples();
    _nextDowngrade = elapsed + Duration(seconds: success ? 6 : 30);
    _nextUpgrade = elapsed + const Duration(seconds: 30);
    if (to > from) {
      if (success) {
        _lastUpgrade = (to, elapsed);
      } else {
        _backOff(to, elapsed);
      }
    } else if (success) {
      final upgrade = _lastUpgrade;
      if (upgrade != null && upgrade.$1 == from) {
        if (elapsed - upgrade.$2 <= const Duration(minutes: 2)) {
          _backOff(from, elapsed);
        } else {
          _upgradeFailures.remove(from);
          _retryAfter.remove(from);
        }
      }
      _lastUpgrade = null;
    }
  }

  void _backOff(int bitrate, Duration elapsed) {
    final failures = ((_upgradeFailures[bitrate] ?? 0) + 1).clamp(1, 4);
    _upgradeFailures[bitrate] = failures;
    _retryAfter[bitrate] = elapsed + Duration(minutes: 1 << failures);
  }
}
