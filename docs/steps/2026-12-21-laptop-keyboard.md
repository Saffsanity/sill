**Sill's own keyboard over the trackpad in the iPhone Duo's laptop pose, a mode to turn on (2026-12-21, branch `laptop-keyboard` from test-build-071 at 2eb97483 with `fix-071-keys-2`, #582, merged in, and the function keys' shared part of `function-keys`).**
Issue #403: half folded, the lower half held either iOS's keyboard or the trackpad. iOS's keyboard is 396 pt tall there and 455 lie under the
fold, so the two do not fit. Noah, 2026-12-21, of the mockups: "A as an optional mode with a switch in settings". **Laptop Keyboard**
(Settings › Keyboard and Dictation › Keys, on an iPhone Duo alone, off unless turned on, `Sill.laptopKeyboard`).

**What it is.** With it on, folding the Duo like a laptop shows a Mac's 64 keys, 40 pt tall and wide, in 224 pt, and 192 pt of trackpad under them,
in place of the window bar and the key row (`LaptopKeyboard`, the mockup's numbers). Its lit keyboard key puts it away, and the bar
and the key row are back; their Keyboard cap brings it back, and so does the next fold. **iOS's own keyboard is a hold on that key away**
(emoji, dictation, other languages); put away, Sill's is back. It steps aside by itself for a hardware keyboard, the touch controller and the
tour, and is not there in Full Screen, where the hinge does not count.

**Its keys are keys** (`LaptopKeys`): down on the Mac as a finger lands, up as it leaves, through the path the key row uses, so key repeat,
shortcuts and the Mac's own layout and input source work as with a keyboard plugged into it. Shift, ctrl, opt and cmd are held while a finger
holds them (⌘ held, tab, tab: two apps on), and tapped alone latch as the key row's do, with the same lock. fn shows F1 to F12
with their icons on the number row and makes delete and the arrows forward delete, home, end, page up and page down. caps makes capitals, or
switches the Mac's input source where the Mac's own Caps Lock does, a hold then being capitals. Each key ticks as the trackpad's click does, softer.

**The caps say what the Mac types.** The keys go by their places, so on a Mac with a French layout a cap that says q would type a. The window list
now carries what the layout types, where it is not a US one (`keyLegends`, additive), and the caps show that.

**Hands at rest** (`TypingPalms`). The trackpad lies where the palms and thumbs of someone typing come down. A finger that lands within half a second
of a key in a run of keys (a quarter after one key) clicks, holds and scrolls nothing, and moves the pointer only once it has gone
14 pt. One that lay there, hardly moved, as a key goes down is at rest until it lifts, and so is any touch wider than 42 pt. A finger that is
already at work goes on, and a drag is never broken. Shortcuts with ⌃, ⌥ or ⌘ do not count as typing. The width is a guess: no simulator has
a palm, so a Debug build prints every touch's (`hands:`).

**The letters that flash at the top of the Duo as iOS's keyboard opens** (#569): the mode never asks iOS for its keyboard, so they cannot come from typing
in it. They still can when the hold on the keyboard key brings iOS's own, or a text field of Sill's does (the app list's search, a name in
Settings, a password).

**Not done.** fn with a letter types the letter: macOS's fn shortcuts (fn F for full screen) are not sent. An ISO keyboard's extra key beside shift is not
on the board.

Checks: `laptop-keyboard`, `laptop-keys`, `typing-palms`, and `protocol`, `lock-policy`, `settings-menus`, `key-strokes` extended; the gate
`Scripts/laptop-keyboard-check/live.py`. Photos: `Scripts/harness-photos/laptop-keyboard-duo.cases`.

**Its red check, and main merged in (2026-12-26).** CI was red from 2026-12-22 on one check of about 135, `lid-lock`: "the 2 s poll catches a lid
the notification missed". The code was right. The check read the first 400 letters of `catalogPolled()` and this branch adds two lines at its
top, so the lid's line, unchanged, lay past them. Main had met the same from #592 and read 800; with main merged in that was too few again.
The check now reads the methods it asks about whole. Main's 569 commits are merged in, eleven files by hand (the merge commit names each).
What main's checks then found of this branch, mended too: `app-dates`, `apps-list` and `sync-notices` name the wire's files one by one and
lacked `KeyLegends.swift`; and the keyboard, fading out, still took touches (main's rule since, `full-rate`: what leaves ends in `.lettingGo`).
Run here: the host's release build, all 197 checks (193 at first, the four above after their mends), the mutants of `lid-lock` (52) and
`settings-menus` (95), every one caught; `PortraitStreamScreen.swift` type-checked, Debug and Release. Not run: photos of the merged screens.
