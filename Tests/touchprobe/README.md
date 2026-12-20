# Sill Touch Probe — TEST ONLY

Noah, 2026-12-20: "Can't we just imitate a hardware touchscreen?" This small Mac app finds out. It makes one
virtual HID touchscreen at a time with CoreHID's `HIDVirtualDevice`, has it tap, drag and pinch on the probe's own
window, and writes down what the window got: real touches, mouse events, or nothing. That is route B of
docs/native-touch-plan.md (in the handoff folder until it is written into docs/), which only a run on macOS 27.3 can
settle.

It is not Sill. It has its own bundle ID (`me.saffer.sill.touchprobe`), is never part of Sill.app, is never shipped,
and nothing in `Sources/` uses it. Because it is a different app, running it changes none of Sill's permissions or
pairings.

## The two commands (macOS 27.3, after "Signing" below)

```
Tests/touchprobe/run.sh build --sign      # about 20 s: compiles and signs .build/touchprobe/Sill Touch Probe.app
Tests/touchprobe/run.sh trials            # about 80 s, hands off the mouse and trackpad; it prints the report
```

`trials` covers each display with the probe's windows. Then, for the main display and a second display if there is
one, it makes each of four devices in turn: touchscreen, touchscreen-builtin, pen and touchpad. Each device plays a
tap, a drag and a pinch and is then removed. Esc, ⌘Q or Ctrl-C in Terminal stops it at any time. The report
goes to `.build/touchprobe/reports/<time>/`:

- `report.txt`: the words, and the end of the system log;
- `events.log`: every event with its time, place and display;
- `summary.json`: the same as data;
- `system.log`: everything the system log said about HID, touch and permissions while it ran.

To try Sill's Virtual Desktop as well, start a stream that uses it, then run:

```
Tests/touchprobe/run.sh displays                       # lists every display's ID; the Virtual Desktop is the one Sill made
Tests/touchprobe/run.sh trials --displays <that ID>
```

The others:

```
Tests/touchprobe/run.sh window       # the window alone, no device: touch it from an iPad over Sidecar (macOS 27's own
                                     # touch) to see what real touches look like in the log; close it to write the report
Tests/touchprobe/run.sh selftest     # the pure self-test: makes no device, opens no window
Tests/touchprobe/run.sh build        # ad hoc, no entitlement: it compiles and shows its window but can make no device
Tests/touchprobe/run.sh clean        # unregisters the app from LaunchServices and removes .build/touchprobe
```

Options for `trials`:
- `--kinds touchscreen,touchscreen-builtin,pen,touchpad`
- `--displays main,second,<ID>`
- `--steps tap,drag,pinch`
- `--settle S`: seconds between making a device and its first touch (default 1.5)
- `--anyway`: run on a macOS older than 27.3

`TOUCHPROBE_NATIVE=0 run.sh build --sign` builds the probe without `NSIsTouchNative`. macOS then gives the probe its
own mouse emulation instead of touches, for comparison.

## Signing

A virtual HID device needs Apple's HID Virtual Device entitlement in the app's signature. A development build gets it
only from a development provisioning profile. The team has "HID Virtual Device (development)" assigned, so this takes
about five minutes in the developer portal, once.

The exact entitlements file, `Tests/touchprobe/TouchProbe.entitlements`, has no comments, as AMFI's parser wants:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.application-identifier</key>
	<string>9B2KKVM937.me.saffer.sill.touchprobe</string>
	<key>com.apple.developer.team-identifier</key>
	<string>9B2KKVM937</string>
	<key>com.apple.developer.hid.virtual.device</key>
	<true/>
