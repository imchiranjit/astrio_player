import 'package:media_kit/media_kit.dart';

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
