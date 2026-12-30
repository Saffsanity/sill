# Stats for Nerds

Noah, 2026-12-20: "Also let's add a stats for nerds toggle that adds everything you'd expect, run it by me before
starting the implementation, with mockups". He was shown a mockup (a one-line strip and a full panel, its numbers made
up) and answered on 2026-12-21: "Both sizes, add the copy button." What he did not answer stays at the defaults he was
told, marked DEFAULT below. Branch `stats-nerds`; its notes are in docs/steps/2026-12-21-stats-nerds.md.

## What a person sees

- **The switch.** Settings › This iPhone (This iPad), the last of the device's own rows before Keys (with Settings' menus,
  #575: the last row of Settings › Picture and Display, under This iPhone): **Stats for Nerds**,
  off (DEFAULT), kept per device, never sent. Its footnote: "Shows the stream’s figures over the picture: frames a
  second, round trip, megabits a second and the route. Tap them for everything this iPhone and the Mac know; Copy puts
  them on the clipboard, without names or addresses." Turning it on shows the overlay at once, no reconnect; off, it
  goes, and nothing of the feature runs.
- **The strip** (the first size): `116 fps · 7 ms · 18.4 Mbps · Wi‑Fi` — frames a second arriving, the round trip,
  megabits a second of picture, and the route in the app's words (Wi‑Fi, Wired, Direct, Remote). A tap opens the panel.
- **The panel** (the second size): a title with a Copy button, then Picture (with the last minute's frames a second as
  a line), Network, Mac, This iPhone and, while the Mac's sound plays, Sound. A tap on the title folds it back to the
  strip. The size last used is kept (DEFAULT: the strip the first time).
- **Copy** puts every figure on the clipboard as plain text for a bug report and says "Copied" for two seconds
  (VoiceOver announces it).
- **Where.** DEFAULT: the top left of the picture's area, inside the safe area, 8 points in; if something is there (the
  recording's light, a chip, the link's line, Full Screen's hint, the Keyboard toggle…) it moves to the next free corner:
  top right, bottom left, bottom right. The panel is at most 300 points wide and as tall as its corner allows (it
  scrolls in what it is given). Where no corner has room (the touch controller's triggers in the top corners and its
  sticks in the bottom ones), the best free band, below a control and clear of the next: the tallest (up to what it
  wants), then the highest, then the leftmost (branch stats-on-build). The panel wants 120 points, and where it has them nowhere, 88
  (its title and two rows, scrolling); where it has neither, the strip shows instead. Never across the Duo's fold. Only
  the overlay takes
  its taps: everything beside it goes to the picture as before. Upright, the panel stays on the picture rather than the
  room below it (the trackpad and keys are there, and covering them would take input away).
- **Look.** The bar's colour, a little translucent, no blur (a blur is drawn again at every frame of the picture under
  it, which a game at 120 fps would pay for); monospaced digits, so nothing jitters as numbers change; the caption text
  style up to xxLarge; each row one element for VoiceOver with its own spoken words; the same in light and dark, as the
  rest of the stream screen.
- **Not in a video.** Start Recording saves the stream as the Mac sends it, never the screen, so the overlay is never
  in a video.

## Each figure and where it comes from

Every figure is measured; one that is not known is left out of its row, never shown as 0 or "unknown".

