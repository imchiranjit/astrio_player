import 'package:material_ui/material_ui.dart';

import '../models/vtt_thumbnail_cue.dart';
import 'player_theme.dart';
import 'thumbnail_preview.dart';

class SeekBar extends StatelessWidget {
  const SeekBar({
    super.key,
    required this.position,
    required this.duration,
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

  String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final durationMs = duration.inMilliseconds;
    if (durationMs <= 0) return const SizedBox.shrink();
    final positionMs = position.inMilliseconds.clamp(0, durationMs);
    final previewMs = (previewPosition ?? position).inMilliseconds.clamp(
      0,
      durationMs,
    );
    final remaining = duration - position;
    return Row(
      children: [
        Text(
          _formatDuration(position),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        Expanded(
          child: SizedBox(
            height: 48,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final previewWidth = constraints.maxWidth < 144
                    ? constraints.maxWidth
                    : 144.0;
                final maxLeft = (constraints.maxWidth - previewWidth)
                    .clamp(0.0, double.infinity)
                    .toDouble();
                final progress = previewMs / durationMs;
                final previewLeft =
                    (progress * constraints.maxWidth - previewWidth / 2)
                        .clamp(0.0, maxLeft)
                        .toDouble();
                return MouseRegion(
                  onHover: enableHoverPreview
                      ? (event) {
                          final fraction =
                              (event.localPosition.dx / constraints.maxWidth)
                                  .clamp(0.0, 1.0);
                          onHoverPreview(
                            Duration(
                              milliseconds: (durationMs * fraction).round(),
                            ),
                          );
                        }
                      : null,
                  onExit: enableHoverPreview ? (_) => onHoverExit() : null,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Keep both Stack slots stable while scrubbing.
                      // Inserting a new unkeyed Positioned before the
                      // slider can dispose its active drag recognizer.
                      Positioned(
                        key: const ValueKey('seek-thumbnail'),
                        left: previewLeft,
                        bottom: 34,
                        child: IgnorePointer(
                          child:
                              seekPreviewCue != null || thumbnailError != null
                              ? ThumbnailPreview(
                                  cue: seekPreviewCue,
                                  error: thumbnailError,
                                  position: previewPosition ?? position,
                                  headers: thumbnailHeaders,
                                  width: previewWidth,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                      Positioned.fill(
                        key: const ValueKey('seek-slider'),
                        child: Align(
                          alignment: Alignment.center,
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              activeTrackColor: playerAccent(context),
                              inactiveTrackColor: Colors.white24,
                              thumbColor: playerAccent(context),
                              overlayColor: playerAccent(context)
                                  .withValues(alpha: 0.2),
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                            ),
                            child: Listener(
                              onPointerDown: onSeekPointerDown,
                              onPointerMove: onSeekPointerMove,
                              onPointerUp: onSeekPointerEnd,
                              onPointerCancel: onSeekPointerEnd,
                              child: Slider(
                                value: positionMs.toDouble(),
                                max: durationMs.toDouble(),
                                onChanged: (next) => onSeekPreview(
                                  Duration(milliseconds: next.round()),
                                ),
                                onChangeEnd: (next) => onSeekTo(
                                  Duration(milliseconds: next.round()),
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
          ),
        ),
        Text(
          '-${_formatDuration(remaining < Duration.zero ? Duration.zero : remaining)}',
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
