# `pointer-delta`

**Checks:** the travel a device's pointer move and drag carry on the Mac (issue #481: hovering a clip in Final Cut Pro's timeline from an iPad), as a mouse's do: that an event made at a position says 0, 0; each position rounded first, so a slow stroke's travels add up to where it went; counted from the last event while a device drives and from the Mac's pointer otherwise, so two moves that come together, and an app that holds the pointer still during a drag, each count only their own; a move and a drag carry one and a button does not; 3,000 random strokes that add up

**Compiles:** `Sources/SillHost/PointerDelta.swift` (`module.txt`, `-package-name sill`)
