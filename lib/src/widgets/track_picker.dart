import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'player_theme.dart';

/// Identifies which inline player menu is open at a given time.
enum PlayerMenuKind { quality, audioSubtitles, speed }

/// Represents one option inside a column of the combined Audio & Subtitles panel.
class TrackMenuOption<T> {
  const TrackMenuOption({
    required this.value,
    required this.label,
    required this.selected,
  });

  final T value;
  final String label;
  final bool selected;
}

/// Inline popover (desktop) or full-screen / scrolling overlay (mobile or
/// small desktop player) for Quality, Audio & subtitles, and Speed.
///
/// Handles single-menu presentation, switching progress spinners, outside-click
/// / close-button / back dismissal, and Up/Down/Enter/Esc keyboard navigation.
class PlayerMenuOverlay extends StatefulWidget {
  const PlayerMenuOverlay({
    super.key,
    required this.kind,
    required this.isMobile,
    required this.playerSize,
    required this.anchorRect,
    required this.onClose,
    required this.primaryOptions,
    this.primaryHeading,
    this.primaryUnavailableMessage,
    this.onPrimaryUnavailable,
    this.onSelectPrimary,
    this.secondaryOptions = const [],
    this.secondaryHeading,
    this.secondaryUnavailableMessage,
    this.onSecondaryUnavailable,
    this.onSelectSecondary,
    this.pendingPrimaryValue,
    this.pendingSecondaryValue,
    this.horizontalPrimary = false,
  });

  final PlayerMenuKind kind;
  final bool isMobile;
  final Size playerSize;
  final Rect? anchorRect;
  final VoidCallback onClose;

  final String? primaryHeading;
  final List<TrackMenuOption<Object?>> primaryOptions;
  final String? primaryUnavailableMessage;
  final VoidCallback? onPrimaryUnavailable;
  final ValueChanged<Object?>? onSelectPrimary;
  final Object? pendingPrimaryValue;
  final bool horizontalPrimary;

  final String? secondaryHeading;
  final List<TrackMenuOption<Object?>> secondaryOptions;
  final String? secondaryUnavailableMessage;
  final VoidCallback? onSecondaryUnavailable;
  final ValueChanged<Object?>? onSelectSecondary;
  final Object? pendingSecondaryValue;

  @override
  State<PlayerMenuOverlay> createState() => _PlayerMenuOverlayState();
}

class _MenuEntry {
  const _MenuEntry({
    required this.label,
    required this.selected,
    required this.loading,
    required this.onActivate,
    this.secondaryLabel,
    this.isSpeedStop = false,
    this.speedValue,
  });

  final String label;
  final String? secondaryLabel;
  final bool selected;
  final bool loading;
  final VoidCallback onActivate;
  final bool isSpeedStop;
  final double? speedValue;
}

class _PlayerMenuOverlayState extends State<PlayerMenuOverlay> {
  final List<FocusNode> _optionNodes = [];
  final List<GlobalKey> _optionKeys = [];
  int _activeIndex = 0;
  bool _hasRequestedInitialFocus = false;

  String get _title => switch (widget.kind) {
    PlayerMenuKind.quality => 'Quality',
    PlayerMenuKind.audioSubtitles => 'Audio & subtitles',
    PlayerMenuKind.speed => 'Playback speed',
  };

  List<_MenuEntry> _buildPrimaryEntries() {
    if (widget.primaryUnavailableMessage != null) {
      return [
        _MenuEntry(
          label: 'Unavailable',
          secondaryLabel: widget.primaryUnavailableMessage,
          selected: false,
          loading: false,
          onActivate: () => widget.onPrimaryUnavailable?.call(),
        ),
      ];
    }
    final isPending = widget.pendingPrimaryValue != null;
    return [
      for (final option in widget.primaryOptions)
        _MenuEntry(
          label: option.label,
          selected: option.selected,
          loading:
              isPending && _valuesEqual(widget.pendingPrimaryValue, option.value),
          onActivate: () {
            if (!isPending) widget.onSelectPrimary?.call(option.value);
          },
          isSpeedStop: widget.horizontalPrimary,
          speedValue: widget.horizontalPrimary && option.value is num
              ? (option.value as num).toDouble()
              : null,
        ),
    ];
  }

