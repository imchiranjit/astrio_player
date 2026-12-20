class VttThumbnailCue {
  const VttThumbnailCue({
    required this.start,
    required this.end,
    required this.imageUri,
    this.x,
    this.y,
    this.width,
    this.height,
  });

  final Duration start;
  final Duration end;
  final Uri imageUri;
  final int? x;
  final int? y;
  final int? width;
  final int? height;

  bool get hasCrop => x != null && y != null && width != null && height != null;
}
