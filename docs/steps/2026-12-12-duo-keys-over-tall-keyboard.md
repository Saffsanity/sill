**The key row in the fold for a tall keyboard on the Duo's inner display (2026-12-12, branch
`duo-keys-over-tall-keyboard` from main at 7327a7a; follows #215 and docs/steps/2026-11-10-duo-keyboard-toggle.md).**
On a real Duo in the laptop pose a keyboard with a suggestions bar (here an English–Hindi keyboard with its
transliteration bar and the क switch) reaches the fold, so the room under it holds no 44 pt caps and Sill showed
the Keyboard toggle alone: esc, tab, ctrl, opt, cmd, shift and the arrows were out of reach until the keyboard
went down (a user's screen recording on 0.7.1). This revisits Noah's 2026-11-10 "No full row" and the crease row
it replaced, and is his to approve.
- Tried first and dropped: the row over the picture's foot (it covered the Mac's Dock and the clipboard chip),
  then the picture's pane shortened above it (the user: it makes the picture smaller). The user asked for the
  row where the phone folds.
- The rule (DuoPosture, pure): `keyboardStandIn(…, paneBottom:)` (the picture pane's drawn foot) gives, in the
  laptop pose, wherever the toggle would stand alone (and while the glass is not known), the key row in the fold
  instead (`keyboardRowInFold`): in the black between the pane's foot and the fold's lower edge (never under a
  glass above that edge), caps that room less 4, at most 44, centred: 449–493 on the Duo (the pane's foot at
  447, the edge at 496), the band most of it. Under 32 pt caps (`keyboardRowFoldLeast`) the toggle. A reading on
  its way: nothing yet, as before. Open flat, and without `paneBottom`, main's rule. The picture keeps its pane
  and the Mac its viewport; the chips are untouched (the row is outside the pane).
- PortraitStreamScreen passes `paneBottom` (the split's picture less `paneInset`); the row is drawn as the row
  under the fold is (`rowAlone`), its Keyboard cap putting the keyboard away as the toggle did.
- Verified: `Tests/checks/duo/run.sh` 315,603 checks (the new ones: tall keyboards, the glass not known, a glass
  over the fold's edge down to 32 pt caps, the status bar shown, open flat as main); the iOS app Debug for the
  simulator and for a device, installed on the user's iPhone Duo. Not run: run-all, the duo mutants, harness
  photos (the iOS 27.2 simulator's inner display, 924×1314, is not the harness's 669×951).
- **Untested, for Noah / a Duo:** taps on the row in the fold on a real hinge (why the crease row went: a miss
  above it clicks the Mac); the emoji keyboard and Pinyin; VoiceOver's order.
