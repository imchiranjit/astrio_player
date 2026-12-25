# Astrio Player: UI/UX design

Netflix-style element placement, built around what Astrio Player 0.1.0 already does.

**Tags used below**
- **[Ready]** the behavior exists and only needs a new layout
- **[New]** needs new code, an API or a plugin

## 1. Principles

1. The video comes first. Controls are an overlay that appears on demand.
2. Fixed positions: top for leaving, bottom for controlling, center for state.
3. No control jumps around between states. Unavailable options stay visible and explain why.
4. The design uses its own colors, icons and name, not Netflix branding.

## 2. Visual tokens

| Token | Value | Use |
|---|---|---|
| `bg` | `#000000` | Player and letterbox |
| `scrimTop` | black 70% → 0%, 120 px | Behind the header |
| `scrimBottom` | black 85% → 0%, 180 px | Behind the footer |
| `surface` | `#181818` at 96% | Menus and panels |
| `textPrimary` | `#FFFFFF` | Titles, icons |
| `textSecondary` | `#B3B3B3` | Subtitle, time, hints |
| `accent` | `#E5484D` (override with `accentColor`) | Progress, selection, scrubber dot |
| `trackBuffered` | white 45% | Buffered range |
| `trackEmpty` | white 25% | Remaining range |

**Type** (system font): title 18/600, episode line 14/400, menu heading 16/700, menu item 14/400, time 13/500 with tabular figures.

**Spacing:** 4 px grid. Edge padding is 32 px on desktop and 16 px on mobile, plus safe-area insets. Icons are 32 px on desktop and 28 px on mobile, always in a hit area of at least 48 px.

## 3. Desktop and web layout (width ≥ 900 px)

```text
┌──────────────────────────────────────────────────────────────────┐
│ ←  Back                                                     ⚙    │
│                                                                  │
│                                                                  │
│                        (video, no controls)                      │
│                                                                  │
│                       subtitles sit here                         │
│                                                                  │
│ ━━━━━━━━━━━━━━●┅┅┅┅┅┅┅┅──────────────────────────────    38:12   │
│ ▶   ⟲10   ⟳10   🔊      Title  Episode 1      💬   1×   ▣   ⛶  │
└──────────────────────────────────────────────────────────────────┘
```

| Zone | Element (left to right) | Status |
|---|---|---|
| Top left | Back (`onBack`, `showBackButton`) | [Ready] |
| Top right | Settings: quality, fill/fit, lock, change URL (`showUrlSettings`) | [Ready] |
| Scrubber row | Full-width seek bar, remaining time at the right | Bar [Ready], remaining time [New] |
| Bottom left | Play/pause, back 10 s, forward 10 s, mute | [Ready] |
| Bottom left | Volume slider on hover over mute | [New] (today volume is only 0 or 100) |
| Bottom center | `title` and `subtitle`, one line, ellipsis | [Ready] |
| Bottom right | Audio & subtitles, speed, quality, fullscreen | [Ready] |
| Bottom right | Next episode, episode list | [New] (needs playlist data) |

The ▣ in the wireframe is quality. Fullscreen is always the far-right item.

## 4. Mobile landscape layout

```text
┌────────────────────────────────────────────────┐
│ ←              Title · Episode 1            ⚙  │
│                                                │
│ ☀            ⟲10        ▶        ⟳10           │
│ │                                              │
│                                                │
│ ━━━━━━━●┅┅┅┅┅───────────────────────    38:12  │
│   1× Speed    🔒 Lock    💬 Audio & subtitles  │
└────────────────────────────────────────────────┘
```

- Center transport: play/pause is 64 px, skip buttons are 48 px, spaced 72 px apart. [Ready]
- Bottom actions are icon plus label, evenly spaced. [Ready]
- Left-edge brightness slider. [New] (needs a brightness plugin; omit until then)
- Next episode joins the bottom row when playlist data exists. [New]

## 5. Small and portrait layouts

These keep the thresholds the player already uses (logical pixels).

| Condition | Change |
|---|---|
| Width < 900 | Title moves to the header, between Back and Settings |
| Width < 720 (860 with large text) | Quality moves into Settings |
| Width < 600 | Transport moves to the center of the video |
| Width < 360 | Captions button moves into Settings |
| Height < 220 (258 with large text) | No center transport; play/pause stays in the footer |
| Height < 154 | Header hidden; Back moves into Settings |
| Height < 112 | Seek bar hidden |

## 6. Seek bar

