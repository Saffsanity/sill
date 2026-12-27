# `trackpad-only-duo`

**Checks:** the pure iPhone Duo Trackpad Only layout engine (`iOSClient/TrackpadOnlyLayout.swift`) and conservative palm/edge rejection guard (`iOSClient/TrackpadPalmGuard.swift`) across all 6 iPhone Duo poses (`669×951` laptop fold `455.5..495.5`, `951×669` book fold `455.5..495.5`, `951×669` flat landscape, `669×951` flat portrait, `382×678` cover upright with `coverColumn = 84`, `594×466` cover side) plus standard iPhone and iPad sizes:

- Zero overlap with the `.division` fold band for all interactive regions in laptop and book poses.
- In laptop pose: `hingeTaskbar.maxY <= band.minY - 6`, `hingeTaskbar.height == 46`, `trackpad.minY >= band.maxY + 8`, extensible `shortcutDeck` populated, `keyRow` placed in the upper half between `shortcutDeck` and `hingeTaskbar`.
- #663 regression guard: opening or closing the software keyboard on the lower half in laptop pose never moves or hides upper-half controls (`header`, `shortcutDeck`, `keyRow`, `hingeTaskbar`).
- Book pose: split `leadingHeader` and `trailingHeader` clear of the vertical fold band, `keyRow` clear of the fold band, `hintFrame` kept off the fold via `DuoPosture.offTheFold`, `shortcutDeck == nil`, `hingeTaskbar == nil`.
- Cover pose: respects `coverColumn` in the camera band, lifts `keyRow` cleanly above `keyboardTop`, `edgeInset == 8`.
- Flat pose: full-canvas trackpad, `keyRow` docked at bottom or lifted above `keyboardTop`, `edgeInset == 14`.
- `TrackpadPalmGuard`: rejects palms on landing when `radiusReliable && majorRadius > maxFingerRadius`, excludes rejected palms from `acceptedCount`, never drops an active drag (`holdingDrag == true`) or already-accepted touch even when radius grows, holds edge touches then rescues them on deliberate inward movement (without falsely rescuing bezel-parallel slides), and clears state on `ended(_:)` and `reset()`.

**Compiles:** `iOSClient/DuoPosture.swift`, `iOSClient/TrackpadOnlyLayout.swift`, `iOSClient/TrackpadPalmGuard.swift`
