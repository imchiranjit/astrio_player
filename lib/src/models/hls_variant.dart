class HlsVariant {
  const HlsVariant({
    required this.uri,
    this.width,
    this.height,
    this.bandwidth,
    this.name,
    this.codecs,
  });

  final Uri uri;
  final int? width;
  final int? height;
  final int? bandwidth;
  final String? name;
  final String? codecs;

  String get label {
    if (height != null && height! > 0) {
      return '${height}p';
    }
    if (name != null && name!.isNotEmpty) {
      return name!;
    }
    if (bandwidth != null && bandwidth! > 0) {
      final mbps = bandwidth! / 1000000;
      return mbps >= 1
          ? '${mbps.toStringAsFixed(1)} Mbps'
          : '${(bandwidth! / 1000).round()} kbps';
    }
    return 'Variant';
  }
}
