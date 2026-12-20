class HlsAudioRendition {
  const HlsAudioRendition({
    this.groupId,
    this.name,
    this.language,
    this.channels,
  });

  final String? groupId;
  final String? name;
  final String? language;
  final String? channels;
}

class HlsSubtitleRendition {
  const HlsSubtitleRendition({
    this.groupId,
    this.name,
    this.language,
    this.uri,
  });

  final String? groupId;
  final String? name;
  final String? language;
  final Uri? uri;
}
