import 'package:dio/dio.dart';

import '../models/vtt_thumbnail_cue.dart';
import 'stream_uri_service.dart';

Duration? _parseVttTimestamp(String timestamp) {
  final parts = timestamp.replaceAll(',', '.').split(':');
  final secondsParts = parts.last.split('.');
  if (secondsParts.length != 2) return null;
  final seconds = int.tryParse(secondsParts[0]);
  final milliseconds = int.tryParse(secondsParts[1]);
  if (seconds == null ||
      milliseconds == null ||
      seconds >= 60 ||
      milliseconds >= 1000) {
    return null;
  }

  var hours = 0;
  var minutes = 0;
  if (parts.length == 2) {
    minutes = int.tryParse(parts[0]) ?? -1;
  } else if (parts.length == 3) {
    hours = int.tryParse(parts[0]) ?? -1;
    minutes = int.tryParse(parts[1]) ?? -1;
    if (minutes >= 60) return null;
  } else {
    return null;
  }
  if (hours < 0 || minutes < 0) return null;

  return Duration(
    milliseconds: ((hours * 60 + minutes) * 60 + seconds) * 1000 + milliseconds,
  );
}

List<VttThumbnailCue> parseVttThumbnailCues(
  String content,
  Uri vttUri, {
  Uri? spriteUri,
  Uri? originalVttUri,
}) {
  final cues = <VttThumbnailCue>[];
  final timestampPattern = RegExp(
    r'((?:\d{2,}:)?\d{2}:\d{2}[.,]\d{3})\s+-->\s+((?:\d{2,}:)?\d{2}:\d{2}[.,]\d{3})',
  );
  final cropPattern = RegExp(r'(?:^|#)xywh[=:](\d+),(\d+),(\d+),(\d+)');

  for (final block in content.replaceAll('\r', '').split(RegExp(r'\n\s*\n'))) {
    final lines = block.split('\n').map((line) => line.trim()).toList();
    var timestampIndex = -1;
    Match? timestampMatch;
    for (var i = 0; i < lines.length; i++) {
      timestampMatch = timestampPattern.firstMatch(lines[i]);
      if (timestampMatch != null) {
        timestampIndex = i;
        break;
      }
    }
    if (timestampIndex < 0 || timestampMatch == null) continue;

    final start = _parseVttTimestamp(timestampMatch.group(1)!);
    final end = _parseVttTimestamp(timestampMatch.group(2)!);
    if (start == null || end == null || end <= start) continue;

    String? imageReference;
    for (var i = timestampIndex + 1; i < lines.length; i++) {
      if (lines[i].isNotEmpty) {
        imageReference = lines[i];
        break;
      }
    }
    if (imageReference == null) continue;

    final crop = cropPattern.firstMatch(imageReference);
    final imagePath = imageReference.split('#').first.trim();
    final imageReferenceUri = imagePath.isEmpty
        ? null
        : Uri.tryParse(imagePath);
    var resolvedImage = imagePath.isEmpty
        ? spriteUri
        : imageReferenceUri == null
        ? null
        : vttUri.resolveUri(imageReferenceUri);
    if (resolvedImage != null && originalVttUri != null) {
      resolvedImage = replaceUriOrigin(resolvedImage, originalVttUri, vttUri);
    }
    final imageUri = resolvedImage == null
        ? null
        : parseHlsStreamUri(resolvedImage.toString());
    if (imageUri == null ||
        (!sameUriOrigin(imageUri, vttUri) &&
            (spriteUri == null || !sameUriOrigin(imageUri, spriteUri)))) {
      continue;
    }

    final x = crop == null ? null : int.tryParse(crop.group(1)!);
    final y = crop == null ? null : int.tryParse(crop.group(2)!);
    final width = crop == null ? null : int.tryParse(crop.group(3)!);
    final height = crop == null ? null : int.tryParse(crop.group(4)!);
    final validCrop =
        x != null &&
        y != null &&
        width != null &&
        height != null &&
        x >= 0 &&
        y >= 0 &&
        width > 0 &&
        height > 0;

    cues.add(
      VttThumbnailCue(
        start: start,
        end: end,
        imageUri: imageUri,
        x: validCrop ? x : null,
        y: validCrop ? y : null,
        width: validCrop ? width : null,
        height: validCrop ? height : null,
      ),
    );
  }

  cues.sort((a, b) => a.start.compareTo(b.start));
  return List.unmodifiable(cues);
}

/// Loads VTT from ordered candidate hosts and finds the active sprite cue.
class ThumbnailService {
  const ThumbnailService();

  Future<List<VttThumbnailCue>?> fetch({
    required Uri primaryUri,
    required List<Uri> candidates,
    required Uri? primarySpriteUri,
    required Map<String, String> headers,
  }) async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 10),
        responseType: ResponseType.plain,
        headers: headers,
      ),
    );
    try {
      List<VttThumbnailCue>? cues;
      for (final candidate in candidates) {
        try {
          final response = await dio.getUri<String>(candidate);
          final body = response.data;
          if (body == null) continue;
          final candidateSpriteUri = primarySpriteUri == null
              ? null
              : replaceUriOrigin(primarySpriteUri, primaryUri, candidate);
          final parsed = parseVttThumbnailCues(
            body,
            candidate,
            spriteUri: candidateSpriteUri,
            originalVttUri: primaryUri,
          );
          if (parsed.isNotEmpty) {
            cues = parsed;
            break;
          }
        } on Object {
          continue;
        }
      }
      return cues;
    } finally {
      dio.close(force: true);
    }
  }

  VttThumbnailCue? cueAt(List<VttThumbnailCue> cues, Duration position) {
    var low = 0;
    var high = cues.length;
    while (low < high) {
      final middle = low + (high - low) ~/ 2;
      final cue = cues[middle];
      if (position < cue.start) {
        high = middle;
      } else if (position >= cue.end) {
        low = middle + 1;
      } else {
        return cue;
      }
    }
    return null;
  }
}
