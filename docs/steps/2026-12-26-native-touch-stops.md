**Native Touch stops clicking: found in macOS's own log. A tap in a window's title bar can begin a window drag after the finger has lifted, and macOS then takes touches away until something outside that app gets a click. Not fixed here: this adds what says so next time (2026-12-26, branch `native-touch-stops`, stacked on `native-touch-next` at 2928cced9, pull request #720).**

Noah, 2026-12-26 about 02:22, on his iPhone Duo with test-all-1225 (eaa5c4f8d): "while testing 2, Native Touch stopped working
altogether on Chrome. I pretty much couldn't click anything, and the only thing that allowed me to get some level of touch back was
switching to the virtual display and touching the Photos app. … It could be related to me bringing up the keyboard."

## The cause, measured

The window server writes each finger it hears of, "Cancelling" when it takes a touch away from the app under it, and packed records
of its events, to the unified log. Read for 2026-12-25 20:26 to 2026-12-26 02:42, some 1,700 touches:

- **The fingers reached macOS whole.** At 02:20:22 to 02:20:24, where nothing clicked, all four taps are there, 60 to 120 ms long.
  macOS cancelled each 1 to 4 ms after it LANDED, before the device could have said how it ended. So it is not a cancel of the
  device's, and not the keyboard.
- **It cancels while it believes a window is being dragged.** A drag's begin and end are appkit-defined events 20 and 21 in the
  packed records (known by some 50 ordinary drags, which begin as a finger moves and end as it lifts, or with the mouse). Every long
  run of cancelled touches lies between a begin and its end, or a begin with no end yet.
- **The drag is a ghost.** Its begin comes just after the finger LIFTED (eight measured: 7, 7, 7, 9, 9, 10, 20 and 360 ms), each
  time after a tap 5 to 45 points below the top of a window (a title bar, a browser's tab strip). macOS then waits
  for a finger that is not there. Most likely the app asks for the drag as it gets the tap's press, which macOS hands it only at
  the lift; that part is a reading, not a measurement.
- **What ends it:** a mouse press outside the dragged app, 7 of 7: three in the Mac's menu bar (window 14297, 1512 × 33 at the top), four in
  another app's window; twice (02:31:50, 02:34:15) a touch on another app's window that brought
  it forward. 74 presses in the same app's windows and a touchscreen made again did not, nor did eight touches in Photos' picture at
  02:33. Two more ghosts began with a mouse button, not a finger.
- **A second way in**, seen once (2026-12-25 20:30:36, an earlier build): the touchscreen was made again under a finger that was
  dragging a window. Since `native-touch-next` no touchscreen is made again because of a window's move while a finger is down.

| ghost began | the tap before it | touches lost | until |
|---|---|---|---|
| 12-25 23:35:54 | Chrome, the tab strip | 30 | a click in another app's window, 23:36:53 |
| 23:46:42 | Chrome, 635,50 | 35 | the same, 23:47:43 |
| 23:50:01 | Chrome, 870,65 | 25 | the same, 23:50:30 |
| 12-26 00:25:18 | another app, 1020,75 | 65 | a click in the menu bar, 00:26:36 |
| 01:19:00 | another app, 2710,45 | 4 | no end in the log; touches answer again at 02:06:04 |
| 02:19:13 | Chrome, 820,65 | about 80 | a touch on another window, 02:31:50 |
| 02:32:37 | Chrome, -595,65 | 52 | a touch in Safari's window, 02:34:15 |
| 02:39:15 | Chrome, 820,55 | 118 | a click in the menu bar, 02:43:59 |

## Every way a tap can reach the Mac and not click

On the device: (1) iOS cancels it: `StrokeObserver.touchesCancelled` and `reset` (InputOverlay.swift), sent as `cancel`. The view's own tap, pan
and hold cancel the VIEW's touches, which Native Touch does not use: the observer hears every touch, takes none, and cannot be
prevented. (2) The stroke began as Direct Touch's because the list did not say 2 (`NativeTouchStroke.begins`), and is that to its
end. (3) It landed off the picture (`normalized`, nil), and nothing is sent. (4) The Pencil's tip is on the glass (`palm`).

On the Mac (`StreamCoordinator.tookTouches`): (5) an unpaired session (`touch.refused`). (6) The tap woke the display. (7) Another app's
window covers the streamed one there, the window is on its way from another Space, or a key or button is held (`in.away`). (8) `NativeTouchState`: a second
device's finger, one that was down when the touches were taken back, a landing past the display's edge, a wait longer than 0.5 s for the
touchscreen, a device quiet for 0.7 s. (9) `IOHIDUserDeviceHandleReport` fails (`touch.reportFailed`). In macOS: (10) the ghost drag. None of
(5), (7) and (9) is in the log of that hour, and (10) is there.

## What this adds

- The log's one line a second has `touch.landed`, `touch.lifted` and `touch.cancelled` beside `touch.frames` (`NativeTouchTally`), of
  what macOS was told.
- "Native Touch: a touch from ‹device› was cancelled by the device, so macOS makes no click of it.", once a touch, only when every
  finger of it was (`NativeTouchState.Effect.cancelled`). What the Mac takes back itself does not say it.
- `Scripts/touch-check/macos.py`: what became of each touch, and the ghosts, read afterwards from macOS's log. It asks no permission.
- A Debug build of the app prints one line a touch, beginning "picture:", which the keyboard trap's record takes as it is
  (pull request #718): native or why not, where, lifted or cancelled, how long, the keyboard, where the picture's top is.

**Not built: the hidden `SillNativeTouchTrace`,** a monitor listening for the mouse's press within 200 ms of a tap. In four stretches where taps
worked (17,742 touch records given to apps) the window server has 7 mouse presses in all, none in the three stretches without the
pointer: the click of a touch is made inside the app it is given to. A monitor would have said "no click from macOS" for every tap that worked.

## For whoever mends it

Nothing of Sill's code makes the ghost, so nothing was changed. Two ways, neither tried on a Mac: a press of Sill's own in an invisible window of
its own after a tap near a window's top (what ended seven of seven was a press outside the dragged app), or a tap there sent as Direct Touch's
click. Each is a posted input that only a trial on Noah's Mac can prove. It is also a report for Apple.

## Verified, and not

`native-touch` 312 cases (26 new), and macos.py's selftest (10; five changes made to it by hand, each caught); all 105 mutants' patterns match (9 new); the
changed files typecheck, the app's in Debug and Release. Not run, for a quiet Mac: the mutants, the release build, the loopback gate
(one verdict more), run-all, an iOS build. The packed records' form was read off, not documented, and is macOS 27.3.1's.
