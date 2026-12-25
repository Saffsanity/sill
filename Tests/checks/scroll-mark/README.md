# `scroll-mark`

**Checks:** which way the fingers went on a device's scroll, as an app on the Mac works it out for a swipe (issue #334: a swipe across a message in Mail went the wrong way): events built as Sill posts them, never posted, and read back through AppKit; 0.7.0's fault as it was; the mark on every event of a gesture and its coast, never on a wheel's plain deltas, with nothing else of the event changed; a device's Reverse Scrolling, each source with it on and off; and the optional field on the wire that says it, skipped by a host from before and read as absent from a device from before

**Compiles:** `Sources/SillHost/ScrollMark.swift` with `Sources/StreamProtocol/`'s `Input.swift` and `ScrollDirection.swift` (`module.txt`, `-package-name sill`)
