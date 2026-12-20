import 'package:astrio_player/src/widgets/player_hud.dart';
import 'package:astrio_player/src/widgets/player_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
}
