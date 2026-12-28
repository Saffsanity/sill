**Color changes on the Virtual Desktop in place, with no second display (2026-12-25, branch `hdr-in-place` from `hdr-color-switch` at 0cb5a725c, #670).**

#670 makes a second display beside the first as Color changes. Its notes asked whether a live display could change instead. The main session measured it on Noah's Mac
(2026-12-25, 20:36, macOS 27.3.1, M2 Pro, a 1402×850 display at 2x, no device; five ways, once each; next/hdr-after's hdr-live.log):

| Way | Calls | What is drawn at 1, 4 and 8 times white, captured | An app open before is told it can go to |
|---|---|---|---|
| A: the plain change, one step | 307 ms | 100, 397, 797 nits | 10.00 times white |
| B: A, then 1280×800 and back | 307 + 325 + 320 ms | 100, 397, 797 | 10.00 |
| C: by way of 60 Hz | 303 + 322 ms | 100, 397, 797 | 1.00 (stale) |
| D: the reference setting first, then HDR | 13 + 322 ms | 100, 397, 797 | 1.00 (stale) |
| E: HDR to SDR, one step | 310 ms | 100, 167, 167 | 10.00 (stale) |

An app opened after the change was told right in all five. The display kept its ID in all five.

**What it means for a person.** The picture is right at once whichever way is taken. But a browser or a video player asks macOS how far over white the screen goes before it
sends HDR at all. One that was open and is told 1.00 plays its HDR video as SDR, though Color says HDR, until it is opened again or the display changes size (the device turned, Full
Screen, its controls hidden). One still told 10.00 on an SDR display draws highlights that are cut off at white. The video that is open is the very one a person turns HDR on for.
- The plain change: a still picture for about 0.45 s, no window touched. Told once in three times of the same kind (A, D's second step, E): not to be relied on.
- Another size and back: about 0.8 s more, and apps see two changes of size. Told the one time it was tried.

**The choice: the plain change, and another size and back only when it is needed.** In all five ways the process that had made the display was told exactly what the open app was. Sill is
that process, so it asks macOS what it is told itself (`VirtualStage.room`): right within 0.15 s, it is done; stale, the other size and back.
Still stale a second after that, or anything refused: another display takes its place at once (#670's swap), and in place is not tried again until Sill is opened anew.

- **The other size is 32 points larger each way** where the display's backing holds it (every display that follows a device): windows keep their places. A size a person chose
  has no room to grow, so there it is 32 points smaller each way, and a window at the right or bottom edge is moved in a little by macOS. Measured was a smaller one.
- **Not in place**: a display standing upright that was made lying down, and one whose pixels fit 1920×1080. Such a size lands at 1x first and takes a switch, so there and back would be six
  steps. Those are swapped, as in #670.
- **Shown by no device** (its wait running) it changes in place too, where it was removed before: its windows stay on it.
- **The guard for #380** has no say: nothing is made. The 3 s between two changes hold, and a change in place is one change where a swap is two.
- **The serial** a display was made with no longer says whether it is an HDR one, so a swap takes the other kind of serial than the old display has (`SillDisplayRole.hdrKind`), or macOS would make
  no second one.
- The Desktop's capture stops first and starts once at the end, so a device sees neither size.

The rules are `VirtualDesktopColor` (pure) and `VirtualDesktopLife`'s `.inPlace`; the coordinator's `driveColor` drives them. One line in Sill.log says each step with its time.

**A Mac with no screen (#669).** Its display is made the same way, so it can change the same way, and that is the better answer there: it is the only display. This branch merges
with `hdr-headless` with no conflict, and then such a display still waits for its next make. next/hdr-after's MEET.patch (the few lines that join #669 with #670) applies to those two, no longer on top of this; next/hdr-in-place's
MEET-IN-PLACE.patch takes its place, and changes such a display in place.

Verified (2026-12-25, no display made): the release build. The checks `virtual-desktop` about 150,000 (random sessions, 25 at least changed in place, and 3,000 random changes of Color), `sill-displays` 111, `hdr` 189,
`virtual-display-api` 334, `darken` 850, `away-quality`, `lid-lock` 96, `stage-release` 9,935, `repo-rules` 13 of 13. The gate `desktop-check` hdr 32 of 32 verdicts: in place there and back, told of the plain change, refused, never
told (both swapped at once, the Mac's own screens never streamed, not tried again). Mutants: the 42 of `virtual-desktop` about Color, all 121 of `sill-displays`, all 126 of `virtual-display-api`, each caught.
Three were mended on the way: one missing row, and two whose text had moved, each run by itself afterwards.
Joined with #669 by MEET-IN-PLACE.patch, in a scratch tree: built, the same checks, `headless-check` hdr and hdrlate 7 of 7 verdicts, `desktop-check` hdr 32 of 32.

NOT verified: this on a real display. The measurement rested a second after each step and this does not; it used a smaller size where this uses a larger one; and another size and back from
HDR to SDR was not measured at all. Each way was measured once. In every case Sill reads what it is told, and the display is swapped when that is not right.

For Noah, on a build, under two minutes: the Virtual Desktop on his iPhone with an HDR video open in Safari. Settings, Color, HDR: the picture stands still for about a second and goes on, the window where it was, the highlights
brighter than white. Then back to SDR. Failure: the video stays flat until Safari is opened again, or the Mac's main screen shows. Sill.log's line "Color changed, so it is an HDR display now, in place" says each step with its time.
