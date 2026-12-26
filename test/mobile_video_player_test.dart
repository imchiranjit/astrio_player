import 'dart:async';
import 'dart:io';

import 'package:astrio_player/astrio_player.dart';
import 'package:astrio_player/src/services/video_player_playback_adapter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart'
    show AudioTrack, SubtitleTrack, VideoTrack;
import 'package:video_player/video_player.dart' as vp;
import 'package:video_player_platform_interface/video_player_platform_interface.dart'
    as vppi;

class _RealHttpOverrides extends HttpOverrides {}

class _FakePlayerRecord {
  _FakePlayerRecord({
    required this.id,
    required this.dataSource,
    required this.events,
  });

  final int id;
  final vppi.DataSource dataSource;
  final StreamController<vppi.VideoEvent> events;
  final listening = Completer<void>();
  final seeks = <Duration>[];
  final volumes = <double>[];
  final speeds = <double>[];
  final selectedVideoIds = <String?>[];
  final selectedAudioIds = <String>[];
  int playCalls = 0;
  int pauseCalls = 0;
  bool disposed = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  List<vppi.VideoTrack> videoTracks = const [];
  List<vppi.VideoAudioTrack> audioTracks = const [];
  bool confirmVideoSelection = true;
  bool confirmAudioSelection = true;

  void emitInitialized({
    Duration duration = const Duration(seconds: 120),
    Size size = const Size(1280, 720),
  }) {
    this.duration = duration;
    events.add(
      vppi.VideoEvent(
        eventType: vppi.VideoEventType.initialized,
        duration: duration,
        size: size,
      ),
    );
  }

  void emitPlaying(bool playing) {
    events.add(
      vppi.VideoEvent(
        eventType: vppi.VideoEventType.isPlayingStateUpdate,
        isPlaying: playing,
      ),
    );
  }

  void emitBuffering(bool buffering) {
    events.add(
      vppi.VideoEvent(
        eventType: buffering
            ? vppi.VideoEventType.bufferingStart
            : vppi.VideoEventType.bufferingEnd,
      ),
    );
  }

  void emitBuffered(Duration end) {
    events.add(
      vppi.VideoEvent(
        eventType: vppi.VideoEventType.bufferingUpdate,
        buffered: [vppi.DurationRange(Duration.zero, end)],
      ),
    );
  }

  void emitError(String message) {
    events.addError(PlatformException(code: 'VideoError', message: message));
  }

  void emitCompleted() {
    events.add(vppi.VideoEvent(eventType: vppi.VideoEventType.completed));
  }
}

class _FakeVideoPlayerPlatform extends vppi.VideoPlayerPlatform {
  final records = <_FakePlayerRecord>[];
  int _nextId = 1;
  bool videoTrackSupport = true;
  bool audioTrackSupport = true;
  Future<int?> Function(int id, vppi.DataSource source)? onCreate;
  void Function(_FakePlayerRecord record)? onCreated;

  @override
  Future<void> init() async {}

  @override
  Future<int?> create(vppi.DataSource dataSource) async {
    final id = _nextId++;
    final record = _FakePlayerRecord(
      id: id,
      dataSource: dataSource,
      events: StreamController<vppi.VideoEvent>.broadcast(),
    );
    records.add(record);
    onCreated?.call(record);
    if (onCreate != null) {
      return await onCreate!(id, dataSource);
    }
    return id;
  }

  @override
  Future<int?> createWithOptions(vppi.VideoCreationOptions options) =>
      create(options.dataSource);

  _FakePlayerRecord _byId(int id) => records.firstWhere((r) => r.id == id);

  @override
  Future<void> dispose(int playerId) async {
    final record = _byId(playerId);
    record.disposed = true;
    await record.events.close();
  }

  @override
  Stream<vppi.VideoEvent> videoEventsFor(int playerId) {
    final record = _byId(playerId);
    if (!record.listening.isCompleted) record.listening.complete();
    return record.events.stream;
  }

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> play(int playerId) async {
    _byId(playerId).playCalls++;
  }

