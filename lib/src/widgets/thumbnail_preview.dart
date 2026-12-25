import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../models/vtt_thumbnail_cue.dart';
import '../services/scoped_http.dart';
import '../services/stream_uri_service.dart';
import 'player_theme.dart';

class ThumbnailPreview extends StatelessWidget {
  const ThumbnailPreview({
    super.key,
    required this.cue,
    required this.error,
    required this.position,
    required this.headers,
    required this.width,
  });

  final VttThumbnailCue? cue;
  final String? error;
  final Duration position;
  final Map<String, String> headers;
  final double width;

  @override
  Widget build(BuildContext context) {
    final cropWidth = cue?.hasCrop == true ? cue!.width! : 16;
    final cropHeight = cue?.hasCrop == true ? cue!.height! : 9;
    return Material(
      color: playerPanelColor,
      elevation: 8,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (cue != null || error != null)
              AspectRatio(
                aspectRatio: cropWidth / cropHeight,
                child: cue == null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            error ?? 'Preview unavailable.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      )
                    : _VttThumbnailImage(
                        cue: cue!,
                        headers: headers,
                        width: width,
                      ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
              child: Text(
                _formatPosition(position),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatPosition(Duration value) {
    final hours = value.inHours;
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }
}

class _VttThumbnailImage extends StatefulWidget {
  const _VttThumbnailImage({
    required this.cue,
    required this.headers,
    required this.width,
  });

  final VttThumbnailCue cue;
  final Map<String, String> headers;
  final double width;

  @override
  State<_VttThumbnailImage> createState() => _VttThumbnailImageState();
}

class _VttThumbnailImageState extends State<_VttThumbnailImage> {
  ImageStream? _imageStream;
  ImageStreamListener? _imageStreamListener;
  ImageInfo? _imageInfo;
  bool _failed = false;
  int _request = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveImage();
  }

  @override
  void didUpdateWidget(_VttThumbnailImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cue.imageUri != widget.cue.imageUri ||
        !mapEquals(oldWidget.headers, widget.headers)) {
      _resolveImage();
    }
  }

  void _resolveImage() {
    final request = ++_request;
    final uri = widget.cue.imageUri;
    final headers = widget.headers;
    if (headers.isEmpty) {
      _listenToImage(NetworkImage(uri.toString()));
      return;
    }
    _removeImageListener();
    _failed = false;
    _loadAuthenticatedImage(uri, headers, request);
  }

  Future<void> _loadAuthenticatedImage(
    Uri uri,
    Map<String, String> headers,
    int request,
  ) async {
    try {
      final response = await ScopedHttp(
        (target) => sameUriOrigin(uri, target) ? headers : const {},
      ).bytes(uri);
      if (!mounted || request != _request) return;
      _listenToImage(MemoryImage(response.bytes));
      if (_imageInfo != null) setState(() {});
    } on Object {
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

  void _listenToImage(ImageProvider provider) {
    final stream = provider.resolve(createLocalImageConfiguration(context));
    if (_imageStream?.key == stream.key) return;
    _removeImageListener();
    _imageStream = stream;
    final listener = ImageStreamListener(
      (info, synchronousCall) {
        if (!mounted) {
          info.dispose();
          return;
        }
        void update() {
          final previousInfo = _imageInfo;
          _imageInfo = info;
          _failed = false;
          previousInfo?.dispose();
        }

        if (synchronousCall) {
          update();
        } else {
          setState(update);
        }
      },
      onError: (Object _, StackTrace? _) {
        if (!mounted) return;
        setState(() {
          _failed = true;
          _imageInfo?.dispose();
          _imageInfo = null;
        });
      },
    );
    _imageStreamListener = listener;
    stream.addListener(listener);
  }

  void _removeImageListener() {
    final stream = _imageStream;
    final listener = _imageStreamListener;
    if (stream != null && listener != null) stream.removeListener(listener);
    _imageStream = null;
    _imageStreamListener = null;
    _imageInfo?.dispose();
    _imageInfo = null;
  }

  @override
  void dispose() {
    _removeImageListener();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = _imageInfo;
    if (_failed) {
      return const Center(
        child: Text(
          'Preview unavailable.',
          style: TextStyle(color: Colors.white70, fontSize: 11),
        ),
      );
    }
    if (info == null) {
      return Center(
        child: SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: playerAccent(context),
          ),
        ),
      );
    }

    if (!widget.cue.hasCrop) {
      return RawImage(
        image: info.image,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.low,
      );
    }

    final scale = widget.width / widget.cue.width!;
    return ClipRect(
      child: SizedBox.expand(
        child: Stack(
          children: [
            Positioned(
              left: -widget.cue.x! * scale,
              top: -widget.cue.y! * scale,
              width: info.image.width * scale,
              height: info.image.height * scale,
              child: RawImage(
                image: info.image,
                fit: BoxFit.fill,
                filterQuality: FilterQuality.low,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
