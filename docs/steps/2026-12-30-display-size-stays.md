**The text size you pick with Aa is still there the next time you connect (2026-12-30, branch `display-size-stays` from main at 6861903).**
Issue #788: an App Store review reported that a display size setting goes back by itself, without saying which. Not merged.

- **The cause found.** Aa's scale lived only in the stream screen (`StreamScreen.textScale`, a `@State` that began at none), and
  `ContentView` makes that screen anew for every connection (`if client.connected`). So a drop, a disconnect or a new launch of Sill
  put Aa back to Off, or 1× on the Mac's virtual display, and the next window came at its own size. Of the sizes a person can
  choose it was the only one kept nowhere.
- **The mend.** `KeptTextSize` (iOSClient/AaButton.swift): what Aa is set to is stored on the device under `Sill.textSize` as it is
  set, and a stream screen starts at it. One size for every Mac and window, as Aa already was within a connection. Nothing goes to
  the Mac that did not before: the first viewport of a connection carries the scale, as one after a change always did.
- **Who sees a change.** Nobody until they set Aa: there is no default, and no value stored means Off, for a new device and for one
  that ran an earlier Sill alike. From the next time Aa is set, it stays.
- **1× on the virtual display is kept as nothing.** The ruler has no Off there, and 1× is what no scale means there, so it is the way
  back to an untouched Aa. Kept as a scale, it would resize the next window that streams in place.
- **The harness** (`-SillScaleOpen`, `-SillScaleScript`) keeps nothing, so no later photo starts at another's scale.
  `-Sill.textSize 1.25` starts one run at a kept size.

The other sizes a person can choose, and every path that writes them, read on main at 68619031d:

- **The Virtual Desktop's Resolution and Refresh Rate** (Sill for Mac, Displays): saved as they change (`virtualDesktopSize`,
  `virtualDesktopHz`), written by that pane alone; no device can set them. A saved size reads back as itself, or as Match the device
  when it is no size at all (`HostConfig.validated`), which the pane cannot write.
- **A Virtual Desktop that matches the device** changes size with the picture's room (a turn, a fold, the keyboard): meant. Until
  38b96e083 (2026-12-26) one failed make taught Sill for the rest of the run that an iPhone's exact size does not work, and it came
  back at the 800-point one; and until 6e55e8fcd (2026-12-24) it went away five seconds after the picture left it. Both are in
  0.7.0, both are mended on main.
- **Resolution and Quality** (either app): the Mac's, saved as they change. Away from home a device's picks set the away pair, and at
  home the home pair shows again: meant (docs/remote-bundle-plan.md §5).
- **Stats for Nerds' size, Frame Rate, Trackpad Speed, the key row**: stored on the device, written by their own controls alone.
- **The picture's zoom** goes back with another source, a change of Touch Mode and a new connection, as #65 was built
  (docs/steps/2026-10-28-pinch-to-zoom.md): a look closer, not a setting, and left as it is.
- **Two devices on one Mac** share one stream: the window fits the device that spoke last, at its own Aa. Meant, left.

**Verified:** `aa-button` 61 checks and 32 of 32 mutants (four of them of the stream screen's lines, read as text); with main's
`StreamScreen.swift` in its place two of the 61 fail; `repo-rules`, `settings-menus`, `settings-look`, `settings-tour`, `full-screen`
and `localization` pass; `StreamScreen.swift` and `AaButton.swift` type-check for iOS, Debug and Release.

**Untested:** on a device. Which of these the reviewer meant is not known: the review does not say.
