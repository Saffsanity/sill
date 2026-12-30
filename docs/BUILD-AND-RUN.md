# Build and run

The commands, test hooks and harness arguments: CLAUDE.md's "Build and run" until 2026-11-18,
moved here word for word. Below, "Current step" means a step file (CLAUDE.md, "Steps").

## The arguments

An argument `SillHost` doesn't know, or a value it doesn't take, ends it before anything starts: one line on stderr that
names it, exit status 2. `--help` or `-h`, beside anything, prints this list and ends with 0. The list, the parsing and this
page come from one table (Sources/SillHostCLI/HostArguments.swift): a new argument goes there, and `Tests/checks/cli-arguments`
fails until this page carries what `Tests/checks/cli-arguments/run.sh --help-text` prints. Until 2026-12-26 an unknown one was
ignored and a real host started, so an older build's `SillHost --help` still starts one.

```
Usage: SillHost [WINDOW] [ARGUMENT ...]

Streams this Mac's windows to Sill on iPhone and iPad, from Terminal. It starts at once, with or without
arguments: it advertises itself on the local network and reads the Mac's windows. Control-C stops it.

  WINDOW                          stream the first window whose app's name or title matches, before a device picks one
  --synthetic                     the Desktop is a moving test pattern, never the screen; no device's input is posted
  --remote[=PORT]                 also take paired devices away from home, on PORT or any free one; the code prints here
  --internet                      with --remote: also from outside this Mac's networks and VPNs
  --pairing                       devices at home pair first; the code prints here
  --pair-cable                    with --pairing: a device on the USB cable pairs by itself; without it, it gets the code
  --name=NAME                     this Mac's name for Sill
  --direct-wireless               also reach devices with no network in common, over peer-to-peer Wi-Fi
  --audio                         send the Mac's sound to devices that play it (a beta)
  --no-clipboard                  share nothing of the clipboard
  --no-clipboard-images           share the clipboard's text alone
  --no-files                      take no files from devices
  --let-devices-unlock            let paired devices unlock this Mac
  --no-device-shortcuts           run none of this Mac's shortcuts for a device's key row
  --off-console-view              show this account while another user is on the screen
  --virtual-display               a picked window streams from a display of Sill's own
  --no-fill-picture               leave black bars beside a window that won't fit the device's picture
  --no-headless-display           with --virtual-display: make no display when this Mac has no working screen
  --virtual-desktop[=device|main|WxH@S[:HZ]]
                                  a desktop of Sill's own, at the device's size and rate or this one's
  --virtual-desktop-only-while-shown
                                  it goes once no device shows it, though a device stays connected
  --virtual-desktop-wait=5|30     seconds it stays once its devices are gone (5)
  --no-virtual-desktop-apps       an app picked on a device doesn't open on the Virtual Desktop
  --hdr=sdr|hdr                   the Virtual Desktop's color (sdr)
  --lock-after-session[=away,nosleep,afterunlock]
                                  with --synthetic only: say when this Mac would lock, and lock nothing
  --lock-wait=5|30                with --synthetic only: seconds before it would lock (30)
  --darken=away|any               with --synthetic only: say when the screen would go dark, and darken nothing
  --darken-keys=lock|pass         with --synthetic only: what a key on the dark Mac does (lock)
  --darken-wait=5|30              with --synthetic only: seconds it stays dark after the last device leaves (5)
  --darken-pointer=hide|show      with --synthetic only: the pointer on the dark screen (hide)
  --darken-drops=cover|wait       with --synthetic only: after a dropped connection (cover)
  --darken-voiceover=lock|pass    with --synthetic only: VoiceOver starting on the dark Mac (lock)
  --darken-speakers=silence|play  with --synthetic only: the Mac's speakers while it is dark (play)

These print or test something, then end:

  --print-reachability            the addresses this Mac gives devices away from home
  --print-cable                   what Sill reads of a USB cable to an iPhone or iPad
  --print-windows                 this Mac's windows, and what a device's list makes of each
  --encoder-selftest              whether the video encoder answers: about 5 s
  --menu-selftest[=APP]           the menus a device would get for APP, or for the app in front
  --pen-selftest                  what this Mac reads of an Apple Pencil's pressure and tilt
  --virtual-display-selftest      make one display of Sill's own and remove it; a rate and a size may follow (60 800x830)
  --help, -h                      this list
```

Sill.app's own program does the same with an argument that starts with two dashes (Sources/SillMenuBar/AppArguments.swift).
One dash is macOS's or a saved setting for that run (`-requirePairing NO`, `-SillLogFile PATH`) and is left alone.

```
Usage: Sill [ARGUMENT ...]

Sill for Mac, started from Terminal. Open it from Applications instead: it needs no arguments.

  --synthetic                     the Desktop is a moving test pattern, never the screen; no device's input is posted

These print or test something, then end:

  --pair-code                     show a pairing code here, from the Sill that is running (--pair-code --help says more)
  --no-qr                         with --pair-code: without the QR code
  --mcp                           an AI agent's way in: not in this version, so it says so and ends
  --encoder-selftest              whether the video encoder answers: about 5 s
  --menu-selftest[=APP]           the menus a device would get for APP, or for the app in front
  --virtual-display-selftest      make one display of Sill's own and remove it; a rate and a size may follow (60 800x830)
  --help, -h                      this list
```

## The commands

