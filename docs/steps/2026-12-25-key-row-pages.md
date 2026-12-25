**The key row moves by whole screenfuls (2026-12-25, branch `key-row-pages` from main at 91f081a).**

Noah, 2026-12-25, on the iPhone Duo with every key on: "you have three dots and you're only one icon over two dots, trying to
scroll quickly to the right only warps the list so that tab starts instead of escape because that section is treated as one when
the reality is that the first section should be the zeroeth element in the list to whatever end is that can fit on the screen and
then the next snap should be N +1 to 2N, and then the next snap should be 2N, etc."

**What it did.** The row (`PhoneKeyRow.Strip`) rested group by group, not page by page. On the inner display upright with Mic,
Camera, Flip, the Desktop streaming and Function Keys on, 26 caps slide and 13 fit. Spotlight is the 14th, so it had a rest of its
own that brought it in at the trailing edge, 14 - 13 = one cap along: `stops` were 0, 1 and 13, three dots. A slide goes one rest,
so a flick of any speed from esc ended with tab first. Reproduced with main's own rule (`rest`, 300 to 3,000 pt a second). The dots
did agree with the rests; the rests were wrong. `phone-key-row` had [0, 1, 13] as the right answer.

**The rule now.** N caps that fit whole at the row's width are a page (N is worked out as before, so no cap changes its size). Page
k begins with cap kN; the row rests there and nowhere else, one dot a page. A flick (from about 250 pt a second) goes one page, a
slower slide from a third of the way, never more than one (`turned`). A cap is on one page alone. While the finger is down the lit
dot is the page the row would go to, let go there; once let go, the one it is going to (`Paging`). The person's page is kept by its
first cap: through another width, a switch in Settings, and a turn or a fold, which make another row (`KeyRowPlace`, for as long as
the stream screen is up). Reduce Motion: the page is there at once. Right to left mirrors.

**The last page keeps its empty room.** Full to the trailing edge instead, its first cap would move by as little as one key whenever
one key is left over: what Noah saw, at the end of the row.

| Row | N | Pages with everything on |
|---|---|---|
| The Duo's inner display upright, and the laptop pose | 13 and Keyboard | esc tab ctrl opt cmd shift Mic Camera Flip ← ↓ ↑ → / Spotlight F1 to F12 |
| The same, a window streaming | 13 and Keyboard | the same / F1 to F12, a place empty |
| The Duo's cover, an iPhone 440 pt wide | 8 | esc to shift Mic Camera / Flip ← ↓ ↑ → F1 F2 F3 / F4 to F11 / F12 |
| iPhones of 390 to 430 pt | 7 | esc to shift Mic / Camera Flip ← ↓ ↑ → F1 / F2 to F8 / F9 to F12 |
| iPhones of 375 pt and less | 6 | esc to shift / Mic Camera Flip ← ↓ ↑ / → F1 to F5 / F6 to F11 / F12 |
| An iPad's whole screen, 996 pt of row | 14 and Keyboard | esc to Spotlight / F1 to F12, two places empty |

Unchanged, without a second page and without dots: a phone's six caps with both switches off, the halves' own twelve, the cover with
Mic alone, or Camera and Flip alone, and both switches off. The halves without Mic and Camera already had two whole pages (`Pages`).

**What it costs.** A page takes no notice of groups. The four arrows are split between two pages on a phone of 390 pt or more and on the cover with
neither Mic nor Camera in the row (the cover with Mic alone too), and at 375 pt with all three; until now one rest had them together.
A last page can hold one key: F12 on the cover and at 375 pt with everything on, Spotlight on the inner display with Function Keys off,
Flip on the cover with Mic and Camera and both switches off.
VoiceOver's "Show the arrow keys" goes to the part of them not in view. "it being able to snap to the F1-# that fits" (2026-12-21) is
given up on a phone: F1 stands where the pages put it.

**With #659 (`sim-fix-keyrow`).** It works out no N of its own: `Pinned` and `Strip` are untouched there, it gives F1 to F12's page of
the halves without Mic and Camera a Keyboard cap (`FunctionLine`) and puts Keyboard last. Both are still whole pages.
The two merged on paper (`git merge-tree`): the rules merge by themselves and the merged check passes (326). Four places conflict,
all words: `KeyRow`'s comment, docs/BUILD-AND-RUN.md, docs/LAYOUT.md and the check's README. Take this branch's words for how the row moves and that one's
for Keyboard. `laptop-keyboard-bar` merges clean.

Verified: `Tests/checks/phone-key-row`, 223 pass: every width from 300 to 599.5 pt and the halves' from 572 to 1,400, his row, a
flick from every page and between two, the dots, the page kept, right to left, 20,000 random slides. The three changed app files
typecheck, DEBUG and not. Written and not run: 121 mutants, whose patterns each match once.

Not verified: nothing was built, drawn or touched. In the view, only a device can say: that iOS hands `updateTarget` the numbers the
rule takes; that a turn and a fold keep the page; the jump with Reduce Motion; right to left, which takes the scroll view's
coordinates to run from the left (Sill has no such language). Photos to take: `Scripts/harness-photos/key-row-pages-duo.cases`.

**Run afterwards (2026-12-25, with main at ca88bff merged).** With #659 merged in: 326 checks, every mutant of
`phone-key-row`, 132 of 132 (one, M21, had not compiled); the iOS app in Release; the 13 photos of `key-row-pages-duo.cases`,
looked at one by one: the pages, their empty room and the dots as in the table above. On an iPhone with Arrow Keys alone the
left arrow is on the first page and the other three on the second.
