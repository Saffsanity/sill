# The Mac's sound on the device — the plan

Since 2026-11-18 (branch `sill-audio`) `AudioEncoder`, `AudioDecoder`, `AudioPlayout` and the packetizer
(`PCMChunk`, `AudioBlock`, `AudioPacketizer`) are in `Sources/SillAudio`, a library both apps link, and
`AudioKey`, `AudioSourceRule`, `PCMLayout` and `AudioBufferTally` in `Sources/SillHost/AudioSourceRule.swift`;
the paths below are those of before.

2026-09-26. It stands alone: the implementer needs no other design document. Written from a
read-only survey of origin/main at 8b0d418 ("Merge pull request #18", update-notice), of the
`remote-pacing` branch at 3126821 ("remote pacing counts bytes") and of the plans that hold message
kinds (menu-bar-plan.md holds 24, 25 and 27; pointer-visibility-plan.md 26;
trackpad-gestures-plan.md 28). Line numbers were 8b0d418's; since the refresh below they are
643af6b's. Nothing was started: no host, no app, no ScreenCaptureKit call, no sound captured, and
never the Mac's video encoder. Two read-only probes
ran, both in memory on a synthetic signal: AudioToolbox's encoders and decoders on this Mac (macOS
27.0 26A428, Xcode 27.0), and the same program inside the iOS 27.0 simulator runtime (`simctl spawn`
of a command-line binary; nothing installed). They and their output are in the session's scratch
folder `…/scratchpad/audio-plan/probe/` (`formats.swift`, `realtime.swift`, `run-realtime.txt`,
`run-realtime-sim.txt`). Apple's own account of ScreenCaptureKit's audio is WWDC22 session 10155,
"Take ScreenCaptureKit to the next level"; availability comes from the SDK headers (SCStream.h,
CATapDescription.h, AudioHardwareTapping.h, AVAudioSourceNode.h).

**Critiqued the same day** against Apple's documentation (SCStreamConfiguration's audio properties,
SCContentFilter, WWDC22 sessions 10155 and 10156, AVAudioSession, AVAudioPlayerNode and AVAudioNode,
the engine's configuration-change notification, kAudioFormatOpus), against main at 150f781 (PRs #20
and #21 since 8b0d418) and every other branch and worktree, and with a third in-memory probe of the
same kind: AAC-ELD across an `AudioConverterReset`, and a decoder that joins mid-stream
(`…/scratchpad/audio-plan/critique/`, `reset.swift`, `reset2.swift`, `join.swift`). The plan below is
written as fixed; the section "Critique" says what changed and why. Scratch folders do not
survive a restart: each probe is one AudioToolbox file, and H0 rebuilds them from their descriptions.

**Refreshed 2026-09-27** against main at 643af6b ("Merge pull request #34", remote pacing), which
since 8b0d418 has gained the Mac's pointer (#31, kind 26), the Mac's menus (#36, kinds 24, 25 and
27), remote pacing (#34), the iPhone's portrait layout (#30) and the first-run tour (#35), and
against the three open pull requests that touch the same code: #37 (pairing at home: TLS at the
home door, one `Door` behind both listeners), #38 (three-finger gestures, kind 28) and #39 (away from
home: kind 16's `away` and `link`, the move home). Every branch and worktree was read again for
message kinds and project-file IDs. Nothing was built or run. Noah moved the sound into scope the
same day (Q13). The plan below is written as refreshed; the last section, "Refresh (2026-09-27)",
says what changed and why.

**Noah's request (2026-09-25, as relayed to this session):** "Another idea for the future is to
have Sill send audio back with the video." On 2026-09-26 he put it on the list to work on. On
2026-09-27, first in the list of what he wants worked on now: "Audio: the plan is done and parked as
a v2 feature by your earlier decision."

**Reading of it.**
- **What the device hears.** The sound of what streams: the picked window's app, or every app for
  the Desktop. Not a microphone, and not the device's own sounds.
- **In step with the picture.** The sound is never noticeably ahead of the picture, and trails it
  by as little as the sound's own path allows.
- **At no cost to the picture.** No frame waits for sound, nothing restarts for it, no new
  permission, and the CLI prints nothing new unless asked.
- **Now, not after v1.** BRIEF.md keeps audio out of v1 ("Out: … audio"), and this plan was written
  for after it. Noah's word on 2026-09-27 brings it forward (Q13): it is built now, and step 8
  records the decision in BRIEF.md and CLAUDE.md. Send Audio stayed off by default (Q1) until
  2026-10-27, when Noah set it on in Sill.app (PR #236; the CLI's `--audio` still opts in).

**A beta (2026-10-20).** Noah, about PR #94: "Check the sound branch and see if it is polished, if
so then merge as beta support." So Send Audio ships as a beta, off by default: the Mac's status
menu says "Send Audio (Beta)", Settings › Streaming "Send audio (beta)" with a footnote that starts
"Beta.", the CLI's `--audio` line "(beta)", and the device's Send Audio row a "Beta" tag ("Send
Audio, beta" to VoiceOver); the public words (README, the site inside `<!-- Sound` markers, the App
Store drafts) call the feature a beta, never the app (guideline 2.2). The beta takes four of the
open questions by default, each one place to change (the last section, "The beta", has the
changes and their checks): Q8, Send Audio is the Mac's alone, as Share Clipboard is; Q10, no
seventh button in Larger Picture's row 1; Q4 and Q5 as below (it plays with the silent switch on,
and devices start unmuted); Q16 and H12, codec quality Medium at +3.9 to +4.4 points of a core in
the harness (+4.0 on 2026-10-20), accepted while it was off by default (on in Sill.app since
2026-10-27, so P13 now measures the default). **What ends the beta:** P1–P16 pass on Noah's
devices (§11); H12 is met or Noah accepts the cost, with P13 (Sill.app's CPU in Activity Monitor,
sound on and off) measured; P5 is answered (Virtual Display and a minimized app: whether
ScreenCaptureKit still hears an app whose window moved off the main display); and P6 (the sync,
filmed) is measured. Then the labels come off; Send Audio's default was Noah's call (Q1), taken on 2026-10-27, before
these criteria were met: on in Sill.app.

**Two switches in the device's Settings panel (2026-10-27).** Noah: "I've decided the audio setting
should not be in the main button tray but instead in settings. Sound should be a toggle in the
settings menu." Q8 and Q10 as the beta took them are revised: a device's Settings panel sets Send
Audio for every device again (Q8's default: the host accepts a device's `sendAudio` from either door
and Sill.app saves it as a menu click), and no bar has a Sound button (Q10): the device's own mute
is the **Mute** switch right under Send Audio (off by default). The last section, "Two switches in the device's
Settings panel", has the changes and their checks; the sections above keep the design as it was,
each marked where it changed.

**The Sound key (2026-12-27).** Noah: "For the sound key, your pick of C. I think we should go with C." The key
row has Sound beside Mic and Camera: Q10's "no bar has a Sound button" holds for the bar with Apps and
Settings alone since. The section "The Sound key", the last one, says how it works.

---

## Decision

### What the sound is of

| Source | What the device hears | The audio stream's filter |
|---|---|---|
| A window (regular mode) | Every sound of that window's app: all its windows and tabs | `SCContentFilter(display: main, including: [app], exceptingWindows: [])` |
| A window on the virtual display | The same | The same (sound does not depend on the display) |
| The Desktop | Every app's sound but Sill's: the whole Mac | `SCContentFilter(display: main, excludingApplications: [Sill], exceptingWindows: [])`, as the Desktop's picture (StreamCoordinator.swift:1065-1074; the CLI, with no Sill app to leave out, excludes nothing) |
| The test pattern (`--synthetic`) | A test tone | none: `SyntheticAudio` (§4.2) |

