**The four arrow keys stay together in the key row's pages (2026-12-25, branch `key-row-arrows` from `key-row-pages` at acf5e38, #693).**

Noah, 2026-12-25, on a mockup of the pages with their keys: "I like your picks for keeping the arrows together. Make a draft PR for
that." The picks: the four arrows always together; the page they leave filled by its other keys; nothing else kept together.

**The rule** (`PhoneKeyRow.Strip`). A page is still N caps, the most that fit at 44 pt or wider, six at the least. Where a page would
end among the arrows, all four begin the next one (`stops`), and the pages after that count on from there. The caps of the page they
left widen to fill the row (`width(at:)`); no other cap changes its width, and the last page keeps its empty room. Every page but the
last still fills the row, so each rests one row and one gap on from the one before (`rests`), and slides, dots and the page kept work
as in #693. The view asks for each cap's width, which is all that changed there.

| Row | Setting | Pages before | Pages now |
|---|---|---|---|
| iPhones of 390 to 430 pt | Arrow Keys | 7 / 3 | esc to shift / ← ↓ ↑ → |
| | and Function Keys | 7 / 7 / 7 / 1 | esc to shift / ← ↓ ↑ → F1 F2 F3 / F4 to F10 / F11 F12 |
| The Duo's cover, an iPhone 440 pt wide | Arrow Keys | 8 / 2 | esc to shift / ← ↓ ↑ → |
| | and Function Keys | 8 / 8 / 6 | esc to shift / ← ↓ ↑ → F1 to F4 / F5 to F12 |
| | Arrow Keys and Mic | 8 / 3 | esc to shift, Mic / ← ↓ ↑ → |
| iPhones of 383 pt and less | everything | 6 / 6 / 6 / 6 / 1 | esc to shift / Mic Camera Flip / ← ↓ ↑ → F1 F2 / F3 to F8 / F9 to F12 |
| An iPad window 600 to 652 pt wide | Mic, Camera, Flip, Spotlight, Function Keys | 12 / 12 / 2 | esc to Flip / ← ↓ ↑ → Spotlight F1 to F7 / F8 to F12 |

With Arrow Keys and no toggle, the first page is the six caps of the row with the switch off, at the same width. Unchanged: every row
without arrows, the iPhone (390 to 430 pt) and the Duo's cover with everything on, the Duo's inner display and an iPad's whole screen.

**Kept apart on purpose.** F1 to F12, and Mic, Camera and Flip, run on over a page's end. Keeping them whole too would take a fourth
page on the cover with Arrow and Function Keys, and would move Mic and Camera off its first page, where Noah wanted them on 2026-12-23.

**One case the mockup did not draw.** On an iPhone of 383 pt and less with everything on, the page the arrows leave is the second, not
the first: Mic, Camera and Flip alone, 110 pt each at 375 pt. It is filled as the first page is.

Verified: `Tests/checks/phone-key-row`, 342 pass (326 before). K14 is new: at 11,400 phone rows (300 to 599.5 pt) and 19,884 of the
halves' (572 to 1,400 pt) the arrows are on one page, every cap is on exactly one, a dot a page, no page more than #693 has, only the
page the arrows left has wider caps, and a row without arrows is as it was. The compiled rule against #693's own numbers and the
mockup's rule: 32,213 rows, 0 of the 7,521 without the arrows' question differ, 2,780 of the others changed, none in its number of
pages, and all as the mockup has them. The two app files typecheck, DEBUG and not.

Not run yet, queued for a quiet Mac: the 148 mutants (16 new; every pattern matches once) and the photos,
`Scripts/harness-photos/key-row-arrows-{duo,iphone,ipad-mini}.cases`. Nothing was drawn or touched.
