**Trackpad Speed: how far the pointer moves for a stroke on Sill's trackpad (2026-12-15, branch `pointer-speed` from main at 43765e5).**
Issues #86 and #428 ask for a pointer speed. addhumal's PR #172 (October) added a five-step Trackpad Speed; it was sound
but behind main, so its commits are merged here as they are and the conflicts settled (Touch Mode, Follow the Pointer
and the whole-screen Settings pane came in since).
- What: Settings › This iPhone (This iPad), right under Touch Mode: Trackpad Speed, a menu of Slowest, Slow, Normal,
  Fast and Fastest; Normal by default (`Sill.trackpadSpeed`, `-Sill.trackpadSpeed slow` for one run). This device's
  own, never sent: nothing on the wire changes. It moves the pointer for one-finger strokes and drags on the trackpad
  below the picture and on the picture in Trackpad mode (both are `TrackpadSurface`). Two-finger scrolling is not
  changed; neither issue asks for it.
- How a stroke became pointer movement before: linear, no acceleration. A finger's travel ÷ the pad's width (down:
  ÷ its span, the pad's height or the layout's span for the picture's shape) × 1.25, as fractions of the frame; then
  Follow the Pointer, when on and the picture is zoomed, divides it by the zoom (`StreamZoom.FollowPointer.padStep`).
  Now the 1.25 is the speed's travel (0.625, 0.9375, 1.25, 1.75, 2.25: #172's values, ½× to 1.8×), in one pure rule,
  `TrackpadSpeed.step` (PointerPresence.swift), applied before Follow the Pointer's zoom. Normal's step is the old
  formula bit for bit. #538 (fix-071-community) changes the span for a picture taller than wide; the speed scales
  across and down alike, so the two compose and neither file conflicts with it.
- Words: the footnote is "How far the pointer moves when you drag on the trackpad, and on the picture in Trackpad
  mode." (no Trackpad mode sentence on a Mac running the iPad app); on an iPad it adds "A trackpad connected to this
  iPad moves at the iPad’s own speed." (it points with iPadOS's pointer, as Noah wrote on #428).
- Settled in the merge of #172: Tests/checks/README.md (main moved the table into each check's README: main's kept,
  pointer-presence/README.md gains the words); pointer-presence main.swift and mutants.py (both kept, #172's cases
  rewritten); PointerPresence.swift (TouchMode kept, TrackpadSpeed after it, rewritten with `step`, `standard` and the
  footnote); TrackpadView.swift (main's Follow the Pointer kept, the speed read per stroke as #172 did);
  HostSettingsPanel.swift (main's rows kept, the row moved from after the gestures to under Touch Mode).
