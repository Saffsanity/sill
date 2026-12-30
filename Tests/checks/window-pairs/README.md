# `window-pairs`

**Checks:** an app's windows matched one to one to the ones Accessibility has (`WindowPairs`): by the frame, then the title, then the nearest, then front to back; no window taken twice, one laid over another without a title of its own never in the real one's place; 5,000 random apps; the Virtual Desktop going and returning with two windows of one app that both fill it (2026-12-30: one was moved twice, the other never), over a stand-in Mac, with the match as it was before beside it; the coordinator using it, read as text

**Compiles:** `Sources/SillHost/WindowPairs.swift` with `VirtualDesktopApps.swift`, `DesktopWindowLedger.swift`, `WindowRestore.swift` and `VirtualDesktopWords.swift` (it reads `StreamCoordinator.swift` and `WindowSizer.swift` as text)