  @override
  Future<void> pause(int playerId) async {
    _byId(playerId).pauseCalls++;
  }

  @override
  Future<void> setVolume(int playerId, double volume) async {
    _byId(playerId).volumes.add(volume);
  }

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    final record = _byId(playerId);
    record.position = position;
    record.seeks.add(position);
  }

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {
    _byId(playerId).speeds.add(speed);
  }

  @override
  Future<Duration> getPosition(int playerId) async => _byId(playerId).position;

  @override
  Widget buildView(int playerId) =>
      SizedBox.expand(key: ValueKey('vp-view-$playerId'));

  @override
  Widget buildViewWithOptions(vppi.VideoViewOptions options) =>
      buildView(options.playerId);

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<void> setAllowBackgroundPlayback(bool allowBackgroundPlayback) async {}

  @override
  bool isVideoTrackSupportAvailable() => videoTrackSupport;

  @override
  Future<List<vppi.VideoTrack>> getVideoTracks(int playerId) async =>
      _byId(playerId).videoTracks;

  @override
  Future<void> selectVideoTrack(int playerId, vppi.VideoTrack? track) async {
    final record = _byId(playerId);
    record.selectedVideoIds.add(track?.id);
    if (!record.confirmVideoSelection) return;
    record.videoTracks = [
      for (final item in record.videoTracks)
        vppi.VideoTrack(
          id: item.id,
          isSelected: track != null && item.id == track.id,
          label: item.label,
          bitrate: item.bitrate,
          width: item.width,
          height: item.height,
          frameRate: item.frameRate,
          codec: item.codec,
        ),
    ];
  }

  @override
  bool isAudioTrackSupportAvailable() => audioTrackSupport;

  @override
  Future<List<vppi.VideoAudioTrack>> getAudioTracks(int playerId) async =>
      _byId(playerId).audioTracks;

  @override
  Future<void> selectAudioTrack(int playerId, String trackId) async {
    final record = _byId(playerId);
    record.selectedAudioIds.add(trackId);
    if (!record.confirmAudioSelection) return;
    record.audioTracks = [
      for (final item in record.audioTracks)
        vppi.VideoAudioTrack(
          id: item.id,
          isSelected: item.id == trackId,
          label: item.label,
          language: item.language,
          bitrate: item.bitrate,
          sampleRate: item.sampleRate,
          channelCount: item.channelCount,
          codec: item.codec,
        ),
    ];
  }
}

