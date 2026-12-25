import 'package:media_kit/media_kit.dart';

Future<void> setWebCaptionTrack(Player player, SubtitleTrack track) =>
    player.setSubtitleTrack(track);