| State | Appearance |
|---|---|
| Resting | 4 px track, 12 px dot |
| Hover or drag | 6 px track, 18 px dot |
| Preview | 160×90 thumbnail above the pointer, time below it, clamped to the screen edges |
| No thumbnail cue | Time only |
| Live | Red dot and `Live` label replace remaining time; bar shown only if there is a seek window |

Drag shows a preview and releasing commits the seek. Tap or click seeks directly. The touch area stays 48 px tall. Thumbnails come from `vttUri` and `spriteUri`. [Ready]

Tapping the time switches between remaining and elapsed / total. [New]

## 7. Menus

**Audio & subtitles** is one panel with two columns, as on Netflix. It replaces the two separate pickers. [New layout, ready data]

```text
┌──────────────────────────────┐
│ Audio            Subtitles   │
│ ✓ Auto           ✓ Off       │
│   English 5.1      English   │
│   Hindi Stereo     Hindi     │
└──────────────────────────────┘
```

- Desktop: the panel opens above its button, up to 480 px wide, and scrolls inside.
- Mobile: full-screen dark sheet with a close button. Columns stay side by side in landscape and stack in portrait.
- **Speed:** a horizontal row of five stops: 0.5×, 1×, 1.25×, 1.5×, 2×.
- **Quality:** Auto first, then highest to lowest. Keep the `(preferred)` label where the engine only takes a preference.
- **Unsupported options:** show `Unavailable` (or `Auto` for quality) and a short notice on tap.
- On native Android and iOS, the audio list has no Auto item because the engine cannot reset to it.

## 8. Screen states

| State | What the viewer sees | Actions |
|---|---|---|
| Opening | Black screen, centered spinner, title | Back |
| Buffering, controls visible | Spinner in the play button | All |
| Buffering, controls hidden or locked | Centered spinner | Reveal controls |
| Quality switch | Last frame held; spinner (after 400 ms for automatic switches) | All |
| Paused | Controls stay visible | All |
| Failed | **Playback unavailable** and one line of help | Retry, Back |
| No source or bad URL | Empty panel | Change URL (only if enabled) |
| Locked | Only an unlock button, bottom center, shown on tap | Unlock |
| Finished | Replay button in the center [New] | Replay, Back |

## 9. Interaction

**Show and hide:** controls start visible and hide after 4 s of playback. They stay while paused, dragging, or using keyboard focus. Fade in 150 ms, fade out 300 ms. The desktop cursor hides with them.

| Input | Result |
|---|---|
| Mouse move | Show controls |
| Click video | Play/pause |
| Double-click video | Fullscreen |
| Tap video (touch) | Show or hide controls |
| Double-tap left / right (mobile) | −10 / +10 s with a 650 ms ripple |
| Left / Right | −5 / +5 s |
| J / L | −10 / +10 s |
| Space or K | Play/pause |
| M, C, F, Esc | Mute, captions, fullscreen, exit fullscreen |

All of these are [Ready].

Subtitles move up by the footer height plus 8 px while controls are visible, then return. [Ready] on the default video surface.

## 10. Accessibility

- Every icon button has a tooltip and a screen-reader label.
- Keyboard focus shows a 2 px white ring. Tab order runs top left to bottom right.
- Selection is marked with a check, not color alone.
- With reduced motion on, remove the ripple and scaling and keep simple fades.
- At large text sizes, controls move into Settings instead of shrinking.

## 11. Flutter widget structure

```text
AstrioPlayer
└── Stack
    ├── VideoSurface
    ├── SubtitleOverlay
    ├── GestureLayer        // tap, double-tap, hover
    ├── StatusLayer         // spinner, error, empty, replay
    └── ControlsOverlay
        ├── TopBar          // back, title (narrow), settings
        ├── CenterTransport // touch and narrow layouts
        └── BottomBar
            ├── SeekBar     // with ThumbnailPreview
            └── ActionRow
```

Keep the controllers and playback adapters unchanged. The [Ready] items are work in the widget layer only.

## 12. Build order

1. **Layout:** top bar, bottom bar, seek bar, center transport, responsive rules.
2. **Menus:** combined audio and subtitles panel, speed row, quality list.
3. **Small additions:** remaining time, volume slider, replay.
4. **Larger features:** episode list, next episode, brightness, skip intro (needs intro timestamps).

## 13. Done when

- [ ] Every current control is reachable at all window sizes above 112 px tall
- [ ] No overflow at 360 px width or with large text
- [ ] Controls never cover subtitles
- [ ] Keyboard-only use works on desktop and web
- [ ] Checked on a real Android phone, an iPhone, one desktop and one browser
