**Mic and Camera in the key row, and iOS's own dots in place of Sill's signs (2026-12-23, branch `row-toggles` from `test-build-071-fixes` at f0c379db0, with #594 merged; PR #618 into `test-build-071`).**

Noah, 2026-12-23, after the fixes build on his iPhone Duo: "I do want to get rid of the Microphone icon on the bottom, seems
like clutter to me … add a mic toggle to the command row (not the menu row) if Microphone is turned on, same with Sill Camera.
Scrollable and snappable the same way the arrow keys and f1-f12 work." After the mockups: "Put the icons right after shift. On
the Duo's cover both are then in view without sliding. I dont want a symbol as iOS will already have a symbol. The dots should
show sideways."

- **The two keys** (`PhoneKeyRow.Toggle`, `ShareKeys`): this device's Share Microphone and Share Camera, a symbol over its word,
  lit like a latched modifier while on. Each is in the row only while the Mac takes it: its own switch on, set up there, this
  device paired (`MicrophonePolicy.offersKey`, `CameraPolicy.offersKey`), whether shared now or not. A tap turns the switch as
  Settings does, sends no key and spends no latched modifier; where iOS refuses the microphone or the camera, Settings opens at
  that row, where Open Settings is. No colour for "in use": that is iOS's dot.
- **Where**: a phone's row, right after shift, before the arrows. The Duo's cover holds all eight whole; seven fit most iPhones,
  so Camera comes in with the arrows, one slide on; six on an SE, both one slide on. The halves' one line (the inner display
  upright, an iPad, the laptop pose's row): after its last cap, since its twelve fill it and Keyboard has to stay in reach. An
  iPad window narrower than 600 pt has two lines: right after shift, in the first.
- **Flip** (`Toggle.flip`; Noah, the same night: "it would be nice if a camera flip front/back toggle was added to the command
  bar alongside the camera on/off toggle and mic toggle"): right beside Camera, only while Camera is there and Share Camera is
  on. A tap is `flipCamera`: Settings' own Camera: Front | Back (`Sill.cameraPosition`), the other one, for every window; a
  button, never lit; VoiceOver says the camera it changes to. It mirrors nothing. So a tap on Camera
  changes the row under the finger: `Strip.settled` takes it to the nearest rest that still has Camera in view (the nearest
  alone hid Camera behind F1 on some wide rows; the check found it).
- **Mirror Camera** (Noah, the same night: "Also add the ability to flip the cameras image off by default as a toggle in
  settings"): a switch in Settings › Sound, Camera and Microphone, under Camera: Front | Back while Share Camera is on; off,
  remembered, this device's own (`Sill.cameraMirrored`); either camera. No key in the row. Its name is iOS's own way of saying
  it (Mirror Front Camera): "Flip" is the front and back key's word, and "Picture" in Settings is the Mac's. It sets the capture
  connection's mirroring (`CameraPolicy.turn`), nothing on the wire, nothing on the Mac. Turned while the camera runs, that
  alone is set: the same format, encoder and epoch, no keyframe. iOS builds its capture's pipeline again for it, so a picture
  or a few may be missing there. The angle stays iOS's: the data output turns the picture, then mirrors what comes out.
  docs/camera-plan.md §24.6.
- **The Duo's cover holds eight keys**: Mic and Camera at rest, Flip one slide on. Nine would be 41.6 pt each, under a touch
  target's 44. Without Mic, Camera and Flip both fit. Seven fit an iPhone 17 Pro: Flip comes in with Camera, one slide on. An
  iPad, full width or its compact window, shows all three; the Duo's inner display has them one slide on.
- **For the order and widths Noah wants later**: a row is one ordered list of groups; its caps, its rests and VoiceOver's
  actions all follow from the list, and no index is written down. Another order is another list; widths would go in `Strip`.
- **The signs are gone**: the orange Microphone, the Camera strip with Stop, Full Screen's camera symbol, "Camera Paused".
  `LiveSigns` is `ChipCorner` now (only how far a chip keeps from the recording's light). Stopping the camera with no key row
  on screen is Settings › Share Camera.
- **iOS's dots** (`SystemDots`). What Sill did: it asked iOS to hide the status bar on the Duo's inner display in every pose
  (`DuoPosture.hidesStatusBar`) and in Full Screen on every device; no window of Sill's lies over the system's. While the
  microphone or the camera runs for the Mac it asks for neither now; on the Duo it asks for the bar outright, since iOS leaves
  it out by itself sideways. On the inner display the bar lies over the picture instead of taking its strip (84 pt sideways, 82
  upright), so nothing resizes as an app on the Mac starts or stops listening, a Virtual Desktop included; the buttons sideways and
  Settings keep clear of it. The cost: iOS's clock and Wi-Fi over the picture's top trailing corner while either runs.
- **App Review 2.5.14** (a clear sign while recording) rests on iOS's dot now.
- Merging #594: conflicts in PortraitStreamScreen, HostSettingsPanel, SettingsMenus, the settings-menus check and LAYOUT.md, both
  sides kept (Function Keys right after Arrow Keys, then Keyboard When Apps Opens).

Verified: the whole iOS app type-checks, Debug and Release; `phone-key-row` 154 lines (49,358 taps on Camera
among them), `camera` 271 with Flip's words, and the mutants Flip added, 11 of 11 in `phone-key-row` and 3 of 3 in `camera`; `system-dots` 74, `chip-corner`, `repo-rules`
13 of 13; 3 of 3 new mutants of `duo`. Queued as this was written: `run-all`, the mutants of `phone-key-row`, `system-dots` and
`chip-corner` and the new ones of `microphone` and `camera`, the photos (`row-toggles-duo.cases`).

Mirror Camera, checked at once: `camera` (upright, and left and right changed only with it on, in four postures with either
camera, before and after the switch and through 128 turns, on a stand-in for the connection written from Apple's headers),
`camera-stream` (no new encoder, epoch or keyframe), `settings-menus`, all 12 new mutants of `camera`, both typechecks; the 4 new mutants of `settings-menus` are queued. Three photos
of its row wait in the queue (`mirror-off`, `mirror-on`, `mirror-inner`).

Not verified: Mirror Camera on a real camera. The headers do not say in so many words that the turn comes before the mirroring; if
it does not, a phone held upright sends a picture on its head with the switch on, which one look shows, and the angle's
opposite is the fix (one line in `CameraPolicy.turn`).

Not verified: iOS's dot itself. No simulator draws it, and that iOS leaves it out with the status bar hidden was only a comment in
the code (nobody wrote down having seen it). The console's `dots:` lines say what Sill asked and what iOS has; `-SillDots none` runs
the old way for a comparison, and if the dot shows there too, the bar can stay hidden and the clock goes.
