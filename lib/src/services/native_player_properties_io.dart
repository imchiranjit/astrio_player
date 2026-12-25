import 'package:media_kit/media_kit.dart';

Future<void> openPlayer(Player player, Media media, {required bool play}) {
  final nativePlayer = player.platform;
  return nativePlayer is NativePlayer
      ? nativePlayer.open(media, play: play, synchronized: false)
      : player.open(media, play: play);
}

Future<void> disposePlayer(Player player) {
  final nativePlayer = player.platform;
  return nativePlayer is NativePlayer
      ? nativePlayer.dispose(synchronized: false)
      : player.dispose();
}

Future<String> readNativePlayerProperty(Player player, String name) {
  final nativePlayer = player.platform;
  if (nativePlayer is! NativePlayer) return Future.value('');
  return nativePlayer.getProperty(name);
}

Future<void> setNativePlayerProperty(
  Player player,
  String name,
  String value,
) async {
  final nativePlayer = player.platform;
  if (nativePlayer is! NativePlayer) return;
  await nativePlayer.setProperty(name, value);
}
