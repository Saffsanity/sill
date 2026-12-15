**The microphone, first part: an iPhone's or iPad's microphone as an input on the Mac, the wire, both ends' rules, the Mac's receiving side up to Sill Microphone, and the device's capture and switch (2026-11-19, branch `microphone` from `sill-audio` at 98f234d5, which is main at eb48ac9 with #394; pull request #415).**
Noah, 2026-11-18: "Work on … microphone passthrough to Mac with toggle", and "Any tasks that were opened by me
that are mentioned above should have an agent assigned and wip". The plan is docs/microphone-plan.md (its §0 says
what the night's overview settled over it); this is its first part: everything that needs nothing installed on a
Mac. Pull request #191 (addhumal), which played the device's microphone through the Mac's speakers, is redone (the
assessment's verdict): it gave this work kind 43's two types the other way and the name Share Microphone.

- **The wire (kind 48, Microphone.swift).** Type 1 `MicrophoneFormat`: kind 43's AudioFormat keys with `claim` and
  `pause` beside them in one JSON object (the offer; with a codec, an epoch's format too); type 2 kind 43's
  AudioPackets byte for byte, the header's stamp the capture time on the device's wall clock; type 3 the end. The
  window list's `microphone` (1, or 0: the switch off or Sill Microphone not set up) and kind 16's per-connection
  `MicrophoneState` (`off`, `notReady`, `unpaired`, `refused`, `idle`, `another`, `inUse`; `codecs`, `device`).
- **The rules (MicrophonePolicy, both ends, pure).** The device offers while its switch is on with the permission
  given, the Mac's list says 1, it is unlocked, and this window is the one used last; it records only while kind
  16 says `inUse`, in front and with no call; its first offer after the switch comes on claims; it ends when the
  switch goes off, and once when the Mac says `inUse` to a connection that does not offer. The Mac holds one device
  by its paired key: a claim takes it, an offer alone only while nobody holds it, a move or a reconnect within 10 s
  keeps it, the holder's end, removal or grace hands it to the most recent standing offer. Refused: unpaired
  devices, the switch off, Sill Microphone missing, a locked Mac (LockPolicy's new request, at its arrival and
  now); limits of 10 offers a second, 6 recordings a minute and 1.5 s of sound a second (over 2 s), each a minute's
  refusal with one line. Every word of both ends is in `MicrophonePolicy.Copy`.
- **SillAudio.** The encoder and decoder take a channel count (the device's microphone is mono at 64 kbps).
  AudioPlayout gains `Mode.microphone`: no picture's guard, a 110 ms first cover at home, and `message()`, which
  counts a message's ten packets for the floor and the cover before its first is placed. Without it a session's
  first message lost about 50 ms to a jump, since its last packet lowers the floor by 90 ms.
- **The Mac (MicrophoneReceiver, its queue `sill.mic`).** Kind 48 from the network queue straight there (after the
  revoked check, never `onMessage` or the main actor); the policy; the holder's packets through the mono decoder and
  the playout to MicrophoneOutput, the seam where Sill Microphone (the next part, an Audio Server Plug-in) takes
  the sound. In this part only a test host makes a receiver, with the TEST ONLY MicrophoneTestOutput
  (`SILL_TEST_MIC_SINK=dry|file:PATH`, `_APP`, `_SETUP`, `_LOG`): a stand-in timeline and a WAV of exactly what Sill
  Microphone would hear. No audio device is opened anywhere. The CLI never says `microphone`; Sill.app gets its
  receiver with Sill Microphone. `HostConfig.deviceMicrophone` ("Use iPhone and iPad microphones"), off in both.
- **The device.** Share Microphone (MicrophoneSwitch: off at every launch, never stored, the permission asked only
  as it is turned on) in the Settings panel after the clipboard's rows, with a Beta tag; it moves into #393's
  whole-screen pane's device part. MicrophoneCapture records through a tap on the window's sound engine in its voice
  mode (voice processing cancels what the device plays, the Mac's sound included), converts to 48 kHz when the
  route gives another rate, and MicrophoneSender makes the messages. SharedSession has two needs, playing and
  recording (`.playAndRecord`, `.voiceChat`, mixing with other audio, to the speaker, Bluetooth in call quality).
  SessionLink never queues the microphone's packets behind a fence or a hold, and keeps at most two unsent. The
  simulator records the test tone and never opens the Mac's microphone.
- **Decisions taken (each in the pull request's "Defaults taken for Noah to confirm").** The camera's state names
  for the microphone (one rule and one UI for both sensors); `claim` and `pause` in type 1 beside kind 43's keys;
  type 3 for the end; the most packets a message 40; the 110 ms first cover at home and `message()`; A192 for the
  third iOS file; the auto-lock hold left to the next part; Share Microphone's place in the current panel.
- **Seen while building, for the sound's code.** AudioPlayout: an IO buffer that grows by more than the 2 ms margin
  without a reset can hand a held tail out later than IO + 2 ms before its render (one of the first random runs of
  the microphone's mode, with such a change). AudioOutput always resets on an IO change (its route handler), so the
  device never meets it; the microphone's random runs leave that change out.

**Verified (run 1).**
- Outside the heavy lock, each changed check through its own run.sh: `microphone` (1,287,370 checks: all 13,824
  combinations of the device's inputs, the Mac's reducer at each edge, 3,000 random sessions of up to three devices
  with two windows each and a Mac: 11,071 packet messages taken, 254 takeovers, 204 moves while recording, 143 self-
  healing ends), `mic-host` (28), `mic-send` (50: the sender and the capture on the Mac with no audio device, taps at
  16, 24 and 48 kHz, every click of the tone at its second ±2 frames), `audio-codec` (32: mono at 64 kbps, the tone at
  51.5 kbps), `audio-playout` (254: 5,000 sound runs unchanged, 1,000 of the microphone's mode; at home the delay holds
  with no jump and nothing late, away one jump as the first 2 s end), `fence` (the microphone mode), `lock-policy`
  (1,465), `away-quality`, `compatibility` (169), `pointer-control` (161), `display-wake` (275), `repo-rules` (11 of 11).
  The host and Sill.app's sources type-check against freshly emitted modules; the iOS app type-checks for the
  simulator, Debug and Release, with only main's own weak-capture warning.
- The first heavy hold (5284ab3b, 02:26 to 03:34): `swift build -c release` in 66 s (its one warning main's, in
  CaptureProbe); run-all, all 77 checks passed (775 s); the iOS app for the simulator (Debug, as CI) and for a device
  (Release, unsigned), each with only main's warning; mutants: microphone 52 of 54, mic-send 13 of 14, mic-host 10 of
  11, audio-codec 10 of 11, audio-playout 45 of 45, compatibility 40 of 40, and the changed ones of lock-policy (2 of
  2), away-quality (3 of 4) and fence (2 of 2, every mode each). Each miss was a gap in a check or dead code: the
  codec's order (the case could not tell the two orders apart), `Host.stands`' grace and the sender's flush at a
  segment's start (both unreachable, removed), a sink value beginning "file" (refused now), a channel count the
  decoder takes from the cookie (an equivalent mutant, dropped), a HostConfig built with the switch on (checked now).
- The live gates (Scripts/mic-check/live.py, synthetic test hosts on loopback with the file sink, paired test
  clients sending the tone's packets as a device's capture buffers send them): 35 verdicts; the first run's six
  failures were the test client's and the gates' (it offered once where a device offers again when the Mac comes
  back to taking one; states read from before the host's first word; steadiness judged against the median), all
  fixed in the tooling, none in the product. Then: every click sent heard (11 of 11), 141 ms from capture to Sill
  Microphone at the median, falling 2.1 ms a second from 150 to 131 ms as the playout's first cover gives way to the
  measured one, no gap, no jump, nothing late (117 messages); a takeover (the first device told `another` with the
  second's name, one line, both devices' clicks in turn); a lock at 5 s and the unlock at 9 s (no state while
  locked, no click heard from the lock to the unlock's settle, a new recording after); an unpaired session (no offer
  from a device-like client, a hostile claim refused with one line, nothing taken); a flood (refused with its line),
  five malformed kind 48s dropped, eight recordings at once refused; Sill Microphone missing then set up, no app then
  one (notReady, idle, inUse; the list 0 then 1); a host without the hook (no field, no state, no line).
- The second heavy hold (224f5fa6, 03:34 to 03:57): the release build again (64 s); the live gates, 36 of 36 (every
  click heard, the delay settling from 150 to 138 ms, no gap, jump or late packet; the takeover, the lock, the
  unpaired session, the hostile client and the setup cases as above); the mutants the first hold missed and the
  changed ones, all caught: microphone 3 of 3 (the codec's order now), mic-send 14 of 14, mic-host 2 of 2,
  away-quality 3 of 3; run-all, all 77 checks passed (747 s).
- CI's "Build and check" passed on dadf58e9, 5284ab3b, a14df9f2, b39bbb89 and 2d428f4a.
- Not run: the harness photos of the row (Scripts/harness-photos/microphone.cases against main). They waited from
  03:57 behind another run's photos on the agents' simulator, whose first launch had not returned at 04:20, and were
  stopped; the next run's first job.
- The photos, 2026-11-19 (photos-1119): still not taken, and the cause found. The run queued them after #414's and
  #413's; #414's Duo photos hung at their first `simctl launch` at 04:48 and again at 05:04 (each stopped after 5
  minutes, the simulator shut down, the slot freed), so these were not tried. The cause, in the Mac's log: at
  01:53:43 an `lldb` asked for the right to debug a process (`system.privilege.taskport.debug`), and authd's request
  has waited at its password step ever since (SecurityAgent up from that second: the "Developer Tools Access" dialog
  on the Mac's screen). `taskgated`, through which a simulator's app launch goes (hundreds of its lines a minute in
  the photos runs of 23:43 to 00:27, which worked), has logged nothing since 01:53:44, so every launch from 03:15 on
  waited behind that dialog. Once it is answered (Cancel will do): `Scripts/harness-photos.sh
  Scripts/harness-photos/microphone.cases --baseline origin/main`.

**Proposed words for the release that ships it** (not published; for Noah):
- What's New (iPhone and iPad): "Share Microphone (beta): your iPhone or iPad can be a microphone for your Mac.
  Turn it on in Sill's settings, and choose Sill Microphone in a call, a recording or dictation on the Mac. It needs
  Sill for Mac with Sill Microphone set up."
- The site's privacy page, "From your iPhone or iPad to your Mac": "While Share Microphone is on in Sill's
  settings and an app on your Mac uses Sill Microphone, what the microphone hears, which your Mac plays into Sill
  Microphone and never records or saves." The device's permissions: Microphone.
- The review notes (at most 300 bytes): "Share Microphone (beta) sends the microphone to the person's own Mac only
  while an app there uses Sill Microphone and Sill is in front; it never records in the background. The demo video
  shows it, since Sill Microphone needs an administrator's install on the Mac."

**Untested, for Noah** (the pull request's numbered steps): everything on a device and on a Mac with Sill
Microphone, which this part does not install.

## Run 4 (2026-12-15, towards 0.8.0): main merged, the second part

Noah, 2026-12-15, towards 0.8.0: "Microphone and camera pass through, bi-directional files sync". #394 (SillAudio)
had reached main through set-070-b, so main 2612a433 was merged straight in (dda433c4: 28 files, each settled by
keeping both; the merge commit names each). What the merge changed beyond keeping both: `deviceMicrophone` moved to
HostConfig's init's end with a default of false (as main's `lockWait`); the microphone's packets joined main's uplink
ledger (iOSClient/SessionLink.swift) in a lane of their own, as its comment foresaw, so a file's message waits
behind them; Share Microphone's rows went back to right after the clipboard's in the whole-screen pane (the
auto-merge had put them after Touch Mode); compatibility's mutants that renumbered 47 or 49 onto 48 (a duplicate raw
value, which does not compile) renumber onto 46. Found in passing: fence's H8 and H11 patterns had matched twice
since the first part (sendMicrophone's guard began the same way), so those two mutants could not run; the guard is
written `&&` now and both run again.

The second part, everything the brief named:
- **Sill Microphone** (`Sources/SillMicrophone/SillMicrophone.c`), written from the SDK's AudioServerPlugIn.h, not
  Apple's sample (a download this Mac does not have, and a download needs Noah's word): two devices on one clock,
  "Sill Microphone" (input, listed, may be the default input) and "Sill Microphone Feed" (output, hidden, never a
  default); the feed started only by a client whose bundle ID is exactly `me.saffer.sill.mac`, any other client's
  output zeroed before the mix besides; a one-second ring stamped by sample time, so the microphone hears exactly
  what was written for that instant and silence otherwise (never a stale second); no lock on the IO path. Built by
  make-app.sh with clang for both architectures into `Contents/Library/Audio/Sill Microphone.driver`, signed before
  the app; release.sh checks each slice. `Tests/checks/mic-plugin` runs it against a stand-in Host.
- **How a person installs and removes it** (the brief: "an installer the app runs with the system's own
  authorization prompt, never anything silent"): Install Sill Microphone… runs a script through macOS's own
  administrator prompt (`osascript`, `do shell script … with administrator privileges`, on a queue of its own so the
  main actor never waits): the plug-in copied into a folder under /private/tmp only root can change, its signature
  checked there (its identifier and, with a team, Sill's team's Apple certificate), then moved into
  /Library/Audio/Plug-Ins/HAL, given to root, and coreaudiod restarted (launchd starts it again). Remove Sill
  Microphone… and Restart Sound… the same way. `osascript`, not NSAppleScript, because NSAppleScript belongs on the
  main thread, which would then wait for the password while it streams. An Installer package would need a Developer
  ID Installer certificate and a notarized package each release; SMAppService has no daemon that copies into
  /Library without one of those either. Whether macOS 27 loads a new plug-in after `killall coreaudiod` without a
  restart is not known here (the plan's P0): Noah's first step.
- **Sill for Mac:** SillMicrophoneFeed (an AVAudioEngine whose output unit's current device is the hidden feed,
  found by UID, never the default output) as the receiver's output, made only for Sill.app's own bundle;
  SillMicrophoneDevice (the state: missing, not loaded, old, set up; CoreAudio's listeners on the device list and the
  microphone's running state); MicrophoneSetup (pure: states, words, scripts; `Tests/checks/mic-setup`); Settings ›
  Streaming's Use iPhone and iPad microphones (beta), off unless turned on, with the setup's line and its button,
  and Remove whenever it is installed; its row in Settings › Permissions (AGENT-RULES rule 16: "Installed" with Open
  Sound Settings…, or the button that installs, restarts the sound or updates it), shown while the switch is on or
  it is installed; the menu's line "Sill Microphone hears ‹device›." and that device's row starting "Microphone".
- **The device:** MicrophoneLight, a small orange capsule (the microphone and "Microphone") in the top-trailing
  corner of both stream screens while the Mac hears this window's microphone; VoiceOver: "‹Mac› hears this
  microphone". No setting hides it.

Verified (holds 1 to 3 on this Mac, all through tools/heavy.sh): the release build with no warning; the iOS app
type-checked against the simulator SDK, Debug and Release, only main's weak-capture warning (StreamClient.swift,
from 2026-09-24); the checks mic-plugin (124 checks), mic-setup, microphone (1,287,396), mic-host, mic-send, fence (18
modes), device-files (135), away-quality, compatibility (296), lock-policy (1,683), display-wake (327),
pointer-control (165), audio-playout (254), audio-codec, repo-rules (13 of 13); every mutant of mic-plugin and
mic-setup, and the changed ones of microphone (2), away-quality (AQ-K1, AQ-K2, AQ-M1), compatibility (2) and fence
(H8, H11, MIC1, MIC2), all caught; the patterns of every other mutant of the merged checks found once (a parse-only
count); the live gates (`Scripts/mic-check/live.py all`, synthetic hosts on loopback), 36 of 36; an ad hoc Sill.app
from make-app.sh (never opened, removed after): `codesign --verify --strict --deep` passes with the driver nested in
Contents/Library/Audio, the driver universal (x86_64, arm64), exporting only `SillMicrophone_Create` and linking
only CoreFoundation and libSystem; the previews from the bare SillMenuBar binary (Settings › Streaming's section in
each state, off, installing and failed; the Permissions row in each state; the menu's card with a device's
microphone), looked at.

The harness photos, at last (`Scripts/harness-photos/microphone.cases --baseline origin/main` on the agents' Duo, iOS
27.1, with the day's disk floor, SILL_DISK_FLOOR_GB=10): Share Microphone's row in the whole-screen pane's device part
in each state, upright, sideways, on an iPhone and in large type, each differing from main where the row is; the
locked Mac's identical to main (no row while locked); the cases without the microphone identical but for the version
line at the bottom of one (462 pixels: the build number). The sign over the stream showed only after the mock was
told to show it (the mock records nothing, so `micRecording` stayed false): `MicrophoneLight.debugShown`, DEBUG only;
then photographed upright and sideways (photos2). CI's run-all on 319bd376 found one more of main's lines that held
48 free (the files check's list of kinds not this build's): fixed in 4a017d04.

Not verified, and why: the plug-in in macOS's audio server, the install and removal through macOS's prompt, the feed
playing into it, an app recording from it, and a Developer ID build's notarization with the nested driver: nothing
may be installed into this Mac or played into its audio, and a real signature needs Noah's identity. The device
half on a device (as in the first part). The harness photos of the row and the new sign (see below). Gates M7, M8,
M11 and the device's auto-lock hold, still not built.
