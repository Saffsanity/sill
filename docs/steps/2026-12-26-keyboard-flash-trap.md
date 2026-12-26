**A trap for the keyboard's flash: the Debug record learns to show it; it finds nothing by itself (2026-12-26, branch `keyboard-flash-trap` from main at 91220be).**

Why: Noah has seen the keyboard flash on his iPhone Duo since 2026-12-21, and three causes were named and each fell
(docs/steps/2026-12-23-keys-flash-holder.md, and docs/steps/2026-12-25-keyboard-flash.md on branch `keyboard-flash`). The record
Sill keeps on his Duo (`KeyboardRecorder`, Documents/keyboard-flash.log, Debug builds) has no sign of what he sees, and nothing
in it says which moment he saw. So: no fourth guess. This makes the record able to show it.

**What is known, and whose word it is.**
- His recordings of 2026-12-21 (two, every frame looked at then): a second copy of the keyboard's letters alone, still, at the
  screen's top left corner, for 2 to 4 frames of 60 as the keyboard opens, the Duo open flat, upright and on its side. He: Notes
  does not do it, "its something sill is doing". That is the only time anyone but he has seen it.
- His words since, each without a picture: 12-22 on the build with the standing hold, "It just did it twice in portrait inside
  screen", "Went to type in a text field"; 12-23 "Saw it once after activating Spotlight and invoking the keyboard in landscape
  inner screen"; 12-24, two counted runs of 31 and 45 openings, "No flashes" and "Done zero"; 12-25 13:30 "We still haven't fixed
  the keyboard flash"; 18:27 "Btw the keyboard flashing thing is in the current build"; 22:31 "Keyboard glitch happened, never
  used PiP".