| Row | Figure | From |
|---|---|---|
| Picture | size in pixels, codec | the display view's format (HEVC, the only codec it decodes) |
| | scale | kind 16's settings, `captureScale` (the Mac's Resolution) |
| | fps arriving | `StreamClient.linkStats.fps` (as before) |
| | fps shown | the display layer's renderer (`AVSampleBufferVideoRenderer.loadVideoPerformanceMetrics`, iOS 17.4 on): frames less those dropped, over the second, never more than the screen's refreshes; each frame carries a time, without which iOS counts one that never showed as shown (docs/frame-pacing-plan.md, "The frame test on the Duo"); with Picture Smoothing the frames Metal says were on the screen; left out where iOS does not say, and while Picture Smoothing draws the picture with Sill's own renderer (2026-12-21: the layer under it counted 0) |
| | Mac at N, and why | kind 16's running stream, `fps`; where it is less than this screen shows, the reason (`FramePace.reason`): the Mac's Frame Rate setting, this device's Low Power Mode, away from home, the Mac's software encoder, else its display |
| | its display at N Hz (since 2026-12-27) | after "Mac at N": the refresh rate of the Mac's display that streams, kind 58's `displayHz`; left out where the Mac does not say |
| | This iPhone’s screen at N Hz (asked for M, for a touch or Sill’s own movement) | ("Screen N Hz" until 2026-12-27, which Noah read as the Mac's; the reason where the ask is more than the stream's) the device's own screen's refreshes while the picture moved, as its clock ticked them (FrameClock, docs/frame-pace-plan.md), and the rate Sill asked iOS for (`FramePace.Follow`; at rest too, while this shows); the latter left out where nothing is asked, on a screen of 60 |
| | repeated (of them the Mac skipped), longest, held, Even Motion N ms | how evenly the frames filled the screen's refreshes in the second (`FramePace.Even`, docs/frame-pacing-plan.md); left out of a second in which the picture did not run at the screen's rate; the last minute's repeats in its row; with Even Motion on, its lead (`FramePace.Lead`) |
| | arriving to shown, worst; decoding | with Picture Smoothing alone, whose renderer knows both: from the frame's last byte to the screen's own word that it shows it (`MTLDrawable.presentedTime`), and to its decoding |
| | arriving to shown, on average (2026-12-30) | with iOS's own layer, the default: how long after its arriving a frame's time to show was (Even Motion's, or none after it), and iOS's total of how long after that it showed it (`totalAccumulatedFrameDelay`, iOS 17.4), over the frames between two readings a second apart; no worst, as iOS says none; left out in a second with a frame that had no time (the first after a still picture). To the refresh, not to the light |
| | Mbps, target | the picture's bytes in the second (a counter on the network queue); kind 16's running stream `mbps`; "(Quality asks 300, the cable carries less)" from kind 58's `askedMbps` |
| | frame age, worst | `linkStats.frameAge` (as before) |
| | last minute: dropped, overtaken, waited for a keyframe, keyframes | the renderer's dropped count; frames a newer one overtook before the screen's next refresh (FrameClock); frames the display view threw away waiting for a keyframe (a counter); keyframes that came (a counter); summed over the last 60 seconds |
| | keyframes asked for | kind 44s this device sent this session (a counter) |
| | the graph | the last 60 seconds' fps arriving |
| Network | the route | `StreamClient.route`'s word, or "Remote" with `RemoteRoute.phrase` |
| | the link ("Wired, 480 Mb/s"; "Wi‑Fi · Mac on Ethernet, 1 Gb/s") | kind 58's `link` and `linkMbps`, where the Mac can read them (Noah, 2026-12-22); never away from home |
| | round trip, worst, jitter | the pings (as before); jitter is the average change between one round trip and the next in the second |
| | received | every byte of the session (a counter) |
| | loss, resends | left out. (Corrected 2026-12-23: Apple's transfer report has them at both ends, `NWConnection.DataTransferReport`; the Connection Test uses it, docs/connection-test-plan.md) |
| Mac | its name | the name the app shows (in the panel; never copied) |
| | model, macOS | kind 58 (`hw.model`, the OS version) |
| | Sill | the window list's `hostVersion` |
| | what streams | the window list (a window of an app, the Desktop's stop) and kind 16's `virtualDesktopState` (its size and rate) |
| | encoder, time a frame, worst | kind 58: hardware or software; the time each frame spent inside VideoToolbox (the encoder measured it already for its slow state), averaged and the longest |
| | frames a second captured, encoded, sent, skipped (encoder busy), dropped (link busy) | kind 58: the stats line's own counters (`cap.complete`, `enc.out`, `enc.mailboxDrop`) and, per device, `sent` and `dropped`; a synthetic host counts no capture, so leaves it out |
| | captured to encoded, worst | kind 58's `ageMs`, `ageMaxMs` (2026-12-22): from the capture's stamp on a frame until it left the encoder, the wait for the encoder included; with the frame age and the device's own share it is the whole way |
| | why no more frames | from the counts above (`StatsForNerds.macLimit`): "The encoder can’t keep up: 35 of 92 skipped" when a tenth or more of what was captured found no room, "Only changes are sent: 42 in the last second" when what the Mac shows changed fewer times than the rate allows, less a tenth; none when it kept to the rate |
| | battery | only from a Mac that has one: the window list's `macBattery` where the build has it (branch duo-real); none on main |
| | older Mac | a Mac whose list does not say `stats`: one line, "A newer Sill for Mac shows more here." |
| This iPhone | model | `UIDevice.model` and the hardware identifier ("iPhone (iPhone18,3)") |
| | iOS, Sill and build | `UIDevice.systemVersion`, the bundle's version and build |
| | thermal, Low Power Mode, battery | `ProcessInfo.thermalState`, `isLowPowerModeEnabled`, `UIDevice.batteryLevel` (battery monitoring on only while the switch is, put back after) |
| | time to decode a frame | only with Picture Smoothing (above): the display layer decodes inside itself and says nothing of the time |
| Sound | codec, rate, channels | the format playing (`AudioOutput.playingFormat`) |
| | behind the picture, late | `linkStats.soundBehindMs`, `soundLate` (as before) |
| Microphone | its level | each capture buffer's five levels of 20 ms (`MicrophoneLevel`), measured on the capture's queue only while a meter is on screen |
| | codec, rate, channels, bitrate | the recording's format as this device told the Mac (`MicrophoneCapture.format`; the Mac says only which codecs it takes) |
| | packets a second, dropped | counted as the link takes or leaves each message (`MicrophoneMeter`); the rate over five seconds, the drops over a minute |

## The microphone

Noah, 2026-12-22, after trying it: "Looks really good, would love to add a microphone visualization as well if that
feature is enabled." While Share Microphone is on, this device records and the Mac's word is that an app there uses it
(`StatsForNerds.hears`), the strip ends with a microphone and a small level, and the panel has a Microphone section
last: its format, the level, its packets. Otherwise nothing of it shows and nothing is measured.

- `MicrophoneLevel` (pure): a buffer's five levels, 0 to 1 between 60 and 10 dB under full scale, even in decibels.
- `MicrophoneMeter`, one a capture: fed on `sill.mic` where the samples already pass (`MicrophoneCapture.send`). With
  no meter on screen a buffer costs one look at a lock. With one, five root mean squares (Accelerate) each 100 ms, handed to
  the meter on the main thread past SwiftUI.
- `MicrophoneMeterView`: Core Animation layers set ten times a second, carried between by the render server. No timer,
  no display link, no view's body.
- Nothing new on the wire, no sample kept; Copy has the two rows, never sound.

## The copy

```
Sill Stats for Nerds
2026-12-21 14:03:22 -0500
Sill for iPhone 0.7.1 (4) · Sill for Mac 0.7.1

Picture
1958×1188 · HEVC · scale 1×
…
```

One line per row in the panel's words, under each section's title, and the graph as its low and high. Left out (DEFAULT,
told to Noah): anything that names a person or a place on a network. The Mac's name is the one such row in the panel and
is never copied; the figures carry no device name, address or pairing identity at all (models, OS and Sill versions
stay). Tests/checks/stats-for-nerds proves it.

## The wire: kind 58

Kind 58 (`macStats`, Sources/StreamProtocol/MacStats.swift), both ways as the clipboard's kind 32:

- A device's hello says `stats` 1 (it shows the Mac's figures); a host's window list says `stats` 1 (it sends them).
- A device whose switch is on sends `{}` to a host whose list says `stats` 1; `{"stop":true}` when the switch goes off.
  A move to a new connection asks again (the Mac keeps an ask per connection).
- The host sends `MacStats` (`macOS`, `model`, `encoder`, `captured`, `encoded`, `skipped`, `encodeMs`, `encodeMaxMs`,
  and since 2026-12-22 `asked`, `heldBy`, `displayHz`, `ageMs`, `ageMaxMs`, and each device's own `sent`, `dropped`, `link`
  and `linkMbps` (`askedMbps`, a target held under what the Quality asks, is in the message and sent by no Mac yet), each
  optional) once a second, at the stats line's own tick (no timer of its own), only to a connection whose hello
  said `stats` and that asked with no stop since, and builds it only while one has. At most 4 KB; about 250 bytes.
- An older Mac never says `stats`, so it is never asked and the Mac rows show what the device knows and the line about
  a newer Sill for Mac; an older device never says it, so it never gets the kind (and 58 is `.unknown` to it anyway).

## Efficiency

- Off: no subscription, no timer, no view, no ask; the Mac builds nothing.
- On: the figures follow the client's own once-a-second `linkStats`, no timer of their own; the new per-message work is
  counters (bytes, keyframes, waited frames) and nothing else; the renderer's counts are read once a second while frames
  come (for the Mac's log too, so whether the switch is on or not); the graph
  is one path drawn once a second. The figures live in their own object that only the overlay watches, so a second's
  numbers never lay the stream screen out again.
- The Mac: the encode time adds a sum and a maximum under the lock that already timed each frame; the message is built
  only while a device asks.

## Wiring for the drafts

The overlay keeps off any view marked `.statsKeepOff()` (StatsOverlay.swift: a preference of the view's frame in the
stream screen's space), and the placement (`StatsForNerds.place`) moves it to the next free corner. When each draft is
merged with this branch (done in branch stats-on-build, the test build with this merged, 2026-12-21: the list below as
it was planned; what was built is after it):

- **#566 (the Duo cover's camera column and pill, branch duo-real / duo-c):** add `.statsKeepOff()` to the camera
  corner's view (CameraCornerView) where it draws over the stream screen, and in `StatsSampler.figures` (StatsOverlay.swift,
  the comment "The Mac's battery, only from a Mac that has one") set
  `f.macBattery = client.macBattery?.percent; f.macCharging = client.macBattery?.charging == true`.
- **#548 (the touch controller):** add `.statsKeepOff(controllerShown)` to each control's view (the sticks, the buttons,
  View and Menu). Where all four corners are taken the panel cannot open and the strip shows.
- **#553 (the Unlock button):** add `.statsKeepOff()` to the button.

What stats-on-build built: the cover's camera itself, its lens and the pill iOS draws over it upright (CameraCornerLayer,
whatever style it shows; not the style's whole area, which on its side reaches into the picture's top and pushed the
overlay off its corner), and the words under the pill; the Mac's battery from `client.macBattery`; each touch control's touch rectangle
(TouchPadView hands them to TouchPadLayer after each layout, which says them as the preference); the Unlock button's card
(UnlockButton); the Duo's fold band (StreamScreen). With the touch controller on, no corner is free for the panel in any
pose; the bands find it room between the controls, under View and Menu and beside the D-pad down to the sticks: as a
book, open flat, in Full Screen and on an iPad. On a phone held sideways (an iPhone, the Duo's cover) the controls leave under 88 points
anywhere (the harness's iPhone about 79 between View and Menu and the sticks), so the strip shows there and a tap on it
opens nothing; the strip goes beside the left triggers or under them.
