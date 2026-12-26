**Every place that drops a device's input says so: a counter in the log's one-second line, and once a session a line in words (2026-12-26, branch `silent-paths` from main at 8ac07f8).** On the night of 2026-12-26 a
fault in Native Touch took hours to find: the Mac counted the touches that came (`touch.frames`) and nothing of what became of
them. This branch goes through the whole way of a device's input, on the Mac and on the device, and gives each way out that drops
something a counter. Where the person would only see that nothing happens, one line says why, the first time in a session. Nothing
a person sees changes, no input behaves otherwise, nothing runs while none comes.

**What is where.** `LostInput` (each way: its counter, its line or none; `LostInputBook`, once a session), `LostInputs` (counts and
prints from any thread; a session's lines are forgotten as it begins and as it ends), `UnsentInput` on the device (a Debug build's
console alone). `docs/BUILD-AND-RUN.md`, "Where input goes nowhere": the 80 counters on the input's way and what each means.
`Tests/checks/lost-input`: `scan.py` finds every `return`, `continue` and `break` of 59 functions (174 of them) and fails on one that
neither says what it drops nor stands in `passes.txt` with why nothing is lost there. `Scripts/lost-check/live.py`: the loopback gate.

**The places, by main's lines at 8ac07f8.** On the Mac 84, of which 49 counted nothing (six of those had a line or a summary of their
own); on the device 30, all silent. Counted already, and left as they were: the lock's refusals (`in.locked`, `lock.refused`), a device
no longer served (`in.revoked`), a waking press (`disp.heldPress`), a window in a Space no screen shows (`in.away`, which has a line
now), keys with no Mac key (`in.unknownKey`, now with a line), dictated corrections, controllers refused or too many a second, a menu
or an unlock refused, `touch.refused`, `touch.skipped` and `touch.reportFailed` (with lines now). `ptr.mac`, the pointer handed to the
Mac, drops nothing.

New on the Mac (C StreamCoordinator, I InputInjector, N NativeTouchPolicy):
- `in.undecodable`: C 2825, 2848, 2855, 2862, 2865, 2892, 2915, 3083, 3091, 3127, 9629, I 1084: a message that does not decode.
- `in.unknownKind`: C 3102. `in.noPlace`: C 2876, 2898: nothing streams (a key with no target is this one).
- `disp.heldRelease`: C 2865, 2892: the release of a press that only woke the display.
- `in.switched`: C 4131, 4138: held for an app coming forward as another source was picked.
- `win.forwardUnlooked` 5126, `win.forwardUnlisted` 5129, `win.forwardSoon` 5148, `win.forwardCovered` 5157 to 5165, `win.forwardLate`
  5172: a click goes, and may do nothing but bring its window forward, or land on what covers it.
- `in.gestureTooMany` C 2922 and `in.gestureNothing` C 8825 (each had words, no counter).
- `in.noEvent`: I 323, 396, 447, 692, 736, 788, 833, 1031, 1139: macOS made no event. `in.noAccessibility`: I 1168 (a line every 30 s, no
  counter, while `in.pointer` went on counting what macOS dropped).
- `in.notFinite` I 540 and 315; `in.pinchClosed` I 315: a pinch that rests a second is ended here, and its rest did nothing.
- `in.inputSourceNothing` I 1094, 1098, 1110. `in.penOther`, `in.penNothing` I 471: PenTablet gave nothing to post.
- `touch.barred` N 274, `touch.notReady` N 279, `touch.otherDevice` N 283, `touch.outside` N 303, `touch.same` N 315, `touch.takenBack`
  N 341; `touch.covered` and `touch.held` C 9283 (one `in.away` for three causes; it still counts); `touch.noScreen`
  VirtualTouchscreen 149.
- `pad.tooMany` PadHub 87, `pad.noDevice` VirtualPads 122.

New on the device, a Debug build's console, each once a session (O InputOverlay, T TrackpadView, S StreamClient): off the picture
(O 422, 439, 561, 1087, 1215); a palm or three fingers (O 322, 412, 437, 472, 475, T 664, 670, 675, 717); no picture yet (O 688, 726); a
scroll while another is open (O 784, 795); a pinch this Mac does not take (O 607, 611, T 763, 775, S 5247); a language or a function key
it does not take (S 5249, 5251); a gesture (S 5359); fingers to a Mac without Native Touch (S 5445); a stroke that begins while the
Mac's touchscreen is not there and so goes as Direct Touch (O 554); no session (SessionLink 231, where a typed key ended without a
word); and a touch that something over the picture had, with that view's name (the touch controller, a sheet, the trackpad in Trackpad
mode; FullRate's watch, which hears of every touch). A hardware key had its `hwkey:` line already.

**Decided here.** A move, a scroll and a release are counted and never said: the line waits for a press, a key or text. The lines name no
device, as the brief's own example. A session is a connection. What belongs to no device's session is said once a run. The
counters of what was counted before keep their names.

**Not seen by the scan.** A drop with no way out of its own (an `if` without its `else`): the cases that stand for one are held by
"every case is used". Functions it is not told of (`PATHS`): the key repeat's end (KeyRepeat), which is the Mac's own, and what
`PadHub`'s policy and `MenuMirror` refuse, which they count and tell the device.

**With #721 (`native-touch-stops`).** Tried with `git merge-tree`: two conflicts, both small. (1) NativeTouchPolicy.swift, `took`'s last
guard: `else { if !off { lose(.touchSame, session) }; return taken }`. (2) StreamClient.swift, `nativeTouchLink`: `begins:` from here
(`nativeTouchBegins`), `whyNot:` from there. Then the check fails until its new way out, `if waits(…) { return [] }`, stands in
`passes.txt` ("waits for the touchscreen being made"), and `NativeTouchState.made` in `lost-input/main.swift` takes its `at:`; and
its new silent drop, fingers that waited too long (`forgetWaiting`, and `waits`' own `waiting = nil`), wants a
`lose(.touchNotReady, w.session)`. #721's `touch.landed`, `touch.lifted` and `touch.cancelled` say what macOS was told; these say what it
was not: `touch.cancelled` less `touch.takenBack` is what the device cancelled itself. #721's rows go into the table as well, or the
check says they are missing. #721's own Debug line for every touch stays beside `UnsentInput`'s.

**Verified.** The Mac's and the app's files type-check (the app's in Debug and Release). `lost-input`: 6 of 6 rules, 101 checks, and
the 26 mutants of what the scan reads all caught. MORE

**Untested for Noah.** Nothing here needs a hand. A session's log should read as before, with a few new words in the one-second line.