```
swift build -c release
swift run -c release SillHost              # nothing streams until the iOS app picks a window
swift run -c release SillHost Safari       # optional: preselect a matching window
swift run -c release SillHost --synthetic  # Desktop streams a test pattern; no Screen Recording needed
swift run -c release SillHost --encoder-selftest   # is the hardware encoder alive? 5 s, exits
swift run -c release SillHost --virtual-display   # picked windows stream from their own HiDPI display (off by default in the CLI; on in Sill.app)
swift run -c release SillHost --virtual-display-selftest   # create/destroy one display, report what sees it ([Hz] [WxH] after it: `60 800x830`)
Scripts/display-modes-probe/run.sh [--make] [WxH] [HZ]   # TEST ONLY, P2 (phase 2b): the dry run (nothing made) by default; --make is Noah's, on a Mac at rest, from Terminal.app (refused without a terminal and while a Sill runs): a display with the room both ways as its modes, switched in place and given new modes, each change's ID, mode, callback flags and its window's place; each verdict what the display did, read back
zsh Scripts/display-modes-probe/p2b/run.sh [--dry-run|--build] [WxH [HZ] [--other WxH]]   # TEST ONLY, P2b (2026-11-23), as Noah ran it: --dry-run (never builds) and --build (an agent's: through the heavy lock) for agents; the run itself is Noah's, from Terminal.app, Sill quit (refused otherwise): a turn and another device's shape by applySettings: on the live display, two cases, output in .build/display-modes-probe/p2b/
zsh Scripts/display-modes-probe/p2c/run.sh [--dry-run|--build] [WxH [HZ] [--room-alone]]   # TEST ONLY, P2c (2026-11-23), as Noah ran it: the turn in two steps (applySettings: alone, then the CoreGraphics switch), four cases; the same refusals, and --quarter-turn (the rotation setting) refused for good; output in .build/display-modes-probe/p2c/
zsh Scripts/display-modes-probe/p3/run.sh [--dry-run|--build] [--case N]   # TEST ONLY, P3 (2026-11-25), for Noah: the sizes an iPhone 15 Pro's pixel-for-pixel Virtual Desktop takes (589×1189, followed in place to 1101×589, 1077×448, 800×499 and back; 565×352, 1077×448 and 800×499 made as they are), each made for a few seconds, read back, removed; --dry-run (never builds) and --build (through the heavy lock) for agents; the run itself is Noah's, from Terminal.app, Sill quit (refused otherwise), about a minute and a half with its build; output in .build/display-modes-probe/p3/
zsh Scripts/display-modes-probe/p4/run.sh [--dry-run|--build] [--case N]   # TEST ONLY, P4 (2026-11-26), for Noah, after P3's result: where macOS keeps a small Virtual Desktop at 2x: 589×1189 followed in place through the shapes an iPhone's picture has with its controls showing (2.40:1 from 1383×576 to 1153×480, 1.60:1 from 945×589 to 821×512) and through 499×1189, 448×1077, 1600×448, 800×540, 754×784 and 800×800, then 1077×448 and 800×499 at 60 Hz and 1297×540 and 866×540 made as they are; --dry-run (never builds) and --build (through the heavy lock) for agents; the run itself is Noah's, from Terminal.app, Sill quit (refused otherwise), about a minute and a half with its build; output in .build/display-modes-probe/p4/
swift run -c release SillHost --direct-wireless   # also over peer-to-peer Wi-Fi (AWDL): devices without a shared network (off by default); rests while a device is connected another way
swift run -c release SillHost --audio       # Send Audio (a beta) for this run: the streamed app's sound to devices that play it (with --synthetic, a test tone; off by default; a device's Settings panel turns it on or off too)
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 .build/release/SillHost --synthetic --audio   # the test tone on loopback; sillclient.py PORT 8 desktop --hello=0.6 --audio counts it
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_AUDIO_END=3,0 .build/release/SillHost --synthetic --audio   # TEST ONLY: the tone ends by itself 3 s in and its next start fails: "Audio: trying the test tone again." 10 s after its start, then 20 s after that (#365)
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_AUDIO_SILENT=20@2 .build/release/SillHost --synthetic --audio   # TEST ONLY: the tone's chunks all zero for 20 s from 2 s on, as an app that plays nothing: sent for 10 s, then nothing until the tone is back (AudioQuiet)
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_AUDIO_ANSWER=never,ok .build/release/SillHost --synthetic --audio   # TEST ONLY: how macOS answers the tone's starts, one after the other: never, a number of seconds (over 2 is too late), ok; after the first no sound is asked for until another device connects or Send Audio is turned off and on; an answer at most 10 s late has it tried again by itself (AudioNoAnswer, #706)
Scripts/sound-check/run.sh                  # that on loopback: frames go on, one start for the connection, the log and the device's settings say why, a second device asks once more, and so does Send Audio turned off and on; a busy Mac's late answer, tried again, and a hung one's, not; a refused start's retry; the picture before the sound after an unlock (six synthetic hosts, about 2 min; needs the release build)
Scripts/audio/run.sh                        # the encoder-free sound harness and its gates (~7 min; no encoder, capture, speaker or device)
swift run -c release SillHost --remote      # the remote door for this run on any free port (--remote=PORT), a throwaway identity; the code and link print here
swift run -c release SillHost --remote --internet   # also admit paired devices from outside this Mac's networks and VPNs
swift run -c release SillHost --print-reachability  # the addresses a device would get away from home, then exit
swift run -c release SillHost --pairing     # the home door speaks TLS, pairing required, a throwaway identity; the code and link print here (with --remote, one pairing for both doors); --pair-cable: a device on the USB cable pairs by itself (Sill.app's Pair over the USB cable without asking), else it gets the code
swift run -c release SillHost --print-cable # what the cable rule reads on each interface, and whether the console is unlocked; read-only, then exit
swift run -c release SillHost --print-windows # this Mac's windows and Spaces, and what the devices' list makes of each: listed, in full screen, or left out and why (#456, #457, #422); no title printed, nothing captured or moved, then exit
swift run -c release SillHost --menu-selftest=TextEdit   # the menus a device would be sent for that app (a pid, or the start of its name), read once; read-only
swift run -c release SillHost --pen-selftest   # what AppKit reads from the tablet events Sill would post for a Pencil (docs/pencil-pressure-plan.md, H0), and the event clock's unit (a timestamp is CLOCK_UPTIME_RAW's nanoseconds); posts nothing
swift run -c release PenProbe                  # P0's tool: says what it would do; `--canvas` a window that draws what it receives; `--post-to-this-mac` POSTS three test strokes where the pointer is (a person runs it by hand at the Mac, never an agent)
python3 Scripts/sillclient.py PORT 5 none --pair-ask --then-code=$T/code --identity=$T/a   # a device's ask at a TLS home door, then the code the host printed (saved in $T/code)
python3 Scripts/sillclient.py PORT 8 desktop --set=bitrate=25000000@3 --expect=bitrate=25000000   # a device's settings change
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_STILL_AFTER=3 .build/release/SillHost --synthetic   # the Desktop still from 3 s on: a device's picture comes back only through its keyframe request
python3 Scripts/sillclient.py PORT 8 desktop --keyframe@3   # kind 44: "Keyframe for …" on the host, and the summary's "keyframes at" shows the one it brought
python3 Scripts/sillclient.py PORT 20 desktop --recording@2 --recording-off@13 --expect=recordings=1   # a device recording the stream (#284): the host's "Recording: sillclient started recording the stream." at 2 s and "… stopped …" at 13 s (at most a line every 10 s per connection, the changes between counted, one as it closes), recordings=1 in each list
Scripts/mac-keys-check/run.sh           # the keys the Mac does itself (kind 67) on loopback: synthetic hosts one after the other, whose keys only say what they were asked ("Test key: would play on Studio Display."), about a minute, inside the heavy lock, after swift build -c release; one device by hand, paired: sillclient.py PORT 5 none --tls --identity=ID --mac-key='shortcut?@1' --mac-key=soundOutput@2; the CLI's --no-device-shortcuts is Devices Can Run Your Shortcuts off; TEST ONLY, a synthetic host's SILL_TEST_KEY_HOLD=8 opens a folder 8 s late, as behind a question of macOS's
Scripts/app-dates-check/run.sh          # the Apps list's sorts by date (kind 63) on loopback: two synthetic hosts one after the other, under 20 s, inside the heavy lock, after swift build -c release; one device by hand: sillclient.py PORT 5 desktop --app-dates=used@1 --app-dates=updated@2
python3 Scripts/sillclient.py PORT 10 desktop --nerd-stats --nerd-stats-off@6   # Stats for Nerds (kind 58): the hello says stats 1, the ask at once, the stop at 6 s; the window list's stats=1, the first figures printed, and the summary's MACSTATS line (how many, when, the last). --nerd-stats-ask asks without the hello's stats (none come), --nerd-stats-on@T asks again
Scripts/connection-check/run.sh         # the Connection Test's loopback gate (docs/connection-test-plan.md): two synthetic hosts, each under a minute, inside the heavy lock, after swift build -c release
Scripts/stats-check/run.sh              # Stats for Nerds' loopback gate (docs/stats-plan.md): one synthetic host, four devices at once, under a minute, inside the heavy lock, after swift build -c release
python3 Scripts/speed-record/run.py FOLDER [--noise | --page]   # the nightly speed record: seven loopback test hosts, one a quality, on the SOFTWARE encoder with SILL_TEST_PATTERN=noise; first picture, frame age, encode time, bytes a frame and frames a second into FOLDER/speed.tsv, its page speed.html, and what changed past the noise (--noise first, five passes, ~9 min; a night three, ~6 min); FOLDER outside the repository; inside the heavy lock, no device streaming, after swift build -c release --product SillHost
SILL_HEAVY_SLOT=A tools/heavy.sh "…" -- python3 Scripts/frame-check/run.py OUT [case …]   # the picture against the screen (docs/frame-pace-plan.md) in the agents' Duo simulator: the app's own frame test, and sessions with a stand-in Mac on 127.0.0.1 at 60 and 120 frames a second (Scripts/frame-check/feed, software-encoded once beforehand; build.sh builds it)
/usr/local/bin/python3 Scripts/menu-icon-check/live.py OUT   # TEST ONLY, after swift build -c release: the menu bar icon follows a paired test device's app icon (#495): two clients paired on loopback, then the bare SillMenuBar --synthetic (its status item shows for under 30 s at a time; about a minute; a Python with TLS 1.3, not /usr/bin/python3)
python3 Scripts/sillclient.py PORT 10 none --tls --identity=$T/a --app-icon=retroBlue,houseplant@4   # a paired device whose app icon is Sill Blue, and Houseplant from 4 s on: "Menu bar icon: …" in the bare app's log
Scripts/recording-check/run.sh [case …]   # the recording rig (#284): StreamRecorder records a loopback test host's stream on this Mac (ten cases, about 6 minutes, inside the heavy lock; after swift build -c release); moviecheck reads every movie
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_STILL_AFTER=3 SILL_TEST_KEYFRAME_IGNORE=1 .build/release/SillHost --synthetic   # the first keyframe request ignored, as a Mac from before kind 44 ignores every one: the device asks again 4 s later
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_DESKTOP_FAIL=2 .build/release/SillHost --synthetic   # the first 2 Desktop starts fail, as ScreenCaptureKit's did on 2026-10-28 (1: the host's one more try streams; 2: a device asks again 10 s later)
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_LOCK_IGNORE_MAC=1 SILL_TEST_CAPTURE_STOP='3:-3821,hang*12' .build/release/SillHost --synthetic   # TEST ONLY: the test pattern's next starts follow a script, as macOS's capture can go (SECONDS:CODE runs, then stops by itself with that ScreenCaptureKit code; start:CODE fails; hang never answers, waited 1 s; ok runs; each with *N): the host starts again what streamed 0.25, 1, 2, 4, 8 and 15 s after, then gives up, saying why (CaptureRestart)
Scripts/tls-check/build.sh && Scripts/tls-check/live.py OUT [N]   # which key-exchange group a session's TLS negotiates (docs/post-quantum-plan.md, step 1(a); after swift build -c release, inside the heavy lock): one synthetic host on 127.0.0.1 (--pairing, SILL_TEST_REQUIRE_PAIRING=0, SILL_TEST_BACKOFF_SECONDS=0.001, its identity in OUT), a relay in front of its home door that reads both hellos, N connections a case (default 20) of RemoteTLS's client as the device makes it and of `openssl s_client` (OPENSSL, else /opt/homebrew/bin/openssl, 3.5 or later; skipped without one) offering other groups; the host's own "Home door: key exchange" lines checked against the wire; OUT/connections.jsonl, one line a connection
Scripts/identity-check/build.sh && Scripts/identity-check/live.py OUT   # the post-quantum identity on the Mac's side (docs/post-quantum-plan.md, step 3; after swift build -c release, inside the heavy lock): one synthetic host on 127.0.0.1 (--pairing, two test devices already in its trust list, its own test directory) and devices that enroll, prove, show another key (alone and beside the real device), replay a proof or send the Mac's own back, move, say nothing, or leave the proof out; then a second host whose own key cannot be used, then is gone, and no connection makes another; each under a minute, no test key outside OUT
Scripts/identity-check/matrix.py OUT BIN [versions|moments|systems|roads]   # the same with every version on the other side (/usr/local/bin/python3: OpenSSL 3; inside the heavy lock): BIN holds host-VERSION (that version's SillHost) and device-VERSION (`Scripts/identity-check/old.sh v0.6.1 BIN/device-0.6.1`: a device with that version's own StreamProtocol; `.` is this tree), "head" the build under test; synthetic hosts on 127.0.0.1, each under a minute, the key exchange read off the wire; a verdict line a case, OUT/table.md the table
Scripts/capture-check/live.py OUT [system|person|stopping|hang|recovers|wake|locked|away|all]   # the restart's gate: synthetic hosts on loopback, each under a minute (~3 min in all; nothing captured, woken or posted)
python3 -I Scripts/capture-check/macos.py --last 8h   # reads macOS's own log and Sill's afterwards: each start and stop the capture service was asked for, which stood still, where and for how long (--start/--end, --all, --steps; --save FILE the same day, macOS drops its lines after about 8 hours; Scripts/capture-check/README.md)
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_POINTER_PATH=$T/path .build/release/SillHost --synthetic   # a scripted pointer on the test pattern, on 127.0.0.1 alone, never the hardware encoder
python3 Scripts/sillclient.py PORT 6 desktop --pointer --move=0.25,0.25@3   # each kind 26 as it arrives; input goes only to a --synthetic host
SILL_TEST_INPUT_LOG=1 SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_POINTER_PATH=$T/path .build/release/SillHost --synthetic   # prints each event a dry run would post ("Test input: key 49 up (none)")
python3 Scripts/sillclient.py PORT 3 desktop --input='{"key":{"hidUsage":44,"down":true,"modifiers":1048576}}@1' --input='{"key":{"hidUsage":44,"down":false,"modifiers":1048576}}@1.05' --tap=0.5,0.5@1.5   # an older device's Spotlight key, then a tap
python3 Scripts/sillclient.py PORT 5 desktop --pen=hover,0.3,0.5@1.5 --pen=down,0.3,0.5,0.2@2 --pen=move,0.4,0.5,0.8,1.0,0@2.2 --pen=up,0.4,0.5@2.4 --pen=leave@2.6   # an Apple Pencil's stroke (kind 45) to that host: the input log lists the pen entering, each point's pressure and tilt, the pen leaving
python3 Scripts/sillclient.py PORT 5 desktop --pen=down,0.3,0.5,0.2@2 --pen=move,0.31,0.5,0.4,1.0,0,4.2@2.3 --pen=move,0.32,0.5,0.5,1.0,0,8.3@2.3 --pen=up,0.32,0.5,0,1.0,0,12.5@2.3   # the stroke clock: three points sent 0.3 s late in a burst, each logged "timed … ms back" by its own MS (SILL_TEST_PEN_CLOCK=arrival on the host: none)
python3 Scripts/sillclient.py PORT 6 desktop --key=80,1.2@2   # ← held 1.2 s (pinging four a second, as a device): with the input log, "Test input: key 123 down (none)", repeats from 0.5 s on ("… repeat (none)", 30 a second on this Mac), then its up
python3 Scripts/sillclient.py PORT 3 desktop --input='{"key":{"hidUsage":100,"down":true,"modifiers":524288}}@1' --input='{"key":{"hidUsage":100,"down":false,"modifiers":524288}}@1.05'   # ⌥ with the ISO keyboards' Non-US \ (a Spanish keyboard's ⌥º, the backslash): "Test input: key 10 down (option)" (ISOKeys; a host before dropped it); its window lists print keyRepeat=2
Scripts/keyboard-check/live.py OUT     # TEST ONLY: seven synthetic hosts on loopback with the input log: a hover's and a drag's travel (#481), ⌃←, right ⌥Space as ⌘Space and Hyper K as a keyboard's events (#549), and the iPad's keyboard switched to English and to Chinese on input sources of the host's own (#482), each as it would be posted; then `held`: in each of Caps Lock's four choices a P held after a Caps Lock that made capitals and after a switch to English, as the scripted iPad of Tests/checks/keyboard-switch sends it now and as it did before, and how often the host repeated it; then a sideways swipe with its coast and which way its fingers went (#334) (needs .build/release/SillHost, and for held Tests/checks/keyboard-switch/run.sh run once; ~2 min; `live.py OUT held` or `swipe` runs that part alone)
python3 -I Scripts/keyboard-check/macos.py --last 2h   # reads macOS's own log and Sill's afterwards: the app in front, the text cursor, where keys went (counted, never named) and what Sill told the device, with --device keyboard-flash.log on one clock with the device's record (Scripts/keyboard-check/README.md)
.build/checks/keyboard-switch/check --script automatic capitals   # what the scripted iPad sends in one scene (automatic|mac|hyper|device, then capitals|toLatin|toChinese|plain, then "before" for #534's wait), as "seconds<TAB>JSON" lines for sillclient.py --input
SILL_TEST_INPUT_LOG=1 SILL_TEST_INPUT_SOURCES='{"sources":[{"id":"abc","name":"ABC","languages":["en"],"latin":true},{"id":"py","name":"Pinyin","languages":["zh-Hans"],"latin":false,"method":true}],"current":"py","capsLock":true,"shortcut":"49:0x40000"}' … .build/release/SillHost --synthetic   # TEST ONLY, a synthetic host alone: the input sources a device's keyboard switches there, never this Mac's (InputSourceSwitch.testTable; "method" for an input method, else a layout; "shortcut":"off", or left out for a Mac that does not say); without it a synthetic host has none
python3 Scripts/sillclient.py PORT 4 desktop --input='{"inputSource":{"language":"en-US"}}@1' --input='{"inputSource":{}}@2'   # a device's keyboard switched to English, then its Caps Lock alone: "Input source: a device's keyboard is now en-US: ABC (key 49, control)" and the shortcut's events
Scripts/special-keys-check/live.py OUT # TEST ONLY: two synthetic hosts on loopback with the input log, the second one locked: each icon of an Apple keyboard's function row from a device (#297), ⇧⌥ with the volume, a plain F5 and a name nobody knows, as they would be posted ("Test input: key 177 down (none)", "Test input: button 0 down (none)"); each list prints specialKeys=1, a locked one none (needs .build/release/SillHost; ~15 s)
python3 Scripts/sillclient.py PORT 3 desktop --input='{"specialKey":{"name":"playPause","modifiers":0}}@1'   # one press of the function row as its icon says, to a --synthetic host on this Mac
Scripts/laptop-keyboard-check/live.py OUT   # TEST ONLY: seven synthetic hosts on loopback, each told one of macOS's installed layouts to read (SILL_TEST_LAYOUT=com.apple.keylayout.French, never selected): what its window list says the keys type (keyLegends=, nothing for a US layout or while locked), then keys as Sill's own keyboard in the laptop pose sends them (#403), as they would be posted (needs .build/release/SillHost; ~1 min)
Scripts/iso-keys-check/live.py OUT     # TEST ONLY: one synthetic host on loopback with the input log; ⌥º from a device of 0.6.2, ⌘ with it, ⌥ with Non-US #, and a backslash typed as text with ⌥ held, each as it would be posted (needs .build/release/SillHost; ~10 s)
SILL_TEST_TEXT_FOCUS='field 0.1,0.1,0.4,0.05;password 0.1,0.3,0.4,0.05;@6 1' SILL_TEST_POINTER_PATH=$T/path SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 .build/release/SillHost --synthetic   # TEST ONLY: text fields made up on the test pattern, in place of this Mac's focus, which a test host never reads (kind 64, Keyboard for Text Fields): each a kind (field, password, area, readonly, silent; search, code, mends, one that turns "teh " into "the " by itself, and completes, an address bar that finishes "hel" as hello.example and selects what it added) and its place as fractions of the picture, and "@S N", the cursor moved to the Nth by the app itself at S seconds (0: none), and "+S word", typed at the Mac itself then; a click in one moves the cursor there 0.1 s later (the pointer path is what lets clicks land)
python3 Scripts/sillclient.py PORT 10 desktop --text-focus --tap=0.2,0.12@2 --text-focus-off@6   # Keyboard for Text Fields (kind 64) against a host as above: the hello says textFocus 1; each kind 64 printed ("tap":true for this client's own click in a field), the summary's TEXTFOCUS line all of them; the stop at 6 s, --text-focus-on@T the switch on again; the window list's textFocus=1
python3 Scripts/sillclient.py PORT 8 desktop --text-focus --text-places@1 --tap=0.2,0.12@2 --input='{"text":"I saw teh"}@3' --correct='{"after":" teh","backspaces":2,"text":"he ","otherwise":" "}@4'   # Autocorrect and Suggestions (docs/steps/2026-12-27-ios-suggestions.md): asks for the kind of place, then a checked correction (kind 56); typed only while the text before the cursor ends with "after", else "otherwise" alone and {"dropped":0} back; with "blind":true a word picked on the device (Word Suggestions), typed unchecked where the field cannot be read (silent)
defaults write me.saffer.sill.mac SuggestionsOffApps -array-add com.example.editor   # an app whose text is code, for Autocorrect and Suggestions on every device (SuggestionsOnApps: one that is not, though Sill's list says so; bundle identifiers, TextPlacePolicy.Lists). Read as a device turns the switch on or connects
Scripts/focus-check/live.py OUT        # TEST ONLY: Keyboard for Text Fields' and Autocorrect and Suggestions' Mac side on two synthetic loopback hosts and a locked one (~65 s), after swift build -c release, inside the heavy lock
Scripts/typed-keys-check/live.py OUT   # TEST ONLY: one synthetic host on loopback with the input log; typed text ("Hello, World! é 你好 😀 @#€", "WORD", "A⏎b", "x" with ⌘ held) as it would be posted on this Mac's layout: each key down's string on a line before it ("Test input: typing "H""), Shift's own key around capitals, a verdict per rule, OUT/posted.txt (needs .build/release/SillHost; ~10 s)
Scripts/typed-keys-check/row.py OUT    # TEST ONLY: one synthetic host on loopback with the input log; a scripted session with the key row's shift locked, tapped and let go and its ⌘ locked, made by the device's own rule (run Tests/checks/row-typing/run.sh first), a verdict per key as it would be posted (needs .build/release/SillHost, or SILL_KEYS_HOST=<another build's>; ~8 s)
python3 Scripts/sillclient.py PORT 8 none --gesture=swipeUp@3 --gesture=swipeDown@4   # a synthetic host logs "Gesture from …: swipe up → Mission Control (shortcut 108: key 160, fn) (not posted: a test host)"
SILL_TEST_BATTERY='57;57;58,charging;none' SILL_TEST_NO_SCREEN=1 SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 .build/release/SillHost --synthetic   # TEST ONLY: the Mac's battery as these steps say, one every 2 s, never this Mac's read (MacBatteryWatch): "57", "57,charging", "57,lowpower" (the Mac in Low Power Mode), "57,charging,lowpower", "none" (no battery), "unknown" (nothing said); each window list carries it and a change sends the list again (sillclient.py prints battery= and the second)
SILL_TEST_LOOPBACK=1 SILL_TEST_HOTKEYS='108=off,173=off' .build/release/SillHost --synthetic   # TEST ONLY: the gestures read this table (over macOS 27's own; `defaults` alone) instead of this Mac's shortcuts
swift run -c release SillHost --no-clipboard  # share nothing of the clipboard with devices (on by default, as in Sill.app)
swift run -c release SillHost --no-clipboard-images   # the clipboard's text alone: the lists say clipboard 1, no image read, sent or taken (images on by default, as Sill.app's Include images)
swift run -c release SillHost --pairing --name=Studio   # this Mac's name for Sill for this run (Settings › General's Name in Sill.app; docs/names-plan.md): kinds 2, 18 and 20, the link and the Bonjour name (a test registration's too); at most 63 bytes
swift run -c release SillHost --pairing --no-files   # take no files from devices (on by default with an identity; docs/files-plan.md)
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_FILES_DIR=$T/files SILL_TEST_FILES_LOG=1 SILL_TEST_FILES_PICK=$T/a.pdf SILL_TEST_FILES_OFFER="2 $T/b.mov" .build/release/SillHost --synthetic --pairing   # TEST ONLY: files on a test host (its own folder, never ~/Downloads; each decision logged, sizes never names; SILL_TEST_FILES_FREE=<bytes> the free space read); a device's pick answered with a.pdf, no Open panel (the list says files 2); one line says on which display the panel would be; SILL_TEST_FILES_PICK_WAIT=<s>|none answers it after s seconds or never, the Desktop shown for it meanwhile and the device told; SILL_TEST_FILES_PICK_VIEW=window:<display id>|staged|nothing[,dark] says what streams (with SILL_TEST_DISPLAYS' ids, 101 on: docs/files-plan.md §7.5); b.mov offered 2 s after a device whose hello takes files connects, as Sill's menu would. python3 Scripts/files-check/live.py OUT all runs the gates H3 to H6 against such hosts, OUT pickplace the panel's place
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_SYNC_DIR=$T/mac SILL_TEST_FILES_LOG=1 .build/release/SillHost --synthetic --pairing   # TEST ONLY: the Sill Folder on a test host (docs/files-sync-plan.md), in $T/mac whatever the switch says; its index in $T/mac.index, removed files in $T/mac.removed (never the Trash); each round logged as "Test sync:" with counts. A test client plays the device: Scripts/sillclient.py PORT 40 none --tls --identity=ID --sync-dir=$T/dev --sync-until-still. python3 Scripts/files-check/live.py OUT sync runs the gate: four runs with changes on both sides between them, then a hostile device
defaults write me.saffer.sill.mac SillControllerLog -bool true   # Noah, while he tries a game: Sill.app's log says each button, the D-pad and the sticks of every player's controller as a game reads them, as they change ("Controllers: player 1: LB down (button 7)", "… LB up after 1.24 s (button 7)", "… Menu (Start) down (button 12)", "… LT down", "… LT up after 0.31 s, as far as 1.00", "… D-pad up right (hat 2)", "… left stick 0.42 −0.10 · right stick 0.00 0.00 · LT 0.00 RT 1.00", the values four times a second at most); looked at once a second, never while this Mac is locked (PadWatch); `defaults delete me.saffer.sill.mac SillControllerLog` stops it
defaults write me.saffer.sill.mac SillControllerIdentity xboxboth   # for trying things; nobody needs it: which controller Sill.app makes (docs/game-controller-plan.md §3b, §3c). Without the key, or for a word it does not know, `xboxbluetooth`, and `xboxboth` in its place where macOS still does not call the connection Bluetooth (one line in the log says so). A word set by hand is obeyed as it is: `xbox` (the Xbox Wireless Controller over Bluetooth, 045E:0B13, which macOS reads and Steam does not), `xboxboth` (the same, each state sent as on a cable too), `xboxbluetooth` (the same as `xbox`, macOS asked again to call its connection Bluetooth, which Steam reads), `playstation` (a DualShock 4 on a cable, 054C:09CC), `plain` (Sill's own, 1209:0001); the controllers there are made again within a second; the log says which, and what macOS calls the connection ("Controllers: player 1’s is Sill controller (xboxboth, 045e:0b13, connection Virtual)."); `defaults delete me.saffer.sill.mac SillControllerIdentity` goes back
swift Scripts/pad-check/gc-listen.swift [SECONDS]   # what macOS's Game Controller framework hands an app: each controller, button and stick, with the clock ("05:10:02.114 macOS: Button A down"); listens only
clang -O1 -o /tmp/sdl-listen Scripts/pad-check/sdl-listen.c && /tmp/sdl-listen [SECONDS] [LIBRARY]   # what Steam's own library (its libSDL3.dylib, loaded into this small program; Steam neither started nor changed) reads of the same controller, and the connection and driver it took it for ("Steam's library: a down"); not Steam Input itself: what Steam makes of a button afterwards is not seen
open -a Safari Scripts/pad-check/see.html   # every button, trigger and stick a browser on this Mac reads of a controller, lit as it is pressed, with the ones still to press named: a controller tried in a minute without a game
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_LOCK_IGNORE_MAC=1 SILL_TEST_PADS=log .build/release/SillHost --synthetic --pairing   # TEST ONLY (the gate: python3 -I Scripts/pad-check/live.py OUT [intact|rules|combined|rates|all], SILL_PAD_HOST=<another build's SillHost> for a "before"): game controllers on a test host (docs/game-controller-plan.md): no controller is ever made on a synthetic host; `log` prints each report it would hand macOS ("Test pads: player N report <hex> at <wall clock>") with the switch on, `off` the same with the switch off, `cannot` a build without the entitlement (the list says gamepads 0, devices hear notReady). sillclient.py --pads (the hello's gamepads, each type 4 printed "pads: {json}"), --pad=SLOT,HELD,TAPPED,LX,LY,RX,RY,LT,RT@T, --pad-script=FILE, --pad-list=JSON@T and --raw55=HEX@T drive it. python3 -I Scripts/pad-check/live.py OUT all runs the gates (each report as computed and within 50 ms; the watchdog, unpaired, off, unable, locked, older clients, no identity, junk)
python3 -I Scripts/lost-check/live.py OUT   # what goes nowhere, each way a synthetic host can lose it: its counter and its one line ("Where input goes nowhere", below), after swift build -c release; five loopback hosts, under a minute and a half
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_LOCK_IGNORE_MAC=1 SILL_TEST_NATIVE_TOUCH=log .build/release/SillHost --synthetic   # TEST ONLY (the gate: python3 -I Scripts/touch-check/live.py OUT): native touch on a test host, which never makes a touchscreen: `log` prints each report it would hand macOS ("Test touch: report [1 down 0.2500,0.5000] 64 bytes"), `refuse` has every touchscreen turned away, `cannot` is a build without the entitlement. sillclient.py PORT S desktop --raw57=HEX@T sends a TouchFrame's JSON
defaults write me.saffer.sill.mac SillNativeTouchTitleBar -string click   # Noah, a trial (docs/steps/2026-12-26-native-touch-ghost.md): a single finger that lands at the top of a window (title bar, toolbar, tab strip) goes as a mouse click, drag or right click in place of a touch (`touch.titleClick`; `touch.titleNone` where the device took it back), so that macOS cannot begin its window drag without a finger there; a finger on the window's own close, minimize, zoom or full-screen button stays a touch, so they grow under it (the line after its lift says "…'s top, on its close button: …"; where the buttons could not be read it is a click, and "went as a click; where the window's buttons are could not be read."); `touch`, or nothing set, is as before. Read at every landing, so it changes while Sill runs; the log says the choices as they change ("Native Touch: a finger in the top 52 pt of a window: click; after a tap there: off.") and each finger it took ("Native Touch: a finger 23 pt under Google Chrome's top went as a click.", `touch.titleClick`); `defaults delete me.saffer.sill.mac SillNativeTouchTitleBar` goes back
defaults write me.saffer.sill.mac SillNativeTouchTitleBarPoints -int 52   # how deep that top is, in points, 1 to 200; 52 unless set. It is also where the log says, 60 ms after each lift, what macOS says of the mouse buttons ("Native Touch: after a tap 23 pt under Google Chrome's top: macOS says buttons down: left (session), none (HID), none (AppKit); the window stays.")
defaults write me.saffer.sill.mac SillNativeTouchGhostCure -string click   # the other trial: 60 ms after a tap there that went as a touch, one click in an empty stretch of the menu bar (`touch.ghostClick`), or none and why ("Native Touch: nothing done after the tap …", `touch.ghostNot`); `activate`: no click, Finder is made active and the app again (`touch.ghostActivate`); `off`, or nothing set: nothing. Never while this Mac is locked; read and put back as the one above
python3 -I Scripts/touch-check/why.py --last 30m   # Native Touch stopped clicking: START HERE, the same day (macOS drops its lines about fingers within two days). Sill's log and macOS's together: how many fingers Sill handed over, macOS heard and an app was given, and where each lost one was lost: taken away by macOS, dropped by Sill (which counter, when), never heard, taken back by the device, or sent as a click (--start/--end; --save FILE keeps the lines read, --from FILE reads them; --selftest is part of Tests/checks/native-touch). Sill's log also says as a device asks for the touchscreen or no longer does ("Native Touch: My iPhone asks for it.") and as the touchscreen goes for want of one
python3 -I Scripts/touch-check/macos.py   # Native Touch stopped clicking: what macOS made of each touch of the last 15 minutes, from its own log on this Mac (`--last 2h`, `--start "2026-12-26 02:18:00" --end "2026-12-26 02:21:00"`, `--all` for a line a touch); it only reads, asks no permission and sends nothing. "GHOST" is a window drag macOS began after the finger had lifted, during which it takes touches away from apps (docs/steps/2026-12-26-native-touch-stops.md); --selftest is part of Tests/checks/native-touch
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_SYNC_DIR=$T/mac SILL_TEST_SYNC_FLAT=1 .build/release/SillHost --synthetic --pairing   # TEST ONLY (docs/files-sync-plan.md §11): with SILL_TEST_SYNC_DIR, the list says sync 1 and every round is the top level alone, as a Mac before folders inside the Sill Folder. Without it a test host says sync 2, and with a client whose hello says 2 (Scripts/sillclient.py --sync-dir=DIR; --sync-flat plays a device before folders: sync 1, the top level) the folders inside DIR sync too. python3 Scripts/files-check/live.py OUT syncdeep runs the folders' gate: four runs (folders made, renamed, moved and deleted on both sides between them; the fourth against SILL_TEST_SYNC_FLAT), then a hostile device's paths, 300 folders and offers
swift run -c release SillHost --off-console-view   # show this account while another user is on the screen (off by default, as in Sill.app's Settings › Devices): docs/off-console-plan.md
swift run -c release SillHost --virtual-display --no-headless-display   # no display of Sill's own when this Mac has no working screen (on by default, as in Sill.app's Settings › Virtual Display; PR #200)
swift run -c release SillHost --virtual-display --no-fill-picture   # a window whose app won't make it as small as the device's picture comes with black bars, as before Fill the Picture (#518; on by default, as in Sill.app's Settings › Displays); a device can turn it on and off for the run (`sillclient.py --set=fillPicture=1@3`)
swift run -c release SillHost --virtual-desktop[=device|main|WxH@S[:HZ]]   # the Virtual Desktop for this run (off by default, as in Sill.app's Settings › Displays): the Desktop's last stop, by default the device's size and rate, else the main display's mode, a size of Sill for Mac's list (1920x1080@2…) or one of your own in points at 1x or 2x (2752x2064@2: 5504 × 4128 pixels, Retina), and :24 to :120; a size over the largest current iPad's budget (5504 × 4128 at 120 Hz, or as many pixels a second) exits 2 with its sentence; the AppKit loop as --virtual-display; it makes a display: never while Noah streams, never by an agent on this Mac
swift run -c release SillHost --virtual-desktop --virtual-desktop-wait=30   # the Virtual Desktop stays 30 s once the devices that showed it are gone, for this run (5 s by default; Sill.app's is 30 s since 2026-12-26, Settings › Displays, Keep it after your device disconnects): "Virtual Desktop: the devices that showed it have been gone for 30 s; removed it."; a value it doesn't know is refused before anything starts; a test host's SILL_TEST_VD_GRACE still wins
swift run -c release SillHost --virtual-desktop --virtual-desktop-only-while-shown   # the Virtual Desktop goes its wait after no device shows it, though its device stays connected, for this run: the rule until 2026-12-24 (off by default, as in Sill.app's Settings › Displays, Remove it when no device shows it): "Virtual Desktop: no device has shown it for 5 s; removed it."
swift run -c release SillHost --virtual-desktop --hdr=hdr   # Color, HDR (HDRPolicy; it is sent in PQ), for this run, on the Virtual Desktop and on the Mac's own screens that are HDR with the windows on them, while every connected device's screen shows HDR; SDR (--hdr=sdr) without it, as in Sill.app's Settings › Displays; a paired device can change it for the run
swift run -c release SillHost --virtual-desktop --no-virtual-desktop-apps   # an app picked from a device's Apps list while it shows the Virtual Desktop is picked as before for this run (Open Apps on the Virtual Desktop is on by default, as in Sill.app's Settings › Displays: such an app opens there and the devices stay on it; a paired device's Settings turns it off and on; 2026-11-29)
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_PRIVACY_GRACE=5 .build/release/SillHost --synthetic --lock-after-session   # TEST ONLY dry run of Lock this Mac when the last device leaves (=away, =nosleep, =away,nosleep for its two switches): "would lock", nothing locked; only Sill.app itself ever locks (SILL_TEST_PRIVACY_DISPLAYS, SILL_TEST_PRIVACY_NO_SYMBOL; with SILL_TEST_HEADLESS=<file> a Mac with no screen, whose only display is the one Sill says it made; /usr/local/bin/python3 Scripts/privacy-check/live.py OUT all: the cases that pair need TLS 1.3)
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_LOCK_IGNORE_MAC=1 SILL_TEST_LOCKED_FILE=/tmp/sill-lock SILL_TEST_INPUT_LOG=1 .build/release/SillHost --synthetic --pairing --let-devices-unlock   # TEST ONLY Let devices unlock this Mac (kind 51, docs/unlock-biometric-plan.md): a paired test client's `sillclient.py --tls --unlock=PASSWORD@T` is typed at the test screen only while the file says 1 (a dry run: "Unlock from …: typed its password at this Mac's lock screen.", then, with SILL_TEST_INPUT_LOG alone, "Test input: the unlock was N key events in X ms", never the keys); without the flag every request is refused as off and the lists leave `unlockTyping` out; a test password only, never a real one; `Scripts/lock-check/live.py OUT unlock` runs it all
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 .build/release/SillHost --synthetic --lock-after-session --lock-wait=5   # TEST ONLY dry run with Wait before locking at 5 s (30 s by default, as in Sill.app's Settings › Devices; 2026-12-08): "locks in 5 s" after a device that left, "the last device’s connection dropped; this Mac locks in 30 s" after a drop; a value it doesn't know is refused before anything starts; a test host's SILL_TEST_PRIVACY_GRACE replaces both waits
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_PASTEBOARD=me.saffer.sill.test.x SILL_TEST_CLIPBOARD_LOG=1 .build/release/SillHost --synthetic   # the clipboard on a pasteboard of its own (never this Mac's), each decision printed with sizes
SILL_TEST_DISPLAYS='Built-in Retina Display:1512x982@2:120:0,0;DELL U2723QE:2560x1440@1:60:1512,0' SILL_TEST_NO_SCREEN=1 SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 .build/release/SillHost --synthetic   # TEST ONLY: the Desktop's stops in place of this Mac's (DesktopDisplays): the test pattern at the shown stop's size with its number and name, kind 47 steps, nothing read, posted or warped
python3 Scripts/sillclient.py PORT 10 desktop --fps=120 --next-display@3 --expect=desktopDisplay=2   # step to the next stop (kind 47, only to a --synthetic host on this Mac); each list prints desktopDisplays=, desktopDisplay= and names=
Scripts/harness-photos.sh CASES   # with a case's `-SillDesktopDisplays 3,2` (stop 2 of 3; `-SillActive desktop` for the dots) or `3,3,v` (the last stop the Virtual Desktop: the dashed screen over "Virtual"; the first dot with `-startOnVirtualDesktop 1`), `-SillDesktopDisplayNames 'A|B|C'` names them
SILL_TEST_NO_SCREEN=1 SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 .build/release/SillHost --synthetic   # TEST ONLY: ScreenCaptureKit never asked (no window list, no thumbnails), so a host an agent runs asks macOS for no screen recording
SILL_TEST_MIC_SINK=file:$T/mic.wav SILL_TEST_MIC_LOG=1 SILL_TEST_REMOTE_DIR=$T/remote SILL_TEST_NO_SCREEN=1 SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 .build/release/SillHost --synthetic --pairing   # TEST ONLY: a test host's Sill Microphone (docs/microphone-plan.md): it takes paired devices' microphones (kind 48) as if Sill Microphone were set up and Use iPhone and iPad microphones on, and writes exactly what Sill Microphone would hear to the WAV (48 kHz mono float; "Test microphone: the file's sample 0 is at …"), or with `dry` only counts it (mic.dry); SILL_TEST_MIC_APP=<file> (`0` or no file: no app reads Sill Microphone; else one does) and SILL_TEST_MIC_SETUP=<file> (`missing` or `notloaded`: not set up), each read four times a second; SILL_TEST_MIC_ENGINE=runs|stops|keepsStopping|stands (its sound engine says 0.1 s after each start that its configuration changed, as the real one does: docs/microphone-plan.md §16; mic.engineStarts, mic.engineRestarts); nothing played, no audio device opened
Scripts/mic-check/build.sh $T/tools && python3 Scripts/mic-check/live.py $T all   # the microphone's gates against such hosts, each under a minute (a release SillHost first): paired test clients send the tone's packets (sillclient.py --mic=FILE@T, --mic-claim@T, --mic-end@T, --mic-flood@T, --mic-formats=N@T, --raw48=HEX@T, --expect-mic=STATE; only to a --synthetic host on this Mac) and analyze finds each click in the WAV; `engine` counts the recordings a device starts, MIC_HOST=<another build's SillHost> for a "before"
/usr/local/bin/python3 Scripts/security-check/live.py $T [unlock|size|listings|names|all]   # TEST ONLY: a hostile device against such hosts, each under a minute (a release SillHost first; a Python whose ssl has TLS 1.3): megabytes for a password, a camera format that lies about its picture, the fullest listing of the Sill Folder over and over, another name in every report; SILL_SECURITY_HOST=PATH another build's SillHost for a "before". A hostile Mac is Tests/checks/mac-trust/run.sh's, over the same TLS
Tests/checks/mic-plugin/run.sh && Tests/checks/mic-setup/run.sh   # Sill Microphone, the plug-in, against a stand-in Host (clang; nothing loaded into the audio server), and its setup's states, words and scripts (nothing run as root); each with --mutants
SILL_SIGN_IDENTITY=- Scripts/make-app.sh   # (no --install, never opened) a Sill.app with Sill Microphone.driver in Contents/Library/Audio, signed ad hoc, to read `codesign --verify --strict --deep` and the driver's slices; remove it after (lsregister -u, then rm -rf .build/Sill.app)
SILL_TEST_ETHERNET=none@0,127.0.0.1@10,none@20 SILL_TEST_SERVICE_TYPE=_silltest._tcp SILL_TEST_REMOTE_DIR=$T/remote SILL_TEST_NO_SCREEN=1 SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 .build/release/SillHost --synthetic --pairing   # TEST ONLY: what a test host says of its Ethernet in its Bonjour record (`e`, EthernetOffer), from each second on, or one address from the start (`127.0.0.1`): this Mac's own network is never read, and a session that comes in at that address counts as on its Ethernet (kind 16's cameInOn, sillclient's `in=ethernet`)
Scripts/direct-check/live.py $T   # Direct Wireless Connection resting while a device is connected, on synthetic loopback hosts with no Bonjour service (never AWDL; a release SillHost first)
Scripts/direct-check/hop.py $T [en0] [--dns-sd]   # NEVER for an agent: turns this Mac's AWDL on and pings the router for 95 s, to see its Wi-Fi pause while Direct is offered and stop while it rests
Scripts/ethernet-check/live.py $T   # that record as a device's browser hears it, opened with a paired device's key, on three such hosts (`dns-sd -L` under the test type; a release SillHost first)
.build/release/SillMenuBar -SillRenderPreviews $T/p   # the bare binary: pane-language-<en|ja>-* (General's Language row, which pane-general-* has too), card-ethernet-* (a device come in on this Mac's Ethernet), pane-microphone-<off|unavailable|missing|notLoaded|old|setUp|installing|failed>-*, pane-permissions-microphone-<state>-*, pane-permissions-folders-<new|mixed|opened|asking>-* (the Open key's folders), card-microphone-* (a device's microphone in the menu); -SillSetAfter '<s> deviceMicrophone=0|1' turns Use iPhone and iPad microphones off or on
SILL_TEST_FIREWALL=executable SILL_TEST_NO_SCREEN=1 SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 .build/release/SillHost --synthetic   # TEST ONLY: the macOS firewall's answers canned (executable|bundle|both|all|off|allowed|unreadable, or a file holding one, read at each check): "Firewall: the macOS firewall blocks Sill’s executable, …"
/usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate; …/socketfilterfw --listapps; …/socketfilterfw --getappblocked PATH   # the firewall, read-only as any user; never --unblockapp, --add, --remove or --set* (they change it, with sudo)
python3 Scripts/sillclient.py PORT 6 none --clipboard --copy=hello@2 --expect=clipboard=none   # subscribe, send text as a device's Paste does; each kind 32 printed
python3 Scripts/sillclient.py PORT 6 none --clipboard-images --copy-image=$T/a.png@2   # subscribe taking images ({"accepts":2}), then a device's Paste of an image; each image received printed with its size and type
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_REMOTE_DIR=$T/mac SILL_TEST_CAMERA=count SILL_TEST_CAMERA_DEMAND='4 on 640x360@30 FaceTime; 10 off' .build/release/SillHost --synthetic --pairing   # TEST ONLY: a test host's Sill Camera (docs/camera-plan.md): it takes paired devices' cameras, decodes on VideoToolbox's software decoder and counts (dump:DIR: every 30th frame a PNG; app, or app:DIR with its first picture and words as PNGs: on through Sill's code and Sill Camera's own to a stand-in app, "Test camera: an app got 30 pictures and 0 of Sill Camera's words, 1280×720" once a second), its apps scripted (S on WxH@F [NAME]; S off; S notready; S ready); SILL_TEST_CAMERA_LOG=1 a line a frame
python3 Scripts/sillclient.py PORT 14 none --tls --identity=$T/a --camera=Scripts/camera/fixture-640x360.bin --camera-claim@3 --expect=cameraState=idle   # a paired device's camera: offers when the list says camera=1, sends the fixture while kind 16 says inUse; each demand and state printed; only to a --synthetic host on this Mac
SILL_MAIN_HOST=$M/.build/release/SillHost python3 Scripts/camera-check/live.py OUT all   # the camera's loopback gates (H1, H2 as a frame that does not decode, H3–H5, H7, H8, H9 the CLI's stdout against main's build at $M, H10 a move within the grace; H6 `removed`, H12 `app` and `dryrun` against the bare SillMenuBar binary on an identity a CLI host paired the client into, no pairing window; H13 `seen`, the pictures and words an app would show, CAMERA_HOST=<another build's SillHost> for a "before"; H11 `pacing` through sillrelay.py --up-rate-mbps 2 with sillclient.py's --camera-pace stand-in, --camera-pad=N filler NAL units and --wall key times), each host under a minute; swift Scripts/camera/check-fixture.swift Scripts/camera/fixture-640x360.bin checks the fixture; sillclient.py's --camera-corrupt=N sends the Nth frame as bytes no decoder reads; SILL_CAMERA_FIXTURE=FILE plays another fixture (encoder.sh's)
SILL_CAMERA_EXTENSION=1 SILL_SIGN_IDENTITY=- SILL_APP_OUT=$T/Sill.app Scripts/make-app.sh   # Sill.app with Sill Camera inside (docs/camera-plan.md §7), built aside, ad hoc; never installed or run (only a Developer ID build whose profile grants the System Extension capability can activate it)
cd <worktree> && SILL_CAMERA_EXTENSION=1 SILL_RELEASE_DRY_RUN=1 SILL_SIGN_IDENTITY='Developer ID Application: … (9B2KKVM937)' SILL_PROVISION_PROFILE=<worktree>/Packaging/embedded.provisionprofile Scripts/make-app.sh --release --install --open   # Noah: the camera's first real try, a Developer ID Sill.app with Sill Camera in /Applications (its profile with the System Extension capability adds com.apple.developer.system-extension.install and com.apple.security.device.camera; every camera build has NSCameraUsageDescription)
log show --last 30m --style compact --predicate 'subsystem == "me.saffer.sill.mac.camera" OR process == "me.saffer.sill.mac.camera"'   # Noah: Sill Camera's own lines ("Sill Camera … started", "fed by Sill (pid …)", "refused a feed from pid … (reason): …") and CoreMediaIO's inside it; read only
Scripts/camera-stamp.sh --list arm64 x86_64   # what Sill Camera's stamp covers (docs/camera-plan.md §25); without --list the stamp itself, which make-app.sh writes into the extension and Sill compares at each update. The stamp of an installed copy: /usr/libexec/PlistBuddy -c 'Print :SillCameraStamp' /Library/SystemExtensions/<UUID>/me.saffer.sill.mac.camera.systemextension/Contents/Info.plist
Scripts/camera-check/package.sh --universal $T/p1   # P1: that bundle, both slices, checked (place, Info.plist, Mach service name and app group, entitlements, the camera words, signatures, the app's seal over it), then the same build without SILL_CAMERA_EXTENSION (nothing of Sill Camera in it, and no file but the usual ones and those of the languages the String Catalogs hold), each removed; never in /Applications, never activated; CI runs it on every pull request
.build/release/SillMenuBar --synthetic -SillLogFile $T/app.log -deviceCamera 1 -SillCameraDryRun '0.5 approval; 2 complete'   # TEST ONLY: Sill.app's camera in the bare binary: its receiver (Use iPhone and iPad cameras from -deviceCamera or -SillSetAfter '<s> deviceCamera=1'), and Sill Camera's installation and feed as dry runs that ask macOS nothing and never touch CoreMediaIO ("Camera extension (dry run): would ask…", "Camera (dry run): Sill would look…"); -SillCameraDryRun scripts macOS's answers (approval, complete, reboot, replace:A>B, keep:A (Sill keeps the installed build A; follow it with fail:11, macOS's answer to that), fail:N, disabled, enabled, removed, removedreboot (removed once the Mac restarts), removefail:N), and without it the dry run answers as for a build with no Sill Camera inside; `defaults delete SillMenuBar cameraExtensionBuild` after a `complete`
Scripts/camera-check/encoder.sh $T/device.bin   # TEST ONLY, under heavy.sh: the device's camera stream (CameraStream, CameraEncoder, CameraPattern) on the Mac's VideoToolbox SOFTWARE encoder and decoder, judged frame by frame; epoch 0 written as a fixture sillclient.py's --camera takes (SILL_CAMERA_FIXTURE=$T/device.bin live.py OUT live: the real receiver decodes the device's own frames)
SILL_TOUCHRIG_SIM='Sill touchrig' Tests/touchrig/run.sh new && Tests/touchrig/run.sh --rev origin/main base && Tests/touchrig/compare.py .build/touchrig/base.log .build/touchrig/new.log   # the surfaces under synthesized touches
RIG_ONLY=pad Tests/touchrig/run.sh pad && Tests/touchrig/compare.py --pad .build/touchrig/pad.log   # Trackpad mode's pad over the picture at the left edge, full screen's swipe in listening and not (#178)
Tests/checks/run-all.sh                 # every pure check (over an hour since late 2026; --mutants adds the mutants, many hours)
Tests/checks/run-all.sh --shard 1/3     # a third of them, as each of CI's three Macs runs; with --list only their names; python3 Tests/checks/shards.py --plan 3 prints all three with their times
Tests/checks/quick-open/run.sh --mutants   # one check's mutants, those that can be a switch in one build (Tests/checks/mutants_once.py); SILL_MUTANTS_OLD=1 a compile each, as before 2026-12-28; SILL_MUTANTS_KEEP=1 keeps the switched source in .build/checks/<name>/once
SILL_CHECK_SEED=<seed> SILL_CHECK_SESSION=<n> Tests/checks/virtual-desktop/run.sh   # a failed run of it again, by the seed it said (new at each run without one); with a session, every look of that one of its 5,000
python3 Tests/checks/mutants_once.py --plan NAME …      # how many of a check's mutants share the build; compiles and runs nothing
python3 Tests/checks/mutants_once.py --in WORKTREE NAME …   # the mutants of another worktree, whose branch has no mutants_once.py yet, in one build
python3 Tests/checks/mutants_once.py --compare NAME …   # both ways: every verdict compared, and the time of each (the old way's hours for a large set)
Tests/checks/harness-lists/run.sh       # the harnesses' lists of files still build (type-checked, nothing run; ~2 min; or name some: audio pacing touchrig …)
Tests/checks/list.sh                    # every check and what it checks, from each folder's README.md (no table is kept by hand)
Scripts/sync-strings.sh                 # after changing words a person reads: the String Catalogs brought up to the source (~4 min, builds nothing; --drop-stale takes out what nobody says any more)
Scripts/strings.py missing|export|add ja | import ja ja.csv   # a language as one table for a translator, and back (docs/DEVELOPMENT.md, Translations)
Scripts/steps.sh new | list | find 349  # the step files (docs/steps): this branch's, the newest first, a pull request's
python3 Scripts/migrate-notes.py        # once, in a branch opened before 2026-11-12, right after `git merge origin/main` stops
Scripts/trials.py make --tree DIR        # into an assembled test tree, before the devices' app is built: DIR/iOSClient/Trials.json, the steps for Noah of every open pull request in it (--since COMMIT, --only 770,771, --mac "0.7.1 (4580)", or a hand-back's .json, a TRIAL.md); the DEBUG build then has Trials at the foot of Settings. Never push such a tree
Scripts/trials.py read                   # what came of them: the files the devices sent, from Sill's folder for files on this Mac (Downloads/Sill), failures first (--tree COMMIT, --all, --json)
Scripts/agent-simulators.sh create      # once: the agents' simulators "Sill agents Duo" (iOS 27.1), "Sill agents iPad mini", "Sill agents iPad Pro" (11-inch) and "Sill agents iPhone" (iPhone 17; those three iOS 27.3), shut down
Scripts/harness-photos.sh Scripts/harness-photos/example.cases --baseline origin/main   # harness photos of HEAD (committed) on the agents' Duo, pixel for pixel against main's, in the heavy lock
Scripts/harness-photos.sh Scripts/harness-photos/main-iphone.cases --device iphone --sheet   # the screens a person sees most on an ordinary iPhone, with contact sheets (contact-N.png); main-ipad-mini.cases with --device ipad-mini, main-ipad-pro.cases with --device ipad-pro. `--device ipad` is the iPad Pro
Scripts/harness-photos.sh --sweep       # HEAD's screens on every kind of device: what changed since the baseline, what looks wrong, one page (## The sweep); --sweep full, --sweep languages; --only 'settings*'; --list; --accept
Scripts/harness-photos.sh Scripts/harness-photos/duo-layout-state.cases   # the Duo folded, bent and turned while the mock runs in its own window (`-SillLayout device`, `--then=S:POSE|hinge=DEG|do=keyboard|photo`), each case's console beside its photo (`--log`)
Scripts/harness-photos.sh Scripts/harness-photos/stats-duo.cases --baseline origin/main   # Stats for Nerds in every pose, both sizes, and the overlay's CPU against the switch off (a case's --cpu=S: the app's CPU over S s after its photo, a share of one core)
SILL_DISK_FLOOR_GB=15 Scripts/harness-photos.sh Scripts/harness-photos/set-070-a-duo.cases --baseline origin/main   # the same with the day's disk floor (DISK-FLOOR.txt's first field, in GB) for the tool's own 25
Scripts/pacing/run.sh                   # remote pacing and the link's judge, this tree against origin/main, no encoder, all on loopback (~25 min; --full ~45; --list)
Scripts/pacing/run.sh                   # pacing away and at home and the link's judge, this tree against origin/main, no encoder, all on loopback (~30 min; --full ~100; --list)
Scripts/pacing/run.sh --home --max-seconds 53   # every case at home (issues #359 and #442, good links, two devices, the sound), no host past a minute (~70 min)
Scripts/pacing/run.sh --icons           # the picture before the icons, away (issue #427's table: 0.3, 1 and 4 Mbit/s at 380 ms, streams that fit, a late pick, nothing streaming, a good link; ~16 min)
Scripts/pacing/run.sh --weak            # a weak link at home, by the server's own TestLink and no relay: 0.5, 1 and 2 Mbit/s with and without 2 % loss, a window and a Retina picture; when the first picture comes and whether the Mac drops the device (this tree alone, 12 runs, ~10 min)
Scripts/pacing/run.sh --below-low       # streams of 0.5, 0.75 and 1 Mbit/s on links of 1 and 2, at home and away, with and without 2 % loss: the first picture and how far behind (24 runs, ~16 min)
DOOR=Home RELAY=none python3 Scripts/pacing/run.py NAME new 40 --home --kf 250000 --delta 31000 --link down=1,delay=40,loss=2,seed=7,buffer=524288 -- -- --plain --reconnect --liveness-bytes   # one weak run by hand, another seed, a bigger send buffer
SILL_TEST_LINK=down=1,delay=40,jitter=10,loss=2,seed=1 SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_LOCK_IGNORE_MAC=1 .build/release/SillHost --synthetic   # TEST ONLY: a slow, late and lossy link between a synthetic host and each device, both ways, inside the host (TestLink.swift): `down` (Mbit/s, needed), `up` (as down), `delay` (ms there and back, 40), `jitter` (ms at most, 0), `loss` (percent of the segments each way, 0; the same for the same `seed`), `buffer` (bytes TCP takes ahead of the acknowledged, 131072), `queue` (bytes that wait before the link, 262144). Refused with one line by any host that is not --synthetic with SILL_TEST_LOOPBACK=1. Nothing of the Mac's network changes; the TLS handshake and the first hello do not cross it
DEVICES=5 RSS_STOP_MB=400 DOOR=Home python3 Scripts/pacing/run.py NAME new 30 --home -- --rate-mbps 6 -- --plain   # one run by hand: five devices, the host's memory each second (NAME.rss.txt), stopped past 400 MB
DOOR=Home python3 Scripts/pacing/run.py NAME new 45 --home -- --rate-mbps 6 -- --rate-mbps 300 -- --plain   # two devices, each behind its own relay (NAME.device.txt on 6 Mbit/s, NAME.device-2.txt on 300)
Scripts/door-check/live.py OUT [stalls|catalog|idle|lock|all]   # the doors on loopback test hosts: three connections in a row that never finish TLS (SILL_TEST_STALLS: said, the listener replaced once, a device in on it), and the picture before the icons at the remote door (~2 min; needs a python3 with TLS 1.3)
Scripts/headless-check/live.py OUT all  # Sill's own display for a Mac with no screen (PR #200) on loopback test hosts, SILL_TEST_HEADLESS, nothing made (~8 min; `hdr` and `hdrlate`, Color on HDR as its display is made, and only after)
Scripts/desktop-check/live.py OUT       # the Desktop's stops and (phase 2b) the Virtual Desktop on loopback test hosts, SILL_TEST_DISPLAYS and SILL_TEST_VIRTUAL_DESKTOP (its wait without SILL_TEST_VD_GRACE: the CLI's 5 s, a step back within it, the spacing after it, the dark held while it goes with --darken=any, --virtual-desktop-wait=30; its follow in place on the said display as the probes measured one; SILL_TEST_VD_STEPS for a refused switch and a way back that never lands; rule A: the space with the controls showing, Full Screen on and off, a turn, two changes close together, the iPhone upright after the iPad; an iPhone pixel for pixel with Full Screen and grown to P4's 1297×540 and 866×540 with its controls, the latter at 1x first and then the switch, and short-1x's fall back to the size that works), nothing made (~6 min)
Scripts/desktop-check/bring.py OUT    # Bring Windows to the Desktop (kind 54) on one loopback test host with SILL_TEST_VD_APPS: a device whose hello says desktopPick brings said windows to the main display, a monitor's stop and the Virtual Desktop (filled, at its share, made to fit, by itself where refused or in full screen, a closed app's first window), its launch there a plain pick; a 0.7.x device's launch there Open Apps on the Virtual Desktop as before; then on a second host an app picked again while it opens, one of one size (SILL_TEST_VD_APPS' `:fixed`, after an open app's frame or a closed one's seconds), and one running without a window (`Safari:bare:1100x700@200,150:1`: one appears a second after it is asked for); nothing opened or moved (~1 min); Sill itself asked for: refused
Scripts/desktop-check/fullscreen.py OUT # Full Screen from a device on the display it is shown (kind 15, Noah, 2026-12-24) on one loopback test host with SILL_TEST_VD_APPS: said windows in full screen and out where they are, moved first to a monitor's stop or the Virtual Desktop shown, refused and undone (no move, no full screen, one that never goes), home as the Virtual Desktop goes, the Desktop streaming throughout; nothing moved or made full screen (~35 s)
Scripts/desktop-check/apps.py OUT     # Open Apps on the Virtual Desktop on three loopback test hosts with SILL_TEST_VD_APPS (launches on the Virtual Desktop opened there or moved over, picked as before where they cannot go, nothing picked, back where they were as it goes; the CLI word; the switch from a paired and an unpaired device), nothing opened or moved (~1.5 min)
/usr/local/bin/python3 Scripts/desktop-check/setup.py OUT   # what a new person picked in the first-time setup (SetupCarry) on four loopback test hosts with SILL_TEST_UNCHOSEN: taken from a paired device where nobody chose, shown at once to it alone, an off recorded, a later answer not taken, nothing else along with it, a Mac from before untouched (~1 min; a python3 with TLS 1.3)
SILL_TEST_UNCHOSEN=virtualDesktop SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 .build/release/SillHost --synthetic --pairing   # TEST ONLY: this host says (kind 16's `unchosen`) that nobody chose these settings, as Sill for Mac does of what it never saved
Scripts/desktop-check/main_display.py OUT # the Virtual Desktop kept while a device shows it though macOS made it the main display (#576, #535) on four loopback test hosts with SILL_TEST_VD_STEPS=main, main-kept or main-follow and one monitor: #576's Mac and iPhone (made once, the main place given back once, no second time), #535's and a macOS that takes no hand-back, the monitor going and coming back under it (SILL_TEST_HEADLESS), and the main display only at a follow in place; no display made, moved or arranged (~1.5 min)
Scripts/desktop-check/start.py OUT    # Start on the Virtual Desktop (Noah, 2026-12-22) on five loopback test hosts: a device whose hello says desktopStart 1 streams the Virtual Desktop first and nothing before it, waits out the spacing when back just after it went, is on the screen it chose within the 30 s, joins what another shows, starts there at the unlock, and on the main display with the Virtual Desktop off or refused (SILL_TEST_VD_STEPS=make-refused); nothing made (~1.5 min)
Scripts/desktop-check/byname.py OUT   # The Virtual Desktop by name (kind 47 with {"stop":"virtual"}, hello desktopStart 2: a widget's Virtual) on two such hosts: from display 1 with it not made yet, from display 2, where it shows (nothing), in the same moment as a step, over the stop that stands, and removed after its grace. sillclient's --show-virtual@T and --start-outright
/usr/local/bin/python3 Scripts/desktop-check/stays.py OUT   # the Virtual Desktop stays while a device that showed it is connected (Noah, 2026-12-24) on ten loopback test hosts: through a step away, a pick, a lock and its monitor's going; gone its wait after the last such device left (two devices, one back on another connection within the wait, one the Mac drops); a higher rate and a new size only as a device shows it anew; an app's window brought where the device looks; --virtual-desktop-only-while-shown the rule before, with which live.py, apps.py, main_display.py and rate.py run; needs a python3 with TLS 1.3; nothing made (~4 min)
Scripts/desktop-check/hdr.py OUT      # HDR on eight loopback test hosts with SILL_TEST_HDR: a said HDR screen beside an ordinary one, stepped between, its High Dynamic Range off and on; HDR chosen, and a test build's HLG sent before and after it (the Virtual Desktop changed in place for on and off, 3 s apart, the Mac's own screens never streamed; SILL_TEST_VD_STEPS=color-told, color-refused and color-untold: in one step, or another said display in its place; HLG, not offered, is SDR: it turns nothing on), a device without HDR joining (today's picture for all, nothing 10-bit sent to it) and leaving, one alone, a host that can't; each client reads the profile from its parameter sets
Scripts/desktop-check/rate.py OUT     # the Virtual Desktop's own rate (Noah, 2026-12-20, 2026-12-22) on eight loopback test hosts: made at 120 Hz for an iPad asking 30 that does not say its screen, at 60 for one that says 60 Hz (made again at 120 as a 120 Hz iPhone joins, 60 in place once it left for the grace), untouched by 60, 120, the Frame Rate limit 60 and 120, and 30 again, the Desktop alone restarted; an external screen at 100 Hz, 75 in place, 120 by making it again; the Frame Rate at 80 on a 120 Hz screen: 80 in place, 120 again in place for 60; made at 80 (2026-12-27): 60 and 80 in place as Low Power Mode comes and goes and as an iPad mini's 60 Hz screen is the one it is shown for, 120 by making it again; SILL_TEST_VD_STEPS=apps-keep and rate-refused; nothing made (~4 min)
Scripts/desktop-check/even.py OUT     # a stream slower than the Virtual Desktop takes its refreshes evenly (EvenCap, 2026-12-23): one loopback test host whose pattern is drawn at 120 Hz (SILL_TEST_PATTERN_HZ=120), the Frame Rate limit 120, 60, 30 and 60: the frames taken a second and cap.gap's average and longest; then the Mac's own displays keep their own rate (Noah, 2026-12-23): a 75 Hz monitor and the Virtual Desktop stepped between, and the limit 60 on a 120 Hz screen (~1.5 min)
SILL_TEST_PATTERN_HZ=120 … .build/release/SillHost --synthetic   # TEST ONLY: the test pattern drawn at that rate (24 to 240), each frame stamped with its refresh's time and held to the stream's rate through CappedFrames, as a real capture's of the Virtual Desktop; =display draws it at the shown display's rate, given as the capture is asked for it (a faster display of the Mac's own: the stream's rate alone)
SILL_TEST_SYNTHETIC_DISPLAY=ID [SILL_TEST_FEED_RATE=N] … .build/release/SillHost --synthetic   # TEST ONLY: the "pattern" is that display's own capture, asked for and capped as the real one (N: asked N a second instead); on Noah's Mac the main session's alone
Scripts/away-rate-check/live.py OUT     # High Frame Rate Away (#561) on a session that counts as away: the device's own rule built from the app's file, one loopback host whose remote door counts loopback as a VPN, the rate the Mac heard read from its said Virtual Desktop (switch off, on, the Mac's Frame Rate, Low Power Mode; ~35 s; a python3 with TLS 1.3, not /usr/bin's)
Scripts/desktop-check/full-rate.py OUT   # what a 120 Hz device gets on each of a Mac's displays, and who holds it when it is less (Noah, 2026-12-22): a loopback test host whose software encoder may run at 120 (SILL_TEST_SOFTWARE_ENCODER=120), a 120 Hz and a 60 Hz stop, the Virtual Desktop said, its picture at another size, the Frame Rate limit at 60 and back; then one with SILL_TEST_CABLE_MBPS=480 (TEST ONLY, a --synthetic host: every device counts as on a USB cable of that speed for what Stats for Nerds says of its link); ~40 s; DESKTOP_CHECK_HOST=PATH runs another build
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=120 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_DISPLAYS='Small:480x300@1:120:0,0' .build/release/SillHost --synthetic   # TEST ONLY: the software encoder asked for up to 120 fps (61 to 120; 1 keeps its own 60), which a small test picture keeps up with; sillclient.py PORT 8 desktop --fps=120 --nerd-stats
python3 Scripts/sillclient.py PORT 12 desktop --panel=1117x618 --room=1133x744 --next-display@2 --next-display@4 --view-after=1133x744@6 --view-after=728x535,744x1133@8 --expect=desktopVirtual=3   # a device's panel (the space its picture has: an iPad mini's with its controls showing) and room (Viewport.room), then Full Screen on (the panel alone) and a turn (both); --room-after=WxH@T changes the room alone; lists print desktopVirtual=, states vdesk=…; --set=virtualDesktop=1 (a paired session), --expect=virtualDesktop=1,virtualDesktopShown=1,virtualDesktopSize=1446x800@2; --set=virtualDesktopApps=0 and --expect=virtualDesktopApps=… for Open Apps on the Virtual Desktop (states vdesk=1,apps:1); --raw7='{"bundleID":"me.saffer.sill.test.notes"}@T' a launch from the Apps list; --raw54='{"app":"me.saffer.sill.test.mail","fill":true}@T' or '{"window":9001}@T' Bring Windows to the Desktop (kind 54, only to a --synthetic host on this Mac) and --desktop-pick a hello that says desktopPick 1 (lists print desktopPick=) and --start-virtual one that says desktopStart 1 (Start on the Virtual Desktop on; lists print desktopStart=); --raw54='{"app":"me.saffer.sill.test.mail","fill":true}@T' or '{"window":9001}@T' Bring Windows to the Desktop (kind 54, only to a --synthetic host on this Mac) and --desktop-pick a hello that says desktopPick 1 (lists print desktopPick=); --screen=1179x2556@3:phone sends the screen in every viewport (Viewport.screen: an iPhone 15 Pro's), so the Mac makes its Virtual Desktop pixel for pixel; with :60Hz or :120Hz after it that screen's own rate (Viewport.screen.hz), which the Virtual Desktop is made at
SILL_TEST_HEADLESS=$T/displays SILL_TEST_MAKE_GUARD=$T/guard SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 .build/release/SillHost --synthetic   # TEST ONLY: the host's displays are the file's lines (real, real asleep, builtin, builtin asleep, standin, standin asleep, lid closed, sleep disabled, screens asleep), read at each change, Sill's display only said to be made and removed; the guard for #380 (DisplayMakeGuard) in a folder of its own, never Sill.app's; with `lid closed` and nothing real working its closed lid's lock (LidLock) runs too, through the privacy lock's dry run: "Privacy (dry run): would lock this Mac now" (live.py `lidlock`, `lidmonitor`)
Scripts/headless-check/live.py OUT guardkill   # #380's pattern: two hosts killed a second after a said display came up, the third makes none; HEADLESS_CHECK_HOST=<another build's SillHost> to see one fail it (~50 s); `hang`: the main queue held after a display came up, in the log within six seconds (~20 s)
SILL_TEST_VIRTUAL_DESKTOP=1 SILL_TEST_VD_GRACE=3 SILL_TEST_DISPLAYS='Built-in Retina Display:1512x982@2:120:0,0;DELL U2723QE:2560x1440@1:60:1512,0' SILL_TEST_NO_SCREEN=1 SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 .build/release/SillHost --synthetic   # TEST ONLY: the Virtual Desktop (phase 2b) available on a test host and only said to be made, one more stop after SILL_TEST_DISPLAYS' (whose stops are its screens; without them the hook is ignored), its grace 3 s in place of Settings' (5 s, or 30 with --virtual-desktop-wait=30; 1 to 120); its rules, lines, stop and kind 16 state as on a Mac, nothing made; its follow in place runs VirtualDesktopSize.InPlace against TestDisplay, the display as Noah's probes P2b and P2c measured one (a size of its orientation at 2x 0.32 s after applySettings:, a turn at 1x first and then the switch, nothing past the backing), its steps said in a TEST ONLY line
SILL_TEST_HDR=1 SILL_TEST_VIRTUAL_DESKTOP=1 SILL_TEST_DISPLAYS='…' SILL_TEST_NO_SCREEN=1 SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 .build/release/SillHost --synthetic --virtual-desktop --hdr=hdr   # TEST ONLY: this host says it can stream HDR, its said Virtual Desktop is an HDR one, and its software encoder encodes the test pattern in 10 bits; SILL_TEST_HDR=pq@6,off@18 changes the choice at those seconds, as a person's, and screen1=16@0,screen1=1@13 how many times white SILL_TEST_DISPLAYS' first screen goes to (1 for one not named), as High Dynamic Range in System Settings (sillclient.py --hdr: a device whose screen shows HDR)
SILL_TEST_ENCODER=widest=4096,fps=31 SILL_TEST_VIRTUAL_DESKTOP=1 SILL_TEST_DISPLAYS='…' SILL_TEST_NO_SCREEN=1 SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 .build/release/SillHost --synthetic --virtual-desktop=5120x2880@1:60   # TEST ONLY: what a test host's encoder is said to carry (the widest picture its hardware takes, the rate it carries the chosen size at), never measured: the Virtual Desktop's note at start, and the stream held to the widest as #295 holds a Mac's (EncoderLimit); ignored, with a line, anywhere but a --synthetic host
SILL_TEST_VD_STEPS=switch-refused[,stuck][,late][,short-1x][,rate-refused][,main|,main-kept|,main-follow][,make-refused][,color-refused|,color-untold|,color-told][,apps-keep][,made-30] SILL_TEST_VIRTUAL_DESKTOP=1 SILL_TEST_DISPLAYS='…' SILL_TEST_NO_SCREEN=1 SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 .build/release/SillHost --synthetic --virtual-desktop   # TEST ONLY: the said display's steps fail: every switch refused (complete 1001, as P2b's), once refused no applySettings: lands any more, or none lands at all, or (short-1x) nothing is kept at 2x with a shorter side under 744 points in place of the 540 that probes P3 and P4 measured (a Mac where macOS draws its line elsewhere: every iPhone's size then falls back to the size that works; a size not kept comes up as P3 and P4 saw one, made at its pixels or points at 1x, in place at its pixels at 1x with its 2x mode never listed), or (rate-refused) applySettings: at another rate answered NO (a Mac that will not change a live display's rate: it is removed and made again at the rate), or (apps-keep) the apps open on it go on drawing at the rate it was made at whatever it changes to (it is made again where that would be uneven; else they are told each rate), or (main) macOS brings it up as the main display, as it had saved these screens (#576), until Sill gives the main place back, which macOS then keeps, or (main-kept) takes no such thing back, or (main-follow) makes it the main display only once a follow in place gives it the size it had saved, or (made-30, any rate of 24 to 120) a Mac with no screen's display (SILL_TEST_HEADLESS) comes up at 30 Hz, not at the 120 asked for, or (make-refused) no size comes up at all (a Mac that cannot make it: the Desktop stays on the main display); ignored, with a line, without SILL_TEST_VIRTUAL_DESKTOP
SILL_TEST_VD_APPS='Notes:closed:1100x700@200,150:1.5;Mail:open:1600x1000@40,60;Pages:closed:never;Keynote:open:1280x800@100,100:refuses;Numbers:open:1512x982@0,0:full;wait=3' SILL_TEST_VIRTUAL_DESKTOP=1 SILL_TEST_DISPLAYS='…' SILL_TEST_NO_SCREEN=1 SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 .build/release/SillHost --synthetic --virtual-desktop   # TEST ONLY: Open Apps on the Virtual Desktop's said apps (VirtualDesktopApps.TestApps: bundle IDs me.saffer.sill.test.<name>, which no app has): a launch (sillclient.py --raw7) runs the rules for real against said windows, one not running whose first window appears AFTER s later, one that never shows one, one open, refusing its moves (`refuses`), in full screen (`full`), without full screen (`nofull`) or saying yes to it and never going (`stays`; both for kind 15's Full Screen, --raw15), of one size (`fixed`) or running without a window (`Safari:bare:…:AFTER`), and the wait (1 to 120 s, in place of 30); every line ends "(TEST ONLY: said; …)"; nothing is opened, moved, picked or activated; ignored, with a line, without SILL_TEST_VIRTUAL_DESKTOP
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_ORIGIN=vpn SILL_TEST_PATTERN=noise .build/release/SillHost --synthetic --remote   # an away session whose stream follows its quality
Scripts/make-app.sh                     # .build/Sill.app, signed with the Apple Development identity (~2 s unchanged)
Scripts/make-app.sh --install --open    # Noah: replace /Applications/Sill.app (a running one quits first), launch it
SILL_UNIVERSAL=1 Scripts/make-app.sh    # .build/Sill.app for Apple silicon and Intel (arm64 and x86_64), as releases are since 0.6.0 (#62): twice the build time
SILL_SIGN_IDENTITY='Developer ID Application: … (9B2KKVM937)' Scripts/make-app.sh --release   # M6
SILL_CAMERA_EXTENSION=1 SILL_SIGN_IDENTITY='Developer ID Application: … (9B2KKVM937)' SILL_NOTARY_PROFILE=sill-notary Scripts/release.sh [--dry-run]   # M6: the notarized download (docs/release-checklist.md); refused before Apple is asked without Sill Camera inside, or without what lets Sill install it and make game controllers (the profile of 2026-12-23), which --dry-run only warns about
Scripts/release-rehearsal.sh --version 0.8.0 --ref origin/main   # what would stop a release, blockers first; sends nothing (--no-checks: 2 seconds, reading alone; --texts FILE or REF:PATH, --shots FOLDER)
Scripts/release-rehearsal.sh --version 0.8.0 --heavy   # the same, and builds both apps as a release does from this checkout, then removes them (--keep, --export; the Mac's needs SILL_SIGN_IDENTITY and SILL_PROVISION_PROFILE)
Scripts/release-ios.sh                  # the iOS app for App Store Connect: archive, export .build/ios/export/Sill.ipa, check it; uploads nothing
Scripts/release-ios.sh --bump --upload  # Noah: the next build to TestFlight (docs/release-checklist.md, TestFlight; --privacy-report, --print-version); the export and upload stopped past 10 and 15 min and tried once more; --asc PATH: a compiled Scripts/asc.swift to ask App Store Connect before an upload's second try
Scripts/make-dmg.sh --sign - .build/Sill.app .build/Sill.dmg   # the download's disk image of any build, ad hoc (release.sh makes the real one)
Scripts/app-icon-previews.sh [--looks DIR]   # Settings' App Icon pictures from Packaging/*.icon (ictool, iOS Default look, 288 px at 8 bits; DIR: every look of each, iOS and macOS)
python3 -m http.server 8000 --directory site   # the website at http://localhost:8000
swiftc -O Scripts/hdr-screen.swift -o hdr-screen && ./hdr-screen go   # on a Mac with an HDR screen, by a person: what macOS says of its screens, where a capture of one puts ordinary white, and what changes the numbers; shows a strip of greys and captures that alone; `list` captures nothing
Scripts/hdr-check/run.sh              # HDR's picture end to end on the SOFTWARE encoder: Sill's encoder on the 10-bit test pattern, then the device's own reading of it and a tile's ordinary picture; local, not in run-all
Scripts/encoder-check/run.sh            # the encoder checks that never touch an encoder (safe while Sill.app streams)
Scripts/menu-check/run.sh               # the menus' reader and mirror against Scripts/menufixture.swift, no host, no encoder (needs Accessibility)
Scripts/restore-probe/run.sh            # TEST ONLY: a window Sill sized goes back, against a window of its own (needs Accessibility, Screen Recording, an unlocked screen)
Scripts/privacy-probe/run.sh ~/Downloads/sill-handoff/next/privacy-darken/probe-report.txt   # TEST ONLY, NOAH ONLY (darkens the screens in spells of at most 10 s): G0, in Terminal.app with Screen Recording and Accessibility, no device connected
Scripts/privacy-probe/run9.sh ~/Downloads/sill-handoff/next/darken-fixes/probe9-report.txt   # TEST ONLY, NOAH ONLY (posts five key presses into its own window; then black for at most 40 s under a 42 s kill): run 9's two questions, in Terminal.app with Accessibility, Sill quit; --build-only compiles it
Scripts/privacy-probe/speakers.sh ~/Downloads/sill-handoff/next/darken-fixes/speakers-report.txt   # TEST ONLY, NOAH ONLY (a muted audio tap for 4 s while a system sound plays; about 15 s): run 9's speakers question, in Terminal.app with Screen Recording, no Sill running
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_LOCK_IGNORE_MAC=1 SILL_TEST_MAIN_WATCH='1 4' SILL_TEST_MAIN_STALL='5 8' .build/release/SillHost --synthetic   # TEST ONLY: the main queue held for 8 s from 5 s on, its watch asking every second and speaking at 4 s (MainWatch; 20 s and 60 s without the variable): "Watch: Sill's main thread has not answered for …", then "… answers again"; a device that says hello meanwhile is logged and gets no list. The bare .build/release/SillMenuBar --synthetic with the same variables also prints the main thread's calls (a call of Sill's own without a name, `Sill + 0x1a2b3c`: `atos -o <that build's Sill.app>/Contents/MacOS/Sill -arch arm64 -offset 0x1a2b3c`)
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_LOCK_IGNORE_MAC=1 SILL_TEST_MAIN_WATCH='0.5 3' SILL_TEST_MAIN_STALL='5 120' SILL_TEST_REOPEN=/tmp/sill-reopen .build/release/SillHost --synthetic   # TEST ONLY: a host stuck for good that starts itself again, as Sill.app does after 60 s (Reopener, ReopenPolicy): the same binary, arguments and environment as a new process, three times in an hour at most, counted in /tmp/sill-reopen/reopenings (delete it to count afresh), then the fourth stays, stuck: `kill -9` the process its last "Test watch: process N starts itself again" names (a stuck host hears no Ctrl-C). Without SILL_TEST_REOPEN nothing but Sill.app itself opens itself again. `-SillReopenWhenStuck NO` (a hidden default, Sill.app's and the bare SillMenuBar's: `open -a Sill --args -SillReopenWhenStuck NO` for a run, or `defaults write me.saffer.sill.mac SillReopenWhenStuck -bool NO` until it is deleted) turns it off: the log only says that the main thread is stuck
Scripts/stall-check/live.py OUT [cli|app|camera|unlock|reopen|again|all]   # the gates of the 2026-12-21 hang (docs/steps/2026-12-21-fix-host-stall.md): both held main queues, a device's hello during one, Sill Camera's dry run through a user switch, an unlock heard with no device and no main thread; and a stuck host that starts itself again, in the CLI until its bound and in the bare SillMenuBar binary with its log file, then turned off (~3 min; loopback, nothing captured, posted or locked)
SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_PRIVACY_INPUT=/tmp/sill-input .build/release/SillHost --synthetic --darken=any   # TEST ONLY dry run of Darken this Mac's screen: "would darken", nothing drawn; echo key > /tmp/sill-input is a key on the dark Mac (since run 9 also `secure on|off`, `hidden key` and `hidden key tagged` for the window server's key count under secure input, and `voiceover on|off`; --darken-drops=wait, --darken-voiceover=pass and --lock-after-session=afterunlock turn run 9's three switches off; --darken-speakers=silence turns its fourth on, saying what it would silence), and, while dark, `displays 2` its screens to cover changed (the pointer's hide made again 0.25 s later, as Sill.app does once the displays settle) and `pointer showing` or `pointer hidden` what the dry run reads of the pointer from then on (the look once a second hides it again while it reads showing, twice at most); with SILL_TEST_DISPLAYS a test client's --next-display@T steps the Desktop and the hide is made again after each step (--darken=away, --darken-keys=pass, --darken-wait=30 for Settings' long wait, 5 s without it, --darken-pointer=show to leave the pointer alone, which by default it says it would hide, naming the two private calls it finds by name and never calls, SILL_TEST_PRIVACY_LOG, SILL_TEST_PRIVACY_STALL=12 for the watchdog's dry run: the main thread stopped once, 12 s; Scripts/privacy-check/darken.py, whose switch case runs the bare SillMenuBar binary as a synthetic test host with -requirePairing NO, -virtualDisplay 0, -SillSetAfter 'N darkenScreen=off|away|any,darkenKeysLock=0|1,darkenWait=5|30,darkenHidesPointer=0|1' and -SillQuitAfter, then removes those keys from its defaults). Only Sill.app itself puts black windows on a screen and hides the pointer; never run it to see them, the real trial is Noah's
Tests/duorig/run.sh UDID pose book && Tests/duorig/run.sh UDID shot book book.png   # TEST ONLY: fold and photograph an iPhone Duo simulator (laptop, flat-portrait, flat-landscape, closed-upright, closed-side)
Tests/keyrig/run.sh UDID keys 29,04,e3:down,1a,e3:up && Tests/keyrig/run.sh UDID point 'move 300,200|wheel -3'   # TEST ONLY: Esc, a and ⌘W from a hardware keyboard, then a wheel's notch, inside a simulator of your own
RIG_ONLY=hold Tests/touchrig/run.sh hold   # the picture's touch and hold alone with Hold, Then Drag on, as on a fresh install (#292; Noah, 2026-11-20): a right click at the lift, or a drag once it moves; RIG_HOLD=off (any run) turns it off: a right click at the hold, as before, and compare.py judges the picture's holds that move only between logs that agree on it
SILL_TEST_ENCODER_RECYCLE=0 swift run -c release SillHost   # =0 keeps every hardware session, =1 replaces one in the slow state, as by default (A/B on the real Desktop: --synthetic moves every frame and never reaches the slow state)
defaults write me.saffer.sill.mac Sill.encoderExpectedRate stream   # Sill.app's hardware encoder told the stream's own frame rate again, not 60,000 (HEVCLevel): goes slow after three seconds' worth of frames; for comparing, read when an encoder session is made (reconnect); back with: defaults delete me.saffer.sill.mac Sill.encoderExpectedRate
defaults write me.saffer.sill.mac Sill.encoderSecondPlace off   # one frame inside the hardware encoder at every rate, not two from 90 fps up (EncoderSecondPlace); for comparing, read when an encoder is made; back with: defaults delete me.saffer.sill.mac Sill.encoderSecondPlace
.build/release/CaptureProbe --vd-hold=190,1402x850   # TEST ONLY, never an agent (makes a virtual display on this Mac): a 120 Hz display at 2x with a moving window for 190 s; prints its ID
SILL_TEST_SYNTHETIC_DISPLAY=<that ID> SILL_TEST_FEED_RATE=240 SILL_TEST_LOOPBACK=1 SILL_TEST_NO_ROUTER=1 .build/release/SillHost --synthetic   # TEST ONLY, never an agent (captures a display, needs Screen Recording, USES THE HARDWARE ENCODER): that display's capture in the test pattern's place, asked for 240 a second (without it, the stream's rate)
Scripts/encoder-check/verify-hardware.sh harness   # USES THE HARDWARE ENCODER; skips each run while a device is connected
```
Needs Xcode as the active developer directory with its license accepted; with
Command Line Tools only, add `--build-system native`.
First run prompts for Screen Recording: the CLI's belongs to Terminal (or
whatever launched it), Sill.app's to Sill itself.
Sill.app: the log is `~/Library/Logs/Sill/Sill.log` (`tail -F`, not `-f`: at
10 MB it moves to Sill.1.log; Show Log… in the menu); settings are `defaults
read me.saffer.sill.mac` (macName, this Mac's name for Sill, empty for the computer name; maxFPS, captureScale, bitrate, prioritizeSpeed,
virtualDisplay, directWireless, sendAudio, shareClipboard, shareClipboardImages, lockAfterSession, lockSleepsDisplay, lockOnlyAfterAway, lockWait (5 or 30: Wait before locking, 30 unless set), darkenScreen, darkenOnlyAway, darkenKeysLock, darkenWait (5 or 30),
darkenHidesPointer, darkenCoversDrops, darkenVoiceOverLocks, lockNotAfterUnlockHere, darkenSilencesSpeakers (off unless set), deviceCamera (Use iPhone and iPad cameras, off unless set), cameraFillsUpright (Crop an upright picture to fill the frame, on unless set), updateCheck,
showPairingWindowToScreenSharing, virtualDesktop, virtualDesktopSize (device, main or WxH@S),
virtualDesktopHz (0, 30, 60, 80, 120), virtualDesktopApps (Open Apps on the Virtual Desktop, on unless set), virtualDesktopWait
(5 or 30: Keep it after your device disconnects, 30 unless set), virtualDesktopOnlyWhileShown (Remove it when no device shows it, off unless set), fillPicture (Fill the picture, on unless set), followsFullScreenApps (Follow apps in full screen, on unless set), hdr (Color: off, which is SDR, or pq, which is HDR; off unless set), deviceControllers (Use iPhone and iPad controllers, off
unless set), nativeTouch (Native Touch, on unless set; SillNativeTouch, the hidden switch before it, is taken over once at launch and removed); cameraExtensionBuild, the Sill Camera build this Mac's Sill last activated; menuBarIconFollows (Match the menu bar icon to your iPhone or
iPad, on unless set), menuBarIcon (the one chosen while it is off, by AppIconChoice's name: `retroBlue`), deviceIcons (what each
paired device last said, "5KD2Q7 retroSunshine", the last one at the end; read, never set by hand); the update check keeps
updateLastCheck, updateETag, updateLatestTag and updateLatestURL), and a launch
argument such as `-maxFPS 60` or `-updateCheck 0` overrides one for one run. A device's change from its Settings panel is saved there too, like a
menu click; the CLI keeps a device's change until SillHost quits. Test arguments for the bare binary (`.build/release/SillMenuBar`,
defaults domain `SillMenuBar`; delete it after): `--synthetic` (test pattern,
off Bonjour; the port is in the "Status: Test Pattern Mode" line),
`-SillLogFile <path>`, `-SillSetAfter '<s> key=value[,key=value][; <s> …]'` (`macName=Kitchen` renames this Mac for Sill live),
`-SillQuitAfter <s>`, `-SillRenderPreviews <dir>` (panes, cards, glyphs, every menu bar icon in every
state at its own pixels, glyphs-1x.png and glyphs-2x.png, the thank-you sheet as
`thanks-light.png` and `thanks-dark.png`, menu.txt; no permission needed), and for the Settings window's height
`-SillSettingsAfter '<s> <tab>|close|report|end|height=<points>[; …]'` (opens it,
then prints its frame, the pane's whole height and how much shows),
`-SillTestScreenHeight <points>` and `-SillSettingsShot <dir>`
(docs/DEVELOPMENT.md, Test arguments for the bare app). The update check, in the bare binary (which
has no version and never checks without these) and the app: `-SillUpdateFeed
http://127.0.0.1:P/latest` (a feed on this Mac only: 127.0.0.1, ::1 or
localhost; `Scripts/sillfeed.py P` serves one; test pattern mode checks only
such a feed), `-SillUpdateVersion 0.3.0`, `-SillUpdateNow 1` (one check at
start, as Check Now), `-SillUpdateInterval <s>` (24 h become s seconds, the
retry s/24), `-SillPrintMenuAfter <s>` (the status menu as it would open, and
Settings › General's update line, in the log), `-SillSetAfter '<s>
updateCheck=0'`. Never run a test against GitHub. To make Sill.app check again at
its next launch: `for k in updateLastCheck updateETag updateLatestTag
updateLatestURL; do defaults delete me.saffer.sill.mac $k; done`. Render previews from
`.build/Sill.app/Contents/MacOS/Sill` to see what Sill.app looks like: only the
bundle's copy records the real SDK (make-app.sh sets it with vtool; see Current
step), and the bare binary draws the pre-26 look. `--encoder-selftest` and
`--virtual-display-selftest` work in the app too.

