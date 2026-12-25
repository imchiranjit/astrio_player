import 'package:material_ui/material_ui.dart';

import '../models/vtt_thumbnail_cue.dart';
import 'player_theme.dart';
import 'thumbnail_preview.dart';

class SeekBar extends StatefulWidget {
  const SeekBar({
    super.key,
    required this.position,
    required this.duration,
    this.bufferedPosition = Duration.zero,
    required this.previewPosition,
    required this.seekPreviewCue,
    required this.thumbnailError,
    required this.thumbnailHeaders,
    required this.enableHoverPreview,
    required this.onSeekPointerDown,
    required this.onSeekPointerMove,
    required this.onSeekPointerEnd,
    required this.onSeekPreview,
    required this.onHoverPreview,
    required this.onHoverExit,
    required this.onSeekTo,
  });

  final Duration position, duration;
  final Duration bufferedPosition;
  final Duration? previewPosition;
  final VttThumbnailCue? seekPreviewCue;
  final String? thumbnailError;
  final Map<String, String> thumbnailHeaders;
  final bool enableHoverPreview;
  final ValueChanged<PointerDownEvent> onSeekPointerDown;
  final ValueChanged<PointerMoveEvent> onSeekPointerMove;
  final ValueChanged<PointerEvent> onSeekPointerEnd;
  final ValueChanged<Duration> onSeekPreview, onHoverPreview, onSeekTo;
  final VoidCallback onHoverExit;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  bool _hovered = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final durationMs = widget.duration.inMilliseconds;
    if (durationMs <= 0) return const SizedBox.shrink();
    final positionMs = widget.position.inMilliseconds.clamp(0, durationMs);
    final bufferedMs = widget.bufferedPosition.inMilliseconds.clamp(
      positionMs,
      durationMs,
    );
    final previewMs = (widget.previewPosition ?? widget.position).inMilliseconds
        .clamp(0, durationMs);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final active = _hovered || _dragging;
    final reducedMotion = playerReducedMotion(context);
    final trackHeight = active ? 6.0 : 4.0;
    final thumbRadius = active && !reducedMotion ? 9.0 : (active ? 8.0 : 6.0);

    return SizedBox(
      height: 48,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          if (width <= 0) return const SizedBox.shrink();
          final inset = width >= 48 ? 12.0 : 0.0;
          final trackWidth = width - 2 * inset;
          final hasVisualPreview =
              widget.seekPreviewCue != null || widget.thumbnailError != null;
          final previewWidth = width
              .clamp(0.0, hasVisualPreview ? 160.0 : 76.0)
              .toDouble();
          final progress = previewMs / durationMs;
          final previewX = inset + (rtl ? 1 - progress : progress) * trackWidth;
          return MouseRegion(
            onEnter: widget.enableHoverPreview
                ? (_) => setState(() => _hovered = true)
                : null,
            onHover: widget.enableHoverPreview
                ? (event) {
                    if (!_hovered) setState(() => _hovered = true);
                    final fraction =
                        ((event.localPosition.dx - inset) / trackWidth).clamp(
                          0.0,
                          1.0,
                        );
                    widget.onHoverPreview(
                      Duration(
                        milliseconds:
                            (durationMs * (rtl ? 1 - fraction : fraction))
                                .round(),
                      ),
                    );
                  }
                : null,
            onExit: widget.enableHoverPreview
                ? (_) {
                    setState(() => _hovered = false);
                    widget.onHoverExit();
                  }
                : null,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Keep this slot in place to preserve the active slider drag.
                Positioned(
                  left: (previewX - previewWidth / 2)
                      .clamp(0.0, width - previewWidth)
                      .toDouble(),
                  bottom: 44,
                  child: IgnorePointer(
                    child: widget.previewPosition != null
                        ? ThumbnailPreview(
                            cue: widget.seekPreviewCue,
                            error: widget.thumbnailError,
                            position: widget.previewPosition!,
                            headers: widget.thumbnailHeaders,
                            width: previewWidth,
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
                Positioned.fill(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: playerAccent(context),
                      inactiveTrackColor: playerTrackEmpty,
                      secondaryActiveTrackColor: playerTrackBuffered,
                      thumbColor: playerAccent(context),
                      overlayColor: playerAccent(
                        context,
                      ).withValues(alpha: 0.2),
                      trackHeight: trackHeight,
                      thumbShape: RoundSliderThumbShape(
                        enabledThumbRadius: thumbRadius,
                      ),
                    ),
                    child: Listener(
                      onPointerDown: (event) {
                        setState(() => _dragging = true);
                        widget.onSeekPointerDown(event);
                      },
                      onPointerMove: widget.onSeekPointerMove,
                      onPointerUp: (event) {
                        if (_dragging) setState(() => _dragging = false);
                        widget.onSeekPointerEnd(event);
                      },
                      onPointerCancel: (event) {
                        if (_dragging) setState(() => _dragging = false);
                        widget.onSeekPointerEnd(event);
                      },
                      child: Semantics(
                        label: 'Playback position',
                        child: Slider(
                          padding: EdgeInsets.symmetric(horizontal: inset),
                          value: positionMs.toDouble(),
                          secondaryTrackValue: bufferedMs.toDouble(),
                          max: durationMs.toDouble(),
                          semanticFormatterCallback: (value) =>
                              formatPlaybackTime(
                                Duration(milliseconds: value.round()),
                              ),
                          onChanged: (value) => widget.onSeekPreview(
                            Duration(milliseconds: value.round()),
                          ),
                          onChangeEnd: (value) => widget.onSeekTo(
                            Duration(milliseconds: value.round()),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

String formatPlaybackTime(Duration value) {
  if (value < Duration.zero) value = Duration.zero;
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
}