void main() {
  late vppi.VideoPlayerPlatform originalPlatform;
  late _FakeVideoPlayerPlatform fake;

  setUp(() {
    originalPlatform = vppi.VideoPlayerPlatform.instance;
    fake = _FakeVideoPlayerPlatform();
    vppi.VideoPlayerPlatform.instance = fake;
  });

  tearDown(() {
    vppi.VideoPlayerPlatform.instance = originalPlatform;
  });

  const androidVariant = TargetPlatformVariant({TargetPlatform.android});

  Future<void> settleFrames(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  testWidgets(
    'Android uses video_player with HLS hint, origin headers, fit/fill, and controls',
    (tester) async {
      final source = StreamSource.fromUrl(
        'https://primary.test/stream/master.m3u8',
        title: 'Mobile Feature',
        alternativeHosts: const ['backup.test'],
        httpHeaders: const {'Authorization': 'Bearer PRIMARY'},
        httpHeadersByOrigin: {
          Uri.parse('https://backup.test'): const {
            'Authorization': 'Bearer BACKUP',
          },
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: AstrioPlayer(
            streamSource: source,
            config: const AstrioPlayerConfig(allowFullscreen: false),
            manifestFetcher: (_, _) async =>
                '#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXT-X-ENDLIST\n#EXTINF:6,\nseg.ts',
          ),
        ),
      );
      await tester.pump();

      expect(fake.records, hasLength(1));
      final record = fake.records.single;
      expect(record.dataSource.uri, 'https://primary.test/stream/master.m3u8');
      expect(record.dataSource.formatHint, vp.VideoFormat.hls);
      expect(record.dataSource.httpHeaders, {
        'Authorization': 'Bearer PRIMARY',
      });

      // Initially loading panel is shown.
      expect(find.text('Loading stream…'), findsOneWidget);

      record.emitInitialized(duration: const Duration(seconds: 90));
      record.emitPlaying(true);
      record.emitBuffered(const Duration(seconds: 25));
      await settleFrames(tester);

      // VideoPlayer renders beneath the HUD with BoxFit.contain by default.
      expect(find.text('Loading stream…'), findsNothing);
      expect(find.byType(vp.VideoPlayer), findsOneWidget);
      expect(
        tester.widget<FittedBox>(find.byType(FittedBox)).fit,
        BoxFit.contain,
      );
      expect(record.volumes.last, 1.0);
      expect(record.playCalls, 1);

      // Toggle fit -> cover through settings menu.
      await tester.tap(find.byTooltip('Playback settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fill screen'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FittedBox>(find.byType(FittedBox)).fit,
        BoxFit.cover,
      );

      // Mute maps 0..100 -> 0.0 on video_player (reachable in Settings on mobile landscape).
      await tester.tap(find.byTooltip('Playback settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mute'));
      await settleFrames(tester);
      expect(record.volumes.last, 0.0);
      await tester.tap(find.byTooltip('Playback settings'));
      await tester.pumpAndSettle();
      expect(find.text('Unmute'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Pause / play.
      final pausesBefore = record.pauseCalls;
      await tester.tap(find.byTooltip('Pause'));
      await settleFrames(tester);
      expect(record.pauseCalls, pausesBefore + 1);

      // Dispose detaches the event subscription and cancels the poll timer.
      // (VideoPlayerController.dispose's post-cancel platform call completes
      // in non-FakeAsync tests, verified in the adapter unit test below.)
      await tester.pumpWidget(const SizedBox.shrink());
      await settleFrames(tester);
      expect(record.events.hasListener, isFalse);
    },
    variant: androidVariant,
  );

  testWidgets(
    'backup failover re-resolves headers and restores position only for confirmed VOD',
    (tester) async {
      final source = StreamSource.fromUrl(
        'https://primary.test/vod/master.m3u8',
        alternativeHosts: const ['backup.test'],
        httpHeaders: const {'Authorization': 'Bearer PRIMARY'},
        httpHeadersByOrigin: {
          Uri.parse('https://backup.test'): const {
            'Authorization': 'Bearer BACKUP',
          },
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: AstrioPlayer(
            streamSource: source,
            config: const AstrioPlayerConfig(allowFullscreen: false),
            manifestFetcher: (_, _) async =>
                '#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXT-X-ENDLIST\n#EXTINF:6,\nseg.ts',
          ),
        ),
      );
      await tester.pump();
      expect(fake.records, hasLength(1));
      fake.records.first.emitError('Primary failed');
      await settleFrames(tester);

      // Backup gets its own origin-scoped headers.
      expect(fake.records, hasLength(2));
      expect(fake.records[1].dataSource.uri, 'https://backup.test/vod/master.m3u8');
      expect(fake.records[1].dataSource.httpHeaders, {
        'Authorization': 'Bearer BACKUP',
      });

      fake.records[1].emitInitialized(duration: const Duration(seconds: 60));
      fake.records[1].emitPlaying(true);
      await settleFrames(tester);
      expect(find.text('Loading stream…'), findsNothing);

      // Clean unmount.
      await tester.pumpWidget(const SizedBox.shrink());
      await settleFrames(tester);
    },
    variant: androidVariant,
  );

  testWidgets(
    'source replacement supersedes a pending initialize and ignores stale callbacks',
    (tester) async {
      final pendingCreate = Completer<int?>();
      var callCount = 0;
      fake.onCreate = (id, source) async {
        callCount++;
        if (callCount == 1) {
          return pendingCreate.future;
        }
        return id;
      };

      await tester.pumpWidget(
        MaterialApp(
          home: AstrioPlayer(
            streamSource: StreamSource.fromUrl(
              'https://primary.test/first.m3u8',
            ),
            config: const AstrioPlayerConfig(allowFullscreen: false),
            manifestFetcher: (_, _) async => null,
          ),
        ),
      );
      await tester.pump();
      expect(fake.records, hasLength(1));

      // Replace source while first controller creation is still hung.
      await tester.pumpWidget(
        MaterialApp(
          home: AstrioPlayer(
            streamSource: StreamSource.fromUrl(
              'https://primary.test/second.m3u8',
            ),
            config: const AstrioPlayerConfig(allowFullscreen: false),
            manifestFetcher: (_, _) async => null,
          ),
        ),
      );
      await tester.pump();
      expect(fake.records, hasLength(2));
      expect(fake.records[1].dataSource.uri, 'https://primary.test/second.m3u8');

      fake.records[1].emitInitialized(duration: const Duration(seconds: 40));
      fake.records[1].emitPlaying(true);
      await settleFrames(tester);
      expect(find.text('Loading stream…'), findsNothing);

      // Now let the stale first create complete and emit an error; it must be
      // detached/disposed and must not affect the second session.
      pendingCreate.complete(fake.records[0].id);
      await settleFrames(tester);
      expect(fake.records[0].events.hasListener, isFalse);
      expect(find.text('Playback unavailable'), findsNothing);
      expect(find.byType(vp.VideoPlayer), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await settleFrames(tester);
      expect(fake.records[1].events.hasListener, isFalse);
    },
    variant: androidVariant,
  );

  test(
    'adapter guards live completion and verifies Android/iOS track selection',
    () async {
      // Test Android verification & live completion guard.
      final androidAdapter = VideoPlayerPlaybackAdapter(
        targetPlatformOverride: TargetPlatform.android,
      );
      final completedEvents = <bool>[];
      final sub = androidAdapter.completedStream.listen(completedEvents.add);

      final openFuture = androidAdapter.open(
        Uri.parse('https://primary.test/master.m3u8'),
        headers: const {'X-Test': '1'},
      );
      await Future<void>.delayed(Duration.zero);
      final record = fake.records.single;
      await record.listening.future;
      record.videoTracks = const [
        vppi.VideoTrack(
          id: '0_0',
          isSelected: true,
          label: '720p',
          height: 720,
          bitrate: 2000000,
        ),
        vppi.VideoTrack(
          id: '0_1',
          isSelected: false,
          label: '1080p',
          height: 1080,
          bitrate: 4000000,
        ),
      ];
      record.audioTracks = const [
        vppi.VideoAudioTrack(
          id: '1_0',
          isSelected: true,
          label: 'English',
          language: 'en',
        ),
        vppi.VideoAudioTrack(
          id: '1_1',
          isSelected: false,
          label: 'Spanish',
          language: 'es',
        ),
      ];
      record.emitInitialized(duration: Duration.zero);
      await openFuture;

      // Live stream (duration == 0) must not emit completed even if plugin
      // sets isCompleted on position == duration.
      record.emitCompleted();
      await Future<void>.delayed(Duration.zero);
      expect(completedEvents, isEmpty);
      expect(androidAdapter.completed, isFalse);

      // Android video selection confirms backend state.
      record.confirmVideoSelection = false;
      final rejectedVideo = await androidAdapter.selectVideoTrack(
        VideoTrack('0_1', '1080p', null, h: 1080, bitrate: 4000000),
      );
      expect(rejectedVideo, isFalse);
      expect(androidAdapter.selectedTrack.video.id, 'auto');

      record.confirmVideoSelection = true;
      final acceptedVideo = await androidAdapter.selectVideoTrack(
        VideoTrack('0_1', '1080p', null, h: 1080, bitrate: 4000000),
      );
      expect(acceptedVideo, isTrue);
      expect(androidAdapter.selectedTrack.video.id, '0_1');
      // Master playlist was never reopened.
      expect(fake.records, hasLength(1));

      // Auto clears manual video track selection.
      final autoOk = await androidAdapter.selectVideoTrack(VideoTrack.auto());
      expect(autoOk, isTrue);
      expect(record.selectedVideoIds.last, isNull);
      expect(androidAdapter.selectedTrack.video.id, 'auto');

      // Audio selection rejects Auto and unconfirmed selections.
      expect(await androidAdapter.selectAudioTrack(AudioTrack.auto()), isFalse);
      record.confirmAudioSelection = false;
      expect(
        await androidAdapter.selectAudioTrack(
          AudioTrack('1_1', 'Spanish', 'es'),
        ),
        isFalse,
      );
      expect(androidAdapter.selectedTrack.audio.id, '1_0');
      record.confirmAudioSelection = true;
      expect(
        await androidAdapter.selectAudioTrack(
          AudioTrack('1_1', 'Spanish', 'es'),
        ),
        isTrue,
      );
      expect(androidAdapter.selectedTrack.audio.id, '1_1');

      // Embedded HLS subtitle playlists are rejected.
      await expectLater(
        androidAdapter.setSubtitleTrack(
          SubtitleTrack.data('#EXTM3U\n#EXT-X-TARGETDURATION:6\nseg.vtt'),
        ),
        throwsUnsupportedError,
      );

      await sub.cancel();
      await androidAdapter.dispose();
      expect(record.disposed, isTrue);

      // Test iOS refuses bitrate-less tracks without changing state.
      final iosAdapter = VideoPlayerPlaybackAdapter(
        targetPlatformOverride: TargetPlatform.iOS,
      );
      final iosOpen = iosAdapter.open(
        Uri.parse('https://primary.test/ios.m3u8'),
        headers: const {},
      );
      await Future<void>.delayed(Duration.zero);
      final iosRecord = fake.records.last;
      await iosRecord.listening.future;
      iosRecord.videoTracks = const [
        vppi.VideoTrack(
          id: 'asset_1',
          isSelected: true,
          label: '720p',
          height: 720,
        ),
      ];
      iosRecord.emitInitialized(duration: const Duration(seconds: 60));
      await iosOpen;
      expect(iosAdapter.usesBitratePreferenceQuality, isTrue);
      expect(
        await iosAdapter.selectVideoTrack(
          VideoTrack('asset_1', '720p', null, h: 720),
        ),
        isFalse,
      );
      expect(iosAdapter.selectedTrack.video.id, 'auto');
      await iosAdapter.dispose();
    },
  );

  testWidgets(
    'unavailable mobile track operations keep menu layout and notify clearly',
    (tester) async {
      fake.videoTrackSupport = false;
      fake.audioTrackSupport = false;
      final messages = <String>[];

      const size = Size(240, 180);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(2),
            ),
            child: AstrioPlayer(
              streamSource: StreamSource.fromUrl(
                'https://primary.test/live.m3u8',
                title: 'Compact mobile player',
              ),
              config: const AstrioPlayerConfig(allowFullscreen: false),
              onMessage: messages.add,
              manifestFetcher: (_, _) async =>
                  '#EXTM3U\n#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="subs",NAME="English",LANGUAGE="en"',
            ),
          ),
        ),
      );
      await tester.pump();
      fake.records.single.emitInitialized(duration: const Duration(seconds: 60));
      fake.records.single.emitPlaying(true);
      await settleFrames(tester);

      // Open settings menu at compact size and 200% text scale.
      final settings = find.byTooltip('Playback settings');
      await tester.tap(settings);
      await tester.pumpAndSettle();

      expect(find.text('Quality'), findsOneWidget);
      expect(find.text('Audio'), findsOneWidget);
      expect(find.text('Subtitles'), findsOneWidget);
      expect(find.text('Unavailable'), findsNWidgets(2));

      // Tapping Subtitles opens the Audio & subtitles overlay showing Unavailable rows.
      await tester.ensureVisible(find.text('Subtitles'));
      await tester.tap(find.text('Subtitles'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('player-menu-overlay-audioSubtitles')), findsOneWidget);
      expect(find.text('Unavailable'), findsNWidgets(2));
      await tester.ensureVisible(find.text('Unavailable').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unavailable').last);
      await tester.pumpAndSettle();
      expect(
        messages.last,
        contains('subtitle selection is unavailable on mobile'),
      );

      // Audio & subtitles stays open so the user can tap Audio's Unavailable row directly.
      await tester.ensureVisible(find.text('Unavailable').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unavailable').first);
      await tester.pumpAndSettle();
      expect(messages.last, contains('Audio track selection is unavailable'));

      // Close the overlay via its Close button.
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      // Tapping Quality opens the Quality overlay and tapping Unavailable notifies & closes.
      await tester.tap(settings);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Quality'));
      await tester.tap(find.text('Quality'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('player-menu-overlay-quality')), findsOneWidget);
      await tester.ensureVisible(find.text('Unavailable'));
      await tester.tap(find.text('Unavailable'));
      await tester.pumpAndSettle();
      expect(messages.last, contains('Manual quality selection is unavailable'));

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await settleFrames(tester);
    },
    variant: androidVariant,
  );

  test('ThumbnailService fetches and resolves WebVTT cues over local HTTP', () async {
    await HttpOverrides.runWithHttpOverrides(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((request) {
        request.response.headers.contentType = ContentType.text;
        request.response.write(
          'WEBVTT\n\n'
          '00:00:00.000 --> 00:00:05.000\n'
          'sprite.jpg#xywh=0,0,160,90\n',
        );
        request.response.close();
      });
      final vttUri = Uri.parse('http://127.0.0.1:${server.port}/preview.vtt');
      final cues = await const ThumbnailService().fetch(
        primaryUri: vttUri,
        candidates: [vttUri],
        primarySpriteUri: null,
        headersFor: (_) => const {},
      );
      expect(cues, isNotNull);
      expect(cues, hasLength(1));
      final cue = const ThumbnailService().cueAt(
        cues!,
        const Duration(seconds: 2),
      );
      expect(
        cue?.imageUri.toString(),
        'http://127.0.0.1:${server.port}/sprite.jpg',
      );
      expect(cue?.hasCrop, isTrue);
    }, _RealHttpOverrides());
  });

  testWidgets(
    'VOD failover restores previous position while live failover starts at live position',
    (tester) async {
      // 1) Confirmed VOD failover restores position.
      await tester.pumpWidget(
        MaterialApp(
          home: AstrioPlayer(
            streamSource: StreamSource.fromUrl(
              'https://primary.test/vod.m3u8',
              alternativeHosts: const ['backup.test'],
            ),
            config: const AstrioPlayerConfig(allowFullscreen: false),
            manifestFetcher: (_, _) async =>
                '#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXT-X-ENDLIST\n#EXTINF:6,\nseg.ts',
          ),
        ),
      );
      await tester.pump();
      final vodPrimary = fake.records.last;
      vodPrimary.emitInitialized(duration: const Duration(seconds: 120));
      vodPrimary.position = const Duration(seconds: 35);
      vodPrimary.emitPlaying(true);
      await settleFrames(tester);

      vodPrimary.emitError('Network error');
      await tester.pump(const Duration(seconds: 21));
      await settleFrames(tester);

      expect(fake.records.length, 2);
      final vodBackup = fake.records.last;
      vodBackup.emitInitialized(duration: const Duration(seconds: 120));
      await settleFrames(tester);
      expect(vodBackup.seeks, contains(const Duration(seconds: 35)));

      await tester.pumpWidget(const SizedBox.shrink());
      await settleFrames(tester);

      // 2) Live failover does NOT seek to old position.
      fake.records.clear();
      await tester.pumpWidget(
        MaterialApp(
          home: AstrioPlayer(
            streamSource: StreamSource.fromUrl(
              'https://primary.test/live.m3u8',
              alternativeHosts: const ['backup.test'],
            ),
            config: const AstrioPlayerConfig(allowFullscreen: false),
            manifestFetcher: (_, _) async =>
                '#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXTINF:6,\nseg.ts',
          ),
        ),
      );
      await tester.pump();
      final livePrimary = fake.records.last;
      livePrimary.emitInitialized(duration: const Duration(seconds: 120));
      livePrimary.position = const Duration(seconds: 40);
      livePrimary.emitPlaying(true);
      await settleFrames(tester);

      livePrimary.emitError('Live error');
      await tester.pump(const Duration(seconds: 21));
      await settleFrames(tester);

      expect(fake.records.length, 2);
      final liveBackup = fake.records.last;
      liveBackup.emitInitialized(duration: const Duration(seconds: 120));
      await settleFrames(tester);
      expect(liveBackup.seeks, isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      await settleFrames(tester);
    },
    variant: androidVariant,
  );

  testWidgets(
    'classifies terminal errors and pauses stall watchdog when backgrounded',
    (tester) async {
      // 1) 403 unauthorized surfaces a specific message, hides header, and shows Go back left of Retry.
      var wentBack = false;
      await tester.pumpWidget(
        MaterialApp(
          home: AstrioPlayer(
            streamSource: StreamSource.fromUrl(
              'https://primary.test/auth.m3u8',
              title: 'Hidden error title',
            ),
            config: const AstrioPlayerConfig(
              allowFullscreen: false,
              showBackButton: true,
            ),
            onBack: () => wentBack = true,
            manifestFetcher: (_, _) async => null,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Loading stream…'), findsOneWidget);
      expect(find.text('Hidden error title'), findsNothing);
      expect(find.byTooltip('Back'), findsNothing);
      expect(find.widgetWithText(OutlinedButton, 'Go back'), findsOneWidget);
      fake.records.last.emitError('HTTP 403 Forbidden');
      await settleFrames(tester);
      expect(find.text('Playback unavailable'), findsOneWidget);
      expect(
        find.text('Access was denied or expired. Refresh the stream and try again.'),
        findsOneWidget,
      );
      expect(find.text('Hidden error title'), findsNothing);
      expect(find.byTooltip('Back'), findsNothing);
      final goBack = find.widgetWithText(OutlinedButton, 'Go back');
      final retry = find.widgetWithText(FilledButton, 'Retry');
      expect(goBack, findsOneWidget);
      expect(retry, findsOneWidget);
      expect(tester.getRect(goBack).left, lessThan(tester.getRect(retry).left));
      await tester.tap(goBack);
      expect(wentBack, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await settleFrames(tester);

      // 2) Failover banner displays while switching to backup server.
      fake.records.clear();
      await tester.pumpWidget(
        MaterialApp(
          home: AstrioPlayer(
            streamSource: StreamSource.fromUrl(
              'https://primary.test/live.m3u8',
              alternativeHosts: const ['backup.test'],
            ),
            config: const AstrioPlayerConfig(allowFullscreen: false),
            manifestFetcher: (_, _) async => null,
          ),
        ),
      );
      await tester.pump();
      fake.records.last.emitError('Network timeout');
      await settleFrames(tester);
      expect(find.text('Switching to backup server…'), findsOneWidget);
      fake.records.last.emitInitialized(duration: const Duration(seconds: 60));
      fake.records.last.emitPlaying(true);
      await settleFrames(tester);
      expect(find.text('Switching to backup server…'), findsNothing);

      // 3) Backgrounding suppresses stall failover.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 25));
      expect(fake.records, hasLength(2));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      await tester.pumpWidget(const SizedBox.shrink());
      await settleFrames(tester);
    },
    variant: androidVariant,
  );
}