## Sill.log on a capture and on text focus
docs/steps/2026-12-26-log-lines.md; `Tests/checks/log-lines`. None of these goes to the CLI's stdout, and none names a
window's title, an app, or what a field holds.

| Line | What it says |
| --- | --- |
| `Capture ask 12: start the picture of a window on Sill's display 163.` | Written right before macOS's capture service is asked: `start`, `restart` (what streamed a moment ago, after its stop) or `stop`; `the picture of a window on …`, `the picture of the Desktop, …`, `the sound of one app, …` or `the sound of the whole Mac, …`. The number is this ask's in all its lines, from 1 at each launch. |
| `Capture ask 12: answered after 0.085 s.` | macOS did it. Also when Sill had given up waiting (5 s for a picture's start, 3 s for its stop, 2 s for the sound's). |
| `Capture ask 12: failed after 0.020 s, com.apple.ScreenCaptureKit.SCStreamErrorDomain -3805 (…).` | macOS's error by its domain and code, and what was asked. |
| `Capture ask 12: no answer yet after 1.000 s (…).` | It still stands: said after 1, 5 and 30 s. An ask with neither an answer nor a failure after that never had one. |
| `Capture asks: 17 before this one not written (at most 30 a minute are).` | A busy minute. An ask that was left out is still written once it stands or fails; trouble has 30 lines a minute of its own. |
| `Text focus: none: what has the keyboard takes no text (AXGroup, its value can't be set); so for 130 ms` | What a device was told (kind 64), then why: the role of what has the keyboard, whether its value can be set, and how long it had been so. |
| `Text focus: none: the app in front names nothing that has the keyboard (macOS answered no value, -25212); …` | Accessibility named no element. `macOS names nothing …, though the app in front does`: the two did not agree (for the Desktop both are asked). |
| `Text focus: none: …` | Or `the app that streams is not in front`, `no app is in front`, `Accessibility is not allowed`, `Sill does not know whose window streams`, `nothing streams`, `a locked Mac's still streams`, `this Mac is locked`. |
| `Text focus: editable: …` | `what has the keyboard takes text (AXTextArea, its value can be set)`, `a terminal is in front (…)`, or `the app in front names nothing that has the keyboard, and the last tap in it was on text`. |
| `Text focus: a tap in a text field: …; the tap is on it` | The same, and how the tap was known: `the tap is on it`, `the tap is inside its frame` or `the Mac shows its text cursor at the tap`. |
| `…; 2 looks before it had no answer in time` | So many looks since the last word that the app did not answer. |
| `Text focus: none: a device begins to ask; last found: …` | Told to one device as it begins. |
| (no line) | A second `editable` after an `editable` or a tap, with no `none` and no lock between: the log has it already. |
| `Text focus: 12 words before this one not written (at most 60 a minute are).` | A busy minute. |

