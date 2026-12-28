**Aa leaves the bar on the Desktop for everyone: Hide Aa When It Can’t Be Used is on by default (2026-12-27, branch `text-size-hidden` from main at 6c51dac).**

Noah, 2026-12-27: "Hiding it should be on default for the crease, strip, and text size AA."

- **The default** (`AaButton.defaultOn`): on, on every device. What a device has stored wins: `Sill.hideAaUnusable` is written only as
  the switch in Settings, Look is touched, so a device that turned it on, or on and off again, keeps that, and one that never
  touched it has no value and gets the new default. That is the one visible change for people who use Sill today: over the Desktop
  (and a window in the Mac's own full screen, and the off-console view) Aa is gone instead of dimmed.
- **Its line** in Settings says what Aa is for and what off does.
- **The strip in the Duo's crease** (draft #754) needs nothing: its `CreaseStrip.Contents.textSize` is the stream screen's
  `aaInBar`, the same value the bar gets, so it follows this switch and this default once both are in main.
- **What moves as Aa goes and comes**, from the layouts' own rules, a window to the Desktop, Menus showing:
  - The Duo open flat (951 pt), an iPad (1133 and 744), an iPhone on its side (750): Apps, Desktop, Settings, Menus and the
    thumbnails do not move; Keyboard moves one place, 78 pt (76 on the iPhone), as Spotlight comes, as it did with Aa dimmed. With Aa
    dimmed Menus moved as far too and the thumbnails lost that much, so the bar is steadier than it was.
  - The Duo half folded (951): the same, and the buttons keep 66 pt; with Aa dimmed all of them went to 64 and moved.
  - The Duo's cover on its side (594): only Keyboard moves, 76 pt, for Spotlight, which has a button there now (it was in Menus).
  - A narrow iPad window (560): the buttons grew from 58 to 66 pt and moved, Keyboard by 32, Desktop by 20, Settings by 8. Corrected
    here: `DuoPosture.barRoom(withoutAa:)` keeps them as they stand beside Aa and gives its room to the thumbnails. Where even then
    no thumbnail fits (under some 400 pt) the buttons share the row, as they did.
  - An iPhone upright (402): the row's four share it, as Noah saw it on 2026-12-23: 68.4 to 87.5 pt each, Keyboard's middle 47.8 to
    the left, Desktop's 28.7, Settings' 9.6, Apps' 9.5 to the right; the thumbnails beside Menus lose 19. The Duo's cover upright:
    81.2 to 103.5, Desktop's middle 33.5. A finger on the middle of Desktop is still on Desktop afterwards at every width (a check
    now); past its last 19 pt of 68 it is
    between the two (8) or on Settings (11), so a quick second tap there may open Settings. Left as it is: how that row
    looks is Noah's to say.
- **Checks**: `aa-button` (the default, and what a device has stored, read through SwiftUI's own `AppStorage`), `settings-menus` (the
  bar and Settings read the same key and default), `duo` (`barRoom(withoutAa:)` at every width), `phone-portrait` (the finger).
  `Scripts/harness-photos/aa-hide-duo.cases` now runs the default, its `-off` cases with `-Sill.hideAaUnusable 0`.
