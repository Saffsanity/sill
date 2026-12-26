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
  `TextFieldLift.Moved` (pure) keeps whose pane is moved and how far, `TextFieldLift.moved` is the app's one, and
  `TextFieldInView` writes it at every change of its move and as its pane goes.
- `InputOverlayView`, `TrackpadSurface` over the picture and `PictureTouchSink.Sink` ask it in `point(inside:with:)`: a touch
  in the rows that left the pane is not theirs, and goes to what is drawn there: the bar's buttons, or nothing in the margin.
- No switch: nothing a person would want the other way.

## Verified, and not

- `Tests/checks/text-field-keyboard`: 126 checks (20 new: the rows, Noah's Duo, whose move counts, the wiring of the three views).
- Scripts/harness-photos/lifted-touches-duo.cases: the hit test a tap runs (`-SillHitTest`), at Apps, Keyboard and Settings in the
  bar, the margin and the picture, with the picture up and not, in Direct Touch, Trackpad mode and under the touch controller.
