# iPhone Duo with the iOS 27.1 SDK — the plan

2026-10-08. Branch `duo-layout` (worktree `/Users/noah/Downloads/winstream-duo`) from origin/main at
e6b3265 (PR #46). Line numbers are at e6b3265. This document starts with the probe step's facts,
measured on the iOS 27.1 simulator's iPhone Duo with a scratch probe app and with today's Sill; the
build, review and finish steps add their parts below it.

**Noah's request and approvals (2026-10-08, as the main session relayed them):** research the iOS
27.1 SDK for iPhone Duo, then "use Opus 5.5 Max agents to adapt the app to use this SDK, then use the
simulator with iPhone Duo, make sure it works properly, then take screenshots of all poses", and
"ideally, the merge conflicts from PR #39 don't cause hours of merge jobs". Approved from mockups
(the "Sill on iPhone Duo" design artifact; the files are in the session's scratchpad,
`duo-mock/project/*.dc.html`, one per pose at the Duo's point sizes):

- **(a) Book pose** (the inner display sideways, half-folded, the fold down the middle): one stream
  across the fold, the picture crossing the curve as scrolling content may; nothing interactive on
  the fold's reserved region: the landscape bar's right group goes to its compact button width so
  Menus clears the band, and no thumbnail or button sits on it.
- **(b1) Laptop pose** (the inner display upright, half-folded): today's inner-portrait layout, the
  picture above the fold and the window bar, the key row and the trackpad below it, split at the
  fold's real frame from the SDK instead of at half the height.
- **(b2) Open flat, upright:** nothing pins the split; the picture pane takes the room at the
  streamed window's own aspect (16:10 until Aa) and the trackpad grows into the slack.
- **(c1) Closed, upright** (the cover display, compact width): the phone arrangement as on an
  iPhone, narrower by the strip the status bar and the camera take (the safe areas).
- **(c2) Closed, on its side:** the compact landscape layout.
- Open flat, sideways: today's landscape layout. Nothing else about Sill changes, and nothing on the
  wire (the compatibility floor in CLAUDE.md stays as it is).
- **(d)** TestFlight 0.5.1 waits until the iPhone Duo is in the wild (Oct 23+); nothing is uploaded.

## Facts

Measured 2026-10-08 (04:10–05:05 and 11:00–11:10) on this Mac (macOS 27.0, Apple M2 Pro) with Xcode
27.1 RC (27A9275), iOS Simulator SDK 27.1, the iOS 27.1 simulator runtime (24A94232), on a private
simulator "Sill duo" (1265B8BD-F5C7-44CA-86D2-1FB06B84B487) made from
`com.apple.CoreSimulator.SimDeviceType.iPhone-Duo`. The probe app (`DuoProbe`, scratch: a SwiftUI app
built with swiftc, deployment target 17.0, SDK 27.1, Info.plist keys as Sill's) printed what its
window sees on every change; durable copy in `/Users/noah/Downloads/sill-handoff/duo/probe/`
(DuoProbe.swift, build.sh, and the run logs quoted here).

### The device type

- `/Library/Developer/CoreSimulator/Profiles/DeviceTypes/iPhone Duo.simdevicetype`: product class
  V68, model iPhone19,4 (A3447), idiom phone, `IsLargeFormatPhone`, `DeviceCornerRadius` 59,
  `DeviceSupportsEnhancedMultitasking` false, Dynamic Island, runtime 27.1 or later only (made and
  paired by default from 27.1). The first boot reported "Data Migration Failed" and booted anyway.
- Two integrated displays: **LCD** ("primary", screen ID 1), the cover: 1398×2034 px at 3x =
  **466×678 pt**, 460 ppi, P3, corner radii 8 on the left and 59 on the right; **LCD-1**
  ("primary-1", screen ID 3), the inner: 2007×2853 px at 3x = **669×951 pt**, 460 ppi, sRGB, corner
  radius 55, native orientation 270 (it is sideways when the device is held upright). Both 60 Hz in
  the simulator. App Store Connect's iPhone Duo screenshot sizes are these: 1398×2034 / 2034×1398 and
  2007×2853 / 2853×2007 px.
- Device Hub (`/Applications/Xcode.app/Contents/Applications/DeviceHub.app`) replaces Simulator.app;
  its device view (`SharedFrameworks/DeviceKit.framework/…/CoreDevicePopDeviceKitExtension`) has the
  hinge slider ("closed", "partiallyOpen", "openFlat") and the orientation picker.

### What an app sees, pose by pose

One window scene; folding and unfolding move it to the other display (`windowScene.screen` changes,
the scene stays). Size classes: the inner display regular/regular both ways; the cover
compact/regular upright, compact/compact on its side. Screen scale 3 everywhere;
`maximumFramesPerSecond` 60 on both displays in the simulator. `UIDevice.userInterfaceIdiom` is
`.phone`. The device's orientation maps onto the inner display a quarter turn round: device portrait
→ inner landscapeLeft (book), device landscapeLeft → inner portrait (laptop), device landscapeRight →
inner **portraitUpsideDown** (Sill's Info.plist does not list it for iPhone: the inner display
ignores UISupportedInterfaceOrientations), device upside down → inner landscapeRight. On the cover:
device portrait → portrait, landscapeLeft → landscapeRight, landscapeRight → landscapeLeft.

With the status bar showing (today's Sill, below), window coordinates:

| pose (duorig) | hinge (onHingeChange) | interface | window | safe area | fold (`.division`) | occlusions, active | inactive |
|---|---|---|---|---|---|---|---|
| book | partiallyOpen 90.0° | landscapeLeft | 951×669 | right 84, bottom 34 | x 455.5, y 0, 40×669, margins left 20, right 20, active | status box (867, 0, 84×120) | camera (677.3, 21, 58×37) |
| laptop | partiallyOpen 90.0° | portrait | 669×951 | top 82, bottom 34 | x 0, y 455.5, 669×40, margins top 20, bottom 20, active | status box (535, 0, 134×82) | camera (21, 215.7, 37×58) |
| flat-landscape | fullyOpen 180.0° | landscapeLeft | 951×669 | right 84, bottom 34 | the same frame, inactive | status box (867, 0, 84×120) | camera (677.3, 21, 58×37) |
| flat-portrait | fullyOpen 180.0° | portrait | 669×951 | top 82, bottom 34 | the same frame, inactive | status box (535, 0, 134×82) | camera (21, 215.7, 37×58) |
| closed-upright | closed 0.0° | portrait | 466×678 | right 84, bottom 34 | none | camera (399.7, 29.3, 37×37); box (382, 0, 84×170) | — |
| closed-side | closed 0.0° | landscapeRight | 678×466 | left 84, bottom 34 | none | camera (29.3, 29.3, 37×37); box (0, 0, 84×82) | — |
| (cover, device landscapeRight) | closed 0.0° | landscapeLeft | 678×466 | right 84, bottom 34 | none | camera (611.7, 399.7, 37×37); box (594, 384, 84×82) | — |
| (inner, device landscapeRight) | partiallyOpen | portraitUpsideDown | 669×951 | top 82, bottom 34 | x 0, y 455.5, 669×40 | status box (535, 0, 134×82) | camera (611, 677.3, 37×58) |

With the status bar hidden (`.statusBar(hidden: true)` on the probe's root): the inner display's
strip is gone in every pose: safe area **bottom 34 only** (951×669 or 669×951 usable), no active
occlusion (the under-display camera stays an inactive region). The cover keeps its strip: upright
right 84 and bottom 34, the camera (399.7, 29.3, 37×37) and a box (382, 0, 84×82); on its side left 84
and bottom 34, the camera (29.3, 29.3, 37×37) and a box (0, 0, 84×82).

**The real iPhone Duo, iOS 27.3 (2026-12-20, docs/steps/2026-12-20-duo-real.md; DEBUG's `duo: cover:` lines):**
a view gets only the reserved regions inside its own frame. The stream screen, inside the safe area, read no
occlusion at all on the cover in either pose while the controls showed; a view over the whole window (the
camera's style, Full Screen) read them. Upright the box is (384, 0, 82×84), the lens's square: the pill iOS draws
over the column (the location arrow, the clock, Wi-Fi, to about 163 pt) is not reported. On its side the camera
(29.3, 29.3, 37×37) and its box (0, 0, 84×82), as on the simulator. Sill reads the occlusions once over the whole
window, and keeps the pill from the lens's rectangle (CameraCorner.kept).

iOS's microphone dot shows with the status bar hidden (Noah's Duo, iOS 27.3, 2026-12-23, his four screenshots with the bar hidden
in every pose): on the cover inside the camera's island, upright above the clock and sideways in the disc; on the inner display a
6 pt dot in an 11 pt black disc at the top right, centred at (924.5, 26) sideways, over the corner of the Settings button, and
at (643, 26) upright, over the picture's corner. Nothing else of iOS's shows, and nothing of Sill's moves. With the bar shown (tried
the same night, PR #618 before c18f80373) iOS also drew its clock, Wi-Fi and a wide camera pill over the bar, and the cover sideways lost a
sixth of the picture to a black band.

The camera's green dot, from his twelve further screenshots of that night (the bar hidden, with the controls and in Full Screen):
- The inner display's own front camera in use: a black pill at that camera with the dot in it, (658.6, 22.4, 62×39.5) sideways, (22.4, 230.4,
  39.5×62) upright, exactly the region iOS reports there. The back camera: the small dot at the top right, as the microphone's.
- The cover, any camera or the microphone: the camera's cut-out grown downwards, 35 pt wide, from the lens to 87.4 pt, both ways
  up. iOS does not report it (the lens's region stays 37×37). In Full Screen, and sideways under the bar, it hangs over the picture;
  upright with the controls it lies in the camera's column, beside the picture.
What makes way: the bar sideways for the pill (`BarParting`: 12 pt, the bar's own gap, on each side of it), the cover's picture for the disc (`CameraCorner.disc`), nothing else
(`SystemDots`).

### The fold (reserved regions)

- One `.division` region on the inner display: 40 pt wide, centred on the crease at 475.5 (the
  middle of 951): its frame includes 20 pt margins each side of a zero-width line. Active only while
  `partiallyOpen` (90° and 174° alike); `fullyOpen` reports it inactive (only with
  `.includeInactive`); closed, the cover has none, even with `.includeInactive`.
- `GeometryProxy.reservedRegions` gives the same frames as UIKit's `UIView.reservedRegions` on the
  window, **in the proxy's own coordinate space and not clipped to it**: a reader inside the safe
  area (laptop, top inset 82, at global y 82) got the fold at y 373.5 (455.5 − 82), and a 635 pt tall
  reader in book pose got a 669 pt tall region.
- Occlusions: the status bar's box while it shows, and the camera; an inner-display camera is
  reported inactive (it occludes nothing while the camera is off).

### The hinge

- `onHingeChange` calls back once at launch, from `hinge: nil` to the current state ("old nil (no
  hinge) -> new closed 0.0°"), then on every change, several times with the same value while it
  settles (ten calls in 0.4 s at 118.3°).
- The angle an app reads is quantised: posted 90 → 90.0°, 120 → 118.3°, 150 → 146.7°, 175 → 170.3°,
  179 → 174.1°, 30 → 33.3°; the HID event itself carries the angle posted (120.000000).
- Status: 0 → closed; 90 to 179 → partiallyOpen; 180 → fullyOpen. Hysteresis from closed: a jump to
  90 or 180 opens, a jump to 30 stays closed, and steps of 5 to 15° every 4 s stayed `closed` up to
  165.6° and opened at 170.3°. Closing from open: `partiallyOpen` down to 23.9° (posted 20),
  `closed` at 14.4° (posted 10).
- The app moves to the inner display when the status leaves `closed` and to the cover when it
  returns to `closed`. Closing with only the Home Screen in front puts the simulated device to sleep
  (the cover's backlight off: SpringBoard "screen is off; Backlight mode: 1"); opening wakes it.
  Closing with an app in front keeps the app, on the cover.

### Rotation

- `requestGeometryUpdate` (Sill's DEBUG `-SillOrientation`): **refused on the inner display**,
  UISceneErrorDomain 101, "The current windowing mode does not allow for programmatic changes to
  interface orientation."; **honoured on the cover** (portrait → landscapeRight in 0.3 s).
- `xcrun devicectl device orientation set --device <UDID> landscapeLeft` answers "New Device
  Orientation: landscapeLeft" and changes nothing: SpringBoard takes a Duo's orientation from
  CoreMotion's MagicPose (per display: "deviceOrientationForCover", "deviceOrientationForInner").
  Device Hub's orientation picker (duorig `orient`) rotates both displays.

### SDK tiers

An app linked against the 27.0 SDK (the probe re-stamped with `vtool -set-build-version iossim 17.0
27.0`, as TestFlight 0.5 (3), built with Xcode 27.0, is) runs in a compatibility window: on the inner
display **871×669, sideways only** (device landscapeLeft left it sideways: no laptop pose), safe area
left 34, bottom 20, right 34, the status strip outside it; on the cover **386×678**, safe area bottom
34; no reserved region of either kind, no division even half-folded. Linked against 27.1 the window is
the whole display (951×669, 669×951, 466×678, 678×466) with the strips as safe areas.

### The APIs, as the 27.1 SDK declares them

- SwiftUICore: `@available(anyAppleOS 27.1, *) struct ReservedRegion: Hashable, Identifiable, Sendable`
  with `id: ID`, `kind: Kind`, `frame: CGRect`, `margins: EdgeInsets`, `isActive: Bool`;
  `Kind.occlusion`, `Kind.division`; `QueryOptions.includeInactive` (an `OptionSet` of `Int`);
  `GeometryProxy.reservedRegions(kind:options:layoutDirectionBehavior:)` (`options` defaults to
  `[]`, `layoutDirectionBehavior` to `.mirrors`) → `[ReservedRegion]`.
- SwiftUICore: `@available(anyAppleOS 27.1, *) struct DeviceHinge: Hashable, Sendable` with
  `status: Status` (`.closed`, `.partiallyOpen`, `.fullyOpen`) and `angle: Angle`;
  `struct DeviceHingeContext: Equatable, Sendable` with `hinge: DeviceHinge?`;
  `View.onHingeChange(isEnabled: Bool = true, _ action: @escaping (DeviceHingeContext,
  DeviceHingeContext) -> Void)`.
- UIKit: `UIView.reservedRegions(kind: UIView.ReservedRegion.Kind, options: …QueryOptions = [])`,
  `UIView.ReservedRegion` (`id`, `kind`, `frame`, `margins: UIEdgeInsets`, `isActive`), kinds
  `.occlusion`, `.division`, option `.includeInactive` (`UIViewReservedRegion.h`, iOS 27.1). The older
  `UIView._boundaryLayoutRegions` is unavailable ("Use reservedRegions(kind:) with .division").
- No hinge API in UIKit, and none in XCTest or `devicectl`.
- All of these are `if #available(iOS 27.1, *)`; the deployment target stays 17.0. With the 27.1 SDK
  the app builds (Debug, simulator) with only the known `StreamClient.swift:3067` capture warning.

### What the facts touch in today's Sill (e6b3265)

- **The status bar shows.** `UIStatusBarHidden` is in Info.plist, but appearance is
  view-controller-based (no `UIViewControllerBasedStatusBarAppearance` key) and only the harness
  hides it (ContentView.swift:424). On the inner display it takes 84 pt at the right sideways and
  82 pt at the top upright; hidden, the inner display is all Sill's but the 34 pt home indicator.
  The mockups drew a 44 pt strip sideways and none upright on the inner display, and 48 pt on the
  cover; the cover's real strip is 84 pt upright (right) and on its side (left or right), status bar
  or not.
- **The book pose's right group.** `BarMetrics.regular` (StreamScreen.swift:882): buttons 66 pt,
  gap 12, padding 22; `.compact`: 64, 12, 14. Five buttons (Menus, Aa, Keyboard, Desktop, Settings)
  are 378 pt regular and 368 compact. On 867 pt (status bar showing) the group starts at 467
  (regular) or 485 (compact), both on the band (455.5–495.5); on 951 pt (hidden) at 551 or 569,
  both clear. Without Menus (four buttons, 300 pt regular) it starts at 545 on 867 pt.
- `DuoLayout.of` (StreamScreen.swift:68) sorts every real size right: book and flat sideways
  867×669 (status bar showing; 951×669 hidden) → `.innerLandscape`; laptop and flat upright 669×869
  (669×951) → `.innerPortrait`; the cover upright 382×678 → `.outerPortrait` (the phone's
  arrangement, idiom phone); on its side 594×466 → `.outerLandscape`. The stream screen's
  GeometryReader keeps the safe area but the bottom (StreamScreen.swift:258).
- The inferred crease, `(height / 2)` of a portrait 600–740 pt wide and under 1100 tall:
  `PortraitStreamScreen.halves` (PortraitStreamScreen.swift:176), `ConnectLayout.topHalf`
  (AddMacCard.swift:19), `TourPolicy.crease` (TourPolicy.swift:341), PairingOverlay (top half,
  PairingOverlay.swift:63) and HostSettingsPanel (lower half, PortraitStreamScreen.swift:201). On the
  Duo upright (669×869 with the status bar) it falls at 434.5–435 local, 516.5–517 in the window, 41
  to 61 pt below the real fold (455.5–495.5); flat, there is no fold at all and the rule still
  splits.
- `StreamClient+Viewport.screenMaximumFPS` (StreamClient+Viewport.swift:75) reads the foreground
  scene's screen: right on the Duo, 60 on both displays here.

## Harness

- **duorig** (`Tests/duorig`, TEST ONLY, private interfaces, simulator only; its README has the
  details): Device Hub's hinge and orientation events, posted from inside the simulator.
  `Tests/duorig/run.sh build`, then `run.sh UDID pose <closed-upright|closed-side|flat-portrait|
  flat-landscape|laptop|book>` and `run.sh UDID shot <pose> FILE.png` (the cover when closed, else
  the inner display). The event, read from Device Hub's code (CoreDevicePopDeviceKitExtension,
  27A9275: the dictionary built at 0x21f9c–0x2205c, `IOCFSerialize(…, 1)` at 0x2c28c,
  `HIDVendorDefined.send(usagePage: 0xff61, usage: 0x5b, version: 0, data:)` at 0x2c620): usage page
  0xFF61, usage 0x5B, version 0, data an IOCFSerialize binary dictionary with `provider`
  "com.apple.Virtualization.VirtualMachines" (the brief had "com.apple.Virtualization"), `source`
  "hinge-slider-control", `type` "range", `value` the degrees (Double, 0…180); the orientation picker
  sends `source` "orientation-picker-control", `type` "enum", `value` portrait, pud, landscape-left,
  landscape-right, faceup or facedown. In the simulator the event becomes a HingeAngle event
  (IOHIDEvent type 44, from CoreMotion's DeviceStateRelay) and a MagicPose; `run.sh UDID watch`
  shows them.
- **The simulator**: `xcrun simctl create "Sill duo" com.apple.CoreSimulator.SimDeviceType.iPhone-Duo
  com.apple.CoreSimulator.SimRuntime.iOS-27-1`, `xcrun simctl bootstatus <UDID> -b` (28 s). Photos:
  `xcrun simctl io <UDID> screenshot --display=primary` (the cover) or `--display=primary-1` (the
  inner); the PNG follows the interface orientation. Never `recordVideo`, never the Claude iOS
  Simulator panel.
- **Sill**: `xcodebuild -project iOSClient/Sill.xcodeproj -scheme Sill -destination 'id=<UDID>'
  -configuration Debug -derivedDataPath <scratch>/duo/DerivedData CODE_SIGN_IDENTITY=- ARCHS=arm64
  build` (15 s warm), `xcrun simctl install <UDID> …/Debug-iphonesimulator/Sill.app`.
- **A test host**: `swift build -c release --product SillHost`, then
  `SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 .build/release/SillHost
  --synthetic` (127.0.0.1 alone, the software encoder; its port from `lsof -nP -iTCP -sTCP:LISTEN -a
  -p <pid>`; it stops at SIGTERM, not always at SIGINT). The app:
  `xcrun simctl launch --console-pty <UDID> me.saffer.sill -SillConnect 127.0.0.1:<port>
  -SillHomeDoor plain -SillServiceType _silltest._tcp` (`-SillServiceType` keeps real Macs off the
  connect screen); `-SillSettings 1` and `-SillTourState fresh -SillTour touch` open the panel and the
  tour. The synthetic host serves no menus: the Menus button needs `SILL_TEST_MENU_PID` and
  `Scripts/menufixture.swift` (Build and run in CLAUDE.md).
- **Privacy of live photos**: the synthetic host's catalogue is this Mac's real windows (thumbnails)
  and the Settings panel and the tour name this Mac ("Noah's MacBook Pro"). Keep live photos private;
  App Store photos come from the harness's mock (`-SillLayout`), which needs the Duo's sizes and a
  stand-in for the fold (the build step).
- **Gotchas**: a process in the simulator cannot open a file under `~/Downloads` (the open blocks in
  dyld), so `run.sh` runs duorig from the simulator's own `data/tmp`; launchd_sim refuses an ad hoc
  signature that claims private entitlements ("Security policy issue"), so duorig's entitlements are
  only in its `__TEXT,__entitlements` section.

The scripts that took the baseline are in `/Users/noah/Downloads/sill-handoff/duo/probe/`
(`baseline.sh`, `baseline-extra.sh`).

## Baseline: today's Sill on the Duo

Main at e6b3265, Debug, SDK 27.1, on "Sill duo" against the synthetic host on 127.0.0.1, the
Desktop's test pattern at 55–60 fps ("client Sill duo (iPhone19,4 simulator): 57 fps, frame age
0/1 ms, rtt 0/1 ms"). Photos in `/Users/noah/Downloads/sill-handoff/duo/baseline/`, named
`<screen>-<pose>.png`: `connect-*` and `stream-*` in all six poses, `settings-*` (the Settings panel)
in all six, `tour-*` (the tour's first card) in laptop, book and flat-portrait; 21 photos at the App
Store sizes. Viewports the app sent: 851×567 (flat-landscape and book), 653×419 (flat-portrait and
laptop), 366×228 (closed-upright), 578×372 (closed-side).

- **Book (a)**: the status bar's strip takes the right 84 pt, so the bar and the picture end at 867.
  The top bar's thumbnails run on through the fold band: the fourth (x ≈ 468–528) sits on 455.5–495.5
  (no Menus button here: the test host serves no menus; on 867 pt a five-button right group would
  start on the band whatever its width, above). The connect screen's column is centred across the
  fold: its words cross it and the footer's Privacy Policy link (x ≈ 439–523) lies on the band. The
  tour's card (253.5–613.5, Skip and Next) spans the fold; the Settings panel's leading edge
  (867 − 22 − 360 = 485) is 10 pt into the band. The picture crossing the fold is as approved.
- **Laptop (b1)**: the status bar's strip takes the top 82 pt. The split is the inferred crease, half
  of 869 (435): the picture pane runs from y 82 to 517 in the window and the picture, 8 pt inside
  it, to 509, so its lowest 53.5 pt lie on and just below the fold (455.5–495.5); the window bar
  starts at about 539, below the band. The connect column, the
  tour's card and the Settings panel keep to their halves of the inferred crease (above it, above it,
  below it), which happen to clear the real band.
- **Flat portrait (b2)**: drawn as the laptop pose (the same photos but for the hinge): the picture
  pinned at half the height, the connect column in the top half, the panel in the lower half,
  though nothing is folded.
- **Flat landscape**: today's landscape layout at 867 pt wide, the status strip at the right. As
  approved, but for the strip.
- **Closed, upright (c1)**: the phone's arrangement at 382 pt wide (the right 84 pt are the camera
  and status strip, the time and Wi-Fi drawn in it), the picture 366×228 (16:10); the trackpad's hint
  wraps to two lines. As approved. (Since 2026-12-20 the rows under the picture reach the screen's
  edge below the camera's and the clock's box: decision 7.)
- **Closed, on its side (c2)**: the compact landscape layout at 594 pt wide (the left 84 pt hold the
  camera). As approved.
- On every screen the status bar shows (the time and Wi-Fi in the strip), which is what makes the
  inner display's strips.

## The build: decisions

Each one a default the approval left open, reversible in a line or two (where is said). Items 1,
3, 6 and 8 were revised at the finish, after the review (below); 9 is the finish's.

1. **The status bar (Noah's pick, 2026-10-09):** the stream screen hides it on the inner display in
   every pose (`DuoPosture.hidesStatusBar(pose)`, applied by `duoStatusBar` in StreamScreen): option
   1 of the three the mock canvas drew side by side (hidden in every pose; hidden upright and shown
   sideways, as the finish had built it; shown in every pose). Shown, it takes 82 pt at the top off
   the picture above the fold upright (373.5 pt there instead of 455.5) and an 84 pt strip at the
   right off the picture sideways (867 pt instead of 951). Hidden sideways, the book pose's bar
   keeps its regular size and its group begins at 551, past the fold (item 3). The connect screen,
   Add a Mac, the pairing screens and every other screen keep it in every pose, as on every iPhone
   and iPad (the connect screen asks about Wi-Fi, and the HIG hides the status bar for full-screen
   media only); the cover keeps its strip either way. The build step had hidden it on every
   inner-display screen while the hinge was open; the review found that past the approved book board
   and took the clock and the Wi-Fi off the connect screen, so the finish kept it sideways until Noah
   chose. To keep it sideways again: `pose == .laptop || pose == .flatPortrait` in
   `DuoPosture.hidesStatusBar`; to keep it everywhere, drop the `.duoStatusBar` line in StreamScreen.
2. **Where the fold is, from the region; whether it is in the way, from the hinge.** Each screen
   reads the `.division` region with `.includeInactive` from its own GeometryReader (in that screen's
   space, clipped to it); the region is in the way exactly while the hinge is partly open, which is
   what iOS reports (the probe) and what redraws the screens (`onHingeChange` into the environment).
   Before iOS 27.1, and on a device whose hinge is nil, the posture is `unknown` and every rule is the
   inferred one, as before (`FoldInfo.inferred`).
3. **(a) The book pose's bar.** At 951 pt (the status bar hidden, item 1) the regular right group
   (five buttons, Menus counted whether it shows or not, so nothing moves when the Mac's menus come
   and go) keeps its size and begins at 551, past the fold (455.5–495.5); the strip ends 12 pt short
   of the fold (100 to 443.5, scrolling), and a spacer holds the fold's band empty
   (`DuoPosture.bookBar`). At 867 pt (the status bar's strip shown, the alternative in item 1) that
   group would begin at 467, on the fold, so there the approved step to the compact width (64 pt),
   then gaps of 7, puts Menus at 497, Aa at 568, Keyboard at 639, Desktop at 710 and Settings at 781
   (the gaps step down to 6 at most), with the strip ending 7 pt short of the fold (93 to 448.5). The
   Settings panel is never wider than the room past the fold (349.5 pt, from 495.5), and the drawer
   stays on the leading page (22–402).
4. **(b1) The laptop pose** splits at the fold's real band in whole points: the picture's pane above
   it (0–455), the window bar, keys and trackpad from 496; the drawer and the Settings panel hang
   from the bar, below the fold. With the software keyboard up (#215, 2026-10-27, below), the key row
   alone between the fold and the keyboard's glass, the window bar hidden until the keyboard goes.
   Open flat and upright too with Use When Open Flat on (Noah, 2026-12-27; `LaptopFlat`, `DuoPosture.asLaptop`).
   With the controls hidden (Full Screen) the hinge does not count (Noah, 2026-12-21: "Laptop mode should only be
   used when it's not in full screen; otherwise, the [state] of the hinge should not matter"): the book and laptop
   poses lay out as open flat, the picture, its room and the Virtual Desktop's size alike (`DuoPosture.forLayout`);
   the controls coming back show as the pose then asks.
5. **(b2) Open flat upright**, the pane takes the picture's own shape across the width (the video's
   pixels: the synthetic Desktop's 1512×948 gives a 653×409 picture, a 16:10 one 653×408) and the
   trackpad the rest; never under 160 pt, always leaving the trackpad 200. While the Mac fits a
   window to the pane (a window with Aa set, or on the virtual display) the pane stays 16:10, so it
   never follows a shape it gave the window (an app's least size would shrink it step by step). The
   split is not animated: an iPad's halves keep exactly what they had.
6. **One page for what you touch**, not only the bar: in the book pose the connect screen's column
   and footer, the pairing overlay and PR #39's link line sit on the leading page; a tour card is
   never wider than the page its targets are on (355.5 pt beside Settings at 867, 439.5 on the
   leading page; revised at the finish) and goes onto that page, against the fold; the window lights
   go onto a page beside the fold, and in the laptop pose below their thumbnail (above it they would
   sit on the fold, the window bar being just under it). Upright the connect column, the pairing
   overlay and the tour's cards stay above the fold (as they kept to the inferred top half before):
   the connect column's scroll view is the room above the fold, so a long list scrolls there, and
   Add a Mac's card goes side by side there, as in any room under 520 pt (revised at the finish);
   open flat they use the whole height. The tour's words on the inner display say "Turn your iPhone
   on its side" for the keys and the trackpad, where an iPhone's say "Hold your iPhone upright".
7. **(c1, c2) The cover** needed nothing: the phone's arrangement at 382×678 and the compact landscape
   bar at 594×466 already sit beside the camera's strip (its safe area). Revised for (c1) on 2026-12-20
   (Noah, with his own iPhone Duo in hand, mockup A of `duo/mock/controls-right-closed-upright.png`): the
   strip's right 84 pt are black from top to bottom, but only its top holds anything, so every row under
   the picture (row 1, the thumbnails, the key row, the trackpad, the drawer) now runs on to the screen's
   edge, with the left edge's margin, below what iOS keeps of the column; the picture stays beside it.
   How far down iOS keeps it is read on the device (`GeometryProxy.reservedRegions(kind: .occlusion)`,
   the lowest bottom in the column: 170 on the simulator with the status bar shown), never written
   down; where nothing can be read, or a row starts above it, that row is as before
   (`PhonePortraitLayout.Column`; docs/steps/2026-12-20-duo-cover-rows.md). Revised for (c2) the same day
   (Noah, "Do 1", the middle panel of `duo/mock/landscape-options-closed-side.png`): the controls stay across
   the top beside the camera; the picture under them, with its letterbox, gestures, drawer and tour light, runs
   on into the camera's column to the screen's edge, with the other edge's margin (its panel 662 pt wide
   instead of 578, the viewport the Mac is told with it), whenever all iOS keeps of the column ends above the
   picture's panel (the box, 82 pt on the simulator, against the panel's top at 86: the bar's 78 and its
   margin; the box's last 4 pt under the bar are left out). Full screen there takes the room under the box to
   the edge (678×384 instead of 594×466). In the other turn the camera and its box are at the bottom trailing
   corner, beside the picture, so that turn stays as before, as does every turn where nothing can be read
   (`CoverSide`, DuoPosture.swift). Revised 2026-12-21 (Noah, his Duo in hand; docs/steps/2026-12-20-duo-real.md,
   "Full Screen by the lens"): with the controls, where the picture reaches into the column its panel is edge to
   edge under the bar (678×388, no margin, square corners, black letterbox; `CoverSide.edgeToEdge`); in Full Screen
   on the cover, either way up, only the lens and 8 pt round it keep the picture out (never the box, the column or
   iOS's pill, which iOS hides in Full Screen) and nothing is drawn round the camera: the picture is the largest of
   its shape under the hole or beside it, at the screen's middle when that clears the hole
   (`CameraCorner.fullScreenPicture`), and the Mac is told 466×603.7 upright, 678×391.7 on its side
   (`CameraCorner.fullScreenSpace`).
8. **The harness**: `-SillLayout 951x669`, `669x951`, `466x678`, `678x466` with the safe areas the
   probe measured, the status bar's strip as this build shows it on that screen (revised at the
   finish: hidden only on the stream screen upright with `-SillHinge half` or `flat`), and
   `-SillHinge closed|half|flat`, a stand-in fold in the fake display's named space; without
   `-SillHinge` the harness knows no hinge, even on the Duo's simulator (a stand-in of none, so the
   simulator's own fold never reaches the fake screen). The first guesses (1000×710 …) work as
   before.
9. **The fold before the hinge's first report** (the finish): `onHingeChange` calls back a frame or
   two after launch on a device, later in the simulator, and until then every screen laid out as if
   no hinge existed (the review: the connect column centred, then 206 pt to the leading page). Now
   the display's `.division` region alone says which display it is and whether it is folded
   (`DuoPosture.hinge(reported:regionActive:)`: active, partly open; inactive, open flat; none,
   unknown, as on every other device), and the hinge's report wins as soon as there is one.

## The build: what changed

New files: `iOSClient/DuoPosture.swift` (the pure model and rules), `iOSClient/DuoPostureReader.swift`
(the hinge, the region, the environment keys `\.duoEnvironment` and `\.duoFold`, `BarMetrics.clearing`,
`PortraitMetrics.controlsHeight`, `StreamClient.duoPaneAspect`), `Tests/checks/duo` (run.sh,
main.swift, mutants.py). Project file: AB01/FB01 and AB02/FB02. Hooks, a few lines each:
`SillApp` (`.readsDuoPosture()`), `StreamScreen` (the posture read once and handed down;
`landscape(…fold:)`, TopBar's `stripWidth`; WindowLightsMenu; DuoLayout's notes), `PortraitStreamScreen`
(`halves`), `AddMacCard` (`ConnectLayout`'s `fold`, `topRoom`, `leadingPage`), `ContentView` (the
connect screen; the harness), `PairingOverlay`, `TourPolicy` and `TourOverlay`. CI and the App Store
build: `.github/actions/select-xcode` (`allow-beta`), `ci.yml` (27.1 with betas; `duo` in the mutants
matrix), `testflight.yml` (a note), `Scripts/release-ios.sh` (Xcode 27.1 or a later 27; the app it
checks must have been built with the iOS 27.1 SDK). Checks extended: `tour` (the Duo's real sizes and
folds), `phone-portrait` (the real cover). Nothing on the wire, nothing in the host.

## The build: results

Verified 2026-10-08 (11:20–13:00) on this Mac, Xcode 27.1 RC (27A9275), the "Sill duo" simulator:

- **Checks**: `duo` 251,723 checks, 54 of 54 mutants caught; `tour` 49,614 checks, 68 of 68 (its
  crease mutant follows the call into DuoPosture, five new ones); `phone-portrait` 165, 31 of 31;
  `Tests/checks/run-all.sh`, all 36 pass (333 s).
- **Builds**: iOS Debug for the Duo simulator, Release for the simulator (generic, arm64) and Debug for
  a generic device (CODE_SIGNING_ALLOWED=NO), each with only the known StreamClient capture warning;
  `swift build -c release`, only the CaptureProbe warning. The built app says DTPlatformVersion 27.1.
- **Live, every pose** (the app against `SillHost --synthetic` on 127.0.0.1 with the software encoder,
  `-SillConnect`, posed by duorig): photos at App Store sizes in
  `/Users/noah/Downloads/sill-handoff/duo/after/` — `stream-*`, `connect-*` and `settings-*` in all
  six poses, `tour-*` (book, laptop, flat-portrait) and `tourbar-*` (book, laptop, flat-portrait and
  the cover both ways). Private: they show this Mac's windows and its name. The console, pose by pose:
  "duo: stream screen: book, the fold x 455.5–495.5 in the way, 951×669" and viewports 935×567 (book
  and flat sideways: the status bar gone, 851×567 before), 653×439 (laptop: the pane above the fold),
  653×409 (flat upright: the picture's shape), 366×228 (the cover), 578×372 (the cover on its side).
  The bar in the book pose: the strip to 443.5, nothing from 455.5 to 551, Aa at 629; the tour's touch
  card at 95.5–455.5 and its bar card at 95.5, tail at 427.5; the Settings panel at 569–929.
- **The harness at the Duo's sizes** (`-SillHinge`, the mock Mac with its menus): photos in
  `/Users/noah/Downloads/sill-handoff/duo/mock/` — the stream, Settings and connect screens in all six
  poses, the tour (book, laptop, flat-portrait, the cover), the bar card, the drawer, the window
  lights (book: on the leading page; laptop: below the thumbnail) and the pairing overlay (book: the
  leading page; laptop: above the fold). With the Mac's menus the book pose's Menus button is at 551.
- **Nothing changes off the Duo**: the harness at 25 earlier cases (the guessed Duo's four sizes with
  the drawer, Settings, connect screens, Add a Mac, the pairing overlay, the tour, the Aa ruler; an
  iPad's 834×1194, 1194×834, 744×1133 and a 700×1000 window; a phone's 440×894 and 402×812),
  photographed on the Duo's simulator with main's build (e6b3265) and this branch's, twice: 24 and
  23 of 25 identical byte for byte, the others apart by Δ1 in 2 to 427 pixels, a different case each
  pass (anti-aliasing), and no harness case knew a hinge (an earlier pass, through a stale
  intermediate build that lacked the harness's override, differed on every portrait case; rebuilt,
  none did).
- **The merge with PR #39** (`remote-away` at c3d06f0): `git merge-tree` finds one conflict, ci.yml's
  mutants matrix line (take both lists: #39's `away-*` and `link-judge`, this branch's `duo`); with
  this document's commit CLAUDE.md's Current step also meets (both add an entry at the top: keep
  both). StreamScreen, PortraitStreamScreen, ContentView, the project file and Tests/checks/README.md
  merge by themselves, and the merged tree's iOS app builds (Debug, simulator) with only the known
  warning.
- **Seen, left**: while the device turns or folds, a frame can pair the new size with the old fold
  (the console shows it once: "laptop, the fold x 455.5–495.5 …"), and the next layout pass has the
  new one; closing, the inner display takes the status bar back for a moment before the window moves
  to the cover.

## The review and the finish

Two reviewers (2026-10-08, after 04de5ff): the layouts on the simulator against main's build, and
the code, checks, CI and docs. PR #39 (away from home) merged into main (05f2bb8) meanwhile; the
finish merged main in first (7bd7c41: ci.yml's mutants matrix, both lists; CLAUDE.md, both entries;
the rest by itself) and fixed on the merge, one commit per theme. Each finding, as verified here:

| finding | verdict | what was done |
|---|---|---|
| Laptop pose: seven Macs or more run the connect list onto the fold | real (main the same, but against decision 6) | the column's scroll view is the room above a reported fold (`DuoPosture.roomAboveFold`; never the inferred crease); Add a Mac side by side there (7db22a3) |
| The tour tells a Duo held like a book to hold it upright | real | "Turn your iPhone on its side for a trackpad and keys", and "On its side, Sill adds keys and a trackpad." on the inner display (`keysOnItsSide`); the cover and every other device as before (8906024) |
| At 867 pt the tour's Settings card goes to the far page | real (the build's own keep-the-status-bar fallback, and every forced launch) | a card is never wider than the page its targets are on (`DuoPosture.pageWidth(for:)`), so it stays beside them: 495.5–851, tail at 813 (8906024) |
| The status bar hidden on every inner-display screen, the connect screen's clock and Wi-Fi included; past the approved book board | real; Noah's call | decision 1 revised: hidden only on the stream screen held upright (as the b1 and b2 boards), kept sideways (as a0 and a1) and on every other screen; the one-line alternatives in decision 1 (5c2188a). Noah then chose option 1 of the three the canvas drew (2026-10-09): hidden on the stream screen in every pose of the inner display, every other screen unchanged |
| Every launch lays out once with the hinge unknown, then jumps | real | decision 9: the fold before the hinge's first report; the connect column is on the leading page from the first frame (5c2188a). Left: with `-SillConnect` at launch (a DEBUG argument) the stream screen's very first layout can still precede both, so one viewport of the inferred split goes out (653×419) before the right one; a session started from the connect screen sends only the right one (653×439, three times, in the laptop pose) |
| An unlabeled button element on the phone row's Menus button (VoiceOver) | real, older than this branch (main the same), not the Duo's | not changed here: a task of its own (Left) |
| Every build moves to the iOS 27.1 SDK, untested off the Duo; folding while Sill is in the background untested | the first for Noah's devices; the second tested here | P9 and P10 below; the background folds verified on the simulator (results) |
| Hiding the status bar goes past the approved book board | the same as the fourth | the same |
| docs/release-checklist.md still says Xcode 27.0 for release-ios.sh, CI and TestFlight | real | its three passages: release-ios.sh's 27.1 floor, CI's two selections, TestFlight from GitHub Actions waiting for a 27.1 that is not a beta |
| The README says Sill is built with Xcode 27, but the iOS app needs 27.1 | real | the README says so (iOS 17 stays the deployment target) |
| CI never ran on the branch, and its build job built the Mac side with a beta toolchain | real (no pull request yet) | CI selects Xcode 27 (not a beta) for the Mac side and 27.1 (beta allowed) only for the iOS build (9e4f36c); select-xcode tried under /bin/bash 3.2 against the xcode-27 image's own layout, then CI run by hand on the branch: green (below) |
| PR #39's link line would cross the book pose's fold (this plan's Left) | done | centred on the leading page in the book pose (e75ea48) |

Also: `SILL_TEST_PATTERN=picture:<path>` (TEST ONLY, c70a04c) makes a synthetic host's Desktop a
still picture, for the photos below (the approved mockups' Weather window).

### The finish: results

Verified 2026-10-08 (14:30–16:10) on this Mac, Xcode 27.1 RC (27A9275), "Sill duo":

- **Checks**: `duo` 252,557 checks and 67 of 67 mutants, 68 of 68 since Noah's status-bar pick (the pose rule for the status bar, the
  fold before the hinge's report, the page per target, the room above the fold, the insets);
  `tour` 51,840 checks and 72 of 72 mutants (the 867 pt book pose and flat landscape, every card
  on its targets' page over the grid, the Duo's words); `Tests/checks/run-all.sh`, all 40 pass
  (5 min 38 s; #39 brought four checks). Each fix commit's state (5c2188a, 7db22a3, 8906024) builds and passes `duo` and `tour`.
- **Builds**: iOS Debug for the Duo simulator, Release for the simulator (generic, arm64: 0.5 (3),
  DTPlatformVersion 27.1, DTSDKName iphonesimulator27.1) and Debug for a generic device
  (CODE_SIGNING_ALLOWED=NO), each with only the known `StreamClient.swift:3430` capture warning;
  `swift build -c release`, no new warning.
- **The six poses, live** (the app against `SillHost --synthetic` on 127.0.0.1, the software
  encoder, the Desktop a still Weather picture): the stream screen, the connect screen and the
  Settings panel in all six poses, the tour's Settings card sideways and its keys card upright,
  photographed at App Store Connect's iPhone Duo sizes. Console, pose by pose: viewports 851×567
  (book and flat sideways: 867 pt, the status bar's strip), 653×439 (laptop), 653×409 (flat upright:
  the picture's 1512×948 shape), 366×228 (the cover upright), 578×372 (on its side).
- **The fixes, seen**: eight Macs in the laptop pose scroll above the fold (nothing below 455.5 but
  the footer); Add a Mac side by side above it; the tour's Settings card at 495.5,88 355.5 wide,
  tail at 813, in the book pose, and its words; the link line on the leading page (44–420 pt); a
  launch in the book pose: the connect column on the leading page from its first frame (the
  console's first line "connect screen: book … 867×635", before the hinge's report); starting a
  session from the connect screen in the laptop pose sends one viewport size (653×439).
- **Fold while away (P10)**: streaming, the Settings app in front, then book, laptop, closed-upright,
  flat-portrait, closed-side and flat-landscape, each while Sill was in the background, then back to
  Sill: each time the layout and the viewport were the new pose's (the hinge's report came for each
  change of the hinge, book to laptop needing none), and the session went on (one connection in the
  host's log).
- **Fold slowly mid-stream**: duorig `sweep` 180→90 (5° every 0.3 s; partly open from 170.3°: the
  book pose), 90→180, 180→120 (still the book pose), 120→0 (the cover), 0→90: the layout followed
  each status change, one connection throughout.
- **CI's Xcode**: select-xcode's script under /bin/bash 3.2 against the xcode-27 image's layout of
  2026-10-06 (from its readme: `Xcode_27.app` 27.0 27A266a, `Xcode_27.1_beta.app` 27.1 27A9269,
  `Xcode_27.2_beta_2.app` 27.2 27B5028f, with their symlinks) and three others (27.1 released, 27.0
  alone, a 27.1 release candidate), for CI's Mac side (27), CI's iOS app (27.1, betas allowed) and
  TestFlight (27, no fallback): 12 of 12 picks as expected (the image: Xcode_27.app for the Mac
  side and TestFlight, Xcode_27.1_beta.app with a notice for the iOS app). Then CI on GitHub, run by
  hand on the branch at 23ca79f (run 37835771799, 13 min, every step green): the Mac side and the
  pure checks on Xcode 27.0 (27A266a), the notice "This runner has no release of Xcode 27.1;
  building with Xcode_27.1_beta.app", and the iOS app built with it (27.1, 27A9269: its SDK has the
  hinge and fold APIs) with only the known warning.
- **Nothing changes off the Duo**: the harness at 46 cases of the sizes it had before (the guessed
  Duo's four with the drawer, Settings, the connect screens, Add a Mac and its typed code, the
  pairing overlay, the tour's steps, the lights, the Aa ruler, eight Macs and the link line; an
  iPad's 834×1194, 1194×834, 744×1133 and a 700×1000 window; a phone's 440×894, 402×812 and 874×402),
  photographed on the Duo's simulator with main's build (05f2bb8) and this branch's: 39 identical
  byte for byte; the 7 others (the held thumbnail's lights twice, the Settings panel at four sizes,
  one tour card) differ from main's build by Δ1–8 in the same box as main's build differs from itself
  when taken again, or are identical taken again.
- **The wire**: `git diff origin/main -- Sources/StreamProtocol` is empty; the host changes only
  `SyntheticCapture` (TEST ONLY, nothing without the variable). The branch contains main (05f2bb8):
  the pull request merges without a conflict.
- **Photos**: `/Users/noah/Downloads/sill-handoff/duo/final/` with its INDEX.md: `live/` (private:
  this Mac's windows and name), `mock/` (shareable), `background/` and `sweep/` (private).

## The software keyboard in the laptop pose (#215, 2026-10-27; finished 2026-11-09)

matt-cahill (#215): in the laptop pose the software keyboard covers the key row, its Keyboard cap
with it, so nothing takes the keyboard down. addhumal's PR #220 put a Keyboard button in the window
bar while the keyboard was up and took the bar's top padding away (buttons 506–564, for a keyboard
it took to begin at 570); Noah chose another way after the mock of two strips (2026-10-27: "Let's
start with A, and move to B in the future if we deem it necessary"): while the keyboard is up, the
key row alone in the room between the fold and the keyboard, nothing else, the window bar back with
the keyboard down. B, a two-row strip (the bar's buttons and app icons over the key row), is
deferred. Built on #220 with maintainer edits (his commit kept); device only, no wire change. For the
keyboards too tall for that room Noah chose the crease (2026-10-29, "Crease"). Finished on 2026-11-09 for
0.6.1: main (41e8cb88) merged in, the crease, two fixes to where the glass is taken to begin (found
open flat), the controls hidden from VoiceOver only while the row is alone and a held cap let go as the
row goes alone (the audit of 2026-11-02, §4).

**What UIKit reports** (the iOS 27.1 simulator's Duo folded into the laptop pose by duorig, the
dark keyboard with no predictive bar, as in the reporter's screenshot; DEBUG `-SillKeyboardProbe
1`): shown, the keyboard's frame is the whole lower page from the fold's top edge, (0, 455.5,
669×495.5), its begin frame zero; going, the keyboard's own frame, (0, 555, 669×396), as the hide's
begin frame, and (0, 951, 669×396) below the foot as its end frame. A screenshot has the glass's edge
at 555.0 pt (a 1 pt lighter rim at the middle, the rounded corners lower) and the first keys at 568,
as the reporter's screenshot does (2007×2853: the glass at 555, the keys 568–635, 649–716, 730–797,
811–878). So the report is not the glass, and #220's 570 (a 381 pt keyboard) is neither. The
glass draws nothing above the keyboard's own frame; the region between the fold and the glass
(496–555) is Sill's: XCUITest taps there reach it (the row's esc arrived at a synthetic host as key
53, its Keyboard cap took the keyboard down). The Chinese (Pinyin) and emoji keyboards draw their
glass from 506 (445 pt: a band for candidates, or the emoji search field, over the same keys at 568),
are reported shown as the same lower page, and going as (0, 506, 669×445) (the frame below the foot
said 395 for Pinyin: only the hide's begin frame is the glass). A switch from the English keyboard to
emoji while it is up sends no keyboard notification at all. No in-process view shows the glass either
(the text-effects window's placeholder is the same page, 455.67–951). Open flat upright reports the
lower page first, then the keyboard's own frame (600, 351 pt tall for Pinyin), and keeps main's halves.

**Open flat and folds** (2026-11-09; the same runtime, simulator build 24A94232, `-SillKeyboardProbe 1`):
open flat upright the English keyboard is reported as the lower page, then as itself, (0, 640, 669×311),
its begin frame the laptop pose's (0, 555, 669×396): 85 pt shorter open flat, on the same 669 pt width.
Folded from open flat into the laptop pose with the keyboard up, UIKit goes on reporting (0, 640,
669×311) while the keyboard it draws, and hides, is the laptop pose's: a photo has its glass at 555.0
(1665 px) and its hide's begin frame is (0, 555, 669×396). A show in the laptop pose may begin with the
640 report too, a moment before the page. A fold from the laptop pose to the book pose takes the
keyboard down (the halves' input view leaves its window; its hide's begin frame, (0, 788.9, 669×162.1),
comes once the screen has turned to 951×669), and back in the laptop pose it stays down. The emoji
keyboard reached from the English one's emoji key while up sends nothing; hidden, it leaves from (0, 506,
669×445), and the next show is the English keyboard again.

**The rule** (`DuoPosture.visibleKeyboardTop`, `keyboardHeightToLearn`, `keyboardRow`; `Tests/checks/duo`):
a report that begins at or above the fold's lower edge is the lower page, and the glass begins the
keyboard's own height above the foot: the height of the frame it last left as it went at that width
(`KeyboardFrameMonitor`'s own heights), unless that would put the glass at or above the fold's edge, or
else the measured 396. Any other report is the glass's own top, but never lower than the glass that
height gives (the 640 report after a fold from open flat: 555). A height is learned from a hide only
where UIKit had reported the keyboard from above its glass while it was up (the lower page): open flat
it reports the keyboard as itself, and the 311 learned there once put the next laptop-pose row at
539–597 over a glass at 555. The row, while the room holds caps of 44 pt with their 8 of black (52 pt),
is under the fold: the caps the room less 8, at most 58, with as much black above as below (whole points
above, the odd point below): 4 + 51 + 4 under the English keyboard (59 pt), 4 + 44 + 4 at 52, 8 + 58 + 8
at 74. Else it is in the crease (below). 14 pt from the sides, 6 pt between the caps (twelve ≈ 48 pt wide
across 641; the halves' key row keeps its 8). No row off the laptop pose (open flat, the book pose,
before iOS 27.1, an iPad: as they were), without the person's keyboard (the hold's empty input view
reports none), and while the keyboard leaves the window bar and the key row in view (148 pt and more).

**The layout** (`PortraitStreamScreen.halves`): the key row's caps as they are, esc, tab, ctrl, opt,
cmd, shift, the four arrows, the Keyboard cap (lit; a tap takes the keyboard down) and Spotlight while
the Desktop streams, at the row. The window bar, the key row and the trackpad stay under it, hidden
from sight, touch and VoiceOver, and come back as they were (the thumbnails' scroll with them): hidden
from VoiceOver only while the row is alone (`accessibilityHidden(while:)`, iOS 18's
`accessibilityHidden(_:isEnabled:)`; before iOS 18 nothing, as the row needs iOS 27.1), since an
`accessibilityHidden(false)` over the window bar showed the Menus button's drawn look as an unlabeled
element on every iPad and on the Duo with the keyboard down; and a cap of theirs held as the row goes
alone comes up then (`KeyRow.hidden`), not when the finger lifts. In the crease the same caps, 34 pt
tall. #220's `halvesBarShowsKeyboard` and `halvesPadTop` went with their checks and mutants.

**The tall keyboards: the crease** (Noah, 2026-10-29: "Crease", for those keyboards only; the threshold
2026-11-09; replaced on 2026-11-10 by the toggle after the device test, "The keyboard toggle" below). A keyboard whose glass leaves under 52 pt below the fold's edge gets the row in the crease:
34 pt caps centred on the fold's band (458.5–492.5 of 455.5–495.5, 3 pt either side), 14 pt sides, 6 pt
gaps, the same caps, never taller than the band. The threshold is a rule, not a list of keyboards: 44 pt
is the least touch target in Apple's Human Interface Guidelines, and with the 4 pt of black above and
below that the approved row keeps (Noah's equal margins) it needs 52 pt; with less, the caps under the
fold would be smaller than a finger's target, where the crease's 34 pt span the whole band a finger
lands on. The English keyboard's 59 pt hold 51 pt caps; the emoji and Chinese (Pinyin) keyboards, 445 pt,
leave 10 and go to the crease. The picture above the fold is never covered (its pane ends 8 pt inside
455). The crease row sets aside, by Noah's decision, the rule that nothing interactive sits on the fold's
band; on the simulator taps there reach Sill (esc and ← below), and whether a finger on a real fold does
is for a device. As before, the glass is learned when a keyboard goes: a tall keyboard's first
appearance, and a switch to emoji while the keyboard is up (unreported), place the row for 396 under the
fold, the glass covering it but its top 6 pt, a strip that still takes a tap (the Keyboard cap's
there took the emoji keyboard down on the simulator, and the next show put the row in the crease).

**Results** (2026-10-27, the iOS 27.1 runtime only, the private simulator "Sill 215 duo" folded by
duorig; photos and logs in `~/Downloads/sill-handoff/device-tests/2026-10-27/215/` with a README):
- Keyboard down, the laptop pose in the mock (a window, the Desktop, the drawer, Settings; default and
  accessibility-extra-large text): this branch's build pixel for pixel main's (3c257485) and #220's
  (2e351725).
- Keyboard up: the row at 500–551 (pixels: the caps from 1500 to 1653 px, the black 1653–1665, the
  glass from 1665), twelve caps with Spotlight while the Desktop streams, eleven over a window (the
  mock's Code window); identical at accessibility-extra-large (the caps' sizes are fixed). #220's build
  beside it: its bar 506–564, its foot under the glass.
- Live against `SillHost --synthetic` on loopback (software encoder, `SILL_TEST_NO_SCREEN`,
  `SILL_TEST_INPUT_LOG`, a scripted pointer), XCUITest taps on the row (the devicerig runner from its own
  branch, 85940f19, not on main; simulator only, no screen recording): esc (key 53), ←, ↓, ↑, → (123, 125, 126, 124), cmd then a
  typed c (55 down with command, 8 with command, 55 up), and the Keyboard cap took the keyboard down
  and brought the window bar back. VoiceOver's order (`-SillAXDump`): Escape, Tab, Control, Option,
  Command, Shift, the four arrows, "Hide the keyboard", "Open Spotlight on the Mac", nothing else.
- `Tests/checks/duo` 263,693 checks and 90 of 90 mutants; `run-all.sh` all 55; the iOS app Debug and
  Release for the simulator and Debug for a device, the known `StreamClient` warning alone.

**Results** (2026-11-09, for 0.6.1; the iOS 27.1 runtime 24A94232 for the Duo, a private simulator "Sill
215b duo" folded by duorig; the iPad and iPhone on iOS 27.0, whose 27.1 runtimes refuse them; photos,
dumps and logs in `~/Downloads/sill-handoff/device-tests/2026-11-09/215/` with a README):
- Main (41e8cb88) merged in (only CLAUDE.md met); on the merge `swift build -c release`, `run-all.sh`
  all 63, `duo` 263,693 checks and 90 of 90 mutants. Then `duo` 267,678 checks and 109 of 109 mutants
  (the crease's threshold either way and its place, the learning, the glass after open flat).
- `-SillAXDump` with a Mac's menus in the mock, main against this branch: the iPad held upright
  (744×1133), the iPhone (402×812) and the Duo's laptop pose with the keyboard down line for line main's
  (23, 20 and 23 elements); the merge before the guard had 24 on the iPad and the Duo (an empty element
  after "Code menus"). Keyboard up, the row's caps alone, under the fold and in the crease.
- Harness photos, main against this branch, the same arguments: pixel for pixel the same on the iPad
  upright (a window, the Desktop, the drawer, Settings), the iPhone upright (the same four) and the Duo's
  six poses (the laptop pose with the keyboard down in those four states, the book pose, open flat both
  ways, the cover upright and on its side); with the keyboard up in the laptop pose they differ from
  500 pt down only.
- Live against `SillHost --synthetic` on loopback (`SILL_TEST_INPUT_LOG`), XCUITest taps (the devicerig
  runner, simulator only): the English row (esc, key 53); the emoji key while up, the row under the
  glass but 500–506; a tap on the Keyboard cap's sliver at 503 took the emoji keyboard down (445
  learned); raised again, the row in the crease, where esc and ← reached the host (53, 123) and its
  Keyboard cap took the keyboard down; emoji over the crease row photographed (the caps from 458.67 pt,
  the glass at 506.0, the picture's pane edge at 447). Folds with the keyboard up as above, each layout
  right. A hardware keyboard (keyrig) while the row showed: Esc, a and b reached the host, the
  simulator's software keyboard stayed up and the row with it, and the row's Keyboard cap took it down.
  esc held 16 s with the keyboard raised 12 s in: up 10 ms after the row went alone (4.2 s, at the
  finger's lift, before the fix).

## The keyboard toggle (#215 after the device test, 2026-11-10)

matt-cahill ran TestFlight 0.6.1 (1304) on a real Duo (#215, 2026-11-09): the English keyboard right; the
emoji keyboard reached the crease only after it had been put away once, every time, and then the row stayed
in the crease for the English keyboard too; taps in the crease hard to hit, a miss clicking the Mac; open
flat, the emoji keyboard over the button rows. The causes: in the laptop pose the glass came only from heights
learned at a hide, one per width (not per keyboard), a switch while up changing nothing Sill read; the crease
row sat in the fold's valley under the picture, which takes every touch above 447; open flat had no rule.
Noah (2026-11-10, 00:19): "For #215, I really dont want the UI to have to go into the top half. What I would
propose is that we do read the keyboard's height while it is up. If the keyboard is regular as we have done, we
keep the compact view. If for some reason that would be covered up (i.e. emoji keyboard) surface a small toggle
on the top screen for the keyboard, and thats it. No full row." Accepted with his go: the toggle 44 pt in the
bar's look at the picture's bottom trailing corner (since 2026-11-11 the leading one, below), only while a
keyboard covers the row, a tap on it never the Mac's, putting the keyboard away; open flat the row follows the
keyboard up; if iOS will not say the height live, the toggle whenever Sill is not sure the row is visible; the
crease row gone, nothing else on the upper screen, the picture never moved or resized for this.

**What can read the glass while it is up** (the first probe, 2026-11-10: the iOS 27.1 simulator 24A94232,
"Sill 215b duo" folded by duorig, a DEBUG probe build, `-SillKeyboardProbe 1`; logs in sill-handoff's
triage/2026-11-10/duo215):
- An input accessory view on the stream's input view (clear, 1 pt): UIKit puts it at the top of the
  reported page (454.5–455.5, in UITextEffectsWindow < UITrackingWindowView < UIKeyboardItemContainerView),
  not on the glass, and it does not move when the emoji keyboard comes; the reports then begin 1 pt higher.
- The input view's `keyboardLayoutGuide`: its top held at the view's own foot (the picture pane's 447).
- `textInputMode.primaryLanguage`: "en-US" with the emoji keyboard up (iOS 27's emoji keyboard is another
  keyboard of the input mode, not a mode of its own), but UITextInputMode's notification comes at every
  switch, the emoji key's included.
- The keyboard's own notifications at a switch while up: will and did change frame and show, duration 0,
  about 0.1 s after UITextInputMode's, the begin frame the keyboard LEFT (English (0, 555, 669×396), emoji and
  Pinyin (0, 506, 669×445)), the end frame the lower page again. The emoji search from the emoji keyboard
  reported (0, 555, 669×396) as left, and coming back from the search sent UITextInputMode's notification alone.
- Open flat every keyboard is reported as itself, live: English (0, 640, 669×311), emoji (0, 553, 669×398),
  Pinyin (0, 600, 669×351); a switch reports the keyboard left as its begin and the one brought as its end.
  Folded either way with the emoji keyboard up, it stays up (the laptop pose's glass at 506, open flat's at
  553). A show while the screen is mid-fold at launch can report the other pose's frame for a moment.

The first version (4e9f412) built on that: which of the input mode's keyboards is up (`planeAfterSwitch`,
from the keyboard's report at each switch), and the letters keyboard's height by input mode (English 396,
`zh-Hans` 445, others learned at a hide). **Noah's hand test (2026-11-11)**: 😀 brought the toggle, but "it
doesn't switch back to the toolbar view when the regular keyboard is again selected", and "Is there a more
clever way to know when to show the button rather than indexing all the keyboards that exist and how far
they open?" Reproduced with that build (OLD2): show, hide, show, then 😀 and ABC three times: no keyboard
report at any switch, so each waited out the second and was taken for another keyboard, and after ABC the
toggle stayed over the English keyboard (the glass at 555, no row). Its own runs had switched only in the
first keyboard session.

**What the second probe found** (2026-11-11, my own simulator "Sill 215c duo", iOS 27.1, against a synthetic
host on loopback, XCUITest taps; logs in triage/2026-11-10/duo215/live-v2):
- A reload of the input views (`reloadInputViews`, nothing else changed) makes UIKit report the keyboard that
  is up as the report's begin frame, exactly ((0, 555, 669×396) for English, (0, 506, 669×445) for emoji),
  with no animation and no hide, 25–70 ms later. It keeps the emoji keyboard, its numbers and symbols and a
  Pinyin composition; it closes the emoji search; one made while a show animates is never answered; the first
  that runs after UITextInputMode's notification (60–120 ms after it) already returns the keyboard brought.
- Two worlds. Until the keyboard is first put away after Sill opens (and before any reload), iOS posts its
  own report at each switch, and the keyboard's in-process views (a container and the remote keyboard's
  placeholder, in a window of the scene other than Sill's, found by geometry) sit where the keyboard is drawn:
  English 555, emoji 507, the emoji search 516, Japanese 515, Pinyin 516, English after the search 564. After
  the first hide, or any reload, iOS posts no report at a switch and those views are the page (454.7, 455.7):
  what broke 4e9f412.
- After a fold into the laptop pose with the keyboard up, the reload's report goes on giving open flat's
  keyboard ((0, 640, 669×311), (0, 553, 669×398)) for about a second.
- With any input accessory installed (1 pt, or poked by its height), iOS posts its report at every switch in
  every session, but its begin frame is the keyboard left as UIKit last committed it (at the switch into the
  emoji search, the English keyboard from before the emoji one): never the keyboard brought, so no reading. A
  1 pt accessory also moves every report by a point or two, and each reload is then answered twice (A1–A3).

**The rule** (merged in PR #343 at baf0901; DuoPosture, pure; `Tests/checks/duo`), read and not indexed:
- `plausibleGlass`: a frame can be the glass when it is as wide as the screen and reaches its foot (each
  within a point), of some height, and begins under `controlsTop` (the fold's lower edge, 496: nothing of a
  keyboard is ever over it, and UIKit's page begins over it). `keyboardGlass`: open flat the report, live; in
  the laptop pose the reading, a plausible one, else not known.
- The reading (KeyboardFrameMonitor, InputOverlay.swift): a look first (`keyboardLook`, those views, the first
  as wide as the screen and down to its foot whose top is more than a point under the reported top; no side
  effects, so the emoji search stays open), at once and 20, 60, 150, 400 ms, 1 and 2 s after a change
  (`keyboardLookDelays`). Where a look tells nothing, is off (`keyboardLookIsOff`: a switch's report puts the
  keyboard left more than 1.5 pt from the last look, around the emoji search; or a fold), or a switch brings
  no report within `keyboardSwitchReportWait` (0.4 s), reloads at `keyboardReadDelays`: a coming keyboard just
  after its animation (and 1.5 and 2.5 s), the end of an animation at once, a switch every 40–70 ms from 50 ms
  while `keyboardReadsAgain` (until a reading differs from the glass before the change and one more confirms
  it), a fold every 150–200 ms, and always two late ones or more from a second on (`keyboardLateRead`). A report within 0.5 s
  of a reload, not animated and not a hide, is that reload's reading (`keyboardReportIsReading`); after a fold
  one within half a point of the frame before it is the other pose's and skipped for 2 s
  (`keyboardReadingIsStale`). Never a reload while an input method composes; at most 40 in 10 s. A reading is
  kept until another differs, forgotten when the keyboard goes.
- Instant (`KeyboardHints`, `keyboardHints`, `keyboardPrediction`): Sill remembers the last reading of each
  input mode's letters keyboard (by mode and width) and of the other keyboard a switch within the mode brings
  (by width: emoji), kept across launches as `Sill.keyboardHints`, never sent, filled only by readings. At a
  show or a switch it assumes at once what they say (a show or another mode: its letters keyboard; within the
  mode, from the letters keyboard the other one, from anything else the letters keyboard), and the reading
  that follows corrects it. A show's reading of the other keyboard (iOS may bring the emoji keyboard back at a
  show) is not taught as the letters one.
- `keyboardStandIn` (the inner display upright, a known fold): in the laptop pose the compact row exactly as
  before (the caps the room less 8, 44 to 58, the black above and below alike, 4 + 51 + 4 under the English
  keyboard) while 44 pt caps fit between the fold's edge and the glass with the 8 of black (52 pt), else the
  toggle; the glass not known: the toggle, but nothing in place while a reading is on its way
  (`keyboardSettle`, 0.8 s at most, 1.2 after a fold), so neither flashes before the reading; open flat the
  row 4 pt above the glass, 51 pt (44 at least, never above the picture pane's foot) whenever the glass covers
  some of the window bar and the key row, else the toggle. Nil off the inner display upright, without the
  person's keyboard, and while the rows stay in view. `keyboardRowFits` says where the row fits.
- `keyboardToggle`: 44×44 at (14, 395) in the laptop pose, at the pane's bottom leading corner, its leading
  edge on the row's (14 pt sides), its bottom 8 pt above the pane's drawn foot (447): the left corner, the right
  one in a right-to-left layout (placed from the leading edge), always opposite the clipboard chip's bottom
  trailing corner. Until 2026-11-11 it was at the trailing corner, (611, 395), where the chip covered it.
- PortraitStreamScreen: the toggle is a BarButton, lit, the Keyboard cap's symbol, "Hide the keyboard" (a
  button), `accessibilityShowsLargeContentViewer` as a phone's bar buttons; over the picture in the halves'
  ZStack, so the input overlay never sees its touches. It asks the monitor for readings only while the
  person's keyboard is up on the inner display upright with a fold across (`setWantsReadings`). The controls
  under it are hidden from sight, touch and VoiceOver while the row or the toggle stands in. DEBUG `keyboard:
  …` lines say which and why (the ContentView's contract lists them).
- Gone: the crease row (`keyboardRowCrease`, `KeyboardRow.inCrease`; Noah chose it on 2026-10-29, the device
  test of 2026-11-09 replaced it), and the first version's `laptopKeyboardHeight`, `measuredLaptopKeyboard`,
  `KeyboardPlane`, `planeAfterSwitch`, the learned heights and `KeyboardGlass.sure`.

**Timing** (milliseconds from UITextInputMode's notification, or the show's first notification, to the
decision line; the iOS 27.1 simulator with a hardware keyboard seen):

| | 4e9f412 | baf0901 |
|---|---|---|
| show | 6 (5–7) | 6 (0–13) |
| 😀, first keyboard session | 60 (59–127) | 60 (58–138) |
| ABC, first keyboard session | 72 (71–74) | 72 (65–76) |
| 😀, later sessions | 1007–1049 | 28–40 |
| ABC, later sessions | never (the bug) | 45–54 |

**Results** (2026-11-10, the first version; the iOS 27.1 runtime, "Sill 215b duo"; photos with an INDEX in
sill-handoff's device-tests/2026-11-10/215-toggle, logs in triage/2026-11-10/duo215): the toggle, its tap,
Pinyin, open flat's three keyboards and folds as described there, all in the first keyboard session; ten
harness layouts (a window, the Desktop and the English row, the drawer in the laptop pose; the book pose;
open flat both ways; an iPad's 744×1133 and an iPhone's 402×812; the cover both ways) pixel for pixel main's
(f224323); the iOS app Debug and Release for the simulator and Debug for a device.

**Results at the merge** (2026-11-11, baf0901; "Sill 215c duo", iOS 27.1, against `SillHost --synthetic` on
loopback, XCUITest taps inside the simulator, every photo judged by its pixels (the glass's top edge, a cap
of the row, the toggle's glyph); photos in device-tests/2026-11-10/215-toggle-v2 with an INDEX, logs in
triage/2026-11-10/duo215/live-v2):
- `Tests/checks/duo` 301,002 checks; CI's Build and check on baf0901.
- Noah's sequence (English, 😀, ABC, photographed half a second after each switch): 40/40 on a fresh install,
  20/20 in a later keyboard session (and 20/20 again under load), 40/40 with Noah's conditions (a hardware
  keyboard seen, automatic minimization off), 40/40 on the final build on Noah's runtime (24A94425) on a fresh
  install, a hardware keyboard seen, under heavy load; English letters, numbers and symbols; hide and show; Pinyin with its composition, candidate bar and expanded list (no reload while composing), Japanese,
  the Globe key across three languages; folds both ways with the emoji and English keyboards up; open flat
  unchanged; typing right after a switch, every letter arrived (15/15).
- The iOS app Debug for the simulator and Debug for a device (installed on an iPad mini).
- Noah's hand test on "Sill 215b duo" against Sill for Mac and on his iPad mini: "The keyboard build is
  approved for a merge".

**Known limits at the merge** (PR #343's body): the emoji search stays open in the first keyboard session but
closes as it opens after that (the reload that reads the glass closes it); the first keyboard after a fresh
install, and a fold with the keyboard up, show the row about 0.4 s late (nothing remembered, stale readings
skipped); the clipboard's "Paste on ‹Mac›" chip can cover the toggle's corner while it shows (closed since:
below).

**The emoji search** (not changed by the follow-up): in later keyboard sessions the reload that reads the glass
closes the emoji search as it opens; in the first keyboard session after Sill opens the looks tell, nothing
reloads, and it stays open. No gentler way reads the glass (the iOS 27.1 simulator, 2026-11-11, A1–A3 in
triage/2026-11-10/duo215/live-v2): an input accessory poked by its height makes UIKit report without a reload
and keeps the search open, but the report's begin frame is the keyboard left as UIKit last committed it, never
the one brought; any input accessory also keeps iOS reporting every switch in later sessions, with the same
begin frames (at the switch into the search, the English keyboard from before the emoji one), and with a 1 pt
accessory each reload is answered twice, a point or two off. The options, none taken:
- As merged: the decision 28–54 ms after a switch in later sessions; the search closes as it opens there.
- No reload at a switch away from a tall keyboard: the search stays open, but ABC then has nothing to read
  and the toggle stays over the English keyboard, 4e9f412's bug again. Ruled out.
- An accessory and an inference from iOS's report: a begin frame equal to the tall keyboard read before the
  switch is ABC (read it), any other the search (no reload). ABC's row would wait for that report (about 75 ms
  after UITextInputMode's notification, against 45–54 ms now) unless assumed at once, which shows the row for
  those 75 ms at a switch into the search; leaving the search sent no report in the first probe (with an
  accessory not measured), so its exit would wait 0.4 s and read by a reload; and the accessory changes every
  report Sill reads. A change of its own, to try on a real Duo.

**The toggle at the left corner** (2026-11-11, branch `duo-keyboard-followup` from main at c1e612a). Noah, on
the merged build with the chip over the toggle: "Why would you merge that with the overlap? Move the keyboard
icon to the left corner instead and merge". `keyboardToggle` now returns the pane's bottom leading corner,
(14, 395, 44×44) in the laptop pose (open flat 8 pt above its own pane's foot), its leading edge on the key
row's; PortraitStreamScreen places it from the leading edge as before, so in a right-to-left layout it is the
right corner, (611, 395) on the screen, and the chip (`ClipboardPolicy.chipCorner`: the bottom trailing corner
upright, the left one right to left) takes the other. Same size, inset, action, label and Large Content Viewer.
What else can sit at that corner of the pane: nothing of Sill's own. The link's line hangs from the pane's top
(`LinkLineView`, `.overlay(alignment: .top)`), the locked Mac's shade covers the whole picture under the
toggle, the tour, the Settings panel, the Apps drawer and Pair This iPad… take the keyboard down first (no
toggle then), the window lights hang below the strip under the fold, and the chip's note ("Sent to ‹Mac›’s
clipboard") is the chip's corner. Only the Mac's picture and its pointer pass under it, as they did at the
other corner. The chip is as wide as its words, and while the toggle shows at most as wide as the room beside
it on the chip's side, 8 pt clear of it (`clipboardChipMaxWidth`: 587 pt in the laptop pose), so a long Mac name
truncates in the middle instead of reaching the toggle: a 65-character name at the default text size and at
xxLarge, left to right and right to left, ends short of it (photos 11–14), and "Mac mini" draws as before.

Results (the iOS 27.1 simulator "Sill 215c duo" folded by duorig, the harness's mock with the real keyboard,
`-SillLayout 669x951 -SillHinge half|flat -SillKeyboardToggle 1.5`, no host and no taps; the emoji keyboard
brought up by the simulator's last-used keyboard, `KeyboardLastUsed` in com.apple.keyboard.preferences;
photos with an INDEX in sill-handoff's device-tests/2026-11-10/215-toggle-v2/left-corner):
- The emoji keyboard up: the toggle at the bottom left, the console's `keyboard: the toggle at 14,395 (44
  pt)`; with the chip (`-SillClipboardChip 1`) at the bottom right, apart; right to left
  (`-AppleTextDirection YES -NSForceRightToLeftWritingDirection YES`) the toggle at the bottom right, the chip
  at the bottom left, apart. `-SillAXDump`, left to right without the chip: one element, "Hide the keyboard"
  (14,395 44×44); right to left with the chip: "Hide the keyboard" (611,395 44×44), then the chip's three.
- Main's build (baf0901) against this one, the same arguments: the laptop pose with the English keyboard (the
  row 500–551), and open flat with the English and the emoji keyboard, pixel for pixel the same.
- `Tests/checks/duo` 332,316 checks; its mutants 170 of 170 caught; the iOS app Debug for the simulator,
  the known `StreamClient` capture warning alone.
- Noah's sequence once on the final build, once no-device.sh opened (02:10), in a later keyboard session
  (the keyboard put away and brought back first), against `SillHost --synthetic` on loopback with XCUITest
  taps: 20/20 (every 😀 the toggle at the left over the glass at 506, every ABC the row over 555); 😀 31–33 ms
  after the switch (316 the first, nothing remembered yet), ABC 48–54 ms, as at the merge, while the mutants
  ran. Noah's Sill.log gained no line naming this simulator.
- Not run: run-all, the tour's mutants, the Release and device builds (the disk); anything on a real Duo.

## For Noah, on an iPhone Duo (a build made with Xcode 27.1), from Oct 23

TestFlight 0.5 (3) was built with Xcode 27.0: on a Duo it runs in the compatibility window (871×669,
sideways only). These need a Debug or TestFlight build from this branch (release-ios.sh now refuses
Xcode 27.0). The status bar is decided (decision 1, 2026-10-09): hidden while streaming on the
inner display in every pose, shown on every other screen; P1 and P4 below check it.

- P1 Book pose, streaming a window with menus: the picture across the fold; no thumbnail, button,
  panel, card or menu on the fold; Menus, Aa, Keyboard, Desktop and Settings on the right page; the
  strip scrolls and ends short of the fold; hold the last visible thumbnail: its lights beside the
  fold, not on it; the Menus pull-down (iOS places it): whether it keeps off the fold.
- P2 Laptop pose: the picture above the fold, the bar from just under it; the lights below a held
  thumbnail; the drawer and Settings below the fold; Pair This iPhone… above it.
- P3 Open flat upright: the picture at the window's own shape, the trackpad taller; pick a 16:9 and a
  tall window (the pane follows); set Aa: the pane goes 16:10 and the window takes that shape.
- P4 Flat sideways: today's landscape across all 951 pt, the status bar hidden while streaming; on
  the connect screen it comes back (the clock and Wi-Fi in its strip), upright and sideways alike.
- P5 The cover upright and on its side: the phone's arrangement and the compact bar beside the
  camera, as on an iPhone.
- P6 Fold and unfold while streaming (book → laptop → flat → closed and back): the session goes on,
  the layout follows within a frame or two, and the Mac's window keeps its size (unless Aa is set
  or it is on the virtual display, which fit it to each new pane).
- P7 The connect screen and Add a Mac… in the book and laptop poses (the column on the leading page,
  above the fold); the tour (Settings › Take the Tour) in each pose.
- P8 The screens' rates (120 Hz on the real displays? the Settings readout's fps on each), and
  VoiceOver's order in the book pose.
- P9 Off the Duo, the 27.1 SDK: the iPad mini and the iPhone 15 Pro on a build from Xcode 27.1,
  against TestFlight 0.5 (3) (Xcode 27.0): landscape and portrait, the keyboard, the Pencil,
  Settings and the tour look and behave as before (the harness found every earlier layout
  unchanged, but every build so far shipped with the 27.0 SDK).
- P10 Fold and unfold while Sill is in the background (another app in front), then come back: the
  layout matches the pose, and the status bar hides or shows to match (the simulator did, six times).
- P11 The software keyboard on the cover, upright (Keyboard in row 1: up, typing, down) and on its
  side, and a hardware keyboard on the inner display.
- P12 Split View on the inner display, if iOS offers it on the Duo (the simulator's Duo has
  `DeviceSupportsEnhancedMultitasking` false): Sill beside another app in the book and laptop poses.
- P13 The connect screen in the laptop pose with five Macs or more: the list scrolls above the fold
  (with the status bar there, five rows show); Add a Mac… side by side above it.
- P14 The keyboard in the laptop pose (#215; the toggle since 2026-11-10, read since 2026-11-11): the
  Keyboard cap, then the key row alone just above the keyboard's glass, black above and below it, the window
  bar gone; esc, ⌘C and the arrows reach the Mac; the Keyboard cap takes the keyboard down and the bar comes
  back as it was. Then 😀: the row goes and the Keyboard toggle shows at once at the picture's bottom left
  corner (no dismissal first); a tap on it puts the keyboard away and clicks nothing on the Mac; ABC brings
  the row back with the keyboard still up. All of it again after the keyboard has been put away once (the
  later keyboard sessions, where iOS reports no switch: the first version's bug), and after a fold. Chinese or
  Japanese input with candidates: the toggle, and typing goes on while it composes. With a Debug build the
  console's `keyboard: …` lines say what was read and how (`keyboard: looked: …` or `keyboard: read …` after a
  reload): whether a real Duo answers a reload as the simulator does is the one thing the rule rests on. With
  predictive text on (Sill's input view turns it off, so none is expected), a third-party keyboard, Display
  Zoom if the Duo offers it, a hardware keyboard (nothing should change), open flat with the emoji keyboard up
  (the row just above its glass), folds both ways with it up (the toggle in the laptop pose, the row open
  flat), the toggle at an accessibility text size (a long press shows it large), and VoiceOver (the toggle
  read right after the picture as "Hide the keyboard"; the row read alone, left to right).

## Left

- CI builds the iOS app with `Xcode_27.1_beta.app` (27A9269, which builds it) until the xcode-27
  image has a 27.1 that is not a beta (a notice says so). TestFlight's workflow stops at
  release-ios.sh until then: upload from this Mac.
- An unlabeled button element sits beside "‹App› menus" on the phone row's Menus button under
  VoiceOver (PortraitStreamScreen's `phoneRow2`, MacMenuButton): older than this branch, on every
  phone, so a task of its own.
- (d) TestFlight 0.5.1 waits until the iPhone Duo is out (Oct 23+); nothing was uploaded.

## Progress

- 2026-10-08 Probe (this step): the worktree and the simulator made; the probe app and duorig built
  and run through every pose; today's Sill photographed in every pose; this document. Nothing of the
  app changed. The simulator "Sill duo" and the DerivedData in the session's scratchpad (`duo/`)
  stay for the next steps; the finish step deletes both.
- 2026-10-08 Build: the pure model and its check, the reader and the hooks, the tour's fold rules,
  the harness's Duo sizes and stand-in, CI and release-ios.sh on Xcode 27.1, this document's build
  sections; every pose photographed live and in the harness; the old harness sizes compared with
  main's build; the merge with PR #39 tried. The simulator and the scratch DerivedData stay for the
  review step; the finish step deletes both.
- 2026-10-08 Review: two reviewers, the layouts on the simulator and the code, CI and docs.
- 2026-10-08 Finish: main (PR #39) merged in; the findings fixed, one commit per theme (the status
  bar, the connect column, the tour, the link line, the test picture, CI), the docs; checks, builds,
  the earlier sizes against main, every pose live and in the harness, folds while away and slowly
  mid-stream; the final photos. The simulator "Sill duo" and the scratch DerivedData deleted.
- 2026-11-09 Finish of #215 for 0.6.1: main merged in; the crease rule, the glass after open flat, the
  VoiceOver guard and the held cap, one commit each; checks, mutants, AX dumps, photos against main on
  the iPad, the iPhone and the Duo's six poses, live runs with XCUITest and keyrig; this document. The
  simulator "Sill 215b duo" stays booted with the final build for Noah's look; the others deleted.
- 2026-11-10 The keyboard toggle (Noah's decision after matt-cahill's device test of 0.6.1 (1304)): the probe
  of what can read the glass while it is up (nothing in the laptop pose; open flat the reports), the plane
  and the learned heights by input mode, the toggle, open flat's row, the crease row removed; checks, mutants,
  live runs and photos on "Sill 215b duo", harness photos against main; this document (branch
  `duo-keyboard-toggle`, worktree wt-215c). "Sill 215b duo" left shut down with the final Debug build.
- 2026-11-11 The reading (Noah's hand test of the first version: ABC left the toggle over the English
  keyboard): the second probe (the two worlds, the reload's reading, the stale readings after a fold), the
  rule rebuilt on looks, reloads and hints, its timing against the first version, live runs and photos on
  "Sill 215c duo"; merged as PR #343 at baf0901 on Noah's word. Then the follow-up (branch
  `duo-keyboard-followup`): the toggle at the pane's bottom left corner (Noah: "Move the keyboard icon to
  the left corner instead"), the duo mutants for the merged code, this document; harness photos with the
  real keyboard, both layout directions, against main's build. "Sill 215c duo" left shut down with the
  final Debug build.
