**F1 to F12 in the key row with a Mac keyboard's icons, and a row that always rests with whole keys (2026-12-21, branch `function-keys` from test-build-071 at 2eb97483 with `fix-071-keys-2`, #582, merged in).**
Issue #297. Noah, 2026-12-21, of the mockups: "Can we just add it the same way we add the arrow keys, with it being able to snap
to the F1-# that fits on the screen?" So no fn key: a switch, **Function Keys** (Settings › Keyboard and Dictation › Keys, off
unless turned on, `Sill.functionKeys`), on every device.

**The row.** A phone's key row upright (`PhoneKeyRow.Strip`) is one row of up to 22 caps, esc to shift, then the arrows, then F1 to
F12, and SNAPS: as many caps as fit at 44 pt or wider fill it (never fewer than six), and it rests only with whole ones: esc at
the leading edge, the arrows beside shift, F1 at the leading edge, the next whole group, F12 at the trailing edge. Six caps at 375 pt,
seven at 390 to 430, eight at 440 and on the iPhone Duo's cover (its row is 438 pt: 47.75 pt each; the mockup had seven there). A slide goes one
stop, however hard it is flicked (`rest`, a third of the way decides). Before, Arrow Keys' row stood with 0.6 of the next cap showing to say there was
more; whole caps cannot say it, so a row of 3-pt dots stands under the caps, one a stop, in the room between the rows
(`KeyRowDots`). The halves' key row (iPad, the Duo's inner display, the laptop pose over iOS's keyboard) has the arrows already and gets F1 to F12
as a second page (`Pages`).

**The caps** (`FunctionKey`, `FunctionCapFace`): the icon a Mac's keyboard has had since 2021 over the F number. A **tap** does what
the icon shows; a finger held for half a second is the **F key itself**, down until it lifts, so the Mac repeats it. **Standard
Function Keys** (a second switch under the first, off) turns the two around, as the Mac's own setting of that name does. What is latched on
the row rides either and is spent.

**The Mac's part, additive.** `InputEvent.specialKey(name:modifiers:)` with the twelve names of `SpecialKey`, sent only to a Mac whose window list
says `specialKeys` 1; an older one, and a locked one, is sent the plain F keys, from the touch to the release. On the Mac (`SpecialKeys`): brightness,
Mission Control, Spotlight, dictation and Do Not Disturb are the keys an Apple keyboard sends, 145, 144, 160, 177, 176 and 178 with the
fn flag; the media keys and the volume are the system's own button events (NSEvent `systemDefined`, subtype 8). Where the numbers come from:
this Mac's own `FnFunctionUsageMap` and symbolic hot keys (read, never changed); which of 176, 177 and 178 is dictation, Spotlight and
Do Not Disturb is from published reports, so Noah tries those three. Only dictation needs the streamed window in front.

**Settled on the way.** `KeyRow` took its two layouts apart (`capRows`, `split`) so one row can slide under a hand. A function cap answers at
the lift, not the touch, or a slide that starts on it would press it.

Checks: `phone-key-row` (rewritten: every width from 320 to 700 pt, no rest with a cut cap), `function-keys`, `special-keys`, and the
wire, lock, pointer, composition and Settings ones extended; the gate `Scripts/special-keys-check/live.py` on two synthetic hosts.
Photos: `Scripts/harness-photos/function-keys-duo.cases`.
