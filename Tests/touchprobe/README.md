# Sill Touch Probe — TEST ONLY

Noah, 2026-12-20: "Can't we just imitate a hardware touchscreen?" This small Mac app finds out. It makes one
virtual HID touchscreen at a time with CoreHID's `HIDVirtualDevice`, has it tap, drag and pinch on the probe's own
window, and writes down what the window got: real touches, mouse events, or nothing. Only a run on macOS 27.3 can settle
it, and only Noah runs it.

**Repaired on 2026-12-25.** As first written, the touchscreen did not say which display it belongs to, did not mark its
contacts as fingers, and sent each finger as an event of its own. macOS turns the first away (its own text: "digitizer
service has no usable displayUUID property; treating as no digitizer added") and the Dock ignores the second, so that
version would most likely have said NOTHING whatever macOS can do. It was never run.

It is not Sill. It has its own bundle ID (`me.saffer.sill.touchprobe`), is never part of Sill.app, is never shipped,
and nothing in `Sources/` uses it. Because it is a different app, running it changes none of Sill's permissions or
pairings.

## The two commands (macOS 27.3, after "Signing" below)

```
Tests/touchprobe/run.sh build --sign      # about 20 s: compiles and signs .build/touchprobe/Sill Touch Probe.app
Tests/touchprobe/run.sh trials            # about 80 s, hands off the mouse and trackpad; it prints the report
```

`trials` covers each display with the probe's windows. Then, for the main display, a second one and Sill's Virtual
Desktop, each if it is there, it makes a touchscreen, plays five things on the probe's window and removes it. Where the
touchscreen got no real touches it tries once more with only the display's label (`touchscreen-plain`). Esc, ⌘Q or Ctrl-C
in Terminal stops it at any time. The report goes to `.build/touchprobe/reports/<time>/`:

- `report.txt`: the words, what macOS's log said about the touchscreen, and the log's start;
- `events.log`: every event with its time, place and display;
- `summary.json`: the same as data;
- `system.log`: what the system log said about the touchscreen, touch and the probe's permissions while it ran.

Sill's Virtual Desktop is tried in the same run while a stream shows it: start that stream first.

The lock screen has a run of its own:

```
Tests/touchprobe/run.sh lock          # about a minute: it says when to lock this Mac; watch the lock screen, then unlock
```

It taps three times with the Mac unlocked, asks for the lock, then taps an empty part of the lock screen's picture (a
quarter across, a little below the middle) three times with a touchscreen made before the lock and three times with one
made while locked. It types nothing and aims at no control. For each tap the report says whether macOS's input clock
moved, which shows the touch was taken, and whether the probe's own window got it. What the lock screen itself did no app
can read, so the script asks the person who watched.

The others:

```
Tests/touchprobe/run.sh window       # the window alone, no device: touch it from an iPad over Sidecar (macOS 27's own
                                     # touch) to see what real touches look like in the log; close it to write the report
Tests/touchprobe/run.sh selftest     # the pure self-test: makes no device, opens no window
Tests/touchprobe/run.sh build        # ad hoc, no entitlement: it compiles and shows its window but can make no device
Tests/touchprobe/run.sh clean        # forgets any permission given to the probe, unregisters and removes the app, and says
                                     # whether any touchscreen of its is left; the reports stay
```

Options for `trials`:
- `--kinds touchscreen,touchscreen-plain,touchscreen-unlabelled,pen,touchpad`
- `--displays main,second,virtual,<ID>` (`run.sh displays` lists the IDs)
- `--steps tap,drag,pinch,corners,cancel`
- `--settle S`: seconds between making a device and its first touch (default 1.5)
- `--anyway`: run on a macOS older than 27.3

`TOUCHPROBE_NATIVE=0 run.sh build --sign` builds the probe without `NSIsTouchNative`. macOS then gives the probe its
own mouse emulation instead of touches, for comparison.

## Signing

A virtual HID device needs Apple's HID Virtual Device entitlement in the app's signature. A development build gets it
only from a development provisioning profile. The App ID `me.saffer.sill.touchprobe` was made on 2026-12-25. What is left:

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

1. **The capability.** developer.apple.com › Account › Identifiers › Sill Touch Probe › Additional Capabilities: tick
   **HID Virtual Device (development)**, Save. App Store Connect's API cannot tick it.
2. **This Mac.** Devices must list it: + › macOS, with the Provisioning UDID from
   `system_profiler SPHardwareDataType | grep "Provisioning UDID"`.
