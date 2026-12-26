**Sill Touch Probe: a small test app that imitates a hardware touchscreen, for Noah to run on macOS 27.3 (2026-12-20, branch `touch-probe` from main at 43765e5).**
Noah, 2026-12-20, top priority: "Can't we just imitate a hardware touchscreen?" That is route B of the native-touch
plan (sill-handoff/next/native-touch/PLAN.md, to become docs/native-touch-plan.md). Route B is a virtual HID
touchscreen, a multi-touch digitizer, that macOS takes as a real one. Nothing documents that macOS does: on 27.2.1 a
real USB touchscreen gave apps no direct touches, and Apple names only its own touch displays and Sidecar. Only a run
on 27.3 can settle it, so this branch builds the probe and leaves running it to Noah.

## What it adds

- `Tests/touchprobe/`, a tiny Mac app, Sill Touch Probe (`me.saffer.sill.touchprobe`). It is never part of Sill.app
  and nothing in `Sources/` uses it. Its README covers signing, the commands, what each outcome means, the table to
  fill in, and what is uncertain in the descriptor.
  - `Descriptors.swift`: four HID descriptors (touchscreen, the same presented as built in, pen, touchpad), the reports
    they take, and a parser that reads a descriptor back.
  - `Script.swift`: the tap, the drag and the pinch, aimed at the probe's own window as fractions of the display.
  - `Sender.swift`: the device, made with CoreHID's `HIDVirtualDevice`, and what the I/O Registry shows under it.
  - `Probe.swift` and `main.swift`: the windows, and everything they log.
  - `Report.swift`: each step's verdict and what the run means for Sill.
  - `selftest/main.swift`: the pure self-test.
  - `run.sh`: build (ad hoc, or `--sign` with the entitlement and the development profile, checked the way
    `Scripts/make-app.sh` checks Sill.app's), selftest, trials, window, displays, clean.
- docs/LAYOUT.md and docs/BUILD-AND-RUN.md name it.

## Decisions

- **One app, two modes.** `--send` makes a device and plays the script into the app's own windows. Without it, the
  window only listens, which also serves as a Sidecar baseline. One process knows its window's frame and logs both
  sides of each step with one clock.
- **CoreHID's `HIDVirtualDevice`** (macOS 15, in the 27.0 SDK), not IOHIDUserDevice as draft #548 uses. The brief
  named it first. It answers get and set report requests through a delegate, and the probe logs every request.
- **Every display is covered** by the probe's borderless windows while trials run. A touch that macOS maps elsewhere
  then lands on the probe and says where, instead of clicking in another app. A global monitor catches the menu bar
  and the Dock.
- **Four kinds, compared.** The plain touchscreen is the brief's. The touchscreen-builtin variant adds the public
  `Built-In` and `DisplayIntegrated` keys and SPI transport, since no public property binds a HID device to a
  display. The pen and the touchpad are the brief's comparison.
- **Nothing needs the 27.3 SDK.** `NSWindow.disablesDirectTouchSystemGestures` (27.3) is only looked up at run time,
  never set. `NSScreen.touchCapabilities` is macOS 27.0 and sits behind `#available`.
- **`trials` refuses** a build without the entitlement, and refuses below macOS 27.3 unless given `--anyway`.

## Verified, and not

Verified on 2026-12-20, through heavy.sh, on this Mac (macOS 27.2.1, Xcode 27.1, the macOS 27.0 SDK):
- `run.sh build` compiles the probe with no errors or warnings. It is signed ad hoc as `me.saffer.sill.touchprobe`.
  It was never launched.
- `run.sh selftest`: 116 cases pass. They cover:
  - each descriptor read back by an independent parser: five finger collections, the bit offsets, the extents, the
    physical size, the feature reports;
  - a hand-written known frame;
  - two contacts, one lifting, packed and read back field by field;
  - the pen's bits and pressure;
  - the builder's signed encodings;
  - the script's frames and timings;
  - the window-to-display mapping;
  - the report's sorting of made-up events into each verdict, and the "what it means" lines.
- The signing checks refuse correctly before anything compiles:
  - with no profile at all;
  - with each of the two profiles on this Mac (both are Sill's Developer ID profiles, so both fail as the wrong App
    ID).

Not verified, by the rules (AGENT-RULES 6): the window was never opened, no device was made, no touches were played,
and no permission was asked for. Whether macOS 27.3 takes the device, which display it maps to, and what it asks
for are what Noah's run is for. The signed build waits on a development profile for the probe's App ID, which does
not exist yet.

## For Noah

The README's "The two commands" and "Signing". In order:
1. The portal: about 5 minutes, once.
2. `run.sh build --sign`: about 20 s.
3. `run.sh trials`: about 80 s, hands off.
4. Optionally `trials --displays <Virtual Desktop ID>` while Sill streams to its Virtual Desktop, and `window` over
   Sidecar.
5. Fill in the table.

## 2026-12-25: repaired, on Noah's word, before it was ever run

Noah, 2026-12-25: "You may repair the test app and create its app ID and development profile in your Apple developer
account." What a touchscreen must say of itself, found by reading Apple's published driver (IOHIDFamily's
IOHIDEventDriver.cpp), this Mac's own texts (27.3.1) and other projects' public write-ups:
- `displayUUID`, the display's UUID as text: without it the window server turns the touchscreen away.
- Touch Valid 1 on every contact, its lift included: a finger, not a hand (the Dock takes fingers alone).
- `DigitizerCollectionDispatch`: a report's fingers reach macOS as one frame, not as an event each.
- A contact ID never 0 (an empty slot would lift that finger) and below 30; contacts first in the report, no gaps.
- No report before macOS has put its event service on the device: earlier ones are dropped silently.

New: five taps that measure where touches land, a touch taken back, Sill's Virtual Desktop in the same run, the lock
screen's run (`run.sh lock`), macOS's own words about the touchscreen in the report, a `clean` that leaves nothing.
A NOTHING result no longer reads as the end of the road unless macOS says it took the touchscreen.

At Apple: the App ID `me.saffer.sill.touchprobe` was made with the API. The API cannot tick HID Virtual Device, and no
Mac is registered in the account, so the box, this Mac's registration and the profile are Noah's.

Verified 2026-12-25 (macOS 27.3.1, Xcode 27.1): `run.sh selftest`, 145 cases; `run.sh build` compiles. Not verified:
everything about touch. No agent opened the app or made a device.

Later that day the device moved from CoreHID's `HIDVirtualDevice` to IOKit's `IOHIDUserDevice`, which Sill's game
controllers use and its touchscreen will: the descriptor and the reports are byte for byte the ones of
`Sources/SillHost/TouchscreenReports.swift` on branch `native-touch`, compared by a small program, so what the trials show
holds for Sill.