</dict>
</plist>
```

In developer.apple.com › Account › Certificates, IDs & Profiles:

1. **App ID.** Identifiers › + › App IDs › App.
   - Platform macOS, description "Sill Touch Probe", explicit Bundle ID `me.saffer.sill.touchprobe`.
   - On the **Additional Capabilities** tab, tick **HID Virtual Device (development)**. No other capability is needed.
   - Register.
2. **This Mac.** Devices must list this Mac. If it does not:
   - + › macOS;
   - its Provisioning UDID comes from `system_profiler SPHardwareDataType | grep "Provisioning UDID"`.
3. **Profile.** Profiles › + › Development › **macOS App Development**.
   - App ID `me.saffer.sill.touchprobe`.
   - The Apple Development certificate in this Mac's keychain.
   - This Mac.
   - Name it "Sill Touch Probe Development", generate, download.
4. Save the profile as `Tests/touchprobe/TouchProbe.provisionprofile`. Git ignores it. `run.sh` also finds a profile for
   the probe's App ID that Xcode downloaded (Xcode › Settings › Accounts › Download Manual Profiles), and
   `TOUCHPROBE_PROFILE=<file>` names one anywhere.

`run.sh build --sign` signs with the first Apple Development identity in the keychain (`TOUCHPROBE_IDENTITY` names
another). It refuses before signing if the profile:
- does not grant the probe's App ID, the team, or `com.apple.developer.hid.virtual.device` = true;
- does not list this Mac;
- has expired;
- does not list the signing certificate.

Each refusal names what to fix. The app is signed without the hardened runtime, as a development build may be.

Xcode's automatic signing would make the same App ID and profile, but only for an Xcode project. The probe is built
with `swiftc` alone so that it compiles without one. The portal is the shorter way.

## What it makes

The descriptors are in `Descriptors.swift`, and `run.sh selftest` reads each one back.

| Kind | Descriptor | Properties |
|---|---|---|
| touchscreen | Digitizer page 0x0D, usage 0x04 Touch Screen. Report 1 has five Finger collections, each with Tip Switch, In Range, Contact Identifier, X and Y (0…32767 over the whole display, physical size in 0.1 mm from the display's own size), then Scan Time (100 µs) and Contact Count. Feature report 2 is Contact Count Maximum (5). | USB transport, vendor 0x1209 product 0x0001 (pid.codes' test IDs, no real device's) |
| touchscreen-builtin | the same | transport SPI, `Built-In` 1, `DisplayIntegrated` 1: as close to a MacBook's own touch display as public properties go |
| pen | usage 0x02 Pen, one Stylus collection: Tip Switch, Barrel, Invert, Eraser, In Range, X, Y, Tip Pressure (0…1023) | USB |
| touchpad | usage 0x05 Touch Pad: the touchscreen's fingers with Confidence, Button 1, features Contact Count Maximum and Pad Type 0 | USB |

The script aims at points in the target window, given as fractions of that display: the X and Y of a touchscreen or a
pen.
- Tap: at 30 % across, half way down; 80 ms down.
- Drag: from 30 % to 70 % across, a third of the way down; held still 0.4 s first, then moved over 0.6 s.
- Pinch: two fingers from 35 % and 65 % to 45 % and 55 %, over 0.5 s.

Reports go out every 8 ms while a finger is down. A lifting contact is sent once with its tip off, then an empty
frame. After each step the probe waits 1.5 s, so the system's timers end inside that step. A pen has one tip, so it
plays no pinch.

## What it listens to

All of this is read only. Nothing is posted as a CGEvent or an NSEvent, and nothing asks for a permission.
- A gesture recognizer of its own logs every NSTouch, direct or indirect. On macOS 27, direct touches reach only
  gesture recognizers.
- AppKit's pan, click, press, magnification and rotation recognizers, with their states.
- The view itself: touches, the three mouse buttons, moves, scrolls with their phases, magnify, rotate, swipe, smart
  magnify, pressure, tablet point and proximity, and mouse cancelled. For each event it records the CGEvent's mouse
  subtype (3 means macOS made it from a touch) and the posting process's ID.
- A local monitor for every event the app gets, and a global monitor for pointer and gesture events that went to
  another app instead.
- For each display, `NSScreen.touchCapabilities` (macOS 27), before the run and while each device exists.
- What the I/O Registry shows under each device, which tells what macOS attached to it.
- The probe's Accessibility and Input Monitoring status, read before and after. A change means macOS asked and the
  question was answered.
- `NSWindow.disablesDirectTouchSystemGestures`: whether this macOS has it. It is a macOS 27.3 API, read at run time and
  never set. **Nothing needs the 27.3 SDK.** The probe compiles with Xcode 27.1's macOS 27.0 SDK. CoreHID's
  `HIDVirtualDevice` is macOS 15, and `NSScreen.touchCapabilities` is macOS 27.0.

## What each outcome means for Sill

Read the touchscreen trials' verdicts in `report.txt`:

| The report says | It means |
|---|---|
| **REAL TOUCHES**, on the display aimed at | Route B works there. Sill can make a virtual touchscreen and give apps real touches: plan step 5, and the Developer ID request amended to cover a touchscreen. |
| REAL TOUCHES, but on another display | macOS maps the device to a display of its own choosing, most likely the main one. Real touches would work only for windows on that display, and not on the Virtual Desktop. |
| REAL TOUCHES only for touchscreen-builtin | The `Built-In`/`DisplayIntegrated` properties decide it. Sill would have to claim a built-in display, which Apple might refuse. |
| MOUSE FROM TOUCH, or MOUSE OR TRACKPAD EVENTS | macOS turns the device into pointer events, which Sill already posts. Route B adds nothing: build Touch Screen mode on route E. |
| NOTHING | macOS 27.3 ignores a virtual touchscreen. Route B is closed, and route E is the way. |
| NOT MADE | A signing problem (the report says which). Fix it and run again: nothing is known yet. |

The pen and touchpad trials are for comparison. PEN (TABLET) EVENTS would mean a virtual pen tablet could carry the
Pencil's pressure to the Mac, an idea for later. A touchpad that gives MOUSE events is just another pointer.

## Fill in (one row a trial, from report.txt)

| # | Kind | Display | Device made? | Verdict | On the display aimed at? | Pointer moved? | Did macOS ask anything? (its words) | Notes |
|---|---|---|---|---|---|---|---|---|
| 1 | touchscreen | main | | | | | | |
| 2 | touchscreen-builtin | main | | | | | | |
| 3 | pen | main | | | | | | |
| 4 | touchpad | main | | | | | | |
| 5 | touchscreen | second | | | | | | |
| 6 | touchscreen-builtin | second | | | | | | |
| 7 | pen | second | | | | | | |
| 8 | touchpad | second | | | | | | |
| 9 | touchscreen | Virtual Desktop | | | | | | |
| – | Sidecar baseline (`run.sh window`) | iPad | – | | | | | |

If macOS asks for a permission for the probe (Accessibility, Input Monitoring or anything new on 27.3), allow it and
note its words. It is the probe's own grant, not Sill's. Remove it afterwards in System Settings › Privacy & Security.

## What is uncertain in the descriptor

- **Apple's own touch displays may not speak HID digitizer at all.** Apple's built-in trackpads use a multitouch
  protocol of their own, not these usages. If its touch displays do too, no descriptor here can pass, and the
  verdict is NOTHING or MOUSE. This is the biggest unknown.
- **No public property binds a HID device to a display.** `DisplayIntegrated` and `Built-In` are guesses at what
  macOS might read, and the report shows whether macOS keeps them.
- **Contacts are in parallel form**: five slots, every contact in every report. The other usual form is hybrid: fewer
  slots, with Contact Count saying how many reports a frame takes. Windows takes both. Which one macOS wants, if
  either, is unknown.
- **What macOS asks the device.** It may ask for the Contact Count Maximum feature. The probe answers with the report
  ID first, as IOKit's reports carry it. Whether CoreHID expects that byte is not documented, and `events.log` shows
  every request.
- **Left out on purpose**, though macOS might want any of them for a touch display (`events.log` would show it asking
  for a report the probe lacks):
  - contact size (Width 0x48, Height 0x49);
  - Azimuth;
  - Windows' Device Configuration collection (Input Mode feature 0x52);
  - Windows' certification blob.
- **Units.** Physical size is in 0.1 mm (unit cm, exponent -2), from `CGDisplayScreenSize`, which is zero for some
  virtual displays; it then falls back to 300 x 200 mm. Scan Time is in 100 µs units, as Windows' rules say.
- **Transport.** USB for three kinds, SPI for touchscreen-builtin. `.virtual` is never tried, since macOS might treat
  it apart. To try it, change one line in `Sender.swift`.
- **The probe's own app.** `NSIsTouchNative` is YES, so macOS should hand the probe real touches rather than emulate a
  mouse for it. Its category is developer tools, not games, so macOS's game rule does not apply.

## Safety on Noah's Mac

- The probe makes a device only under `--send`, which only `run.sh trials` passes. `trials` refuses a build without
  the entitlement, and refuses below macOS 27.3 unless given `--anyway`.
- One device exists at a time, and only for its trial. It is removed after its pinch, on Esc, ⌘Q or Ctrl-C, and when the
  probe exits, as every IOHIDUserDevice is.
- The touches aim at the probe's own window. While trials run, every display is covered by the probe's windows, so
  a touch that macOS places elsewhere lands on the probe rather than in another app. The menu bar and the Dock are
  not covered: the global monitor notes anything that lands there.
- No agent runs it. AGENT-RULES rule 6: making a virtual device and its input is Noah's step, on his word.
