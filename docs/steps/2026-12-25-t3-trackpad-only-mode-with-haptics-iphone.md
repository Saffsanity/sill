**Trackpad Only gains an optional Bluetooth input trial (2026-12-25, issue #2).**

USB was noticeably smoother than Wi-Fi on the iPhone Duo. Mac-to-gateway round trips in a 130-packet sample
had a 3.8 ms median, 71.2 ms p95, and 92.6 ms maximum with every reply received. The Bluetooth trial compares
pointer timing on the same hardware while reusing the normal Trackpad Only surface and Mac input injector.

Enter Trackpad Only on a paired local session and tap **Try Bluetooth**. Allow Bluetooth on the devices if
asked. **Bluetooth On** means the Mac accepted the first authenticated Bluetooth write. Try movement, left
and right clicks, dragging, and scrolling. Tap **Bluetooth On** to return to the ordinary connection. Compare
continuous strokes over Wi-Fi, Bluetooth, and USB, and verify that leaving the trial during a drag releases
the button. The Mac logs `in.bluetooth` alongside the ordinary input counters so the comparison can be checked.

The paired local session authorizes the Bluetooth attempt and stays connected for session controls. The Mac
advertises a service that is specific to the attempt, and sends a fresh encryption key on that paired
connection. Bluetooth carries pointer moves, button edges and scroll events. A cumulative position recovers a
missed move and sequence checks reject replays. Button and scroll edges wait for acknowledgement. The trial
ends on lock, disconnect, an input stall or leaving the foreground, releasing its held buttons and scroll
gesture.

Verified before hardware comparison: 79 Bluetooth transport checks, 35 Trackpad Only pointer checks,
protocol and compatibility checks, the Mac trust suite, and all 13 repository rules. Both signed builds
were installed and launched. The automated transport check exercises wire encoding and ordering without
a radio. Test the Bluetooth connection and pointer timing on the physical devices before drawing a latency
conclusion.

The wired test also exposed an initial cursor jump (issue #3). The Trackpad Only recognizer counted the
entire movement from touch-down once the finger cleared the two-point threshold that protects a tap.
It now sends the part beyond the threshold on the first move. Subsequent motion uses the same deltas and
speed as before. The pointer suite covers small, straight, and diagonal first movements.
Core Haptics engine creation and startup also moved off the touch callback. While it warms up, a click uses
the UIKit feedback generator so touch handling can continue.

The first hardware trial confirmed Bluetooth input. During steady strokes the Mac handled about 60–66
pointer events per second, with about 30 gaps over 25 ms each second. Sill now requests Core Bluetooth's
low-latency mode once the paired device authenticates. Compare delivery on the Duo again before deciding
whether this transport is useful.

**Bluetooth role swap, reverted (2026-12-25).** Moving the peripheral role to the iPhone made the Mac the
central and connected, but the Mac log showed the updates arriving in about 50 ms batches (6–11 gaps over 50 ms
each second) instead of 25–30 ms, so the cursor lagged and stepped. iOS lets its peripheral ask for a short
interval, but a Mac central has no matching preference and the link stayed slower; the Mac is peripheral again
and the iPhone central, the arrangement that had roughly 30 ms batches. A 16 ms send-pacing experiment in the
client was also removed: with the link slower than 60 Hz it did not shorten the queue and only lowered the
event rate. The remaining BLE cadence (roughly 15–30 ms per batch) is the Core Bluetooth limit for a non-HID
app; USB remains the smooth transport.

**First-stroke jump (2026-12-25).** Console traces of the Duo's strokes showed the tracker's first sample after
touch-down is often 8–10 pt when the finger moves fast. Subtracting only the 2 pt tap slop from that sample still
sent 6–8 pt in one frame, which still showed as a jump. In Trackpad Only the first sample past the slop is
now the stroke's anchor and moves nothing; motion starts from the next sample. Pointer and Duo layout checks
pass (35 and 115 checks) and the iOS build is installed.

**Mac Tracking Speed, selection fix, Press to Click (2026-12-25).** The Mac host now sends its main display width in
points (`HostSettingsState.pointerDisplayWidth`, additive optional). Trackpad Only has an off-by-default **Mac
Tracking Speed** toggle (`TrackpadMacTracking`, `Sill.trackpadMacTracking`): slow fingers move the pointer about
0.82 Mac points per phone point (physical 1:1) and faster strokes accelerate smoothly towards 10×
(`factor = 1 + 9v²/(v²+1)`, v in phone points/ms; the first 4× version felt flat on the Duo), with the
Trackpad Speed slider as a multiplier (1.0× = Mac speed). The long-press "hold, then drag" recogniser now has
`allowableMovement = 2`, so small slow cursor adjustments cancel the hold instead of starting a selection.
**Press to Click** (`TrackpadPressClick`, `Sill.trackpadPressClick`, off by default, later removed below) clicked
when `UITouch.majorRadius` stayed above the resting radius + max(1.5 pt, 12%) for two samples; the tap recogniser
was suppressed when it fired. Pure checks passed (pointer-presence 479, trackpad-pointer 35, trackpad-only-duo 115).

**Press to Click calibrated on the Duo and removed (2026-12-25).** With the option enabled and one DEBUG line per
stroke logged to the device console, the Duo reported `UITouch.majorRadius` as only two discrete values, 11.34 pt
and 22.68 pt, with `majorRadiusTolerance` always 5.67 pt. Many strokes began at 22.68 pt (no higher value to press
into), full-second stationary firm presses stayed at whichever value they began with, and light taps/drags also
flipped 11.34 → 22.68, so the transition could not be used as a press. The other public touch properties gave
nothing: `force` and `maximumPossibleForce` always 0.00, `altitudeAngle` always 1.57, `azimuthAngle` and
`rollAngle` 0.00, `estimatedProperties` 0. A raw CoreMotion probe (100 Hz accelerometer + gyroscope, DEBUG only)
also showed no press signal on a table: peak change during a full-second firm press was 0.0071 g and 0.0377 rad/s,
the same range as a light touch, while incidental taps/drags were 0.08–0.24. Press to Click was therefore removed
from the branch: toggle, `TrackpadPressClick`, DEBUG logging/probe and pure checks. Pointer checks pass
(pointer-presence 478), and the cleaned iOS build is installed and launched on the Duo.

**Laptop pose widget deck (2026-12-25, widget layout thread).** The laptop-pose top buttons were
too small; they became a 5-wide × 3-high grid sized for future widgets (Spotify, media player,
vertical/horizontal sliders). `TrackpadOnlyLayout` now defines `laptopDeckColumns = 5`,
`laptopDeckRows = 3`, `laptopDeckSpacing = 8` and `shortcutDeckCell` (each cell divides the
`shortcutDeck` rect). The deck view renders shortcut buttons one per cell (icon above label, full cell
tappable, rounded card), up to 15 with any extras scrolling; empty cells are left blank until widgets
fill them. `trackpad-only-duo` passes 121 checks (grid fills the deck with and without the key row);
iOS build installed and launched on the Duo.

**Double-tap-and-drag in Trackpad Only (2026-12-25).** The 0.45 s hold-then-drag recogniser is disabled in
Trackpad Only. Instead, a second tap landing within 0.45 s of a tap holds the left button down from touch-down:
moving drags, lifting releases, and a second tap that lifts in place is the second click of a double-click (the
tap recogniser is suppressed for that stroke so no extra click goes out). Launched and installed on the Duo.

**Laptop widget layout editor (2026-12-25, same thread).** On the iPhone Duo alone, Settings →
Touch and Trackpad now has a "Laptop Widget Layout" row (hidden on every other device) opening a
dedicated page over the Settings pane. `LaptopWidgetLayout` (pure, in `TrackpadOnlyLayout.swift`)
stores a fixed 5 × 3 grid of optional widget IDs in this phone's `UserDefaults`
(`Sill.trackpadLaptopWidgets`), so each phone keeps its own layout; until edited (or after Reset) the
grid falls back to the Mac's Trackpad Shortcuts selection. The page shows a live scaled preview of
the whole laptop-pose screen (header, 5 × 3 deck, key row, hinge taskbar, trackpad) above an
editable 5 × 3 grid: tap a widget then a cell to move/swap, drag between cells, add from all 16
shortcut entries (duplicates/dead cells blocked), remove selected, Reset to Mac Shortcuts. Layout
splits around the Duo's fold (laptop pages, book columns, single column elsewhere) and applies only
to Trackpad Only in laptop pose. `trackpad-only-duo` 138 checks, `settings-menus` 442,
`settings-look` 755, `settings-pane` 489 plus full-screen/hdr/text-field-keyboard/thumbnail-hold/tour
checks pass; iOS build installed and launched on the Duo.

**Resizable widgets, volume slider and Spotify bar (2026-12-25, same thread).** `LaptopWidgetLayout`
now stores widgets with position and span (`LaptopWidget(kind, column, row, width, height)`) on the
5 × 3 grid; the old 15-slot `[String?]` JSON migrates in place to 1 × 1 widgets. The editor selects
by tap, moves by drag or tap-to-cell (equal-size swap), resizes by dragging the selected corner
handle (overlap refused with a hint), and the catalog adds Volume (default 1 × 1, vertical when
taller than wide) and Spotify (default 3 × 1, shrinking to 2 × 1 / 1 × 1 when no 3-cell run is
free). The Spotify widget adapts to its rectangle: 1 × 1 is the album cover (tap play/pause), 2 × 1
cover + track/artist, 3 × 1 adds previous / play-pause / next; taller cells stack.

Kind 67 (`Widgets.swift`, `WindowList.widgets` / `Hello.widgets` 1, both directions, gated,
refused and hidden while the Mac is locked) carries `WidgetCommand` (subscribe, volume 0...1,
mute, Spotify playPause/next/previous) to the host and `WidgetState` (volume, mute, Spotify
status/track/artist/album/artwork URL) back only to subscribed devices whose hello said they read
it. `Sources/SillHost/WidgetHub.swift` reads/sets default output volume with CoreAudio and queries
Spotify desktop via `/usr/bin/osascript` (2.5 s timeout; notInstalled/notRunning/permissionDenied/
unavailable shown in the widget) on `sill.widgets.spotify`; volume and polling run only while a
device is subscribed (§ tracker, 1 s). `TrackpadOnlyScreen` subscribes only while laptop pose shows
a volume or Spotify widget. Tests: `trackpad-only-duo` 158, `protocol`, `compatibility` 539,
`mac-trust` 96610, `lock-policy` 1846, `device-gate`, `settings-menus` 442, `settings-look` 755,
`repo-rules` 13/13 pass; Mac app rebuilt/installed and iOS installed/launched on the Duo.

**Widget polish (2026-12-25, same thread).** Spotify stretches its content across the whole
rectangle (cover grows with height, track/artist fills, 3+ wide puts large transport controls on the
right; 2 × 1 stacks compact ones), and its previous / play-pause / next buttons are now large touch
targets (up to 58 pt tall, play pill wider, bold icons; bounded by the card's width). Volume is one
big drag surface (relative drag anywhere, no separate mute button). Drag/resize measure in a named
grid coordinate space and disable scrolling while active, fixing the jitter; the resize handle is a
thick blue corner grip, selected widgets get a red × to remove, and the editor header uses the same
page margin as its content. iOS build installed and launched on the Duo; `trackpad-only-duo` 158.

**Editor margins and corner fixes (2026-12-25, same thread).** The editor's header now keeps the
column + 4 pt header inset and its content the 14 pt row inset of the other Settings pages (text
lines up). The resize grip was anchored after `.position`, so SwiftUI placed it at the whole grid's
bottom-right (and the red × at the grid's top-right) instead of each selected widget's corner; both
overlays now attach before `.position`. The red × is gone: tapping the selected widget again
deselects and removes it (header Remove link and VoiceOver action remain), and a visible "Reset to
Mac Shortcuts" button was added at the foot of the editor. iOS built, installed and launched on the
Duo.

**Blue corner flush with widget edge (2026-12-25, same thread).** The selected widget's resize
grip is now the card's own 18 pt rounded corner stroked 8 pt thick in accent and masked to the
bottom-right 48 × 48 pt, so it follows the exact corner radius and half extends outside the widget
edge; a 52 × 52 pt transparent hit area stays anchored to that corner. Tapping the selected widget
again still deselects and removes it. iOS built, installed and launched on the Duo.

**Review fixes, the Mac's side and the wire (2026-12-27).** A review of the branch before its pull request; what
changed, beside the device's own parts:

- A movement is a fraction of the *main* display's width on every display (`TrackpadPointer`, `mainWidth`), the width
  the device is told: on a wider display beside it the pointer ran faster than Mac Tracking Speed reckoned.
- `TrackpadSessions.swift` (pure, check `trackpad-sessions`): a trackpad-only device is told apart before its arrival
  is handled, so it never counts as a viewer for a moment (`SessionCounts`); the window list is polled for it (its
  taskbar) while thumbnails, capture and displays go by the viewers alone. A button's down after its device moved the
  pointer is a first click, so a tap and a drag near it is no double click (`ClickCount`). A connection that ends, or
  that another one of the same device takes over from (`takenOver`), lets go of its buttons and scroll at once: a drag is
  cut by a move to another link, and no button stays down. It waited 1.5 s for the device first, and a second review found
  the button stuck then: a pad that reconnects has no finger down.
- A held key repeats for a trackpad-only device with nothing streaming (`KeyRepeat.landing`).
- Kind 65 gained `resting`: a trackpad whose person is in another app gets no ticks. What a connection already said
  starts from its hello (`DeviceTakes.saidByHello`), so a mode turned off while connecting is told.
- Bluetooth: while the trial connects, the input stays on the normal connection; Bluetooth owns it only once active,
  and a trial that never became active cuts no drag.
  Which writes the Mac takes is a pure rule now (`TrackpadBluetooth.Gate`).
- Widgets: no 1 Hz look and no `osascript` a second. CoreAudio's listeners and Spotify's own notification
  (`SpotifyNews`, check `widgets`) say what changed, only for the kinds a device shows (`kinds` in kind 67's
  subscribe); the script is guarded so it never launches Spotify,
  and its answer dropped when Spotify said something newer meanwhile (`SpotifyAsk`). Signed builds carry
  `com.apple.security.automation.apple-events` and `NSAppleEventsUsageDescription`; without them macOS refused the
  Spotify widget without asking. A release without a profile signs with `Packaging/SillAutomation.entitlements`.
- The taskbar's window comes forward through Accessibility, not Launch Services; the Dictation shortcut asks the front
  app's Edit menu off the main actor, for 0.6 s at most, else presses the key.

The hang of about 100 ms once a second is not explained. The likeliest causes on the Mac were the script each second and
the brief viewer count, both gone. To tell the rest apart, compare in the Mac's log line each second, during one long
stroke over Wi-Fi: `net.inGap>50ms` and `net.inGap>100ms` (the network queue) with `in.gap>50ms` and `in.gap>100ms` (the main
actor). Gaps in both came over the radio (AWDL takes it off its channel, 2026-09-22-trackpad-stutter.md); gaps only in
`in.gap` are the main actor's, and MainWatch names what holds it longer.

**Review fixes, the device's side (2026-12-27).**

- `TrackpadStroke.swift` (pure, check `trackpad-stroke`): the finger that lands soon after a tap is a candidate only; the
  button goes down once it is 8 pt from where it landed, so a scroll or right click begun soon after a tap drags nothing,
  and a second tap that drifts is still a double click. Only the dragging finger's lift lets go.
- The edge band is decided once, where every recognizer sees it: a finger that lands there counts nowhere. The rule for
  large touches is gone (it never fired on the Duo).
- `TrackpadMotion.swift`: moves are timed by the touch's own clock, smoothing goes by elapsed time, and only a stroke's
  start ramps in.
- One `TrackpadHaptics` for the app; input goes out before the haptic plays.
- `StreamInputWiring` (StreamScreen.swift) is shared by both stream screens, so the keyboard, pinch, special keys and
  pairing links work here as in the stream. The key row stands above the software keyboard.
- Switch App holds ⌘ (`SwitcherHold.swift`): the switcher stays open for the pointer, until a click or 5 s without input.
- The widget editor keeps off the fold and works with VoiceOver; its views are in files of their own.
- Each Mac keeps its own last choice of picture or trackpad.
