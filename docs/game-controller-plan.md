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
