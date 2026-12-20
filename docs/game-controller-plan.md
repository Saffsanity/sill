# Game controllers: a controller on the iPhone or iPad, a controller on the Mac

Noah, 2026-12-15, for 0.8.0: "NEW: Game controller support for remote gaming (real controller iOS passthrough for now,
maybe touchscreen controls in the future)". Scoped first on 2026-11-18 (the handoff folder's
`next/game-controller/plan.md`); this file is what branch `gamepad` built from it, and where it departs. No
on-screen controls, no keys-and-mouse layouts, no rumble in this generation.

## 1. What macOS allows (read from the macOS 27 SDK on this Mac, 2026-12-15)

- **A virtual HID device is the only public way** to make a controller other apps see.
  `IOHIDUserDeviceCreateWithProperties` (IOKit, macOS 10.15) "creates a virtual IOHIDDevice in the kernel", and "the
  entitlement com.apple.developer.hid.virtual.device is required to validate the source of the device"
  (`IOKit/hidsystem/IOHIDUserDevice.h`). CoreHID's `HIDVirtualDevice` (macOS 15) is the same device behind an actor.
- **The Game Controller framework cannot make one on the Mac.** `GCVirtualController.h` is not in the macOS SDK (it is
  iOS's on-screen controls); a snapshot `GCController` exists only inside the app that made it.
- **A DriverKit driver** needs its own entitlements, a system extension the person approves, and Sill in
  /Applications: more than the user-space device, for the same result.
- **The entitlement is Apple's to grant** (a capability request for the App ID `me.saffer.sill.mac`, Developer ID).
  The "Sill Developer ID" profile on this Mac does not carry it (read 2026-12-15). Until it does, every build says it
  can't, devices hear `notReady`, and nothing is made. No kernel extension, no driver, nothing installed.
- **Not known until a build carries it:** whether macOS also asks the person for anything (a privacy grant) when the
  device is made, and which apps read the identity (§4). Both are steps for Noah.

## 2. The design as built

```
iPhone or iPad: Game Controller on (off by default), a session, Sill in front, nothing over the stream
  GameController: each controller's extended gamepad read on `sill.pad` (never main)
  GamepadPolicy.Coalescer: the newest state per controller; taps kept; ≥ 4 ms apart; one in flight at most;
  again every 250 ms while anything is held; every controller neutral once when sending stops
  │ kind 55 type 1 (binary, 25 bytes for one controller), type 2 (the controllers, at each change)
  │ SessionLink.sendPad: straight to the connection, never behind a fence or another state
Mac: StreamServer's network queue → PadHub on `sill.pad` (user-interactive; never `onMessage`)
  GamepadHostPolicy: the switch, this build able, paired now, unlocked; players 1–4 by (paired key, slot);
  taps as a down and an up; 1 s watchdog; 10 s grace across a move or a reconnect; rates
  VirtualPads: one IOHIDUserDevice per player (PadReports' descriptor and 17-byte reports)
  ← kind 55 type 4: on, off, notReady, unpaired, full, locked, offConsole, and each controller's player
```

## 3. Departures from the 2026-11-18 scoping

- **Kind 55, not 51** (51 to 54 belong to open pull requests now; KINDS-IN-FLIGHT.md's lowest free).
- **The Mac's answer is kind 55 type 4**, sent only to a device whose hello says `gamepads`, not a field of kind 16:
  one message of the feature's own, per connection, with no change to the settings' broadcast.
- **Generation 1 is the controller alone:** no Keys and Mouse layouts, no rumble (type 3 is kept for it), no pointer
  lock. Noah's sentence scopes passthrough.
- **The identity is a plain HID game pad under pid.codes' test IDs** (1209:0001, "Sill Controller"), written from the
  HID Usage Tables. No other company's IDs until E2 (§4) shows what the most apps read and Noah decides.
- **Taken only from paired sessions**, whatever Require pairing says; never while locked; removed off console.

## 4. What only Noah can do

1. **Ask Apple** for HID Virtual Device for `me.saffer.sill.mac` (Certificates, Identifiers & Profiles › Identifiers
   › the App ID › Capability Requests). Then the profile made again, `Packaging/embedded.provisionprofile` and the
   secret `SILL_PROVISION_PROFILE` replaced, and the entitlement added to the release entitlements.
2. **E2, once a build carries it:** which apps see the controller (System Settings › Game Controllers, a game launcher's controller tester,
   a browser's Gamepad page, a game). If Apple's Game Controller framework does not read the plain game pad, the
   identity is decision 4 of the scoping (an Xbox identity first).
3. **Latency:** film a button and the screen at 240 fps (the scoping's E4).

## 5. Open (V list of the scoping, still open)

Whether making the device asks the person for a grant (V3); that the kernel removes it if Sill crashes (V4); iOS 27's
handling of Home, Share and Create (V5); Game Mode's effect on Sill while a full-screen game runs (V6).

## 9. Bluetooth and wired alike (2026-12-20, Noah: "both connected Bluetooth controllers, wired controllers")

Read from the iOS 27.1 SDK's GameController headers. iOS hands every controller over as one `GCController`, with the
same `GCControllerDidConnect` and `GCControllerDidDisconnect`, whatever carries it: Bluetooth, a cable in the USB-C
port, or a grip the phone sits in (`isAttachedToDevice` is the only public difference, and #548 never filtered on
anything but `extendedGamepad`). So nothing left the wired ones out but the words: the footnote said "Connect one in
Settings › Bluetooth", and now says "by Bluetooth or a cable" and "Pair one in Settings › Bluetooth, or plug one in".

- **Unplugged or switched off mid-game:** the disconnect detaches it; its neutral state goes at once and the list drops
  it, so the Mac lets its player go (the 10 s grace is for the session, not a controller).
- **Two at once:** slots 0–3, the first free, each its own player on the Mac; one message carries every changed one.
- **A grip's extra buttons:** read by name from the controller's live input, not only an Xbox Elite's paddles: the back
  buttons iOS names by side and position (`backRightButton(position:)`, `backLeftButton(position:)`, iOS 17.4: a
  DualSense Edge's, a grip's), and the side buttons of iOS 26.4 (`rightSideButton`, `leftSideButton`) in a paddle's
  place still free (`GamepadPolicy.paddles`). Share is read on every controller that has one, not only an Xbox. The
  list says `attached` for a grip.
- **Home and Share:** while states go, both are the Mac's (`preferredSystemGestureState = .disabled`; iOS 27 honours it
  where the person's Game Controller settings let an app have Home), and iOS's again when they stop.
- **The Duo's poses:** a controller does not care how the phone is held; folding moves Sill's one scene between the
  displays, and if iOS deactivates it on the way, the controllers go neutral once and come back with the scene
  (GamepadPolicy.sends' `active`). Not seen yet on a device.

## 10. The touch controller (2026-12-20, Noah: "a virtual touch controller please!")

**Apple's `GCVirtualController` was not good enough.** What it can do (iOS 15, 17): draw Apple's own sticks, D-pad,
face buttons, shoulders and triggers, Menu and Options over the app as a real `GCController`; hide elements, give a
button a custom shape, make a stick a touchpad; or (hidden, iOS 17) take an app's `setValue`/`setPosition` and turn
them into controller events. What it cannot: choose where any control goes or how large it is (so no layout for the
Duo's laptop pose, the cover or the book pose's fold), keep clear of Sill's own controls, analog triggers, or say how
long its events take. Its hidden mode would only add a trip through GameController between Sill's own drawing and
Sill's own link. So Sill draws its own (`TouchPadLayout`, pure and checked; `TouchPadView`, UIKit) and hands each change
straight to `GamepadLink`, as a controller's report is: one slot of the four, named "Touch Controller" (kind `touch`).

- **Switch:** Settings › This iPhone (This iPad) › **Touch Controller**, under Game Controller, **off**; with it on, a
  **Layout** row: Standard or Compact. Its states go to the Mac by the same rule as a controller's (either switch on).
- **Where:** sideways, over the picture's pane (open flat, the cover, the book pose: View and Menu either side of the
  fold); upright, over the trackpad, under the window bar and the key row (below the fold in the laptop pose; full
  screen, below the fold, or over the picture's lower half without one); an iPhone upright, its lower half.
- **Touch:** UIKit, every finger on its own, no recognizer, no animation: `touchesMoved` hands the new state to the link
  at once. A touch that lands between the controls goes on to the picture (`point(inside:)`). A finger may slide
  between the face buttons; a quick tap on a stick clicks it (L3, R3); a light tap of the system's haptics on each
  press. Shown only while a session runs, Sill is in front and nothing covers the stream; it shows whatever the Mac
  says, so it can be tried with any Mac.
- **Standard:** a controller's arrangement: the left stick in the lower left with the D-pad above it, the face buttons
  in the lower right with the right stick inward of them, the triggers and shoulders in the top corners, View and Menu
  at the top (side by side where the area is short). **Compact:** smaller and fainter; the left stick wherever the
  thumb lands in the lower left. An area too narrow for both sticks and the face buttons side by side (an iPhone
  upright) stacks each side in a column.
- **Not final:** Noah picks from the harness photos (Scripts/harness-photos/touch-controller-duo.cases); until then
  both are in the build.

## 11. Latency (2026-12-20, Noah: "Lowest latency highest performance possible!")

The path: the controller's report → iOS (Bluetooth or USB) → GameController's buffered input on `sill.pad` → the
coalescer → TCP (no Nagle) on the session's connection → the Mac's network queue → `sill.pad` → the report a game reads.

- **Cut on the device:** each report is read whole from GameController's buffered input (`GCController.input`,
  `inputStateQueueDepth` 16), not element by element: one state per report, none dropped, no tap lost however fast.
  The coalescer's spacing went from 4 ms to 1 ms, so it never holds back a controller (Bluetooth reports every 4–8 ms,
  a cable every 1–4 ms); the Mac takes up to 1,000 states a second (500 before). Still one in flight at most (the
  newest wins, a tap rides along), straight to the connection, never behind a file or a fence.
- **Measured:** the device's part by the `gamepad` check (the coalescer on a virtual clock, reports at 125–1,000 a
  second), the Mac's part by the loopback gate's `rates` (250 and 800 states a second) on the build before and this one;
  the numbers are in the step file.
- **Not cut, and why:** the Mac reads a header and a payload in two receives (shared by every kind; microseconds);
  PadHub hops from the network queue to `sill.pad` (one dispatch, tens of microseconds, keeps every rule on one queue).
- **What only hardware decides:** the controller's own report rate and Bluetooth's interval (4–8 ms; iOS's Game Mode
  shortens a wireless controller's: §12's last paragraph), Wi-Fi's uplink (a few ms at home, more over peer-to-peer
  Wi-Fi, and the power-save sawtooth Sill's ticks already keep away), the game's own polling, and the picture's way back.

## 12. Without Apple's entitlement (2026-12-20)

Read from the macOS 27 SDK and Apple's documentation; nothing tried on this Mac.

- `IOHIDUserDeviceCreateWithProperties` and CoreHID's `HIDVirtualDevice`: "the entitlement
  com.apple.developer.hid.virtual.device is required to validate the source of the device" (IOHIDUserDevice.h).
- A DriverKit virtual HID driver: `com.apple.developer.driverkit.family.hid.virtual.device`, which Apple's page says to
  request through the system-extension request form; also Apple's to grant, then a system extension the person
  approves, and Sill in /Applications. Not sooner, and heavier.
- GameController on the Mac makes "synthetic HID devices" only for itself (GCSyntheticDeviceKeys.h); it has no way for
  an app to make one, and `GCVirtualController` is iOS's alone.
- The phone as a Bluetooth controller to the Mac directly: iOS gives apps no way to be a HID device over Bluetooth.
- So **no sound way** exists without the entitlement. The one thing a Developer ID app may do today is post keys and
  pointer moves (CGEvent, under the Accessibility grant Sill already has): see the fallback below, Noah's to decide.

**The fallback, described, not built:** "Controller as Keys and Mouse": Sill for Mac's Settings › Streaming, under Use
iPhone and iPad controllers, off by default, and only while this build can't make a controller. The left stick as
W A S D (or the arrow keys), the right stick as the pointer's movement, the face buttons as Space, E, Q and R, the
triggers as the mouse's two buttons, Menu as Escape. Costs: a mapping games each expect differently (a list to keep,
or a per-game editor, which is a feature of its own); keys are on or off, so a stick loses its analog range; the
pointer's movement fights the Mac's own pointer while the device also moves it; a game reading controllers sees none;
and the input goes through the Accessibility grant as typed keys would, so a locked or other user's screen must still
stop it (the rules exist). About two days with its checks.

**Noah's to decide, Game Mode on the device:** Info.plist's `LSSupportsGameMode` (iOS 18.6; it replaced
`GCSupportsGameMode`) makes iOS's Game Mode available while Sill runs: fewer background tasks, and for wireless
controllers and AirPods a shorter Bluetooth interval (Apple's words for iOS 18). It is the one latency cut left on the
device that Sill cannot make by itself, but it is the whole app's, for every session, and cannot be a switch in Sill
(iOS reads it from the bundle). Not added.