- Ours, not his: that what he has seen since 12-22 is the same thing as in the recordings (he has not said what flashes: the
  keyboard, its letters at the top, Sill's rows, or the picture behind it); that it comes as a keyboard opens (12-22 and 12-23
  say so, 12-25 says nothing of when); that it is while he types. Not known at all: how long, in which pose on 12-25, with
  which switches (Keyboard for Text Fields and Native Touch were on in the 22:18 and 22:31 launches, by the record and the
  Mac's log), and which of the openings on record he saw anything at. No record holds a mark: he never took the screenshot.

**What could do it, and whether the record as it was would show it.** "No" is what the trap is for. Lines are main's at 91220be.

| What | Where | The record until now | With the trap |
|---|---|---|---|
| First responder given up and taken again (Settings, the Apps list's search, Menus, the tour, a pairing, Full Screen, a new input view) | InputOverlay.swift 2489-2494 (`.take`, `.letGo`), 2440 (`joined`), 2417 and 2408 (`setKeyboard`, `putKeyboardAside`); StreamScreen.swift 837, 1550, 1578, 1918, 1953 | The hold's changes, yes; a change that asks for nothing, no; who else is first responder, no | Each ask before it is made; the first responder at every refresh |
| UIKit gives or takes first responder by itself | InputOverlay.swift 1609 (`becomeFirstResponder` with nothing asked), 1669 | Only where the hold changes | As above |
| `reloadInputViews`, the Keyboard button's swap | InputOverlay.swift 1600-1603 | As "make it the person's", not that or when the reload ran | The ask, then every refresh after it |
| `reloadInputViews` to read where the keyboard is (the Duo's inner screen upright in the laptop pose, or where iOS reports that pose's page: up to 40 in ten seconds) | InputOverlay.swift 2936-2969; asked for at PortraitStreamScreen.swift 318, 363 | No (its reports come as lines of 0 ms with nothing to tell them from iOS's own) | The ask, and the console's `keyboard: reload`, `read`, `looked` lines |
| The input view or its accessory replaced; the assistant's groups emptied and put back | InputOverlay.swift 1685, 1711, 1719-1730 | No | The input view and accessory by name at every refresh |
| SwiftUI makes the input view anew (a turn's other layout, a phone's arrangement, a fold that changes the layout) | InputOverlay.swift 3411 (`makeUIView`); StreamScreen.swift 2080-2092, 2693; PortraitStreamScreen.swift 204-212, 745 | Where the hold changes with it, yes | The input view by name at every refresh; a count of views made |
| The text system told that the document changed (Sill has no hidden text field: the input view is the text input; a forget at every click and key of the row, a trim) | InputOverlay.swift 1497-1510, 1537-1551, 1391-1395, 1475-1483 | No | Counted, the count in the refresh it happened in; a key typed is counted too, never what |
| iOS's keyboard reports drive Sill's layout, which asks again | InputOverlay.swift 2981-3080 (published inside the keyboard's own animation, 3058); 3437-3442 (`isKeyboardShown` a turn later); PortraitStreamScreen.swift 244, 341-350 (the stand-in), 543-549 (a phone's lift) | The reports, yes; what Sill made of them, no | Sill's rows where they are drawn and how much of them shows, at every refresh; the console's `keyboard:` and `keys:` lines |
| The row alone over the keyboard, or the Keyboard toggle, coming and going (they fade; the controls under them go to nothing and come back) | PortraitStreamScreen.swift 269-298 | No | As above, by name: the key row, the key row alone, the toggle, row 1, the bar |
| The picture moved up for a text field (and the touches of #713) | TextFieldKeyboardLink.swift 131-149 (`.offset(y: -lift)`); StreamScreen.swift 2737 | No | The input view's place at every refresh |
| Keyboard for Text Fields raising and lowering it | TextFieldKeyboard.swift 82-89, 121-125; TextFieldKeyboardLink.swift 77-83; InputOverlay.swift 2410 | Yes | And each ask |
| The Duo's pose (a hinge that reads 174.6° while "flat": the layout and the reading of the keyboard both hang on it) | DuoPostureReader.swift 138-145; PortraitStreamScreen.swift 326 (`poseChanged`), 233 (the split) | No | The console's `duo:` lines |
| A scene to the back or the front; another window the key one | iOS's own; Sill makes none key on main | No on main (the record of `keyboard-flash` has scenes, and windows at an opening) | Scenes and key windows as they change; every window at every refresh |
| The picture's layer flushed or failing behind a keyboard that is see-through; the Mac told another size | HEVCDisplayView.swift 396, 432, 559, 718-729; StreamScreen.swift 843, 1029 | No | The layer's state at every refresh; the console's `display:`, `keyframe:`, `viewport:` lines |
| iOS's own keyboard: its two windows, their views, its scene | UIRemoteKeyboardWindow and UITextEffectsWindow, listed by `UIApplication.connectedScenes` | No on main | Every window and the views of the keyboard's, as drawn (presentation layers), at every refresh |
| Dictation, and a switch of keyboard (a label of the keyboard's name over the picture for a second) | InputOverlay.swift 1277-1292, 2325-2343, 2748 | Only as heights | That iOS said the mode changed; the console's `keyboard: change: a switch` |
| iOS counts a hardware keyboard as attached or gone | InputOverlay.swift 2557-2568, 2422 | No while the hold stands (nothing changes, nothing is written) | The console's `keyboard: GameController says` |
| Picture in Picture | PictureInPicture.swift 155-165 | No on main | The console's `pip:` lines; its window among the windows |
| The keyboard's own process drawing before it is placed (what the recordings of 12-21 look like) | Not in Sill's process | No, and no code of Sill's can see it | Only a video sees it: `-SillKeyboardTrapClip 1`, or iOS's own Screen Recording |

**What the trap is.** Only in Debug Mode (the key `debugMode`: the switch of draft #678 where a tree has it, `-debugMode 1`
otherwise), in Debug builds; off, nothing of it listens, runs or writes. Nothing leaves the device.
- `KeyboardTrapRules` (pure): when the display link runs (never with Debug Mode off; only while iOS says a keyboard with a
  height is up, for 1.5 s after the last sign of one, for 2 s after a mark), what a refresh writes (only what changed since the
  refresh before, so a still keyboard writes nothing), which lines of the console go in (never `textinput:` or `hwkey:`, which
  say what was typed), what a trim keeps, a mark's video.
- `KeyboardTrap` (the glue): the display link; the look (public properties only; it asks iOS nothing about the keyboard, no
  input mode and no assistant item, and never moves it); `asked`, called before each of UIKit's calls that move a keyboard;
  the console read through a pipe and written on to where it went; scenes and key windows; the mark.
- From each ask to iOS's next report (a second at most) the trap writes when each turn of the main thread ended, in
  milliseconds since the ask (`turns:`). Why: the one thing counted on his Duo that changed the flash for sure was the main
  thread held still for 300 ms right after the ask (0 of 34 openings on 2026-12-21, 10 of 16 without). A marked opening's
  turns beside an unmarked one's say whether what Sill's main thread does in those 50 to 100 ms is in it.
- **The mark is a screenshot** (`UIApplication.userDidTakeScreenshotNotification`): the side button and volume up, or, set once
  in iOS's Settings › Accessibility › Touch › Back Tap › Double Tap › Screenshot, two taps on the Duo's back with both hands
  where they are. It works in every pose and with every one of Sill's layouts, draws nothing of Sill's, cannot move the
  keyboard, and leaves a picture in Photos besides. Looked at and left: a volume button (an app that is no camera app cannot
  read one: `AVCaptureEventInteraction` needs a running capture session, and the volume's own value misses a press at either
  end and changes the volume); two fingers on the bar (upright on the inner screen no bar shows while the keyboard is up, and
  a finger that lands on Keyboard moves the keyboard).
- A mark writes `MARK n`, the whole look, and keeps the 6 s before it and the 2 s after it at the next trim. Six, not two: a
  person needs a second or two to see it and press, and what led to it came before.
- The trim: until now a record over 400 KB was thrown away whole as Sill opened. Now the seconds round each mark stay (the
  newest marks first, 300 KB of them, the newest whole whatever its size) and the newest 80 KB of the rest.
- **The video.** iOS 27 lets an app record the whole screen, the system keyboard in it, through iOS's own picker
  (ScreenCaptureKit; the SDK's ReplayKit calls are deprecated for it; Apple's "Capturing screen content on iOS"), with a buffer
  of the last 15 s kept in memory. `-SillKeyboardTrapClip 1` asks for it once as the stream screen comes; at a mark the last 12 s
  are written beside the record (`keyboard-flash-<launch>-<n>.mp4`, twelve at most), and nothing at any other time. A picture an
  app makes of its own views never holds the keyboard: it is another process's drawing. Only the Debug build's Info.plist has
  the words iOS shows when it asks (`NSScreenCaptureUsageDescription`).
- Matching a video to the record: both clocks are the device's. A mark's own video ends at the uptime its `clip:` line names,
  and every refresh's line carries its uptime. For iOS's own Screen Recording, started by hand, the record says when the screen
  began to be recorded (the refresh in which `recorded` changes), and one keyboard's rise seen in both gives the rest: the
  first refresh in which its view moved is the video's first frame in which it moves.
- `Scripts/keyboard-record.py FILE` prints each mark as a timeline (seconds from the mark; Sill, ASK, iOS, what the console
  says, each refresh's changes with what was before) and, under "worth a look", what it knows to point at: a view of the
  keyboard's drawn in the top of the screen, a row of Sill's not wholly drawn for a moment, the first responder elsewhere for
  a moment, a new input view, a late refresh, a keyboard iOS showed again with nothing asked. Pointers, never verdicts.

**A lead found while reading, not a proof.** In the record pulled at 22:31 on 2026-12-25, at 22:18:08.051 (lines 3693 to 3696),
with the keyboard up for 19 s and the cursor still in its field by the Mac's log, iOS posted WillChangeFrame, WillShow,
DidChangeFrame and DidShow within one millisecond, from `0,0 0×0` to `0,428 951×241`, with no line of Sill's before them: the only
show among the day's that nothing asked for while a keyboard was up. The keyboard's own window's scene read "in front" there and
"in the background" at every opening that was asked for. What made it, and whether anything showed, the record cannot say. He
was touching the picture then (Native Touch). The reader flags such a show in any record, old ones too.

**Verified 2026-12-26** (a device was connected to this Mac throughout, so nothing heavy ran):
`Tests/checks/keyboard-trap`, 118 checks and the reader's 15 on a sample the check writes from the rules' own lines. Single-file
type-checks, Debug and Release, of every changed file; of `KeyboardTrap.swift` also against the device's SDK, which alone has
ScreenCaptureKit (the simulator's has none, so the video is compiled for a device alone). The 77 mutants' patterns are each
found exactly once in the rules, by text. Two parts run for real on this Mac, outside the app: the console's reader, the
class as the app has it, in a small program (4,001 lines printed from two threads: all heard, in order, all written on to
where they went before, none after it stopped); and the trim on a copy of the record pulled at 22:31 with one mark put in by
hand (351 KB to 82 KB: the mark's seconds and the newest lines kept, a second trim changing nothing). It merges on paper with `keyboard-flash` (#673), `lifted-picture-touches` (#713),
`laptop-keyboard-bar`, `key-row-pages`, `native-touch`, `debug-mode` (#678) and `hdr`.

**The mutants, run 2026-12-26 04:33 by the unattended queue:** 74 of 78 caught. The four that lived (K1, K2, K3, K5) each let a
line of what was typed, of a key or of the clipboard past `Console.never`. No such line ever got into a record: no beginning in
`Console.prefixes` lets one in either, so `never` was a second lock nobody had tried by itself. The check now tries it with
beginnings that would let them in (`takes(_:beginning:)`), names the five words itself, and has a mutant for each: 80 in all.

**Not verified:** anything on a device or in a simulator. In particular, by nobody yet:
that the display link's looking does not itself keep the flash away (on 2026-12-21 a probe that looked at every frame made it
rarer: `-SillKeyboardTrapFrames 0` leaves the link out); how often the link fires on the Duo (it asks the screen for no rate);
the console read through a pipe on a device; the video (iOS's picker, what it costs, whether iOS stops it as Sill goes to the
back, which it likely does without a background mode Sill does not declare).
