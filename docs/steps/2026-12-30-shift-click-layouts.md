**Shift-click selects with a Russian, Chinese or any other keyboard selected on the iPad (2026-12-30, branch `shift-click-layouts` from main at 68619031d).**
With a hardware keyboard and Russian selected, a click at a sentence's start and a Shift-click at its end selected nothing. ⌘-click worked,
so it looked random.

**Cause.** A click on the Mac carries the modifiers whose keys are down there. Shift's two keys go to the Mac only while the Mac types the
characters (`ForwardedKeys.characterUsages`, `KeyTyping.keys`): a Latin keyboard. With any other, on a Mac from before key repeat, and while
something is latched on the key row, iPadOS types them and keeps Shift; ⌘, ⌃ and ⌥ always go.

**What changed.** `ShiftClick` (pure, in KeyChords.swift): where Shift is held on the keyboard and is not down on the Mac, its key goes down
just before the button and up after it. In `StreamClient.sendInput`, the one way out of every click, so it holds for the picture, a mouse
and every on-screen trackpad. The input view says whether Shift is down.

**Decisions.**
- Not Shift's key to the Mac as it is pressed: the Mac lets go of it at the first letter typed, and the next click would again have none.
- By the keys the input view hears, not the touch's own modifier flags: the on-screen trackpads and the script's clicks then need nothing.
- Nothing changes where the Mac types: Shift is down there and nothing is added.
- Not for scrolling (Shift and scroll goes sideways on a Mac): that stays as it was with these keyboards.

**Verified.** `shift-click`: eleven keyboards, drags, both buttons, ⌘ with it, the key row's cmd and shift with it, typing in between, and 20,000 random
sessions in which what the device takes to be down on the Mac is compared with the Mac's own `KeyStrokes` after every step; with the rule
taken out it fails. The changed app files type-check, Debug and release. lost-input and repo-rules pass.

**Not verified.** The mutants (19) and the app's build: on this Mac's board. A real keyboard on an iPad.

## Four mutants nothing caught (2026-12-30, evening)

The check passed (640,491) and 15 of its 19 mutants were caught. The four:

- "a second button presses it": every case pressed Shift before the first button. Now: Shift pressed during a drag, then the
  second button. Nothing is added.
- "pressed for good": what the rule pressed for one click stayed remembered, which shows only when Shift is down on the Mac by
  itself later (the key row's): the next click's end let go of it. Now: such a click, then the row's Shift and two clicks.
- "every key a modifier's": any key was kept as down, which no click could show. `down` is asked directly now.
- "a modifier's key lets go of itself first": equivalent, and left out with the reason in mutants.py (the line after the filter
  sets that key whatever the filter did).

After: shift-click 640,496 passed, every mutant caught (18 of 18). The code is unchanged.
