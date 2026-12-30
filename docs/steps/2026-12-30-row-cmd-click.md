**A key tapped on the key row goes with a tap on the picture (2026-12-30, branch `row-cmd-click` from main at 68619031d).**
Tap cmd on the key row, then a second file in the picture: the Mac got a plain click, the first file was deselected, and cmd stayed
lit, so the next letter went out as a shortcut. Settings says a locked key stays on "for every key and click".

**Cause.** A pointer event has no modifiers, so a click needs the modifier's own key down on the Mac. The on-screen trackpad presses
it round its clicks (`TrackpadSurface.pressModifiers`); the picture's clicks all go out through `InputOverlayView.sendPointer`, which
read nothing of the latch. Two comments in the stream screens said it did.

**What changed.** `ClickModifiers` (pure, in KeyChords.swift): the latched modifiers' keys down before the button and up after the last
button is up. `sendPointer` asks it, so a tap, touch and hold's right click and drag, a mouse's click and the Pencil's (as the mouse) all
have it. Also there: a modifier held under a finger on Sill's own keyboard counts for a tap on the picture as for one on the trackpad
(`hands`); before, only after half a second.

**Decisions.**
- The latch is spent as the button goes down, as a held cap's is, not at the release as on the trackpad: a key tapped during a drag then waits
  for the next use.
- The trackpad's own code is untouched.
- What a hardware keyboard holds down is said with each key, since the Mac lets go of a modifier a key leaves out.
- Not the Pencil as a pen (Pencil Pressure on, off unless turned on), Native Touch or scrolling: none of them is a click. A stroke
  that takes cmd is a drawing question of its own.

**Verified.** `click-modifiers`, 39 checks, each click judged by the Mac's own `KeyStrokes`; with the modifiers left out as before, 16 of them
fail. The changed app files type-check, Debug and release. lost-input and repo-rules pass.

**Not verified.** The mutants (12) and the app's build: on this Mac's board. A tap on a real device.
