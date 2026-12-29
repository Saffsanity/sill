**Zoom from the Trackpad: a pinch on Sill's trackpad zooms the picture around the pointer (2026-12-29, branch `trackpad-pinch-zoom` from main at 4bb0e6e5).**
Issue #508 (slrgt; patrickdobler asked for the same in Trackpad mode, sideways): zooming meant moving a hand from the
trackpad to the picture, and in Trackpad mode going back to Direct Touch first.

- **What:** a switch, Zoom from the Trackpad, off unless turned on (the rule for new behaviour, 2026-11-18), under Pinch
  while Pinch is Zoom Picture; under Zoom on ‹Mac› its place is Rotate on ‹Mac›'s. This device's own, never sent; nothing on
  the wire. It acts on the upright trackpad, Trackpad mode's over the picture either way up, and the touch controller's.
- **Two fingers still scroll.** The picture's own rule gives it any two fingers once it is zoomed, which would have ended
  scrolling from the pad at any zoom. The pad asks the rule of the Mac's pinch instead (`Stroke.Target.mac`, no turn), and
  hands its steps to the picture (`TrackpadSurface.zoomPicture`). `StreamZoom.Stroke` is unchanged.
- **Around the pointer**, as Zoom on ‹Mac› does from the pad: its fingers are not on the picture, so there is no other
  point to mean. A pointer out of sight: the pane's edge nearest to it. #65's "no cursor-centred zoom" was about fingers on
  the picture, which zoom as before.
- **Follow the Pointer goes on with it**, once, as the switch is turned on: the issue asks for both, and in Trackpad mode
  nothing else moves a zoomed picture. It can be turned off after. In Trackpad mode its switch is no longer dimmed while
  this one acts, and the two footnotes that said a pinch zooms nothing there leave it out.
- **The sideways screen** gives Trackpad mode's pad the picture's link too (`TrackpadFollow`); the three copies of that link
  are one initializer now. Turning the switch off gives back the whole picture, or Trackpad mode would be stuck zoomed.
- **Verified:** `stream-zoom` (the pointer staying where it is on screen, 20,000 random pinches), `pinch-routing`,
  `pointer-presence`, `settings-favorites`, `settings-menus`, `lost-input`, `localization`, `wire-registry`; every mutant of
  the first two; the iOS app builds.
- **From the review:** three fingers give the zoom back only while it is still the one this pinch made, as on the picture;
  the footnote says Follow the Pointer stays on; and the touch rig has the pad's strokes (`RIG_ONLY=padzoom`, `compare.py
  --padzoom`): a pinch, a scroll of a zoomed picture, a right click, a third finger. **Compiled, not run:** the Mac it was
  written on has no iOS simulator runtime. Run it before this merges.
- **Untested, for a device:** how a pinch feels on glass, whether a scroll is ever taken for a pinch there (12 pt, the
  rule's own number), three fingers right after a pinch, and Trackpad mode sideways on an iPhone. The new words are English
  in every language until someone translates them.
