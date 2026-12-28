**With the keyboard up for a text field, the bar's buttons answer again: the picture moved up over them takes no touch there (2026-12-25, branch `lifted-picture-touches` from main at 6f4f3c6).**

Noah, 2026-12-25 22:18, on his iPhone Duo sideways, in Native Touch, on a test build of main with tonight's drafts: "When I bring up
the keyboard the entire UI including the keyboard dismiss button becomes unresponsive." And at 22:30: "The keyboard button works in
Direct Touch mode but seems way laggier."

## The cause

Keyboard for Text Fields moves the picture up on a screen on its side so that the field just tapped shows over the keyboard
(`TextFieldInView`, `.offset(y: -lift)`; docs/steps/2026-12-21-text-focus.md). The views over the picture that take touches move
with it: the input view, Trackpad mode's pad, the touch controller's sink. On the Duo sideways with a field at the picture's
foot that is some 230 points, more than the bar is tall, so the input view's first rows lie over the whole bar. They are not
drawn there (the pane clips them), but a clip does not clip hit testing (HEVCDisplayView's note of 2026-10-28 found the same
for the zoomed picture), and sideways the pane comes after the bar, so it is asked first. Every touch on the bar went to the
input view, at a place of the picture nobody saw.

- **Direct Touch:** the touch was a click on the Mac. The Mac's cursor left the text field, and the rule put the keyboard away
  0.4 s after the Mac said so (0.12 s after the click): the Keyboard button seemed to work, half a second late. His record of
  22:29: both keyboards a text field brought up went away as "the cursor left the text field" (22:29:43.408, 22:29:48.491), 0.41
  and 0.48 s after the Mac's "Text focus: none", each after a click the Mac counted (`in.pointer 3`); the two after them, brought
  up and put away by the button itself, are "the Keyboard button", 70 and 74 ms from the tap to iOS's will-show, 32 and 34 ms
  to its will-hide, as in every launch on record.
- **Native Touch:** the touch was a finger on the Mac (`touch.frames`), which took the cursor nowhere, so the keyboard stayed
  and nothing on the device answered. Before 2026-12-25 20:32 a finger's lift did not count as the person's click, so no
  keyboard came up by itself in Native Touch and the picture never moved there.

On main since Keyboard for Text Fields (off by default); upright the picture does not move.

## The change

- `TextFieldLift.takesTouch(at:lifted:)` (pure): a view moved up with the picture takes a touch only where it still shows.
  `TextFieldLift.Moved` (pure) keeps how far one pane is moved; `TextFieldInView` has one for its own pane, writes it at every
  change and hands it to the views in the pane (`\.movedPane`; Trackpad mode's pad by its link to the picture, `TrackpadFollow.pane`).
  Upright there is none.
- `InputOverlayView`, `TrackpadSurface` over the picture and `PictureTouchSink.Sink` ask it in `point(inside:with:)`: a touch
  in the rows that left the pane is not theirs, and goes to what is drawn there: the bar's buttons, or nothing in the margin.
- No switch: nothing a person would want the other way.

## Verified, and not

Verified on 2026-12-25 (macOS 27.3, Xcode 27.1, the agents' iPhone Duo simulator on iOS 27.1):
- `Tests/checks/text-field-keyboard`: 126 checks (108 before: the rows, Noah's Duo, whose move counts, the wiring of the three
  views). Its mutants, 55 of 55 caught, the six new ones (T1 to T6) among them. `repo-rules` 13 of 13.
- `Scripts/harness-photos/lifted-touches-duo.cases`, the hit test a tap runs (`-SillHitTest`, which the zoom's work had made)
  at Apps, Keyboard and Settings in the bar, at the margin under the bar and at two places on the picture:

  | | main 6f4f3c6, the picture up | this branch, the picture up | either, the picture not up |
  |---|---|---|---|
  | Direct Touch | all six: `InputOverlayView` | four: the bar; two: `InputOverlayView` | the same as this branch's |
  | Trackpad mode | all six: `TrackpadSurface` | four: the bar; two: `TrackpadSurface` | |
  | the touch controller on | all six: `Sink` | four: the bar; two: `Sink` | |

  ("the bar" is the hosting view, as wherever SwiftUI's own controls answer.) The photos are the same pixel for pixel, 5 of 5:
  nothing drawn changes.
- The app builds for the simulator (Debug). `git merge-tree` into the evening's test tree (test-all-1225), `native-touch` and
  `keyboard-flash`: clean.

Not verified: anything on a real device (three steps for Noah in the pull request, a minute the first); the touch rig
(Tests/touchrig, in no gate: it compiles `InputOverlay.swift` and `TrackpadView.swift` with `TextFieldKeyboard.swift`, where
the new rule is, so by reading it still builds).

A cold simulator: the first launch after a boot found the Duo still closed (its window 466 points wide), so the cases file
begins with a launch that only warms it up, and asks its hit tests 4 s in with the photo at 7.

**2026-12-26, a review of this branch: one move for the whole app, where an iPad can show two of Sill's windows.** As first
written `TextFieldLift.moved` was one static for every window. Asked as the views ask it (f5b86d5e2's own rule): with window A's
picture up 230 points, a touch 100 points down window B's picture was nobody's, though B had not moved, in B's sideways and
upright layouts alike; and when B's layout came after that (a turn, a resize, a new window) it wrote 0, so A's bar went dead
again. Now each pane has its own (above). The check has both cases with two panes, the wiring as text, and that no such static
comes back; T3 to T6 are new for it.

Run on 2026-12-26 with that in: 127 checks, 55 of 55 mutants, and the hit tests above on the agents' Duo again, the same table: the
bar's four points the bar's, the picture's two the input view's, the pad's and the sink's. It merges by itself with #671, #673, #675,
#718, #720, #721, #723 and the test tree of that day. Two windows on an iPad: by the check and the code, not seen.
