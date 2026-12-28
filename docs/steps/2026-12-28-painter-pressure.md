**The Pencil says what kind of pen it is, and a test for an app that takes no pressure (2026-12-28, branch `painter-pressure` from main at d46c44fd0).**
Issue #766: an Apple Pencil's pressure works in Photoshop and CLIP STUDIO PAINT and does nothing in Corel Painter 2023. Noah: "Look into
why Apple Pressure from the pencil does nothing in" it.

- **The cause is not known.** Painter is on none of our Macs. Read field by field (docs/pencil-pressure-plan.md, §15), Sill's events
  differ from Sidecar's and from other tablet drivers' in two ways that matter: the proximity event left the kind of pen at 0, and a
  point leaves the mouse event's own pressure at 0.
- **The first is mended** (`PenEvents`): a general stylus's code (0x0802), in the unique ID too, a serial number, and the buttons in the
  capability mask, which a point always filled and the mask did not say. Not shown to be what Painter misses.
- **The second is left as it is**: set, it makes every AppKit app read 255 steps of pressure (H0). A decision, once a test says it is this.
- **The test**: `PenProbe --post-to-this-mac --compare`, by hand, with Painter. Not run.
- Checks: `pen` compiles `PenEvents.swift` too and reads its events back through AppKit, never posted.
