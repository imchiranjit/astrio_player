import 'package:astrio_player/astrio_player.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

void main() {
  testWidgets(
    'focused player supports seek, mute, play and caption shortcuts',
    (tester) async {
      final platform = _SubtitlePlayer();
      final player = Player(platformPlayer: platform);
      final video = _TestVideoController(player);
      addTearDown(video.notifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: AstrioPlayer(
            streamSource: StreamSource.fromUrl(
              'https://example.test/video.m3u8',
            ),
            config: const AstrioPlayerConfig(allowFullscreen: false),
            playerFactory: () => (player: player, controller: video),
            videoViewBuilder: (_, _) => const SizedBox.expand(),
            manifestFetcher: (_, _) async => null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      platform.offerSubtitle();
      final focus = tester.widget<Focus>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Focus && widget.focusNode?.debugLabel == 'Video player',
        ),
      );
      focus.focusNode!.requestFocus();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.pump();
      expect(platform.lastSeek, const Duration(seconds: 10));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pump();
      expect(platform.volume, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.pump();
      expect(platform.pauseCount, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.pump();
      expect(platform.subtitleSelection, '1');
      expect(find.byTooltip('Audio & subtitles (captions on)'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('subtitles clear the slider and return when controls hide', (
    tester,
  ) async {
    const caption = 'A subtitle from the player';
    final platform = _SubtitlePlayer();
    final player = Player(platformPlayer: platform);
    final video = _TestVideoController(player);
    addTearDown(video.notifier.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: AstrioPlayer(
          streamSource: StreamSource.fromUrl('https://example.test/video.m3u8'),
          config: const AstrioPlayerConfig(allowFullscreen: false),
          playerFactory: () => (player: player, controller: video),
          manifestFetcher: (_, _) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    platform.showSubtitle(caption);
    await tester.pumpAndSettle();

    final subtitle = find.text(caption);
    final slider = find.byType(Slider);
    final wideSubtitleBottom = tester.getBottomLeft(subtitle).dy;
    expect(wideSubtitleBottom, lessThan(tester.getTopLeft(slider).dy));

    await tester.binding.setSurfaceSize(const Size(320, 200));
    await tester.pumpAndSettle();
    final compactSubtitleBottom = tester.getBottomLeft(subtitle).dy;
    expect(compactSubtitleBottom, lessThan(tester.getTopLeft(slider).dy));

    await tester.tapAt(const Offset(24, 76));
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();
    expect(slider, findsNothing);
    expect(tester.getBottomLeft(subtitle).dy, closeTo(176, 1));

    await tester.tapAt(const Offset(24, 76));
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(subtitle).dy,
      closeTo(compactSubtitleBottom, 1),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}

class _SubtitlePlayer extends PlatformPlayer {
  _SubtitlePlayer() : super(configuration: const PlayerConfiguration());

  Duration? lastSeek;
  double? volume;
  int pauseCount = 0;
  String? subtitleSelection;

  @override
  Future<void> open(Playable playable, {bool play = true}) async {
    durationController.add(const Duration(minutes: 2));
  }

  void showSubtitle(String text) => subtitleController.add([text]);
  void offerSubtitle() {
    tracksController.add(
      Tracks(subtitle: [SubtitleTrack('1', 'English', 'en')]),
    );
  }

  @override
  Future<void> setVolume(double volume) async => this.volume = volume;

  @override
  Future<void> seek(Duration duration) async => lastSeek = duration;

  @override
  Future<void> pause() async => pauseCount++;

  @override
  Future<void> setSubtitleTrack(SubtitleTrack track) async {
    subtitleSelection = track.id;
    trackController.add(Track(subtitle: track));
  }
}

// The desktop Video widget can render subtitles without a native texture.
class _TestVideoController implements VideoController {
  _TestVideoController(this.player);

  @override
  final Player player;

  @override
  final notifier = ValueNotifier<PlatformVideoController?>(null);

  @override
  Future<void> get waitUntilFirstFrameRendered => Future.value();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
