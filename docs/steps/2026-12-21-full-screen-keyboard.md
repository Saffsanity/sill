**The keyboard in Full Screen by a swipe in from the right edge, the controls staying hidden (2026-12-21, branch `full-screen-keyboard` from test-build-071 at 2eb97483 with `fix-071-keys-2`, #582, and `fixes-071-ios`, #586, merged in).**
Issue #528: in Full Screen the only way to the device's keyboard was to bring the controls back first. Noah, 2026-12-21, of four mockups: "C
would be my choice". On unless turned off: **Swipe to Show Keyboard** (Settings › Picture and Display, with Full Screen's rows,
`Sill.fullScreenKeyboard`).

**The swipe** is the left edge's own recognizer and rule (`RevealEdgePan`, `EdgeSwipe`) counted from the right edge: a finger that
lands within 16 pt of it and sets off to the left. The left edge has 24 pt; here the Mac's scroll bars are, so it is as narrow as
Noah's own swipes allowed (docs/full-screen-plan.md, "The keyboard's swipe, from the right edge": the table, and what it costs).
A scroll bar is dragged up or down or tapped, and all of that goes to the Mac whole, in order, held for 8 pt at most. The corners
are iOS's. The swipe in from the left edge and the shake are as they were; both work with the keyboard up.

**With the keyboard up**: one row of keys over it, its last key the Keyboard key, lit. Upright the picture moves up, whole; on its side the
keyboard covers its lower part (both as in the mockup). The row on the iPhone Duo's cover has six keys and the Keyboard key, as that
display's own row has them; on its side and on the inner display the arrows too. Nothing is resized on the Mac for it.
Half folded, the row stands under the fold where iOS's keyboard leaves it room, over the fold for the emoji and Pinyin ones, never on the crease.

**It comes back with the controls or not:** a keyboard that was up as the controls hid still comes back with them, unless the person
has used the swipe meanwhile. Latched modifiers show on the row and ride the keys, the clicks and the scrolls (`ModifierLock.keyRowOnScreen`).

**Taught** by its line in Settings and, the first three times the controls hide, by a second card at the right edge beside the one for the controls
(4 s for the two). The tour's Full Screen step is not changed here: its sentence is in the pull request. VoiceOver, Switch Control and Voice
Control have it as an action of the hidden picture, Show the Keyboard.

Checks: `full-screen-keyboard` (new), `full-screen`, `settings-menus`, `key-strokes` extended. Photos:
`Scripts/harness-photos/full-screen-keyboard-duo.cases`.
