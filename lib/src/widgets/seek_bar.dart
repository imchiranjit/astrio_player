import 'package:material_ui/material_ui.dart';

import '../models/vtt_thumbnail_cue.dart';
import 'player_theme.dart';
import 'thumbnail_preview.dart';

class SeekBar extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final durationMs = duration.inMilliseconds;
    if (durationMs <= 0) return const SizedBox.shrink();
    final positionMs = position.inMilliseconds.clamp(0, durationMs);
    final bufferedMs = bufferedPosition.inMilliseconds.clamp(
      positionMs,
      durationMs,
    );
    final previewMs = (previewPosition ?? position).inMilliseconds.clamp(
      0,
      durationMs,
    );
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return SizedBox(
      height: 48,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          if (width <= 0) return const SizedBox.shrink();
          final inset = width >= 48 ? 12.0 : 0.0;
          final trackWidth = width - 2 * inset;
          final previewWidth = width
              .clamp(
                0.0,
                seekPreviewCue == null && thumbnailError == null ? 76.0 : 144.0,
              )
              .toDouble();
          final progress = previewMs / durationMs;
          final previewX = inset + (rtl ? 1 - progress : progress) * trackWidth;
          return MouseRegion(
            onHover: enableHoverPreview
                ? (event) {
                    final fraction =
                        ((event.localPosition.dx - inset) / trackWidth).clamp(
                          0.0,
                          1.0,
                        );
                    onHoverPreview(
                      Duration(
                        milliseconds:
                            (durationMs * (rtl ? 1 - fraction : fraction))
                                .round(),
                      ),
                    );
                  }
                : null,
            onExit: enableHoverPreview ? (_) => onHoverExit() : null,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Leave this slot in place to preserve the active slider drag.
                Positioned(
                  left: (previewX - previewWidth / 2)
                      .clamp(0.0, width - previewWidth)
                      .toDouble(),
                  bottom: 44,
                  child: IgnorePointer(
                    child: previewPosition != null
                        ? ThumbnailPreview(
                            cue: seekPreviewCue,
                            error: thumbnailError,
                            position: previewPosition!,
                            headers: thumbnailHeaders,
                            width: previewWidth,
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
                Positioned.fill(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: playerAccent(context),
                      inactiveTrackColor: const Color(0x55e8f0ff),
                      secondaryActiveTrackColor: const Color(0xaac4cfdd),
                      thumbColor: playerAccent(context),
                      overlayColor: playerAccent(context)
                          .withValues(alpha: 0.2),
                      trackHeight: 3.5,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 6,
                      ),
                    ),
                    child: Listener(
                      onPointerDown: onSeekPointerDown,
                      onPointerMove: onSeekPointerMove,
                      onPointerUp: onSeekPointerEnd,
                      onPointerCancel: onSeekPointerEnd,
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
                          onChanged: (value) => onSeekPreview(
                            Duration(milliseconds: value.round()),
                          ),
                          onChangeEnd: (value) =>
                              onSeekTo(Duration(milliseconds: value.round())),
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
