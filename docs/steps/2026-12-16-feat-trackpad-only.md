**Trackpad Only: an iPhone or iPad as the Mac's trackpad and keyboard, with no picture (2026-12-16, branch
`feat/trackpad-only` from main at 43765e5).** Issue #551: the Mac is on a TV, and the device is its remote.

## What it does

- Device: Settings › Trackpad Only (above Touch Mode) puts `TrackpadOnlyScreen` in the stream screen's place: the whole
  screen is the pad, with the key row, the keyboard, the Mac's name and Show Picture, which ends it. The switch
  (`Sill.trackpadOnly`) is the device's own and is remembered. With a Mac that does not take it the row is dimmed
  ("Update Sill on ‹Mac›…").
- Wire, additive: `WindowList.trackpad` (1), kind 51 `TrackpadOnly` (device → host, `on`), and `InputEvent.nudge`
  (kind 8), a movement in fractions of the width of the display the pointer is on. Both go only to a Mac that says
  `trackpad` 1 or more.
- Host: a connection that said `on` gets none of the picture's messages, and counts for no capture, no rate and no
  away quality; with no other device showing a picture the capture ends. Other devices' pictures go on. Its nudges move
  the Mac's pointer from where it is, across displays (`TrackpadPointer`, pure); its clicks, scrolls and gestures land
  at the pointer. The lock's rules come first, as for any device's input.

## Decisions

- The Mac sends nothing back about the pointer, the issue's starting point.
- The width alone scales a nudge, so a stroke keeps its direction; on the device the shorter side is the measure, so
  the pointer is as fast either way up.
- Kind 51 is per connection, said again at each connection's first list. A move's new connection has no first list of
  its own in the app, so `finishMove` says it there before anything the link held.
- Off again at once, before the Mac's word that its picture stopped: the Mac now queues a pick that comes while the
  picture stops (`stopping`; it dropped it), and the device asks again for what showed (`trackpadOnlySince`, 5 s).
- Darkening this Mac's screen and Lock When the Last Device Leaves still count a trackpad as a device. A question for
  Noah: darkening a screen someone is watching is likely wrong.

## Verified

- `trackpad-pointer` (new): 35 checks, 19 of 19 mutants.
- A synthetic host on loopback with two displays (`sillclient.py --raw51`, `--input`): frames stopped and the capture
  ended at `on`, and came back after `off` and a pick; a nudge crossed to the second display and a click landed there;
  with a second device on the Desktop, that one went on at 60 fps; a held arrow key repeated; with this Mac's lock in
  force every input was dropped, as any unpaired device's.
- On and off 0 to 0.1 s apart with a pick, six times on that host: the picture came back at 60 fps each time.
- Photos in the layout harness at phone, small phone and iPad mini sizes, and of the settings row both ways.
- iOS Debug and Release for the simulator; `swift build -c release`.

## Untested, for Noah

A real Mac's pointer (a test host posts nothing) and a real device: the speed of the pointer, a drag, two-finger
scrolls, three-finger gestures, the software keyboard over the pad; two real displays; a locked Mac with a paired
device; a move between Wi-Fi, the cable and home while on (read in the code, never run); VoiceOver.