- **Sound is per app, always.** In WWDC22 session 10155 Apple says ScreenCaptureKit filters audio
  only at the application level: a single-window filter captures all of the owning app's sound,
  including windows that are not in the video, and excluding one window's sound means excluding
  its whole app. So there is no "just this window" sound. It also means window capture does carry
  sound: `SCContentFilter(desktopIndependentWindow:)`, today's window filter
  (StreamCoordinator.swift:1035), would bring the app's. The plan takes the sound from a stream of
  its own anyway (next point), so nothing depends on either reading. WWDC22 session 10156 says the
  same ("audio capture can only be filtered at an application level"); neither session nor the
  documentation says whether a display filter hears an app none of whose windows is on that
  display (the virtual display, a minimized app, a second display). P5 checks; if it does not, the
  app's sound stream takes `SCContentFilter(desktopIndependentWindow:)` of the streamed window
  instead (all of the app's sound, per 10155) and starts again when that window closes or another
  window of the app is picked.
- **A stream of its own.** The sound comes from a second, audio-only SCStream, not from
  `capturesAudio` on the picture's stream:

| | Sound on the picture's stream | **An audio-only stream (chosen)** | Core Audio process tap |
|---|---|---|---|
| A resize, rotation, Aa step, rate or quality change, the encoder fallback | The sound stops and starts with every restart | Untouched: the app is the same | Untouched |
| Another window of the same app | The sound restarts | Untouched | Untouched |
| Send Audio on or off | A restart of the picture (a running SCStream is never reconfigured) | The sound's stream starts or stops; the picture never notices | The same |
| A failure of the sound | Can end the picture's stream | Ends only the sound | Ends only the sound |
| Extra cost | none | One more SCStream, whose 2×2, 1 fps picture is thrown away | An aggregate device and an IOProc |
| Permission | Screen Recording (Sill has it) | Screen Recording (Sill has it) | A second one, "System Audio Recording Only" (`NSAudioCaptureUsageDescription`), and macOS 14.2 (`AudioHardwareCreateProcessTap`, AudioHardwareTapping.h) |
| Can keep the Mac quiet while the device plays | No | No | Yes (`CATapMutedWhenTapped`, CATapDescription.h) |

  Rotation and Aa are everyday gestures, and music under a window that restarts must not drop
  out. The tap's one gift, a quiet Mac, costs a new permission: later (§14).
- **Sill's own sound never goes out.** `excludesCurrentProcessAudio = true` on the audio stream
  (Sill plays none today; a future alert would otherwise loop back), and the Desktop's filter
  excludes Sill's app as the picture's does.
- **The format.** `sampleRate = 48_000` and `channelCount = 2`, ScreenCaptureKit's defaults, set
  explicitly (it takes only 8, 16, 24 and 48 kHz and 1 or 2 channels; anything else silently
  becomes 48 kHz stereo: SCStreamConfiguration's documentation). Each buffer is a `CMSampleBuffer`
  wrapping an audio buffer list in that format (SCStream.h); Apple's sample code reads it as the
  standard format, 32-bit float with a buffer per channel. The host reads each buffer's
  `AudioStreamBasicDescription` and never assumes its sample format or layout. That format, how
  many frames a buffer holds and how long after its time stamp it arrives are not documented: the
  first buffer's log line says all three (§4.10), and P2 records them.
- **What ScreenCaptureKit does not hear.** Sound played by system daemons rather than by an app,
  such as a FaceTime or phone call relayed from an iPhone (third-party reports), and possibly the
  system's alert sounds. Apps that play through helper processes are attributed to their app in
  Apple's own demo (Safari, whose media plays in a WebKit process); P4 checks the rest.

### Which codec: measured

The probe fed 6 s of a busy signal (noise at −24 dBFS under three tones, 48 kHz stereo float)
through each AudioToolbox encoder in capture-sized chunks, decoded every packet as soon as it
existed, and found a 4 ms burst in the output. "End to end" runs from the burst entering the
encoder to leaving the decoder, with the smallest constant playout offset that never runs dry. It
counts the chunk's own length (the encoder gets whole chunks: ELD 512 with 1024-frame chunks is
1024 + 256 frames, 26.7 ms), packetizing, the codec's own delay and the chunks' misalignment; no
network, no buffer.

| AudioToolbox codec | Frames a packet | Codec delay (priming) | End to end, 480-frame chunks (10 ms) | End to end, 1024-frame chunks (21.3 ms) | kbps at a 128k target | at 96k | Encode / decode CPU, of one core |
|---|---|---|---|---|---|---|---|
| AAC-LC `aac ` | 1024 (21.3 ms) | 2112 | 74.7 ms | 65.3 ms | 130.4 | 100.7 | 0.49 % / 0.05 % |
| AAC-LD `aacl` | 512 (10.7 ms) | 512 | 30.7 ms | 32.0 ms | 129.3 | – | 0.52 % / 0.06 % |
| **AAC-ELD `aace`, 480** | 480 (10.0 ms) | 240 | **15.0 ms** | 35.7 ms | 129.3 | 97.2 | 0.52 % / 0.07 % |
| **AAC-ELD `aace`, 512** | 512 (10.7 ms) | 256 | 25.3 ms | **26.7 ms** | 131.1 | – | 0.51 % / 0.07 % |
| Opus `opus`, 5 ms | 240 | 312 | 16.5 ms | 32.5 ms | 131.0 | – | 0.98 % / 0.39 % |
| Opus, 10 ms | 480 | 312 | 16.5 ms | 37.2 ms | 121.6 | 91.2 | 0.95 % / 0.32 % |
| Opus, 20 ms | 960 | 312 | 26.5 ms | 46.5 ms | 97.9 | 69.9 | 1.00 % / 0.32 % |

- **Silence costs little:** AAC-ELD about 5 bytes a packet (3.9 kbps), Opus 4 (3.2 kbps).
- **Defaults, when the packet size is not asked for:** AAC-LC 1024, LD 512, ELD 512, Opus 120
  (2.5 ms). Rate control: the AAC family "long-term average", Opus "variable".
- **The iOS side.** The iOS 27.0 simulator runtime has the same encoders and decoders (`aace`,
  `aacl` and `opus` among them) and gave the same packets, delays, latencies and bitrates.
- **CPU.** Upper bounds on an M-series core: the probe copies Swift arrays around every call.
- **Not checked here:** Opus on macOS 14 or iOS 17, Sill's floors; this Mac has no such runtime.
  `kAudioFormatOpus` is documented from macOS 10.13 and iOS 11, but that is the constant, not an
  encoder at 10 ms that follows a bitrate: Apple's own forum example of AVAudioConverter encoding
  Opus (an Apple engineer, developer forums thread 763362) uses 960-frame (20 ms) packets.
  `kAudioFormatMPEG4AAC_ELD` is documented from macOS 10.7 and iOS 4, and AirPlay screen mirroring
  carries its sound as AAC-ELD (the unofficial AirPlay specification; the open receivers RPiPlay
  and WinAirPlay decode it as such).
- **Across a reset, and joining late** (the critique's probe). After `AudioConverterReset` the
  encoder starts again with the same priming (240 frames for ELD 480, 256 for 512), and a reset
  decoder, or a fresh one, finds each burst at its input frame + P again; what the encoder still
  held (at most F − 1 + P frames) is dropped. A decoder that starts in the middle of a stream gives
  noise for its first packet (−5 to −6 dB against the signal), −41 to −43 dB for the second, −64 dB
  for the third and the exact signal from the fourth (ELD's filterbank overlaps four frames).

**Chosen: AAC-ELD at 128 kbps, 48 kHz stereo,** 480 frames a packet (10 ms), or 512 when the Mac's
capture buffers come in multiples of 512 frames. The packet that divides the capture chunk evenly
is 9–10 ms faster end to end (the two bold cells); the host decides from the first buffer (§4.3)
and says which in the format message.
- **Why ELD, not Opus:** the same latency, about half the encode CPU and a fifth of the decode,
  certain on both floors, and Apple's own choice for the same job. Opus stays one field away
  (`codec`, §3.2; Q2).
- **Why not AAC-LC:** its 65–75 ms alone is more than the picture's whole path.

### Where the time goes

At home, the iPad on Wi-Fi, its own speaker, a 60 Hz panel. Each row counts once: the codec's
measured "end to end" already holds the capture buffer's length, and the need (§7.2, rule 2) holds
the device's own delays.

| Stage | Picture | Sound |
|---|---|---|
| Capture and encode | ≤ 1 refresh (≤ 16.7 ms), then a few ms of hardware HEVC | 15.0 ms (480-frame buffers, ELD 480) or 26.7 ms (1024-frame buffers, ELD 512): the buffer and the codec, measured; plus the buffer's delivery after its last frame, not documented (P2; 0–10 ms assumed) |
| The link | frame age 8–10 ms (measured 2026-09-22, from the stamp at encode-out) | the same connection: 2–5 ms at the floor |
| The worst of the link | none: a frame is shown when it arrives, late or not | the jitter cover, 20–80 ms: the 4 s safety keyframe (1–2 MB) goes out ahead of the next packets, 30–80 ms at 200–400 Mbps and more on slower Wi-Fi (this project measured 50–100 ms frame-age spikes from it, with AWDL on) |
| On the device | decoded and shown in 1–2 refreshes (17–33 ms) | one packet held (10.0–10.7 ms), the IO buffer (5.3 ms), the speaker's output latency (5–15 ms), 2 ms of margin; decode under 0.1 ms |
| **In all** | **40–60 ms** (estimated) | **60–155 ms** (estimated: 15–27 + 0–10 + 2–5 + 20–80 + 10–11 + 5 + 5–15 + 2) |

- **So the sound trails,** by 20–115 ms at home, typically about 50 ms (3 frames at 60 fps): its own
  path is the longer, and the guard (§7.2, rule 4) keeps it at least a frame behind the picture's
  arrival. That is under the ~125 ms at which late sound is noticed (ITU-R BT.1359: detectable at
  45 ms early or 125 ms late; acceptable to 90 ms early and 185 ms late). Early sound: "What the
  guard cannot see", below.
- **"1–2 frames behind" is the rule, not the measure.** When the sound is ready in time, the device
  plays it one frame of the stream's rate after the picture. It rarely is: the 4 s safety keyframe
  (HEVCEncoder.swift:168, `fps * 4`) puts 1–2 MB in front of the next
  packets every 4 s, and a buffer that does not cover it clicks every 4 s. A glitch is worse than
  30 ms.
- **Bluetooth and AirPlay.** AirPods add 150–250 ms, which AVAudioSession's `outputLatency` reports;
  the need takes it (rule 2), so the sound trails by that much more, 170–360 ms, past BT.1359's
  185 ms for the slower ones. On AirPlay, Apple's `outputLatency` documentation warns of 2 s. The
  picture is not delayed to match: latency beats quality (Q7).

### How the device keeps time

- **One clock: the host's wall clock.** Every audio packet's header carries the host wall-clock
  time (seconds since 1970) at which its first decoded sample played on the Mac. That is the clock
  the video's header already uses (StreamMessage.swift:70; the frames'
  `Date().timeIntervalSince1970` at encode, StreamCoordinator.swift:1126).
- **No clock sync, no new round trip.** The device never needs the offset between the Mac's clock
  and its own. It needs a stable reference: **the floor**, the smallest (arrival − time stamp) among
  the audio packets of the last 10 s. A packet stamped T is due at the ear at `T + floor + delay`
  on the device's monotonic clock.
- **Drift.** The two clocks drift apart by tens of ppm. The sliding minimum follows the drift, and
  the playout follows the floor by adding or dropping single frames, never by a jump (§7.2).
- **Why not the ping pairs.** The pong carries no host time: the host echoes the ping's header time
  stamp and payload unchanged (StreamServer.swift:1209-1212), and the device reads only the payload
  (StreamClient.swift:2754-2759).
  - Adding the host's time to the payload would break the move's fence on every older device: it
    compares a pong's whole payload with its nonce (SessionLink.swift:149).
  - The pong's header time stamp could carry it, since nothing reads it, but nothing needs it: the
    host already stamps every audio packet, 100 times a second.
  - The ping pairs keep one job: their round trip tells a host clock step from network jitter
    (§7.2, rule 13).
- **The picture's lag, from the frames.** Each frame's (arrival − time stamp) against the same
  floor, the median of 2 s, plus the display's own delay (decode and the next vsync). It can be
  negative, since the floor is the sound's and the sound's own path (buffer, codec) is the longer;
  it is never clamped. The sound's delay is at least that plus one frame (the guard).
- **What the guard cannot see.** A frame's stamp is taken when its encoding comes out
  (StreamCoordinator.swift:1126), the sound's at capture. So the picture's own time on the Mac, V
  (the capture's delivery, a wait in the encoder's mailbox, the encode), is invisible to the device,
  and where the guard decides, the sound can lead the glass by V − 1 frame: V is a few ms to about
  20 ms on the hardware encoder (no lead at 60 fps; up to ~15 ms at 120 fps, where a Retina frame
  takes about a refresh to encode and may wait for the one before) and one or two frames' time on
  the software encoder (up to ~30 ms of lead at its 60 fps). Both are under the 45 ms at which
  early sound is detected, and at home the guard rarely decides: the need, which covers the
  keyframe, keeps the sound 20–115 ms behind. P6 measures it; §14 has the fix (the host sends V)
  should the sound ever be early.

### How sound shares the link

- **At home it never counts against the picture.** The delta-drop rule drops a frame when more
  than 2 messages are unacknowledged (`inflight > 2`, StreamServer.swift:1291). Audio at 100
  messages a second counted there would drop frames all the time. Audio goes out as the tick and
  the Mac's pointer (kind 26) do, straight to the connection (StreamServer.swift:217, :255): not
  counted in `inflight`, with a cap of its own (§4.6).
- **Away, "audio first, video drops."** Remote pacing (PR #34, on main) counts a remote client's
  backlog in the bytes its connection has not taken yet (`pendingBytes`: everything `send` hands
  over; ticks and kind 26 go around it). Audio bytes count there, because the link carries them:
  against the budget (`remoteBacklogBudget`, 256 KB, or what the last keyframe left behind it plus
  `remoteBacklogSlack`, 128 KB), the hold behind a keyframe still being taken (`remoteHoldCap`,
  512 KB) and the idle mark (`remoteIdleBytes`, 16 KB). `paceRemote` decides for frames only: it
  drops frames, never sound. On a link that cannot carry both, the picture loses frames and waits
  for keyframes while the sound keeps its 16 KB/s.
- **The keyframe a remote client waits for** is asked for once at most `remoteIdleBytes` waits,
  about a second of sound. A link that carries the sound takes each packet as it comes, so what of
  it waits stays a few KB and the ask is not held back; only on a link too slow for the sound
  itself (under about 200 kbps with its headers) does the picture wait behind it, which is this
  rule.
- **Ticks.** A remote client skips a tick right after anything went out (StreamServer.swift:216),
  and with PR #37 every TLS client at home does too (`encrypted`; one on the USB cable gets none):
  while sound flows, a packet every 10 ms, they get none, and the sound keeps the radio awake
  instead. The plain home door (the CLI's default, development builds) keeps every tick.
- **The link report (PR #39, open)** counts the frames pacing withholds (the sound it never
  withholds) and measures what the link carried from the bytes it took, the sound's included; its
  suggestion keeps 30 % in hand, more than the sound's 200 kbps with headers against Low's 4 Mbps.
- **The limit.** Sound cannot overtake video already handed to the connection: one TCP stream, in
  order. At home that is the keyframe in front (the jitter cover above). Away, remote pacing lets
  256 KB queue (more, by the slack, after a keyframe that left more behind it), and behind a
  keyframe the link is still taking, that keyframe and up to 512 KB more: at 4 Mbps 0.5 s, and
  1–4 s behind a keyframe (a 300 KB one and a full hold is 1.6 s). The sound waits as long as the
  picture does. They stay together, and the device's buffer follows the picture (§7.2, rule 4). A
  send queue with priorities (§14) would let sound pass frames Sill has not yet handed over, never
  a keyframe already on its way; only a connection of its own could.
- **Never a delay for frames.** Audio is encoded on its own queue and handed to the network queue
  as one small message (about 190 bytes) the moment it exists. A frame never waits for sound, and
  sound never waits for a frame.

### Controls

- **Send Audio: a host setting, off by default in the first release with sound; on by default in
  Sill.app since 2026-10-27 (Noah, PR #236), the CLI's `--audio` opting in.**
  - The Mac keeps playing its own sound (ScreenCaptureKit does not silence the source). A device
    beside the Mac, the common case, would double every sound 60–155 ms late until someone mutes
    one of them.
  - The CLI's output stays byte for byte without `--audio`.
  - The pattern the virtual display and Direct Wireless set: off until Noah has tried it, then his
    call (Q1).
  - The Mac's sound leaving the Mac is something the Mac's settings should show.
  - A device can turn it on from its Settings panel, like the other stream settings, and Sill.app
    saves it (Q8). **Since the beta (2026-10-20), the Mac's alone** (Q8's alternative, taken as
    the beta's default): only Sill.app's menu and Settings, and the CLI's `--audio`, set it; the
    Mac refuses a device's change of it, on or off, from either door, naming it in the log, and
    the device's panel shows the Mac's value, read-only (§4.1, §7.7). **Since 2026-10-27 (Noah),
    a device's again**: its Settings panel's Send Audio switch, saved on the Mac like Quality, for
    every device (the last section).
- **Sound: a button in the device's bars,** only while the Mac sends sound: in every bar that holds
  it, and on a phone held upright at the end of the thumbnails' row, row 1's approved five kept
  (§7.6; with Larger Picture, which has no thumbnails' row, row 1 before Settings from 384 pt:
  "Merged with main at 5c323e6"); and a switch for the same thing in the Settings panel's group for this device, on every
  layout, the only one where no bar holds the button (a Slide Over). It mutes this device alone, at
  once, without asking the Mac. The Mac keeps sending (16 KB/s), so unmuting is quick too (about
  0.1 s, while the device's audio engine starts). The device remembers it. **Since the beta
  (2026-10-20):** no Sound button in Larger Picture's row 1, which stays main's (Apps, Menus while
  the Mac sent its menus, Aa, Keyboard, Desktop, Settings); there, as in a Slide Over, the panel's
  switch is the only Sound control (Q10, as the beta took it; §7.6). **Since 2026-10-27 (Noah): no
  Sound button in any bar** (since 2026-12-27 the key row has a Sound key: the last section). The device's own control is the **Mute** switch right under Send Audio in the
  Settings panel (on mutes; off by default), for every Mac with sound, Send Audio on or off (the last section).

### Not in this step

- A quiet Mac while the device plays (the Core Audio tap: Q6, §14).
- Sound from the device to the Mac (a microphone).
- One window's sound alone (ScreenCaptureKit's policy is per app).
- Opus, other bitrates, any codec or bitrate choice in a UI (Q2, Q3).
- Delaying the picture for Bluetooth headphones (Q7).
- A path of its own for the sound, past a keyframe on the wire (§14).
- Silence suppression on the host (silent packets cost 8–12 KB/s with their headers on a still
  link, §8).
- Sound while the app is in the background (no `UIBackgroundModes`). Since Picture in Picture (#291,
  docs/picture-in-picture-plan.md) the Info.plist has the audio mode, which iOS needs for Picture in
  Picture: the sound plays with the app away only while that window plays the picture
  (`PictureInPicturePolicy.soundHeard`), or since 2026-12-28 while this device's microphone goes on under Sill's Live
  Activity (`LiveActivities.hearsMac`: a call), and never otherwise.

---

## Final plan

### 1. Scope

**In this step:**
1. **The wire.** Kind 43 carries a format (JSON) and packets (binary) of the sound (§3). The hello
   lists what the device plays; kinds 16 and 17 gain `sendAudio`; ClientStats gains two optional
   fields.
2. **The host.** An audio-only ScreenCaptureKit stream that follows the streamed app (or a test
   tone), an AAC-ELD encoder on its own queue, and a send path that never counts against the
   picture. Send Audio (off by default), the CLI's `--audio`, and log lines only when it is on.
3. **Sill.app.** Send Audio in the status menu and in Settings › Streaming, the Permissions pane's
   words, and "sound" on the card's source row while a device gets it.
4. **The device.** A pure playout model (the floor, the jitter buffer, the picture guard, drift by
   single frames), an AAC-ELD decoder, AVAudioEngine playback through an `AVAudioPlayerNode`, the
   session's category and interruptions, the Sound button in every layout's bar and the Sound
   switch in the panel's group for this device, and the panel's Send Audio row.
5. **Tests.** Three pure checks with mutants, new cases in the existing checks that name kinds and
   in the phone's layout check, an encoder-free harness with a test tone, and the CLI byte for byte.

**Not in this step:** see "Not in this step" above.

### 2. The design on one page

```
 ┌──────────────────────────── Mac (Sill.app / SillHost) ─────────────────────────────────┐
 │ main actor  StreamCoordinator.select(…) ─▶ picture pipeline (unchanged)                │
 │             `active`'s didSet (with the pointer's and the menus') ─▶ AudioPipeline     │
 │             .follow(app | desktop | test | none); the same app, running → nothing      │
 │ sill.audio  AudioCapture (SCStream, sound only; its 2×2, 1 fps picture thrown away)    │
 │             or SyntheticAudio (--synthetic) ─▶ PCM + host time                         │
 │             AudioPacketizer: 480/512-frame blocks, stamps, gaps → segments (pure)      │
 │             AudioEncoder: AAC-ELD, 128 kbps (AudioToolbox) ─▶ packet, wall-clock stamp │
 │ sill.net    StreamServer.broadcastAudio: devices whose hello plays "aac-eld";          │
 │             the format first; not in `inflight`; in `pendingBytes` away; a cap ────────┼─▶ kind 43
 └────────────────────────────────────────────────────────────────────────────────────────┘
 ┌──────────────────────────────── device ────────────────────────────────────────────────┐
 │ network q.  MessageReader; kind 43 parsed, frames: both stamped on arrival, handed on  │
 │ sill.audio  AudioPlayout (pure): floor, need, picture's lag, dedupe → late? place?     │
 │             a frame more or less? a jump?                                              │
 │             AudioDecoder (AAC-ELD → float) ─▶ fades, ±1 frame ─▶ AVAudioPlayerNode     │
 │             AVAudioEngine: player → main mixer → output; session .playback, mixes      │
 │ main        Sound (the bars, the panel: mute, local), Send Audio row (kind 17), speech │
 └────────────────────────────────────────────────────────────────────────────────────────┘
```

### 3. Wire protocol

#### 3.1 Kind 43 (`Sources/StreamProtocol/StreamMessage.swift`, continuing the enum)

```swift
    // The Mac's sound (Audio.swift), after the menus' 24, 25 and 27, the pointer's 26 and the trackpad gesture's 28,
    // and after 29–42, which PR #66 (Sill Viewer, with #72 and #73) and #78 (the clipboard's 32) take. Older readers
    // map it to `.unknown` and skip it.
    case audio = 43          // host → device: AudioMessage — the sound of what streams: a format (JSON AudioFormat),
                             // then packets (binary AudioPackets). Only to a device whose hello lists the codec
                             // (Hello.audio), and only while Send Audio is on
```

- **Who skips it.** Every device and test client since b67f87d (2026-09-23): `parseHeader` maps an
  unknown kind to `.unknown` (StreamMessage.swift:116), MessageReader reads it whole like any other
  kind under its cap, and the client's `handle` ignores it (StreamClient.swift:2792-2793). A device
  from before this step is never sent one anyway (§3.5).
- **Its size.** A format is under 1 KB and a packets message under 1 KB at 128 kbps, far under
  `maxOtherHostPayload` (4 MB, MessageReader's cap for anything but frames); §3.2's parser caps
  them at 4 KB and 16 KB.
- **Nothing else changes** in kinds 0–42. The sound takes the next free number, and this section
  follows it (H0, Q12). On 2026-09-27 24 to 27 were on main (PRs #31 and #36), 28 was PR #38's
  `gesture`, and no branch held 29 or above, so the sound took 29. By 2026-10-14 PR #66 (Sill
  Viewer; #72 and #73 build on it) held 29 to 42 and #78 (the clipboard) 32, so the sound moved to
  43 (the last section, "Kind 43").
- **The checks that name the free kinds.** On main `protocol` and `menus` say 29 reads as unknown,
  `pointer-control` that every kind from 29 to 254 does, and `compatibility` that 29 is not this
  build's. With the sound, 43 is `audio`, and 29 (PR #66's) and 44 read as unknown
  (`pointer-control`: 29 to 31, 33 to 42 and 44 to 254 since the merge with main at 5c323e6, 32
  being the clipboard's; `compatibility`: 29, 42 and 44). Mutants that
  renumber a kind onto 29 (with #38: `menus`' "the fetch at 29", `pointer-control`'s "kind 26
  numbered 29" and `compatibility`'s "kind 28 as 29"; on main on 2026-09-27 only the second) would
  no longer compile, as a kind renumbered onto a taken one does not: they move to numbers no plan
  will take (250 to 254), and `pointer-control`'s "numbered 30" with them, so the next kind moves
  none of them (H3).

#### 3.2 The payloads (`Sources/StreamProtocol/Audio.swift`, new; the iOS app gets it through the package, no pbxproj entry)

A kind 43 payload's first byte says what follows. A type this build does not know is skipped.

```
type 1  format:   JSON AudioFormat
type 2  packets:  epoch UInt16 · seq UInt32 · flags UInt8 · count UInt8 · count × (length UInt16 · bytes)
                  big endian, like the header; flags bit 0 = the first packet of a segment (reset the
                  decoder); bits 1–7 zero, ignored by readers
```

```swift
/// Host → device (kind 43, type 1): how to decode what follows. Sent to each device before its first
/// packet of an epoch, and again for every new epoch (a new encoder: the app changed, Send Audio
/// came on, the capture restarted). JSON; every field optional (HostSettings.swift's rules).
public struct AudioFormat: Codable, Hashable, Sendable {
    /// "aac-eld" in this step. A device that does not play it ignores the sound.
    public var codec: String?
    public var sampleRate: Int?          // 48000
    public var channels: Int?            // 2
    public var framesPerPacket: Int?     // 480 or 512
    public var primingFrames: Int?       // 240 or 256: the decoded frames a new segment starts with that are the codec's own
    public var bitrate: Int?             // 128000, the encoder's target (display only)
    public var epoch: Int?               // the epoch of the packets this format belongs to
    public var cookie: Data?             // the codec's magic cookie (AAC-ELD: its AudioSpecificConfig); base64 in JSON
    /// What the sound is of, display only: "app" (then `app`), "desktop" or "test". A string, never an enum.
    public var source: String?
    public var app: String?              // "Safari": SafeText.label, at most 64 characters
}

/// Host → device (kind 43, type 2): one or more codec packets of one epoch, back to back.
public struct AudioPackets: Hashable, Sendable {
    public var epoch: Int                // UInt16 on the wire, wraps
    public var seq: UInt32               // the first packet's number in its epoch, from 0
    public var segmentStart: Bool        // flags bit 0
    public var packets: [Data]           // 1…255 of them; this host sends one
    public func serialized() -> Data     // the type byte included
}

public enum AudioMessage: Hashable, Sendable {
    case format(AudioFormat)
    case packets(AudioPackets)
    /// Nil for an empty payload, an unknown type, a count of 0, a length past the end, bytes left
    /// over, a format over 4 KB or packets over 16 KB. Never traps on any input.
    public static func parse(_ payload: Data) -> AudioMessage?
}
```

- **The header's time stamp** is the host wall-clock time (seconds since 1970) of the first decoded
  sample of the message's first packet (§3.3). The packets after it follow at
  `framesPerPacket / sampleRate` apart. **`isKeyframe`** is false.
- **Examples.**
  - A format: `01` then
    `{"app":"Safari","bitrate":128000,"channels":2,"codec":"aac-eld","cookie":"+AFAIAQA…","epoch":3,"framesPerPacket":480,"primingFrames":240,"sampleRate":48000,"source":"app"}`.
  - The first packet of a segment: `02 0003 00000000 01 01 00A2` and 162 bytes of AAC-ELD: 173
    bytes, 187 with the header.

#### 3.3 The time stamp: the video's clock

- **Converted when sent.** The host converts ScreenCaptureKit's presentation time (on the
  host-time clock, `CMClockGetHostTimeClock`, as the picture's frames) to the wall clock at the
  moment it sends each packet: `stamp = Date().timeIntervalSince1970 − (hostNow − hostTime)`. A
  wall-clock step on the Mac then shows in the sound and in the picture alike.
- **Which sample.** Packet n of a segment decodes, on a fresh decoder, to frames [n·F, (n+1)·F) of
  the decoded stream, which lags the input by P priming frames (F frames a packet; P =
  `primingFrames`). The probe found AudioToolbox's AAC-ELD decoder hands the priming out rather
  than trimming it. So the stamp is the host time of the segment's input frame `n·F − P`, taken
  from the capture buffers' own times (the packetizer keeps an anchor per buffer, §4.3).
- **The start of a segment.** Its first P decoded frames come before its first captured frame: the
  device drops them (§7.2, rule 9).
- **Checked end to end** by H4 and H5: a click at a known time lands at its stamp ±1 ms after the
  whole path.

#### 3.4 Fields added elsewhere (all optional, all additive)

| Where | Field | Meaning |
|---|---|---|
| `Hello` (Compatibility.swift:94-108) | `audio: [String]?` | The codecs this device plays, best first: `["aac-eld"]`. Nil: an older device, which gets no kind 43 |
| `StreamSettings` (HostSettings.swift:49-70) | `sendAudio: Bool?` | Send Audio. Nil: a host without sound, so the device shows no row and never sends it (the ledger's rule 9) |
| `HostSettingsChange` (HostSettings.swift:126-164) | `sendAudio: Bool?` | A device turns it on or off; `isEmpty` and `applied(to:)` include it |
| `HostSettingsState` (HostSettings.swift:92-120) | `audioNote: String?` | Why no sound comes although Send Audio is on ("couldn't capture the sound of Safari"); nil when all is well. The Mac's, the same for every connection (PR #39's `away` and `link` beside it are each connection's own) |
| `ClientStats` (Viewport.swift:38-53) | `audioBehindMs: Int?`, `audioLate: Int?` | That second's median of how far the sound trailed the picture as the device sees it (without the picture's time on the Mac, V: §Decision), -1 for a second with no sound played; the packets that came too late to play. Nil from a device that has played none this session |

#### 3.5 Compatibility

| Device | Host | Result |
|---|---|---|
| Older (any build since b67f87d) | This host, Send Audio on | Its hello has no `audio`, so it is sent no kind 43 (it would skip one). It ignores `sendAudio` and `audioNote` in kind 16. Nothing changes for it |
| This device | Older host (Sill for Mac 0.3.1, the public release; any CLI before this) | No kind 43; `sendAudio` nil: no row, no Sound button or switch. Since 2026-10-27: the Send Audio row off and disabled, its footnote "Beta. Update Sill on ‹Mac› to hear its sound on this ‹device›.", no Mute |
| This device | This host, Send Audio off | The row shows off; no button; no kind 43 |
| This device | This host, Send Audio on | This plan |
| The base's `sillclient.py` | This host | No hello, or one without `audio`: no kind 43. Kind 16 carries two more keys |
| A test client whose hello lists `audio` but that does not decode | This host | Gets kind 43 and may skip it |

#### 3.6 Rules for later changes

- HostSettings.swift's rules apply to `AudioFormat` and the new fields: JSON, optional, strings not
  enums, never renamed or retyped.
- The packets' layout is fixed: a change is a new type byte, never a changed type 2.
- A new codec is a new `codec` string, listed in the hello by the devices that play it. A host
  picks the first of a device's list that it can make; this host makes only "aac-eld".
- The first public builds set the compatibility floor for good (CLAUDE.md). If the sound ships in
  them, kind 43's two types, `AudioFormat`'s fields, the hello's `audio`, `sendAudio` and
  `audioNote` join it: kept as they are, and a later host still sends kind 43 only to a device
  whose hello lists the codec.

### 4. Host (`SillHostCore`, folder `Sources/SillHost`), file by file

**Base.** main at 643af6b. Remote pacing (#34) is in: §4.6 builds on its `pendingBytes`, H6 on its
harness (`Scripts/pacing`: the fake encoder, bottleneck.py, its cases; `Scripts/sillrelay.py` for
the remote door's slow link), and the device reads kind 43 through its MessageReader. Since the critique (150f781) main has also gained the Mac's pointer
(#31: kind 26, sent from StreamServer's tick; `PointerTestHooks`, whose `SILL_TEST_SOFTWARE_ENCODER`
and `SILL_TEST_LOOPBACK` every test host now runs with), the menus (#36: kinds 24, 25 and 27,
`MenuMirror`, which follows the source from `active`'s didSet as the sound will), the iPhone's
portrait layout (#30) and the tour (#35). Open and touching this plan's files, each merged into
this branch as it lands (§12): #37 (pairing at home: StreamServer's doors behind one `Door`, TLS at
the home door, the hello read inside TLS by the Door's gate), #38 (gestures: kind 28, its handler
and rate in StreamCoordinator, the panel's This iPad group) and #39 (away from home: kind 16's
per-connection `away` and `link`, `LinkJudge` in StreamServer's sweep, a second quality pair in
`HostConfig`, the move home).

#### 4.1 `HostConfig.swift` and `DeviceSettings.swift`

- **`HostConfig.sendAudio: Bool`,** required in `init` like every knob, so the compiler finds each
  place that builds one. `standard`: false. `validated()`: nothing to clamp. `changes(to:)`:
  "send audio off → on".
- **`streamSettings`:** `sendAudio: sendAudio`. **`applying`:** `if let v = change.sendAudio
  { c.sendAudio = v }`.
- **`DeviceSettings.accepted`:** `if let v = c.sendAudio { ok.sendAudio = v }`, from either door.
  It changes what a device hears of the Mac, not who can reach the Mac (Q8). With PR #39 a change
  from a device away goes through `applyingAway`, which puts the quality on the away pair and
  passes every other field on to `applying`: Send Audio, one value home or away, lands the same.
  **Since the beta (2026-10-20), refused instead** (Q8's alternative, taken as the beta's default):
  a device's `sendAudio`, on or off, from either door, is named in the log ("send audio (set on
  this Mac only)") and the rest of its change applies; only the Mac's menu and Settings, and the
  CLI's `--audio`, set it. The field stays in kinds 16 and 17. **Since 2026-10-27 (Noah), accepted
  again**, on or off, from either door, as at first: `ok.sendAudio = c.sendAudio`, through
  `applying` or `applyingAway` like any shared field (the last section).
- **Not in `restartNeeded`** (StreamCoordinator.swift:555-564): the sound has its own stream;
  `adopt` hands it over (§4.7).
- **Every other place** HostSettings.swift's header lists for a new setting (Sill.app's
  `HostSettings` and `DebugHooks`, the ledger, the panel, the mock, `sillclient.py`) is in §6 and
  §7.

#### 4.2 The sources: `AudioCapture.swift` (new) and `SyntheticAudio.swift` (new)

Both conform to:

```swift
protocol AudioSource: AnyObject {
    /// On `sill.audio`: PCM as delivered, its format, and the host time (mach absolute, in
    /// seconds) of its first frame.
    var onPCM: ((PCMChunk) -> Void)? { get set }
    /// It ended by itself; why, for the log. Not called by `stop()`.
    var onStopped: ((String) -> Void)? { get set }
    func start() async throws
    /// Returns once no chunk is in flight.
    func stop() async
}
```

**`AudioCapture`** (ScreenCaptureKit, CoreMedia):
- **The configuration.** `capturesAudio = true`, `sampleRate = 48_000`, `channelCount = 2`,
  `excludesCurrentProcessAudio = true`. For the picture ScreenCaptureKit always makes: `width = 2`,
  `height = 2`, `minimumFrameInterval = 1 s`, `queueDepth = 3`, `showsCursor = false`. P2 records
  whether this macOS takes 2×2; 64×64 otherwise.
- **Outputs.** `.audio` on `sill.audio`, and `.screen` on the same queue, returning at once:
  without a screen output ScreenCaptureKit logs every frame it drops.
- **The filter** is made by the coordinator (§4.7) and never changed on a running stream: another
  app is another stream. The app's `SCRunningApplication` comes from the catalog's last look, else
  from one bounded look at every application, as `resolveOwnApplication` finds Sill's
  (WindowCatalog.swift:152-157): a window staged on the virtual display can be off the on-screen
  list, and so can a minimized app's.
- **Each buffer:** its ASBD (`CMSampleBufferGetFormatDescription`), `CMSampleBufferGetNumSamples`,
  its PTS in seconds; the PCM copied with `CMSampleBufferCopyPCMDataIntoAudioBufferList` into a
  reused buffer. A PTS more than 1 s from `CMClockGetTime(CMClockGetHostTimeClock())` is not on the
  host clock: logged once and replaced by the arrival time minus the buffer's duration.
- **Bounded.** `startCapture` and `stopCapture` each get 2 s, as the other ScreenCaptureKit calls
  are bounded (WindowCatalog.swift:167). A start that runs out is a failure (`audioNote`).
- **`didStopWithError`** → `onStopped`: the permission revoked, the sound failing to start or stop
  (`SCStreamErrorFailedToStartAudioCapture` −3818, `…FailedToStopAudioCapture` −3819), the system
  stopping the stream (`SCStreamErrorSystemStoppedStream` −3821, macOS 15). A window closing ends
  nothing: the filter is the app's. The pipeline starts it again at the picture's next select
  (§4.5).
- **A minute in,** one line on the buffers' time stamps and silence (§4.10), for P2.

**`SyntheticAudio`** (Foundation only; `--synthetic`):
- A 10 ms `DispatchSourceTimer` on `sill.audio` paces 480-frame chunks of 440 Hz at −30 dBFS,
  stereo float. A chunk's host time is the first chunk's plus the frames made before it ÷ 48 kHz,
  never the timer's firing time: a late timer makes two chunks at once, never a gap, so the tone is
  gapless unless a test pauses it (§4.11).
- A 4 ms windowed 2 kHz click at −6 dBFS starts at each whole second of the wall clock, as the
  stamps will carry it (the host time ↔ wall clock mapping taken when the tone starts), so a
  checker needs only the stamps to check them end to end.
- The chunk goes the same way as ScreenCaptureKit's.
- TEST ONLY: `SILL_TEST_AUDIO_CHUNK=1024` makes 1024-frame chunks every 21.3 ms, so the 512-frame
  packets are tested headless too (§4.11).

#### 4.3 `AudioPacketizer.swift` (new; pure: Foundation only; checked with swiftc)

Turns chunks into blocks of F frames with their host time, and decides the segments.
- **The packet size,** once per epoch, from the first chunk: 512 if its frame count is a multiple
  of 512, else 480.
- **A FIFO** of planar float frames, and for each chunk an anchor: the segment frame number of its
  first frame, and its host time.
- **Continuity.** A chunk is expected at the previous chunk's end (its time + frames / rate):
  - within a quarter of a chunk (2.5 ms for 480 frames, 5.3 ms for 1024): appended as it is (time
    stamp jitter: the stamps follow the anchors, the samples never move). A lost buffer is a whole
    chunk late, so none hides in the tolerance; the minute's line (§4.10) says how close
    ScreenCaptureKit keeps to it;
  - anything else, later or earlier: the segment ends where it is, and a new one starts at this
    chunk (`segmentStart`; the encoder's `reset()`). What the encoder still holds, the partial
    block and the codec's lookahead (at most F − 1 + P frames, 15 ms), is dropped: never flushed
    and never padded or filled with zeros, since a packet made then is stamped a gap ago, would
    reach the device late by the gap and raise its need for 10 s as if the link had jittered
    (§7.2, rule 6). The device fades the segment's last packet out (rule 10) and places the next
    segment by its stamp (rule 5);
  - a new format (rate, channels) ends the epoch: the pipeline makes a new encoder (§4.5).
- **The stamp of block n:** the host time of segment frame `n·F − P`, interpolated between the
  anchors (or extrapolated before the first). The pipeline turns it into wall time as it sends
  (§3.3).
- **`AudioSourceRule`** (same file, pure): what `follow` does with the current and the wanted source
  (§4.5). The same app (by pid) with its stream running → keep. The same app whose stream ended by
  itself → start it again, at most once every 10 s. Another app, the Desktop, the test tone → a new
  stream and a new epoch. None → stop. **Since #365 (PR #367, 2026-11-18):** an app is the same by its
  pid and the display its filter is built on (`AudioKey.app(pid, display, name)`), so the same app on
  another display is a new stream, at once; and the pipeline's own retry waits `retryIn` (10 s after
  the last start, twice as long for each failure in a row before it, at most 160 s), counting the
  failures in a row with `failures` (an end after 10 s or more of running starts a new count).

#### 4.4 `AudioEncoder.swift` (new; AudioToolbox only, so the harness links it: no CoreMedia, no AVFoundation)

- **The converter.** `AudioConverterNew` from the first chunk's PCM format (any rate or layout: the
  converter resamples and interleaves) to `kAudioFormatMPEG4AAC_ELD`, 48 kHz, 2 channels,
  `mFramesPerPacket` F; `kAudioConverterEncodeBitRate` 128,000.
- **Read back:** `kAudioConverterCurrentOutputStreamDescription` (F),
  `kAudioConverterPrimeInfo.leadingFrames` (P), `kAudioConverterCompressionMagicCookie` (the
  cookie), `kAudioConverterPropertyMaximumOutputPacketSize`.
- **Use.** `encode(block) -> Data` per block, on `sill.audio`; `reset()` (`AudioConverterReset`) at
  a segment start, which drops what the converter holds and starts the next packets with the same
  priming P (the critique's probe).
- **A failure to create it:** "Audio encoder: AAC-ELD unavailable: <status>", and no sound this run
  (`audioNote`).

#### 4.5 `AudioPipeline.swift` (new)

Owns the source, the packetizer and the encoder on `sill.audio` (serial, `.userInteractive`), the
epoch counter, and what the coordinator and the server see of them.
- **`follow(_ key: AudioKey, make: @escaping () async -> AudioSource?)`** (main actor; returns at
  once). The work runs in a Task, and a newer call replaces one not yet begun, as `setTarget`'s
  changes do. `AudioKey` is `.app(pid, name)`, `.desktop`, `.test` or `.none`. `make` builds the
  source: the coordinator's closure makes an `AudioCapture` with its filter (after the bounded look
  for the app, §4.2; nil when it is not found, a failure like any other), or a `SyntheticAudio`. So
  AudioPipeline never imports ScreenCaptureKit, and the harness compiles it.
  - The same app (by pid) as a running stream: nothing (a resize, a rotation, another window of
    it). As a stream that ended by itself: start it again (`AudioSourceRule`'s 10 s).
  - Otherwise: the running stream stops, one for the wanted source starts, with a new epoch.
  - `.none`: stop.
- **When it runs:** Send Audio on, a source live, at least one connected device that plays
  "aac-eld" (the server's count, §4.6), and not shutting down. The coordinator calls `follow`
  whenever any of those changes (§4.7).
- **Epochs.** A new encoder is a new epoch (UInt16, wrapping): another source, Send Audio coming
  on, a capture that restarted, or a new PCM format from the source. Its format message is built
  and handed to the server before the epoch's first packet; seq starts at 0.
- **Each block:** encoded, stamped (§3.3), and handed to `server.broadcastAudio(packets:)` as one
  packet. Stats `aud.out`.
- **Failures never touch the picture.** A source that fails to start, or stops by itself, sets
  `audioNote` and logs one line. The next `follow` tries again: the picture's next select (a pick, a
  rotation, a restart), another source, or Send Audio off and on; the same app at most once every
  10 s. No retry loop. **Since #365 (PR #367, 2026-11-18), a bounded one:** with no `follow` meanwhile,
  the sound stayed off for the rest of a stream (issue #365; its two lines 8 and 10 times in two days
  in Noah's log), so the pipeline asks again by itself (`onRetry`, the coordinator's `audioFollow`,
  never during a select, whose end asks anyway), 10 s after the start that failed or ended, then 20,
  40, 80 and every 160 s while the tries keep failing (`AudioSourceRule.retryIn`); the key is the
  coordinator's as it is then, never the one that failed (another source, another display, none).
  Each try says `Audio: trying Safari's sound again.` before its start line.
- **A start that macOS never answers (#706, 2026-12-26)** is the one failure of the sound that can reach the picture: in a
  report every picture's start waited in macOS's capture service behind a sound start that hung there. After one start
  with no answer in 2 s (`AudioStart`) the sound is left off (`AudioNoAnswer`): no retry, whatever is picked and however
  often the picture stops, until another device that plays sound connects, or Send Audio is turned off and on, which has
  one try. A start that fails with an answer keeps the retry above. An answer that comes later is logged and its capture
  stopped; one at most 10 s late was a busy Mac's (`AudioNoAnswer.busy`), and the retry above goes on after it. After an unlock the
  picture is asked for first (`LockPolicy.pictureFirst`). This makes the black picture rarer; it does not end it: the
  first start can hang too, and only macOS can let go of it.
- **Status:** `HostStatus.audio` (§4.8), and `audioNote` for kind 16.

#### 4.6 `StreamServer.swift`

- **`Client`** (StreamServer.swift:45-106) gains:
  - `audioCodecs: [String]`, from the hello;
  - `audioEpochSent: Int?`, the epoch whose format it has;
  - `audioUnsent: Int`, audio messages handed to the connection and not yet taken.
- **`took(_:from:)`** (:1082-1089) sets `client.audioCodecs = hello.audio ?? []`. It is where every
  hello lands: the plain door's from the receive loop (:1237-1243), and with PR #37 a TLS door's
  from `serve`, once its Door's gate has read it inside TLS. When the number of clients that play
  "aac-eld" changes (here and in `unregister`, :1146-1154), `onAudioListenersChanged(count)`. The
  hello's own line is unchanged.
- **`broadcastAudio(format: Data, epoch: Int)`** keeps `lastAudioFormat`, as `lastParameterSets` is
  kept (:1277).
- **`broadcastAudio(packets: Data, epoch: Int)`,** for each ready client that plays "aac-eld":
  - `audioEpochSent != epoch` → the format first (never skipped), and `audioEpochSent = epoch`;
  - `audioUnsent` at its cap → this packet is skipped (`aud.drop`). The cap is a stalled link's
    safety valve, not pacing: 100 messages at home (1 s), 300 away (3 s; a remote queue can
    legitimately hold a second of stream, and the device follows the picture's lateness);
  - otherwise `sendAudio(_:to:)`: `connection.send` with its own completion, `aud.sent`.
- **What `sendAudio` counts.** Not `send(_:to:isFrame:isKeyframe:)` (:1417-1464), which counts
  every message in `inflight`; a send of its own, as the tick and kind 26 have (:217, :255).
  - **Every client:** `lastSentAt` set, as after any message, and never `inflight`,
    `inflightFrames` or the drain eviction's clock, which stay the picture's, byte for byte
    (:1274-1304, :1417-1464).
  - **Away** (`route.isRemote`, as the pacing is keyed): added to `pendingBytes`, and taken from it
    in its completion, so the budget, the slack, the hold and the idle mark see the bytes the link
    must carry (§Decision). Never `keyframesInFlight`, `keyframeBytesInFlight` or `backlogFloor`
    directly: those are the keyframes', and the floor follows `pendingBytes` down by itself.
    `paceRemote` (:1330-1371) is unchanged: it sees only frames.
- **Ticks** (:204-220): unchanged in code. A client skips its tick right after a send when it is
  remote (:216), and with PR #37 when it is TLS at all (`encrypted`), so while sound flows those
  get none, the sound keeping the radio awake; the plain home door keeps every tick; a TLS client
  on the cable (#37) gets none anyway. A kind 26 still stands in for a tick.
- **`resetForNewStream`** (:1158-1166, the picture's restarts) leaves the sound's state alone.
- **The remote sweep** (:1118-1142) and, with PR #39, `LinkJudge`'s second: nothing new. Frames
  withheld are frames; the sound is never withheld by pacing, only skipped at its cap on a stalled
  link, and its bytes count in what the link took.

#### 4.7 `StreamCoordinator.swift`

- **Owns** `let audio: AudioPipeline`, built in `init` with the server and `synthetic`.
- **Where `follow` is called** (main actor), one function (`audioFollow()`) computing the key: the
  source's, while Send Audio is on, a device plays "aac-eld" and Sill is not quitting; `.none`
  otherwise.
  - **In `active`'s didSet** (:143-152), after the pointer's geometry and the menus' target, which
    follow the source there since #31 and #36. `active` is set on every path of `select`: once the
    picture's pipeline has started (`startPipeline`, :1139-1140), or to `.none`; a restart of the
    same source sets it again, and the same app keeps its sound. The key from `active`, as
    `menuTarget()` finds the app (:1367-1381): a window staged on the virtual display by its
    placement's pid, any other window by the catalog's `owningApplication`; `.desktop` → `.desktop`
    (a filter of the same kind as the picture's, :1065-1074), or `.test` on a synthetic host;
    `.none` → `.none`. The picture always starts first.
  - On `onAudioListenersChanged`.
  - **Since 2026-12-26:** when no device has heard the sound for 5 s, and when one hears it again
    (`onAudioHeardChanged`, `AudioIdle`), unless a select is under way, whose end asks.
  - In `adopt` (:568-586), when `sendAudio` changed, with the one "Settings:" line every knob gets:
    at once when nothing is switching, else not (`switching`): the select committing the change
    sets `active` once its picture has started, and the didSet follows then.
  - With `.none` in `shutdownForExit` (:1520-1524), after the goodbye.
  - **Since #365:** at the pipeline's own retry (`audio.onRetry`), unless a select is under way
    (`switching`): its end sets `active`, and the stage it ran may have just removed the display the
    failed sound was built on.
- **The display an app's sound is built on** (since #365, `appAudioDisplay`): Sill's virtual display
  while the streamed window is staged there (`stage.isStaged`, its placement that window,
  `stage.scDisplay`), else the main display, as before; its ID is in the key.
- **`settingsState`** (:1852-1861): `sendAudio: config.sendAudio` in `StreamSettings`, and
  `audioNote: audio.note`.
- **A device's change** goes through the kind 17 handler unchanged (:691-729,
  `DeviceSettings.accepted`).
- **Beside the menus and the gestures.** The sound adds no device → host kind and no per-connection
  state here (the server keeps each device's codecs and epoch), so `handle(_:from:)`,
  `onClientDisconnected` and `onClientCountChanged` gain nothing: the listener count is the
  server's (`onAudioListenersChanged`). The menus' reads on `sill.menus` (#36) and the gestures'
  chords held behind an activation (#38) never wait for the sound, nor it for them; a gesture's
  Desktop pick moves the sound to the whole Mac as any pick does.

#### 4.8 `HostStatus.swift`

`HostStatusSnapshot.audio: Audio?`, nil while no sound is captured: `source` ("Safari", "Whole
Mac", "Test Tone"), `devices` (how many get it), `problem: String?`.

#### 4.9 Threads (host)

| Queue | Sound's work |
|---|---|
| main actor | `follow`'s decisions, `adopt`, status |
| `sill.audio` | ScreenCaptureKit's sound (and its thrown-away picture), the tone's timer, the packetizer, the encoder (about 70 µs a packet), the stamps |
| `sill.net` | `broadcastAudio`: a walk over the clients and one `send` each |
| `sill.capture`, `sill.encode` | nothing: the picture's queues never see sound |
| `sill.menus`, `sill.pointer` | nothing: the menus' Accessibility reads and the pointer's window re-reads never see sound |

#### 4.10 Log lines and Stats keys (exact; none unless Send Audio is on, or a device changes it)

| When | Line |
|---|---|
| Sound starts for a window | `Audio: capturing Safari's sound (every window of it).` |
| … staged on Sill's display (since #365) | `Audio: capturing Safari's sound (every window of it) on virtual display 6.` |
| … for the Desktop | `Audio: capturing the whole Mac's sound (every app but Sill).` |
| … on a synthetic host | `Audio: a test tone (440 Hz at -30 dBFS, a click at each second).` |
| Its first buffer | `Audio: first buffer 1024 frames, 48000 Hz, 2 channels, 32-bit float, non-interleaved, 9 ms after its time stamp.` |
| A minute after it | `Audio: first minute: 2812 buffers, time stamps at most 0.3 ms from contiguous, 0 gaps, 1406 silent.` ("silent": every sample zero) |
| The encoder, each epoch | `Audio encoder: AAC-ELD 48 kHz stereo, 512 frames a packet (10.7 ms), 128 kbps, codec delay 256 frames.` |
| It stops | `Audio stopped: nothing streams.` · `Audio stopped: no connected device plays sound.` · `Audio stopped: no connected device can hear it.` (since 2026-12-26: each muted or away for 5 s) · `Audio stopped: Send Audio is off.` · `Audio stopped: Sill is quitting.` |
| A start fails | `Audio: could not capture Safari's sound: <error>. The picture is unaffected.` |
| It ends by itself | `Audio capture ended: <error>. The picture is unaffected.` |
| The same source again (since #365; by itself or at the next select) | `Audio: trying Safari's sound again.`, before its start line |
| A device's stats | the `client …` line gains `, sound 42 ms behind` (and `, 3 late` in a second with late packets) when the report's `audioBehindMs` is 0 or more |
| A setting | `Settings: send audio off → on` · `Settings from iPad (iPad14,1): send audio off → on` (`HostConfig.changes`) |

Stats keys, only while sound is captured: `aud.in` (chunks), `aud.out` (packets encoded), `aud.sent`
(messages sent, every device), `aud.drop` (skipped at a cap), `aud.gap` (segments begun after a
gap).

#### 4.11 TEST ONLY hooks (honoured only by synthetic hosts, which do not advertise)

`SILL_TEST_AUDIO_CHUNK=1024` (§4.2), and `SILL_TEST_AUDIO_PAUSE=S@T[,S@T…]`: the tone makes
nothing for S seconds from T seconds after it starts, then goes on from where the clock is (H8).
**Since #365:** `SILL_TEST_AUDIO_END=S[,S…]`: the n-th start of a tone in the process ends by itself
S seconds after it starts, as the system stops a capture, 0 failing that start, as "Start stream fail"
does; the starts after the list run on (the pipeline's own retry, headless).
Nothing else: the test tone is the test source. Every test host also runs with main's
`SILL_TEST_LOOPBACK=1` (both doors on 127.0.0.1 alone) and `SILL_TEST_SOFTWARE_ENCODER=1` (never a
hardware encoder session), PointerTestHooks' since #31, honoured by a synthetic host alone; with
PR #37 the loopback one is among TestHooks' door hooks too, which a test host alone takes
(`DoorPolicy.isTestHost`) and Sill.app ignores with a line each.

### 5. CLI (`Sources/SillHostCLI/main.swift`)

- **`--audio`:** `config.sendAudio = true`, and after the startup lines (main.swift:114-117) one
  more: `Audio on for this run: devices that play sound get the streamed app's sound, or the whole
  Mac's for the Desktop.`
- **`--synthetic --audio`:** the test tone (§4.2).
- **A device's change** lasts until SillHost quits, as every setting does. **Since the beta
  (2026-10-20):** there is none to keep; the host refuses it (Q8, §4.1), so only `--audio` turns
  it on. **Since 2026-10-27:** a device's change again, kept until SillHost quits.
- **Whichever door** (the plain home door by default; PR #37's `--pairing` puts it behind TLS; the
  remote door with `--remote`): the sound goes to every device whose hello plays it.
- **Without `--audio`: stdout byte for byte** (H2), idle and streaming, whatever the devices'
  hellos say.

### 6. Sill.app (`Sources/SillMenuBar`)

- **`HostSettings`:** the key `sendAudio`, registered default false, loaded and saved
  (`save(changedFrom:)`) like the others; `defaults read me.saffer.sill.mac sendAudio`; the launch
  argument `-sendAudio 1` for one run.
- **`DebugHooks.apply`:** `-SillSetAfter '2 sendAudio=1'`.
- **The status menu** (StatusItemController.swift:80-97): after Resolution, the last item of the
  picture's group: **Send Audio**, checked, subtitle **"The Mac keeps playing it too"**, action
  `.setSendAudio(!config.sendAudio)` (it sets the value it showed, as Virtual Display does).
- **Settings › Streaming** (SettingsPanes.swift:203-244): a section after the picture's, after
  "Prioritize encoding speed" (and after PR #39's Away from home once it is in):
  `Toggle("Send audio", …)` with the footer **"Devices play the sound of what you stream: all of
  the streamed window's app, or every app for the Desktop. The Mac keeps playing it too, and each
  device can mute it with its Sound button. Nothing is recorded."** (Since 2026-10-27, after
  "Beta.": "… The Mac keeps playing it too. A connected iPhone or iPad can also turn this on or off
  from Sill’s settings there, and mute it for itself alone. Nothing is recorded.") While
  `snapshot.audio?.problem` is set, under it, the orange label: **"Sill couldn't capture the sound
  of Safari: <reason>. The picture is unaffected."**
- **Settings › Permissions** (SettingsPanes.swift:318-321): Screen Recording's explanation becomes
  **"Lets Sill capture the windows you pick on your iPhone or iPad, and their sound when Send Audio
  is on. Nothing is recorded or saved; frames and sound go straight to your devices."**
- **The card** (StatusText.swift:179-203): the source row's detail ends in **" · sound"** while
  `snapshot.audio?.devices ?? 0 > 0`. A new preview sample, `sound`, the widest source row with it
  (H10).
- **The Log window** shows §4.10's lines as it shows every line.

### 7. iOS client

#### 7.1 Files

Each new file needs its four pbxproj entries by hand, in a block of their own: AA01/FA01,
AA02/FA02 and AA03/FA03 (the IDs end `…AA01`, `…FA01`), re-checked at H0. On 2026-09-27, over
every branch and worktree: A001–A01E and A020 (main; A020 is MessageReader.swift),
A040–A044 (the menus), A101, A201, A301 (the pointer), A401 and A402 (the tour), A501 (the phone's
layout), A601 (home pairing's StreamClient+Home.swift), A701 (the gestures' TrackpadGestures.swift)
and A801 (away's AwayCopy.swift), each with its F pair. The critique's A401–A403 went to the tour.
Blocks are taken in order, so the next branch will most likely take A901: the sound takes the one
after it. The privacy manifest
needs nothing new: the playout reads the host clock (`CACurrentMediaTime`, AVAudioTime's host
time), and a direct `mach_absolute_time` is covered by its System boot time reason, 35F9.1.

| File | What | Imports |
|---|---|---|
| `AudioPlayout.swift` (new) | The playout model: floor, need, the picture's lag and the guard, dedupe, placement, frames added or dropped, fades. Pure: checked with swiftc (`audio-playout`) | Foundation |
| `AudioDecoder.swift` (new) | AAC-ELD → 48 kHz stereo float, from the format's cookie | AudioToolbox |
| `AudioOutput.swift` (new) | AVAudioEngine, the player node, a buffer pool, the session and its notifications | AVFAudio, UIKit |
| `StreamClient.swift` | Kind 43, the hello's `audio`, frames' stamps to the model, stats, resets | |
| `StreamScreen.swift` (`TopBar`), `PortraitStreamScreen.swift` (the window bar, the phone's row 2), `MacMenuButton.swift` (`fits`, which Sound shares) | The Sound button in every bar | |
| `PhonePortraitLayout.swift` | The phone's row 2 with Sound at its end (`Tests/checks/phone-portrait`; `tour` compiles it too) | CoreGraphics |
| `HostSettingsPanel.swift`, `HostSettingsLedger.swift`, `MockCatalog.swift`, `ContentView.swift`, `DiagnosticsHUD.swift` | The Send Audio row and the Sound switch, the field, the harness, the HUD | |

**Why a player node and no render block of Sill's own.** The iOS 27 SDK adds
`AVAudioSourceNodeRenderBlockRealtimeSafe` and keeps it from Swift with the message "Swift is not
supported for use with audio realtime threads" (AVAudioSourceNode.h:48). A render block Sill wrote
would be Swift on the real-time thread. With `AVAudioPlayerNode.scheduleBuffer`, every line of
Sill's runs on ordinary queues, and the real-time code is Apple's.

#### 7.2 `AudioPlayout` (pure; Foundation only)

- **Clocks.** Device times are seconds of the monotonic clock (`CACurrentMediaTime`, the host clock
  whose ticks AVAudioTime's `hostTime` counts); host stamps are wall-clock seconds.
- **Queue.** It runs on `sill.audio`. The network queue stamps each frame and each kind 43 with its
  arrival as MessageReader delivers them whole, and hands them over. The few a move's probe read
  on its new connection before the hand-over are handled there, at the hand-over (`finishMove`
  replays them), and stamped then, a few ms late: nearly all duplicate what the old connection
  brought, and rule 7 drops a duplicate before it counts anywhere.

**Inputs:**
- `format(_:)`: a new epoch (F, P, the sample rate).
- `frame(stamp:arrival:)`: every video frame (kind 1), for the picture's lag.
- `packet(epoch:seq:stamp:arrival:segmentStart:)` → a decision (the rules below).
- `played(sampleTime:at:)`: the player's progress (`lastRenderTime`, `playerTime(forNodeTime:)`),
  read at each schedule.
- `latency(output:presentation:io:refresh:streamFPS:)`: the session's `outputLatency` and
  `ioBufferDuration` as read back once it is active (Apple: the preferred duration is only a
  request; the minimum is about 5 ms, 256 frames, the typical maximum 93 ms), the player node's
  `outputPresentationLatency`
  (the engine's own latency after the player), the panel's refresh and the stream's rate.
- `rtt(median:)`: from the pings, once a second (rule 13).
- `away(_:)`: whether this session is away from home (the remote door's route), for the jitter
  cover's start and bounds (rule 2); it changes at a move home (PR #39), which is a hand-over.
- `reset(_:)`: a reconnect (a new session connection after the old one ended), a route change,
  unmuting, the engine restarted. A move's hand-over is not one (rule 7).

**The rules:**
1. **The floor** is the smallest (arrival − stamp) of the audio packets in the last 10 s, kept in
   1 s buckets. With no packet for 10 s it keeps its last value.
2. **The need** is what a packet needs between arriving and being heard: the jitter cover, the
   largest (arrival − stamp − floor) of those packets in the last 10 s (the link's jitter, a
   keyframe in front included); plus one packet (F / rate, rule 10's wait); plus the IO buffer (the
   render runs that far ahead of the output); plus the output latency (the session's
   `outputLatency` and the player's `outputPresentationLatency`: a few ms on the speaker, 150–250 ms
   on AirPods, up to 2 s on AirPlay); plus 2 ms.
   - The jitter cover starts at 40 ms at home and 150 ms away, until 2 s of packets have come; its
     window leaves those 2 s out (a connection's catalog and first keyframe go ahead of its first
     packets, and would hold the cover at its bound for 10 s).
   - Its bounds: home 20–150 ms; away 60–600 ms. The rest has none: it is what the route costs.
     A move home (PR #39) changes the bounds at the hand-over and nothing else: the window keeps
     what it saw, under home's 150 ms, until it forgets the away link.
   - It rises at once (rule 6). It falls when the window forgets its maximum, and the error that
     leaves is closed by rules 11 and 12.
3. **The picture's lag** is the median (arrival − stamp − floor) of the frames of the last 2 s, plus
   1.5 refreshes and 4 ms: decode and the next vsync, since frames are shown on arrival
   (HEVCDisplayView.swift:306-309). No frames (a still window): its last value. It can be negative
   (the floor is the sound's, and the sound's own path is the longer); it is never clamped.
4. **The delay** is max(need, the picture's lag + one frame of the stream's rate). A packet stamped
   T is due at the ear at `T + floor + delay`, and is rendered the output latency (rule 2's)
   earlier: scheduled for `due − output latency` on the player's timeline. The guard has no bound:
   on a link where the picture runs a second late, so does the sound.
5. **Placement.** The first packet of a segment, and the first after an underrun or a jump, is
   placed by time (`AVAudioTime(sampleTime:atRate:)` in the player's timeline, mapped from `played`;
   Apple: a host time counts only when there is no sample time): its first frame played goes where
   its stamp says, which for a segment's first packet is the frame after the P it drops,
   `T + P / rate`. Every later packet of the segment follows the one before it, contiguous (`at:
   nil`).
6. **Late.** A packet whose scheduled time is less than the IO buffer + 2 ms away when it is decoded
   (the render thread has already rendered that far ahead) is decoded, for the decoder's state, and
   not played; the jitter cover rises to cover it at once, unless the lateness was not the link's
   (the engine still starting, before its first render; a packet the decoder was catching up on
   after a reset). The segment's next packet is placed by time (rule 5).
7. **Duplicates.** A packet whose (epoch, seq) is among the last 256 is dropped before it counts
   anywhere (the floor, the need, the late test): a move's two connections both carry the stream
   for a moment, and the new one's first packets, which its probe read, are handled at the
   hand-over. A move's hand-over resets nothing, neither this list nor the decoder nor the floor (a
   faster or slower path is rule 13's floor change), whichever move it is (from AWDL, to or from
   the cable, PR #39's move home), and a format for the epoch already playing, with the same
   cookie, is ignored.
8. **Missing.** A seq that skips (the host's `aud.drop`): the decoder resets, and the packet after
   the gap is a late join (rule 9).
9. **A clean start** only where the Mac's encoder started clean, a packet with the flag (a new
   segment or epoch): the decoder resets, its first P decoded frames are dropped (the codec's
   start), and the next 5 ms fade in. **Any other first packet on a reset decoder** (a device's
   first packet in the middle of a segment, the packet after a seq gap, the first after unmuting or
   any other reset) is decoded and dropped whole, and the next one fades in: decoded without its
   predecessors the first is noise (−5 dB against the signal), the second within −41 dB, the fourth
   exact (the critique's probe).
10. **The newest packet stays in hand** until the next arrives or its deadline (its scheduled time −
    the IO buffer − 2 ms) passes. Then it goes out, faded over its last 5 ms if nothing followed it.
    An underrun ends in a fade, never a click. The need's extra packet (rule 2) pays for the wait.
11. **Drift and small changes: single frames.** Once a second the model compares where the stream
    plays with where it is due: `error = (the stamp of the sample rendered at t) + floor + delay − t
    − the output latency`. It evens it out one frame at a time. Each packet scheduled may gain a
    frame (a copy at its quietest point, blended into its neighbours) when the sound runs ahead, or
    lose one when it runs behind. At most one a packet: about 2 ms a second, far more than two
    clocks drift (tens of ppm is 0.1 ms a second), and inaudible.
12. **Jumps: over 40 ms.** An error beyond 40 ms (a stall, a clock step, a route change, the engine
    restarting, the picture's lag moving fast) is closed at once, at the next packet boundary:
    packets dropped, or the next one placed later (silence), with 5 ms fades.
13. **A step.** When a second of packets all sit more than max(50 ms, 2 × the rtt median) above the
    floor, or a new floor comes 20 ms under the old one, the Mac's clock stepped or the path
    changed. The floor restarts from the last second's packets, and the difference is closed by a
    jump (rule 12's way), whatever its size.
14. **Idle.** No packet for 10 s: the engine stops (§7.4). The next packet starts it and is placed
    by time.

**Stats, each second:** the median of `delay − the picture's lag` over the packets played (how far
the sound trailed the picture, in ms; -1 for none), late packets, the need, the error, frames added
and dropped, jumps.

**Constants:**

| What | Value |
|---|---|
| Floor window | 10 s, in 1 s buckets |
| Need | the jitter cover (the window's largest excess; first 40 ms at home, 150 ms away) + 1 packet + the IO buffer + the output latency + 2 ms |
| Jitter cover bounds | home 20–150 ms; away 60–600 ms; the rest has none |
| The picture's lag | the median of 2 s of frames + 1.5 refreshes + 4 ms |
| The guard | the picture's lag + 1 frame of the stream's rate; no bound |
| Late | scheduled less than the IO buffer + 2 ms ahead when decoded |
| Frames added or dropped | at most 1 a packet |
| Jump | an error over 40 ms |
| Step | a second of packets above the floor by max(50 ms, 2 × rtt), or a floor 20 ms lower |
| Fades | 5 ms |
| Dedupe | the last 256 (epoch, seq) |
| Idle | 10 s without a packet |

#### 7.3 `AudioDecoder` (AudioToolbox)

- `AudioConverterNew` from the format's codec (AAC-ELD, F frames, 48 kHz, 2 channels), with
  `kAudioConverterDecompressionMagicCookie` set to the cookie, to 48 kHz stereo float,
  non-interleaved.
- `decode(_ packet: Data)` one packet at a time (the probe's loop), into pooled arrays; `reset()`
  (`AudioConverterReset`: the next packet decodes as on a fresh decoder, the critique's probe).
- An unknown codec or a cookie it refuses: `audio: cannot play <codec>` in the DEBUG console, and
  no sound this epoch. The Sound button and switch stay: the Mac says sound is on.

#### 7.4 `AudioOutput` (AVFAudio)

- **The graph:** `AVAudioPlayerNode` → `mainMixerNode` → output. The player's format is 48 kHz
  stereo float; the mixer converts to the route's rate.
- **Buffers:** a pool of `AVAudioPCMBuffer`s of F + 1 frames (a gained frame fits), 32 to start,
  grown on `sill.audio` when empty: the guard has no bound, and a picture a second late holds 100
  buffers in the player. Each comes back to the pool in its `scheduleBuffer` completion, which runs
  on an AVFAudio queue, not `sill.audio` (the pool takes a lock).
- **The session:** `.playback`, mode `.default`, options `[.mixWithOthers]` (Q4). It never stops the
  user's music or podcast, and it plays with the Ring/Silent switch on silent, as a video app does.
  `setPreferredSampleRate(48_000)`, `setPreferredIOBufferDuration(0.005)`, then `ioBufferDuration`
  and `outputLatency` read back once active (the preference is a request). Active only while the
  engine runs; when it stops, the engine first, then `setActive(false, options:
  .notifyOthersOnDeactivation)` (deactivating with the engine running fails as busy). Activation can
  fail, as during a phone call: no sound, one console line, and the interruption's end or the next
  `didBecomeActive` tries again. Since 2026-12-30 any start that failed is also tried again by itself
  (`SoundTries`: 0.1 to 1.6 s apart five times, then every 15 s, only as packets come).
- **When the engine runs:** the app in the foreground, the session carrying sound (a format has
  come), not muted, a packet within 10 s. It stops, after a 5 ms fade, on mute, on
  `didEnterBackground`, at the end of the session and after 10 s without a packet;
  `willEnterForeground` and the next packet start it again.
- **Interruptions** (`AVAudioSession.interruptionNotification`): `.began` (a call, Siri, an alarm):
  the engine has stopped, and the model resets. `.ended` with `.shouldResume`: start again; without
  it: at the next `didBecomeActive`. `SoundTries` never ends an interruption that stands.
- **Route changes.** `.oldDeviceUnavailable` (headphones out, AirPods taken off): mute, as a video
  app pauses, and announce **"Sound muted: headphones disconnected."** Any other reason (AirPods in,
  a speaker, AirPlay): read `outputLatency` and `ioBufferDuration` again and reset the model (one
  jump, rule 12). The need follows the route's latency, whatever it is (AirPlay's can be 2 s): the
  sound trails by that much more (Q7), and the console says so.
- **`mediaServicesWereResetNotification`:** rebuild the engine and the session.
  **`AVAudioEngineConfigurationChange`:** the engine has stopped and uninitialized itself, its
  nodes keep their old formats, and it must not be torn down in the handler (Apple: it can
  deadlock there). On `sill.audio`: connect the mixer to the output in the output's new format,
  start, read the latencies again and reset.
- **No `UIBackgroundModes`:** in the background the app is not heard. (Since #291 the audio mode is
  there for Picture in Picture: heard in the background only while its window plays the picture;
  docs/picture-in-picture-plan.md. Since 2026-12-28 also in a call that goes on through the microphone.)
- **DEBUG `-SillSoundSink manual`:** the engine in manual rendering mode
  (`enableManualRenderingMode(.offline, format:maximumFrameCount:)`): it never opens an output
  device and the session is never activated, so nothing can reach a speaker, the simulator's (the
  Mac's) included. A DEBUG timer on `sill.audio` pulls 5 ms at a time (`renderOffline`), the model
  takes a stand-in IO buffer of 5 ms and output latency of 10 ms, and the console reports each click
  of the test tone found in what was rendered, against its stamp. Every simulator gate runs with it
  (§11). **`-SillSoundVolume 0`:** the player node's volume 0 as well, a second guard.

#### 7.5 `StreamClient`

- **The hello** (`helloPayload`, StreamClient.swift:1116-1123) gains `audio: ["aac-eld"]`. It is the
  first message of every session connection (a tap's, a reconnect's, a wired dial's, every move's),
  inside TLS with PR #37.
- **Kind 43** in `handle` (:2632): `AudioMessage.parse`, stamped with its arrival, handed to
  `sill.audio`. A format for a new epoch gets a new decoder (one for the epoch already playing,
  with the same cookie, as a move's new connection sends, is ignored); packets get the model's
  decision, then decode, fades, a frame more or less, and the schedule. Muted or in the background,
  the model still takes each packet's arrival (its floor and need stay right, so unmuting is quick)
  and nothing is decoded.
- **Frames** (kind 1, :2639-2647): `frame(stamp:arrival:)` before `onFrame`, beside the frame age
  sample taken there.
- **Stats.** `closeWindow` (:2839-2861) adds the model's second to `LinkStats` (`audioBehindMs`,
  `audioLate`), and `ClientStatsReporter` (DiagnosticsHUD.swift) sends them.
- **Resets.** A new session connection after the old one ended (a connect, a reconnect) resets the
  model and the decoder, and `tearDown` (:2182) stops the engine, as it resets the menus. A move's
  hand-over (`finishMove`, :1429-1506; PR #39's move home too) does not: the stream is the same
  epoch, the dedupe drops what both connections carry, and a faster or slower path is a floor
  change (rule 13), one jump at most.
- **State.** `soundMuted` (published; `UserDefaults` `Sill.soundMuted`, default false), and
  `soundAvailable` (the host's `settings.displayed?.sendAudio == true`). Since 2026-10-27
  `macHasSound` (the host's `settings.displayed?.sendAudio != nil`: the Mac has sound, on or off),
  which shows the Settings panel's Mute; `soundAvailable` went with the bars' Sound button.

#### 7.6 The Sound button (every layout) and the Sound switch

**Gone since 2026-10-27** (Noah: "I've decided the audio setting should not be in the main button
tray but instead in settings."): no bar has the Sound button, and `PhonePortraitLayout`'s `sound`,
`menusBesideSound` and `stripBesideBoth` went with it (every bar is main's before the sound). The
switch is **Mute** (on mutes: `soundMuted`, remembered, never sent), right under Send Audio (Noah, 2026-10-27: "right below the Send Audio setting"; first in This iPad until then),
for every Mac with sound whether Send Audio is on or off (`macHasSound`: its kind 16 carries
`sendAudio`), so a device keeps itself silent before any device turns the sound on; VoiceOver's
label "Mute sound from ‹Mac›"; the footnote "Silences ‹Mac›’s sound on this ‹device› alone; ‹Mac›
keeps sending it and playing it." (Since 2026-12-27 "Mute silences just this ‹device›. Everything else keeps
playing.", which stays true of a Mac that stops sending what nobody hears.) Headphones taken out still mute, and the switch shows it. What
follows is the design as it was built.

Only while `soundAvailable`; at each layout's button size, one button's width taken from the
thumbnail strip, as the Menus button (#36) takes its own.

| Layout | Where |
|---|---|
| Landscape (`TopBar`, StreamScreen.swift:894-975): the iPad, the Duo's inner display and its outer one (710×500), a phone sideways | After Desktop, before Settings: Apps, the strip, Menus, Aa, Keyboard, Desktop, **Sound**, Settings |
| The iPad's portrait window bar (`windowBar`, PortraitStreamScreen.swift:264-302): the Duo's inner display, an iPad upright, an iPad window narrower than 600 pt (the compact halves) | After Desktop, before Settings: Apps, the strip, Menus, Aa, Desktop, **Sound**, Settings |
| A phone held upright, and the Duo's outer display upright (`phoneRow2`, PortraitStreamScreen.swift:398-413; `PhonePortraitLayout`) | Row 1 keeps the approved five (Apps, Aa, Keyboard, Desktop, Settings). **Sound** ends row 2, under Settings, as wide as row 1's buttons and as tall, centred in the strip's height, as Menus sits today; while the Mac's menus show too, Menus moves one place left, under Desktop. The strip ends 8 pt before the first of them. With Larger Picture in effect (main's #79: the switch on while a window streams, so no strip), Menus joins row 1 after Apps as main has it, and Sound is the Settings panel's switch alone, on every phone (Q10, the beta's default; the merge with main at 5c323e6 had put Sound in row 1 before Settings from 384 pt, which the beta took out) |

- **Which bars hold it.** A bar shows it where it still holds a whole thumbnail beside it
  (`MacMenuButton.fits`, counting Sound as one more button), after Menus, which keeps the place #36
  gave it: where only one more fits, Menus stays and Sound goes to the panel. Both fit a landscape
  row of 666 pt or more (the roomy bar; 640 for the compact one, seven buttons), the regular halves
  at every width they are used at (600 pt and up), and the compact halves from a 532 pt window. An
  iPhone SE held sideways (639 pt of row) and iPad windows narrower than 532 pt upright (Split
  View, Slide Over) show Menus where it fits, and not Sound. On a phone upright without Larger
  Picture both always fit:
  the strip keeps two whole thumbnails from 375 pt (the SE, the 15 Pro, the 18 Pro and Pro Max;
  three on the Duo's outer display) and one and most of the next at 320 pt (an SE with Display
  Zoom).
- **Why not in row 1.** Noah approved the phone's row 1 as five buttons; a sixth would make each as
  narrow as row 3's key caps. The row's end is where #36 put the Menus button for the same reason.
  Larger Picture (#79) has no row 2 while a window streams, so there Menus goes to row 1 after all
  (main's), and Sound stays out of it: the Settings panel's switch alone (Q10, the beta's default).
- **The switch.** In the Settings panel, the group for this device (the last one: Take the Tour's
  today, This iPad or This iPhone with #38's Three-Finger Gestures), first in it: a `Toggle`
  **"Sound from ‹Mac›"**, on unless muted, the same state as the button, with the footnote **"Mutes
  it on this ‹device› alone; ‹Mac› keeps sending it."** On every layout while `soundAvailable`: in
  a Slide Over it is the only Sound control, and for VoiceOver and Switch Control it sits with the
  Mac's Send Audio row.
- **Looks:** `speaker.wave.2.fill` over "Sound", or `speaker.slash.fill` over "Sound" when muted.
  Never the accent colour: it is not "open". On the phone the symbol sits in row 1's 24 pt box, and
  a long press at the accessibility text sizes shows it large, as the other buttons do.
- **VoiceOver:** label "Sound from ‹Mac›", value "On" or "Muted", the toggle trait.
- **The Aa ruler** fades it as it fades Keyboard, Desktop and Settings, in every bar; on the phone
  the ruler covers row 1 only, and row 2 is as it is.
- **The tour** (#35) needs no step and no words for it: it shows only while the Mac sends sound,
  which is off by default, and says what it does. It is not a tour target, and no step's lit area
  takes it in: the bar step lights the strip to Keyboard (landscape) or to Aa (the halves), both
  before Desktop, and on a phone the strip with Aa and Keyboard, whose right edge the strip no
  longer passes once Sound or Menus ends row 2. The cards follow the targets' own frames, so the
  Settings ring moves with the Settings button. `Tests/checks/tour` compiles PhonePortraitLayout
  and gains the row's end with Sound.

#### 7.7 The panel's Send Audio row (`HostSettingsPanel.swift`)

- **Where:** after the closing footnote "Applies to every device streaming from ‹Mac›. The stream
  restarts for a moment." (HostSettingsPanel.swift:219), before Direct Wireless: like Direct
  Wireless, it restarts nothing. Only when `shown.sendAudio` is not nil. PR #39's callouts and its
  header line for the away quality sit above the stream rows and do not move it; the group for this
  device (§7.6's Sound switch) stays last.
- **The row:** `Toggle` **"Send Audio"**,
  `binding(sendAudio) { HostSettingsChange(sendAudio: $0) }`, with `RowTitle`'s pending mark like
  the others. **Since the beta (2026-10-20):** the Mac's value, read-only (a disabled switch, as
  Direct Wireless's from afar; the Mac refuses a device's change, Q8), its title followed by a
  small **"Beta"** tag, VoiceOver's label "Send Audio, beta" and its hint "Set in Sill on ‹Mac›."
  **Since 2026-10-27 (Noah):** a switch again, as at first, through the ledger, its pending mark
  after the tag (an older Mac that refuses it sends it back: the warning haptic, "‹Mac› kept its
  setting"); for a Mac without sound (nil) the row shows off and disabled, its hint "Update Sill on
  ‹Mac› to use this.", rather than no row.
- **Footer, off:** **"‹Mac› plays the sound of what streams on every connected device, and keeps
  playing it too."** **On:** **"Every device hears what streams; ‹Mac› keeps playing it too. Sound
  mutes it on this ‹device› alone."** Since the beta: off, **"Beta. Turn on Send Audio in Sill on
  ‹Mac› to hear what streams on every connected device; ‹Mac› keeps playing it too."**; on,
  **"Beta. Every connected device hears what streams; ‹Mac› keeps playing it too. Sound mutes it
  on this ‹device› alone. Turn Send Audio off in Sill on ‹Mac›."** Since 2026-10-27: on, **"Beta.
  Every connected device hears what streams, and ‹Mac› keeps playing it too. Mute silences it on
  this ‹device› alone; ‹Mac› keeps sending and playing it."**; off, **"Beta. Turn this on to hear what
  streams on every connected device; ‹Mac› keeps playing it too."** with the same Mute sentence;
  either, while this device is muted, ending **"This ‹device› is muted."**; a Mac without sound, **"Beta.
  Update Sill on ‹Mac› to hear its sound on this ‹device›."**
- **`audioNote`:** under the row, as a warning footnote.
- **The ledger:** `SettingsField.sendAudio`, `only`, `adding`, `fields`, and rule 9
  (HostSettingsLedger.swift:69, :99) for it: never sent to a host that did not report it.

#### 7.8 Harness, DEBUG console and HUD

- **Arguments** (the contract comment in ContentView.swift, and CLAUDE.md): `-SillSound on|muted`
  (the button and the switch in that state, no sound), `-SillSettingsCase sound|soundnote` (the row
  on; on with a note), `-SillSoundSink manual` and `-SillSoundVolume 0` (§7.4). With #36's
  `-SillMacMenu` the mock shows the Menus button too, so a photo has both at the end of the phone's
  row 2; `-SillIdiom pad` draws an iPad window's compact halves on an iPhone simulator. The mock
  answers `sendAudio` as it answers the others. No `-SillSound…` argument exists yet (checked
  2026-09-27). **Since 2026-10-27:** `-SillSound on|muted` sets Mute off or on (no
  button), `-SillSettingsCase nosound` draws a Mac without sound (the Send Audio row off and
  disabled, "Update Sill…", no Mute; `default` is now a Mac with sound, Send Audio off),
  `-SillSettingsScroll mute` scrolls to the Mute switch, `-SillSoundToggle` and
  `-SillSoundSwitchAt` flip Mute, and `-SillSettingsScript`'s `set sendAudio=1|0` is the device's
  Send Audio switch.
- **DEBUG console lines:**
  - `audio: format aac-eld 48000 Hz 2 ch, 480 frames (priming 240), epoch 3, Safari`
  - `audio: engine on, Speaker, output 11 ms, IO 5 ms, delay 68 ms (need 68: jitter 40, packet 10,
    IO 5, output 11, margin 2; picture -4 + 1 frame 17)`
  - once a second while playing: `audio: 62 ms behind the picture; need 58 ms (jitter 30); late 0;
    error +3 ms; frames +1 -0; jumps 0`
  - `audio: jump +52 ms (clock step)` · `audio: interrupted` · `audio: resumed` ·
    `audio: route Speaker → AirPods (+187 ms)` · `audio: muted (headphones disconnected)` ·
    `audio: idle, engine off`
- **The HUD** (`-SillHUD 1`) gains ` · sound 62` while sound plays.

### 8. Cost

| Where | What | Estimate |
|---|---|---|
| The Mac's CPU | ScreenCaptureKit's sound stream with its 2×2, 1 fps picture | not measured here (P13); small |
| | AAC-ELD encode | 0.5–0.9 % of one core (the probe; an upper bound) |
| | Sending | 100 messages a second to each device, one `send` each |
| The device's CPU | Decode | 0.07 % of an M-series core (the probe); a few times that on an A15 |
| | AVAudioEngine | what playing any sound costs |
| The link | Sound | about 16 KB/s (128 kbps) |
| | Framing | 25 bytes a packet of Sill's own (the 14-byte header and 11), 2.5 KB/s. On a link with nothing else to carry, a still window's, each packet is also a TCP segment of its own: 52–72 bytes of TCP/IP headers, and a 22-byte TLS record at the remote door (at home too with PR #37, where Sill.app's home door is TLS). About 25 KB/s in all then, some 200 kbps |
| | Silence | about 3 KB/s of Sill's own, 8–12 KB/s with those headers |
| | Against the picture | 1–1.5 % of Balanced (15 Mbps), 4–5 % of Low (4 Mbps) |
| | The device's radio | 100 more small transmissions a second and about 50 acknowledgements back: it never dozes while sound flows, as the ticks already keep it while a source is live; a TLS client's ticks stop meanwhile (§4.6), so over TLS the sound's 100 records a second take the place of the ticks' 33 |
| Battery | The device's audio hardware while sound plays; the engine stops after 10 s of no packets | |

### 9. Timeouts and limits

| What | Value |
|---|---|
| The sound's stream, start and stop | 2 s each, then a failure (`audioNote`) |
| Following the source | after the picture's select; the same app keeps its stream |
| Packets | 480 or 512 frames (10 or 10.7 ms), one to a message (the wire allows 255) |
| A gap in the capture | any gap beyond the tolerance ends the segment; nothing is filled or flushed |
| Time stamp jitter accepted between chunks | a quarter of a chunk (2.5 ms for 480 frames, 5.3 ms for 1024) |
| Sound a device has not taken | 100 messages at home, 300 away, then packets are skipped (`aud.drop`) |
| Payloads | a format up to 4 KB, a packets message up to 16 KB |
| The device's playout | §7.2's constants |
| Settings changes | the existing 4 a second from each device |

### 10. Edge cases

| Case | Behaviour |
|---|---|
| Rotation, Aa, a rate or quality change, the encoder fallback | The picture restarts; the sound's stream is the same app's and goes on |
| Another window of the same app | No change to the sound |
| A window of another app | The sound's stream restarts with a new epoch: about 0.1–0.3 s of silence, then a fade in |
| The streamed window closes | The app's sound goes on (the filter is the app's, not the window's); the device asks for the Desktop 2 s later (today's rule) and the sound follows it, a new epoch |
| The app has no window on screen (minimized) | Still captured: the filter is the app's (P5) |
| A window on the virtual display | The same app's filter on Sill's virtual display while the window is staged there (since #365; until then on the main display, where the app may have no window: "Start stream fail" in #359's log, P5). Sill's display made again (a rate change, a larger window, its loss) is a new capture at the select's end; when Sill's display goes (Virtual Display off, the Desktop) the capture on it is expected to end with it (one "Audio capture ended" line; not yet seen on a Mac) and the next source starts |
| Two displays, the Desktop | Every app's sound, whatever the display (per app; P5) |
| The app goes quiet | Silent packets (8–12 KB/s with their headers) if ScreenCaptureKit keeps delivering (P2's minute line says); if it stops, the device plays out and fades, and the next chunk starts a new segment, placed by its stamp |
| The Mac's output device changes | ScreenCaptureKit's behaviour is not documented (P12). If the stream ends: one line and `audioNote`; the picture's next select, or Send Audio off and on, starts it again (§4.5), and since #365 the pipeline's own retry, 10 s after its start |
| The Mac locks its screen, sleeps its display or switches user | Not documented for sound (P12). If the stream ends: as above |
| The Mac's volume muted | Not documented whether capture comes before the volume (P11) |
| FaceTime or a phone call on the Mac | Not heard: daemon sound (P4) |
| A keyframe in front of the sound | The need covers it (rule 2); the first one of a session may make one packet late (dropped, faded) |
| The picture drops frames and waits for a keyframe (a slow link), or restarts | The sound goes on; while no frames come, the picture's lag keeps its last value (rule 3) |
| The link stalls 2 s, then bursts | Packets past their time are dropped; playback returns to the delay by a jump (rule 12) |
| The Mac's wall clock steps | Rule 13: one jump |
| A move (AWDL → network, to or from the cable, PR #39's move home) | Two connections for a moment: duplicates dropped (rule 7); nothing resets; a faster or slower path is one floor change, one jump at most (rule 13); coming home, the jitter cover takes home's bounds (rule 2) |
| A three-finger gesture over a window (PR #38) | The device picks the Desktop first, so the sound moves to the whole Mac's, a new epoch, as any Desktop pick does |
| A menu chosen on the device (#36) | Nothing: the app is activated and pressed through Accessibility, the source is the same |
| The link cannot carry the stream away (PR #39's report) | Frames are withheld, never the sound; the carried rate it reports counts the sound's bytes |
| A device joins while sound runs | The format, then the next packet; its first packet is decoded and dropped, the next fades in |
| Two devices | Both get it; each mutes alone |
| A device muted | The Mac keeps sending; the device decodes nothing; unmuting resets the decoder: the first packet is decoded and dropped, the next placed by time and faded in (rule 9) |
| Headphones pulled out of the device | Muted, and said (§7.4) |
| AirPods, AirPlay | The sound trails by the route's latency more (AirPods 150–250 ms, AirPlay up to 2 s); the console and the HUD say how much (Q7) |
| A call to the device | Interrupted, resumed after (§7.4) |
| The app goes to the background | The engine stops; back in front, the next packet starts it |
| Send Audio turned off (on the Mac or a device) | The stream stops; kind 16 says so; the button and the switch go (on a phone upright Menus moves back under Settings); the device plays out and idles |
| A device away | Its need starts at 150 ms and follows the link; frames drop first (§Decision) |
| A kind 43 of an unknown type or codec | Skipped |
| An older device, or an older host | §3.5 |

### 11. Test gates

**Hard rules for the implementing session** (Noah is at the Mac while it runs):
- **Never capture Noah's sound, and never make sound on his Mac.** No SCStream with
  `capturesAudio` against any real app: that is Noah's P-list. The host side is proven with the
  test tone and the encoder-free harness. The implementing session never starts `Sill.app`, never
  connects to it, never touches `/Applications/Sill.app` or the `me.saffer.sill.mac` domain, and
  runs no host that is not synthetic.
- **Synthetic hosts and the harness only,** from `.build/release`, every one with
  `SILL_TEST_LOOPBACK=1` (127.0.0.1 alone) and `SILL_TEST_SOFTWARE_ENCODER=1`, started from Python
  with `start_new_session=True`, killed by PID, none left running.
- **The Mac's video encoder.** The sound's gates run in the encoder-free harness (H5–H8), and S2
  and S3 connect to it too, never to `SillHost`, whose picture goes through an encoder. H2's parity
  runs use `SillHost --synthetic` on the software encoder, as the pointer's and the menus' did, and
  only while `Scripts/encoder-check/no-device.sh` finds no device connected to Sill.app (before,
  during, after). A run that needs the hardware encoder waits for the same.
- **Device playback makes no sound anywhere.** The simulator plays through the Mac's speakers, so
  every S gate runs with `-SillSoundSink manual` (the engine renders offline, no output device
  opened) and `-SillSoundVolume 0` besides; the playout model's checks run on a simulated clock.
  A simulator of its own named "Sill audio", never a shared one, deleted after; no `simctl io
  recordVideo`; no iOS Simulator control `attach`; screenshots only, with `xcrun simctl io <udid>
  screenshot`.
- **Nothing on Noah's devices:** no install, no `devicectl`; the P-list is his.
- **Builds:** at least 25 GB free before one; DerivedData under the session's scratch folder
  (`…/scratchpad/audio/`), never Xcode's default.
- **App gates** use the bare `SillMenuBar --synthetic`, with the same two hooks; `defaults delete
  SillMenuBar` afterwards.

**Headless (H): no permissions needed.**

| # | Check | Pass when |
|---|---|---|
| H0 | **Preflight** (no commit). Record the base. The sound's number still free and 24–28 still held as §3.1 says, and which checks and mutants name it: `git grep` over every ref, and every worktree's working tree and docs/, committed or not; the pbxproj block AA01–AA03 free the same way; which of PRs #37, #38 and #39 have landed; the codec probe, and the critique's reset and join probe, again on the build Mac | Recorded; ELD 480 and 512 give §Decision's F, P and end-to-end numbers within 1 ms, the same P after a reset, and a late join's first packet unusable, its fourth exact |
| H1 | **Builds.** `swift build -c release`; iOS Debug and Release for the simulator and Debug for a generic device | Only the known warnings |
| H2 | **The CLI byte for byte.** Base and new `SillHost --synthetic`, both with `SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1`: idle 35 s; with `sillclient.py PORT 8 desktop`; with `sillclient.py … --hello=0.6 --audio` (a hello that lists "aac-eld"); all again with `--direct-wireless`; digits masked, sorted | Identical; no `Audio` line and no `aud.` key; no kind 43 in the client's `kinds=` |
| H3 | **Pure checks, each with its mutants caught.** `audio-packetizer` (Sources/SillHost/AudioPacketizer.swift), at least 30 cases: F from the first chunk (480, 1024, 441 and 960 frames), stamps against the anchors (±1 µs), the continuity tolerance at a quarter chunk ± 0.1 ms, a whole chunk missing, a chunk early, a format change, a segment ended with nothing flushed, `AudioSourceRule`'s table (a running stream kept, an ended one restarted after 10 s and not before); a gap emits nothing, and each block goes out with the chunk that completes it; at least 10 mutants (`>` for `≥` at the tolerance, the priming's sign, a gap that starts no segment, zeros filled into a gap, the tail flushed, an ended stream never restarted, a running one restarted). `audio-playout` (iOSClient/AudioPlayout.swift), at least 40 scenarios on a simulated clock (a steady home link; a 40 ms burst every 4 s; ±100 ppm for an hour; host clock steps of ±1 s; a 2 s stall, then a burst; duplicates; a seq gap; a join mid-segment; a still window; a link away at 80 ± 50 ms; a picture 1 s late; output latencies of 10 ms, 180 ms (AirPods) and 2 s (AirPlay) at home; IO buffers of 5 and 23 ms; a move's hand-over, both connections carrying the same packets and the new one 30 ms faster, its first packets handled late at the hand-over; a move home, away's bounds to home's; mute and unmute) and 5,000 random runs, with the invariants: nothing plays before it arrives; no two packets overlap; the sound never leads the picture as the model sees it; nothing is scheduled less than the IO buffer + 2 ms before its render; with any output latency up to 2 s and any IO buffer, a steady link loses no packet as late after its first 2 s; a packet decoded on a reset decoder in the middle of a segment is never played; a hand-over plays no packet twice and resets nothing, and a duplicate never counts toward the floor or the need; after a disturbance under 40 ms the error falls at 1.9 ms a second or better until under 5 ms; at most one frame added or dropped a packet; at least 18 mutants (max for min in the floor, no dedupe, no guard, the late test's sign, the jump at 400 ms, no step test, no fades, the need not rising at once, and the critique's: the output latency left out of the need, the late test without the IO buffer, a segment's first packet placed without its P, the packet after a seq gap played, a hand-over resetting the dedupe; and the refresh's: a duplicate counted before it is dropped). Wire cases: `compatibility` (AudioFormat and the new fields round trip; `{}` decodes; unknown keys ignored; the old `Hello`, `StreamSettings` and `ClientStats` decode the new JSON) and `protocol` (type 2 serialized and parsed; every malformed payload gives nil and never traps; 1,000 random byte strings). The kind checks (`protocol`, `menus`, `pointer-control`, and `compatibility` once #38 is in): 43 is `audio` (29 until 2026-10-14), and the rest of 29 to 42 (32 is the clipboard's since the merge with main at 5c323e6) and 44 read as unknown; the mutants that renumbered a kind onto 29 (and `pointer-control`'s onto 30) do so onto numbers from 250 to 254, each still caught (§3.1). `phone-portrait`: row 2 with Sound at its end, with and without Menus, at every width from 300 to 599 pt (Sound under Settings; Menus under Desktop beside it, under Settings without it; the strip ending 8 pt before the first; a whole thumbnail left at 320 pt, two from 375), with mutants (Sound under Desktop, the strip not shortened, Menus not moved aside); `tour`, which compiles the layout: its lit areas never take in Sound | All pass; every mutant caught |
| H4 | **`audio-codec`** (a new check): Sources/SillHost/AudioEncoder.swift and iOSClient/AudioDecoder.swift in memory; the test tone through the encoder at F 480 and 512, each packet decoded at once | F and P as §3.2; with the first P frames dropped, each click lands at its stamp's sample ±2 frames; 5 s of the busy signal at 120–140 kbps; nothing but AudioToolbox linked |
| H5 | **The harness at home** (`Scripts/audio/`, step 4: the real StreamServer and sound files with the test tone and fake frames; no VideoToolbox, ScreenCaptureKit or CoreMedia). 60 s of Balanced-sized fake frames at 60 fps; `Scripts/audiocheck.swift` on the home door (a hello with "aac-eld"; it decodes and finds the clicks); the same run with Send Audio off | 100 ± 1 packets a second (93.75 with `SILL_TEST_AUDIO_CHUNK=1024`); no gap in seq; 60 clicks at whole seconds of their stamps ±1 ms; `net.dropped`, `net.sent` and the frames' age the same with and without sound, within run-to-run noise |
| H6 | **The harness away:** Scripts/pacing's `bottleneck.py` (on main since #34) at 8 and 4 Mbps with 1.5 MB keyframes, and a 12 s dip to 0.5 Mbps; the remote door's slow link through `Scripts/sillrelay.py` at 2 Mbit/s and +150 ms; and the pacing harness's own gate cases (kf25m32, real24, restartkf, stillend) with sound, against the same without | `aud.drop` 0 at 8 and 4 Mbps while `net.dropped` > 0 in the keyframe case; every packet's age at most the frames' age + 20 ms; in the dip, sound and frames arrive late together, and 2 s after it ends the packets' age is back; the pacing cases' fps and drops within their run-to-run noise with sound on (the keyframe asked for while at most 16 KB waits is not held back) |
| H7 | **Send Audio over the wire.** `sillclient.py --audio --set=sendAudio=1@3 --set=sendAudio=0@8 --expect=sendAudio=0` against a synthetic host started without `--audio` | The answers carry it; the first packet within 300 ms of the first answer, the last within 100 ms of the second; "Settings from sillclient: send audio off → on" and "… on → off"; no "Streaming …" line (the picture never restarted). **Since the beta (Q8):** both changes refused ("Settings from sillclient refused: send audio (set on this Mac only)"), each answer still `sendAudio` false, no packet; and `SillHost --synthetic --audio` with `sillclient.py --audio`: the format, then packets with no seq gap, and "Audio stopped: nothing streams." when the client picks nothing (the bare app's `-SillSetAfter '<s> sendAudio=0'`: "Audio stopped: Send Audio is off.") **Since 2026-10-27 (Noah), as at first:** both changes applied and named ("Settings from sillclient: send audio off → on", "… on → off"), packets between them with no seq gap, "Audio stopped: Send Audio is off." after the second, and a second client's kind 16 saying so each time |
| H8 | **Epochs and segments** in the harness: the tone paused for 50 ms, then for 500 ms (`SILL_TEST_AUDIO_PAUSE=0.05@3,0.5@6`), and a source change | Each pause: nothing sent for the gap, a segment start at the resumed chunk placed at its stamp ±1 ms, no packet sent more than 40 ms after its stamp, and audiocheck's model keeps its jitter cover; the source change: a new epoch, its format before its first packet on every client |
| H9 | **Compatibility.** The base's `sillclient.py` against an `--audio` host; the base's StreamProtocol (swiftc) against a kind 43 header and the new kind 16; the new device decoder against the base host's messages | No kind 43 to the old client; `.unknown`; the old kind 16 decode ignores the keys; nothing new decoded |
| H10 | **Previews.** The bare app's `-SillRenderPreviews` before and after | Only the Streaming and Permissions panes, menu.txt's Send Audio and the new `sound` card sample differ |
| H11 | **Hard rules** (grep) | No `captureMicrophone`, `AudioHardwareCreateProcessTap`, `updateConfiguration` or `assumeIsolated` in Sources/SillHost; no `UIBackgroundModes` in the iOS Info.plist; `HostConfig.standard` has `sendAudio: false`; the sound's send path never calls the counting `send(_:to:isFrame:isKeyframe:)` and never touches `keyframesInFlight` or `backlogFloor`; no AVFoundation or CoreMedia import in AudioEncoder, AudioPacketizer, AudioPipeline or SyntheticAudio; no render block in iOSClient; `-SillSoundSink` and `-SillSoundVolume` only under `#if DEBUG` |
| H12 | **Cost.** The harness host's CPU (`ps`, 60 s) with and without sound | At most 1.5 percentage points more |
| H13 | **The sound tried again by itself** (#365, PR #367, 2026-11-18). `audio-packetizer`'s `retryIn` and `failures` with their mutants; the harness's `retry` case (`SILL_TEST_AUDIO_END=3,0`); and a synthetic `SillHost --audio` on loopback with the same variable and `sillclient.py --audio`, then `=12`, then `=3` with Send Audio off at 6 s and on at 16 s, and `=3` with the Mac read locked from 5 to 14 s (`SILL_TEST_LOCKED_FILE`) | The tone ends at 3 s, "Audio: trying the test tone again." 10 s after its start, that start refused, the next try 20 s after it and the tone runs on: the device hears epoch 1 for 3 s, nothing, then epoch 2, no seq gap; an end after 12 s of running tried again at once; no try while Send Audio is off or the Mac is locked, and Send Audio's return or the unlock starts the tone with no "trying" |

**The harness** (`Scripts/audio/`, step 4) is built the way Scripts/pacing/build.sh builds its host:
a throwaway package under `.build/audio` with StreamServer.swift and its neighbours (pacing's list:
ClientLink, DeviceGate, HostLog, InterfaceSnapshot, OriginPolicy, PointerControl, PointerWatch,
RefusalSummary, Stats; with #37 the Door's files too), the sound's host files (AudioPipeline,
AudioPacketizer, AudioEncoder, SyntheticAudio) and a `main.swift` that feeds fake frames and runs
the test tone, both doors, on 127.0.0.1 alone. Where the pacing harness's fake encoder and cases
serve, it reuses them rather than copying. Like the pacing harness, it refuses a binary that links
VideoToolbox, ScreenCaptureKit, CoreMedia or AVFoundation. `Scripts/audiocheck.swift`
is its device: StreamProtocol, iOSClient/AudioDecoder.swift and iOSClient/AudioPlayout.swift (the
model without a player: its floor, need and late decisions on real arrivals), a hello with
"aac-eld", every kind 43 decoded, the clicks found, one line a second and a summary at the end.

**Simulator (S):**

| # | Check |
|---|---|
| S1 | **Photos**, on a private simulator ("Sill audio"). `-SillSound on` and `muted`, with and without `-SillMacMenu`: at 1000x710, 710x1000 and 710x500; the phone's arrangement at 440x956, 402x874, 375x667 and 320x548 and at the Duo's 500x710; the compact halves (`-SillIdiom pad`) at 500x710 and a 320x700 Slide Over (no button: the panel's switch); at the default size and xxLarge text. `-SillSettingsCase sound` and `soundnote` at the same sizes, the panel scrolled to its end (`-SillSettingsEnd 1`) for the switch. The button in every bar that holds it, the strip one button narrower, Menus beside it on the phone, the row after the closing footnote, the switch first in the device's group; against the base build, every other photo pixel for pixel. Send Noah the sheet |
| S2 | **Live.** `-SillLive 1 -SillConnect 127.0.0.1:P` against the harness's home door, with `-SillSoundSink manual -SillSoundVolume 0`: the console's format and engine lines; within 3 s "late 0" and a steady "behind the picture"; each rendered click within 2 ms of its stamp plus the delay. A headless tap on Sound: "engine off"; again: on, one jump. The panel's switch the same. `sillclient.py --set=sendAudio=0@…` as a second client: the button and the switch go, and "idle, engine off" 10 s later (since the beta the Mac refuses it, Q8: nothing goes; the host's own end of the sound, its client picking nothing or the bare app's `-SillSetAfter '<s> sendAudio=0'`, stands in). **Since 2026-10-27:** no button: `-SillSoundToggle` flips This iPad's Mute ("engine off (muted)", then "unmuted"), and the device's own Send Audio switch (`-SillSettingsScript '<t> set sendAudio=1'`) turns the Mac's sound on and off: the host's "Settings from ‹device›: send audio off → on", the format, the engine on |
| S3 | **A move.** `-SillMoveTest 1` with sound, against the harness, with `-SillSoundSink manual -SillSoundVolume 0`: no double packets (the console's dedupe count), nothing reset, at most one jump at the hand-over |

**Noah's devices (P), handed over at the end:** the iPad mini, the Mac, headphones, an iPhone for
P6 and P14.

| # | Check |
|---|---|
| P1 | **On.** Send Audio from the Mac's menu; Music playing, its window streamed: the iPad plays it, and so does the Mac (the menu's subtitle says so). After a relaunch `defaults read me.saffer.sill.mac sendAudio` is 1 |
| P2 | **The first buffer.** Send the log's "first buffer … frames … ms after its time stamp" line, the encoder's line (480 or 512) and the "first minute" line (pause Music for 20 s in that minute: do silent buffers keep coming?), and say whether the 2×2 picture was taken |
| P3 | **Per app.** Two Safari windows, a video playing in one; stream the other: the video's sound plays. The Desktop: every app's sound |
| P4 | **Helpers and daemons.** A YouTube video in Safari and in Chrome, Spotify, a FaceTime call (expected silent), Mail's new-mail sound: which are heard. An app whose sound comes from a helper process and is not heard (a browser's audio service, an Electron app) gets a build that adds its helpers to the filter (the running applications whose bundle identifier begins with the app's and a dot), and P4 again |
| P5 | **Off screen.** Music minimized while the Desktop streams; Music's window on the virtual display; a second display. A window on the virtual display streaming in silence moves the app's filter to `desktopIndependentWindow` (§Decision), and P5 again |
| P6 | **Sync.** A clapper or lip-sync test video on the Mac, streamed; film the iPad at 240 fps with the iPhone and count the frames between the flash and the click. The speaker, then AirPods; the console's "behind the picture" at the same time. The film minus the console is what the model cannot see (the picture's time on the Mac, the display's own): once on the hardware encoder and, if convenient, once on the software one (the CLI with `SILL_TEST_ENCODER_HANG=1` and `--audio` falls back at its first hang for about 30 s). Sound ever ahead of the flash: §14's V |
| P7 | **Restarts keep the sound.** With music: rotate, cycle Aa, switch 60 and 120 fps, change Quality, turn the virtual display on and off: no gap. Another Music window: no gap. Another app's window: a short gap and a fade in |
| P8 | **Mute.** The bar's Sound: muted at once, the Mac still playing; relaunch: still muted; unmute: sound within about 0.1 s. VoiceOver reads "Sound from ‹Mac›, On". The iPhone upright: Sound at the end of the thumbnails' row, Menus beside it. The iPad in Slide Over: no button, the Settings panel's switch mutes |
| P9 | **Interruptions and routes.** A FaceTime call to the iPad, Siri, AirPods in and out (out mutes and says so), wired headphones, AirPlay to a speaker (the console's output latency, and the sound trailing by it), and a stream started during a call (no sound and one line; sound once the call ends) |
| P10 | **Away.** Tailscale over the iPhone's hotspot at Low: the sound goes on while `net.dropped` counts; the `client …` line's "sound … behind" |
| P11 | **The Mac muted** (its volume): does the iPad still hear it? |
| P12 | **The Mac's output changed** mid-stream (headphones into the Mac, AirPods on the Mac): the sound goes on, or one "Audio capture ended" line, and the next pick, or Send Audio off and on, brings it back (since #365 also the pipeline's own retry, "Audio: trying … again.", 10 s after its start). The same for the Mac's lock screen and a fast user switch |
| P13 | **An hour** of music: no drift (the console's error within ±5 ms and no jump after the first minute); Sill.app's CPU in Activity Monitor with sound on and off |
| P14 | **Two devices** (the iPad and the iPhone): both play; muting one leaves the other |
| P15 | **Mixed builds.** This iPad with Sill for Mac 0.3.1, the public release: no row, no button, no sound. An iPad build from before this step that reaches this Sill.app (main's Debug; once #37 is in, a build from before pairing at home, TestFlight's 0.5 among them, reaches its home door not at all) with Send Audio on: nothing changes for it |
| P16 | **The device's silent mode and volume buttons:** it plays on silent, as a video app does (Q4); the volume buttons set Sill's volume |

### 12. Implementation order and sizing (one commit per step; each passes its gates before the next)

Commit messages end with the session's attribution lines.

| Step | Commit | Files | Gates | Size |
|---|---|---|---|---|
| 0 | Preflight (no commit) | — | H0 | 1 h |
| 1 | "Protocol: kind 29, the Mac's sound" (43 since 2026-10-14, the last section) | StreamMessage.swift, Audio.swift (new), Compatibility.swift, HostSettings.swift, Viewport.swift; the `compatibility` and `protocol` cases; the kind checks and mutants that name the sound's kind (§3.1), and Tests/checks/README.md's paragraph on them | H1, H3 (wire), H9 (decode) | ½ day |
| 2 | "Host: the sound's blocks and stamps" | AudioPacketizer.swift (new) with `AudioSourceRule`; `Tests/checks/audio-packetizer` | H3 | ½ day |
| 3 | "Host and device: the AAC-ELD encoder and decoder" | AudioEncoder.swift (new); iOSClient/AudioDecoder.swift (new, not yet in the Xcode project); `Tests/checks/audio-codec` | H4 | ½ day |
| 4 | "Host: Send Audio, the sound's stream and its send path" | AudioCapture, SyntheticAudio, AudioPipeline (new); StreamServer, StreamCoordinator, HostConfig, DeviceSettings, HostStatus; the CLI's `--audio`; `sillclient.py --audio` and `sendAudio`; `Scripts/audio/` and `Scripts/audiocheck.swift` | H1, H2, H5–H9, H11, H12 | 2 days |
| 5 | "Sill.app: Send Audio" | HostSettings, DebugHooks, StatusItemController, SettingsPanes, StatusText, the previews | H1, H10 | ½ day |
| 6 | "iOS: the playout model" | AudioPlayout.swift (new); `Tests/checks/audio-playout` | H3 | 1½ days |
| 7 | "iOS: the Mac's sound" | AudioOutput.swift (new) and the three pbxproj pairs (AA01–AA03); StreamClient, the bars (TopBar, the window bar, the phone's row 2, `MacMenuButton.fits`), PhonePortraitLayout with `phone-portrait` and `tour`, the panel (the Send Audio row, the Sound switch), the ledger, MockCatalog, ContentView, DiagnosticsHUD | H1, H3 (the layout), S1–S3 | 2 days |
| 8 | "docs: the Mac's sound on the device" | This plan's Results; CLAUDE.md (the current step, Layout, Build and run, Untested for Noah: P1–P16, and the decisions list: audio no longer out of scope); docs/DEVELOPMENT.md (Send Audio); Tests/checks/README.md's table; `ci.yml`'s mutants matrix; BRIEF.md (audio in scope from 2026-09-27, Noah's word). For the release that carries sound, and said so in the commit: README.md's Good to know ("does not play sound from your Mac"), docs/app-store-metadata.md's description ("Sill doesn't play sound from your Mac.") and site/privacy.html (what the Mac sends, and what Screen Recording is for), in public copy's words for Apple's names ("sound from your Mac", never "your Mac's sound": app-store-metadata.md's trademark note) | — | ¼ day |
| 9 | Review and hand-over | Three lenses: the sync model and its constants; the host's threads and the picture's isolation (nothing of the sound on the picture's queues or counters); the device's session, lifecycle and UI. A "Review fixes" commit if needed, then H5–H8 and S2 again; hand P1–P16 to Noah. **Stop there** | — | ½–1 day |

- **In all:** about 8–9 days of focused work, most of it the two pure models and their checks.
  Noah's P-list: about 2 hours.
- **Rough size:** the host about 900 lines (Audio.swift 150, the packetizer 200, the encoder 180,
  the capture 150, the tone 80, the pipeline 250, about 150 in existing files); Sill.app about 80;
  the device about 1,000 (the playout 400, the decoder 120, the output 350, about 150 in existing
  files); checks and harness about 1,500.
- **Merges, never rebases.** The pointer (#31), the menus (#36) and remote pacing (#34) are on the
  base. The branch takes main again whenever one of the open ones lands, and before its pull
  request; where they meet this plan:
  - **#37, pairing at home.** StreamServer's doors behind one `Door`, every hello read inside TLS
    and handed to `took` through `serve` (§4.6: the codecs are taken there whichever door);
    `ClientRoute.home` gains its peer, and `Client` its `encrypted` and `onCable`, which the tick
    reads (§Decision, Ticks). The sound's pacing stays keyed on `route.isRemote`, and each packet
    costs a TLS record at home too (§8). The device's `DeviceTLS` carries every session: nothing of
    the sound's changes. ContentView's harness, HostSettingsPanel and StreamScreen merge by text.
  - **#38, gestures.** Kind 28 and the checks it moves (§3.1); StreamCoordinator's gesture handler,
    its rate and its held chords beside §4.7's calls; the panel's This iPad group, where §7.6's
    switch goes first; InputOverlay and TrackpadView, which the sound does not touch.
  - **#39, away from home.** Kind 16's per-connection `away` and `link` beside `sendAudio` and
    `audioNote`; `HostConfig`'s away pair and `applyingAway` (§4.1); `LinkJudge` in the sweep (§4.6);
    the move home, a hand-over for the playout (§7.2, rules 2 and 7); the panel's callouts above the
    rows, the menu's Quality subtitle and the card's device rows beside §6's.

### 13. Hard rules (for every step)

- **The picture first.** Nothing of the sound runs on `sill.capture` or `sill.encode`. The sound
  never counts in `inflight`, `inflightFrames` or the drain eviction, and pacing never drops it. A
  failure of the sound never stops, restarts or delays the picture. `follow` runs once the picture
  has started (`active`'s didSet).
- **Never reconfigure a running SCStream.** The sound's stream is started and stopped whole;
  `showsCursor` stays false everywhere.
- **No new permission.** Never `captureMicrophone`, never a Core Audio tap, no
  `NSAudioCaptureUsageDescription`; no microphone and no `UIBackgroundModes` on the device.
- **Never `MainActor.assumeIsolated`** in core code. ScreenCaptureKit calls bounded (2 s).
- **The CLI's stdout byte for byte** without `--audio`, idle and streaming, whatever the devices'
  hellos.
- **Kinds 0–42 untouched** (29 to 42 are PR #66's and #78's). 43 is the sound's (the next free, H0;
  29 until 2026-10-14). Additive only: kind 43 goes only to a device whose hello lists the codec;
  every new field is optional.
- **No Swift on a real-time audio thread:** the player node schedules; Sill writes no render block.
- **Tests never capture Noah's sound and never make a sound** (§11's hard rules): the test tone,
  the harness, the engine's manual rendering on the simulator; never `/Applications/Sill.app`,
  `me.saffer.sill.mac` or Noah's devices; test hosts on loopback and the software encoder, the
  hardware encoder only while no-device.sh finds no device.
- **Row 1 of the phone's arrangement stays as Noah approved it** (five buttons), and the Menus
  button never gives way to Sound: a bar with room for one of them shows Menus (§7.6). Larger
  Picture (#79), which has no row 2, is the exception: Menus and, from 384 pt, Sound join its row 1
  ("Merged with main at 5c323e6"; for Noah, Q10). **Since the beta (2026-10-20), Menus alone:**
  Sound never joins Larger Picture's row 1, which stays main's, and the Settings panel's switch is
  the sound's only control there (Q10, as the beta took it; "The beta").
- **Apple frameworks only** (AudioToolbox, AVFAudio, ScreenCaptureKit). New iOS files need their
  four pbxproj entries by hand. Swift 5 language mode.

### 14. What comes later

- **A quiet Mac.** A Core Audio process tap (macOS 14.2 and later) with `CATapMutedWhenTapped` in
  place of ScreenCaptureKit's sound, so the Mac goes silent while a device plays; it needs its own
  permission ("System Audio Recording Only"). Then Send Audio could be on by default (Q1, Q6).
- **A path of its own for the sound.** A send queue with priorities (Sill hands the connection only
  a bounded amount) lets sound pass frames not yet handed over, never a keyframe already on the
  wire; a second connection for the sound (or datagrams) passes that too, at home and away, and can
  take the voice service class. It needs its own admission (pairing, the gate, a hello), so it is a
  step of its own.
- **The picture's own delay, V,** if P6 ever finds the sound ahead: HEVCEncoder passes each output's
  capture time (nil for a re-encode of a still frame, which carries its last capture's), the
  coordinator keeps the smallest (encode-out − capture) of the last second, a kind 43 type 3 carries
  it once a second (older devices skip the type), and the device adds it to the picture's lag.
- **Opus** (Q2) and a lower bitrate away (Q3).
- **The picture delayed for Bluetooth** (Q7), if anyone asks.

---

## Open questions for Noah (the implementer uses the default unless Noah says otherwise)

Refreshed 2026-09-27: the implementation takes every default below. Q13 is answered (now), Q10 is
rewritten for the layouts main has since #30 and #36, and Q12 says where the kinds stand.

1. **Send Audio's default.** Default: **off** in the first release with sound, on the Mac and in the
   CLI; flip it after P1–P16, as with the virtual display. The Mac keeps playing its own sound, so
   on by default doubles every sound for a device beside the Mac.
2. **The codec.** Default: **AAC-ELD** (10 ms, 128 kbps). Opus at 10 ms is as fast and royalty-free,
   costs about twice the encode CPU and five times the decode, and was not verified on macOS 14 or
   iOS 17 here (Apple documents the constant from macOS 10.13 and iOS 11; its own forum example
   encodes 20 ms packets). A later switch is one `codec` string.
3. **The bitrate.** Default: **128 kbps** everywhere (4–5 % of Low with the headers; with PR #39 an
   away session starts at Low · Standard). The alternative: 96 kbps away from home.
4. **The session.** Default: **`.playback` with `.mixWithOthers`**: it never stops the iPad's own
   music, and plays on silent like a video app. Alternatives: `.playback` alone (Sill's sound
   pauses other audio, like a video app); `.ambient` (obeys the silent switch, like a game).
   Kept for the beta (2026-10-20); the support page says it plays on silent.
5. **Mute.** Default: **per device, local, remembered.** The alternative: per Mac. Kept for the
   beta, so a device starts unmuted; with Q8 the Mac's alone, only the Mac's owner turns the sound
   on for the devices. **Since 2026-10-27** any device turns it on for every device (Q8), so This
   iPad's Mute shows for every Mac with sound, on or off, and a device can stay silent beforehand.
6. **The Mac keeps playing.** Default: **say so** (the menu's subtitle, the footers), and a device
   beside the Mac is muted by its user. The alternative is §14's tap, with a permission of its own.
7. **Bluetooth headphones and AirPlay.** Default: **the sound trails by the route's latency**
   (AirPods 150–250 ms; AirPlay up to 2 s, Apple says), and the console and the HUD say how much.
   The alternative delays the picture to match, against "latency beats quality"; for AirPlay,
   another is to mute past 0.5 s and say why.
8. **Devices turning it on.** Default: **yes**, like the other stream settings: saved on the Mac,
   from home or away. The alternative: only the Mac's own menu and Settings. **Taken for the beta
   (2026-10-20): the alternative.** Any device could otherwise turn on, for the whole Mac, every
   app's sound (calls among it) on every connected device, unmuted (Q5) and on silent (Q4); Share
   Clipboard is the Mac's alone for a like reason, and PR #66's author proposed the same for its
   mute-host. `DeviceSettings.accepted` refuses it, the device's row shows it read-only, and
   kind 17's field stays for a later decision (#66's Mac viewer asked to set it). **Revised by Noah
   on 2026-10-27: the default again.** "Sound should be a toggle in the settings menu": the
   device's Send Audio switch turns the Mac's Send Audio on and off, saved on the Mac like Quality,
   for every device; each device's Mute stays its own.
9. **"· sound" on the Mac's card.** Default: **shown** in the source row while a device gets sound.
   The alternative: the menu's check mark only.
10. **Where the Sound button goes.** Default (§7.6): **after Desktop in every bar that holds it
    and a whole thumbnail**, the Menus button kept first where only one fits; **on a phone upright,
    and on the Duo's outer display upright, at the end of the thumbnails' row**, under Settings,
    with Menus moving under Desktop while both show, row 1's approved five untouched (with Larger
    Picture, which has no thumbnails' row, row 1 before Settings from 384 pt, and the panel's switch
    alone narrower: the merge with main at 5c323e6); and **a Sound
    switch first in the panel's group for this device on every layout**, the only Sound control in
    a Slide Over. Alternatives: a sixth button in the phone's row 1 (each as narrow as a key cap);
    Sound kept before Menus where only one fits (an iPad has the Mac's menus in its own menu bar on
    iPadOS 26, a phone does not); the switch only where no bar holds the button; with Larger
    Picture, Sound never in row 1 (the panel's switch alone). **Taken for the beta (2026-10-20):
    with Larger Picture, Sound never in row 1**, which §13's hard rule asks (row 1 as Noah approved
    it); the rest of the default stands. **Revised by Noah on 2026-10-27: no Sound button in any
    bar.** "I've decided the audio setting should not be in the main button tray but instead in
    settings." The Settings panel's two switches instead: the Mac's group's Send Audio (Q8) and
    Mute right under it, the device's own.
11. **Headphones unplugged.** Default: **mute and say so**, iOS's pause for a live feed. The
    alternative: keep playing on the speaker.
12. **The kind number.** Default: **29**. 24, 25 and 27 are the Mac's menus and 26 its pointer, on
    main; 28 is the trackpad gesture of PR #38; no branch holds 29 (2026-09-27). If another branch
    takes it first, the next free. Taken: **43** since 2026-10-14, when PR #66 held 29 to 42 (the
    last section).
13. **When.** Answered by Noah on 2026-09-27: **now** ("Audio: the plan is done and parked as a v2
    feature by your earlier decision", first in what he wants worked on). The plan's default was
    after v1 ships; BRIEF.md and CLAUDE.md say so until step 8 records the decision.
14. **One stream or two.** Default: **a stream of its own for the sound**, so rotation, Aa and
    settings never cut it. The alternative, `capturesAudio` on the picture's stream, is less code
    and drops the sound at every restart.
15. **Idle.** Default: **the device's engine stops after 10 s without a packet.** The alternative
    keeps it running while connected: no ~50 ms start after a long silence, more battery. If P2
    finds ScreenCaptureKit sends silent buffers while the app is quiet, the Mac never stops sending
    and the engine never idles while Send Audio is on; then the other alternative is idling after
    10 s of silent packets, at the cost of the next sound's first ~0.1 s while the engine starts.

---

## Critique (2026-09-26)

Checked against Apple's documentation, the SDK headers, the code (main at 150f781, remote-pacing at
b4b315e) and every other branch and worktree, with the in-memory probe named at the top. Fixed in
place:

1. **Kind 29, not 28** (43 since 2026-10-14, the last section). trackpad-gestures-plan.md (branch
   `trackpad-gestures`, 8dd3539, a local branch) reserves 28 for its Tier 2 gestures (§4.2: "reserve it in the comment only"); the survey
   missed it. 29 is free on every ref and worktree. The menu bar's 24, 25 and 27 exist only
   uncommitted in its worktree, so H0 now reads working trees too.
2. **The pbxproj IDs.** A021–A023 sat next to remote-pacing's A020 and to the pair home-pairing
   must take when it lands (its StreamClient+Home.swift has A01E, GoodbyePolicy's on main): a block
   apart, A401–A403.
3. **The need left out the output latency** (§7.2, rules 2 and 4). A packet was due at the speaker
   at `T + floor + delay` and scheduled `outputLatency` earlier, but the need covered only jitter,
   a packet and the IO buffer. On AirPods (150–250 ms) every packet was late, and the 150 ms cap at
   home kept it so: no sound at all over Bluetooth at home, and late drops on the speaker until
   rule 6 had grown the need. The need now adds the output latency (the session's `outputLatency`
   and the player's `outputPresentationLatency`, which Apple defines as the render latency
   downstream of a node), unbounded; the bounds are the jitter cover's alone.
4. **"Late" ignored the render's reach** (rules 6 and 10). The render thread renders an IO buffer
   ahead, so "less than 2 ms away" let packets through that were already too late whenever the IO
   buffer passed 2 ms, and the deadline for the packet in hand had the same gap. Both now count the
   IO buffer, read back after activation: Apple documents the preferred duration as a request, with
   a minimum of about 5 ms (256 frames) and a typical maximum of 93 ms. Lateness that is not the
   link's (the engine starting, a connection's catalog burst) no longer raises the jitter cover.
5. **A packet on a reset decoder was played** (rules 8 and 9). After a seq gap the packet was faded
   in, and after any reset the first P frames were dropped as if the Mac's encoder had restarted.
   Decoded without its predecessors, such a packet is noise (the probe: −5 to −6 dB against the
   signal; the second −41 dB, the fourth exact). Only the Mac's segment flag starts clean now; any
   other first packet is decoded and dropped. A segment's first packet is placed by its first kept
   frame, `T + P / rate`, not by T.
6. **Gaps filled with zeros reached the device late** (§4.3). Zeros and a flushed tail were made
   when the late chunk arrived, stamped a gap ago, so they arrived late by the gap and raised the
   need for 10 s as if the link had jittered. A gap now ends the segment where it is, nothing made
   for it; the probe checked that `AudioConverterReset` restarts the encoder with the same priming
   (240, 256) and drops what it held (at most F − 1 + P frames). The tolerance is a quarter chunk:
   a lost buffer is a whole one, and ScreenCaptureKit's stamp jitter is unknown (P2's minute line).
7. **A move's hand-over reset the model and the decoder.** That cost a dropped packet a move and,
   if the dedupe went with it, let the slower connection's copies back in, late, raising the need.
   Now a hand-over resets nothing; a faster or slower path is rule 13's floor change.
8. **Edge cases.** A closing window ends nothing (the filter is the app's). A stream that ended by
   itself now comes back at the picture's next select (at most every 10 s), not only when Send
   Audio is toggled; the Mac's lock screen and user switch are listed. AirPlay (Apple: up to 2 s)
   joins Bluetooth. The engine's configuration change follows Apple's note (stopped, uninitialized,
   old formats kept; never torn down in the handler). The buffer pool grows (the guard has no
   bound; 64 buffers held 0.64 s). Session activation can fail during a call.
9. **The latency budget.** The probe's "end to end" includes the capture chunk (26.7 ms is 1024 +
   256 frames), so the table counted the capture buffer twice; the device row counted the IO buffer
   twice; the keyframe's cover, 15–40 ms, was below the 50–100 ms spikes this project measured from
   1–2 MB keyframes. Recomputed: the sound 60–155 ms, 20–115 ms behind the picture at home. The
   codec note's "10–20 ms faster" is 9–10 ms (15.0 against 25.3, 26.7 against 35.7).
10. **"Never leads" was more than the design gives.** A frame's stamp is its encode-out time
    (StreamCoordinator.swift:1025), the sound's its capture time, so the guard cannot see the
    picture's time on the Mac: the sound can lead the glass by that less a frame (up to ~30 ms on
    the software encoder), under BT.1359's 45 ms, and at home the need decides anyway. Said so; P6
    measures it; §14 has the fix.
11. **Remote numbers.** Behind a keyframe the link is still taking, remote pacing's 512 KB hold
    comes on top of the keyframe itself: 1–4 s at 4 Mbps, not 0.5–1 s.
12. **The cost of 100 small messages.** On a still link each packet is its own TCP segment (and a
    TLS record away): about 25 KB/s, and silence 8–12 KB/s, not 3.
13. **Tests.** Every S gate runs silent (`-SillSoundVolume 0`) and against the harness, never
    `SillHost` and its encoder; the tone is stamped by its sample count and clicks on whole seconds
    of the stamps' clock; `SILL_TEST_AUDIO_PAUSE` replaces an undefined signal; audiocheck runs the
    playout model on real arrivals; H3 gains the invariants and five mutants for 3–7; H8 checks that
    a gap sends nothing late; P2, P4, P5, P6, P9 and P12 gain what the docs leave open.
14. **Public text.** The README, the App Store description and the privacy policy each say today
    that Sill plays no sound, or list what the Mac sends without it: step 8 changes them with the
    release that carries sound.
15. **Base.** main is 150f781 (PR #20 moved the keyframe interval to HEVCEncoder.swift:168);
    remote-pacing is b4b315e, with its harness, and MessageReader still uncommitted.

**Confirmed as written.** ScreenCaptureKit filters sound per application: WWDC22 10155 says a
single-window filter captures all of the owning app's sound, even from windows not in the video,
and 10156 that audio is filtered only per application. `capturesAudio`, `sampleRate`, `channelCount` and
`excludesCurrentProcessAudio` date from macOS 13; 48 kHz stereo is the default, and an audio buffer
wraps an audio buffer list in that format (SCStream.h). The sound needs no permission beyond Screen
Recording; the process tap and `CATapMutedWhenTapped` need macOS 14.2 and their own.
AVAudioSourceNode's real-time block is unavailable from Swift (AVAudioSourceNode.h:48).
AVAudioPlayerNode reads `when` as a sample time on the player's timeline, a host time only without
one, and `nil` as right after the last buffer. `.mixWithOthers` with `.playback` interrupts no
other audio. AAC-ELD is documented from macOS 10.7 and iOS 4. In the code: the header's wall-clock
stamp (StreamMessage.swift:53), the pong's echoed and unread stamp, the fence's nonce compare
(SessionLink.swift:119), the tick's uncounted send, `inflight` counting every message but ticks
(pongs included), `noDelay` and the interactive-video service class, remote pacing's four
constants, and the hello as each session connection's first message.

**Sources** (developer.apple.com): SCStreamConfiguration `capturesAudio`, `sampleRate`,
`channelCount`, `excludesCurrentProcessAudio`; SCContentFilter and its initializers; "Capturing
screen content in macOS"; WWDC22 sessions 10155 and 10156; AVAudioSession
`setPreferredIOBufferDuration(_:)`, `ioBufferDuration`, `outputLatency`, `mixWithOthers`,
`InterruptionReason`; "Handling audio interruptions"; AVAudioPlayerNode ("Scheduling Playback
Time") and `scheduleBuffer(_:at:options:completionHandler:)`; AVAudioNode `lastRenderTime` and
`outputPresentationLatency`; `AVAudioEngineConfigurationChange`; `kAudioFormatOpus`;
`kAudioFormatMPEG4AAC_ELD`; developer forums thread 763362. The SDK headers of Xcode 27.0:
ScreenCaptureKit's SCStream.h and SCError.h, AVFAudio's AVAudioSourceNode.h, CoreAudio's
CATapDescription.h and AudioHardwareTapping.h.

---

## Refresh (2026-09-27)

Read against main at 643af6b and the three open pull requests that touch the same code, #37
(home-pairing at 7a6bf41), #38 (trackpad-gestures at 0c8d5a6, main merged in) and #39 (remote-away
at da250bc), and every other branch and worktree, the day's keychain-hardening, release-next and
spotlight-modifier-fix among them. Nothing was built or run. Changed in place:

1. **Noah's decision.** Now, not after v1 (Q13; the header, "Reading of it"); step 8 records it in
   BRIEF.md and CLAUDE.md. Every other open question takes its default.
2. **Line numbers** are 643af6b's throughout; the critique's own stay 150f781's.
3. **Kind 29, confirmed** (43 since 2026-10-14, the last section). 24 to 27 are on main (#31, #36)
   and 28 is #38's `gesture`; no ref, worktree or plan holds 29 or above. New: the checks that name the free kinds say 29 is `audio`
   and 30 unknown, and the mutants that renumber a kind onto 29 move to 250–254 (§3.1, H3, step 1).
4. **The send path on main's StreamServer** (§Decision, §4.6). Remote pacing's names and numbers:
   the sound counts in `pendingBytes` and so in the budget, the slack, the hold and the idle mark,
   and `paceRemote` sees only frames, so it is never dropped there; the idle mark, about a second of
   sound, does not hold back the keyframe on a link that carries the sound. `sendAudio` is a send
   of its own, as the tick and kind 26 have, sets `lastSentAt` on every client and never touches
   the keyframes' bookkeeping. H6 runs the pacing harness's own cases with sound; H11 greps for it.
5. **TLS at home (#37).** Every hello reaches `took` through the Door's gate and `serve`; a TLS
   client skips its tick while sound flows (one on the cable gets none); each packet costs a TLS
   record at home too; the CLI's parity baseline stays its plain door.
6. **Following the source** (§2, §4.7, §13). `active`'s didSet, where the pointer's geometry and
   the menus' target follow the source since #31 and #36, in place of select's defer: `active` is
   set only once the picture has started. The app as `menuTarget()` finds it (a staged window by
   its placement's pid); its `SCRunningApplication` by a bounded look, so `make` is async (§4.2,
   §4.5); `adopt` leaves a change inside a select to the didSet. The menus' and the gestures'
   handlers share nothing with the sound.
7. **The Sound button on every layout** (§7.6, Q10). The phone's arrangement (#30): row 1 as
   approved, Sound at the end of row 2 under Settings, Menus moving under Desktop while both show,
   the strip keeping a whole thumbnail at 320 pt and two from 375; the bars: after Desktop, Menus
   first where only one fits; a Sound switch in the panel's group for this device on every layout,
   the only one in a Slide Over. The tour (#35) needs no step, and its lit areas never take the
   button in. `phone-portrait` and `tour` gain cases (H3); S1 photographs every layout; P8 checks
   the phone and a Slide Over.
8. **Project-file IDs** (§7.1). The critique's A401–A403 went to the tour (A401, A402); A501 is the
   phone's layout, A601 home pairing's, A701 the gestures', A801 away's. The sound takes AA01–AA03.
9. **Test rules** (§4.11, §7.4, §11, §13). Every test host on `SILL_TEST_LOOPBACK` and
   `SILL_TEST_SOFTWARE_ENCODER` (main's since #31); `Scripts/encoder-check/no-device.sh` before
   any run that could meet Noah's stream; the simulator's engine in manual rendering
   (`-SillSoundSink manual`), so no output device opens and nothing reaches a speaker, with the
   player at volume 0 besides; a private simulator, "Sill audio", screenshots only; nothing
   installed on Noah's devices; 25 GB free and DerivedData in the session's scratch folder.
10. **Away from home (#39).** `applyingAway` passes Send Audio on as `applying` does (§4.1);
    `audioNote` is the Mac's, beside each connection's `away` and `link` (§3.4); the link report
    counts the frames withheld (never the sound) and the sound's bytes in what the link carried
    (§Decision, §10);
    the move home is a hand-over, with home's jitter bounds from then (§7.2, rules 2 and 7); Q3
    notes the away quality.
11. **A move's first packets** (§7.2). The probe's messages are handled at the hand-over and
    stamped then; a duplicate is now dropped before it counts anywhere, so a move never raises the
    need (a gap the critique left; H3 gains the case and a mutant).
12. **Compatibility** (§3.5, §3.6, P15). The older host is Sill for Mac 0.3.1, the public release;
    a device build from before #37 reaches no TLS home door at all; if the sound ships in the first
    public builds, its wire joins the compatibility floor.
13. **Public copy** (step 8): in the words public copy uses for Apple's names, "sound from your
    Mac".

Left as they were: the codec and its numbers, the time stamps, the playout's rules and constants
(but for rules 2 and 7 above), the host's sources (but for the app's lookup), packetizer, encoder
and pipeline, the costs (but for TLS), and the P-list (but for P8 and P15).

---

## Results: the wire, the host and Sill.app (2026-09-27)

Steps 1 to 5 of §12, one commit each, on branch `audio` (from main at 643af6b with the plan merged
in; main at da43f6b, PR #38 the trackpad gestures, merged in at 2b114e1):
- 91ce847: Protocol: kind 29, the Mac's sound (renumbered 43 on 2026-10-14).
- 6d1695b: Host: the sound's blocks and stamps.
- 5d0ef5c: Host and device: the AAC-ELD encoder and decoder.
- 4001e8e: Host: Send Audio, the sound's stream and its send path.
- 5dc5a2e: Sill.app: Send Audio.

After them: main's merge (2b114e1), a source's start failure in one line (bdb5775), these docs
(88026b3), and the sound in a device's stats line (f7303b7, §4.10's ", sound 42 ms behind, 3
late", the late packets summed since the line before).

Steps 6 and 7 (the device's playout model, its output, the Sound button and the panel's rows) come
next. Until they land, no device plays the sound: no device's hello lists a codec, so no host sends
kind 29 (the sound's kind then; 43 since 2026-10-14, the last section). Step 8's docs are done as
far as these steps go: BRIEF.md and CLAUDE.md record Noah's decision, and CLAUDE.md, DEVELOPMENT.md, Tests/checks/README.md and `ci.yml` cover the new files.
The README, the App Store text and the privacy policy wait for the release that carries the sound.

**Where the build departs from the plan, and why:**
1. **The away cap is 1,500 messages (15 s), not 300.** 15 s is the drain backstop, `remoteDeadAfter`.
   In the harness (H6), a 4 Mbit/s link with 1.5 MB keyframes had remote pacing holding the picture
   5–7 s behind: the keyframe, the 512 KB hold and the budget. The 300-message cap skipped 945 of
   4,479 packets and left 19 seq gaps. With the new cap nothing is skipped: the sound waits with the
   picture, and a device that has really stopped taking is dropped by the drain backstop first. At
   8 Mbit/s the picture ran 2.8–3.2 s behind, and 10 s behind in the dip. Home keeps 100 (1 s).
2. **"2 s after the dip the packets' age is back"** is judged as "back in the same second as the
   frames'". Remote pacing drains its own queue first: the picture took 6 s after the dip ended,
   and the sound came back in the same second.
3. **"Every packet's age at most the frames' + 20 ms"** also allows the sound's own time before it
   goes out. That is its buffer and the codec's priming: 10–17 ms here. A frame stamped at
   encode-out has no such time. In the harness the gap never passed 20 ms on top of it.
4. **SILL_TEST_AUDIO_PAUSE applies to every tone.** After H8's source change the second tone pauses
   too, so there are four gaps, not two.
5. **The encoder takes 48 kHz stereo only.** Another rate or channel count is refused with one line
   and the note, not resampled as the plan's "any rate" would. ScreenCaptureKit delivers what it is
   asked for (48 kHz stereo is its default, and set explicitly), and P2's first-buffer line records
   what it actually sends. Mono and integer samples are converted (`PCMLayout`).
6. **A synthetic host never captures a real window's sound.** A window picked on a test host plays
   no sound. Only its Desktop, the test pattern, has one: the test tone.
7. **The log lines.** A source's line prints as it starts, before its first buffer and the encoder's
   line. A failure then says so after it. The Desktop's line reads "(every app but Sill)" in the CLI
   too: `excludesCurrentProcessAudio` leaves the host's own sound out there.
8. **`AudioDecoder` knows nothing of the wire.** It takes the packet size and the cookie, and gives
   a buffer per channel. With a cookie, AudioToolbox's ELD decoder reads the frame length from it;
   without one, from the format. Dropping either alone was an equivalent mutant.
9. **H12 is not met.** With sound the harness host's CPU was 4.33 % of a core against 1.25 % without:
   +3.1 points, measured as CPU time over 30 s of steady state, twice each. `ps`'s average said
   +2.1 in the gate run. The plan allows 1.5. Where the time goes:
   - AAC-ELD itself: about 1 point on the test tone (82–101 µs a packet, measured in memory; 53 µs
     on a busy signal, 63 on a music-like one).
   - Each packet's own send: about 1 point. On loopback, `sendmsg` also delivers to the reader.
   - The rest: the tone's generation (which the real host does not have) and the queues.

   Codec quality Low (`kAudioConverterCodecQuality`, 32 against the default 64) would save about
   0.6 points (28–33 µs a packet), at 3–9 dB less SNR on tonal sound: 31.9 → 22.8 dB on the tone,
   19.8 → 17.1 on the music-like signal, 11.1 → 10.7 on the busy one. Not taken: the sound's quality
   against 0.6 % of one core of a Mac. Noah's call (Q16 below). The real host adds
   ScreenCaptureKit's own sound stream on top (P13).

**Verified (2026-09-27, 17:24–19:05)** (no ScreenCaptureKit audio against any app, no sound made, no
device; test hosts on 127.0.0.1 and the software encoder, `no-device.sh` before each):
- **H0.** Redone on this Mac (macOS 27.0, Xcode 27.0):
  - ELD 480 and 512 have 240 and 256 frames of priming, the same after `AudioConverterReset`.
  - End to end with 480-frame chunks, 15.0 and 25.3 ms.
  - A late join: the first packet −4.6 to −6.3 dB, the second about −42, the third about −65, the
    fourth exact.
  - Kind 29 (the sound's kind then; 43 since 2026-10-14, the last section) was still free on every
    ref and worktree, and AA01–AA03 in every project file (A901 went to `spotlight-modifier-fix`).
- **H1.** `swift build -c release` of each commit's state: only the CaptureProbe warning. On the
  merge, iOS Debug and Release for the simulator and Debug for a generic device all build, with only
  the known `StreamClient` capture warning. `AudioDecoder.swift` is not yet in the project.
- **H3.**
  - `audio-packetizer`: 89 checks and 27 of 27 mutants.
  - `audio-codec` (H4): 21 checks and 9 of 9. The clicks landed 0 frames from their second, at 480
    and 512 frames a packet and after gaps of 50 ms and 0.5 s. A segment's first packet was within
    −28 dB of the tone (both ends reset). A busy signal ran at 130.2 kbps. Nothing but AudioToolbox
    is linked.
  - `compatibility`: 130 checks and 31 of 31 (the sound's 12 mutants among them).
  - `protocol`: 218 + 8 and 30 of 30 (the sound's 10). It covers the plan's example bytes, every
    malformed payload, and 2,000 random and damaged payloads that never trap.
  - `menus`: 309 and 43 of 43. `pointer-control`: 157 and 33 of 33, with the renumbering mutants
    on 250–254.
  - The playout, `phone-portrait` and `tour` cases belong to the device's steps.
- **H5, H6, H8** in the harness (`Scripts/audio/run.sh`, on the merged tree; every gate but H12
  passed):
  - At home: 100.02 packets a second, no seq gap, 60 of 60 clicks within 1 ms (0.0–0.3 ms). The
    picture with and without sound: net.sent 59.5 a second both, net.dropped 0 both, frame age
    p50/p95 0.1/0.2 against 0.2/0.3 ms.
  - 1024-frame chunks: 93.84 a second, 30 of 30 clicks.
  - Pauses and a source change on two devices:
    - epochs 1 and 2, each format before its epoch's first packet;
    - 6 and 5 segment starts (the second device joined a second late);
    - no seq gap, every click within 1 ms, nothing more than 40 ms after its stamp;
    - `aud.gap` 4.
  - Away (TLS) through 8 Mbit/s and 70 ms with 1.5 MB keyframes: 22 frames dropped and no packet
    skipped. The packets' p95/max age was 2,981/3,220 ms against the frames' 3,056/3,203.
  - The same at 4 Mbit/s: 12 dropped and no packet skipped, 6,465/6,921 against 6,697/6,908.
  - In the dip to 0.5 Mbit/s: the packets' per-second maxima were 13–20 ms over the frames' all the
    way to 9.8 s behind. Both were back at 38 s (the dip ended at 32).
  - Through `sillrelay.py` at 2 Mbit/s and +150 ms: no eviction, no packet skipped.
  - The pacing harness's own gate cases with sound (`Scripts/pacing/run.sh --sound`): the same build
    without and with it, every gate passed, fps and drops as without:

    | Case | fps without / with | Drops a minute without / with |
    |---|---|---|
    | real24 | 59.3 / 59.3 | 0 / 0 |
    | kf25m32 | 60.1 / 60.1 | 0 / 0 |
    | restartkf | 60.1 / 60.1 | 0 / 0 |
    | stillend, three runs each | 5.5–6.3 / 6.2–6.8 | 17.6–18.8 / 17.6 |

    In restartkf the keyframe asked for at the idle mark was not held back (0 waitKey after the
    first keyframe). stillend is a stream far bigger than its 16 Mbit/s link: there the median of
    each second's slowest pong was 102–700 ms with sound against 75–86 without, over three runs each.
    The pong waits behind what the link is still taking, and with sound flowing the queue is empty
    less often. Its still spells ended with the last frame shown, 3 of 3, within 2.2 s either way.
- **H7.** A synthetic SillHost started without `--audio`; `sillclient.py --audio
  --set=sendAudio=1@3 --set=sendAudio=0@8 --expect=sendAudio=0`:
  - both answers carried the change;
  - the first packet came 23 ms after the first answer, and the last before the second answer;
  - "Settings from sillclient: send audio off → on" and "… on → off", then "Audio stopped: Send
    Audio is off.";
  - one "Streaming" line: the picture never restarted.
- **H9.** Main's `sillclient.py` against an `--audio` host: no kind 29 (the sound's kind then; 43
  since 2026-10-14, the last section) in its `kinds=`, and the sound never started (no device played
  it). This branch's client, playing sound, against main's host: `audio=-` in its settings, and no
  kind 29. Main's StreamProtocol (da43f6b) read everything:
  - a kind 29 header, as unknown with its length (skipped whole);
  - this host's kind 16 with `sendAudio` and `audioNote`;
  - a hello with codecs;
  - stats with the sound's fields;
  - a Send Audio change (read as an empty change).
- **H2.** Main's SillHost (da43f6b) against this branch's, both `--synthetic` on loopback and the
  software encoder, digits masked and sorted, twice each:
  - idle 35 s, with and without `--direct-wireless`;
  - a client picking the Desktop;
  - a client whose hello lists "aac-eld".

  8 of the 12 pairs are identical line for line. In the other 4, the same lines appear on both
  sides, and only the number of once-a-second stats lines around the run's end differs (one or two
  more on either side, from when the host was stopped). There is no `Audio` line, no `aud.` key, and
  no kind 29 (the sound's kind then; 43 since 2026-10-14) in any client's `kinds=`.
- **H10.** The bare app's previews from main's build and this branch's, rendered from the same
  path (the General pane shows it): only menu.txt (Send Audio in every sample's menu, the new
  `sound` sample), the Streaming and Permissions panes, and the new `card-sound` differ.
- **H11:**
  - no microphone, process tap, `updateConfiguration` or `assumeIsolated` in the new host files;
  - no `UIBackgroundModes`;
  - `standard` has `sendAudio: false`;
  - the sound's send path calls `connection.send` directly and touches neither `inflight` nor the
    keyframes' bookkeeping;
  - no AVFoundation or CoreMedia import in the encoder, packetizer, pipeline, tone or synthetic
    source.

**Open question added:**

16. **The encoder's CPU.** Default: **codec quality Medium** (AudioToolbox's default), about 1 point
    of a core on a tonal signal. The alternative is Low: 0.6 points less, 3–9 dB less SNR on tonal
    sound. **Kept for the beta (2026-10-20)**, H12 unmet (+3.9 to +4.4 points of a core in the
    harness, the gate 1.5) and accepted while Send Audio was off by default (on in Sill.app since 2026-10-27, so P13 measures the
    default); Sill.app's real cost
    (P13) is one of the beta's exit criteria. Two levers if Noah wants them: Low, and two packets a
    message (about half the per-message cost, for 10.7 ms more; the wire already carries 1 to 255).

## Merged with main at 985a733 (2026-10-13)

One merge commit, never a rebase: PRs #37 (pairing at home), #39 (away from home), #44 to #49 (the
iPhone Duo with the iOS 27.1 SDK and the 0.5.1 release among them) and #56. Where they meet the
sound, beyond §12's bullets:
- **§4.6, the sound's bytes.** Since #39 every client's `pendingBytes` and `takenThisSecond` count
  every message, home or away, because each device's `LinkJudge` reads them. The sound's send path
  now counts there too, at home as well as away (it was `pendingBytes` away only): the judge's
  carried rate includes the sound's ~150 kbps, and its stalled rule sees sound waiting. Nothing at
  home is paced on `pendingBytes`, and `paceRemote` still drops only frames. The pacing harness's
  `--sound` cases and link verdicts are to be run again on the merge.
- **§7.2, rule 2.** The move home (#39's `finishMove`, `.fromRemote`) gives the playout home's jitter
  bounds (`AudioOutput.setAway(false)`) and resets nothing (rule 7).
- **§7.6.** The Sound button and switch stay through a move's hand-over until the new connection's
  first kind 16 (`soundAcrossMove`): the settings ledger resets at every hand-over (from AWDL, to
  the cable or Wi-Fi, and #39's move home). In the iPhone Duo's book pose the right group is sized
  for Menus and four more buttons (`BarMetrics.clearing`), so Sound shows there only while the Mac's
  menus do not; otherwise the Settings panel's switch is the way to it. (Since the review, dd9e6fc:
  Menus is counted whether or not it shows, so in the book pose Sound is the panel's switch alone.)
- The sound harness (`Scripts/audio`) compiles the host files `Door` brought (Scripts/pacing's list)
  and serves as #37's `serve(_:route:hello:)`, the device's hello read in the receive loop.

## Results: the device (2026-10-13)

Steps 6 and 7 of §12 were written on 2026-09-27 and stopped there (9288aa6, WIP: "the review and
finalize steps never ran"); main at 985a733 merged in on 2026-10-13 (cfc760a), then the move home's
bounds and the hand-over's button (a4b1d42). This is their review, the fixes and the gates:
- 6878c11: iOS: the playout model.
- aefe477: iOS: the Mac's sound.
- 5f7b1ac: iOS: the Sound button and the panel's Send Audio row.
- 9288aa6: the sound harness's device runs the playout model on real arrivals.

**The review** (2026-10-13; two auditors against this plan, every finding checked here before it
was fixed or left), one commit per theme:
- 5126215: **the engine's configuration change** was never observed (§7.4): an output at another rate
  (AirPods, Bluetooth's call profile, another app changing the session's rate) stops and
  uninitializes the engine while `engine` stayed set and packets kept the idle stop away, so the
  sound stayed silent until a mute and unmute. Now the change stops it on `sill.audio` (never in the
  handler) and the next packet builds one in the output's new format. **Nothing decoded while
  silent** (§7.5): only mute muted the model, so the background decoded every packet into the
  model's waiting list, and back in front they were placed late and reported to the Mac as late;
  now muted, in the background or with the session refused during a call, the model is muted. A
  start's `.playback` reset threw away its discards (their samples kept until the next stop);
  unmuting now tries a session refused during a call again (the person's tap is the resume signal);
  the DEBUG click finder no longer kept every stopped engine alive (a closure on the engine held the
  engine), and is set only in manual rendering.
- fca4c80: **the fades** (§7.4): a mute turned the player to volume 0 and stopped the engine 20 ms
  later; the background and a session's end stopped it at once, a cut. Measured in manual rendering
  (no output device): the main mixer ramps a change of the player's volume linearly over 1,200 of its
  frames, 25 ms at 48 kHz, whatever the render's size (240 or 1,024 frames), so the stop at 20 ms cut
  the sound at a fifth of its level. The fade is that ramp, and the engine stops 50 ms after it
  starts, on mute, in the background and at a session's end.
- 46cc7e4: **the console's jump line** (§7.8): "audio: jump -870 ms (off by over 40 ms)", "… (clock
  step)", "… (ahead of the picture)", "… (route)": the model keeps why a jump was owed while it
  counts, and the next placement by time measures it. The check holds the clock steps to it.
- 8a7dc30: **a remote session by address** started with away's cover (rule 2); the Mac's AwayPolicy
  counts it as home, and now so does the device.
- dd9e6fc: **Sound counts Menus whether or not it shows** (§7.6): the bars counted Menus only while
  the Mac's menus showed, so where only one of them fits (an iPhone SE sideways, iPad windows under
  532 pt upright) Sound showed until the menus' top level came and then went. In the book pose the
  buttons past the fold hold Menus and four more: Sound is the panel's switch alone there.
- 25767ef and 720d21e: the checks and the harness: a move home as a hand-over (both connections
  carrying the stream, away on the old one, home on the new); two whole thumbnails from 375 pt in
  phone-portrait's grid; the random runs' summary line, which passed whenever any run happened;
  audiocheck exits 3 when it never reached the host (it printed a summary of zeros and passed), and
  run.sh's header names H12's known failure.
- 8bbbe52 (found by S2): the DEBUG click finder kept the last engine's timeline, so no click was
  found after a mute and unmute; it starts afresh with each engine.

Left as they are: the tail's timer hands the tail over at `max(now, deadline)`, early if a fresh
reading moved its deadline later (by microseconds, while the output's and the host's clocks agree;
an early tail only costs a fade out and in); the DEBUG click finder copies TestTone's click (2 kHz,
4 ms, −6 dBFS, Hann), which iOS cannot import from SillHostCore; `-SillSoundSwitchAt` calls
`setSoundMuted` as the switch's binding does, without the Toggle; no pure case holds
`MacMenuButton.fits`'s thresholds (666, 640 and 532 pt), which live in a SwiftUI file.

**Where the build departs from the plan, and why:**
1. **Rule 10 holds only a packet's last 5 ms** (its tail), not the whole packet: held whole, a packet
   arriving at the window's largest excess raced its predecessor's deadline, and a link sitting there
   faded every packet out and in. The rest of the packet goes to the player at once.
2. **The output latency is max(the session's, the player's presentation latency)**, not their sum:
   the player's includes the output's own (AVAudioNode.h), so the sum counted the device twice.
3. **A packet is stamped when the playout takes it on `sill.audio`**, not on the network queue as
   frames are (§7.2's Queue): what the packet in hand waits for is the next packet reaching the
   playout, so the hop between the queues is part of what the cover must cover.
4. **A fourth project file**, StreamClient+Audio.swift (AA04/FA04).
5. **Harness arguments beyond §7.8:** `-SillSoundToggle`, `-SillSoundSwitchAt`, `-SillSettingsScroll
   sound` and the settings case `soundoff`.
6. **The fade before a stop is the mixer's 25 ms ramp**, not 5 ms: the player node offers nothing
   finer without a render block of Sill's own (§13).
7. **A configuration change stops the engine and the next packet builds one**, rather than
   reconnecting the mixer in place: fewer lines, the same new format and latencies, one placement by
   time.
8. **Sound counts Menus always, and the book pose shows it in the panel alone** (dd9e6fc; the merge's
   §7.6 note said "only while the Mac's menus do not").
9. **The simulator never opens an output**, in every build: manual rendering is the simulator's
   default, and `-SillSoundSink device` (DEBUG) opens it for a person at the simulator.
10. **S2 and S3 ran against `SillHost --synthetic --audio`** on loopback and the software encoder
    (SILL_TEST_LOOPBACK, SILL_TEST_SOFTWARE_ENCODER, SILL_TEST_NO_ROUTER), not the harness, whose
    window list and kind 16 are zero-filled stand-ins a device cannot decode (no Sound button, and a
    move's probe cancels on such a list). The software encoder answers §11's reason for the
    harness-only rule: the hardware encoder is never touched.

**Verified (2026-10-13 and 14)** (no sound captured or made, no device; every host on 127.0.0.1 and
the software encoder, `no-device.sh` before and after each run):
- **H1.** `swift build -c release` from `git archive` of HEAD, only the CaptureProbe warning; the
  iOS app from a scratch copy with the iOS 27.1 SDK's names stubbed (this Mac has Xcode 27.0, and
  DuoPostureReader alone needs 27.1): Debug and Release for the generic simulator and Debug for a
  generic device, `CODE_SIGNING_ALLOWED=NO`, only the known `StreamClient` capture warning
  (StreamClient.swift:3461). A build with Xcode 27.1 (CI's) is owed.
- **H3** (the device's): `audio-playout` 214 checks (205 before the review), `phone-portrait` 169,
  `tour` 51,842, `ledger`, `duo` 252,557; every mutant pattern still applies once (mutants not run
  here).
- **H5–H8** (`Scripts/audio/run.sh`, the merged tree): every gate but H12. At home 100.03 packets a
  second, no seq gap, 60 of 60 clicks within 1 ms, the playout model on the arrivals nothing late
  after 2 s and no jump after 3 s, the picture's net.sent, drops and frame age as without sound. (A
  first run read 103.29 a second: the encoder's first creation took 1.9 s, and the tone's catch-up
  sent two seconds at once; a run straight after, 100.03.) 1024-frame chunks 93.85 a second; pauses
  and a source change on two devices (each epoch's format first, 6 and 5 segment starts, every click
  within 1 ms, the model's cover after 3 s 20 ms); away through 8 and 4 Mbit/s with 1.5 MB keyframes
  (frames dropped, the sound never, the packets' p95/max within the frames' + 20 ms); the dip (late
  with the picture, back in the same second, 38 s); the relay at 2 Mbit/s and +150 ms (no eviction).
- **H12, still failing** (open question 16): the harness host's CPU time over 30 s of steady state,
  5.73 and 6.17 % of a core with sound against 1.83 and 1.73 without, +3.9 to +4.4 points, a point
  over 2b114e1's +3.1; what the extra point is was not isolated.
- **H6 with sound on the merge** (`Scripts/pacing/run.sh --sound`, the same build without and with
  sound): real24 59.3/59.3 fps, kf25m32 60.0/60.1, restartkf 60.1/60.0, stillend 6.0/5.7 (17.6 drops
  a minute both, 3 of 3 still spells ending with the last frame within 2.2 s; each second's slowest
  pong 544 ms at the median against 80, as on 2b114e1), all passing; over8's "≥ its base run's fps"
  read 4.8 against 4.9: the sound's 150 kbps is 1.9 % of the 8 Mbit/s link that case overfills, with
  17.6 drops a minute and 4.6 sent a second both. The link's verdicts with sound: linkdead stalled
  within 8 s, linkdown behind within 3 s and never stalled, linkrestart behind and never fine through
  its restarts, linkstill and real24 never behind, over8 behind with a carried rate of 8.45 Mbit/s
  (within 20 % of 8) and Low suggested. Without sound, main's StreamServer against the merged one
  (`Scripts/pacing/run.sh`): every gate passed.
- **H2** (main's SillHost at 985a733 against HEAD's, both from `git archive`): idle 35 s, picking the
  Desktop, and a hello that lists aac-eld, with and without `--direct-wireless`: 4 of 6 identical,
  masked and sorted; the other two only in when the host was stopped (one more 30 s idle line) and
  one stats second with an `enc.mailboxDrop` (the software encoder beside the S1 photos). No Audio
  line, no `aud.` key, no kind 29 (the sound's kind then; 43 since 2026-10-14).
- **H10** (the bare SillMenuBar's previews from one path, 985a733's and HEAD's): only menu.txt, the
  Streaming and Permissions panes and the new `card-sound` and `card-remote-sound` differ.
- **H11** (the device's): no `UIBackgroundModes`; no render block or source node in iOSClient;
  `SillSoundSink` and `SillSoundVolume` read only under `#if DEBUG`.
- **S2** (the normal app on a private iPad Pro 13" simulator, "Sill audio", iOS 27.0, with
  `-SillSoundSink manual -SillSoundVolume 0`): the format and engine lines; "late 0" every second;
  every click heard within 0.2 ms of where it was placed, and within 2 ms of its due time once rule
  11 had closed a change of the cover (its fall from the 40 ms start, a rise as the app went to the
  background), 2 ms a second as designed; the Sound button
  (`-SillSoundToggle`): "engine off (muted)", then on again with one join and no jump (nothing played
  to jump from), the clicks found again (after 8bbbe52); the panel's switch the same; in the
  background (Settings brought to the front) "engine off (in the background)", and back in front a
  new engine, one join and "late 0"; a second client's `--set=sendAudio=0`: "Audio stopped: Send
  Audio is off." on the host, the Sound button gone from the portrait window bar (the strip one
  thumbnail wider), and "idle, engine off" 10 s later.
- **S3** (`-SillMoveTest 1`): the move to the network fenced and handed over (the host's second
  "Client connected", the first leaving 0.5 s later), one duplicate counted and dropped, no join, no
  jump, late 0.
- **S1** (the mock on the same simulator; 1000x710, 710x1000, 710x500, the phone's arrangement at
  440x956, 402x874, 375x667, 320x548 and 500x710, the compact halves at 500x710 and a 320x700 Slide
  Over, the iPhone Duo's 951x669, 669x951, 466x678 and 678x466 and the book pose (951x669,
  `-SillHinge half`); `-SillSound on` and `muted`, with VS Code's menus and with `-SillMacMenu
  none`; the panel's `sound` case at its end and `soundnote` at the Send Audio row; at the default
  and xxLarge text; 273 photos, and 90 of main's build at 985a733 from the same stub): every photo
  without the sound pixel for pixel main's, 90 of 90 (two retaken: a first shot of main's own build
  had caught a dim mid-launch, another the scroll indicator's flash, and the retakes of both builds
  are identical). The Sound button shows in every bar that holds it, after Desktop, the strip one
  button narrower, on the phone at row 2's end with Menus beside it; it never shows in the book pose,
  the compact halves at 500 pt, the Slide Over or the Duo's cover sideways (594 pt beside its
  camera's strip, under the compact bar's 640), whose bars are pixel for pixel main's, with Menus
  where it showed. The Send Audio row after the closing footnote, with its note in orange; the Sound
  switch first in the This iPad group, the Slide Over's only Sound control. The photos are in
  /tmp/sill-audio-s1 (not kept).

**The mutants (2026-10-14, on 1b7d6b0):** every check whose compiled files differ between main and
this branch, 31 checks and 925 mutants, every one caught: `audio-playout` 36, `audio-packetizer` 27,
`audio-codec` 9, `compatibility` 31, `protocol` 33, `phone-portrait` 35, `tour` 72, `menus` 43,
`pointer-control` 33, `away-wire` 9, `ledger` 12; and, for StreamProtocol's changed files, `away-copy`
17, `away-quality` 16, `link-judge` 26, `key-strokes` 72, `menu-state` 29, `update-policy` 18,
`goodbye` 18, `device-gate` 14, `addresses` 15, `ask-limits` 20, `cable-link` 20, `door-policy` 58,
`home-model` 21, `home-records` 21, `home-txt` 24, `pairing-address` 35, `pointer-watch` 40,
`remote-rules` 72, `fence` 32, `message-reader` 17. `ledger` had no mutants (its old ones were whole
copies of an older ledger): 1b7d6b0 gives it twelve one-line ones, the sound's seventh field among
them, and CI's mutants matrix lists it. Then `Tests/checks/run-all.sh`, all 43.

Not done here: the iOS build with Xcode 27.1 and Noah's P1–P16.

## The review (2026-10-14)

Three lenses over `git diff origin/main...HEAD` (the sync model; the host's threads; the device's
session, lifecycle and windows), each finding checked by an adversarial verifier and read again here
before it was fixed: seven confirmed, none refuted, one commit each.
- e6bc0a0 (sync): **a packet past the hand's deadline followed the hand.** The deadline's timer and
  the packets share `sill.audio`, and AudioOutput never ticks before a packet, so a packet taken just
  after the deadline (the queue busy) sent the hand's tail out under the IO buffer + 2 ms before its
  render, unfaded: an underrun with a click. `place` gives the deadline its turn first, and the
  packet is placed by time with rule 6's test. `audio-playout`'s new case (a packet 4 ms past the
  deadline, no tick) fails without it (M37).
- 81d43fe (sync): **the wait behind an engine start or stop counted as the link's jitter.** `receive`
  starts the engine on `sill.audio` and took each packet's time after it, so the cover rose by the
  block's length for 10 s after each unmute, return or idle restart, then a jump dropped packets; the
  deferred stop did the same. Rule 6 exempts the engine starting. A packet the network queue handed
  over before `sill.audio` last finished starting or stopping an engine gives the model when it came
  (`packet`'s `arrival:`), for the floor and the cover; the late test and the placement keep `now`,
  and departure 3 holds for every other packet. A by-hand case fails without it (M38).
- 1de43aa (host): **the source's callbacks were cleared under it.** `stopSource` and a failed start
  set `onPCM` and `onStopped` to nil on the main actor while the source reads them on `sill.audio`
  and ScreenCaptureKit's delegate queue: a race on a closure that property alone owns. They stay; the
  generation makes a late call inert, and a failed start goes through `stopSource`.
- adccdeb (host): **AAC-ELD's failure was said once.** The next source's start wrote a status with no
  problem and returned, and nothing said it again; `encoderGone` keeps the words for every start. A
  scratch build of AudioPipeline with a throwing encoder: Send Audio off and on showed no problem
  before, the encoder's after.
- 2b3c5dc (device): **one window's stop deactivated the session under another's engine.** Each
  window has its own StreamClient, output and engine on the app's one session, and on iOS 26 and
  later deactivating stops running I/O (AVAudioSession.h; the comment said it failed as busy), so the
  other window went silent with nothing to notice it. `SharedSession` counts the engines on the
  device under a lock held across the session's calls; the last one lets it go.
- 0fa7ab7 (device): **headphones out was ignored without an engine.** A configuration change
  handled first had let the engine go, and the next packet started one on the speaker. While the
  sound plays, the output mutes itself on its queue at once (stopping with the fade), then tells the
  client, which keeps the mute and says so.
- 3760b01 (device): **a window in the background was heard.** Only the app's notifications stopped
  the sound, so a second window minimized or swiped away kept playing. ContentView hands its scene's
  phase to the output (`setSceneForeground`; inactive counts as on screen, as a headless simulator
  reads it), which plays only with the app and the scene both in the foreground.

Rerun: `swift build -c release`, no warning; `Scripts/audio/build.sh`, both binaries (not run: the
send path did not change); `audio-playout` 218 checks and 38 of 38 mutants; the iOS app from the
scratch copy (Debug for the generic simulator, and ad hoc signed), only the known warning; S2 again on
a private iPad Pro 13" simulator (iOS 27.0, deleted after) against `SillHost --synthetic --audio` on
loopback and the software encoder, rendering offline at volume 0, `no-device.sh` before and after:
every click within 0.2 ms of its place after the first second, mute and unmute (the cover unchanged
by the new engine's start), the background and back (one "engine off (in the background)", a new
engine in front, clicks again); then `Tests/checks/run-all.sh`, all 43.

Left open: in the background packets still count for the cover (§7.5), and the simulator's
throttled background app raised it to 150 ms, kept 10 s past the return (the first S2 saw it too); a
resumed app's backlog would do the same. Leaving the background's packets out of the cover changes
§7.5, for Noah. In this S2 the host made its first AAC-ELD encoder 3.3 s after the tone's first chunk
(beside the catalog's installed-apps scan, the Mac loaded by the mutants), the chunks waiting on
`sill.audio` behind it, so the session's first second came as a burst of old stamps: 205 late and two
jumps, then steady. A real capture's buffers would wait the same; making the encoder off `sill.audio`
is not done.

## Kind 43 (2026-10-14)

A review of PR #94 found the sound's kind 29 taken: PR #66 (Sill Viewer, a Mac controlling another
Mac; #72 and #73 build on it) numbers 29 `sideStreams`, 30 `sideParameterSets`, 31 `sideFrame`, 32
`clipboard`, 33 its own `audio`, and 34 to 42 (`fileChunk`, `fileDrop`, `dragOffer`, `fileRequest`,
`liveDrag`, `dockMenu`, `pickDisplay`, `takenBack`, `rebuildDesk`), and #78 (the clipboard) takes 32
and keeps 29 to 31 free for #66. Read from main and from StreamMessage.swift at the head of every
open pull request on 2026-10-14 (21, #100 the newest, this one among them; #89's Android client numbers nothing
above 28): the highest kind any of them uses is 42 (#66, #72, #73), #78's is 32, and the rest stop
at 28, as main does. So the sound moved to 43, the next number nobody holds. Kind numbers are never reused, and a gap is
harmless: 29 to 42 read as unknown on this branch, as 29 and up do on main, and are skipped whole.

What changed, in one commit: `case audio = 43` in StreamMessage.swift (its comment places it after
#66's 29–42); every comment and doc string that named kind 29 for the sound (Audio.swift,
Compatibility.swift, HostSettings.swift, Viewport.swift, the host's AudioPipeline, HostConfig,
StreamCoordinator and StreamServer, the device's AudioOutput, AudioPlayout, StreamClient and
StreamClient+Audio, Scripts/audio/run.sh and Scripts/audiocheck.swift); the scripts that read the
number themselves (`sillclient.py`'s kinds table, its first-kinds filter and its parser;
Scripts/pacing/device.py's parser); the kind checks (`compatibility`: 43 is audio, 29, 42 and 44
are not this build's; `protocol` and `menus`: 29 and 44 read as unknown, 43 as audio;
`pointer-control`: 43 is audio and every kind from 29 to 42 and 44 to 254 is unknown); the mutants
that renumbered the sound now start from 43 (`compatibility`'s "kind 43 as 253", `protocol`'s "kind
43 as 254"; every renumbering mutant still lands on 250 to 254, which no plan takes); this plan
(§3.1, the tables, the gates and Q12), CLAUDE.md, docs/DEVELOPMENT.md and Tests/checks/README.md.
Nothing else on the wire moved: the payloads, the hello's `audio`, `sendAudio`, `audioNote` and the
stats are as they were. Results above that record a step run before this one keep 29 and say so.

Verified: `Tests/checks/run-all.sh` for the four kind checks, `compatibility` 131, `protocol` all
pass (220 and crosscheck.py's 8), `menus` 309, `pointer-control` 157; their mutants, `compatibility`
31 of 31, `protocol` 33 of 33, `menus` 43 of 43, `pointer-control` 33 of 33, every one caught; live,
`SillHost --synthetic --audio` on loopback (the software encoder, no router) with
`sillclient.py --audio --set=sendAudio=1`: 584 kind 43 messages, one format, epoch 1, no seq gap;
`Scripts/encoder-check/no-device.sh` passing before and after.

## Merged with main at 5c323e6 (2026-10-18)

One merge commit, never a rebase: PRs #74 (the Settings window's height), #75 (window frames put
back, issue #57), #77 (the reconnect after sleep), #78 (the clipboard), #79 (Larger Picture), #80
(the hardware keyboard), #85 (Homebrew) and #98 (Tailscale without a service name). Where they meet
the sound:
- **§3.1, the kinds.** #78's clipboard is kind 32, beside the sound's 43; 29 to 31 and 33 to 42 stay
  free (PR #66's). The kind checks now say 32 is the clipboard: `pointer-control`, 29 to 31, 33 to 42
  and 44 to 254 unknown; `protocol` and `clipboard`, 29, 30, 31 and 33 unknown; `compatibility`, 29,
  42 and 44 not this build's. The clipboard's own mutants renumber its kind onto 30, 31 and 33,
  which move if #66 lands (Tests/checks/README.md).
- **§4.1, the settings.** `sendAudio` sits beside #78's `shareClipboard` in HostConfig (its
  `standard`, its change line), and the CLI's `--audio` beside `--no-clipboard`.
- **§4.7, the source.** #75 keeps a regular-mode window streaming through three of the catalog's
  looks while it is off the list (one that was full screen when last listed, or that Sill fitted),
  `active` unchanged. The sound found a regular-mode window's app only through the catalog, so a
  follow in those seconds (a device that plays sound joining or leaving, Send Audio turned on or
  off) stopped it ("the streamed window's app is not known"), and nothing followed again once the
  window was listed again. `select` now keeps the picked window's app (`streamedPID`), and
  `audioKey` falls back to it for that window: the same `.app` key, so the pipeline keeps the
  running stream (`AudioSourceRule`'s keep).
- **§7.6.** Larger Picture (#79) has no thumbnails' row while a window streams, so the Sound button
  joins row 1 before Settings, in the landscape bar's order: Apps, Menus, Aa, Keyboard, Desktop,
  Sound, Settings (`PhonePortraitLayout.row1Beside(menus:sound:)`, `phoneRow1(layout, menus:sound:)`).
  It joins only where seven buttons are each `minButtonWidth` (44 pt) or wider, Menus counted
  whether or not it shows, so Sound never comes and goes with the menus: a stream screen 384 pt wide
  or more. Narrower (375 pt: the SE, the 12 and 13 mini, a 6.7-inch iPhone with Display Zoom), Sound
  is the Settings panel's switch alone. The standard arrangement is unchanged: Sound ends row 2.
  Checked by `phone-portrait`'s cases and mutants A1–A4 and `tour`'s case for the Sound button in
  Larger Picture's row 1. This departs from §13's hard rule and Q10's default, and is left to Noah
  (Q10; the beta took it out again, `row1Beside` with it: "The beta").

Verified (2026-10-18): `swift build -c release`; the iOS app from a scratch copy with the iOS 27.1
SDK's names stubbed (Xcode 27.0 here), Debug and Release for the generic simulator, only the known
`StreamClient` capture warning (a build with Xcode 27.1, CI's, owed); CI's CLI step (`--internet`
alone exits 2, `--print-reachability`); `Tests/checks/run-all.sh`, all 47 (`compatibility` 140,
`pointer-control` 158, `phone-portrait` 501, `tour` 111,192, `clipboard` 259); the mutants of the 25
checks that compile a file both sides changed (StreamProtocol's StreamMessage.swift and
Compatibility.swift, HostConfig.swift, PhonePortraitLayout.swift), 936, every one caught
(`compatibility` 34, `protocol` 34, `pointer-control` 33, `phone-portrait` 81, `tour` 84,
`clipboard` 72, `menus` 43, `key-strokes` 81). Not run on the merge: the sound and pacing harnesses,
H2 and the previews.

## The beta (2026-10-20)

Noah, about PR #94: "Check the sound branch and see if it is polished, if so then merge as beta
support." A pre-review found it polished as engineering, nothing blocking and CI green on 3fc77c7
(the tree's first Xcode 27.1 build), with three things owed before a merge as a beta: words that say
beta, the public copy this PR had left for "the release that ships it" (once it merges, main is that
release), and the open questions it had taken by default, among them its own failing gate (H12). One
commit each on the contributor's branch, never a rebase:
- **Q8, the Mac's alone** (fdf78ff). `DeviceSettings.accepted` refuses a device's `sendAudio`, on or
  off, from either door, names it in the log ("Settings from iPad (iPad14,1) refused: send audio
  (set on this Mac only)") and applies the rest of the change. The device's row shows the Mac's
  value as a disabled switch, as Direct Wireless's does from afar, its footnote saying where it is
  set ("Turn on Send Audio in Sill on ‹Mac› to hear what streams on every connected device; ‹Mac›
  keeps playing it too."). Kind 17's field stays on the wire, never reused: a later decision may let
  a device set it again (#66's Mac viewer asked to). `away-quality`: 12 cases, mutants AQ20–AQ24.
  **Revised on 2026-10-27** (Noah: "Sound should be a toggle in the settings menu"; the last
  section): the device's Settings panel sets it for every device again, the host accepts it, and
  the cases and mutants turn to acceptance.
- **The labels** (e42f1a3). The status menu's "Send Audio (Beta)" (in the title, so VoiceOver and
  menu.txt have it), Settings › Streaming's "Send audio (beta)" and a footnote starting "Beta.", the
  CLI's "Audio on for this run (beta): …" (only with `--audio`, so H2 holds), and the device's row a
  small "Beta" tag after its title, "Send Audio, beta" to VoiceOver, both its footnotes starting
  "Beta.". The bars' Sound button and This iPad's "Sound from ‹Mac›" switch are the device's own
  mute and carry none.
- **Q10, no seventh button** (6effec7). With Larger Picture, row 1 is main's again (Apps, Menus
  while the Mac sent menus, Aa, Keyboard, Desktop, Settings), as §13's hard rule asks, and the sound
  is the Settings panel's switch alone there; the standard arrangement keeps Sound at row 2's end.
  `row1Beside` goes. `phone-portrait`: the Sound-in-row-1 cases give way to "no Sound button" on
  every phone and across the Larger Picture grid (495 checks), A1–A4 to three mutants of the new
  lines (80 in all); `tour`: its row-1 Sound case goes (111,191). **Revised on 2026-10-27** (Noah:
  "the audio setting should not be in the main button tray but instead in settings"; the last
  section): no Sound button in any bar, This iPad's Mute in the Settings panel instead, and
  `phone-portrait` and `tour` main's before the sound again (484 and 73, 111,189 and 84).
- **The pre-review's small defects.** b813164: `AudioCapture`'s running stream under a lock, taken
  by exactly one of the stop, a failed start and ScreenCaptureKit's end of it. 2e65f06 and 9104023:
  a session hands the sound's queue no video frame until its first format (every user without sound
  paid a hop and a sorted insert per frame), keeping only the last 32 frames' stamps, which the
  first format hands to the model before itself, so the guard (rule 3) holds from the first packet.
  86de992: the panel's refresh from `StreamClient.screenMaximumFPS()`, not `UIScreen.main`. e8ab324:
  AudioOutput's seven notification observers removed in its deinit, with its two timers. f448c46: a
  SoundEngine freed while it played gives the app's session back (else `SharedSession` counted it
  for good). 6503bc5: AAC-ELD's codec loaded in the background when Send Audio is on at start and
  when it turns on (`AudioPipeline.prepare`), so the first encoder on `sill.audio` no longer waits
  for the load: the review's last item left open ("making the encoder off `sill.audio` is not
  done").
- **The words** (ba59b74, 841bc2f, 4769266, a2a6901, ecbd4db). README (How it works' "Sound from
  your Mac" and Good to know); site/privacy.html (what the Mac sends while Send Audio is on, the
  device's report gaining how far the sound trails and its late packets, the mute kept on the
  device, Screen Recording's sound) and site/support.html ("Sound from your Mac (beta)") inside
  `<!-- Sound:` … `<!-- /Sound -->` markers, with their perl line in docs/release-checklist.md part
  1 §3; docs/app-store-metadata.md for the next version (the description's bullet, What's New's
  paragraph, one review-notes line, "beta" always on the feature, never the app: guideline 2.2);
  BRIEF.md, CLAUDE.md (the compatibility floor's kind 43 clause gains the reader's caps: a format at
  most 4 KB, a packets message at most 16 KB, which a later host that batches keeps within),
  DEVELOPMENT.md and this plan's header, which says what ends the beta.
- **Main merged in** (ac4fc92 at d1fa97e, 306ae88 at 9a8e30c, 8f72307 at 4d990e9: #153, #142, #136,
  #110, #87, #88): only ci.yml's mutants matrix and the checks README met, both sides kept. Then
  382bfc1 at 7b4c313 (2026-10-26: #151, a sleeping display woken for a device): ci.yml's matrix,
  CLAUDE.md, the checks README and the release checklist's markers met, both sides kept (the
  checklist's Clipboard, Display wake and Sound blocks, and their three perl lines).
  `display-wake`'s check counts every message kind and fails until each is decided: kind 43, the
  Mac's sound, which only a host sends, is one more that never declares (DisplayWake's `default`
  already said so), 193 checks, with a mutant that makes it count (M61, 61 in all).

**The beta's defaults**, each one place to change: Q8 and Q10 as above; Q4 (it plays on silent, the
support page says so) and Q5 (a device starts unmuted) kept; Q16, codec quality Medium, with H12
unmet (+4.0 points of a core in the harness on 2026-10-20, against the gate's 1.5) and accepted
while Send Audio was off by default (on in Sill.app since 2026-10-27), P13 (Sill.app's CPU in
Activity Monitor, sound on and off, now the default) to be
measured before the beta ends. Left as the review left it: packets that come while muted or in the
background still count for the cover (§7.5), so a short trip to the background can hold it at its
bound (150 ms at home, 600 ms away) for 10 s before the sound jumps back; #152 (the stream kept
alive in the background) would make that likelier. Leaving them out, or clearing the cover on the
return, changes §7.5: Noah's.

Verified (2026-10-20, on 9104023 with main at 4d990e9 merged in; this Mac shared with other work all
along, a load average of 300 to 900):
- **Builds.** `swift build -c release` from `git archive` (and main's for H2 and H10), only the
  CaptureProbe warning. The iOS app with Xcode 27.1 (27A9275): Debug for the generic simulator as CI
  builds it, Release for the generic simulator and Debug for a generic device, the last two from
  empty derived data, only the known `StreamClient` capture warning (StreamClient.swift:3740).
- **Checks.** `Tests/checks/run-all.sh`, all 49 (main's 47, `installed-apps` and
  `virtual-display-api` among them): `away-quality` 83, `ledger` 99, `phone-portrait` 495, `tour`
  111,191, `audio-playout` 218, `audio-packetizer` 89, `audio-codec` 21, `compatibility` 140,
  `pointer-control` 158, `clipboard` 259, `key-strokes` 353 (#110's). Mutants: `away-quality` 24 of
  24, `audio-codec` 9 of 9, `audio-packetizer` 27 of 27, `ledger` 12 of 12, `away-wire` 9 of 9,
  `audio-playout` 38 of 38 and `tour` 84 of 84: a pause had stopped those two at 21 and 14, none
  missed, and they ran to the end on 2026-10-26 from a fresh worktree of the same sources, after
  both checks passed unmutated (218 and 111,191) and `swift build -c release` again had only the
  CaptureProbe warning; `phone-portrait`'s 80 of 80 ran on the morning of 2026-10-20 on the same
  PhonePortraitLayout.swift and check (main's merge since touches neither).
- **H2**, main's CLI against this one, both `--synthetic` on loopback and the software encoder: idle
  35 s, `sillclient.py PORT 8 desktop`, and the same with `--hello=0.6 --audio`, masked and sorted,
  identical in each mode across two rounds but for the stop's timing (one heartbeat) and, in one
  round, the software encoder giving up on a session under that load in main's run; no `Audio` line,
  no `aud.` key, no kind 43 (`AUDIO 0 packets` in every client).
- **H7**, the beta's: a device's `sendAudio` on at 3 s and off at 8 s against a host without
  `--audio`, both refused ("Settings from sillclient refused: send audio (set on this Mac only)"),
  each answer `sendAudio` false, no kind 43; with `--audio` the format, then 746 packets in 7.4 s
  with no seq gap, and "Audio stopped: nothing streams." once the client picked nothing; and a
  second client's `sendAudio=0` refused while the first kept its sound (1,375 packets, one format,
  no gap).
- **The sound harness** (`Scripts/audio/run.sh --cases home,home-off,home1024,segments,relay2`; the
  away and dip cases run Scripts/pacing's bottleneck, not run here): home 100.05 packets a second,
  no seq gap, 60 of 60 clicks within 1 ms, `net.sent`, `net.dropped` and the frames' age as with
  sound off; home1024 93.88 a second, 30 of 30 clicks; segments' epochs, formats and six segment
  starts on both devices, every click within 1 ms; relay2 (2 Mbit/s, +150 ms) no packet dropped, the
  packets' age with the frames', no eviction. The first round, under that load, stalled the harness
  host twice (home at 26 s, segments at 10 and 11 s: the frames' age rose with the packets'), so the
  cover rose to about 72 ms and came back down 10 s later as one jump, and segments' packets were
  more than 40 ms late in those two seconds: six gates failed on that; home and segments again
  passed every gate (no late packet, no jump after 3 s, the cover 20 ms). **H12**: the host 5.4 % of
  a core with sound and 1.4 % without, +4.0 points (2026-10-14: +3.9 to +4.4), against the gate's
  1.5.
- **H10**, the bare SillMenuBar's previews of main and of this branch from one path: only menu.txt
  ("Send Audio (Beta)", and the `sound` sample), the Streaming pane ("Send audio (beta)", "Beta.
  …"), the Permissions pane and the two sound cards (`card-sound`, `card-remote-sound`, new) differ.
- **S1–S3**, on a private iPad Pro 13-inch (M5) simulator on iOS 27.0 (the 27.1 runtime here runs
  only the iPhone Duo), deleted after: S1, the mock's photos from Xcode 27.1's Debug builds of main
  and of this branch: at 1000×710, 710×1000, 500×710, the phone's 440×956, without the Mac's menus,
  the Settings panel and its end, and with Larger Picture and `-SillSound on` at 440×956 and
  375×667, 8 of 9 pixel for pixel main's and the ninth (the panel's end) but for the simulator's
  home indicator, shown in one and faded in the other: so no Sound button in Larger Picture's row 1.
  With `-SillSound on` the Sound button after Desktop in the landscape bar (with and without Menus)
  and in the iPad's portrait window bar, at row 2's end beside Menus on a phone, none in a 500 pt
  window upright (the panel's switch); and the panel's Send Audio row read-only, its "Beta" tag and
  footnotes, on and off and at an accessibility text size, where the tag grows with the text. S2,
  live (`-SillLive 1 -SillConnect` against `SillHost --synthetic --audio`, the engine rendering
  offline at volume 0): "audio: format aac-eld 48000 Hz 2 ch, 480 frames (priming 240), epoch 1, a
  test tone", "engine on, manual rendering"; 35 clicks, each heard 0.0 to 0.1 ms from where it was
  placed; 54 late packets in the first 6 s under that load, none in the 29 s after; the Sound button
  at 8 s ("engine off (muted)") and 12 s ("unmuted", a new engine, one join); one jump (−95 ms) as
  the cover's window forgot the start's 150 ms; and a second client's `sendAudio=0` refused
  ("Settings from second refused: send audio (set on this Mac only)") while the device played on
  (its reports "sound 71 to 89 ms behind", the clicks heard). S3, `-SillMoveTest 1` with sound: the
  move to the network with its fence ("fence down … after 15 ms"), the hand-over's copies dropped
  ("duplicates 31"), nothing reset and no jump, 28 clicks heard within 0.1 ms of their places; later
  the test host's software encoder, starved by the load, gave up and stopped the stream ("Software
  encoder hung too"), and the sound followed the Desktop's restart as epoch 2 on the same engine, 15
  packets late at its start.
- **Again on the merge with 7b4c313** (2026-10-26, a fresh worktree; the load average 15 to 900 from
  other work): `swift build -c release` from `git archive`, only the CaptureProbe warning;
  `run-all.sh`, all 50 (`display-wake` 193); `display-wake`'s mutants, 61 of 61. H2, main's CLI at
  7b4c313 against this one, both `--synthetic` on loopback and the software encoder: the host's
  output identical masked and sorted idle 35 s, with `sillclient.py PORT 8 desktop` and with
  `--hello=0.6 --audio` (the client's own lines differ only in kind 16's `sendAudio`, which main's
  host does not send, and in timing). H7: a host without `--audio` refused a device's `sendAudio` on
  at 3 s and off at 8 s ("Settings from sillclient refused: send audio (set on this Mac only)",
  twice, each answer `sendAudio` false, no kind 43); with `--audio`, the format at 0.22 s and 979
  packets in 9.8 s with no seq gap, "Audio stopped: nothing streams." once the client picked
  nothing, and a second client's off refused while the first kept its sound. The iOS app's sources
  and StreamProtocol are 9104023's, and the sound harness compiles none of the files the merge
  changed, so the iOS builds, S1–S3 and the harness's numbers above stand.

## Two switches in the device's Settings panel (2026-10-27)

Noah, a week into the beta: "I've decided the audio setting should not be in the main button tray but
instead in settings. Sound should be a toggle in the settings menu." He had asked, too, why the iPad's
Send Audio row was greyed out (it was read-only: Q8 as the beta took it), and settled the shape as two
switches in the device's Settings panel: **Send Audio**, the Mac's, which a device turns on and off
for every device as it does Quality, and **Mute**, this device's own playback, in place of the bars'
Sound button. Branch `sound-toggle` from main at b4caa91, PR #235, one commit per theme; Q8 and Q10 above are
revised, and each section above marks what changed.

- **The host.** `DeviceSettings.accepted` takes a device's `sendAudio`, on or off, from either door,
  as Prioritize Speed (a switch: nothing to check), and `sendAudioRefusal` goes. Sill.app's hook lays
  it over its settings and saves it as a menu click: `applying`, or `applyingAway` for a device away,
  which passes it on to the one shared value. It is not in `restartNeeded`, so, as with the Mac's own
  switch, a device's change starts or stops the sound's stream and never restarts the picture. The
  log says "Settings from ‹device›: send audio off → on", and kind 16 tells every device, as before.
  Sill.app's menu ("Send Audio (Beta)") and the CLI's `--audio` are as they were; Settings ›
  Streaming's footnote no longer says "each device can mute it with its Sound button. Only this Mac
  turns it on.": "… The Mac keeps playing it too. A connected iPhone or iPad can also turn this on or
  off from Sill’s settings there, and mute it for itself alone. Nothing is recorded."
- **The Mac's group on the device.** Send Audio is a switch again (`binding(send) {
  HostSettingsChange(sendAudio: $0) }` through the ledger, as at first), its pending mark after the
  "Beta" tag, "Send Audio, beta" to VoiceOver ("Send Audio" for Voice Control). Its footnotes: on,
  "Beta. Every connected device hears what streams, and ‹Mac› keeps playing it too. To silence only
  this ‹device›, turn on Mute below." (while this device is muted, "This ‹device› is muted (Mute,
  below)." in place of the advice); off, "Beta. Turn this on to hear what streams on every connected
  device; ‹Mac› keeps playing it too." (the muted sentence after it while muted). A Mac without
  sound (kind 16 without `sendAudio`: Sill for Mac 0.5.1, the public release, and older) shows the
  row off and disabled, "Beta. Update Sill on ‹Mac› to hear its sound on this ‹device›." under it
  and as its hint, where it had no row; the ledger's rule 9 never sends it there. A Mac from the beta (main
  from 2026-10-20 to 27) refuses the change, and the switch goes back to the Mac's value with the
  warning haptic (none on an iPad) and "‹Mac› kept its setting" to VoiceOver, as for any refusal.
- **This iPad's Mute.** First in the group: on mutes (`soundMuted`, kept as `Sill.soundMuted`, never
  sent), its footnote "Silences ‹Mac›’s sound on this ‹device› alone; ‹Mac› keeps sending it and
  playing it.", VoiceOver's label "Mute sound from ‹Mac›". It shows for every Mac with sound, Send
  Audio on or off (`macHasSound`: the Mac's kind 16 carries `sendAudio`; across a move's hand-over,
  what the last connection said), the default taken here: now that any device turns the sound on for
  every device, a device can keep itself silent beforehand, and the row never comes and goes with
  that switch. None for a Mac without sound: nothing to mute, and its Send Audio row says to update
  it. Headphones taken out still mute, and the switch shows it.
- **No Sound button in any bar.** The landscape bar (`TopBar`: `soundFits` and `SoundButton` gone),
  the iPad's portrait window bar, a phone's rows and the Duo's bars are main's before the sound
  again: PortraitStreamScreen.swift, PhonePortraitLayout.swift (`sound`, `menusBesideSound` and
  `stripBesideBoth` gone) and MacMenuButton.swift are byte for byte c215514's (main before #94), and
  StreamScreen.swift's bar is, but for a comment.
- **The harness.** `-SillSound on|muted`: Send Audio on, Mute off or on. The mock's `default` is a
  Mac with sound, Send Audio off, so every panel photo now has the Send Audio row and Mute (it was a
  Mac without sound); `nosound` is one without, and `nodirect`, an older Mac, has none either.
  `-SillSettingsScroll mute`; `-SillSoundToggle` and `-SillSoundSwitchAt` flip Mute;
  `-SillSettingsScript`'s `set sendAudio=1|0` is the device's Send Audio switch.
- **The words.** README, site/support.html and privacy.html inside their `<!-- Sound` markers (a
  device's settings panel turns it on, Mute silences one device; nothing new collected: the device's
  change is among "changes you make in Sill’s settings panel", and its mute was kept already;
  privacy.html's date October 27, 2026), docs/app-store-metadata.md (the bullet, What's New and the
  counts; the review notes as they were: their WHAT TO TRY line names the Sill menu, which still
  turns it on), BRIEF.md, DEVELOPMENT.md and CLAUDE.md.

**Checks.** `away-quality`: its Send Audio cases turn to acceptance (applied on or off, at home and
away, with the rest of the change and nothing refused; landing on the shared value, never a quality
pair, from both routes; the log's words both ways), 89 checks; AQ20–AQ24 become mutants of that
(dropped as the beta did, named as refused, only on taken, never seen on, unnamed) with AQ25 and AQ26
(`applying` and `applyingAway` dropping it), 26 of 26 caught. `ledger`: its model gains a host from
the beta, which refuses a device's Send Audio while its own menu sets it (559 of the 5,000 runs, 727
refusals, every run converged), 100 checks, 12 of 12 mutants. `phone-portrait` and `tour` are
c215514's again: 484 checks and 73 of 73 mutants, 111,189 and 84 of 84.

Verified (2026-10-27, on a6576808; this Mac shared with other work, the load average from 7 to 352, and
every heavy step paused while it was over 20):
- **Builds.** `swift build -c release`, only the CaptureProbe warning. The iOS app with Xcode 27.1
  (27A9275): Debug for the generic simulator as CI builds it, Release for the generic simulator and
  Debug for a generic device, only the known `StreamClient` capture warning (StreamClient.swift:3882),
  and the state of 7f9db775 (no button, the panel as the beta had it) Debug for the simulator.
- **Checks.** `Tests/checks/run-all.sh`, all 54: 53 in the run, and `message-reader` (which
  compiles nothing this branch changed) again on its own, its first run having failed its timed slow
  case only because the load rule paused it for 35 s; the mutants above, every one caught.
- **H2**, main's CLI (b4caa91) against this one, both `--synthetic` on loopback and the software
  encoder: idle for 2.7 minutes, identical masked and sorted (13 lines each); with `sillclient.py PORT
  8 desktop`, identical but for one second's `cursor.shape` in main's run (the Mac's cursor changed);
  with `--hello=0.6 --audio` too, identical but for two seconds' `cursor.shape` in this one's, and no
  sound from either (Send Audio off: `AUDIO 0 packets`).
- **H7**, this host without `--audio`: `sillclient.py PORT 12 desktop --audio --set=sendAudio=1@3
  --set=sendAudio=0@8 --expect=sendAudio=0`, with a second client joined without a pick. "Settings
  from sillclient: send audio off → on", the answer at 3.001 s with `sendAudio` true, the format and
  the first packet 12 ms later, 500 packets with no seq gap, "Settings from sillclient: send audio on
  → off" and "Audio stopped: Send Audio is off." with the last packet; no "Streaming …" line after
  the start (the picture never restarted); EXPECT ok. The second client's kind 16 said `sendAudio`
  true, then false, and it got the same 500 packets with no gap.
- **H10**, the bare SillMenuBar's previews of main and of this branch from one path: 146 files each,
  only `pane-streaming-light.png` and `-dark.png` differ (the footnote); menu.txt is main's.
- **S1**, harness photos on a private iPad Pro 13-inch (M5) simulator on iOS 27.0, deleted after,
  Debug builds of main and of this branch. Every bar with the Mac sending its sound (`-SillSound on`)
  pixel for pixel main's with it off: the landscape bar at 1000×710, the iPad's portrait window bar at
  710×1000, a phone upright at 393×793 and 375×647 (`-SillIdiom phone`), the Duo's at 951×669 flat and
  half (the book pose), 669×951 half (the laptop pose), 466×678 and 678×466 closed. The panel at
  1000×710 and 710×1000, default text and accessibility-extra-large (the panel's xxLarge cap):
  against main's, only the bar (no Sound button), the Send Audio row (a switch, its footnote) and
  This iPad's first row (Mute and its footnote, for "Sound from ‹Mac›") differ; the cases `soundoff`,
  `nosound` (the row disabled, "Update Sill…", no Mute), `soundnote` and `-SillSound muted` (Mute on,
  "This iPad is muted (Mute, below).") photographed too, and a phone's panel at 393×793. The photos
  (the mock's, nothing of this Mac's) are in `~/Downloads/sill-handoff/sound-toggle/` (INDEX.md).
- **S2**, live on that simulator against this `SillHost --synthetic` (no `--audio`), the engine
  rendering offline at volume 0, the panel open: the device's Send Audio switch on 3 s after the
  first window list (`-SillSettingsScript`): the host's "Settings from Sill sound-toggle iPad
  (iPad17,4 simulator): send audio off → on", the console's "audio: format aac-eld 48000 Hz 2 ch, 480
  frames (priming 240), epoch 1, a test tone" and "engine on, manual rendering"; Mute on 7 s after
  the stream showed (`-SillSoundToggle`): "engine off (muted)", the panel's Mute on and its Send Audio
  footnote "This iPad is muted (Mute, below)."; Mute off at 11 s: "unmuted", the engine on again, one
  join and no jump; every click heard within 0.1 ms of its place (14 packets late as the engine first
  started); the switch off at 16 s: "send audio on → off", "Audio stopped: Send Audio is off.", the
  device's "idle, engine off" 10 s later, Mute still shown. A second client watching the whole run:
  kind 16 `sendAudio` true, 1,299 packets with no seq gap (the device's Mute changed nothing it was
  sent), then false. Against main's CLI (a host from the beta), the same switch: "Settings from Sill
  sound-toggle iPad (iPad17,4 simulator) refused: send audio (set on this Mac only)", and the switch
  back off by the next photo (0.2 s).

### Mute right under Send Audio (2026-10-27, after the review)

Noah, with the two switches on his iPad: "Mute setting should be right below the Send Audio setting",
"And should be set to off by default." So the Mute row is the second row of Send Audio's card (a
`RowDivider` between them, `muteID` on the row), shown while the Mac has sound (`macHasSound`), and
This iPad's group lost it; the one footnote under the card says, Send Audio on or off, "Mute silences
it on this ‹device› alone; ‹Mac› keeps sending and playing it." and, while muted, "This ‹device› is
muted."; `muteFooter` is gone. Mute was off by default already (`soundMuted` reads `Sill.soundMuted`,
false when unset); an iPad that ran the beta's bar button may carry a saved true, which the row shows.
The results above photographed Mute first in This iPad; the panel's photos change by that row's place.

## Silence is not sent (2026-12-23, branch `battery-wins`)

Why: in 58 of the 67 first minutes the log tells of, every buffer was silent (`AudioBufferTally`: every sample zero), and the Mac
sent it all the same, 100 packets a second. The device's rule 14 (its output off after 10 s without a packet) never met a gap, so
its sound hardware ran for whole sessions of silence, and the packets kept its Wi-Fi from ever resting.

- **The Mac** (`AudioQuiet`, in `AudioPipeline.took`): after 10 s in which every sample was exactly zero, nothing is encoded or
  sent. The capture goes on, so the first sound is seen in the buffer it comes in, and that buffer goes out whole, at once, as a
  new segment behind one packet of silence (`AudioPacketizer.lead`): the codec's priming and the device's 5 ms fade in fall on the
  silence. Pure silence only: the quietest hiss is sent, for ever if it lasts. `aud.rest` counts the buffers left out.
- **The device** (`AudioPlayout`, rule 15): its output has been off since 10 s after the last packet, and starting it takes longer
  than the first packet can wait, so its start was dropped as late (85 ms of it in the check, for an output that takes 120 ms). Now
  the sound waits for the output instead: it plays from its first frame, later than it is due by what the start took (at most
  300 ms), and the time is given back by single frames, 1.5 ms a second (100 ms in about a minute), with no jump. So a video that
  starts after a silence has its sound up to about a tenth of a second behind the picture at first, in step within a minute; a
  notification's sound is whole.
- **The cover** (rule 2) of the link before a stretch of 10 s without packets counts for the first 10 s after it, so a link that
  needed a wide one does not lose packets as late at every sound that ends a silence.
- **Who gets it**: only devices that say `soundRests` in their hello. One older device listening, and all get the silence.
- **A recording** (`RecordedSound`) writes silence where no packets came, so its track is as long as its picture, as before.
- Not known: how long a real device's output takes to start, on its speaker and on Bluetooth.

### A muted device gets none (the same day)

A muted device tells the Mac that it takes no sound now (kind 65, `DeviceTakes`: `{"sound":false}`), to a Mac whose window list says
`deviceTakes`; `{}` when it is unmuted, or while it records the stream, whose movie has the sound whatever Mute says. The Mac sends
that device none, and encodes none while every device that plays the sound is muted (`AudioPipeline.setHeard`, `aud.unheard`). For
the first 5 s the capture goes on (the next section), so unmuting costs one round trip and the start of the device's output: the sound
is joined where it is, and what was played before it was ready is not made up. An older device never says it and an older Mac is never
told: the sound is sent as before.

### Nobody hears it: the capture stops (2026-12-26, branch `sound-idle`)

While every device was muted or away the Mac went on capturing its sound, 50 buffers a second here, and threw it away. Now
(`AudioIdle`, asked by `StreamCoordinator.audioKey`):

- **It stops** once no connected device has heard the sound for 5 s: each that plays it is muted, or its person has left Sill (kind 65).
  Shorter than that and nothing changes. One device that hears it is enough to keep it, and an older device, which never says kind 65,
  always hears it. The log: "Audio stopped: no connected device can hear it."
- **It starts again** at once when one hears it, by the same way as every start (`AudioPipeline.follow`): bounded, one at a time, a new
  epoch, and a start that fails tried again by `AudioSourceRule`. While nobody hears it nothing is started or tried.
- **The picture comes first**: neither is asked for during a switch of what streams, whose end asks (`active`'s didSet). The picture is
  never touched.
- **What it costs**: after a stop, unmuting waits for a capture to start. The log of one Mac over four days, 178 starts: 0.15 s from
  asking to the first buffer in the middle, 0.27 s at the 95th of a hundred, 0.48 s at most. What played meanwhile is not made up, also
  for a recording begun while muted. And it is one more start of the sound for each longer mute, so one more chance of a start that
  macOS never answers (#706).
- While it rests, the Mac's menu does not say "sound" and no problem of the sound is shown, as with no device that plays it.

### The Sound key (2026-12-27)

Noah asked for the sound in the key row beside Mic and Camera, saw three ways drawn, and chose the third: "For the sound
key, your pick of C. I think we should go with C." (`SoundKey`, `KeyRow.soundCap`, `ShareKeys`; checked by `Tests/checks/sound-key`
and `phone-key-row`.) Send Audio and Mute stay in Settings as they were, and the key and the switches always agree.

| The key | When | A tap |
|---|---|---|
| Blue, "Sound" | This device plays the Mac's sound | Mutes this device |
| Grey with a slash, "Muted" | Send Audio is on and this device is muted, by the key, in Settings or as its headphones came out | Brings the sound back here |
| Grey with a slash, "Sound" | Send Audio is off, whatever this device's Mute says | Send Audio on for every device, and this one unmuted |
| Orange, "Sound" | Send Audio is on and the Mac says why no sound comes (kind 16's `audioNote`) | Settings at Send Audio, where the reason is |
| None | A Mac without sound (`sendAudio` nil), or Sound Key off | |

- **Press and hold** opens iOS's own menu: Mute This ‹device›, and Send Audio "On every connected device", each with its check mark.
  VoiceOver has Send Audio as an action of the key.
- **The orange key never asks the Mac again by itself.** A start of the sound that macOS leaves unanswered can hold up the
  picture's start (#706). Trying again is Send Audio off and on, by hand. The key goes by the note's being there, never by its words, so
  it is orange too for a capture that failed with an answer, which the Mac tries again by itself; the key turns blue when that works.
- **The other devices** say "Sound is off for every device" over the picture for four seconds when Send Audio goes off and it was
  not they who asked (`SoundKey.tellsOff`). A device is not told who did it, so the line names nobody.
- **The wire: nothing new.** Send Audio goes as Settings sends it (kind 17, from any device, paired or not, home or away:
  `DeviceSettings.accepted`), and comes back in kind 16. Mute is this device's own; the Mac hears only that no sound is taken (kind 65).
  A Mac of the beta (2026-10-20 to 27) refuses a device's Send Audio, and the key goes back by itself. A Mac before kind 65 goes on
  sending to a muted device, as with the Mute switch.
- **Sound Key**, Settings › Keyboard and Dictation › Keys: the key itself, on unless turned off. It turns no sound on or off.
- **The row.** Mic, Sound, Camera, Flip, right after shift. With Sound in it a phone's caps stand closer than 8 pt, 5 at the
  least, where one more then fits at 44 pt (`PhoneKeyRow.gap`), and the inner display's go down to 38 pt so that no arrow leaves the
  first view (`narrowest`). A row that holds all of its caps stands still (`Strip.still`).
