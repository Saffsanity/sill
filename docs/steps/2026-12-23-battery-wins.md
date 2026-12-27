**The battery audit's free wins: silence is not sent, a muted device gets no sound, the picture stops soon after you leave Sill, and small regular work that nobody sees is gone (2026-12-23, branch `battery-wins` from `test-build-071-fixes-2` at 85acd38be).**

Noah, 2026-12-23: "We want to optimize for battery life with our codebase", and "Don't overthink latency and battery, let's make
choices in the moment" / "Just need to consider both". The audit (the handoff's next/battery-audit/AUDIT.md) lists six wastes, A1 to
A6; each is a commit of its own here, so any one can be dropped. Its section B, the choices, is not touched.

## The wins

- **A1, silence is not sent** (docs/audio-plan.md, "Silence is not sent").
- **A2, a muted device gets no sound** (docs/audio-plan.md, "A muted device gets none"): it tells the Mac (kind 65), which sends it none
  and encodes none while nobody hears it.
- **A3, the picture stops 3 s after Sill is left** (`BackgroundStay.settle`; kind 65's `picture`): Stay Connected in the Background goes
  on keeping the connection, but the full picture came along for up to 30 s, 75 MB of cellular data at worst. Now the Mac sends that
  device no picture, no sound, no ticks and no pointer, and the encoder encodes nothing while no other device takes the picture
  (`StreamServer.pictureRests`, `HEVCEncoder.rests`: the newest captured frame is kept). As Sill comes forward the device takes the
  picture again and the Mac sends a keyframe at once, of the newest frame, as when a device joins. Picture in Picture counts as
  Sill running, so its picture goes on; a glance under 3 s costs nothing. A window of Sill's alone in the background on an iPad, with
  another in front, still gets its picture.
- **A4, a window's thumbnail is sent only when it changed** (`CatalogLook.takesThumbnail`, `sendsThumbnail`): byte for byte the last one
  (ImageIO gives the same bytes for the same picture) is not sent, and the streamed window's is not even taken again while no frame of
  its picture came since, but every 30 s. A device that joins, or a Mac unlocked, still brings every one (`thumbStamps` emptied, as
  before). A device drops one it has from an older Mac before it draws. `thumb.sent` and `thumb.same` in the log's second lines.
- **A5, the stream screen is not drawn again every second** for figures nobody sees: `linkStats` was `@Published` on `StreamClient`, so each
  closed second drew every view that observes it. It is now `LinkSecond`'s, an object of its own, followed by the Settings panel's readout
  (`EachSecond`, while the panel is open), Stats for Nerds' sampler, the reporter to the Mac and the DEBUG readout. Read through for
  views that leaned on that second's redraw for something not published (the pointer's feed, Start in Full Screen's look, the
  idle hold, the pads' readings): each is asked for as it is used, or set beside something published.
- **A6, the Mac's small timers**: the microphone's and the camera's once-a-second timers run only while there is something to count (a
  session, an offer in its grace, the output still running: `resting`, `keepTime`), so a Mac with no device wakes for neither. The
  pointer's shape is read twenty times a second only while the Mac is used, by its own mouse and keys or a device's, and for a second
  after; twice a second else (`CursorPace`). One read took 0.2 ms here, about 0.4% of a core at twenty a second; asking the window
  server whether there was input took under 0.1 µs. Sill Camera's own asks, four a second, are left as they are: its queue drops
  words a second old, the saving is under 0.07% of a core, and a changed camera extension is one macOS has to replace.

## What an older device or Mac gets

Exactly what it got: silence is left out only while every listening device says `soundRests` in its hello, and kind 65 goes only to a
Mac whose window list says `deviceTakes` (docs/COMPATIBILITY.md). A4 to A6 change nothing on the wire but how often a thumbnail goes.

## What a person could notice

- A sound that ends 10 s or more of silence starts whole, up to about a tenth of a second behind the picture (as long as the
  device's output takes to start, 300 ms at most), and is back in step within about a minute.
- Unmuted, the sound is back after one round trip and the output's start; it was at once before.
- Back in Sill after more than 3 s away: the last picture until the new full one, one round trip later. A glance under 3 s: nothing.
- A pointer whose shape an app changes by itself, nobody touching anything, shows up to half a second late.

## Verified, and not

- Loopback (`Scripts/quiet-check/run.sh`, two synthetic hosts, 26 gates): a silent minute's sound was 6,000 messages and 174 kB and is
  none; the first sound after it left within 40 ms, whole, its seqs unbroken; an older device beside a new one got every packet; muted,
  none came; away, no picture, sound or tick came and no frame was encoded; the picture was back 61 ms after it was asked for, a
  keyframe first.
- The pure checks named above, their new cases and mutants.
- Not tried: a real device (how long its output takes to start, on Bluetooth too; the return after 3 s away; Picture in Picture's
  start within those 3 s), thumbnails of real windows, and any battery figure. How much a device saves is not known.
