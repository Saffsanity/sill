# `trackpad-only-duo`

**Checks:** Trackpad Only's pure parts (`iOSClient/`): its layout in every iPhone Duo pose and on iPhones and iPads, this phone's laptop widgets, Switch App's held ⌘, and which Macs are used without their picture. The poses: laptop 669×951 with the fold at y 455.5–495.5, book 951×669 with it at x 455.5–495.5, both flat ways, the cover upright (382×678, what is left of 466 beside the camera's column) and on its side (594×466).

- **Layout** (`TrackpadOnlyLayout`): nothing to touch lies in the fold but the laptop pose's 64 pt taskbar, which is centred in the crease and reaches past both its edges; the header, widgets and key row are above it, the trackpad at least 8 pt below. A software keyboard on the lower half moves none of them (#663); in every other pose the key row and the trackpad stand above it.
- **Insets:** `size` is the screen's reader, which starts under the top safe area and ends at the camera's column, so neither is taken off again; the home indicator's is.
- **Widgets** (`LaptopWidget`, `LaptopWidgetLayout`): adding, moving, swapping, resizing up to what fits, dropping what is unknown, overlapping or outside; a stored number of any size never traps; the older 15-slot format; the sixteenth of the Mac's shortcuts named, since the grid holds fifteen.
- **Grid and editor** (`LaptopWidgetGrid`, `LaptopEditorPages`): the cells fill the deck, a drag counts whole cells, the resize corner is 44 pt and leaves a 1 × 1 card its middle, and neither of the editor's pages lies in the fold.
- **Switch App** (`SwitcherHold`): ⌘ goes down once, stays for further presses, and comes up after a click, 5 s without input, or leaving; over 4,000 random steps every ⌘ down comes up.
- **By Mac** (`TrackpadOnlyMode`): the menu's Connect and Use as Trackpad win, a plain tap takes that Mac's last choice.

The palm guard's checks are in `trackpad-stroke`.

**Compiles:** `iOSClient/DuoPosture.swift`, `iOSClient/TrackpadOnlyLayout.swift`, `iOSClient/TrackpadOnlyMode.swift`, `iOSClient/LaptopWidgetLayout.swift`, `iOSClient/SwitcherHold.swift`
