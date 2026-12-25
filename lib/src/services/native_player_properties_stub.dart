import 'package:media_kit/media_kit.dart';

Future<void> openPlayer(Player player, Media media, {required bool play}) =>
    player.open(media, play: play);

Future<void> disposePlayer(Player player) => player.dispose();

Future<String> readNativePlayerProperty(Player player, String name) async => '';

Future<void> setNativePlayerProperty(
  Player player,
  String name,
  String value,
) async {}