3. **The profile.** Profiles › + › macOS App Development, for that App ID, the Apple Development certificate in this Mac's
   keychain and this Mac. Name it "Sill Touch Probe Development", generate, download.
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
| touchscreen | Digitizer page 0x0D, usage 0x04 Touch Screen. Report 1 has ten Finger collections, each with Tip Switch, In Range, Touch Valid (a finger, not a hand), Untouch (with the tip on: a cancel), Contact Identifier (1…29), X and Y (0…32767 over the whole display, physical size in 0.1 mm from the display's own size), then Scan Time (100 µs) and Contact Count. Feature report 2 is Contact Count Maximum (10). | `displayUUID` (the display's UUID, as text), `DisplayIntegrated`, `DigitizerCollectionDispatch` (all fingers in one frame), virtual transport, vendor 0x1209 product 0x0001 (pid.codes' test IDs) |
| touchscreen-plain | the same | `displayUUID` alone |
| touchscreen-unlabelled | the same | all but `displayUUID`: macOS is expected to turn it away. Only with `--kinds` |
| pen | usage 0x02 Pen, one Stylus collection: Tip Switch, Barrel, Invert, Eraser, In Range, X, Y, Tip Pressure (0…1023) | USB |
| touchpad | usage 0x05 Touch Pad: the touchscreen's fingers, Button 1, features Contact Count Maximum and Pad Type 0 | USB |

The script aims at points in the target window, given as fractions of that display: the X and Y of a touchscreen or a
pen.
- Tap: at 30 % across, half way down; 80 ms down.
- Drag: from 30 % to 70 % across, a third of the way down; held still 0.4 s first, then moved over 0.6 s.
- Pinch: two fingers from 35 % and 65 % to 45 % and 55 %, over 0.5 s.
- Corners: five taps, 10 % in from each corner and in the middle. The report fits where they landed to where they were
  aimed: "touches land where they are aimed", or by how much they are off. A virtual display is often made larger than the
  size it runs at, and another project reports touches then being laid over the whole of it.
- Cancel: one touch, held 150 ms, then taken back. It should end as a cancel and not count as a tap: what Sill does when
  the stream changes under a finger.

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
| **REAL TOUCHES**, on the display aimed at, Sill's included | Native touch can be built: Sill makes a touchscreen for the display a device shows. |
| REAL TOUCHES on this Mac's own screens, not on Sill's | It works, but not on the Virtual Desktop. Sill would keep Direct Touch there. |
| REAL TOUCHES, on another display than the one aimed at | macOS did not go by the label. Sill must not offer it until that is understood. |
| "touches land OFF" | It works, and Sill must scale the touches on that display by the numbers in the report. |
| REAL TOUCHES for touchscreen-plain only | One of the other two properties is in the way. Sill would leave it out. |
| MOUSE FROM TOUCH, or MOUSE OR TRACKPAD EVENTS | macOS makes pointer events of it, which Sill already posts. Native touch would add nothing. |
| NOTHING, and the log says "digitizer added for display" | macOS took the touchscreen and keeps its touches from apps. Only this closes the road, on this macOS. |
| NOTHING, and the log says "no usable displayUUID" or "malformed" | The label did not reach macOS: the probe is at fault, not the idea. |
| NOTHING, and the log says neither | Not settled: send the report folder to Claude. |
| NOT MADE | A signing problem (the report says which). Fix it and run again: nothing is known yet. |

The pen and touchpad trials are for comparison. PEN (TABLET) EVENTS would mean a virtual pen tablet could carry the
Pencil's pressure to the Mac, an idea for later. A touchpad that gives MOUSE events is just another pointer.

## Fill in (one row a trial, from report.txt)

| # | Kind | Display | Device made? | Verdict | On the display aimed at? | Pointer moved? | Did macOS ask anything? (its words) | Notes |
|---|---|---|---|---|---|---|---|---|
| 1 | touchscreen | main | | | | | | |
| 2 | touchscreen | second | | | | | | |
| 3 | touchscreen | Sill's Virtual Desktop | | | | | | |
| – | the lock screen (`run.sh lock`) | main | | | | | | |
| – | Sidecar baseline (`run.sh window`) | iPad | – | | | | | |

If macOS asks for a permission for the probe (Accessibility, Input Monitoring or anything new on 27.3), allow it and
note its words. It is the probe's own grant, not Sill's. Remove it afterwards in System Settings › Privacy & Security.

## What is uncertain in the descriptor

- **Apple's own touch displays may not speak HID digitizer at all.** Apple's built-in trackpads use a multitouch
  protocol of their own, not these usages. If its touch displays do too, no descriptor here can pass, and the
  verdict is NOTHING or MOUSE. This is the biggest unknown.
- **`displayUUID` is not documented by Apple.** Several other projects report on GitHub that macOS 27 ties a touchscreen
  to a display by it, for a virtual touchscreen too, and this Mac's window server (27.3.1) has the texts that go with it.
  An update could change it.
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
- **Transport.** Virtual for the touchscreens, which is what they are; USB for the pen and the touchpad.
- **The probe's own app.** `NSIsTouchNative` is YES, so macOS should hand the probe real touches rather than emulate a
  mouse for it. Its category is developer tools, not games, so macOS's game rule does not apply.

## Safety on Noah's Mac

- The probe makes a device only under `--send`, which only `run.sh trials` passes. `trials` refuses a build without
  the entitlement, and refuses below macOS 27.3 unless given `--anyway`.
- One device exists at a time, and only for its trial. It is removed after its last step, on Esc, ⌘Q or Ctrl-C, and when the
  probe exits, as every IOHIDUserDevice is.
- The touches aim at the probe's own window. While trials run, every display is covered by the probe's windows, so
  a touch that macOS places elsewhere lands on the probe rather than in another app. The menu bar and the Dock are
  not covered: the global monitor notes anything that lands there.
- No agent runs it. AGENT-RULES rule 6: making a virtual device and its input is Noah's step, on his word.
