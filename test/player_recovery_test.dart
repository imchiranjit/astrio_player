import 'dart:async';

import 'package:astrio_player/astrio_player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

class _HeadlessVideo extends Fake implements VideoController {
  _HeadlessVideo(this.firstFrame);

  final Future<void>? firstFrame;

  @override
  Future<void> get waitUntilFirstFrameRendered => firstFrame ?? Future.value();
}

class _RecoveryPlayer extends PlatformPlayer {
  _RecoveryPlayer({this.blockedOpen})
    : super(configuration: const PlayerConfiguration());

  final Completer<void>? blockedOpen;
  final seeks = <Duration>[];
  var playCalls = 0;
  Uri? openedUri;

  @override
  Future<void> open(Playable playable, {bool play = true}) async {
    if (blockedOpen case final blocked?) await blocked.future;
    if (playable is Media) openedUri = Uri.parse(playable.uri);
    state = state.copyWith(
      duration: const Duration(seconds: 30),
      tracks: Tracks(video: [VideoTrack('1', null, null)]),
    );
    durationController.add(state.duration);
    tracksController.add(state.tracks);
  }

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setRate(double rate) async {}

  @override
  Future<void> setAudioTrack(AudioTrack track) async {}

  @override
  Future<void> setSubtitleTrack(SubtitleTrack track) async {}

  @override
  Future<void> play() async => playCalls++;

  @override
  Future<void> seek(Duration position) async => seeks.add(position);

  void advance([Duration position = const Duration(seconds: 12)]) {
    state = state.copyWith(position: position);
    positionController.add(position);
  }

  void finish({bool readError = false}) {
    if (readError) errorController.add('Media read failed');
    state = state.copyWith(playing: false, buffering: false, completed: true);
    playingController.add(false);
    bufferingController.add(false);
    completedController.add(true);
  }
}

class _AdaptiveRecoveryPlayer extends Fake implements NativePlayer {
  final recovery = _RecoveryPlayer();
  final commit = Completer<void>();
  final _properties = <String, String>{};
  double cacheSeconds = 3;
  bool committing = false;

  @override
  PlayerState get state => recovery.state;

  @override
  PlayerStream get stream => recovery.stream;

  @override
  Future<void> open(
    Playable playable, {
    bool play = true,
    bool synchronized = true,
  }) => recovery.open(playable, play: play);

  @override
  Future<void> dispose({bool synchronized = true}) => recovery.dispose();

  @override
  Future<String> getProperty(
    String property, {
    bool waitForInitialization = true,
  }) async => switch (property) {
    'current-tracks/video/hls-bitrate' => '2000000',
    'demuxer-cache-state' => '{"cache-duration":$cacheSeconds}',
    'options/cache-on-disk' => _properties['cache-on-disk'] ?? '',
    'seekable' => 'yes',
    'track-list' =>
      '''[
      {"type":"video","selected":true,"id":2,"codec":"h264","hls-bitrate":2000000},
      {"type":"video","id":1,"codec":"h264","hls-bitrate":1000000}
    ]''',
    _ => _properties[property] ?? '',
  };

  @override
  Future<void> setProperty(
    String property,
    String value, {
    bool waitForInitialization = true,
  }) async {
    if (property == 'vid' && value == '1') {
      committing = true;
      await commit.future;
    }
    _properties[property] = value;
  }
}

