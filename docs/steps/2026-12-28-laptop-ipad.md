**Laptop Keyboard on every iPad held upright: any screen at least the iPhone Duo's inner one (2026-12-28, branch `laptop-ipad` from `laptop-flat`, #770, at 41133400b; draft #780).**
Noah, 2026-12-28: "I think the laptop keyboard flat should work on any device that's duo-sized or larger. So that would mean the iPad mini, that would mean an
11 or 13-inch iPad. Yeah."

**The rule, in one place** (`LaptopScreen.place`, LaptopFlat.swift): a screen held upright that is at least the Duo's inner one, 669 × 951 points, has the laptop layout.
Both numbers count. Under 669 the keys would be smaller than the Duo's; under 951 the lower half does not hold them over a trackpad. It is the window that is measured,
so Split View, Slide Over and Stage Manager follow by themselves and it changes as a window is resized. Every iPhone and every screen on its side is as it was.
Where a device says what its fold does (the Duo), that alone counts: open flat it has the size, and still goes by Use When Open Flat.

**The same layout, not a second one.** PortraitStreamScreen's halves draw it as on the Duo, told where a crease would be (`laptopPlace`). `DuoPosture` stays "unknown"
on an iPad, so Full Screen, the tour, iOS's keyboard, the status bar and the touch controller hear nothing of it.
- An iPad's halves meet at the middle, today as before. The picture keeps that half exactly, so the Mac is told no other size with Laptop Keyboard on, off, put away or stepped
  aside. (The fault found in #770, the upright size told after a turn, cannot come back this way either: each layout's size is under its own name.)
- The crease's 40 points come out of the lower half, and only while Sill's keyboard shows. With it away, or with a hardware keyboard, the controller or iOS's keyboard, the
  bar, the key row and the trackpad are where they are without this. The 40 points are empty until Controls in the Crease (#754) is there too.

**Sizes** (`LaptopKeyboard.keyHeight(width:room:)`). A key is as wide as the screen gives it and as tall as wide, 56 at most, never under the Duo's 40, and the trackpad never
gets less than the Duo's 192, but in a window within 40 points of the least height (172 there). What stands on the caps grows with them.

| Upright | A letter's key | The keys | The trackpad |
|---|---|---|---|
| iPhone Duo (unchanged) | 40 × 40 | 224 | 641 × 192 |
| iPad mini, 744 × 1133 | 45 × 45 | 249 | 716 × 226 |
| 11-inch, 820 × 1180 | 50 × 50 | 274 | 792 × 225 |
| 11-inch, 834 × 1210 | 51 × 51 | 279 | 806 × 235 |
| 13-inch, 1024 × 1366 | 64 × 56 | 304 | 996 × 288 |
| 13-inch, 1032 × 1376 | 65 × 56 | 304 | 1004 × 293 |

Why no largest width: 65 points on a 13-inch iPad are 12.5 mm, two thirds of a Mac's key, so nothing is too wide, and room left at the sides would be of no use. Why a largest
height: square keys there would take 40 points of the trackpad, which is the part a larger screen makes better.

**The switches.** Laptop Keyboard has its row on every iPad (Settings › Keyboard and Dictation › Keys), off unless turned on, the same `Sill.laptopKeyboard`; not where the iPad app
runs on a Mac, which always has a keyboard. Use When Open Flat stays the Duo's: an iPad has no fold, so Laptop Keyboard alone decides. The words are an iPad's own.

**For whoever merges.** With #754: `creasePlace` must read `laptopPlace`, not `duoFold.horizontalBand`, or an iPad has no strip (`laptop-flat` fails until it does); the strip's name says
"crease", which an iPad has not, so it wants its own words there ("Controls Above the Keys", for Noah). With the languages: `.laptopKeys` shows by `h.laptopKeyboard`, no longer `h.duo`,
and Settings' favorites and search follow it. With #740: `device-words`' `said.txt` gets the four new sentences, an iPad's only. The tour must show the switch on an iPad too.

Checks: `laptop-flat` (every device and window size), `laptop-keyboard` (the sizes above), `settings-menus`, `text-field-keyboard`. Photos: `laptop-ipad-mini.cases`, `laptop-ipad-pro.cases`,
and `laptop-flat-duo.cases` against #770, which is to be the same to the pixel.

**Not run yet (2026-12-28):** the builds, the mutants and the photos; nobody has seen it on an iPad. iPadOS's own four- and five-finger gestures may take fast typing with many fingers down.
