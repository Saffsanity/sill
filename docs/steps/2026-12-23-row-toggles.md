**Mic, Camera and Flip in the key row, and iOS's own dots in place of Sill's signs (2026-12-23, branch `row-toggles` from `test-build-071-fixes` at f0c379db0, with #594 merged; PR #618 into `test-build-071`).**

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
- **Where**: right after shift, before the arrows, on every screen (Noah: "the location of the arrow keys and the toggles changes on
  inner vs outer screen right now"). The halves' one line (`PhoneKeyRow.halves`, `Pinned`): Keyboard, which is nowhere else there,
  stands still at the end, and the rest slides beside it. An iPad window narrower than 600 pt has two lines: in the first.
  - The Duo's cover (8 keys): esc to shift, Mic, Camera; Flip, and the arrows if on, one slide on. Nine would be 41.6 pt each.
  - The Duo's inner display upright (14): esc to shift, Mic, Camera, Flip, the four arrows, Keyboard, 41.1 pt each and 5 apart
    (46.1 and 8 without the three). Spotlight, there while the Desktop streams, is one slide on; F1 to F12 the next. At 44 pt →
    alone would have been out of sight.
  - Most iPhones (7): Mic at rest, Camera and Flip one slide on; an SE (6): all three one slide on. An iPad: all in view from
    a row of 670 pt up, 8 pt apart as before where there is room.
- **Flip** (`Toggle.flip`; Noah, the same night: "it would be nice if a camera flip front/back toggle was added to the command
  bar alongside the camera on/off toggle and mic toggle"): right beside Camera, wherever Camera is. A tap is `flipCamera`: Settings'
  own Camera: Front | Back (`Sill.cameraPosition`), the other one, for every window; a button, never lit; VoiceOver says the camera
  it changes to. It mirrors nothing. While Share Camera is off it is greyed out, as Aa is, and takes no tap (Noah: "Instead of the
  flip toggle disappearing when camera is deactivated, just grey it out?"); VoiceOver says dimmed, and "Turn on Share Camera to
  switch cameras." So no tap changes which keys the row has, and the rule that kept Camera in view as Flip came and went
  (`Strip.settled`) is gone. Only the Mac's own switches change the row now; it then goes to the rest nearest to where it stood.
- **Mirror Camera** (Noah, the same night: "Also add the ability to flip the cameras image off by default as a toggle in
  settings"): a switch in Settings › Sound, Camera and Microphone, under Camera: Front | Back while Share Camera is on; off,
  remembered, this device's own (`Sill.cameraMirrored`); either camera. No key in the row. Its name is iOS's own way of saying
  it (Mirror Front Camera): "Flip" is the front and back key's word, and "Picture" in Settings is the Mac's. It sets the capture
  connection's mirroring (`CameraPolicy.turn`), nothing on the wire, nothing on the Mac. Turned while the camera runs, that
  alone is set: the same format, encoder and epoch, no keyframe. iOS builds its capture's pipeline again for it, so a picture
  or a few may be missing there. The angle stays iOS's: the data output turns the picture, then mirrors what comes out.
  docs/camera-plan.md §24.6.
- **For the order and widths Noah wants later**: a row is one ordered list of groups; its caps, its rests and VoiceOver's
  actions all follow from the list, and no index is written down. Another order is another list; widths would go in `Strip`.
- **The signs are gone**: the orange Microphone, the Camera strip with Stop, Full Screen's camera symbol, "Camera Paused".
  `LiveSigns` is `ChipCorner` now (only how far a chip keeps from the recording's light). Stopping the camera with no key row
  on screen is Settings › Share Camera.
- **iOS's dots** show with the status bar hidden: Noah's four screenshots of his Duo (docs/iphone-duo-plan.md). So Sill hides
  the bar exactly as before this branch, on the Duo's inner display in every pose and in Full Screen, whatever runs. Tried first and
  taken out the same night: leaving the bar shown while either ran (`SystemDots`), its strip kept clear by the bar, Settings and
  the picture, then the bar parted around the camera's pill (`BarParting`, 48695a95c). It brought the black band on the
  cover sideways, the clock and a wide pill over the inner display's bar, and the picture's jump as the camera stopped.
- **App Review 2.5.14** (a clear sign while recording) rests on iOS's dot now.
- Merging #594: conflicts in PortraitStreamScreen, HostSettingsPanel, SettingsMenus, the settings-menus check and LAYOUT.md, both
  sides kept (Function Keys right after Arrow Keys, then Keyboard When Apps Opens).

Verified: the whole iOS app type-checks, Debug and Release; `phone-key-row` 162 lines (19,884 of the halves' rows, 20,000 random rows
and slides) and the 41 mutants of what changed last (two survived first: a group's own count and order, now checked); Mirror Camera's rule in `camera`, on a stand-in for the capture connection
written from Apple's headers. Queued as this was written: `run-all`, all the mutants, the photos (`row-toggles-duo.cases`).

Not verified: the camera's green dot on the inner display sideways (seen only with the bar shown, as a wide pill over
Spotlight and Desktop). If it is that wide with the bar hidden too, `BarParting` is in 48695a95c. Mirror Camera and Flip on a real
camera: Apple's headers do not say in so many words that the turn comes before the mirroring; if it does not, a phone held upright
sends a picture on its head with Mirror Camera on, and the angle's opposite is the fix (one line in `CameraPolicy.turn`).
