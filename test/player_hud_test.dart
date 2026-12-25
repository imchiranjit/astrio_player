import 'package:astrio_player/src/widgets/player_hud.dart';
import 'package:astrio_player/src/widgets/player_theme.dart';
import 'package:astrio_player/src/widgets/track_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _buildHud({
  required Size size,
  double textScale = 1,
  bool isMobile = false,
  bool locked = false,
  bool completed = false,
  bool playing = false,
  bool buffering = false,
  Duration position = const Duration(minutes: 24),
  Duration duration = const Duration(hours: 2),
  VoidCallback? onTogglePlayPause,
  VoidCallback? onReplay,
  VoidCallback? onToggleLock,
  ValueChanged<Duration>? onSeekBy,
  VoidCallback? onOpenSpeed,
  VoidCallback? onOpenAudioSubtitles,
  ValueChanged<double>? onSetVolume,
}) {
  return MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Theme(
          data: playerTheme(context, null),
          child: Material(
            child: PlayerHud(
              title: 'The long way through the mountains',
              subtitle: 'Chapter four',
              hasActiveVideo: true,
              playing: playing,
              buffering: buffering,
              completed: completed,
              muted: false,
              volume: 80,
              locked: locked,
              isFullscreen: false,
              showFullscreenToggle: true,
              showBackButton: true,
              showUrlSettings: true,
              enableHoverPreview: !isMobile,
              isMobile: isMobile,
              videoFit: BoxFit.contain,
              position: position,
              duration: duration,
              previewPosition: null,
              seekPreviewCue: null,
              thumbnailError: null,
              thumbnailHeaders: const {},
              rate: 1,
              selectedQuality: '1080p',
              selectedAudio: 'English',
              selectedSubtitle: 'Off',
              onBack: () {},
              onOpenSettings: () {},
              onOpenQuality: () {},
              onOpenAudio: () {},
              onOpenSubtitles: () {},
              onOpenAudioSubtitles: onOpenAudioSubtitles,
              onToggleLock: onToggleLock ?? () {},
              onToggleFullscreen: () {},
              onToggleVideoFit: () {},
              onTogglePlayPause: onTogglePlayPause ?? () {},
              onReplay: onReplay,
              onToggleMute: () {},
              onSetVolume: onSetVolume,
              onSeekBy: onSeekBy ?? (_) {},
              onSeekPointerDown: (_) {},
              onSeekPointerMove: (_) {},
              onSeekPointerEnd: (_) {},
              onSeekPreview: (_) {},
              onHoverPreview: (_) {},
              onHoverExit: () {},
              onSeekTo: (_) {},
              onOpenSpeed: onOpenSpeed ?? () {},
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('short player keeps playback and settings usable at 200% text', (
    tester,
  ) async {
    const size = Size(240, 180);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var playCount = 0;
    Duration? seekOffset;
    var speedPickerOpened = false;
    final buffering = ValueNotifier(true);
    addTearDown(buffering.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: const MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(2),
            ),
            child: Theme(
              data: playerTheme(context, null),
              child: Material(
                child: ValueListenableBuilder(
                  valueListenable: buffering,
                  builder: (context, isBuffering, child) => PlayerHud(
                    title: 'The long way through the mountains',
                    subtitle: 'Chapter four',
                    hasActiveVideo: true,
                    playing: false,
                    buffering: isBuffering,
                    muted: false,
                    locked: false,
                    isFullscreen: false,
                    showFullscreenToggle: true,
                    showBackButton: true,
                    showUrlSettings: true,
                    enableHoverPreview: true,
                    videoFit: BoxFit.contain,
                    position: const Duration(minutes: 24),
                    duration: const Duration(hours: 2),
                    previewPosition: null,
                    seekPreviewCue: null,
                    thumbnailError: null,
                    thumbnailHeaders: const {},
                    rate: 1,
                    selectedQuality: '1080p',
                    selectedAudio: 'English',
                    selectedSubtitle: 'Off',
                    onBack: () {},
                    onOpenSettings: () {},
                    onOpenQuality: () {},
                    onOpenAudio: () {},
                    onOpenSubtitles: () {},
                    onToggleLock: () {},
                    onToggleFullscreen: () {},
                    onToggleVideoFit: () {},
                    onTogglePlayPause: () => playCount++,
                    onToggleMute: () {},
                    onSeekBy: (offset) => seekOffset = offset,
                    onSeekPointerDown: (_) {},
                    onSeekPointerMove: (_) {},
                    onSeekPointerEnd: (_) {},
                    onSeekPreview: (_) {},
                    onHoverPreview: (_) {},
                    onHoverExit: () {},
                    onSeekTo: (_) {},
                    onOpenSpeed: () => speedPickerOpened = true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final play = find.byTooltip('Play');
    final playRect = tester.getRect(play);
    expect(playRect.height, greaterThanOrEqualTo(48));
    expect(playRect.bottom, lessThanOrEqualTo(size.height));
    expect(find.byType(Slider), findsOneWidget);
    final playButton = find.widgetWithIcon(
      IconButton,
      Icons.play_arrow_rounded,
    );
    final loader = find.descendant(
      of: playButton,
      matching: find.byType(CircularProgressIndicator),
    );
    expect(loader, findsOneWidget);
    expect(tester.getSize(loader).width, greaterThan(24));
    await tester.tap(play);
    expect(playCount, 1);
    buffering.value = false;
    await tester.pump();
    expect(loader, findsNothing);
    expect(tester.getRect(play), playRect);

    final settings = find.byTooltip('Playback settings');
    await tester.tap(settings);
    await tester.pumpAndSettle();
    final rewind = find.text('Rewind 10 seconds');
    await tester.ensureVisible(rewind);
    await tester.tap(rewind);
    await tester.pumpAndSettle();
    expect(seekOffset, const Duration(seconds: -10));

    await tester.tap(settings);
    await tester.pumpAndSettle();
    final speed = find.text('Playback speed');
    await tester.ensureVisible(speed);
    await tester.tap(speed);
    await tester.pumpAndSettle();
    expect(speedPickerOpened, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop wide layout places title in footer, toggles time, and shows hover volume', (
    tester,
  ) async {
    const size = Size(1280, 720);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    double? lastVolume;
    await tester.pumpWidget(
      _buildHud(
        size: size,
        position: const Duration(minutes: 20),
        duration: const Duration(minutes: 58, seconds: 12),
        onSetVolume: (v) => lastVolume = v,
      ),
    );

    // Remaining time is shown by default; tapping toggles to elapsed / total.
    expect(find.text('38:12'), findsOneWidget);
    await tester.tap(find.text('38:12'));
    await tester.pump();
    expect(find.text('20:00 / 58:12'), findsOneWidget);

    // Bottom bar exposes Audio & subtitles, speed, quality, and fullscreen.
    expect(find.byTooltip('Audio & subtitles'), findsOneWidget);
    expect(find.byTooltip('Playback speed'), findsOneWidget);
    expect(find.byTooltip('Video quality'), findsOneWidget);
    expect(find.byTooltip('Full screen'), findsOneWidget);

    // Hovering Mute reveals the inline volume slider.
    final mute = find.byTooltip('Mute');
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(tester.getCenter(mute));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Volume'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Volume'));
    await tester.pump();
    expect(lastVolume, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile landscape shows center transport and labeled bottom actions', (
    tester,
  ) async {
    const size = Size(800, 390);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildHud(size: size, isMobile: true));

    expect(find.text('1× Speed'), findsOneWidget);
    expect(find.text('Lock'), findsOneWidget);
    expect(find.text('Audio & subtitles'), findsOneWidget);
    expect(find.byTooltip('Rewind 10 seconds'), findsOneWidget);
    expect(find.byTooltip('Forward 10 seconds'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('locked state shows only Unlock; finished state shows Replay', (
    tester,
  ) async {
    const size = Size(1280, 720);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var unlocked = false;
    var replayed = false;

    await tester.pumpWidget(
      _buildHud(
        size: size,
        locked: true,
        onToggleLock: () => unlocked = true,
      ),
    );
    expect(find.text('Unlock'), findsOneWidget);
    expect(find.byTooltip('Play'), findsNothing);
    await tester.tap(find.text('Unlock'));
    expect(unlocked, isTrue);

    await tester.pumpWidget(
      _buildHud(
        size: size,
        completed: true,
        position: const Duration(hours: 2),
        onReplay: () => replayed = true,
      ),
    );
    expect(find.byTooltip('Replay'), findsOneWidget);
    await tester.tap(find.byTooltip('Replay'));
    expect(replayed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('combined Audio & subtitles panel renders two columns and speed row scrolls', (
    tester,
  ) async {
    const size = Size(1000, 600);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    String? chosenAudio;
    double? chosenSpeed;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                TextButton(
                  onPressed: () => TrackPicker.showAudioSubtitles<String, String>(
                    context: context,
                    accentColor: null,
                    isMobile: false,
                    audioOptions: const [
                      TrackMenuOption(value: 'en', label: 'English 5.1', selected: true),
                      TrackMenuOption(value: 'hi', label: 'Hindi Stereo', selected: false),
                    ],
                    audioUnavailableMessage: null,
                    onSelectAudio: (v) async => chosenAudio = v,
                    onAudioUnavailable: () {},
                    subtitleOptions: const [
                      TrackMenuOption(value: 'off', label: 'Off', selected: true),
                      TrackMenuOption(value: 'en', label: 'English', selected: false),
                    ],
                    subtitleUnavailableMessage: null,
                    onSelectSubtitle: (_) async {},
                    onSubtitleUnavailable: () {},
                  ),
                  child: const Text('Open A/S'),
                ),
                TextButton(
                  onPressed: () async {
                    chosenSpeed = await TrackPicker.showSpeed(
                      context: context,
                      accentColor: null,
                      options: const [0.5, 1, 1.25, 1.5, 2],
                      currentRate: 1,
                    );
                  },
                  child: const Text('Open Speed'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open A/S'));
    await tester.pumpAndSettle();
    expect(find.text('Audio'), findsOneWidget);
    expect(find.text('Subtitles'), findsOneWidget);
    expect(find.text('English 5.1'), findsOneWidget);
    await tester.tap(find.text('Hindi Stereo'));
    await tester.pumpAndSettle();
    expect(chosenAudio, 'hi');

    await tester.tap(find.text('Open Speed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.5×'));
    await tester.pumpAndSettle();
    expect(chosenSpeed, 1.5);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scrims extend edge-to-edge behind notches while controls stay safe', (
    tester,
  ) async {
    const size = Size(844, 390);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final footerKey = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: const MediaQueryData(
              size: size,
              padding: EdgeInsets.only(left: 48, right: 48, bottom: 21),
            ),
            child: Theme(
              data: playerTheme(context, null),
              child: Material(
                child: PlayerHud(
                  title: 'Notch test',
                  subtitle: 'Episode 1',
                  footerKey: footerKey,
                  hasActiveVideo: true,
                  playing: true,
                  buffering: false,
                  muted: false,
                  locked: false,
                  isFullscreen: true,
                  showFullscreenToggle: false,
                  showBackButton: true,
                  showUrlSettings: false,
                  enableHoverPreview: false,
                  isMobile: true,
                  videoFit: BoxFit.contain,
                  position: const Duration(minutes: 1),
                  duration: const Duration(minutes: 10),
                  previewPosition: null,
                  seekPreviewCue: null,
                  thumbnailError: null,
                  thumbnailHeaders: const {},
                  rate: 1,
                  selectedQuality: 'Auto',
                  selectedAudio: 'English',
                  selectedSubtitle: 'Off',
                  onBack: () {},
                  onOpenSettings: () {},
                  onOpenQuality: () {},
                  onOpenAudio: () {},
                  onOpenSubtitles: () {},
                  onToggleLock: () {},
                  onToggleFullscreen: () {},
                  onToggleVideoFit: () {},
                  onTogglePlayPause: () {},
                  onToggleMute: () {},
                  onSeekBy: (_) {},
                  onSeekPointerDown: (_) {},
                  onSeekPointerMove: (_) {},
                  onSeekPointerEnd: (_) {},
                  onSeekPreview: (_) {},
                  onHoverPreview: (_) {},
                  onHoverExit: () {},
                  onSeekTo: (_) {},
                  onOpenSpeed: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // Footer scrim spans full edge-to-edge width and extends to bottom edge.
    final footerRect = tester.getRect(find.byKey(footerKey));
    expect(footerRect.left, 0);
    expect(footerRect.right, size.width);
    expect(footerRect.bottom, size.height);

    // Top scrim starts at the very top edge and spans full width.
    final topScrim = find.ancestor(
      of: find.byTooltip('Back'),
      matching: find.byWidgetPredicate(
        (w) => w is DecoratedBox && w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).gradient != null,
      ),
    );
    final topRect = tester.getRect(topScrim.first);
    expect(topRect.top, 0);
    expect(topRect.left, 0);
    expect(topRect.right, size.width);

    // Interactive controls remain clear of the side notches and bottom inset.
    expect(tester.getRect(find.byTooltip('Back')).left, greaterThanOrEqualTo(48));
    expect(
      tester.getRect(find.byTooltip('Playback settings')).right,
      lessThanOrEqualTo(size.width - 48),
    );
    expect(
      tester.getRect(find.text('Lock')).bottom,
      lessThanOrEqualTo(size.height - 21),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('live badge jumps to live when behind edge and shows subtitle loading', (
    tester,
  ) async {
    const size = Size(1280, 720);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var jumped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: const MediaQueryData(size: size),
            child: Theme(
              data: playerTheme(context, null),
              child: Material(
                child: PlayerHud(
                  title: 'Live event',
                  subtitle: '',
                  hasActiveVideo: true,
                  playing: true,
                  buffering: false,
                  muted: false,
                  locked: false,
                  isFullscreen: false,
                  showFullscreenToggle: true,
                  showBackButton: true,
                  showUrlSettings: false,
                  enableHoverPreview: true,
                  videoFit: BoxFit.contain,
                  position: const Duration(minutes: 10),
                  duration: const Duration(minutes: 15),
                  isLiveStream: true,
                  isBehindLiveEdge: true,
                  onJumpToLive: () => jumped = true,
                  subtitleLoading: true,
                  previewPosition: null,
                  seekPreviewCue: null,
                  thumbnailError: null,
                  thumbnailHeaders: const {},
                  rate: 1,
                  selectedQuality: 'Auto',
                  selectedAudio: 'English',
                  selectedSubtitle: 'Off',
                  onBack: () {},
                  onOpenSettings: () {},
                  onOpenQuality: () {},
                  onOpenAudio: () {},
                  onOpenSubtitles: () {},
                  onToggleLock: () {},
                  onToggleFullscreen: () {},
                  onToggleVideoFit: () {},
                  onTogglePlayPause: () {},
                  onToggleMute: () {},
                  onSeekBy: (_) {},
                  onSeekPointerDown: (_) {},
                  onSeekPointerMove: (_) {},
                  onSeekPointerEnd: (_) {},
                  onSeekPreview: (_) {},
                  onHoverPreview: (_) {},
                  onHoverExit: () {},
                  onSeekTo: (_) {},
                  onOpenSpeed: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byTooltip('Loading subtitles…'), findsOneWidget);
    await tester.tap(
      find.bySemanticsLabel('Behind live edge. Tap to jump to live'),
    );
    expect(jumped, isTrue);
    expect(tester.takeException(), isNull);
  });
}