## The iOS side and the wire's tests
iOS side: open `iOSClient/Sill.xcodeproj`, set your team, run on a real
device on the same Wi-Fi (or with the Mac's Direct Wireless Connection on).
The app's main thread has a 16 MB stack (the Sill target's `OTHER_LDFLAGS` `-Wl,-stack_size,0x1000000`
in Debug and Release, and `ENABLE_DEBUG_DYLIB = NO` in Debug so the flag reaches the app's own binary;
`otool -l` shows `LC_MAIN` `stacksize 16777216`; never on an extension): on an iPhone Duo on iOS 27.3
opening Settings overflowed the 1 MB one inside the Swift runtime's type decoder (thisDevice, then
filesRows; docs/steps/2026-12-20-build-b.md).
AWDL, headless and without touching a running Sill.app: the synthetic hosts do
not advertise, but `SILL_TEST_SERVICE_TYPE=_silltest._tcp` registers them as
"Sill test ‹pid›" under that test type (never `_sill._tcp`, so no device sees
them) with the listener's own peer-to-peer flag, and prints which one it got;
`SILL_TEST_SWAP_FAIL=port|all` makes a replacement's same-port (and any-port)
bind fail; `SILL_TEST_STALLS=1` counts this Mac's own connections that never finish
their TLS handshake as a device's and lets the test host replace its listener for
three in a row (StallRun, issue #314), as Sill.app does; `SILL_TEST_REGISTRATION=drop@3,wake@30,network@45` (with
SILL_TEST_SERVICE_TYPE) runs the registration's refresh (ServiceRefresh) on that
test registration: at each second after its first registration the host acts as
though Bonjour removed it, the Mac woke or its network changed, and prints the
"Bonjour: …" lines Sill.app's log would show; `SILL_TEST_PEER_TO_PEER_INTERFACE=en0` counts a client scoped to that
interface as one on peer-to-peer Wi-Fi, so a test client on the Mac's own en0
link-local address (`ifconfig en0`, `fe80::…%en0`; Python's socket takes it)
stands in for a device on awdl0 when Direct Wireless turns off (a local
connection to the Mac's own awdl0 address never became ready, so awdl0 cannot
be tested headless); all three are honoured only by a host that does not
advertise. `dns-sd -t 3 -includeAWDL -B _silltest._tcp local` lists a
registration that includes AWDL a second time on awdl0's index (`python3 -c
'import socket; print(socket.if_nametoindex("awdl0"))'`, 16 here). dns-sd
options go before the command: `dns-sd -R … -includeAWDL` registers a TXT
record "-includeAWDL" and sets no flag. The kernel's count of AWDL services:
`/usr/bin/log show --last 1m --style compact --predicate 'process == "kernel"
AND eventMessage CONTAINS "BonJourTrig"'` ("ValidSvc N" once a second; a
registration with AWDL adds 2, a peer-to-peer browse 1); `log` is a zsh
builtin, hence `/usr/bin/log`, and `process == "kernel"` keeps the log tool's
own line out. Enable and disable lines ("Enabling AWDL due to Mdns") show only
when nothing else holds AWDL. Keep AWDL-on tests under 20 s and on test types.
Remote access, headless: TEST ONLY variables, honoured only by a host that
does not advertise: `SILL_TEST_REMOTE_DIR=<dir>` (the identity and trust list
in a 0700 directory instead of memory or the keychain; the bare app's
`-SillPairAfter <s>` leaves `pairing.url` and `pairing.code` there, 0600, never
printed), `SILL_TEST_PAIRING_TTL=<s>`, `SILL_TEST_BACKOFF_SECONDS=<s>` (the backoff a TLS door
gives an address whose connections waited unadmitted or were refused, five failures in a minute:
a test client's `--pair-hold`s, refused handshakes or connections it keeps closing, from 127.0.0.1,
meet it, "Home door backed off 127.0.0.1 for 300 s: …"), `SILL_TEST_ORIGIN=vpn|internet` (loopback
counts as that origin),
`SILL_TEST_REMOTE_ORIGIN=vpn|internet|lan` (the same at the remote door alone, so
one loopback host serves a device away and one at home: away from home's
H8 and S4; without it a loopback client at the remote door is a relay on this
Mac, away from home (issue #326), and `lan` makes it this network, at home, "by
address", as every loopback client there was before) and `SILL_TEST_NO_ROUTER=1` (never ask the router; set it on every
headless host). Away from home and the link, headless (docs/remote-bundle-
plan.md, PR B): `SILL_TEST_PATTERN=picture:<path>` gives a synthetic host a
still picture for its Desktop (any image ImageIO reads, filling the frame:
photographs of a device, docs/iphone-duo-plan.md); `SILL_TEST_PATTERN=noise`
gives it a square of noise, so its stream follows the quality (on the software encoder about 14
frames a second, 3.6 Mbit/s at Low and 10.6 at Balanced), for a test of the
link through `sillrelay.py --rate-mbps 5`; `sillclient.py` prints `away=` and
`link=` on each kind 16, and `--expect` knows `awayBitrate`,
`awayCaptureScale`, `homeBitrate`, `homeCaptureScale`, `thisConnectionAway`,
`awayRunning` and `linkState`.
The Mac's pointer, headless: every synthetic host is a dry run (its input is
counted as `in.dry`, never posted, and activates or raises nothing) and never
reads the real pointer. TEST ONLY, honoured only by a synthetic host (anywhere else one
line says it is ignored): `SILL_TEST_POINTER_PATH=<file>` is a scripted
pointer on the test pattern, lines `T X Y` (seconds since the stream's first
sample, points in the 1512×949 pattern, outside allowed; `#` comments; at most
10,000 steps and 1 MiB, a bad file refused whole with one line): the test
pattern then has a pointer, a test client's input lands in the pattern's space
and a dry-run pointer event moves the scripted pointer (the newer of it and a
step wins); `SILL_TEST_NO_SCREEN=1` makes the window catalog leave ScreenCaptureKit alone (an empty
window list, no thumbnails, no display lookup), so a test host with a client connected asks
macOS for no screen recording: every ScreenCaptureKit call counts against the responsible app's
grant (Claude's, for a host an agent runs), and macOS reminds the person once a month and after
every rebuilt binary; set it on every headless host whose test needs no real window.
A `--synthetic` host's Apps list reads this Mac's own disk alone (of the home folder, ~/Applications
alone), never its other volumes (#370), so it never makes macOS ask the app that runs it whether it
may read a removable volume or the Downloads folder.
`SILL_TEST_SOFTWARE_ENCODER=1` starts on the software encoder, with
no launch probe and no re-check, so a test never touches the hardware encoder
(60 fps at most: a 120 fps sampler test needs the hardware, and so the
no-device check); `SILL_TEST_INPUT_LOG=1` prints each event the dry run would
post, "Test input: key 49 down (command)" with the flags it was made with (a
typed character's down after a line saying what it types, "Test input: typing
"H"", TypedKeys), and
a pointer or scroll event with those the last keyboard event would have left
in the HID state table, a button's with where it goes ("Test input: left mouse
down (none) at 756,474"), a scroll's with its point deltas, phase and place
("Test input: scroll dy -12 dx 0, gesture changed (none) at 833,442": positive
dy moves the content down, so the sign shows which way a device's scroll went,
and every event of one scroll lands at one place), a move's and a drag's with
the travel it carries ("Test input: pointer move (none) delta 15,0"), a line of its
own before a key that carries more than its modifiers ("Test input: the next key as
a keyboard's: fn, keypad, left control", KeyEventFlags), and each
check a key's up arms ("Test input: key 55
up: the table read again in 0.25 s for command"): what a device's keys and
buttons leave for its next click (KeyStrokes), without posting anything; and
where a device the Mac stops serving stops landing input ("Test input: iPad is
no longer served: only the up of a key or a button it holds down goes from
here on.", RevokedInput). An
Apple Pencil's messages (kind 45) print the same way: "Test input: pen enters",
a point with its pressure and tilt ("Test input: left mouse drag (none) at
484,475 pen 0.400 tilt 0.54,0.00"), and a point of a stroke how far back the stroke
clock timed it (PenClock: ", timed 296.3 ms back" for one that came late in a
burst), "Test input: pen leaves" (it needs the
scripted pointer, SILL_TEST_POINTER_PATH, as all input to the test pattern
does). `SILL_TEST_PEN_CLOCK=arrival`, read by every host (Sill.app too, as
SILL_TEST_USER_ACTIVE: it changes only the times of a Pencil's events), turns the
stroke clock off for a run, each event timed as it is posted, so drawing apps can be
compared with and without (`stroke` says the default; one line at start either way).
A Pencil's down on a test host's sleeping display (SILL_TEST_DISPLAY_ASLEEP) is held
back as a press is: a plain pen move where it landed, no down, and no up.
A sleeping display, headless: a test host declares no user activity and counts
`disp.wakeDry` where a real one would declare (`sillclient.py`'s connect, a tap,
a key; never a pick, nor a move right after a restart). TEST ONLY
`SILL_TEST_USER_ACTIVE=remote`, taken by every real host and Sill.app too
(`open --env SILL_TEST_USER_ACTIVE=remote /Applications/Sill.app`, Sill quit
first), declares `kIOPMUserActiveRemote` instead of Local; it acts on this Mac's
display, so it is Noah's to try (docs/DEVELOPMENT.md, A sleeping display).
The device floor, headless: `SILL_TEST_MIN_DEVICE_VERSION=1.2` raises the floor
of a host that does not advertise (a device below it, or one that sends no
hello, gets kind 22 "update" and is closed; a value that does not parse is
ignored with one line), and `SILL_TEST_GOODBYE='<JSON Goodbye>'` makes its
refusals send that payload instead (a reason the device does not know).
Pairing from the terminal (issue #180, TerminalPairing; docs/steps/2026-12-15-pairing-cli.md):
`/Applications/Sill.app/Contents/MacOS/Sill --pair-code [--no-qr]` in Terminal or over SSH, with Sill.app
running as the same user, asks for this Mac's password (Open Directory checks it, in Sill) and prints the code
and the link's QR code; it waits, and Control-C closes the window it opened. `--pair-code --help` says so.
Settings › Devices' "Pair from the terminal" (`terminalPairing`, on unless set; `-terminalPairing 0` for one
run, `-SillSetAfter '<s> terminalPairing=0|1'` in the bare app). The socket is
`~/Library/Application Support/Sill/Terminal/pair.sock` (its folder 0700); its lines in Sill.log start
"Pairing from the terminal:" and never carry the code. TEST ONLY, the bare binary alone (Sill.app ignores both):
it listens, and its `--pair-code` dials, only with `SILL_TEST_TERMINAL_PAIRING_DIR=<a 0700 folder>`, and with
`SILL_TEST_TERMINAL_PASSWORD=<text>` a `--synthetic` host takes that text instead of asking Open Directory and the
command sends it instead of reading the terminal. The live tries, as the branch ran them: a bare
`SillMenuBar --synthetic` host with the usual loopback variables, `SILL_TEST_REMOTE_DIR`, both of these and
`-SillQuitAfter 50`; then `.build/release/SillMenuBar --pair-code` with the same two, and
`sillclient.py PORT 3 none --pair-code=CODE --identity=DIR` with the code it printed. Never with a real
password, and never against Sill.app.
AI agents (issue #479; docs/steps/2026-12-25-mcp-server.md), TEST ONLY so far: `SillMenuBar --mcp` speaks the Model
Context Protocol on stdin and stdout and passes an agent's steps to the running host over `agent.sock`. Sill.app takes
no agent (its `--mcp` says so and exits 1, and it opens no socket). The bare binary does on a `--synthetic` host with
`SILL_TEST_AGENT_DIR=<a short folder path of this user's>` alone, with hands that touch nothing ("(stand-in) would click"
in the log), and `SILL_TEST_AGENT_ANSWER=allow|look|no` is what the person answers (anything else: no answer, 45 s).
`/usr/local/bin/python3 -I Scripts/agent-check/live.py OUT [allow|lock|look|no|silent|door|all]` runs the gate against
`.build/release/SillMenuBar` (about 2 minutes); `Tests/checks/agent-link/run.sh` runs both ends with no host.
After a crash Sill.app starts its own program once as `Sill --after-crash …` (seven arguments only a Sill writes:
CrashReopenPolicy.Asked), which opens Sill again, or says in Sill.log why not, and ends
(docs/steps/2026-12-27-reopen-after-crash.md). Never start it by hand: it opens Sill. The bare binary and the CLI neither
do this nor take the argument (the bare binary ends at once), and `-SillReopenWhenStuck NO` turns it off for a run together with the stuck
Sill's. There is no test hook: `Tests/checks/crash-reopen` runs the handler and that short run for real, in processes of its own.
Pairing at home, headless: `SillHost --synthetic --pairing` (the bare app's
home door always speaks TLS, as Sill.app's does) with `SILL_TEST_REMOTE_DIR`,
`SILL_TEST_NO_ROUTER=1`, `SILL_TEST_SOFTWARE_ENCODER=1` and
`SILL_TEST_LOOPBACK=1`; the CLI prints its code and link, and again after each
ask. The door and pairing hooks are TEST ONLY and honoured only by a test host
(DoorPolicy.isTestHost: one that does not advertise and is not Sill.app's own
executable; anywhere else TestHooks prints one "ignored" line for each set),
and so are the ones above (SILL_TEST_SERVICE_TYPE and the rest):
`SILL_TEST_CABLE_INTERFACE=<if>` counts a client scoped to that interface as
one on the cable to an "iPad" (serial TEST) and lets this Mac's own address
there through, so a client at this Mac's link-local address on it
(`sillclient.py --host=fe80::…%<if> --pair-ask=cable`) stands in for a device
on the cable, and the simulator's `-SillCableTest 1` for the device's side
(lo0's `fe80::1%lo0` keeps such a test on this Mac: with
`SILL_TEST_CABLE_INTERFACE=lo0`, SILL_TEST_LOOPBACK's listeners are there
instead of at 127.0.0.1); `SILL_TEST_CABLE_ANSWER=allow:<s>|deny:<s>|none` lets
a `--synthetic` SillHost ask about a device on the cable as Sill.app does: the
question is printed and answered so `s` seconds later, or never;
`/usr/local/bin/python3 Scripts/cable-ask-check/live.py OUT` runs both states of
the switch against such hosts (`sillclient.py`'s `--pair-waits=S` and
`--pair-plugged` play the device); `SILL_TEST_LOCKED=1` makes
this session's screen locked for the run, and `SILL_TEST_LOCKED_FILE=<path>`
read at each look (once a second while a device is connected, and at an AI agent's steps): `1` the screen
locked, `2` off console (another user), `3` macOS not answering whether it is locked
(with `SILL_TEST_LOCK_IGNORE_MAC`), anything else nothing, so `echo 1 > $F`,
`echo 2 > $F` and `echo 0 > $F` lock, switch and unlock a running test host
(docs/locked-mac-plan.md: a black placeholder, no windows, apps, menus, gestures,
sound, clipboard, pointer or cursor shape, input only from a paired session at a
locked screen and from nobody off console, the unlock after a 2 s settle);
`SILL_TEST_LOCK_NOTIFY=<me.saffer.sill.test.…>` reads the screen's lock state
from a notify name of the test's own (set it with notify_set_state and
notify_post: the CLI's immediate path; an unlock may be posted as loginwindow posts
it, under a second name, `<name>.unlocked`), `SILL_TEST_LOCK_NOTE='<s> <name>; …'`
delivers loginwindow's or NSWorkspace's notifications to SessionLock's handler on
cue (nothing posted: never post those names, other apps hear them), and
`SILL_TEST_LOCK_LOG=1` prints each look's witnesses; `sillclient.py`'s list line
says `locked=1` and `offConsole=1`, `--dump=DIR` saves what arrived when with the
parameter sets and keyframes, and `--raw7` and `--raw15` send a launch and a
window's button; `Scripts/lock-check/live.py OUT [poll|start|notify|paired|view|unlock|all]` runs a
test host through all of it and decodes the keyframes (`build.sh` first);
`SILL_TEST_ASK_QUIET=<s>` shortens the 10 minutes of quiet
after the Mac's Cancel or a stop; `SILL_TEST_ASK_FROM_THIS_MAC=1` skips the
ask rule's step for an ask from this Mac itself (answered `openOnMac` unless a
window is open, and lighting no menu item), so a test client on this Mac opens
windows; `SILL_TEST_REQUIRE_PAIRING=0` (the CLI's) turns Require pairing off
at `--pairing`'s door for the run, so an unpaired device's session can be
tried (`sillclient.py --tls --identity=DIR --pin=none`). The bare app takes
`-requirePairing NO`, `-pairOverCable YES` (Pair over the USB cable without
asking), `-SillSetAfter '<s> requirePairing=0|1,pairOverCable=0|1'`,
`-SillCancelPairingAfter '<s>[; <s> …]'` (the window closed as its Cancel
does), `-SillCableNoticeAfter <s>` (the cable notice for a sample device) and
`-SillMenuAfter '<s>[; <s> …]'` (the status menu in the
log, line by line). Sill.app itself ignores every `-Sill…After` hook,
`-requirePairing`, `-pairOverCable` and `SILL_TEST_REMOTE_DIR` with one line each (any process
can start it with arguments and its grants); `-SillRenderPreviews`,
`-SillLogFile` and the encoder's variables still work there. Require pairing
and the trust list live in the login keychain (service
`me.saffer.sill.remote`, accounts `paired-devices`, `require-pairing`, `cable-pairing` and, once a device that takes it has connected, `quantum-key` and `quantum-note`,
beside the key "Sill Remote Access"), never in UserDefaults; Settings ›
Devices' Remove forgets one device, and deleting those items makes this Mac
new to every device. Two hosts under one Bonjour name (a Mac that took
another's name, the security scan's finding 3): run each without
SILL_TEST_SERVICE_TYPE (whose registration is "Sill test ‹pid›") and advertise
it in turn with `dns-sd -i lo0 -R "Studio f3" _silltest._tcp local PORT
r=<16 base64url characters> p=0`, on lo0 alone (on every interface the
simulator dials this Mac's other addresses first, which a loopback host never
answers); the bare `SillMenuBar --synthetic -requirePairing NO`, under a name
of its own and with `-SillLogFile`, is an open door.
The Mac's menus, headless: `swiftc -O Scripts/menufixture.swift -o
$T/menufixture -framework AppKit`, then `$T/menufixture serve $T/fixture.log
60` (it exits by itself, 120 s at most, and can never take the front) and a
synthetic host with `SILL_TEST_MENU_PID=<its pid>` (honoured only by a host
that does not advertise; "Test menus: …" at start): the test pattern's menus
are then the fixture's, read and pressed without activating it. `python3
Scripts/sillclient.py PORT 20 desktop --menus --fetch=4@3 --press=4.0@5` (with
SILL_TEST_MENU_PID in the client's environment too) prints each kind 24 on a
line, and `$T/menufixture label PID` what the last press set ("A"); `kill
-HUP` inserts an item at the top of Probe in place (the ids below it move: the
host's next read of a moved place moves the version), `-ALRM` gives Probe a
new menu, and `-USR1`/`-USR2` give Probe › Rebuilt one.
`--menu-selftest=menufixture` reads it. Presses go only to the fixture, and a
real app's menus are read only with `--menu-selftest=TextEdit`, never a bare
`--menu-selftest` (the frontmost app); the plan's §10 has the gates.
The bare app takes `-remoteAccess 1 -remotePort P`, `-SillSetAfter '3
remotePort=P2'`, `-SillPairAfter <s>` and `-SillUnpairAfter <s>`; its
`-SillRenderPreviews` adds the Remote Access pane's states and the pairing
window's (and `pairing-sharingnotice-*`, what screen sharing shows in its place). A session through a shaped link: `python3 Scripts/sillrelay.py
--listen 0 --to 127.0.0.1:P --delay-ms 150 --rate-mbps 2`, then
`sillclient.py RELAYPORT 90 desktop --tls --identity=$T/a --stats` after
`--pair-url=URL` once. Never let a test binary take a connection from another
machine: the Application Firewall prompts. `SILL_TEST_LOOPBACK=1`, honoured only
by a host that does not advertise, makes both doors of a test host listen on
127.0.0.1 alone ("Test listener: loopback only …"; `lsof` lists
`127.0.0.1:PORT`); a device on this Mac, the simulator included, and the test
clients reach it by 127.0.0.1. Reset the app's remote settings with
`for k in remoteAccess remotePort internetAccess remoteAddressName
remoteDevicesSeen; do defaults delete me.saffer.sill.mac $k; done`.
Debug harness (simulator; the iPhone Duo's from the iOS 27.1 runtime, folded
by Tests/duorig): launch arguments `-SillLayout 951x669` (inner landscape) /
`669x951` / `466x678` / `678x466` (the cover), each with the safe area its
display gives Sill, the status bar's strip included but on the stream screen
upright with `-SillHinge half` or `flat` (`-SillSafeArea T,L,B,R` sets
another; the first guesses, `1000x710` / `710x1000` / `500x710` / `710x500`,
have none), `-SillLayout device` (no fake screen: the mock in the simulator's own
window, with its safe area, hinge and fold, turning with it, for a Duo folded while
the app runs: Scripts/harness-photos.sh's `--then`, whose `do=` steps reach HarnessDo
by a notification inside the simulator), `-SillMockVirtualDesktop 1` (a mock Mac
whose Virtual Desktop follows the picture's space as a Mac's does: the console's
`mock: the Virtual Desktop follows: …`), `-SillSmallTrackpad under|beside|corner`
(the mockups of a Small Trackpad on the Duo open flat, SmallTrackpadMock), `-SillHinge
closed|half|flat` (the hinge and a 40 pt fold across the middle of the longer
side; without it the harness knows no hinge, even on the Duo's simulator;
`closed` at 466x678 also stands in for what iOS reports in the cover's camera
column upright, as the real Duo reported it on iOS 27.3: the camera and its box
(384, 0, 82×84), nothing for the pill iOS draws under it; the stream screen's
rows reach past what is kept (the box and that pill, CameraCorner.kept);
`-SillCoverBox N` puts the iOS 27.1 simulator's box instead, 84 wide and N pt
tall (170 the simulator's), `-SillCoverBox column` a box down the whole column
(in either pose), `-SillCoverBox none` reads nothing, as before iOS 27.1; at 678x466 the camera
and its box (0, 0, 84×82) on the cover sideways, whose picture under the bar
reaches past them, and with `-SillSafeArea 0,0,34,84` the other turn's, half a
turn round at the bottom trailing corner),
`-SillLive 1` (real client inside the frame), `-SillDrawer 1`, `-SillDrawerOpenAt <s>`
(the Apps list opened s seconds in as its button opens it, motion and all),
`-SillSlowMotion F` (every motion on the stream screen F times slower, SwiftUI's
and Core Animation's, so a photo at a wait shows one frame of it),
`-SillSpotlightPlace bar|menus` (Spotlight on its side, issue #549, as a bar button
after Keyboard or as the Menus pull-down's first item whatever the room, while the
Desktop streams; DuoPosture.spotlightPlace without it), `-SillWindowMenu N`
(the Nth thumbnail's lights open; 1 the first), `-SillWindowFullScreen N` (the Nth mock window is in the Mac's
own full screen: its green light says Exit Full Screen, and Aa is hidden while it streams),
`-SillWindowMinimized N` (the Nth is minimized to the Mac's Dock: its last picture dimmed under the Dock's mark, Bring
Back on its yellow light; with `-SillWindowNoPicture 1` its app's icon, as when the Mac has no picture of it),
`-SillActive none|desktop|<windowID>` (mock), `-SillHUD 1` (diagnostics overlay),
`-SillTouchPad 1` (the touch controller, whatever its switch; `-SillTouchPadDemo 1` a
stick pushed and A and RT held, `2` the D-pad up right and R3, `3` a finger on its trackpad, with the console saying which view a
touch on each control and on the trackpad reaches, `4` one just landed there, its light halfway out; `-SillTouchPadPane drawn` the
trackpad's pane as iOS 17 to 25 draw it, on an iOS with Liquid Glass; `-Sill.touchControllerTrackpad 0` without the trackpad; `-SillTouchPadClicks cap` L3 and R3 named on the sticks'
caps instead of buttons of their own; `-SillTouchPadNote on|off|notReady|unpaired|full|locked|offConsole|update`
`on` games have it, so nothing is said; the others why no game has it, as if the Mac had said so, on it and under its switch; `-SillTouchPadSide row|stacked|lowest`
how low it goes on its side, `row` without it; `-SillTouchPadWay up|upright|right|downright|down|downleft|left|upleft` that way of its D-pad
held; `-SillPads 0|1|2` Settings' Connected Controllers as with that many real controllers, made up, nothing connected; `-Sill.combineControllers 1`
Combine Controllers on for one run; `-SillPadDemo 1` a controller of GameController's own making connected and
held, with `-Sill.gameController 1`; a Debug build says every controller event on the console, "controller: …"; `-SillSettingsScroll gamepad` the panel at Game Controller's rows),
`-SillSettings 1` (Settings open: the whole-screen pane), `-SillMacMenu
code|blender|long|stale|noaccess|none|slow|timeout|refuse` (the mock Mac's
menus; `code` by default, VS Code's ten), `-SillMenusOpen 1` (the Menus
pull-down opens after launch) or `-SillMenusOpen 'File/Open Recent'` (opens
on that menu, each level fetched on the way), `-SillMenuPress 'File/Save'`
(chooses that item once the menus are in; both live too, but only on the test
app's menus through a test host: `-SillConnect` to a loopback address, no host
version, menufixture's top level; anything else prints "refused"),
`-SillMenusAt <s>` and `-SillMenusCloseAfter <s>` (when the pull-down opens,
and closes after it), and on an iPad `-SillMenuBarLayout perMenu|replace|one`,
`-SillMenuDump 1` (the main menu's root after each build, on the console),
`-SillMenuBuildTwice 1` and `-SillMenuNoView 1` (the insertion's guards),
`-SillSecondWindow 1` (a second window 2 s after launch: the bar then gets
none of the Mac's menus; the console's "menus: …" and "menubar: …" lines say
what happened) with `-SillWindowFrontAt <s>[,<s>…]` (in the normal app: the window out of
sight comes to the front at those seconds; the console's "window: …" lines say what each window's
session does, #359), `-SillSettingsCase
default|cli|software|custom|vdproblem|vdstream|legacy|pending|timeout|direct|
directlink|nodirect|wired|noroute` (the mock Mac's settings; it answers a pick
after 0.35 s; the readout's route is Wi-Fi except `directlink` Direct, `wired`
Wired, `noroute` none, and `remote`, `remoteinternet` and `remoteslow` none,
where the route line says how), away from home's and the link's settings cases
`away|awaymixed|awayhome|linkbehind|linkmixed|linklow|linkstalled` (the header's
away line, the footnote, the callout; `linkstalled` shows none) and
`-SillLinkLine behind` (the mock reports the link behind: the stream's line),
the Mac's sound's `-SillSound on|muted|off|failed` (the mock Mac sends it, Send Audio on:
Mute off or on; the mock plays nothing; Send Audio off; or on with macOS's silence, the key row's Sound orange),
`-SillSoundTapAt <s>[,<s>…]` (the key row's Sound tapped then), `-SillSoundMenuAt <s>` (its menu opened then, for a photo), `-SillSoundOffAt <s>` (the mock Mac turns Send
Audio off then, as another device would: the line over the picture), `-Sill.soundKey 0` (Sound Key off for one run,
in the normal app too) and settings cases
`sound|soundoff|soundnote|nosound` (the Send Audio switch on, off, on with the
Mac's note, or a Mac without sound: the switch off and disabled, "Update
Sill…", no Mute; `default` is Send Audio off with Mute), the Virtual Desktop's
`vdesk|vdeskon|vdeskunpaired|vdeskunavailable` (its switch after Virtual Display's:
off; on and shown, 1218 × 800 at 60 Hz; on a session the Mac does not say is paired,
disabled; off where the Mac cannot make it, disabled with its note; `default` is a Mac
before it, no row; Open Apps on the Virtual Desktop's row under it only for a Mac on Sill 0.7.x
since 2026-12-15, so in these cases no longer, and `vdeskappsoff` the Virtual Desktop on and shown with
that setting off) with `-SillSettingsScroll vdesk` (the panel at its row); Fill the Picture's row under Virtual Display's (on in every case but `filloff`,
no row from an older Mac: `nodirect`, `nosound`) with `-SillSettingsScroll fill`; Bring Windows to the Desktop
and Fill the Desktop (DesktopPick, after "Applies to every device…") in every case but `legacy`,
`-SillSettingsCase hdroff|hdron|hdrother|hdrnovd|hdrbehind` Color, HDR's row (with `-SillHDRScreen 1`, since the
simulator's screen shows none; `-SillSettingsScroll hdr`): SDR, HDR, another device in the way, the Virtual Desktop off with an HDR screen of the Mac's streaming, and
the encoder holding about 90 of 120 (the notice over the stream, without `-SillSettings 1`, and the callout in Settings),
`-SillSettingsCase bringold` a Mac on Sill 0.7.x (no `desktopPick`: both dimmed with "Needs a newer
Sill for Mac…", and the old Open Apps on the Virtual Desktop row shown), `-bringWindowsToDesktop 0`
and `-bringWindowsFill 0` the switches off (launch arguments, never saved), `-SillSettingsScroll bring`
the panel at them; Start on the Virtual Desktop (DesktopDisplays, right above them) in every case with the
Virtual Desktop's setting, dimmed by `vdesk` (it is off) and `bringold`, `-startOnVirtualDesktop 1` on (a launch
argument, never saved), `-SillSettingsScroll start` the panel at it; `-SillSettingsScroll
sound|mute` (the panel at the Send Audio row, or at the Mute row under it), and in
the normal app and under `-SillLive 1` `-SillSoundSink manual|device` (manual
rendering, no output device: the simulator's default in every build; `device`
plays through the Mac's speakers, never in a gate) with `-SillSoundVolume 0`,
`-SillSoundToggle <s>[,<s>…]` (Mute flipped at those seconds),
`-SillSoundSwitchAt <s>` (Mute on, then off a second later) and
`-SillSettingsScript`'s `set sendAudio=1|0` (the device's Send Audio switch); the
console's "audio: …" lines say what happened (the format, the engine and its
latencies, a line a second, each jump with its size and cause, and in manual
rendering where each click of a synthetic host's test tone was heard),
`-SillStats compact|full|off` (Stats for Nerds, docs/stats-plan.md: the overlay on for the run at that size, made-up
figures in the mock, still; `off` hides it whatever the switch says), `-SillStatsMac old|battery|ethernet|cable` (the mock's Mac: an
older Sill for Mac, whose rows say a newer one shows more; one with a battery; one reached on its Ethernet; one on the USB cable, with the longest rows), `-SillStatsTick 1` (the mock's figures
change once a second, as a session's do: the CPU cases), `-SillStatsMic 1`
(this device's microphone in them, its level a scripted voice, moving under `-SillStatsTick 1`, else still; never a
microphone) with `-SillStatsMicLook bars|bar|wave` (the meter's three drawings, DEBUG), `-SillSettingsScroll stats` (the panel at the switch: Picture and Display's page, its last row),
`-statsForNerds 1` (the switch itself, stored on for the run),
`-SillFrameTest duo|pad|touches|<cases>` (docs/frame-pace-plan.md, FrameTest.swift: no connect screen, no Mac, no network:
the device encodes a moving picture itself and plays it at 120 frames a second through the stream's own path, the screen
asked for the stream's rate and not, by iOS's layer and Sill's renderer, then counts how often a dragged finger's moves are
handed over; each result stays on the screen and prints as "frametest: A …"; a case is `2804x1700@120/own/none`),
`-SillHDRTest 1` (HDRTest.swift; no connect screen, no Mac, no network: whether this device's screen goes over white for Sill. The
letters HDR at 4 times white in a white square, by Sill's frames and view (five ways) and by two references with nothing of Sill's in them
(light drawn by Metal, and the frames of a video file written on the device, in iOS's layer). First
one after another, half a minute, with the most room iOS says the screen has; then all at once in numbered boxes, one of them plain: tap those
that shine brighter than their white frames, then Done. What it means stays on the screen for one screenshot and prints as "hdrtest: …"
with each layer's settings and the frames' format. What was tapped goes before iOS's number. `-SillHDRTestTap 1,4` taps for the harness, 0 for
none; on a simulator, whose screen never goes over white, the video reference stays empty), `-SillHDRLog 1` (a session's own "hdr: …" line once a second while its picture is HDR:
every screen's room now and at most, the brightness, Low Power Mode, the heat, the layer's settings and what is round it, and the light of
the last keyframe, which Stats for Nerds then says too: "… 8× at most · picture brightest 3972 nits (39.7× the Mac's white), largest white area 204 nits (2.0×)"),
`-SillHDRCompare 1` (HDRCompare.swift, in a session: the left half of the picture is a test picture this device draws itself, through the
stream's own view, the right half the stream; a Mac that shows the same picture, Scripts/hdr-check/ComparePicture.swift, over its whole Virtual
Desktop with Color on HDR meets it at the middle, and no seam shows where Sill is right; not with the picture zoomed on another part), `-SillHDRCompare 2` or `3` (no Mac: the
same picture in two halves, the left saying it gets 500 nits bright, as the stream does, the right 1,000 or 4,000),
`-SillFrameTestSeconds N` (a case's time, 4), `-SillScreenAsk 0` (the screen asked for nothing, as before 2026-12-22, in a
session too), `-Sill.evenMotion 0|1` (Even Motion's switch for the run, docs/frame-pacing-plan.md; on unless turned off; in every build,
with `-SillEvenLead <ms>`, a fixed lead in place of the one from this device's decoding; `-SillFrameTest motion` plays uneven frames
without it and with it, by iOS's layer and Sill's renderer, `even` with each of four leads, `rates` streams of 60, 75, 30, 120 and 80
on a screen asked for the stream's rate and for others (`askN`), with the hand at it now and then (`hand`); its cases' words `bare`, `leadN` and `look` are
in FrameTest.swift; `-SillSettingsScroll language` (the Language row, last on Look; `-AppleLanguages '(ja)'` for one run says 日本語), `-SillSettingsScroll evenmotion`, its row, which needs `-SillScreenFPS 120` on a simulator), `-SillLatency 1` (docs/latency-plan.md, DEBUG: in a session, how long after the Mac draws something this screen shows it, and a tap there and
back, with `Scripts/latency/build.sh codewindow`'s window on the desktop shown; `picture` or `taps`: one of the two; `-SillLatencySeconds N` a
stretch, 8; `-SillLatencyTaps N`, the test clicks by itself, for the simulator), `-SillFrameLog 1` (each second's "frames: 118 came, …": what became of them, FramePace.Second),
`-SillRecording count|starting|on|low` (the mock's recording of the stream, #284: the count, "Starting…",
the light, the light low on space, over the picture and as the row pinned at the top of Settings; no
recorder runs), `-SillRecordingNote saved|parts|left|ended|space|failed|gaveup|nospace` (the note after
one, kept: over the stream, in Settings' top row, on the connect screen), `-SillSettingsScroll recording`
(the panel at This iPad's recording rows), and live `-SillRecordFor S` (Start Recording 3 s after the
stream screen shows, Stop S s after the light; the movie in the simulated device's Documents/Sill
Recordings; the console's "recording: …" lines) and `-SillRecordingSpace <bytes>` (the free space the
recording's space rule reads, in the normal app too),
`-SillSettingsScript '<t> set K=V[,K=V] | suggestion | disconnect; …'` (a live
session to a synthetic host on loopback: the panel's controls, the link
callout's button and Disconnect, t seconds after the first window list), `-SillMoveHomeTest to:HOST:PORT|refused|
other:PORT` (with `-SillDialSaved 1`: the saved Mac listed as a network row a
second into the remote session at a door that speaks TLS, so the move home
runs against a synthetic `--remote --pairing` host with SILL_TEST_REMOTE_ORIGIN
and SILL_TEST_REMOTE_DIR, dialed pinned to the saved Mac's key), `-SillDialSaved
remotely` (as Connect Remotely: never moves home),
`-SillQuickOpen <Mac ID>|first,desktop|virtual|last|app:<bundle ID>` (a quick launch at launch, as a widget's tap
will be: that saved Mac's row dialled once it is listed, then what it names; `last` needs the App Group; with `-SillQuickOpenAgain 1` at each `xcrun simctl spawn UDID notifyutil -p me.saffer.sill.quickopen` instead, with `link` by a widget's own link through iOS;
what came of each link and press is in the Mac's log, `client … says: Quick launch: …`, and a Debug build keeps the same lines, with each time Sill came
to the front, in its Documents: `xcrun devicectl device copy from --device UDID --domain-type appDataContainer --domain-identifier me.saffer.sill
--source Documents/quick-open.log --destination FILE`, on the person's word alone),
`-SillWidgetGallery light|dark|tinted|clear[,square|,low]` (Sill's widgets on one page, by their own views with a made-up
shelf and no Mac: the wide ones, `square` the square ones and the Lock Screen's, `low` at a small iPhone's and an iPad mini's
sizes; Scripts/harness-photos/widgets.cases, with `-SillLayout device` as every harness photo has a layout. The extension itself, SillWidgets, is built and embedded with the Sill scheme; its
form, the gallery and Control Center show only on a real Home Screen),
`-SillLiveGallery light|dark` (Sill's own Live Activity in every state on one page, by its own views: the cards, the island's
signs with and without room, the held island's words; Scripts/harness-photos/live-activities.cases, with the Settings rows:
`-SillSettingsScroll live`, `-Sill.liveActivities 0` the switch off, `-Sill.liveActivity.files|microphone|wayBack 0` one
unticked, `-SillLiveAllowed 0` as if iOS's own switch for Sill were off. The real card, the island and iOS's card for files show
only on a device: the console says `live: …` and `files: iOS lets this transfer go on after Sill leaves`),
`-SillConnectCase names` (this device's names for its saved Macs on proven rows; `-Sill.macNicknames '<JSON>'`
seeds them for one run, nothing written back), `-SillSettingsScroll name` (This iPad's Name row), and
`-SillConnectCase looking|hint|nearby|methods|versions|denied|update|notice` (the connect screen in a discovery
state; `methods` has a row ending in each word, none, and long names; `versions` each Mac's version of Sill
beside its word, #496: 0.7.1, a nightly's build, an older Mac's none, none beside Not paired, a long name, a
Remote row; `update` a
Mac's refusal with "Update Sill in the App Store" when `-SillAppStoreURL
https://apps.apple.com/app/id000000000` gives it an address, `notice` a goodbye
reason the device does not know; the mock never browses) and remote access's `remote|addmac|addcode|addcodeerror|
pairing|remotedial|remotefail|camera|externalpair` (`-SillRemoteFailure
vpnoff|timeout|timeoutip|nocellular|refused|dns|wrongmac|revoked|notsill|noaddress|gaveup|quit|removed|
remoteoff` picks remotefail's words; under vpnoff, timeout, timeoutip, nocellular, refused and notsill the line that
says which way the dial went, with Copy, #525), the settings cases `remote|remoteinternet|
remoteslow|remotepair|remoteoff|noremote`, `-SillSettingsPage picture|sound|touch|bar|keyboard|controllers|pencil|files|recording|connection|look|about`, `-SillSettingsDeep test|figures` (with `-SillSettingsPage connection`: the Connection Test's page or All Figures over it) and `-SillConnectionTest start|running|good|weak|cable|away|streaming|older` (that page in the state named, every figure made up, nothing measured or sent)
(Settings opens on that menu's page instead of its first screen; since 2026-12-21 every `-SillSettingsScroll <key>`
opens the page of its row and scrolls it there, the keys in SettingsMenus.anchor, `textfields` among
them, `cameracorner`, `hinge`, `aa`, `getfiles`, `sync`,
`unlock`, `background`, `live`, `direct`, `away`, `smoothing` and `tour` new with the menus, `keyrow`, `shake` and `dictation` with Bar and Keys
(`keys` is its Keys group since; `laptop` Laptop Keyboard's section), `awayrate` High Frame Rate Away's
since 2026-12-22, whose row shows with `-SillScreenFPS 120`; `fullscreen` stays on the first
screen; Settings itself always opens on its first screen), `-SillSettingsLook current|a|b|c` (since 2026-12-22, one of
the four looks of Settings' first screen for this run: SettingsLook; the look Sill has is `SettingsLook.standard`),
`-SillSettingsGo '<s> <step>[; …]'` (Settings' own moves, s seconds after the pane appears, each by the path a finger's
takes, SettingsHarness: `open <page>`, `back`, `scroll <page>|<row>` that row to the middle, `swipe <0…1>` a finger
holding the page drawn back that far (that share of the screen's width; two pages side by side go with the finger), `lift` it lifted, `roll <s>` the rows scrolled up and down that long, `touch` says whose
rows a finger in the middle would land on, `rest <pt>` those rows let go of to stop that far down (`SettingsFold`; the console says where they do), `turn <W>x<H> [laptop|book]` the pane laid out as on a stream
screen that size, folded or not, at the corner of this one; the search over the list of menus: `seek <words>` typed in it, `reach <setting>`
the name over what it found tapped, so that setting's menu opens at it; Favorites' own: `add` Add a Favorite tapped, `type <words>` typed in
its search, `pick <setting>` that line tapped (a `SettingsMenus.Setting`: `touchMode`, `mute`…), `shut` its Done, `edit` Edit and
Done, `minus <setting>` that row's minus, so Delete shows, `carry <setting> <pt>` that row held by its handle so far from its
place, `finger <setting> <pt>[ <pt>…]` a finger on that row's handle, by the handle's own code, moved so far in turn and left there, `up`
it lifts: "finger:" on the console says where it and the row are; with `-SillSlowMotion 20` a photo at a wait shows one frame
of a move), `-SillFavorites none|three|many|<setting>[,<setting>…]` (since 2026-12-25, Settings' Favorites
for this run, nothing kept; without it the list this device keeps, `Sill.settingsFavorites`), `-SillSettingsToggleAt <s>[,<s>…]` (Settings opened or closed as its button does at those seconds, its motion
and all, in the mock too), `-SillMoveFrames 1` (the frames each of Sill's own moves draws a
second, the latest three at the screen's foot; the whole of it, with Sill's work for one, on the console as "move frames:"
lines, which every Debug build prints; on a device the foot's line shows without it while Debug Mode is on, Settings'
switch under Stats for Nerds, in Debug builds alone:
docs/full-rate-plan.md), with it `-SillFullRate 0` (the screen asked for nothing, SwiftUI told nothing and everything published
under Settings, as before 2026-12-23), `-SillFullRateClock 0` (SwiftUI's own clock left at
60, as before 2026-12-24), `-SillFullRateAgain 0` (that clock not started again where SwiftUI lost it), `-SillSettingsScrollTo 1` (Settings'
rows scrolled to their place as it opens, and made twice to see whether they fit, as before 2026-12-24), `-SillSettingsPlain 1`, `-SillSettingsFade 0`, `-SillSettingsStill 0` and `-SillSettingsSpring 1` (Settings with
plain cards for its rows, its rows' edges not masked, its insides animated by what moves them, or its motion until 2026-12-24) and `-SillSettingsNoise 1` (a window's
picture four times a second, as while a Mac streams), `-SillSettingsFoldLine 1` (the half-open Duo's fold drawn over Settings' one
list), `-SillSettingsRulers 1` (each group of Settings' rows outlined, with where it stands and its
size), `-SillSettingsEnd 1` (Settings'
parts scrolled to their ends), `-SillSettingsScrollArea 1` (each of Settings' scroll
views outlined in orange: where a drag scrolls the rows, the whole screen in one column out
to its edges, each of two pages side by side; none where the rows fit), `-SillSettingsSystemEdge 1`
(Settings' scroll views keep iOS 26's own scroll edge effect, which the pane turns off on every
edge: on the 13-inch iPad's sideways screen, drawn a quarter turn round, it blurs all but the
last rows; for photos of what it does, never a device's look),
`-SillMicCase ready|waiting|inuse|another|anotheroff|off|setup|unpaired|refused|older|denied|interrupted|noinput|window`
(the mock Mac a Sill.app that takes the microphone, Share Microphone's row in that state; without it the
mock lists no microphone and shows no row), `-SillSettingsScroll mic` (the pane at Share Microphone's row),
and in the normal app and under `-SillLive 1` `-SillMicOn 1` (Share Microphone on at launch),
`-SillMicPermission granted|denied` (the permission as if iOS said it, no prompt) and `-SillMicSource tone`
(a device records the test tone, never its microphone; the simulator always does, and never opens the
Mac's microphone through it); the console's "mic: …" lines say what happened (the offer, its claim and
pause, the Mac's word, the recording's epoch, the tap's buffers, a skipped message, a move's format again),
`-SillSettingsScroll gestures` (the pane scrolled to its
This iPad group; the mock Mac takes gestures, and a pen, in every case but `legacy`; `reverse`
to its Reverse Scrolling switch; `hold` to its Hold to Show Window Controls stepper; `pencil` to an
iPad's Pencil Pressure and Tilt row, off unless `-Sill.pencilPressure 1` turns it on for one run, in the
normal app too, and then the three under it, `-Sill.pencilIgnoreFingers 0`, `-Sill.pencilSmoothing 1`
and `-Sill.pencilBrushOutline 1` setting them; `appicon` to the
App Icon group over the version, docs/app-icons-plan.md), `-SillAppIcon <choice>|<name>` (that
group's stand-in for iOS's alternate icon name: a choice's raw value, `original`, `community`, `community2`,
`windowsill`, `ipadDesktop`, `laptopFold`, `glassPhone`, `retroBlue`, `retroSunshine`, `houseplant` or
`pointAndTouch`, or an unknown name; a tap moves the stand-in alone),
`-SillAppIconFailed 1` (its line for a change iOS refused), `-SillAppIconSet <choice>` (a tap's
real call a second after the group appears: iOS's alert in a photo, the icon iOS keeps at the next launch;
the console's `app icon: …` lines say what happened),
`-Sill.trackpadGestures 0` (the device's Three-Finger Gestures off for one run,
in the normal app too), `-Sill.reverseScroll 1` (its Reverse Scrolling on for one
run, in the normal app too), `-Sill.touchMode trackpad` (the device's Touch Mode at Trackpad for one run, in the
normal app too: the whole picture is the Mac's trackpad in every layout, the on-screen
trackpad's surface laid over it, which hands the Pencil and iPadOS's pointer on to
the picture; this device's own arrow shows; the tour's picture card is "The Picture
Is a Trackpad"; Settings dims Hold, Then Drag and Follow the Pointer, Direct Touch's
rows; anything else is Direct Touch; `-SillSettingsScroll touch` the pane at its row, #178; `-SillBadgeWhy 1` with the card its badge opens),
`-Sill.trackpadSpeed 1.3` (the device's Trackpad Speed for one run, 0.5 to 1.8 in tenths, in the normal
app too: how far the pointer moves for a stroke on the trackpad and on the picture in Trackpad mode; the five steps' words
of before 2026-12-22 read as their places, anything else as 1.0, the movement before the setting; `-SillSettingsScroll
speed` the pane at its row, #86; `-SillTrackpadSpeedLook title|thumb|ticks` its number beside its name, over the thumb,
or beside its name with the ends and the middle marked, DEBUG),
`-Sill.holdToLockModifiers 1` (its Hold to Lock
Modifiers on for one run, in the normal app too: a finger held a second on ctrl,
opt, cmd or shift locks it, #268; `-SillSettingsScroll keys` the pane at its
Keys group, on every device), `-Sill.dictatedLineBreaks 1` (its Dictated Line Breaks on for
one run, in the normal app too: line breaks in dictated text go to the Mac as
⇧Return and Return on its own still sends the message, #437),
`-Sill.macKeyCommands 0` (its Send ⌘ Shortcuts off for one
run, in the normal app too: on a Mac running the iPad app the input view claims no ⌘
shortcut with a key command, #129; `-SillSettingsMac 1` shows the pane as on a Mac on a
simulator, the row in Keys and no Touch Mode, nothing else acting as on one; `-SillSettingsScroll commands`
the pane at it), `-SillLocked cmd` and `-SillLatched shift` (the key row's modifiers
as a hold and a tap leave them, any of ctrl, opt, cmd and shift, comma separated,
so a photo shows the lock and the latch; only while a key row is on screen does
anything carry them: none on the device's side or in full screen), `-Sill.laptopKeyboardFlat 1` (with the next one,
Use When Open Flat on for one run: the same layout with `-SillHinge flat`, upright; the console's `duo: stream screen: laptop, …
taken as in the way, open flat`), `-Sill.laptopKeyboard 1` (Laptop Keyboard
on for one run, in the normal app too: Sill's own keyboard over the trackpad on an iPhone Duo half folded upright,
`-SillLayout 669x951 -SillHinge half --pose=laptop -SillHardwareKeyboard 0`, #403, and on an iPad upright,
`-SillLayout 744x1133 -SillSafeArea 24,0,20,0 -SillHardwareKeyboard 0` on an iPad simulator, the cases in `laptop-ipad-mini.cases` and `laptop-ipad-pro.cases`; `-SillLaptopKeys fn,g`
(DEBUG) with fn and caps tapped and any other key by what stands on it under a finger, nothing sent;
`-SillOwnFieldType '1 saf; 2 <return>'` (DEBUG) its keys pressed over a text field of Sill's own, s seconds after they came there: letters,
`<return>`, `<delete>`, `<left>`, `<all>`, `<iphone>` (iOS's keyboard, the hold) and `<keyboard>` (the field left); `-SillOwnFieldFocus 1` (DEBUG) the first text field on the screen given the cursor; `own field:` lines (DEBUG) say
which keyboard types into a field and what it has;
`-Sill.swipeToType 1` its Swipe to Type on, `-SillSwipe hello,hollow,hero` (DEBUG) a word swiped and its choices for a photo,
`-SillSwipe waiting` a swipe before there are words, `swipe:` lines (DEBUG) what the Mac's log is told, among them whether a finger reaches the keys;
`-Sill.tapSuggestions 1` or `0` its Word Suggestions on or off (unset, as Swipe to Type), `-SillTapped hello,help,helper` (DEBUG) three of them for a photo, faded with `-` first;
`-SillSwipeHunt 1` (DEBUG) iOS's words asked for anew and printed; a person's swipes, which a Debug build keeps in
`Library/Application Support/SwipeRecordings.jsonl` of its container, are measured with `Tests/checks/swipe-typing/run.sh
--recording FILE LIST` and copied off a device only on its owner's word; a Debug
build's `hands:` lines say each touch's width on the trackpad under it and what it was taken for), `-Sill.creaseStrip 0`
(its Controls in the Crease off for one run), `-Sill.creaseStripTrial down4,low8` (in every build: that strip's foot moved, `up` to 8 or
`down` to 12 points, at most as `tall` as said, 40 to 70, and its icons as `low` on it as 10; read once at launch and KEPT for the launches after it, until
`-Sill.creaseStripTrial drawn`; a Debug build's `crease:` lines say where the strip is and each finger that fell between its icons;
`-SillWindowMenu N` holds its Nth window, `-SillScaleOpen 1` opens Aa's ruler on it, `-SillMenusOpen 1` its Menus), `-Sill.thumbnailHold 0.3` (the thumbnails' hold at 0.3 s
for one run, in the normal app too; the console's `thumbnails: hold 0.3 s` when a bar
first reads it and at each change), `-Sill.followPointer 1` (its Follow the Pointer on for one
run, in the normal app too: with the picture zoomed, the portrait trackpad's pointer moves it near
the pane's edges and the pad's travel is divided by the zoom; StreamZoom.FollowPointer, PR #327;
`-SillSettingsScroll follow` the panel at its switch), `-Sill.largerPicture 1` (its Larger Picture on for one run,
in effect while a window streams, as the mock does but with `-SillActive desktop|none`;
the console's `larger picture: …` line says what the rule made of it;
`-SillVideoSize WxH` the mock's frame, `-SillLargerPictureToggle <s>[,<s>…]` the
switch at those seconds), `-Sill.keepInBackground 0|1` (its Stay Connected in the Background off or on for one
run, on without it since 2026-12-22, in the normal app too; the console's `background: …` lines as Sill leaves and comes back, and
`window: …` as one of several Sill windows goes out of sight and comes back),
`-Sill.pictureInPicture 1` (its Picture in Picture on for one run, #291;
`-SillPiPSupported 1|0` the switch shown or not whatever the simulator says, `-SillSettingsScroll pip`
the panel at it; live, `-SillPiPStartAt <s>` starts it as iOS does as Sill leaves, `-SillPiPPauseAt
<s>[,<s>…]` the window's pause and play, `-SillPiPLockAt <s>` the device's lock, `-SillPiPSession
active|inactive` the audio session held or not; `xcrun simctl launch UDID com.apple.Preferences` sends
Sill away, the console's `pip:` lines say what happened), `-Sill.holdThenDrag 0` (its Hold, Then Drag off for one
run, PR #292, in the normal app too: the hold on the picture right-clicks at once, as before, and the tour's
picture card says only that; on, the default since Noah's 2026-11-20, a finger held on the picture and then
moved drags with the left button, one lifted where it was pressed right-clicks at the lift, and the card says
so; `-Sill.holdThenDrag 1` on for one run; `-SillSettingsScroll holddrag` the panel at its switch), `-SillVoiceOver 1` (that group as with VoiceOver on:
its footnote says the rows do the gestures), `-SillScanOverlay 1` (Pair This
iPad…'s overlay; `-SillOverlayLine asking|shown|openonmac|locked|noanswer` the
line its ask's answer sets; under `-SillLive 1` it opens over the live session
and asks), pairing at home's connect cases `homerows|homeasking|homecard|homecode|
homecodeerror|homelocked|homeopenonmac|homerevoked|homecabledone|homeolder|
pairingrequired|cableallow|cableunlock|cabledeclined|cablepaired|cablecode` and settings cases `paired|pairedoff|openpair`, the connect
case `asleep` (issue #69: a saved Mac's row listed, the reconnect's line after
three dials of it that did not connect), `-SillBrowserFail N` (the normal app
and `-SillLive 1`: each of the first N network browsers is reported failed with
-65569, as iOS reports a suspended app's, half a second after it starts, so it
is made again after 1, 2, 4… s; the console's "browser: …" lines, and the
reconnect's "reconnect: …"), `-SillBrowserWait N` (the same, but each of the
first N network browsers after those is reported waiting with ENETDOWN, as one
made before Wi-Fi is back might be, so it counts as failed 5 s later and is made
again after the failures' back-off; the console's "browser: …" lines), `-SillLayerFail <s>[,<s>…]` (the normal app and
`-SillLive 1`: at each of these seconds after the launch's first picture a frame
that cannot decode goes onto the display layer, so the picture's recovery runs
for real, issue #101; the console's "display: …" and "keyframe: …" lines; against
a host with SILL_TEST_STILL_AFTER the picture comes back only through the ask, and
with SILL_TEST_KEYFRAME_IGNORE=<n> the first n asks go unanswered and are made
again), `-SillKeyframeLost <n>` (with `-SillLayerFail`: the first n keyframes
that end a wait are thrown away by the layer's flush, as though it still read
failed, so the picture counts as back and lost again and the next ask waits a
repeat's 4 s),
`-SillPointer mac@X,Y|device@X,Y|hidden|pencil@X,Y` (the pointer sprite in one
of docs/pointer-visibility-plan.md's states over the mock's frame, which it
draws as a dim rectangle; `-SillPencilPointer 1` is Q2's flip),
`-SillCameraCase off|update|notready|unpaired|idle|inuse|another|denied|multitasking|busy|thermal|nocamera`
(what the mock Mac says of this device's camera and what the camera does, for Share Camera's rows; with
`-Sill.shareCamera 1` the switch on, which otherwise starts off at every launch; `-SillSettingsScroll camera`
scrolls the panel to the rows; the key row's Camera with it; nothing captures in the harness),
`-SillMockDots microphone|front|back` (at the Duo's four sizes, what iOS draws on the real one while that runs: the inner display's
pill or small dot, the cover's disc; a drawing alone, what makes way follows `-SillMicCase inuse`, `-SillCameraCase inuse` and
`-Sill.cameraPosition`; the console's `dots:` lines say what does),
`-SillCameraTapAt <s>[,<s>…]` (the mock's Share Camera turned on or off at those seconds as the key row's Camera does, its
capture with it; the console's `picture:` lines say every place the picture's panel is laid out at), `-SillCameraSource pattern` (a
live session only, never a photo: CameraPattern's moving pattern instead of the camera, on VideoToolbox's
software encoder in the simulator), `-Sill.cameraPosition back` (the back camera for one run),
`-Sill.cameraMirrored 1` (Mirror Camera on for one run),
`-SillClipboardChip 1` and `-SillClipboardNote sent|long|notsent|pasted|sending|unreadable` (the clipboard's
chip and a Paste's note on the mock's stream, docs/clipboard-plan.md; the mock Mac
shares its clipboard, text and images (`clipboard` 2), in every settings case but `legacy`, and text
alone with `-SillMockClipboard 1`, its group then without Include Images; `-Sill.clipboardImages 1`
the device's Include Images on for one run, in the normal app too, and `-SillSettingsScroll clipboardgroup`
the panel at the group's first row, its switches in view; live, `-SillSettingsScript
'<t> paste TEXT'` sends TEXT as the Paste control hands it over, and
`-SillSettingsCloseAt <s>` closes the panel `-SillSettings 1` opened;
`-SillClipboardScript '<t> <step>; …'` plays a clipboard of the app's own, never the general one, through the chip's
rule over the mock: `copy|remote|secret|code|mac TEXT`, `macbrief TEXT` (the Mac's copy, gone after 1 s), `copyimage`, `copylink`, `copyfile`, `clear`, `leave`,
`return`, `session`, `toolong`, `hide`, `handled N|none|=|=N`, a "clipboard script: …" line a step, kept by the harness's `--log`:
`Scripts/harness-photos/clipboard-chip-duo.cases`),
`-SillFilesHost off|old|none|gives` and `-SillFiles preparing|offering|sending|finishing|
saved|saved3|cancelled|refused|lost|folder|ask` (files and photos, docs/files-plan.md: the mock
Mac's `files`, 1 in every settings case but `legacy` and `cli`, and a transfer to the Mac on the
chip over the stream and the line under the Settings panel's Files rows, or a file shared into
Sill asking to be sent; `-SillFiles incoming|picking|receiving|received|received3|photosSaved|
receiveStopped`: a transfer from the Mac, the mock Mac then giving files, so Get Files and the
receiving switches show; `pickingpicture`, `pickcancelled` and `picktime`: Get Files with the panel in the picture,
cancelled, and after its 3 minutes; `receivedmoved`: the file gone to Photos by the switch, so neither Preview nor Open;
`receivedopen`: what Open opens, over the stream, on three files it makes in the simulator's own From ‹Mac› (`Scripts/harness-photos/files-open-*.cases`); `-SillSettingsScroll files` starts the panel at the Files rows),
`-SillSyncHost on|off|old` (the Sill Folder's rows, `-Sill.syncFolder 1` with this device's switch on, `-SillSettingsScroll
sync` the panel at them) and `-SillSyncNotice added|folder|updated|renamed|moved|deleted|deletedfile|many|mixed|both|noroom|
toomany|own|moving` (DEBUG: that notice on the chip, docs/files-sync-plan.md §12; it stays),
`-SillSettingsScroll thanks` (the panel at Sponsors and Contributors' row over the version) and `-SillThanks 1` (with
`-SillSettings 1`: its thank-you page open over the panel, issue #154; DEBUG only; `-SillThanks 2` the same scrolled to
the Contributors, Sill's maker first),
`-SillTrials sample|answered|row|page|note` (with `-SillSettings 1`, DEBUG only; `page`: the build's own list, open; `note`: that with the cursor in the first note; the others: a made-up list of trials, its page open over the panel
with nothing said yet, or with a pass, a failure and a note; `row`: the page closed, its row over the version, which
`-SillSettingsEnd 1` shows; nothing is kept or sent: `Scripts/harness-photos/trials-*.cases`),
`-SillTips <state>` (DEBUG: the Tip Jar with made-up products, which the App Store otherwise decides; Apple is never
asked and nothing can be bought. `row` shows the row alone, any other opens its page there, with `-SillSettings 1`: `once`,
`monthly`, `exact`, `between`, `above`, `sureonce`, `suremonthly`, `replace`, `buying`, `thanks`, `thanksmonthly`, `active`,
`ending`, `waiting`, `failed`, `changed`, `cancelled`, `test`; `-SillTipsMoney cad` in Canadian dollars; `-SillTipsCountry DEU` another App Store country, where
an EU one has no row; `-SillTipsEnds
tipped|cancelled|waiting|failed|changed` what a Yes tapped by hand comes to; `-SillSettingsScroll tips` the panel at the row;
docs/tip-jar-plan.md),
`-SillMacLocked 1|2|unlocking` (the mock Mac's screen locked, switched to another
user, or just unlocked: no windows, apps or clipboard, the cover over the stream,
the drawer's and the panel header's line, docs/locked-mac-plan.md), and in
the normal app and under `-SillLive 1` `-SillPairURL '<sill://pair…>'` (pair
at launch, no confirmation, at the link's own addresses only: a confirmed link
tries the home rows first, which `-SillTapRow` and `-SillHomeLink` below reach),
`-SillPairCode <12 digits> -SillPairAddress host:port`,
`-SillDialSaved 1`, `-SillForgetMacs 1`, `-SillSpoilQuantumKey 1` (the stored post-quantum key cut short, so that it cannot be used), `-Sill.savedMacs '<JSON>'` (one run;
`'[]'` empties), `-SillRemoteRoute vpn|internet` (a loopback session counts as
that route), `-SillHelloVersion <v>` (the version the hello gives, against a
host's floor), `-SillFrameRate 80` (the mock Mac's Frame Rate, for photos of its row), `-SillScreenFPS 120` (a 120 Hz screen; with `-Sill.highFrameRateAway 1`, High Frame Rate Away on
for the run, the mock's away and link cases stream at 120 too) and `-SillDeviceKeySE 1`
(a Secure Enclave device key, R0-a); for pairing at home (the normal app and
`-SillLive 1`), `-SillServiceType _silltest._tcp` (the browsers look for the
test type, so a test host registered with SILL_TEST_SERVICE_TYPE is a real
row with its TXT record and no real Mac is; only the Debug build's
Info-Debug.plist declares it), `-SillHomeDoor paired|open|plain` (what a
`-SillConnect` address counts as, since an address has no TXT record:
`plain`, the default, dials it plainly as before; `paired` pins the one saved
Mac, else asks; `open` an open door), `-SillCableTest 1` (this device's path
counts as the cable), `-SillCableAsks 1` (a `-SillConnect` address's Mac asks
its person before it pairs over the cable), `-SillForgetHomeTLS 1` (forget which Macs were seen over
TLS, to dial another branch's older Sill.app plainly), `-SillTapRow <name
prefix>` (tap that row once it is listed), `-SillHomeCode <digits>` and
`-SillHomeLink <sill://pair…>` (the home card's code or scan once the Mac
answers `shown`), `-SillOverlayCode <digits>` (Pair This iPad…'s ask, then
that code, on a TLS session at home) and `-SillNoAutoDesktop 1` (the device
never picks the Desktop by itself: a live gate streams nothing); `xcrun
simctl openurl <udid> 'sill://pair…'` shows the link's confirmation after the
system's "Open in Sill?". `-Sill.directWirelessMacs '("Mac mini")'` (seeds the
device's memory of Macs with Direct Wireless on for one run; `'()'` empties it),
`-SillConnect 127.0.0.1:PORT`
(connect by address, also in the normal app: the only way to reach the
off-Bonjour synthetic hosts from the simulator), `-SillMoveTest
1|refused|other:PORT|to:HOST:PORT` (with `-SillConnect`: that session counts as
direct and a second later the same address, or its port 1, or its port PORT, or
HOST:PORT, is listed as the Mac's network row, so the move to the network runs
against a synthetic host; `other:` with a second synthetic host on PORT is
another launch, refused at its first window list and not tried again, and with
`-SillConnect` through a delay proxy to the first host's own PORT the fence
waits out the proxy's round trip; `to:` reads HOST:PORT as `-SillConnect` does,
`[::1]:P` too, and this Mac's `fe80::…%en0` address from `127.0.0.1` shows the
panel's route word change at the hand-over; the console's "discovery: …" and
"session: …" lines, `xcrun simctl launch --console-pty`, say what happened),
`-SillWiredTest HOST:PORT` (a wired dial's fallback under test:
`-SillConnect`'s dial, a network row's and a move's go to HOST:PORT first,
`192.0.2.1:9` giving way after 2.5 s and `127.0.0.1:1` at once), `-SillPathTest
'<spec>'` (with `-SillConnect`: the session's Mac listed as a network row whose
cable and Wi-Fi come and go on cue, so the session follows the best path for
real; the spec is ContentView's contract, the console's "path: …" lines say
what happened; `ethernet=HOST:PORT` with `+ethernet` and `-ethernet` is the Mac's own Ethernet), `-SillInputScript '<t> <step>; …'` (with `-SillLive 1`: input
with no finger, t seconds after the session's first window list: `down`, `pad
DX,DY`, `lift` and `click` on the portrait pad, `padscroll DX,DY` two fingers
scrolling it with their coast, `tap X,Y` on the stream at a frame fraction,
`drag DX,DY` a finger dragged over it (a scroll, with its coast), `key USAGE` a
hardware key, `type TEXT` the on-screen keyboard's typing (TEXT handed to the input
view as `insertText`), `row USAGE` a key of the portrait
key row, `gesture NAME[,FINGERS]` a three-finger gesture through
`StreamClient.sendGesture`, `esc [MODS]` Esc through the stream's key command
(only while the input view takes Esc), `scroll DX,DY` a connected trackpad's
two-finger scroll with its coast, `wheel DX,DY` a wheel's plain deltas, `keyboard
attach|detach` a hardware keyboard coming or going, `orient landscape|portrait`
the scene turned (an iPhone's), `pen hover|down|move|up,X,Y[,P[,ALT,AZ]]` and `pen
away` an Apple Pencil over the stream, as a pen's (kind 45) with `-Sill.pencilPressure 1` and a Mac
that takes one, else the mouse's; the console's "input script: …" and "pointer: …" lines say what
happened; it runs only when the session was dialled by `-SillConnect` to a
loopback address, `127.0.0.1:P`, `::1:P` or `localhost:P`, and the host's first
window list has no version: Sill.app's always has, and would post the input to
this Mac, so the console says "input script: refused: …" and nothing is sent;
point it only at `--synthetic` hosts; `[::1]:P` works too: the argument domain
drops a launch argument that starts with `[`, and StreamClient.init registers
`-SillConnect`'s, `-SillWiredTest`'s and `-SillPairAddress`'s from the command
line). The first-time setup (docs/first-run-setup-plan.md), in the mock and in
the normal app: `-SillSetup <page>[:<choice>]` shows it at that page
(`welcome`, `touch`, `keyboard`, `sound`, `desktop`, `icon`, `camera`, `find`) with that
choice picked (`direct|native|trackpad`, `itself|ask`, `play|quiet`, `own|mac`, an icon's
name as `-SillAppIcon` has it, a style's as `-SillCameraCorner` does), over what
is stored; on the harness's screen nothing is stored and iOS is asked for
nothing, and without `-SillLayout` it is the real one, but that it never writes
that it was seen. `-SillSetupAgain 1` as Set Up Sill Again runs it (in the
mock), `-SillSetupOver 1` over the stream screen, where it runs; `-SillSetupAt <s>|end|play` the picture at that second of its play, on
its last moment, or playing (without it still, where the mockup's stills have
it, the colours standing too); `-SillSetupLook light|dark`; `-SillSetupCamera 1`
the camera's page on a device that has none (it draws the closed Duo); `-SillSetupPress '<s> go; <s>
skip; <s> back'` a stand-in's presses, each so many seconds after the one
before; `-SillAppIconFailed 1` the refusal's line on the icon's page;
`-SillSettingsScroll setup` Settings at its row; `-SillSetupMac '<name>[|<name>…]'` Find your Mac
with those Macs paired already, as a setup that was put off shows it; `-SillSetupKept 1`, on the mock's stream,
the notice that the Mac kept its own desktops. The console's "setup: …" lines
say the layout, the page and the picks, and what is or would be stored. Any
other launch argument of Sill's keeps the setup away and unwritten, so no
photo and no gate meets it. The first-run tour, in the mock, under `-SillLive 1` and in
the normal app: `-SillTourState fresh|landscape|done|skipped|upgrade|saved` turns the
automatic tour on (a Debug build never shows it by itself otherwise; `saved`
reads and writes `Sill.tourSeen`, `Sill.tourSkipped` and `Sill.tourVersion`,
an older memory read once as this tour version has it, as a Release build does,
the others last one run: `fresh` a fresh install, `landscape` the sideways basics
seen, `upgrade` a device that saw 0.6's tour, What's New alone owed; without
`saved` no Debug build writes the version), `-SillTour
touch|bar|settings|laptop|whatsNew` starts it at that step (`whatsNew` What's
New's card alone, as Settings › What's New shows it), and the
stand-ins `-SillTourPress next@S|skip@S`, `-SillTourActivityAt S` (the app
run's first session only), `-SillTakeTourAt S` (Settings, then its Take the
Tour) and
`-SillTourVoiceOver 1`; `-SillOrientation landscape|portrait` asks the normal
app's scene for that orientation (a phone simulator sideways with its real
safe areas); the console's "tour: …" lines say what happened, a card's
line gives its frame and tail, and "tour: card …" its rows and what they
looked at (TourFeatures). `-SillTourMac new|old`, in both tours, is a Mac that has all of 0.8's or none of it. The Settings
Tour (SettingsTourPolicy), with `-SillSettings 1`: `-SillSettingsTour offer` its offer at the top of Settings, whatever is
stored; a card's name (`favorites|calls|keyRow|laptop|clipboard|games|files|unlock|away|skipped`, `start` the first) starts it
there as Settings opens, where this Mac and this device have that card (`unlock` needs a device with Face ID or Touch ID set up,
so no simulator has it); `saved` offers and stores as a Release build does (`Sill.settingsTour`); without it no Debug build offers
it or writes that. `-SillSetupSkipped touch,keyboard,sound,desktop,icon,camera` says which of the setup's questions were passed
over (`Sill.setupSkipped`). The console's "settings tour: …" lines give each card's frame and tail. `xcrun simctl launch --console-pty` streams the
console; `--stdout=PATH` writes inside the simulated device's own file system.
A fake screen wider than the
simulator but fitting on its side (1133x744 on an upright iPad Pro 13") is
drawn a quarter turn clockwise; `sips -r 270` the screenshot (Scripts/harness-photos.sh does, on its iPads and its iPhone). One that fits
neither way (the Duo's or an iPad's size on an iPhone simulator) is drawn
scaled down and laid out at its own size ("harness: 710x1000 drawn at 0.62");
a phone's whole stream screen on that phone (440x894 on an 18 Pro Max, 402x812
on an 18 Pro) reaches into the simulator's safe area and runs its trackpad past
its bottom edge: photograph it on a larger simulator, or in the normal app.
The keyboard's record and its trap (docs/steps/2026-12-26-keyboard-flash-trap.md): a Debug build writes
Documents/keyboard-flash.log on the device (every keyboard report of iOS's and every change of who holds the keyboard; never
what was typed). With Debug Mode on (Settings' switch where the tree has it, else `-debugMode 1` for one run) the trap adds,
only while a keyboard is up or on its way, each refresh of the screen as `f <uptime> #n | key=value | …` (only what changed:
the keyboard's own windows and views, Sill's rows, the first responder, the input views, the picture's layer), each ask of
UIKit's before it is made, the console's lines about the keyboard, the fold and the picture (`c …`), and `MARK n` at a
screenshot, round which a trim keeps 6 s before and 2 s after. `-SillKeyboardTrapFrames 0` leaves the display link out (the
marks, the asks and the console's lines alone); `-SillKeyboardTrapClip 1`, on a device with iOS 27, has iOS's own picker ask
once for the whole screen and then writes its last 12 s beside the record at each mark (`keyboard-flash-<launch>-<n>.mp4`),
nothing otherwise. Never run a debugger or `recordVideo` for it. To read a record copied off a device:
`Scripts/keyboard-record.py FILE` (each mark as a timeline; `--whole`, `--all`, `--from HH:MM:SS --to HH:MM:SS`).
`-SillKeyboard 1` raises the software keyboard for real in a live session (the
mock only lights the button), `-SillKeyboardToggle <s>[,<s>…]` toggles it at
those seconds as the Keyboard button does, `-SillTextField '<event>@<s>[;…]'` makes a tap in a text field on the Mac at
s seconds with no Mac to say so (`tap`, or `tap-low` at the picture's foot: Keyboard for Text Fields, off by default, brings the keyboard up with `-Sill.textFieldKeyboard 1`, in the mock too; `field` and
`leave`: the cursor comes to a field, or leaves it, by itself; `place-text`, `place-search`, `place-code`, `place-closed`, `place-password`:
a tap in that kind of place, for Autocorrect and Suggestions, off by default, on with `-Sill.systemSuggestions 1`; `spotlight` and `button`: those buttons), and in a live session (the normal
app with `-SillConnect`, or `-SillLive 1`) `-SillDrawer 1`, `-SillSettings 1`
and `-SillScaleOpen 1` open theirs 1.5 s after the stream starts
(`-SillDrawerSearch <text>`: the open drawer searches with its field's keyboard
up; in the mock also `-SillAppsMore 1` (a Mac's worth of apps with dates), `-SillAppsFewOpen 1` (two apps open), `-SillAppsMenu 1` (the
sort's menu opened), `-SillAppsEdit 1` (Edit Favorites on), `-SillAppDatesOld 1` (a Mac too old for the dates), `-SillMacKeysOld 1` (a Mac from before the keys it does itself; the mock's offers them all and answers each, made up), `-SillMacShortcuts off|none|fail` (its shortcuts' switch off, no shortcut on it, a list it could not read), `-SillKeyNotice <a key's name, or any words>` (what a key the Mac did, or could not, says over the picture, until the app ends), `-Sill.appsSort lastUsed`,
`-Sill.showFavorites 0` and `-Sill.favoriteApps '{"name:Mac mini"=("com.apple.mail");}'`; `-SillDrawerOpenAt <s>`: the Apps list opened s seconds in as its button opens it, in the mock too,
with the keyboard by Keyboard When Apps Opens, `-Sill.appsKeyboard 1`;
`-SillMacKey "soundOutput, stayAwake=on, shortcut?, open=~/Downloads"` (a live session, only with a synthetic host: each key asked of it a
second apart, `?` only looking, and every answer printed as "mac key: …");
the Aa ruler only while a window streams: over a synthetic host's Desktop
Aa is hidden (or dimmed) and the console says the ruler stays closed;
`-SillScaleScript '<s> <scale|off>[; …]'` sets Aa's value at those seconds as
the ruler's release does, whatever streams, so a synthetic host's `[1s]` lines
show `win.fitOff` for a scale then Off;
`-SillSmoothingAt '<s> <level>[; …]'` sets Picture Smoothing, `automatic`, `none`,
`low`, `medium` or `high`, at those seconds as its row in Settings does, and the
console says `harness: Picture Smoothing Medium at 3.0 s`). The console
prints `viewport: 386×241 pt, scale off, 60 fps` for each viewport sent, and on
a phone upright `trackpad: …, vertical span …` and, once the keyboard has moved,
`keyboard: up, 301 pt tall, its top at …; the key row ends 10 pt above it`, and
`keys: …` each time the rows move over the person's keyboard (PhoneKeyboardLift:
`keys: lifted 34 pt, the key row 10 pt above the keyboard at 414, …`, `keys: the
thumbnails tucked away, …`, `keys: as laid out, …`, `keys: no keyboard`).
`-SillTallKeyboard N` puts a band N pt tall over the software keyboard (the stream's
input view's input accessory view, labelled a stand-in), so UIKit's keyboard is N pt
taller and says so, as a third-party keyboard's would be (a simulator installs none);
with `-SillKeyboardToggle 1 -SillHardwareKeyboard 0` on the iPhone Duo's cover
(`-SillLayout 466x678 -SillHinge closed`, `--pose=closed-upright` in a cases file) the
harness photographs the rows over it. Each time the person's keyboard is asked for, a
Debug build's console says `keyboard: show 3 (first responder), 0.78 s after the last
hide` (or `(the input views swapped to the system keyboard)`, the path with a hardware
keyboard counted), and in the laptop pose `keyboard: a reload waits 330 ms for the
keyboard's animation to end (…)` when a reading would land inside its motion
(DuoPosture.keyboardReloadWait). `-SillKeyboardGhostProbe 1` (keys-flash, 2026-12-21;
the normal app too, so on a device) watches every frame for 0.6 s from each show for the
keyboard's windows' layers drawn in the top 40% of the screen (the Duo's letters over the
picture): `keyboard ghost: show 2 frame 1: …` on the console and each show's summary
(`show 2: frames 1,2,3 of 36: …`, or `nothing above the keyboard in 36 frames`) in a
yellow label on the stream's window; `-SillKeyboardTraits system` asks for the keyboard a
plain text field gets (corrections, predictions, capitals) for one run, to tell whether
Sill's bare keyboard is what brings them (what it corrects goes to the Mac).
`-Sill.hideThumbnailsWhileTyping 1` turns Hide
Thumbnails While Typing on for one run (the normal app too), `-SillSettingsScroll
typing` scrolls the Settings panel to it (`camera`: to Around the Camera, on the Duo).
Hide Aa When It Can’t Be Used (AaButton, on by default since 2026-12-27): `-Sill.hideAaUnusable 0` turns it off for one run (the normal app too),
and in the mock `-SillActiveAt '<s> <desktop|none|window ID>[; …]'` changes what streams at those seconds, so the button goes
and comes (`-SillSlowMotion F` slows it for a photo): `Scripts/harness-photos/aa-hide-duo.cases`.
The closed Duo's way up (CoverTurning, 2026-12-22): `-Sill.coverHingeDownOnly NO` turns Hinge Down When Sideways off for
one run (the normal app too), `-SillTurningNote 1` writes which way up iOS has the app over everything, with a ring where
iOS says the real camera is (a screenshot follows the interface, so both ways sideways look alike), and the console says
`turning: asked|now|landing: …` each time UIKit asks which ways up Sill takes, the way changes, or Sill asks for upright
after the Duo closed with the hinge at the top; `-SillTurningLate 1` leaves that closing to the last alone. A cases file's `--pose=closed-side-hinge-up` is the
cover with the hinge at the top, `--then=orient:landscape-right,hinge:0` turns and folds the running app before the photo and
`--log=1` keeps its console: `Scripts/harness-photos/cover-turning-duo.cases`.
The style around the Duo's cover camera (CameraCorner, 2026-12-20): on the cover in either closed pose
(`-SillLayout 466x678 -SillHinge closed` or `678x466`, `--pose=closed-upright|closed-side`; the harness stands in
for the camera and its box on both sides, `-SillCoverBox none` for nothing read, which draws nothing),
`-SillCameraCorner none|ripples|dots|sunRays|macBattery` chooses it for the run (the normal app too), and
`-SillMockKeyExchange hybrid|olddevice|oldmac|classical` gives the mock's connection a key exchange (docs/post-quantum-plan.md, step 2:
the panel header's line and Stats for Nerds' row): quantum-safe, an older iPhone or iPad (iOS 18), an older Mac, or a classical one
between two new systems; no line without it; `-SillConnectionDetails 1` opens the card a tap on that line opens with Settings
(ConnectionPane). `-SillMockQuantumIdentity proved|waiting|missing` (step 3): the mock Mac proved its post-quantum
identity, has not yet, or has one this device knows and did not. `-SillMockBattery 57,charging|57,lowpower|9|none|unknown` says the mock Mac's battery (64% without it; `none` a Mac without one,
`unknown` an older one: no Mac Battery offered, Dots shown; nothing chosen, the Mac Battery shows). The console prints `camera corner: layers …` each time
its layers are made and `camera corner: swiped to …`, and (2026-12-20, docs/steps/2026-12-20-duo-real.md) on a device
with a hinge, or one that reports a reserved region, `duo: cover: <connect screen|stream screen>: …` each time what it
reads changes: the pose, the hinge, the size and where the view is in the window, its safe area, every reserved region
of both kinds (active or not) with its frame and margins as that view gets them; on the stream screen also the insets it
takes, the window's frame in its space, the occlusions read over the whole window and what is kept of them, the upright
column's and the sideways column's readings, the bar's bottom, the picture's top, the reach, and where the style goes
(its area, lens and pill, in the window's space); and `duo: cover: touch in the column at x, y` for a touch past the
window's safe area at the side. Upright the style is a halo round the pill iOS draws, down the column to the picture's
bottom edge (docs/steps/2026-12-20-duo-real.md, "Filled"; nothing in Full Screen, where `-SillFullScreen 1
-SillVideoSize WxH` shows where a picture of that shape goes by the lens alone, "Full Screen by the lens"), `-SillCameraCorner macBattery` puts the
percent in the room under the pill, and `-SillCornerName 1` (DEBUG) holds the style's name there (on its side in the
area's corner) as a swipe shows it, for a photo, and `-SillPictureFill 1` (DEBUG) draws the mock's picture, black otherwise, blue with
a white rim where the video would show, so a photo shows where a picture of `-SillVideoSize`'s shape goes
(`desktop`: a Mac's desktop at its own size, HarnessDesktop).
Round an iPhone's Dynamic Island (CameraIsland, 2026-12-26): `-SillLayout 402x874 -SillSafeArea 62,0,34,0
-SillMockHardware 1` or `874x402 -SillSafeArea 0,62,21,62` (393x852 and 59 for the 14 Pro to the 16) draws an island and gives it to
Sill as iOS would, `-SillCameraCorner` and `-SillMockBattery` as above; `-SillIsland trailing` puts it on the other side,
`busy` with an app's thing on it, `none` leaves it out (a notch: nothing drawn, no group in Settings). On a real screen, a
simulator's too (`-SillLayout device`, iOS 27.1 or later), it is what iOS reports, and the console prints `island: top
(138.3,14.0 125.3×36.7), depth 62.0` (or `leading`, `trailing`, `…, something on it`, `none`) each time that changes:
`Scripts/harness-photos/camera-island-iphone.cases`.
`-SillScreenReport <word>` writes what is on the mock's screen, once it is at rest, to tmp/screen-report.json
(ScreenReport: every accessibility element's words, kind and frame, the scroll views, the safe area; the elements only
after the `defaults write` below), `-SillScreenReportAfter S` not before S seconds: the sweep's, which times its photos by it.
`-SillAXDump <s>` lists the stream screen's accessibility elements in the
tree's order (VoiceOver's), on a private simulator once `xcrun simctl spawn
UDID defaults write com.apple.Accessibility ApplicationAccessibilityEnabled
-bool true`.
A hardware keyboard (docs/hardware-keyboard-plan.md): a simulator's GameController
always counts the simulator's own keyboard, so the stream's input view takes the
keyboard by itself there (an empty input view: nothing drawn); `-SillHardwareKeyboard
1|0` says a keyboard is attached or not for the run instead. The console prints
`keyboard: …` for what HardwareKeyboardPolicy does and `hwkey: usage 41 down via
pressesBegan (none): to the Mac` (or `keyCommand`) for every hardware key the input
view sees; `-SillKeyProbe 1` adds GameController's own view of each key,
`-SillEscViaCommand 1` hands Esc on from pressesBegan so its key commands take it,
`-SillMacKeyCommands 0|1` turns the ⌘ shortcuts' key commands off or on for a run,
over Send ⌘ Shortcuts and on an iPad too (on by default only on a Mac running the iPad
app with that switch on, #129; `keyboard: the ⌘ shortcuts' key commands …` says which
at the first ask and at each change), and `-SillTurnAt <s>[,<s>…]` turns an iPhone's scene
mid-session (iPadOS's windowing refuses; sideways the other way round with `-SillTurnTo left`). `-Sill.optionAsCommand off|left|right|both` and
`-Sill.capsLock automatic|mac|hyper|device` set its Use Option as ⌘ and Caps Lock for
a run, in the normal app too (#549 and #482, HardwareKeyMap): the `hwkey:` lines say what each
key became, `textinput: the Mac's input source follows: zh-Hans` when the Mac is told of a
switch, and the two rows end Settings' Keys group while a hardware keyboard is attached. `Tests/keyrig` presses real keys (and holds them, `wait:S`) and turns a
wheel inside the simulator; after its keys UIKit there counts a hardware keyboard,
so a fresh simulator is the one that shows the software keyboard. Each hardware
key's down line ends in who types its characters (`; the Mac types: en-US`, `;
iPadOS types: zh-Hant`: KeyTyping), and the simulator takes another language's
keyboards from `-AppleLanguages '(zh-Hant-TW, en-US)' -AppleLocale zh_TW` (or
ja-JP, ru-RU…), not from its `AppleKeyboards` preference. A test host's Desktop takes input only with
`SILL_TEST_POINTER_PATH` (else it has nowhere to land).
`-SillIdiom pad` draws a screen taller than wide and narrower than 600 pt as
an iPad does (the compact halves) rather than as a phone, so an iPhone
simulator photographs it (`phone` the other way round; the normal app too).
`-Sill.arrowKeys 1` turns an iPhone's Arrow Keys on for one run and `-Sill.functionKeys 1`
any device's Function Keys (in the normal app too; #287, #297, PhoneKeyRow): the phone's key
row upright adds ← ↓ ↑ →, then F1 to F12, after shift (and Mic, Sound, Camera and Flip where they show) and moves sideways by whole pages of
caps, the four arrows always on one; the halves' row gets F1 to F12 and Keyboard as a second page (with Mic, Sound or Camera in it, after Spotlight). `-SillKeyScroll toggles|arrows|functions|end|<page, from 1>`
starts it on that page, and `-SillKeyRowPreset <preset>[,left][,wide]` shows a row of one's own (KeyRowLayout; `own|arrows|calls|av|write|code|sheet|web|slides|watch|power`, the pinned keys on the left, two Wide ones pinned), never saved; `-SillKeyRowEditor <preset>[,left][,menu][,setup|shortcut|open|place][,yours|windows|mac][,full][,front|inner][,more]` (`more`, the last word: at the page's end) with `-SillSettings 1 -SillSettingsPage bar` opens its editor so, `-Sill.keyRowTapped 1` without its hint, `-SillKeyRowHint <step, from 0>` with the hint standing at that step (`Scripts/harness-photos/key-row-pages-duo.cases` and the three `key-row-arrows-*.cases` have every page), `-Sill.standardFunctionKeys 1` makes the F keys the tap,
`-SillSpecialKeys 0` is a Mac from before the icons (F keys alone), and
`-SillSettings 1 -SillSettingsScroll keys` shows the Settings panel at its Keys
group (`-SillIdiom pad` has no Arrow Keys there).
`-SillKeyRowLog 1` (DEBUG, on a device or in a harness) prints a console line for each thing a held cap of the portrait key
row is told (its press begun, its press ended, its action; esc, tab, the arrows, F1 to F12, and the modifiers with Hold to
Lock Modifiers on), in the order told, with what is latched and locked then and what the cap sends: a quick tap in a row that
slides reads `keyrow: 88691.930 key 79's action; latched 262144, locked 262144; sends [224↓/262144 79↓/262144 79↑/262144
224↑/0]`, then `key 79's press began` and `key 79's press ended`, each `sends []` (HeldCap.latePress).
`-SillInputTest 1`, with `-SillConnect` on this Mac's loopback: once, the
portrait key row taps cmd, esc, shift and ctrl through its caps' action, then
the trackpad checks that a touch at its centre lands on it, strokes, taps with
the latched keys held and scrolls, through its own code, and in every layout
the stream's input view sends Esc and ⇧Esc through its key command, a
trackpad's scroll with its coast and a wheel's ("input test: …"); a
synthetic host counts what it gets as `in.dry` and posts nothing, but a real
host (Sill.app, SillHost without `--synthetic`) posts it on this Mac and the
test does not look at which host it reached, so point it only at a synthetic
host, or put a relay in front that reads the device's frames (the 14-byte
header: kind, then the payload's length at bytes 10–13) and drops kind 8
(`sillrelay.py` passes everything).
A pinch and a turn for the Mac (PR #261, PinchRouting, docs/DEVELOPMENT.md): `-Sill.pinchZoomsMac 1` (this
device's Pinch at Zoom on ‹Mac› for one run, in the normal app too: two fingers on the picture, on the on-screen
trackpad and on a connected trackpad pinch on a Mac whose window list says `pinch`, and the picture never zooms)
and `-Sill.rotateOnMac 1` (Rotate on ‹Mac›: a turn too); `-SillSettingsScroll pinch` opens the Settings panel at
their rows; the mock Mac takes the pinch in every settings case but `legacy`, whose row is dimmed and says to
update Sill; the tour's picture card says what a pinch does. On a host, `SILL_TEST_INPUT_LOG=1` prints each
gesture event a dry run would post, `Test input: magnify 0.05 (phase 2) at 756,474` and `Test input: rotate -3.0
(phase 1) at 756,474` (phase 1 began, 2 changed, 4 ended; every event of a gesture where it began, the pointer
moved there first), and the stats count `in.pinchPhase` and `in.pinchTimeout`; `sillclient.py`'s list line says
`pinch=1`, and `--input='{"magnify":{"_0":"began","x":0.5,"y":0.5,"amount":0}}@2'` (or `"rotate"` with
`"degrees"`) sends one, to a `--synthetic` host on this Mac only. From the device, `-SillInputScript '<t> pinch 1.5'`
(the picture's pinch through the stroke rule's own path) sends the Mac's pinch under `-Sill.pinchZoomsMac 1`, with
`-SillLive 1` against such a host only (not yet run: it needs a live simulator). Photos: `Scripts/harness-photos/pinch-duo.cases` and `pinch-ipad.cases`.

## The sweep

`Scripts/harness-photos.sh --sweep [quick|full|languages]` photographs the committed app on every device and pose, compares
it with what was accepted before, and writes one page (Scripts/harness-photos/sweep.py, `--sweep --help`). It is
harness-photos with its list kept in the repository, so a piece of work writes no cases of its own to see whether it broke
a device: `sweep.matrix` has Sill's screens (a new screen gets one line there) and what each sweep takes, `sweep.devices` the
devices, their poses, safe areas, cameras and folds. A cases file stays the way for a sequence, a wait of its own, or a
comparison with another commit pixel for pixel (`--baseline`).

- `--sweep` alone is `quick`. `--only 'settings*,*.duo.*'` the photos so named (SCREEN.DEVICE.POSE, then what was changed);
  `--list` names them and says how long it takes, building and booting nothing; `--commit REV`, `--repo DIR`, `--out DIR`.
- `<out>/index.html` opens with what changed (before, now, the difference in red), then what looks wrong and is new, then
  every screen across the devices; `<out>/sheets/SCREEN.png` is one screen on all of them.
- `--sweep NAME --accept ['PATTERNS']`: these pictures are right. They go to `~/Library/Application Support/Sill
  agents/sweep-baseline` (`SILL_SWEEP_BASELINE`), with what was found in them, which is then no longer called new.
- Each simulator is a hold of the heavy lock of its own. Nothing starts, and a run stops at the next photo, while a device
  streams from this Mac or it is on battery (`--anyway`); the same command goes on from there. The disk floor is the day's.
- A device of the list with no simulator (the small and the largest iPhone, the 13-inch iPad) is drawn at its own size and
  safe area on the nearest one, and taken on its own from the day that exists: `Scripts/agent-simulators.sh create-sweep`,
  on Noah's word only.
- Sill is dark whatever the device's appearance; only the few screens with a light look (`{look}` in the matrix) are taken in both.

**What counts as a change.** The pictures are kept at 1.5 pixels a point. A pixel changed when nothing within one pixel of it
in the other picture is within 24 of 255 on every channel, and only where eight such lie in one square of 16: an edge
drawn half a pixel over, other smoothing or a few stray pixels are none. iOS's clock (and an iPad's date) and the Dynamic Island itself, which a
simulator draws one time and not another, are left out.

**The sweep's rules** (`sweep_plan.findings`; from the app's own report, `-SillScreenReport`, and the words read in the
picture on this Mac). What each takes for a fault that is none; a `known` line in `sweep.matrix`, with its why, keeps one quiet:

| rule | says | false alarms, and what it misses |
| --- | --- | --- |
| not there | the app was gone when its photo was taken | none known |
| empty | one colour, or nearly and no words | a screen meant to be black |
| cut | a line ends in … where the app's own words go on | words shortened on purpose; misses what the picture's reader misread |
| off the edge | something reaches past the left or right side and is in no row that scrolls there | a decoration with words of its own |
| under the camera, in the fold, under the home bar | a control that does not scroll lies there (a bar right across the fold does not count) | a control put there on purpose |
| overlap | two controls over each other by more than 6 points, neither inside the other, both in one list or both in none | touch areas that reach into the next; misses a bar over a list, which is how lists are made |
| small | a control under 44 points that is in no list | its touch area can be larger than what VoiceOver outlines; misses rows, of which only the words are measured; iOS's own segments are left out |
| English | the exact English sentence where the language's table has another | a word used as a name; misses a sentence in no table |

Left out, since it could not be made sure: words cut without an …, colours too close to read, uneven margins, and English
that is in no table.

## Where input goes nowhere
Every way a device's input can be dropped on the Mac has a counter in the log's one line a second (`[1s] …`), and most say it
once in words, the first time in a session (LostInput). "Nothing happened when I touched it" is read here first: what came,
then what became of it. `Tests/checks/lost-input` reads the input's way through the source: a new way out that says nothing fails
it, and so does a counter missing from this table. A Debug build of the app says its own side on its console, each cause once in
a session, `unsent: …` (UnsentInput: off the picture, a palm, no session, a view over the picture that had the touch).

| Counter | What it counts |
| --- | --- |
| `in.pointer` | Moves, clicks and drags posted. |
| `in.pen` | An Apple Pencil's points posted. |
| `in.penProximity` | The Pencil coming into range or leaving. |
| `in.scroll` | Scroll steps posted. |
| `in.scrollPhase` | A scroll's beginnings and ends, and its coast's. |
| `in.scrollTimeout` | A scroll ended here because nothing more came. |
| `in.magnify` | Pinch events posted. |
| `in.rotate` | Turn events posted. |
| `in.pinchPhase` | Pinch and turn messages that came. |
| `in.pinchTimeout` | A pinch or a turn ended here after a second without a move. |
| `in.text` | Characters typed (never counted at a locked screen, as every key). |
| `in.key` | Keys down and up posted. |
| `in.keyRepeat` | A held key's repeats. |
| `in.keyLetGo` | Keys let go for a device that left. |
| `in.specialKey` | The function row's keys as their icons say. |
| `in.gesture` | Three-finger gestures' shortcuts posted. |
| `in.inputSource` | Switches of the Mac's input source. |
| `in.dry` | What a test host would have posted. |
| `in.gestureDry` | A gesture on a host that posts none. |
| `in.gap>25ms` | Moves that came over 25 ms after the last. |
| `in.gap>50ms` | Over 50 ms. |
| `in.gap>100ms` | Over 100 ms. |
| `in.keyModifiersLeft` | A modifier still read as down after a key came up. |
| `in.gestureModifiersLeft` | The same after a gesture's shortcut. |
| `in.undecodable` | A message this Mac could not read: nothing done with it. |
| `in.unknownKind` | A kind of message this Sill does not know (a newer device's). |
| `in.revoked` | From a device this Mac no longer serves. |
| `in.locked` | Refused by the lock: who sent it may not type now. A line a minute. |
| `lock.refused` | A pick, a launch, a menu item or a gesture refused by the lock. A line a minute. |
| `in.noPlace` | Nothing streams, so it had nowhere to land. |
| `in.away` | The window that streams is on no screen now; or, for a touch, it only brought a window forward (with `touch.covered` or `touch.held`). |
| `in.switched` | Held for an app coming forward when another source was picked. |
| `in.noAccessibility` | Sill has no Accessibility: macOS drops what it posts, though `in.pointer` still counts it. A line every 30 s. |
| `in.noEvent` | macOS made no event of it. |
| `in.ownKeys` | A key or text a device sent while a window or a menu of Sill's own had the keyboard (DeviceKeys). |
| `in.unknownKey` | A key this Sill has no Mac key for. |
| `in.notFinite` | A scroll or a pinch that is no number. |
| `in.pinchClosed` | The rest of a pinch that had ended here (`in.pinchTimeout`). |
| `in.gestureTooMany` | More than four gestures in a second. A line a minute. |
| `in.gestureNothing` | A gesture whose shortcut is off or that is open already; its own line says which. |
| `in.inputSourceNothing` | The Mac has no input source for the device's keyboard; its own line says so. |
| `in.inputSourceTooMany` | More switches than a second takes. |
| `in.penOther` | A Pencil while another device draws. |
| `in.penNothing` | A Pencil's message that changes nothing (an up without its down). |
| `in.dictated.dropped` | A dictated correction whose text field was no longer there; the device is told. |
| `disp.heldPress` | A press that only woke the display. |
| `disp.heldRelease` | That press's release. |
| `win.raised` | The window that streams brought in front of another. |
| `win.forwardUnlisted` | It should have come forward and is not in the window list. |
| `win.forwardUnlooked` | A click under half a second after the last look at what is in front: it went without one. |
| `win.forwardSoon` | Not in front, and tried less than 2 s ago: the click went to what is. |
| `win.forwardCovered` | It could not be brought in front of the one that covers it. |
| `win.forwardLate` | Its app was not in front after 0.6 s, and what was held went all the same. |
| `win.fitOff` | Aa set to Off by a device. |
| `touch.frames` | Native Touch messages with fingers that came. |
| `touch.landed` | Fingers macOS was told have landed. |
| `touch.lifted` | Those it was told have lifted: what can be a tap. |
| `touch.cancelled` | Those it was told were taken back, by the device or here (`touch.takenBack`). |
| `touch.skipped` | A Native Touch message that could not be read. |
| `touch.refused` | From a device not paired, or with Native Touch off on this Mac. |
| `touch.notReady` | The touchscreen for the display was not there (yet). |
| `touch.barred` | A message of fingers that count for nothing until all have lifted. What barred them is counted beside it: `touch.notReady`, `touch.otherDevice`, `touch.takenBack`, `touch.covered`, `touch.held`, `in.away`, `disp.heldPress`. |
| `touch.otherDevice` | Another device had its fingers down. |
| `touch.outside` | A finger that landed off the display shown. |
| `touch.same` | A message that changes nothing: fingers at rest, sent again. As it should be. |
| `touch.neverLanded` | A finger that left and never landed here: the message with its landing did not come, or was not taken. |
| `touch.asPointer` | A press that came as the mouse's from a device that asks for Native Touch: the touchscreen was not there as the finger landed, or it was a mouse, a trackpad or a Pencil at the device. |
| `touch.takenBack` | The Mac took a touch back: the display, the window, the lock or the device's Touch Mode changed under it, the device left, or it went quiet. |
| `touch.covered` | Another app's window was over the one that streams: the touch only brought it forward. |
| `touch.held` | Its app was still coming forward. |
| `touch.noScreen` | The touchscreen was gone under a finger. |
| `touch.reportFailed` | macOS did not take a report. |
| `pad.states` | Controller messages that came. |
| `pad.lists` | A device's lists of its controllers. |
| `pad.skipped` | A controller message that could not be read. |
| `pad.rate` | More of them than a second takes. |
| `pad.refused.…` | Refused, by why: `off`, `locked`, `offConsole`, `unpaired`, `notReady`. The device is told. |
| `pad.refused.locked` | Sent while this Mac was locked. |
| `pad.noHub` | A host without controllers. |
| `pad.tooMany` | One controller more than the four players. |
| `pad.noDevice` | A player whose controller was gone. |
| `pad.reportFailed` | macOS did not take a report. |
| `menu.refused` | A menu item not chosen; the device is told why. |
| `unlock.typed` | A device's password typed at the lock screen. |
| `unlock.refused` | One not typed; its own line says why. |
| `ptr.mac` | The pointer handed to the Mac: someone moved it there. Nothing is dropped. |

## The Tip Jar with Xcode's own App Store

`iOSClient/TipJar.storekit` holds the first 39 tips for Xcode's stand-in App Store, on a simulator: Apple's real sheet, no
account and no money. The file is in no target and never in the app. By hand, in Xcode: Product › Scheme ›
Edit Scheme… › Run › Options › StoreKit Configuration › TipJar.storekit, and under Arguments `-SillTipsStore 1` (a Debug build asks
no App Store without it), then run on a simulator.
Debug › StoreKit › Manage Transactions refunds, approves an Ask to Buy or ends a monthly tip. Photos need none of it: `-SillTips`.
