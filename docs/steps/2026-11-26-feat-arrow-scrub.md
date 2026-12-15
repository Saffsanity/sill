**Moving the Mac's text cursor from the full key row and the space bar (#438, PR #441, 2026-11-26).**

On the full key row (iPad and open iPhone Duo), slide across the arrows to move by character and line.
On the software keyboard, hold the space bar and slide. The phone's scrolling key row still scrolls.
Both gestures send ordinary arrow keys. The Mac and the wire are unchanged.

**Review, 2026-12-16.** Noah asked to keep the first step at the touch and put both gestures behind one
switch. Slide to Move the Cursor is in Settings › This iPad (This iPhone) › Keys, on unless turned off.
Off, the full row uses the same plain arrow caps as before #441 and the space bar sends no arrows.

- `ArrowScrub` sends the down at the touch as `HeldCap` does. Only the Mac times repeat. Lifting or
  cancelling releases the chord. At 8 pt it comes up and the rest of the slide takes over, including
  travel delivered with the lift. The first down spends the latch, and each step carries the same
  modifiers. The space bar has no initial down or threshold and spends a latch only if a step went out.
- `ArrowScrubCap` tracks one touch in window coordinates, including a cancellation. Changing the switch
  releases a held cap. `InputOverlayView` checks the same preference for the software keyboard.
- The original version was tried on an iPhone Duo with Screen Recording active. The review changes
  were checked with the iOS Simulator Debug build and the Swift checks, including 4,000 seeded gestures
  against `KeyStrokes` and a hold through the first `KeyRepeat` repeat followed by a slide.
