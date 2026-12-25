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

/// Maps raw engine/network error text to a concise, user-friendly explanation.
String classifyPlaybackError(String? raw) {
  final text = raw?.trim().toLowerCase() ?? '';
  if (text.isEmpty) return _playbackUnavailableMessage;
  if (RegExp(r'\b(401|403)\b').hasMatch(text) ||
      text.contains('unauthorized') ||
      text.contains('forbidden')) {
    return 'Access was denied or expired. Refresh the stream and try again.';
  }
  if (RegExp(r'\b(404|410)\b').hasMatch(text) || text.contains('not found')) {
    return 'This stream could not be found on the server.';
  }
  if (text.contains('socket') ||
      text.contains('timeout') ||
      text.contains('timed out') ||
      text.contains('connection') ||
      text.contains('network') ||
      text.contains('host lookup') ||
      text.contains('unreachable') ||
      text.contains('offline') ||
      text.contains('dns')) {
    return 'Network connection failed. Check your connection and try again.';
  }
  if (text.contains('codec') ||
      text.contains('decoder') ||
      text.contains('unsupported') ||
      text.contains('unrecognized') ||
      text.contains('format')) {
    return 'This video format or codec is not supported on this device.';
  }
  return _playbackUnavailableMessage;
}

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
  bool _errorSinceProgress = false;
  bool _switchingHost = false;
  String? _lastErrorDetail;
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
      debugPrint('[Player] Startup completed; video is ready.');
    }
    _startupReady = true;
    _hostTimeoutTimer?.cancel();
  }

  void _progress(int generation) {
    _ready(generation);
    _recovery = null;
    _errorSinceProgress = false;
    _lastErrorDetail = null;
    if (_switchingHost) {
      _switchingHost = false;
      _session._update(() {});
    }
    _cancelStall();
    _watchStall(generation);
  }

  void _playbackError(int generation, [String? detail]) {
    if (_session._track._switchingQuality) return;
    if (detail != null && detail.trim().isNotEmpty) {
      _lastErrorDetail = detail;
    }
    _errorSinceProgress = true;
    _watchStall(generation);
  }

  void _completed(int generation) {
    if (_session._track._switchingQuality) return;
    if (_errorSinceProgress) {
      _watchStall(generation);
    } else {
      _cancelStall();
    }
  }

  void _cancelStall() {
    _stallTimer?.cancel();
    _stallTimer = null;
  }

  void _watchStall(int generation) {
    if (!_session._current(generation) ||
        !_startupReady ||
        !_session._wantPlaying ||
        _session._appBackgrounded ||
        (_session._adapter?.completed == true && !_errorSinceProgress) ||
        _session._track._switchingQuality) {
      return;
    }
    _stallTimer ??= Timer(_stallTimeout, () {
      _stallTimer = null;
      if (_session._current(generation) &&
          _session._wantPlaying &&
          !_session._appBackgrounded &&
          (_session._adapter?.completed != true || _errorSinceProgress) &&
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
    String? errorDetail,
  }) {
    if (!_session._current(generation) || _session._track._switchingQuality) {
      return;
    }
    if (errorDetail != null && errorDetail.trim().isNotEmpty) {
      _lastErrorDetail = errorDetail;
    }
    debugPrint(
      '[Player] Source ${_candidateIndex + 1}/${_candidateUris.length}: $reason',
    );
    if (_tryNextHost(generation)) return;
    ++_session._loadGeneration;
    _session._invalidateOperations();
    _switchingHost = false;
    final message = classifyPlaybackError(_lastErrorDetail ?? reason);
    _session._update(() {
      _session._loading = false;
      _session._playing = false;
      _session._buffering = false;
      _session._hudVisible = true;
      _session._error = message;
    });
  }

  bool _tryNextHost(int generation) {
    if (!_session._current(generation) ||
        _candidateIndex + 1 >= _candidateUris.length) {
      return false;
    }
    final resume = _startupReady ? _session._snapshot() : _recovery;
    _candidateIndex++;
    _switchingHost = true;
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

      final origin = parseHlsStreamUri(
        trimmed.contains('://') ? trimmed : '${primary.scheme}://$trimmed',
      );
      if (origin == null) continue;
      final candidate = replaceUriOrigin(primary, primary, origin);

      if (seen.add(candidate.toString())) {
        candidates.add(candidate);
      }
    }
    return candidates;
  }
}