  List<_MenuEntry> _buildSecondaryEntries() {
    if (widget.kind != PlayerMenuKind.audioSubtitles) return const [];
    if (widget.secondaryUnavailableMessage != null) {
      return [
        _MenuEntry(
          label: 'Unavailable',
          secondaryLabel: widget.secondaryUnavailableMessage,
          selected: false,
          loading: false,
          onActivate: () => widget.onSecondaryUnavailable?.call(),
        ),
      ];
    }
    final isPending = widget.pendingSecondaryValue != null;
    return [
      for (final option in widget.secondaryOptions)
        _MenuEntry(
          label: option.label,
          selected: option.selected,
          loading:
              isPending &&
              _valuesEqual(widget.pendingSecondaryValue, option.value),
          onActivate: () {
            if (!isPending) widget.onSelectSecondary?.call(option.value);
          },
        ),
    ];
  }

  static bool _valuesEqual(Object? a, Object? b) {
    if (identical(a, b)) return true;
    return a == b;
  }

  void _syncNodes(int count, List<_MenuEntry> entries) {
    while (_optionNodes.length > count) {
      _optionNodes.removeLast().dispose();
      _optionKeys.removeLast();
    }
    while (_optionNodes.length < count) {
      final index = _optionNodes.length;
      _optionNodes.add(FocusNode(debugLabel: 'Player menu option $index'));
      _optionKeys.add(GlobalKey());
    }
    if (count == 0) {
      _activeIndex = 0;
      return;
    }
    if (_activeIndex >= count) {
      _activeIndex = count - 1;
    }
    if (!_hasRequestedInitialFocus) {
      _hasRequestedInitialFocus = true;
      final selectedIdx = entries.indexWhere((e) => e.selected);
      _activeIndex = selectedIdx >= 0 ? selectedIdx : 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _optionNodes.isEmpty) return;
        _focusIndex(_activeIndex);
      });
    }
  }

  void _focusIndex(int index) {
    if (_optionNodes.isEmpty) return;
    final clamped = index.clamp(0, _optionNodes.length - 1);
    _activeIndex = clamped;
    _optionNodes[clamped].requestFocus();
    final ctx = _optionKeys[clamped].currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.5,
        duration: playerReducedMotion(ctx)
            ? Duration.zero
            : const Duration(milliseconds: 100),
      );
    }
    if (mounted) setState(() {});
  }

  KeyEventResult _handleKeyEvent(
    FocusNode node,
    KeyEvent event,
    List<_MenuEntry> entries,
  ) {
    if (event is KeyUpEvent) return KeyEventResult.handled;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (event is KeyDownEvent) widget.onClose();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowRight && widget.horizontalPrimary) {
      if (entries.isNotEmpty) {
        _focusIndex((_activeIndex + 1) % entries.length);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowLeft && widget.horizontalPrimary) {
      if (entries.isNotEmpty) {
        _focusIndex((_activeIndex - 1 + entries.length) % entries.length);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (event is KeyDownEvent &&
          entries.isNotEmpty &&
          _activeIndex >= 0 &&
          _activeIndex < entries.length) {
        entries[_activeIndex].onActivate();
      }
      return KeyEventResult.handled;
    }
    // Block playback shortcuts while any menu is open.
    if (key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.keyJ ||
        key == LogicalKeyboardKey.keyK ||
        key == LogicalKeyboardKey.keyL ||
        key == LogicalKeyboardKey.keyM ||
        key == LogicalKeyboardKey.keyC ||
        key == LogicalKeyboardKey.keyF) {
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void didUpdateWidget(covariant PlayerMenuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind) {
      _hasRequestedInitialFocus = false;
      _activeIndex = 0;
    }
  }

  @override
  void dispose() {
    for (final node in _optionNodes) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primary = _buildPrimaryEntries();
    final secondary = _buildSecondaryEntries();
    final allEntries = [...primary, ...secondary];
    _syncNodes(allEntries.length, allEntries);

    final insets = MediaQuery.paddingOf(context);
    final playerSize = widget.playerSize;
    final anchor = widget.anchorRect;
    final availableAbove = anchor == null
        ? 0.0
        : (anchor.top - insets.top - 16).clamp(0.0, playerSize.height);
    final canUseDesktopPopover =
        !widget.isMobile &&
        anchor != null &&
        playerSize.width >= 360 &&
        playerSize.height >= 260 &&
        availableAbove >= 140;

    final body = FocusScope(
      autofocus: true,
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: (node, event) => _handleKeyEvent(node, event, allEntries),
        child: canUseDesktopPopover
            ? _buildDesktopPopover(
                context,
                insets: insets,
                anchor: anchor,
                availableAbove: availableAbove,
                primary: primary,
                secondary: secondary,
              )
            : _buildFullOverlay(
                context,
                insets: insets,
                primary: primary,
                secondary: secondary,
              ),
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onClose();
      },
      child: body,
    );
  }

  Widget _buildDesktopPopover(
    BuildContext context, {
    required EdgeInsets insets,
    required Rect anchor,
    required double availableAbove,
    required List<_MenuEntry> primary,
    required List<_MenuEntry> secondary,
  }) {
    final maxWidth = (widget.playerSize.width - insets.horizontal - 24).clamp(
      200.0,
      widget.kind == PlayerMenuKind.audioSubtitles
          ? 480.0
          : widget.horizontalPrimary
          ? 420.0
          : 280.0,
    );
    final maxHeight = availableAbove.clamp(140.0, 420.0);
    final preferredRight = widget.playerSize.width - anchor.right;
    final right = preferredRight.clamp(
      insets.right + 12.0,
      (widget.playerSize.width - maxWidth - insets.left - 12.0).clamp(
        insets.right + 12.0,
        widget.playerSize.width,
      ),
    );
    final bottom = (widget.playerSize.height - anchor.top + 8).clamp(
      insets.bottom + 8.0,
      widget.playerSize.height,
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        // Undimmed click-outside barrier above the bottom action row so
        // clicking another bottom-bar menu button replaces the open menu in
        // a single click.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: (widget.playerSize.height - anchor.top).clamp(
            0.0,
            widget.playerSize.height,
          ),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onClose,
            child: const SizedBox.expand(),
          ),
        ),
        Positioned(
          right: right,
          bottom: bottom,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxWidth,
              minWidth: widget.kind == PlayerMenuKind.audioSubtitles ? 320 : 180,
              maxHeight: maxHeight,
            ),
            child: Material(
              key: ValueKey('player-menu-popover-${widget.kind.name}'),
              color: playerPanelColor,
              elevation: 16,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0x26ffffff)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SingleChildScrollView(
                  child: _buildMenuContent(
                    context,
                    primary: primary,
                    secondary: secondary,
                    stacked: widget.playerSize.width < 460,
                    showPrimaryHeading: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFullOverlay(
    BuildContext context, {
    required EdgeInsets insets,
    required List<_MenuEntry> primary,
    required List<_MenuEntry> secondary,
  }) {
    final stacked =
        widget.playerSize.height >= widget.playerSize.width ||
        widget.playerSize.width < 460;
    final compactOverlay = widget.playerSize.height <= 200;
    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        compactOverlay ? 0 : 8,
        8,
        compactOverlay ? 0 : 4,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: playerMenuHeadingStyle,
            ),
          ),
          IconButton(
            tooltip: 'Close',
            onPressed: widget.onClose,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
    final content = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        stacked ? 20 : 24,
        16,
        stacked ? 20 : 24,
        20,
      ),
      child: _buildMenuContent(
        context,
        primary: primary,
        secondary: secondary,
        stacked: stacked,
        showPrimaryHeading: widget.kind == PlayerMenuKind.audioSubtitles,
      ),
    );
    return Material(
      key: ValueKey('player-menu-overlay-${widget.kind.name}'),
      color: playerPanelColor,
      child: Padding(
        padding: insets,
        child: widget.playerSize.height < 100
            ? SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    header,
                    const Divider(height: 1, color: Color(0x26ffffff)),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        stacked ? 20 : 24,
                        12,
                        stacked ? 20 : 24,
                        16,
                      ),
                      child: _buildMenuContent(
                        context,
                        primary: primary,
                        secondary: secondary,
                        stacked: stacked,
                        showPrimaryHeading:
                            widget.kind == PlayerMenuKind.audioSubtitles,
                      ),
                    ),
                  ],
                ),
              )
            : Column(
                children: [
                  header,
                  const Divider(height: 1, color: Color(0x26ffffff)),
                  Expanded(child: content),
                ],
              ),
      ),
    );
  }

  Widget _buildMenuContent(
    BuildContext context, {
    required List<_MenuEntry> primary,
    required List<_MenuEntry> secondary,
    required bool stacked,
    required bool showPrimaryHeading,
  }) {
    if (widget.horizontalPrimary) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showPrimaryHeading && widget.primaryHeading != null) ...[
            Text(widget.primaryHeading!, style: playerMenuHeadingStyle),
            const SizedBox(height: 12),
          ],
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < primary.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  _buildEntry(primary[i], i),
                ],
              ],
            ),
          ),
        ],
      );
    }

    final primaryColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showPrimaryHeading && widget.primaryHeading != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(widget.primaryHeading!, style: playerMenuHeadingStyle),
          ),
        for (var i = 0; i < primary.length; i++) _buildEntry(primary[i], i),
      ],
    );

    if (widget.kind != PlayerMenuKind.audioSubtitles) {
      return primaryColumn;
    }

    final offset = primary.length;
    final secondaryColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.secondaryHeading != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              widget.secondaryHeading!,
              style: playerMenuHeadingStyle,
            ),
          ),
        for (var i = 0; i < secondary.length; i++)
          _buildEntry(secondary[i], offset + i),
      ],
    );

    if (stacked) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          primaryColumn,
          const SizedBox(height: 20),
          secondaryColumn,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: primaryColumn),
        const SizedBox(width: 24),
        Expanded(child: secondaryColumn),
      ],
    );
  }

  Widget _buildEntry(_MenuEntry entry, int index) {
    final node = _optionNodes[index];
    final key = _optionKeys[index];
    final focused = _activeIndex == index;

    if (entry.isSpeedStop) {
      return _SpeedStopButton(
        key: key,
        focusNode: node,
        rate: entry.speedValue ?? 1,
        selected: entry.selected,
        loading: entry.loading,
        onTap: () {
          _activeIndex = index;
          entry.onActivate();
        },
      );
    }

    return _PickerRow(
      key: key,
      focusNode: node,
      label: entry.label,
      secondaryLabel: entry.secondaryLabel,
      selected: entry.selected,
      loading: entry.loading,
      highlighted: focused && node.hasFocus,
      onTap: () {
        _activeIndex = index;
        entry.onActivate();
      },
    );
  }
}