void main() {
  const livePlaylist =
      '#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXTINF:6,\nsegment.ts';
  late List<_RecoveryPlayer> players;

  Future<void> start(
    WidgetTester tester, {
    Completer<void>? blockedOpen,
    Future<void>? firstFrame,
    Future<String?>? backupManifest,
    bool vod = false,
    String primary = 'https://primary.test/live.m3u8',
    HlsManifestFetcher? manifestFetcher,
    _AdaptiveRecoveryPlayer? primaryPlayer,
  }) async {
    players = [];
    await tester.pumpWidget(
      MaterialApp(
        home: AstrioPlayer(
          streamSource: StreamSource.fromUrl(
            primary,
            alternativeHosts: const ['backup.test'],
          ),
          config: const AstrioPlayerConfig(allowFullscreen: false),
          manifestFetcher:
              manifestFetcher ??
              (uri, _) async =>
                  uri.host == 'backup.test' && backupManifest != null
                  ? await backupManifest
                  : vod
                  ? '$livePlaylist\n#EXT-X-ENDLIST'
                  : livePlaylist,
          videoViewBuilder: (_, _) =>
              const SizedBox.expand(key: ValueKey('video-surface')),
          playerFactory: () {
            final primary = players.isEmpty ? primaryPlayer : null;
            final platform =
                primary?.recovery ??
                _RecoveryPlayer(
                  blockedOpen: players.isEmpty ? blockedOpen : null,
                );
            players.add(platform);
            return (
              player: Player(platformPlayer: primary ?? platform),
              controller: _HeadlessVideo(firstFrame),
            );
          },
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }

  testWidgets(
    'a silent freeze fails over without seeking the old live offset',
    (tester) async {
      await start(tester);
      players.single.advance();
      await tester.pump();
      await tester.pump(const Duration(seconds: 21));
      expect(players, hasLength(2));
      expect(players.last.seeks, isEmpty);
      await close(tester);
    },
  );

  testWidgets(
    'a read error still triggers failover when the engine reports completion',
    (tester) async {
      await start(tester);
      players.single.advance();
      await tester.pump();
      players.single.finish(readError: true);
      await tester.pump();
      await tester.pump(const Duration(seconds: 21));
      expect(players, hasLength(2));
      await close(tester);
    },
  );

  testWidgets('ordinary completion cancels the stall watchdog', (tester) async {
    await start(tester);
    players.single.advance();
    await tester.pump();
    players.single.finish();
    await tester.pump();
    await tester.pump(const Duration(seconds: 21));
    expect(players, hasLength(1));
    await close(tester);
  });

  testWidgets('VOD recovery seeks to the previous offset', (tester) async {
    await start(tester, vod: true);
    players.single.advance();
    await tester.pump();
    await tester.pump(const Duration(seconds: 21));
    expect(players, hasLength(2));
    expect(players.last.seeks, [const Duration(seconds: 12)]);
    await close(tester);
  });

  testWidgets('startup keeps the video mounted and waits for a first frame', (
    tester,
  ) async {
    final frame = Completer<void>();
    await start(tester, firstFrame: frame.future);
    await tester.pump(const Duration(seconds: 5));
    expect(find.byKey(const ValueKey('video-surface')), findsOneWidget);
    expect(find.text('Loading stream…'), findsOneWidget);
    frame.complete();
    await tester.pump();
    expect(find.text('Loading stream…'), findsNothing);
    expect(find.byKey(const ValueKey('video-surface')), findsOneWidget);
    await close(tester);
  });

  testWidgets('a stuck scheduled quality switch recovers on a backup', (
    tester,
  ) async {
    const master = '''#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=1000000,RESOLUTION=640x360
low.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=2000000,RESOLUTION=1280x720
high.m3u8''';
    const variant = '''#EXTM3U
#EXT-X-TARGETDURATION:4
#EXTINF:4,
1.ts
#EXTINF:4,
2.ts
#EXTINF:4,
3.ts
#EXT-X-ENDLIST''';
    final native = _AdaptiveRecoveryPlayer();
    await start(
      tester,
      primary: 'https://primary.test/master.m3u8',
      primaryPlayer: native,
      manifestFetcher: (uri, _) async =>
          uri.path.endsWith('/master.m3u8') ? master : variant,
    );
    for (final (seconds, buffer) in [(2, 3.0), (4, 1.8), (6, 1.0)]) {
      native.cacheSeconds = buffer;
      native.recovery.advance(Duration(seconds: seconds));
      await tester.pump(const Duration(seconds: 2));
    }
    expect(native.committing, isFalse);
    native.recovery.advance(const Duration(milliseconds: 9500));
    await tester.pump();
    // Let media_kit's stream subscription cancellations finish outside fake time.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(native.committing, isTrue);
    await tester.pump(const Duration(seconds: 7));
    expect(players, hasLength(1));
    await tester.pump(const Duration(seconds: 2));
    expect(players, hasLength(2));
    expect(players.last.openedUri?.host, 'backup.test');
    expect(players.last.seeks, [const Duration(milliseconds: 9500)]);
    native.commit.complete();
    await close(tester);
  });

  testWidgets('a slow backup manifest preserves the VOD resume position', (
    tester,
  ) async {
    final manifest = Completer<String?>();
    await start(tester, vod: true, backupManifest: manifest.future);
    players.single.advance();
    await tester.pump();
    await tester.pump(const Duration(seconds: 21));
    await tester.pump(const Duration(seconds: 3));
    expect(players, hasLength(2));
    expect(players.last.openedUri?.host, 'backup.test');
    expect(players.last.seeks, isEmpty);
    expect(find.text('Loading stream…'), findsOneWidget);
    manifest.complete('$livePlaylist\n#EXT-X-ENDLIST');
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(players.last.seeks, [const Duration(seconds: 12)]);
    expect(players.last.playCalls, 1);
    expect(find.text('Loading stream…'), findsNothing);
    await close(tester);
  });

  testWidgets('backup uses its default port after primary on a custom port', (
    tester,
  ) async {
    await start(tester, primary: 'https://primary.test:8443/vod/master.m3u8');
    players.single.advance();
    await tester.pump();
    await tester.pump(const Duration(seconds: 21));
    expect(
      players.last.openedUri,
      Uri.parse('https://backup.test/vod/master.m3u8'),
    );
    await close(tester);
  });

  testWidgets(
    'a backup opens while the timed-out player open is still blocked',
    (tester) async {
      final blocked = Completer<void>();
      await start(tester, blockedOpen: blocked);
      await tester.pump(const Duration(seconds: 46));
      expect(players, hasLength(2));
      expect(blocked.isCompleted, isFalse);
      blocked.complete();
      await close(tester);
    },
  );
}
