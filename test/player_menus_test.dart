import 'dart:async';

import 'package:astrio_player/src/widgets/player_hud.dart';
import 'package:astrio_player/src/widgets/player_theme.dart';
import 'package:astrio_player/src/widgets/track_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _buildHud({
  required Size size,
  bool isMobile = false,
  double textScale = 1.0,
  String title = 'Example Movie',
  String subtitle = 'Episode 1',
  String selectedQuality = 'Auto (720p)',
  VoidCallback? onOpenQuality,
  VoidCallback? onOpenSpeed,
  VoidCallback? onOpenAudioSubtitles,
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
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: PlayerHud(
                title: title,
                subtitle: subtitle,
                hasActiveVideo: true,
                playing: true,
                buffering: false,
                muted: false,
                locked: false,
                isFullscreen: false,
                showFullscreenToggle: true,
                showBackButton: true,
                showUrlSettings: false,
                enableHoverPreview: !isMobile,
                isMobile: isMobile,
                videoFit: BoxFit.contain,
                position: const Duration(minutes: 10),
                duration: const Duration(minutes: 40),
                previewPosition: null,
                seekPreviewCue: null,
                thumbnailError: null,
                thumbnailHeaders: const {},
                rate: 1,
                selectedQuality: selectedQuality,
                selectedAudio: 'Auto',
                selectedSubtitle: 'Off',
                onBack: () {},
                onOpenSettings: () {},
                onOpenQuality: onOpenQuality ?? () {},
                onOpenAudio: () {},
                onOpenSubtitles: () {},
                onOpenAudioSubtitles: onOpenAudioSubtitles,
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
                onOpenSpeed: onOpenSpeed ?? () {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _MenuHarness extends StatefulWidget {
  const _MenuHarness({
    required this.isMobile,
    required this.playerSize,
    required this.onSelectQuality,
    required this.onSelectAudio,
    required this.onSelectSubtitle,
    required this.onSelectSpeed,
    this.onPlaybackShortcut,
  });

  final bool isMobile;
  final Size playerSize;
  final Future<bool> Function(String) onSelectQuality;
  final Future<bool> Function(String) onSelectAudio;
  final Future<bool> Function(String) onSelectSubtitle;
  final Future<bool> Function(double) onSelectSpeed;
  final ValueChanged<String>? onPlaybackShortcut;

  @override
  State<_MenuHarness> createState() => _MenuHarnessState();
}

class _MenuHarnessState extends State<_MenuHarness> {
  final _stackKey = GlobalKey();
  final _qualityKey = GlobalKey();
  final _audioSubtitlesKey = GlobalKey();
  final _speedKey = GlobalKey();
  final _qualityFocus = FocusNode(debugLabel: 'Quality button');
  final _audioSubtitlesFocus = FocusNode(debugLabel: 'Audio & subtitles button');
  final _speedFocus = FocusNode(debugLabel: 'Speed button');

  PlayerMenuKind? _activeMenu;
  PlayerMenuKind? _lastClosed;
  Object? _pendingPrimary;
  Object? _pendingSecondary;
  String _selectedQuality = 'Auto';
  String _selectedAudio = 'Auto';
  String _selectedSubtitle = 'Off';
  double _rate = 1.0;

  @override
  void dispose() {
    _qualityFocus.dispose();
    _audioSubtitlesFocus.dispose();
    _speedFocus.dispose();
    super.dispose();
  }

  Rect? _anchorRect(PlayerMenuKind kind) {
    final stackBox = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    final key = switch (kind) {
      PlayerMenuKind.quality => _qualityKey,
      PlayerMenuKind.audioSubtitles => _audioSubtitlesKey,
      PlayerMenuKind.speed => _speedKey,
    };
    final buttonBox = key.currentContext?.findRenderObject() as RenderBox?;
    if (stackBox == null || buttonBox == null) return null;
    final topLeft = stackBox.globalToLocal(
      buttonBox.localToGlobal(Offset.zero),
    );
    return topLeft & buttonBox.size;
  }

  void _open(PlayerMenuKind kind) {
    setState(() {
      _activeMenu = _activeMenu == kind ? null : kind;
      _pendingPrimary = null;
      _pendingSecondary = null;
    });
  }

  void _close() {
    final closed = _activeMenu;
    if (closed == null) return;
    _lastClosed = closed;
    setState(() {
      _activeMenu = null;
      _pendingPrimary = null;
      _pendingSecondary = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final node = switch (_lastClosed!) {
        PlayerMenuKind.quality => _qualityFocus,
        PlayerMenuKind.audioSubtitles => _audioSubtitlesFocus,
        PlayerMenuKind.speed => _speedFocus,
      };
      if (node.canRequestFocus && node.context != null) node.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQueryData(size: widget.playerSize),
          child: Theme(
            data: playerTheme(context, null),
            child: Material(
              child: Focus(
                onKeyEvent: (node, event) {
                  if (event is KeyDownEvent &&
                      event.logicalKey == LogicalKeyboardKey.space) {
                    widget.onPlaybackShortcut?.call('space');
                    return KeyEventResult.handled;
                  }
                  if (event is KeyDownEvent &&
                      event.logicalKey == LogicalKeyboardKey.arrowRight) {
                    widget.onPlaybackShortcut?.call('arrowRight');
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
                child: SizedBox(
                  width: widget.playerSize.width,
                  height: widget.playerSize.height,
                  child: Stack(
                    key: _stackKey,
                    fit: StackFit.expand,
                    children: [
                      PlayerHud(
                        title: 'Movie',
                        subtitle: 'Part 1',
                        hasActiveVideo: true,
                        playing: true,
                        buffering: false,
                        muted: false,
                        locked: false,
                        isFullscreen: false,
                        showFullscreenToggle: true,
                        showBackButton: true,
                        showUrlSettings: false,
                        enableHoverPreview: !widget.isMobile,
                        isMobile: widget.isMobile,
                        videoFit: BoxFit.contain,
                        position: const Duration(minutes: 5),
                        duration: const Duration(minutes: 30),
                        previewPosition: null,
                        seekPreviewCue: null,
                        thumbnailError: null,
                        thumbnailHeaders: const {},
                        rate: _rate,
                        selectedQuality: _selectedQuality,
                        selectedAudio: _selectedAudio,
                        selectedSubtitle: _selectedSubtitle,
                        onBack: () {},
                        onOpenSettings: () {},
                        onOpenQuality: () => _open(PlayerMenuKind.quality),
                        onOpenAudio: () => _open(PlayerMenuKind.audioSubtitles),
                        onOpenSubtitles: () =>
                            _open(PlayerMenuKind.audioSubtitles),
                        onOpenAudioSubtitles: () =>
                            _open(PlayerMenuKind.audioSubtitles),
                        onOpenSpeed: () => _open(PlayerMenuKind.speed),
                        qualityButtonKey: _qualityKey,
                        audioSubtitlesButtonKey: _audioSubtitlesKey,
                        speedButtonKey: _speedKey,
                        qualityFocusNode: _qualityFocus,
                        audioSubtitlesFocusNode: _audioSubtitlesFocus,
                        speedFocusNode: _speedFocus,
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
                      ),
                      if (_activeMenu == PlayerMenuKind.quality)
                        PlayerMenuOverlay(
                          kind: PlayerMenuKind.quality,
                          isMobile: widget.isMobile,
                          playerSize: widget.playerSize,
                          anchorRect: _anchorRect(PlayerMenuKind.quality),
                          onClose: _close,
                          primaryHeading: 'Quality',
                          pendingPrimaryValue: _pendingPrimary,
                          primaryOptions: [
                            TrackMenuOption(
                              value: 'Auto',
                              label: 'Auto',
                              selected: _selectedQuality == 'Auto',
                            ),
                            TrackMenuOption(
                              value: '1080p',
                              label: '1080p',
                              selected: _selectedQuality == '1080p',
                            ),
                            TrackMenuOption(
                              value: '720p',
                              label: '720p',
                              selected: _selectedQuality == '720p',
                            ),
                          ],
                          onSelectPrimary: (v) async {
                            final q = v! as String;
                            setState(() => _pendingPrimary = q);
                            final ok = await widget.onSelectQuality(q);
                            if (!mounted) return;
                            setState(() {
                              _pendingPrimary = null;
                              if (ok) _selectedQuality = q;
                            });
                            if (ok) _close();
                          },
                        ),
                      if (_activeMenu == PlayerMenuKind.audioSubtitles)
                        PlayerMenuOverlay(
                          kind: PlayerMenuKind.audioSubtitles,
                          isMobile: widget.isMobile,
                          playerSize: widget.playerSize,
                          anchorRect: _anchorRect(
                            PlayerMenuKind.audioSubtitles,
                          ),
                          onClose: _close,
                          primaryHeading: 'Audio',
                          pendingPrimaryValue: _pendingPrimary,
                          primaryOptions: [
                            TrackMenuOption(
                              value: 'Auto',
                              label: 'Auto',
                              selected: _selectedAudio == 'Auto',
                            ),
                            TrackMenuOption(
                              value: 'English',
                              label: 'English',
                              selected: _selectedAudio == 'English',
                            ),
                          ],
                          onSelectPrimary: (v) async {
                            final a = v! as String;
                            setState(() => _pendingPrimary = a);
                            final ok = await widget.onSelectAudio(a);
                            if (!mounted) return;
                            setState(() {
                              _pendingPrimary = null;
                              if (ok) _selectedAudio = a;
                            });
                          },
                          secondaryHeading: 'Subtitles',
                          pendingSecondaryValue: _pendingSecondary,
                          secondaryOptions: [
                            TrackMenuOption(
                              value: 'Off',
                              label: 'Off',
                              selected: _selectedSubtitle == 'Off',
                            ),
                            TrackMenuOption(
                              value: 'English',
                              label: 'English',
                              selected: _selectedSubtitle == 'English',
                            ),
                          ],
                          onSelectSecondary: (v) async {
                            final s = v! as String;
                            setState(() => _pendingSecondary = s);
                            final ok = await widget.onSelectSubtitle(s);
                            if (!mounted) return;
                            setState(() {
                              _pendingSecondary = null;
                              if (ok) _selectedSubtitle = s;
                            });
                          },
                        ),
                      if (_activeMenu == PlayerMenuKind.speed)
                        PlayerMenuOverlay(
                          kind: PlayerMenuKind.speed,
                          isMobile: widget.isMobile,
                          playerSize: widget.playerSize,
                          anchorRect: _anchorRect(PlayerMenuKind.speed),
                          onClose: _close,
                          primaryHeading: 'Playback speed',
                          horizontalPrimary: true,
                          pendingPrimaryValue: _pendingPrimary,
                          primaryOptions: [
                            for (final r in [0.5, 1.0, 1.25, 1.5, 2.0])
                              TrackMenuOption(
                                value: r,
                                label: r == r.roundToDouble()
                                    ? '${r.round()}×'
                                    : '$r×',
                                selected: _rate == r,
                              ),
                          ],
                          onSelectPrimary: (v) async {
                            final r = (v! as num).toDouble();
                            setState(() => _pendingPrimary = r);
                            final ok = await widget.onSelectSpeed(r);
                            if (!mounted) return;
                            setState(() {
                              _pendingPrimary = null;
                              if (ok) _rate = r;
                            });
                            if (ok) _close();
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void main() {
  testWidgets(
    'desktop layout stays desktop below 900px and mobile puts title in header',
    (tester) async {
      // Narrow desktop (640x400): title remains in footer, not top bar.
      const narrowDesktop = Size(640, 400);
      await tester.binding.setSurfaceSize(narrowDesktop);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _buildHud(size: narrowDesktop, isMobile: false),
      );
      final titleRect = tester.getRect(find.textContaining('Example Movie'));
      expect(titleRect.top, greaterThan(narrowDesktop.height / 2));

      // Mobile landscape (800x390): title is in header and Quality button is in bottom row.
      const mobileLandscape = Size(800, 390);
      await tester.binding.setSurfaceSize(mobileLandscape);
      await tester.pumpWidget(
        _buildHud(
          size: mobileLandscape,
          isMobile: true,
          selectedQuality: 'Auto (720p)',
        ),
      );
      final mobileTitleRect = tester.getRect(
        find.textContaining('Example Movie'),
      );
      expect(mobileTitleRect.top, lessThan(mobileLandscape.height / 3));
      expect(find.byTooltip('Video quality'), findsOneWidget);
      expect(find.text('Auto (720p)'), findsOneWidget);

      // Quality is removed from Settings when the bottom-row button is visible.
      await tester.tap(find.byTooltip('Playback settings'));
      await tester.pumpAndSettle();
      expect(find.text('Quality'), findsNothing);
    },
  );

  testWidgets(
    'Quality moves into Settings when width is tight or large text squeezes it',
    (tester) async {
      const size = Size(750, 420);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _buildHud(size: size, isMobile: false, textScale: 2.0),
      );
      expect(find.byTooltip('Video quality'), findsNothing);
      await tester.tap(find.byTooltip('Playback settings'));
      await tester.pumpAndSettle();
      expect(find.text('Quality'), findsOneWidget);
    },
  );

  testWidgets(
    'desktop popovers replace each other, close on outside click, and Audio & subtitles stays open',
    (tester) async {
      const size = Size(1280, 720);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _MenuHarness(
          isMobile: false,
          playerSize: size,
          onSelectQuality: (_) async => true,
          onSelectAudio: (_) async => true,
          onSelectSubtitle: (_) async => true,
          onSelectSpeed: (_) async => true,
        ),
      );

      // Open Quality popover above button.
      await tester.tap(find.byTooltip('Video quality'));
      await tester.pumpAndSettle();
      final qualityPopover = find.byKey(
        const ValueKey('player-menu-popover-quality'),
      );
      expect(qualityPopover, findsOneWidget);
      expect(
        tester.getRect(qualityPopover).bottom,
        lessThanOrEqualTo(tester.getRect(find.byTooltip('Video quality')).top),
      );

      // Clicking Speed replaces Quality immediately (one menu at a time).
      await tester.tap(find.byTooltip('Playback speed'));
      await tester.pumpAndSettle();
      expect(qualityPopover, findsNothing);
      expect(
        find.byKey(const ValueKey('player-menu-popover-speed')),
        findsOneWidget,
      );

      // Outside click above the bottom row closes the popover.
      await tester.tapAt(const Offset(200, 200));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('player-menu-popover-speed')),
        findsNothing,
      );

      // Audio & subtitles stays open after selecting an audio track.
      await tester.tap(find.byTooltip('Audio & subtitles'));
      await tester.pumpAndSettle();
      final audioPopover = find.byKey(
        const ValueKey('player-menu-popover-audioSubtitles'),
      );
      expect(audioPopover, findsOneWidget);
      await tester.tap(find.text('English').first);
      await tester.pumpAndSettle();
      expect(audioPopover, findsOneWidget);
    },
  );

  testWidgets(
    'small desktop player and mobile use scrolling full overlays with Close button',
    (tester) async {
      // Small desktop player falls back to scrolling overlay.
      const smallDesktop = Size(340, 220);
      await tester.binding.setSurfaceSize(smallDesktop);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _MenuHarness(
          isMobile: false,
          playerSize: smallDesktop,
          onSelectQuality: (_) async => true,
          onSelectAudio: (_) async => true,
          onSelectSubtitle: (_) async => true,
          onSelectSpeed: (_) async => true,
        ),
      );
      await tester.tap(find.byTooltip('Playback settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quality'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('player-menu-overlay-quality')),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('player-menu-overlay-quality')),
        findsNothing,
      );

      // Mobile landscape always uses full overlay.
      const mobile = Size(800, 390);
      await tester.binding.setSurfaceSize(mobile);
      await tester.pumpWidget(
        _MenuHarness(
          isMobile: true,
          playerSize: mobile,
          onSelectQuality: (_) async => true,
          onSelectAudio: (_) async => true,
          onSelectSubtitle: (_) async => true,
          onSelectSpeed: (_) async => true,
        ),
      );
      await tester.tap(find.byTooltip('Video quality'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('player-menu-overlay-quality')),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('player-menu-overlay-quality')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'switching shows spinner beside new option, moves check only on success, and keeps old choice on failure',
    (tester) async {
      const size = Size(1280, 720);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final switchResult = Completer<bool>();
      await tester.pumpWidget(
        _MenuHarness(
          isMobile: false,
          playerSize: size,
          onSelectQuality: (_) => switchResult.future,
          onSelectAudio: (_) async => true,
          onSelectSubtitle: (_) async => true,
          onSelectSpeed: (_) async => true,
        ),
      );

      await tester.tap(find.byTooltip('Video quality'));
      await tester.pumpAndSettle();
      // Initially Auto has the check icon.
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);

      await tester.tap(find.text('1080p'));
      await tester.pump();
      // While switching: spinner shown, check still on Auto.
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);

      // Fail the switch: spinner gone, menu stays open, Auto remains checked.
      switchResult.complete(false);
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.byKey(const ValueKey('player-menu-popover-quality')),
        findsOneWidget,
      );
      expect(find.text('Auto'), findsWidgets);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    },
  );

  testWidgets(
    'Up/Down move, Enter selects, Esc closes and returns focus without controlling playback',
    (tester) async {
      const size = Size(1280, 720);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final playbackKeys = <String>[];
      String? chosenQuality;

      await tester.pumpWidget(
        _MenuHarness(
          isMobile: false,
          playerSize: size,
          onSelectQuality: (q) async {
            chosenQuality = q;
            return true;
          },
          onSelectAudio: (_) async => true,
          onSelectSubtitle: (_) async => true,
          onSelectSpeed: (_) async => true,
          onPlaybackShortcut: playbackKeys.add,
        ),
      );

      await tester.tap(find.byTooltip('Video quality'));
      await tester.pumpAndSettle();

      // Playback keys while open are swallowed.
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(playbackKeys, isEmpty);

      // Esc closes and returns focus to the Quality button.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('player-menu-popover-quality')),
        findsNothing,
      );
      final focused = FocusManager.instance.primaryFocus;
      expect(focused?.debugLabel, 'Quality button');

      // Reopen, move Down to 1080p, press Enter to select and close.
      await tester.tap(find.byTooltip('Video quality'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(chosenQuality, '1080p');
      expect(
        find.byKey(const ValueKey('player-menu-popover-quality')),
        findsNothing,
      );
      expect(playbackKeys, isEmpty);
    },
  );
}
