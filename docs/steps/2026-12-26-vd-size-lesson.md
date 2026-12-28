**A Virtual Desktop that is stuck is made again, and no longer teaches Sill that a size does not work (2026-12-26, branch `vd-size-lesson` from main at 8ac07f8).**
Found in Noah's own Sill.log while his drafts were reviewed; he did not report it.

**What happened on his Mac, 2026-12-26 02:34 to 02:36.** He had changed Color with a build that makes a second Virtual Desktop beside the first (#670), so the Virtual Desktop had the number 4, not 3. A window picked
from Safari then got a display of its own, which macOS gave the number 4 too for 0.6 s (`DisplayNumbers`, #357: numbers go by how many virtual displays are there). From then on macOS read **no mode** of the Virtual Desktop:

- ScreenCaptureKit gave it scale 1.0 at 02:34:55 and 02:35:47, 2.0 before: the picture came at half its sharpness.
- At 02:36:39 the Duo turned. `applySettings:` answered YES for 1402×850 and for the way back to 979×612, and neither landed in 2 s. Any other reading than none ends a step at once
  (`InPlace.saw`), so macOS read no mode for all of 4.6 s. The display was removed, as the rule says, and the main screen showed for about four seconds.
- And Sill **learnt from it that macOS does not keep 1402×850**, a size it had kept all evening. That is remembered until Sill is opened anew: from 02:36:48 on the Duo's desktop was made at
  1319×800 and scaled. The line beside it said "the next one is made at 1402×850 pt".

**What changes.**

1. `VirtualDesktopSize.saysNotKept`: a size is only learnt from a display that went back to the size it had, and never a size this Mac has had in this run, made or followed. A display that took neither size
   is itself at fault; the next one is made at the size, and the make judges it as before (`afterMake`).
   The make taught the same lesson by itself (`notKeptAtMake`; found by a review the same day): one display that never came up within its
   3 s, on a busy Mac, refused a size kept all evening. It goes by the same rule now: that one is made at the size that works, and the size
   is asked again. A size that did not land is no longer among those had, so the second time running it is learnt, and no turn waits for it
   again and again.
2. `SillDisplays.unread`: one of Sill's displays whose number another of its own had for a moment, and which macOS reads no mode of once the displays have been quiet for 2 s. The Virtual Desktop is then removed and made
   again by the rule there is for a number shared with a monitor (`VirtualDesktopLife`, `unread` beside `shares`: the 3 s between two changes, never under a locked screen, its windows moved and brought back). In the case
   above it goes while the window streams, and is made again when a device next shows it; one back within 3 s of its going has the main screen
   until then. Its windows are on the Mac's own screen meanwhile. With `vd-stays` (#638) those would come there while a device is
   connected, which Noah does not want: with `hdr-color-switch` (#670) under both, `swap(.unread)` in place of `remove(.unread)` puts
   another display beside it first, and nobody sees anything.
3. The follow's line says what macOS read when a step was late: "at no mode macOS reads", or the size it stayed at. That was worked out from the code this time.

**On main without #670** it takes a display older than the Virtual Desktop to go (a monitor of a dock unplugged) before a window gets a display. #670's swap leaves it so after each change of Color. #712, which changes Color in place,
makes no second display.

**Not known:** that the shared number did it. It is one case; the code's header names another program's author who measured the same. The display is only made again when macOS really reads no mode of it, whatever the cause was, and only one whose
number was shared.

**Checks:** `virtual-desktop` (the night's follow replayed, the rule, the random sessions), `sill-displays`, `display-numbers` (how the number comes to be shared), with their mutants.
**Not verified:** no display was made here. For Noah: nothing to try by itself; Sill.log says "macOS reads no size of it any more" if it happens again.
