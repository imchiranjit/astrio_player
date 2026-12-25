part of '../player_screen.dart';

/// Coalesces pending seeks and manages drag/hover preview state.
class SeekController {
  SeekController(this._session);
  final PlayerController _session;

  Duration? _pendingSeek;
  Duration? _inFlightSeek;
  bool _seekQueued = false;
  int _seekEpoch = 0;
  Duration? _seekPreviewPosition;
  Duration? _hoverPreviewPosition;
  bool _isSeekDragging = false;
  int? _seekPointer;
  double _seekStartX = 0;

  Duration get displayPosition => _seekPreviewPosition ?? _session._position;
  // Taps update the slider, but mobile thumbnails require horizontal dragging.
  Duration? get previewPosition => _session._isMobilePlatform
      ? (_isSeekDragging ? _seekPreviewPosition : null)
      : (_seekPreviewPosition ?? _hoverPreviewPosition);

  void pointerDown(PointerDownEvent event) => _onSeekPointerDown(event);
  void pointerMove(PointerMoveEvent event) => _onSeekPointerMove(event);
  void pointerEnd(PointerEvent event) => _onSeekPointerEnd(event);
  Future<void> seekBy(Duration offset) => _seekBy(offset);
  Future<void> seekTo(Duration target) => _seekTo(target);

  void preview(Duration target) {
    if (_seekPreviewPosition != target) {
      _session._update(() => _seekPreviewPosition = target);
    }
  }

  void hoverPreview(Duration target) {
    if (_hoverPreviewPosition != target) {
      _session._update(() => _hoverPreviewPosition = target);
    }
  }

  void hoverExit() {
    if (_hoverPreviewPosition != null) {
      _session._update(() => _hoverPreviewPosition = null);
    }
  }

  void _onSeekPointerDown(PointerDownEvent event) {
    if (_seekPointer != null) return;
    _seekPointer = event.pointer;
    _seekStartX = event.position.dx;
    _session._hideTimer?.cancel();
  }

  void _onSeekPointerMove(PointerMoveEvent event) {
    if (event.pointer != _seekPointer || _isSeekDragging) return;

    // Ignore taps and small, unintentional finger movements.
    if ((event.position.dx - _seekStartX).abs() > kTouchSlop) {
      _session._update(() => _isSeekDragging = true);
    }
  }

  void _onSeekPointerEnd(PointerEvent event) {
    if (event.pointer != _seekPointer) return;
    _seekPointer = null;

    if (_isSeekDragging) {
      _session._update(() => _isSeekDragging = false);
    }

    _session._scheduleAutoHide();
  }

  Future<void> _seekTo(Duration target) async {
    _session._interact();
    if (_seekPreviewPosition != null) {
      _session._update(() => _seekPreviewPosition = null);
    }
    final adapter = _session._adapter;
    if (adapter == null ||
        _session._track._switchingQuality ||
        _session._duration <= Duration.zero) {
      return;
    }
    if (_session._track._qualityResumePosition != null) {
      _session._update(_session._track._clearQualityTransition);
    }
    _session._track._cancelSegmentSwitch?.call();
    final generation = _session._loadGeneration;
    final epoch = _seekEpoch;
    _pendingSeek = Duration(
      milliseconds: target.inMilliseconds.clamp(
        0,
        _session._duration.inMilliseconds,
      ),
    );
    if (_seekQueued) return;
    _seekQueued = true;
    await _session._enqueue(() async {
      try {
        while (_session._current(generation, adapter) &&
            epoch == _seekEpoch &&
            _pendingSeek != null) {
          final destination = _pendingSeek!;
          _pendingSeek = null;
          _inFlightSeek = destination;
          try {
            await adapter.seek(destination);
            if (_session._current(generation, adapter) && epoch == _seekEpoch) {
              _session._update(() => _session._position = destination);
            }
          } on Object {
            if (_session._current(generation, adapter)) {
              _session._notice('Could not seek to that position.');
            }
          }
        }
      } finally {
        if (epoch == _seekEpoch) {
          _seekQueued = false;
          _pendingSeek = null;
          _inFlightSeek = null;
        }
      }
    });
  }

  Future<void> _seekBy(Duration offset) =>
      _seekTo((_pendingSeek ?? _inFlightSeek ?? _session._position) + offset);
}