/// Picker overlays styled with Astrio's design tokens (`player_ui_ux_design.md`).
class TrackPicker {
  const TrackPicker._();

  static Future<T?> show<T>({
    required BuildContext context,
    required String title,
    required Color? accentColor,
    required List<T> options,
    required String Function(T) labelOf,
    required bool Function(T) isSelected,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      backgroundColor: playerPanelColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => Theme(
        data: playerTheme(context, accentColor),
        child: Builder(
          builder: (context) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: playerMenuHeadingStyle),
                  const SizedBox(height: 12),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: options.length,
                      itemBuilder: (context, index) {
                        final option = options[index];
                        final selected = isSelected(option);
                        return _PickerRow(
                          label: labelOf(option),
                          selected: selected,
                          onTap: () => Navigator.of(context).pop(option),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Horizontal row of speed stops (`0.5×`, `1×`, `1.25×`, `1.5×`, `2×`).
  static Future<double?> showSpeed({
    required BuildContext context,
    required Color? accentColor,
    required List<double> options,
    required double currentRate,
  }) {
    return showModalBottomSheet<double>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      backgroundColor: playerPanelColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => Theme(
        data: playerTheme(context, accentColor),
        child: Builder(
          builder: (context) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Playback speed', style: playerMenuHeadingStyle),
                  const SizedBox(height: 16),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < options.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          _SpeedStopButton(
                            rate: options[i],
                            selected: options[i] == currentRate,
                            onTap: () => Navigator.of(context).pop(options[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Combined two-column **Audio & subtitles** panel.
  ///
  /// On desktop (`!isMobile && width >= 600`), opens as a compact panel anchored
  /// near the bottom right (max 480 px wide). On mobile, opens as a full-screen
  /// dark sheet with a close button, side-by-side in landscape and stacked in
  /// portrait.
  static Future<void> showAudioSubtitles<A, S>({
    required BuildContext context,
    required Color? accentColor,
    required bool isMobile,
    required List<TrackMenuOption<A>> audioOptions,
    required String? audioUnavailableMessage,
    required Future<void> Function(A) onSelectAudio,
    required VoidCallback onAudioUnavailable,
    required List<TrackMenuOption<S>> subtitleOptions,
    required String? subtitleUnavailableMessage,
    required Future<void> Function(S) onSelectSubtitle,
    required VoidCallback onSubtitleUnavailable,
  }) {
    final size = MediaQuery.sizeOf(context);
    final useDesktopPanel = !isMobile && size.width >= 600;

    Widget buildContent(BuildContext sheetContext, {required bool stacked}) {
      final audioColumn = _TrackColumn<A>(
        heading: 'Audio',
        options: audioOptions,
        unavailableMessage: audioUnavailableMessage,
        onSelect: (value) async {
          Navigator.of(sheetContext).pop();
          await onSelectAudio(value);
        },
        onUnavailable: () {
          Navigator.of(sheetContext).pop();
          onAudioUnavailable();
        },
      );
      final subtitleColumn = _TrackColumn<S>(
        heading: 'Subtitles',
        options: subtitleOptions,
        unavailableMessage: subtitleUnavailableMessage,
        onSelect: (value) async {
          Navigator.of(sheetContext).pop();
          await onSelectSubtitle(value);
        },
        onUnavailable: () {
          Navigator.of(sheetContext).pop();
          onSubtitleUnavailable();
        },
      );

      if (stacked) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            audioColumn,
            const SizedBox(height: 24),
            subtitleColumn,
          ],
        );
      }

      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: SingleChildScrollView(child: audioColumn)),
          const SizedBox(width: 24),
          Expanded(child: SingleChildScrollView(child: subtitleColumn)),
        ],
      );
    }

    if (useDesktopPanel) {
      return showDialog<void>(
        context: context,
        barrierColor: const Color(0x55000000),
        builder: (dialogContext) => Theme(
          data: playerTheme(dialogContext, accentColor),
          child: Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 32, 88),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 480,
                  maxHeight: (size.height - 120).clamp(160.0, 440.0),
                ),
                child: Material(
                  color: playerPanelColor,
                  elevation: 16,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: Color(0x26ffffff)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: buildContent(dialogContext, stacked: false),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final stacked = size.height >= size.width;
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close audio and subtitles',
      barrierColor: const Color(0x99000000),
      transitionDuration: playerReducedMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      pageBuilder: (sheetContext, _, _) => Theme(
        data: playerTheme(sheetContext, accentColor),
        child: Material(
          color: playerPanelColor,
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Audio & subtitles',
                          style: playerMenuHeadingStyle,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0x26ffffff)),
                Expanded(
                  child: stacked
                      ? buildContent(sheetContext, stacked: true)
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                          child: buildContent(sheetContext, stacked: false),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TrackColumn<T> extends StatelessWidget {
  const _TrackColumn({
    required this.heading,
    required this.options,
    required this.unavailableMessage,
    required this.onSelect,
    required this.onUnavailable,
  });

  final String heading;
  final List<TrackMenuOption<T>> options;
  final String? unavailableMessage;
  final Future<void> Function(T) onSelect;
  final VoidCallback onUnavailable;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(heading, style: playerMenuHeadingStyle),
        ),
        if (unavailableMessage != null)
          _PickerRow(
            label: 'Unavailable',
            secondaryLabel: unavailableMessage,
            selected: false,
            onTap: onUnavailable,
          )
        else
          for (final option in options)
            _PickerRow(
              label: option.label,
              selected: option.selected,
              onTap: () => onSelect(option.value),
            ),
      ],
    );
  }
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.secondaryLabel,
    this.focusNode,
    this.loading = false,
    this.highlighted = false,
  });

  final String label;
  final String? secondaryLabel;
  final bool selected;
  final bool loading;
  final bool highlighted;
  final FocusNode? focusNode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = playerAccent(context);
    return Material(
      color: selected ? const Color(0x24ffffff) : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: highlighted
            ? const BorderSide(color: Colors.white, width: 2)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        focusNode: focusNode,
        borderRadius: BorderRadius.circular(8),
        focusColor: const Color(0x33ffffff),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  child: loading
                      ? SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: accent,
                            semanticsLabel: 'Switching option',
                          ),
                        )
                      : selected
                      ? Icon(
                          Icons.check_rounded,
                          size: 20,
                          color: accent,
                        )
                      : null,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: playerMenuItemStyle.copyWith(
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: secondaryLabel != null
                              ? playerSecondaryText
                              : Colors.white,
                        ),
                      ),
                      if (secondaryLabel != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            secondaryLabel!,
                            style: playerMenuItemStyle.copyWith(
                              fontSize: 12,
                              color: playerSecondaryText,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SpeedStopButton extends StatelessWidget {
  const _SpeedStopButton({
    super.key,
    required this.rate,
    required this.selected,
    required this.onTap,
    this.focusNode,
    this.loading = false,
  });

  final double rate;
  final bool selected;
  final bool loading;
  final FocusNode? focusNode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = playerAccent(context);
    final label = rate == rate.roundToDouble() ? '${rate.round()}×' : '$rate×';
    return Semantics(
      selected: selected,
      button: true,
      label: 'Playback speed $label',
      child: OutlinedButton(
        focusNode: focusNode,
        onPressed: onTap,
        style:
            playerFocusRingStyle(
              foregroundColor: selected ? Colors.white : playerSecondaryText,
              backgroundColor: selected
                  ? accent.withValues(alpha: 0.22)
                  : const Color(0x14ffffff),
              minimumSize: const Size(64, 48),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ).copyWith(
              side: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused)) {
                  return const BorderSide(color: Colors.white, width: 2);
                }
                return BorderSide(
                  color: selected ? accent : const Color(0x33ffffff),
                );
              }),
            ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading) ...[
              SizedBox.square(
                dimension: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: accent,
                  semanticsLabel: 'Switching speed',
                ),
              ),
              const SizedBox(width: 6),
            ] else if (selected) ...[
              Icon(Icons.check_rounded, size: 16, color: accent),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: playerMenuItemStyle.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? Colors.white : playerSecondaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
