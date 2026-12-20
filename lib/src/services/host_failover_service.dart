part of '../player_screen.dart';

// HLS masters can require several remote playlist/segment probes before
// libmpv exposes tracks or advances its clock. Do not abandon a healthy
// source merely because that discovery phase is slow.
const _hostFailoverTimeout = Duration(seconds: 45);
const _lastHostStartupTimeout = Duration(seconds: 60);
const _firstFrameTimeout = Duration(seconds: 30);
const _stallTimeout = Duration(seconds: 20);
const _playbackUnavailableMessage =
    'Playback failed. Try again or choose a different source.';

/// Owns candidate hosts, startup watchdog and playback stall recovery.
class HostFailoverService {
  HostFailoverService(this._session);
  final PlayerController _session;

  List<Uri> _candidateUris = const [];
  int _candidateIndex = 0;
  Timer? _hostTimeoutTimer;
  Timer? _stallTimer;
  bool _startupReady = false;
  bool _startupMediaDiscovered = false;
  _PlaybackSnapshot? _recovery;

  void _startHostTimeout(int generation) {
    _hostTimeoutTimer?.cancel();
    final timeout = _startupMediaDiscovered
        ? _firstFrameTimeout
        : _candidateIndex + 1 < _candidateUris.length
        ? _hostFailoverTimeout
        : _lastHostStartupTimeout;
    debugPrint(
      '[Player] Startup watchdog: ${timeout.inSeconds}s '
      '(source ${_candidateIndex + 1}/${_candidateUris.length}, '
      '${_startupMediaDiscovered ? 'waiting for first frame' : 'discovering media'})',
    );
    _hostTimeoutTimer = Timer(timeout, () {
      if (_session._current(generation) &&
          !_startupReady &&
          !_session._track._switchingQuality) {
        _handleFailure(
          generation,
          reason: 'Startup timeout after ${timeout.inSeconds}s',
        );
      }
    });
  }

  void _mediaDiscovered(int generation) {
    if (!_session._current(generation) ||
        _startupReady ||
        _session._track._switchingQuality ||
        _startupMediaDiscovered) {
      return;
    }
    _startupMediaDiscovered = true;
    // Give the first frame its own grace period, but only once per load.
    // Do not restart an intentionally paused player's cancelled timer.
    if (_hostTimeoutTimer?.isActive == true && _recovery == null) {
      _startHostTimeout(generation);
    }
  }

  void _ready(int generation) {
    if (!_session._current(generation)) return;
    if (!_startupReady) {
      debugPrint('[Player] Startup completed; playback position advanced.');
    }
    _startupReady = true;
    _hostTimeoutTimer?.cancel();
  }

  void _cancelStall() {
    _stallTimer?.cancel();
    _stallTimer = null;
  }

  void _watchStall(int generation) {
    if (!_session._current(generation) ||
        !_startupReady ||
        !_session._wantPlaying ||
        _session._track._switchingQuality) {
      return;
    }
    _stallTimer ??= Timer(_stallTimeout, () {
      _stallTimer = null;
      if (_session._current(generation) &&
          _session._wantPlaying &&
          _session._player?.state.completed != true &&
          !_session._track._switchingQuality) {
        _handleFailure(
          generation,
          reason: 'Playback stalled for ${_stallTimeout.inSeconds}s',
        );
      }
    });
  }

  void _handleFailure(
    int generation, {
    String reason = 'Media operation failed',
  }) {
    if (!_session._current(generation) || _session._track._switchingQuality) {
      return;
    }
    debugPrint(
      '[Player] Source ${_candidateIndex + 1}/${_candidateUris.length}: $reason',
    );
    if (_tryNextHost(generation)) return;
    final failed = ++_session._loadGeneration;
    _session._invalidateOperations();
    _session._update(() {
      _session._loading = false;
      _session._playing = false;
      _session._buffering = false;
      _session._hudVisible = true;
      _session._error = _playbackUnavailableMessage;
    });
    unawaited(
      _session._enqueue(() async {
        if (_session._current(failed)) await _session._disposePlayer();
      }),
    );
  }

  bool _tryNextHost(int generation) {
    if (!_session._current(generation) ||
        _candidateIndex + 1 >= _candidateUris.length) {
      return false;
    }
    final resume = _startupReady ? _session._snapshot() : _recovery;
    _candidateIndex++;
    debugPrint(
      '[Player] Trying source ${_candidateIndex + 1}/${_candidateUris.length}',
    );
    unawaited(
      _session._loadStream(
        _candidateUris[_candidateIndex],
        resetCandidates: false,
        resume: resume,
        bitratePreference: _session._track._selectedVariant,
      ),
    );
    return true;
  }

  List<Uri> _buildCandidateUris(Uri primary, List<String> alternativeHosts) {
    final seen = <String>{primary.toString()};
    final candidates = <Uri>[primary];

    for (final raw in alternativeHosts) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;

      Uri? candidate;
      if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
        final parsed = Uri.tryParse(trimmed);
        if (parsed != null && parsed.host.isNotEmpty) {
          candidate = primary.replace(
            scheme: parsed.scheme,
            host: parsed.host,
            port: parsed.hasPort ? parsed.port : null,
          );
        }
      } else {
        final parsed = Uri.tryParse('${primary.scheme}://$trimmed');
        if (parsed != null && parsed.host.isNotEmpty) {
          candidate = primary.replace(
            host: parsed.host,
            port: parsed.hasPort ? parsed.port : null,
          );
        }
      }

      if (candidate != null && seen.add(candidate.toString())) {
        candidates.add(candidate);
      }
    }
    return candidates;
  }
}
