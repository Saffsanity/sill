# Developing Sill

How to build, run and test Sill from this repository. For help with using
Sill, see the [Support](https://getsill.app/support) page on
[getsill.app](https://getsill.app).

Until 2026-09-25 this was the README, so where a plan in `docs/` mentions "the
README", it means a section here. `CLAUDE.md` has the rules for all work and the
decisions already made, `docs/LAYOUT.md` the layout, `docs/BUILD-AND-RUN.md`
every test hook, `docs/COMPATIBILITY.md` the compatibility floor, and
`docs/steps/` what each piece of work did, a file each.

## Overview

Pipeline: `SCStream (420f) → VTCompressionSession (HEVC, real time, no B-frames)
→ Network.framework TLS 1.3 over TCP + Bonjour → AVSampleBufferDisplayLayer`

- `Sources/StreamProtocol/`: the wire format, shared by both sides. The iOS
  project links this package for it.
- `Sources/SillHost/`: the host itself (the `SillHostCore` library): capture,
  encode, network, input, the virtual display, pairing and remote access.
- `Sources/SillMenuBar/`: Sill.app, the menu bar host. `Sources/SillHostCLI/`:
  `SillHost`, the same host on the command line.
- `Sources/CaptureProbe/` and `Sources/VirtualDisplayProbe/`: tools for
  diagnosis and experiments, not shipped.
- `iOSClient/`: the iPhone and iPad app, `Sill.xcodeproj`.
- `Packaging/`: Sill.app's `Info.plist`, its development and release
  entitlements, and the iOS app's export options for App Store Connect.
  `Scripts/`: `make-app.sh`, and the test tools below. `design/`: the icon, the
  disk image's background and the App Store screenshots (see its README).
  `docs/`: the brief and the plans.
- `Tools/ReelRenderer/`: the sizzle reel's renderer, a Swift package of its
  own that neither the app's build nor CI builds (The sizzle reel, below).

`docs/LAYOUT.md` goes through the code file by file.

## Build and run

### Toolchain

`swift build` needs Xcode selected as the developer
directory (`sudo xcode-select -s /Applications/Xcode.app`) with its license
accepted (`sudo xcodebuild -license accept`). With only the Command Line Tools
selected, the default build system fails to start; `swift build -c release
--build-system native` works there as a fallback.

Sill is built with Xcode 27, for macOS 14 or later and iOS 17 or later (the
deployment targets). The iOS app needs Xcode 27.1 or a later 27: it reads the
iPhone Duo's hinge and fold through the iOS 27.1 SDK (`if #available(iOS
27.1, *)`, so it still runs on iOS 17), and built with the 27.0 SDK it would
run on the Duo in a compatibility window, 871×669 and sideways only.

### Sill.app, the menu bar host

```
Scripts/make-app.sh --install --open
```

That builds the `SillMenuBar` executable with SwiftPM, wraps it into
`Sill.app` (bundle ID `me.saffer.sill.mac`, the icon compiled from
`Packaging/AppIcon.icon`, the Icon Composer document the iOS app's primary icon
is too), signs it with your Apple Development identity, quits a
running Sill (its streamed window goes home first), replaces
`/Applications/Sill.app` and opens it. Run the same command after every change.
Without `--install` it only builds `.build/Sill.app`. It will not replace an
`/Applications/Sill.app` that is not this app (an iPad build of the client, say).
`SILL_INSTALL_DIR=~/Applications Scripts/make-app.sh --install` installs it in
another folder. With no Apple Development identity in the keychain it signs ad
hoc and says so, and then Screen Recording and Accessibility have to be granted
again after every rebuild (see Permissions).

`SILL_UNIVERSAL=1 Scripts/make-app.sh` builds a universal Sill.app, arm64 and
x86_64, as the releases and the nightlies are (#62): one build per architecture,
each in its own scratch path under `.build/universal`, joined with `lipo`, then
stamped, iconized and signed as usual. It takes about twice as long, and
`.build/release/SillMenuBar` is not refreshed, so it is off by default; unset,
the build is for this Mac's architecture alone. Releases are universal from
0.6.0 on (Noah, 2026-11-02: "D1 - Universal"; release.yml's publish job sets
`SILL_UNIVERSAL=1`, as the nightlies do): README and the site say Apple silicon
or Intel, and the App Store description names no chip; 0.5.1 and earlier were arm64 only. A nightly
ran on an Intel iMac 5K (#62: fine at Standard; its hardware encoder refuses a
5K Retina stream). `release.sh` names the architectures it built and checks
every slice's signature. On the Intel Mac, `Sill.app/Contents/MacOS/Sill
--virtual-display-selftest` checks the virtual display (moving the pointer onto
it for a moment) and `--encoder-selftest` the video encoder.

Sill lives in the menu bar: no Dock icon, no window at launch. The menu shows
whether it is visible on the network, each connected device with its frame
rate, frame age, round trip and how it is connected ("Wired" over the USB cable,
"Ethernet" or "Wi-Fi" for the Mac's own link it came in on, or "Direct"; from
away, "through Tailscale" or "over the internet"), and what is
streaming; it holds the
virtual display, frame rate, quality and resolution controls, Direct Wireless
Connection, Remote Access… and Pair iPhone or iPad… (see Pairing at home and
Remote access below), Launch at Login, Permissions, Show Log… and Settings…
(⌘,). Settings › Devices lists the paired devices, with Require pairing and
Show the pairing window to screen sharing.
Changes apply at once; a change to a streaming setting restarts the current
stream for a moment. Opening Sill.app while it runs (Finder,
Spotlight) shows Settings, which is also where Quit Sill is when the menu bar
has no room for the icon. Settings is as tall as its tab needs, up to its
screen's height between the menu bar and the Dock less 24 pt; a taller tab
scrolls, and a window Sill's own resizing leaves partly off the screen is
moved back on, 12 pt clear of the edge it ran past (issue #59,
docs/settings-window-plan.md: one constraint in `SettingsWindowController`,
its arithmetic in `SettingsWindowFit`, checked by
`Tests/checks/settings-window`).

Quality is the stream's bitrate per 60 fps (an 80 fps stream gets a third
more, a 120 fps one twice as much): Low 4 Mbps (for a slow link away from home), Efficient 8, Balanced 15
(the default, and the command-line host's), High 25, Pro 40, Ultra 80 and
Extreme 150. Ultra and Extreme need the
USB cable or very fast Wi-Fi; if the picture lags (the device's frame age in
the menu climbs), step down. Any other value from 1 to 200 Mbps can be set by
hand (quit Sill, `defaults write me.saffer.sill.mac bitrate -int 60000000`,
open it again) and shows as Custom; a device can pick only the presets.

Virtual Display is on by default (2026-10-27): on a Mac whose `virtualDisplay`
key was never set, a window a device picks moves onto Sill's virtual display
while it streams (The command-line host, below, says how) and comes back where
it was when it stops. Sill's display goes only once the window server shows the
window home, at most 1 s later: an app commits an Accessibility move a few to
tens of milliseconds after the writes return, and a display removed before that
took the window to the main display (Chrome filling a monitor came back filling
the main one, 2026-11-12). The log says how long it took ("Removed virtual
display 81 (Google Chrome home after 38 ms)"), and for 1.5 s after the removal
a window macOS moved all the same is put back once ("Put Google Chrome — … back
at (…): macOS had moved it to (…) as Sill's display went."). Quit and the
signals still put the window back and remove the display at once: they cannot
wait. The default is registered, never written
(`HostConfig.app` in `HostSettings`), so a key set from the menu, Settings ›
Virtual Display or a device always wins: a Mac that turned it off keeps it
off. To go back to the default, quit Sill, run `defaults delete
me.saffer.sill.mac virtualDisplay` and open it again. The command-line host
keeps it off unless it runs with `--virtual-display`.

The log: `tail -F ~/Library/Logs/Sill/Sill.log` (`-F`, not `-f`: at 10 MB the
file moves to Sill.1.log and a new one starts), or Show Log… in the menu.
Settings: `defaults read me.saffer.sill.mac`.

Updates: once a day (and when you click Check Now in Settings › General),
Sill asks GitHub (api.github.com) whether a newer Sill has been released, and
when one has, the menu offers "Sill 0.6 Is Available…" and Settings › General
says so; either opens the release's page on GitHub, where you download it.
Sill never downloads or installs anything by itself, and a failed check is one
line in the log and in Settings, never an alert. The request carries the Mac's
IP address (like any visit to a website), Sill's version in its User-Agent
("Sill/0.5.1"), a fixed `Accept-Language: en` (URLSession would otherwise send
the Mac's languages) and, after a first answer, GitHub's own ETag back
(If-None-Match); nothing else about the Mac or you: no identifier, no cookie,
nothing about your devices. "Check for updates automatically" turns the daily
check off (what an earlier check found stays in the menu); the check reads only
the latest published release of Saffsanity/sill (`UpdatePolicy.feed`),
whichever repository a build came from; should GitHub answer 404 there (no
release, as before v0.3.0), it logs "Update check failed: GitHub has no
release of Sill (HTTP 404)." once a day. It keeps `updateLastCheck`,
`updateETag`, `updateLatestTag` and `updateLatestURL` in `me.saffer.sill.mac`;
to make the next launch check again after 30 s: `for k in updateLastCheck
updateETag updateLatestTag updateLatestURL updateLatestSigned; do defaults delete
me.saffer.sill.mac $k; done` (`defaults delete` takes one key at a time).

Update Now (docs/one-click-update-plan.md): beside Open Release Page…, in a
build with an update key (`UpdateManifest.releaseKeys`, empty until Noah makes
the key, so no build shows it yet) and for a release signed for it (the check
stores `updateLatestSigned` when the release lists `Sill.zip.manifest`). One
click reads the release again, verifies the manifest's Ed25519 signature with
the compiled-in key, downloads `Sill.zip` (GitHub's hosts only, the manifest's
size and SHA-256), unpacks it with Sill's own zip reader into a temporary folder
on Sill.app's volume, checks the app (Developer ID 9B2KKVM937 as
me.saffer.sill.mac, notarized, strictly valid, this app's own designated
requirement, the keychain entitlements, newer, every slice the code the
manifest names), checks it once more right before it swaps it into place in one
`renamex_np(RENAME_SWAP)`, checks it again there, launches it as a new instance,
starts the watcher and quits; the new Sill waits for the old to quit, and once
its host has been up for 30 s tells the watcher (a note with a token in Sill's
Caches folder) and removes the old copy. If it doesn't within 150 s, the watcher
(`/bin/sh` with `UpdateInstaller.watcherScript`) stops it, puts the old copy
back and starts it. Any failure puts the old copy back and says why in Settings ›
General, naming the check that failed: Apple's (the Developer ID signature and
notarization) or Sill's update key's. A stop signed with an update key beside
the release (`Sill.zip.stop`) ends it before anything is downloaded.

Automatically update Sill (docs/one-click-update-plan.md §15), in a build with
Update Now: a switch under "Check for updates automatically", off by default,
kept with what it remembers in Sill's keychain group (`AutoUpdateStore`, never
the defaults; only Settings turns it on). After a check, it runs Update Now's
steps by itself for a release it first found at least 48 hours ago (its own
first read of the verified manifest, kept across launches, never before the
manifest's `signed` date; 48 hours by this Mac's clock and by GitHub's, the `Date`
of its HTTPS answers, from the release's `published_at` when that is later, and
afresh for the same tag and zip on another release object, by its `id`), then
waits for 5 minutes without a device connected, asks
GitHub again, holds new sessions (a device that tries is told Sill is
restarting and reconnects by itself) and installs. Two attempts a version at
most, a day apart. The log's lines start "Automatic update:". It never runs for the bare
binary, a development or unnotarized build, a test feed (`-SillUpdateFeed`) or
version (`-SillUpdateVersion`), a translocated copy, a disk image, a folder this
account can't change, a Sill.app another account owns, or while another account's
Sill runs from the same copy.
`Tests/checks/update-install` checks its rules; `Tests/update-harness/run.sh`
drives the real mechanism against scratch bundles and a stand-in for GitHub on
127.0.0.1 (The update harness, below); `Scripts/sign-update.sh v<version>` signs
a published release on Noah's Mac (Releasing).

Use nightly builds (docs/one-click-update-plan.md §16), in a build with Update
Now and a nightly key (`UpdateManifest.nightlyKeys`, empty until Noah makes the
key): a switch under Automatically update Sill, off by default, kept beside it.
With it on, the daily check (and each launch while that check is on) also reads the nightly pre-release's
`Sill-nightly.zip.manifest`, verified with the nightly key alone ("Sill nightly
1", never a release's format or keys), and offers the version and build it names
(GitHub's title is never read); Update Now installs it through the same steps and
checks, newer by version, then build. The automatic update never does: it installs
releases only (Noah's decision of 2026-11-12, option 4; `UpdateAutoPolicy.start` and
`dates` refuse a nightly first, and AppUpdater gives it the release offer alone). A
release is newer by its version; a nightly is also offered the release of its own version
when that release's signed build is at least its own (the same commit or a later one: it
reads that release's manifest first, `AppUpdater.lookAtRelease`), and one built after the
release waits for the next version. nightly.yml signs each night's zip with `Scripts/sign-nightly.sh`
and the secret `SILL_NIGHTLY_UPDATE_KEY`, when the environment `nightly` has it;
`make-app.sh` marks a nightly with `SillChannel = nightly` and every build with
its commit (`SillCommit`).

### The command-line host

```
swift run -c release SillHost                        # nothing streams until a device picks a window
swift run -c release SillHost Safari                 # optional: preselect a matching window
swift run -c release SillHost --virtual-display      # each streamed window on its own HiDPI display; Ctrl-C restores it
swift run -c release SillHost --direct-wireless      # also over peer-to-peer Wi-Fi, for a device with no shared network
swift run -c release SillHost --audio                # Send Audio (a beta) for this run: devices that play it get the streamed app's sound
swift run -c release SillHost --no-clipboard         # share nothing of the clipboard with devices (on by default, as in Sill.app)
swift run -c release SillHost --synthetic            # the Desktop streams a test pattern; no Screen Recording needed
SILL_TEST_PATTERN=picture:/path/to.jpg swift run -c release SillHost --synthetic   # the Desktop a still picture instead (TEST ONLY)
SILL_TEST_STILL_AFTER=3 swift run -c release SillHost --synthetic   # no frame from 3 s on, as a window that stopped changing (TEST ONLY)
SILL_TEST_KEYFRAME_IGNORE=1 swift run -c release SillHost --synthetic   # the first keyframe request ignored, as a Mac from before kind 44 ignores every one (TEST ONLY)
SILL_TEST_FIREWALL=executable swift run -c release SillHost --synthetic   # the macOS firewall's answers canned: Sill's executable blocked (TEST ONLY; If devices can't connect, below)
SILL_TEST_DESKTOP_FAIL=2 swift run -c release SillHost --synthetic   # the first 2 Desktop starts fail, as on 2026-10-28; 1: the host's one more try streams (TEST ONLY)
swift run -c release SillHost --remote               # the remote door for this run, on any free port (--remote=PORT)
swift run -c release SillHost --remote --internet    # also admit paired devices from the internet
swift run -c release SillHost --print-reachability   # the addresses a device would get away from home, then exit
swift run -c release SillHost --pairing              # the home door speaks TLS with pairing required, as Sill.app's does
swift run -c release SillHost --print-cable          # what the USB cable rule reads on this Mac, then exit
swift run -c release SillHost --print-windows        # this Mac's windows and Spaces, and what the devices' list makes of each, then exit
swift run -c release SillHost --encoder-selftest     # is the hardware encoder alive? 5 s, then it exits
swift run -c release SillHost --virtual-display-selftest   # create and destroy one display, report what sees it ([Hz] [WxH] after it)
swift run -c release SillHost --menu-selftest=TextEdit     # the menus a device would get for an app (a pid, or its name), read once
```

The argument streams the first on-screen window whose app name or title
contains it (ignoring case), as if a device had picked it; without it nothing
streams until a device picks a window, and the host prints only how many
windows are on screen.

Its home door stays as it always was, plain TCP with no pairing: any device
on your network can connect to `SillHost`, without encryption, so use it only
while developing Sill. `--pairing` gives it Sill.app's door (Pairing at home,
below) with a new identity each run.

A device can change the command-line host's settings from its Settings panel
too; `SillHost` saves nothing, so a change lasts until it quits, and the
device's panel says so. Its Virtual Display switch works only when `SillHost`
runs with `--virtual-display`. `--direct-wireless` starts it with Direct
Wireless Connection on (see Direct Wireless Connection below); it is off by
default here too, and only a device paired at `--pairing`'s door changes it
from its panel (at the plain door the switch is dimmed and `SillHost` refuses
it: Settings from a device, below). `--audio` starts it with Send Audio on
(The Mac's sound below, a beta), off by default too; a device turns it on or
off from its Settings panel, until `SillHost` quits; with `--synthetic` the
sound is a test tone. The
clipboard is shared as in Sill.app (The clipboard, below); `--no-clipboard`
turns it off for the run.

`--virtual-display` (off by default here since 2026-09-22; Sill.app has it on
since 2026-10-27) moves the picked window onto a virtual HiDPI display created
with a private CoreGraphics API and captures that display, so the window keeps
repainting whatever covers its old spot on the Mac.
It captures the window's app on that display, so the app's menus, popovers and
sheets (windows of their own) show too. With another copy of the same app
running (the same bundle identifier: `open -n`, a second profile or data
folder), ScreenCaptureKit's app filter, which by every sign goes by the bundle
identifier, left that copy's windows out and its window streamed blank (issue
#331, a user's two copies of Claude), so a window of an app with two copies is
captured with Sill's whole display but Sill's own windows and macOS's own
interface (the wallpaper, the Dock, Control Center, the menu bar's extras,
notifications, Stage Manager, the screenshot tools), cropped to the window:
whatever the copy opens shows the moment macOS draws it, with no restart
("Virtual display N: another copy of ‹app› is running, so window W is captured
with the whole display but Sill's and macOS's own windows (K apps left out), not
by its app"; `StageCaptureWindows`, checked in `Tests/checks/stage-capture-windows`).
One copy is captured by its app as before, with no look of its own; a second
copy starting or quitting restarts the stream once.
It needs Screen Recording and Accessibility for the terminal that runs it. Every
failure (API missing, display never listed, Accessibility refused, window would
not move) falls back to today's real-window capture with a line in the log, and
deselecting, switching, the last client leaving, Ctrl-C, `kill` or a hangup put
the window back where it was and remove the display. Private API means the Mac
companion is Developer ID distribution, never the Mac App Store.
`swift run -c release SillHost --virtual-display-selftest` creates and destroys
one display and reports what CoreGraphics, AppKit and ScreenCaptureKit see of it
and the mode it came up at; a refresh rate (`120`) and a size in points
(`800x830`) after the flag ask for those. It moves the pointer onto the display
and back. Every side of the display Sill makes is 800 points or more
(`VirtualDisplaySize`, in Sources/SillHost/CaptureScale.swift): an iPhone held
upright asked 754×784, and macOS ran that at 800×832 at 1x, five times in one
Mac's log, where every display with a side of 800 or more came up at 2x.
Before anything else it checks each private class and selector the display needs,
with its type encoding, against `VirtualDisplay.privateAPISurface`; one missing or
changed fails it, and makes the host stream real windows ("Virtual display
unavailable: …" in the log). The `BOOL` that `applySettings:` returns passes
spelled "B" or "c". An Intel Mac mini with macOS 15.7.3 printed "c" (#87). "B"
on Intel is inferred, not printed: an x86_64 build that took "B" alone passed the
self test on an OpenCore machine with macOS 26.7.1 (#62). Apple silicon with
macOS 27.0.1 reads "B", and "c" under Rosetta.

First run: macOS asks for Screen Recording for Terminal
(or Xcode, if you run it from there). Grant it, run again.

Knobs live in `Sources/SillHost/HostConfig.swift` (`HostConfig.standard`):
maxFPS, captureScale, bitrate, prioritizeSpeed. The CLI uses them as they are;
Sill.app starts from them and changes them from its menu and Settings. Start
at the defaults, change one at a time. captureScale (Resolution: 2 Retina, 1
Standard) is pixels per point at most: a capture runs at the lesser of it and
its display's own scale, so on a 1x display both are 1x (a window captured
there at 2x showed in the top-left quarter of the picture before 2026-10-27).
A window drawn at its display's own scale asks one pixel more on an odd side
("Capture started: 1118×610 … filter (1117.0, 610.0)"): ScreenCaptureKit
draws it 1:1 with one black column or row past it, where a pixel fewer had it
shrink the window by one (CaptureScale.windowPixels).
The stream rate is the device's own: each client reports its panel's ceiling
(120 on ProMotion iPads and iPhones, 60 on the iPad mini) and 60 while Low
Power Mode is on; the host runs capture, encoder and the virtual display at
that rate, capped by maxFPS, and restarts when it changes. Bitrate scales
with the rate (the knob is per 60 fps, 1–200 Mbps).

### The iOS app

1. Open `iOSClient/Sill.xcodeproj`. It already links the local
   `StreamProtocol` package (this folder), sets Swift 5 language mode, and
   carries an `Info.plist` with `NSLocalNetworkUsageDescription`,
   `NSBonjourServices = [_sill._tcp]`, the camera text for the pairing scanner
   and the `sill` URL scheme (a pairing link always asks before it pairs).
2. Target → Signing & Capabilities → pick your team. Change the bundle
   identifier if `me.saffer.sill` collides with something (it does on any team
   but the project's own).
3. Run on a real device on the same Wi-Fi (or with Direct Wireless Connection
   on in Sill on the Mac). Tap the Mac's name; the first time, pair it (Pairing
   at home, below). Its row ends in where the device sees it: "Wi-Fi", "Wired"
   (a cable), "Direct", or nothing when it can't tell; "Not paired" before a
   pairing, and "Update Sill" for a Mac whose Sill is too old for this build. A
   "Wired" row connects over the cable, even with Wi-Fi up (should that not
   connect within 2.5 s, over whichever link the device picks); the Settings
   panel's readout ends in the link the connection does take. At home a session
   follows the cable: plugged in, it moves there about 2 s later; pulled, it
   moves to Wi-Fi at once, without the connect screen; dropped by the Mac while
   the cable stays in (Sill away in the background, say), it reconnects over
   the cable. A Mac on Ethernet and Wi-Fi at once is reached on its Ethernet
   (one second, then the row as listed): its Bonjour record says where to the
   devices paired with it, and a session on its Wi-Fi moves there about 2 s
   after a dock or a cable is plugged in, and back when it goes; Stats for
   Nerds names both ends ("Wi‑Fi, to the Mac’s Ethernet"). A session from away (Remote access, below) keeps its way in until
   it ends.

The connect screen shows the Macs as tiles, two columns from 340 pt wide, one
on a narrower screen or at the accessibility text sizes, or, with the button
beside "Connect to a Mac" (or Show as List in a saved Mac's menu: touch and
hold), as rows. Tiles are the default since 2026-10-27
(`ConnectionList.defaultStyle`; the rows were until then): an install whose
person never chose shows tiles, and a choice, stored as `Sill.connectionStyle`
(`list` or `tiles`), always wins. The button always shows, whichever style is on and
whether or not a Mac is listed (Noah, 2026-10-27; #117 showed it for tiles
alone, which with tiles the default took it away from someone with no saved Mac
who chose the list). With tiles on, a saved Mac's tile shows
its screen as the last session with it ended, a 320 pt JPEG in
Library/Caches/SillPreviews (never in a backup, unreadable while the device is
locked), taken only for a session that ended in a window in front while tiles
show. Switching to the list hides the pictures and keeps their files, so
switching back to tiles shows them again at once; only Remove Preview Picture,
Forget and the Mac's record going delete one (a launch and a change of style
also delete the files of Macs no longer saved), and a session that ends while
the list shows leaves the kept picture as it was: a Mac's screen is kept on the
device unless its person chose the list (`ConnectionList.takesPreview`,
`previewPlan`). The picture is never a
snapshot of the screen: on a device the video is composited outside the app's
own drawing, so a snapshot of the stream drew black where it was (the
simulator composites it in software, so its photos looked right). The device
keeps the session's last keyframe with the parameter sets it came with (one
frame, replaced at each keyframe, dropped with the session) and decodes it as
the session ends, with a VideoToolbox session of its own, off the main thread,
given up after a second (`iOSClient/KeyframePicture.swift`); the tile shows it
once it lands. The Mac's cursor is never in the video and the device's pointer
is a layer of its own, so the picture has neither (nor the `-SillHUD`
readout). Disconnect first asks the Mac for a keyframe (kind 44, every Mac, as
the picture's recovery does) and ends the session when it comes or after 300
ms, so the picture is the last thing on screen, another window brought forward
on the Mac included: a Mac from main on answers within a frame, and one that
skips the request (Sill for Mac 0.5.1) costs that 300 ms pause before the
connect screen, its picture the keyframe kept. A session lost or ended by the
Mac gives the keyframe kept. A decode that fails, or a picture black
throughout, writes nothing, and the old picture stays. Every tile of one Mac
shows its one picture, whichever way the tile reaches it: a network or Direct
row whose tag names the saved Mac, one with no tag taken for it by its Bonjour
name (as a tap dials it), and its Remote row, which stays listed beside a row
taken by name; another Mac's tiles show its own, and a row of no saved Mac the
placeholder (`ConnectionList.tileMac`, which also lists each row under its
Mac's group).

A saved Mac's menu also puts it in a group, Home, Work, Personal or a name of
your own (New Group…): grouped Macs are listed under their group's name, the
three first, then the others alphabetically, then Other for the rest; with no
group set the screen is the plain list it always was.
`iOSClient/ConnectionList.swift` has the rules, checked in
`Tests/checks/connection-list`.

When a session ends by itself, the device reconnects: the Mac's row at once,
then, while that row stays listed and nothing answers (a sleeping Mac whose
record an Apple TV or HomePod keeps up as a Bonjour Sleep Proxy, or a Mac whose
Sill is stuck), again 5, 10, 20 and every 30 s after, 12 times at most and only
while Sill is in front. After the third the status line says the Mac may be
asleep, and after the twelfth that it stopped trying. The row listed afresh
(the Mac's Sill relaunched), Sill back from the background, or a tap starts
again. Back from the background the device also makes its Bonjour browser again
(and the nearby one, if it runs), since iOS cuts a suspended app's connection
to mDNSResponder and a browser made before then lists what it saw then; the
rows it had stay up for the new browser's first 3 s, so a Mac that stays listed
never blinks. A Desktop stream that the Mac stops (its capture stopped) is
asked for again by itself, at most once every 10 s. When the device's own
Desktop request brings nothing that lasts (the Mac could not start it, or
stopped it within those 10 s) and you chose nothing since, it asks once more
when the 10 s end, and so every 10 s while the Mac keeps failing, never faster:
on 2026-10-28 the Mac could not start the Desktop the iPad asked for at connect,
and the panel stayed black until it was left.
docs/reconnect-after-sleep-plan.md has the rules;
`iOSClient/DiscoveryPolicy.swift` is them, checked in `Tests/checks/policy`.

The Mac looks at its windows and displays only while a device is connected
(none at all while idle), so after a spell with no device its last look can be
hours old, and a display can have come back under a new ID meanwhile (a dock or
a monitor that turns off and on with the Mac's sleeps). Before it builds a
capture, the host looks again when that look is older than two polls (4 s) or
its display is no longer active, and the Desktop reads its display after every
wait (`Sources/SillHost/CatalogLook.swift`, checked in
`Tests/checks/catalog-look`; Sill.log's "Desktop: display 21 → 53 (the displays
changed since the last look, 36 h ago)."). A Desktop whose capture still does
not start is looked at again and tried once more, with one line ("Could not
start streaming the whole desktop: ‹error›. Looked at the displays again: trying
once more on display 53."); a second failure is the old line, and nothing
streams.

On a Mac with two displays or more, the Desktop button steps through them
(issue #91; addhumal's PR #173, grown by phase 1 of
`docs/virtual-desktop-plan.md`). "Desktop 1" is always the main display (the
one with the menu bar), then each display to its right as they sit in System
Settings › Displays › Arrange, wrapping to the leftmost and back to the main
display. The display Sill makes for a picked window (Virtual Display's) is never
a stop and never counted, nor is macOS's stand-in for a Mac with no screen or a
display that has gone since the last look (each step takes a fresh look first);
a mirror set is one stop. Sill's own Desktop display (#200's, the Virtual
Desktop's) is no stop in this phase: phase 2 adds it as the last one. While the Desktop streams the
button reads "Desktop 2" with a dot per stop under it, the shown one filled
("3/7" from seven stops), and a tap moves the Desktop to the next stop; while a
window streams it names the stop a tap brings the Desktop back to. VoiceOver
reads "Desktop", the value "Display 2 of 3, DELL U2723QE" and the hint "Shows
the next display.", and after this device's own tap says where it landed. The
device sends kind 47 only to a Mac whose window list says `desktopDisplays` 2 or
more (with `desktopDisplay` and `desktopDisplayNames`), so with one display or
an older Mac the button is as before. The choice is the Mac's, by the display's
UUID (a new ID after a sleep is still the same display), kept while a device is
connected and for 30 s after the last one left: a reconnect or a move to the
cable comes back to it, and a session that starts later begins on the main
display, Virtual Display on or off (issue #345). A stop that is unplugged sends
the Desktop to the main display and back when it returns; one that will not
stream sends it back to the stop it was on. The host moves the Mac's pointer to
the new stop's centre and logs "Desktop: display 2 of 3 (DELL U2723QE), asked
by ‹device›."; input lands on the stop the capture runs on, never the one just
chosen. The stream's rate is held to the shown stop's refresh rate when it
reports one: a 60 Hz monitor streams at 60, at the 60 fps bitrate, to a 120 Hz
iPad. The Desktop's sound is built on the main display whatever stop shows, so a
step never restarts it, and kind 47 is a person at the device (it wakes a
sleeping display; the "Woke the display" line reads the shown stop's). Every
device watching the Desktop moves with it: the Mac streams one source. Locked,
or with another user on the screen (the off-console view too), the Desktop is
the main display, its lock screen, the list says no stops and kind 47 is refused
as a window pick is (`LockPolicy`); the chosen stop comes back after the
unlock. The rule is `Sources/StreamProtocol/DesktopDisplays.swift`, checked in
`Tests/checks/desktop-displays`.

To try it without monitors, a synthetic host takes stops of its own (TEST ONLY,
honoured only with `--synthetic`; nothing of this Mac's displays is read, and
nothing is posted or warped):
`SILL_TEST_DISPLAYS='Built-in Retina Display:1512x982@2:120:0,0;DELL U2723QE:2560x1440@1:60:1512,0'`
(a name, points@scale, Hz, the origin; the first the main display). The test
pattern then shows the stop the Desktop is on at its size, with "display 2 of 2
(DELL U2723QE)" drawn on it; `python3 Scripts/sillclient.py PORT 10 desktop
--next-display@3 --expect=desktopDisplay=2` steps it (kind 47 goes only to a
`--synthetic` host on this Mac), and with `SILL_TEST_INPUT_LOG=1` the dry run's
log shows input landing in each stop's own space. On the device,
`-SillDesktopDisplays 3,2` (with `-SillActive desktop` for the dots) draws the
harness's mock on stop 2 of 3, and `-SillDesktopDisplayNames 'A|B|C'` names
them; `-SillDesktopDisplays 3,3,v` makes the last stop the Virtual Desktop
(phase 2b), so the button shows its dashed screen over "Virtual".

A Mac with no working screen (a MacBook with its lid closed and nothing
attached, a Mac mini with no monitor; issues #61 and #298, addhumal's PR #200,
finished as phase 2a of `docs/virtual-desktop-plan.md`) gets Sill's own display
when a device shows the Desktop, so the lock screen streams and takes the
password. It is on by default (Noah on #61) and has a switch, "Make a display
when this Mac has no screen" in Settings › Virtual Display's section "A Mac with
no screen" (`headlessDisplay` in `me.saffer.sill.mac`; the CLI's
`--no-headless-display`; Noah, 2026-11-18: a toggle wherever it makes sense):
turned off it makes none, and one that exists goes at once. It is made only in
Sill.app and the CLI with `--virtual-display` (it needs the AppKit loop), with
Screen Recording, on the console (at a locked screen too: the one display Sill
makes while locked, `LockPolicy.makesDesktopDisplay`), once the display list has
been steady 1 s and no real screen has worked for 2 s (3 s at most after the
Desktop asked), never while the screens sleep (an asleep monitor counts as a
screen, and a tap on the device wakes them). It stays after the devices leave,
with whatever windows are on it, and goes 2 s after a real screen works, at
once off console or when its switch is turned off, and at Quit
(`HeadlessDesktopPolicy.Watch`). Its size is the
device's (Noah, 2026-11-18): the panel of the device that asked for the Desktop,
in its points at Retina, grown evenly to 800 points on its shorter side and held
to 4096 (an iPad mini's 1133×744 is 1218×800); 1920×1080 when no device has sent its size
(`VirtualDesktopSize`); it is never resized. It refreshes as fast as the fastest
connected device's own screen (`ViewportScreen.hz`: 120 Hz or 60; 120 for a device that
does not say) whatever that device asks and whatever Frame Rate's limit is (since 2026-12-23,
`VirtualDesktopSize.rate`, as the Virtual Desktop: an app on a display made at 30 Hz
and raised goes on drawing at 30); the stream alone is held (`EvenCap`). Should a
120 Hz device come to one made for a 60 Hz one, or macOS bring it up slower than a stream
wants, it goes up in place while the Mac is unlocked (`raiseHeadlessRate`, `VirtualDesktopSize.RateInPlace`); it never goes down. One
that will not take the rate stays as it is and is asked again once a device
connects after the last one left. Sill.log: "Headless display: 120 Hz now (was 60
Hz), in place in 318 ms: 1218×800 pt @2×."
Sill's displays are told apart by role
(`DesktopDisplays.role`): the stage's display is never the Desktop's. Sill.log:
"Headless display: no real screen; looking again in 1.0 s before making one.",
"Headless display: created 1218×800 pt @2× at 120 Hz (id 66) for iPad mini, its
screen." (the mode it came up at, and what was asked when that differs), "…: a
real screen works again; none made.", "…: the 2 screens are asleep, not gone;
none made (a tap on a device wakes them).", "…: a display is online again;
removed the virtual Desktop display.", "…: this session is off the console;
removed Sill's display …", "…: turned off in Settings; removed Sill's display.",
"…: no real screen, but Sill's display for a Mac with no screen is turned off;
none made.", and in every host, the CLI too, after each `Locked:` and
`Unlocked:` line a `Displays:` line with the counts. The menu's card names it
("Sill’s display · 1218×800") and Settings › Virtual Display's row "Sill’s
display" says "1218 × 800 for iPad mini, streaming now", or "…, kept until a
screen works" while no device shows it.

A guard for #380 (Sill for Mac stopping while it makes a display): Sill.app
writes `~/Library/Application Support/Sill/making-display` just before it makes
any display of its own and removes it once the display is up or failed, and at a
clean quit. A marker found at launch is one stop (`displayMakeStops` in
`me.saffer.sill.mac`); two runs in a row and Sill makes no display by itself (the
stage streams windows where they are, a Mac with no screen what macOS shows)
until Try Again in Settings › Virtual Display; a display that comes up resets the
count (`DisplayMakeGuard`). To start over: `defaults delete me.saffer.sill.mac
displayMakeStops`. The CLI keeps no marker.

Headless, on test hosts only (`--synthetic`, never Sill.app's own executable):
`SILL_TEST_HEADLESS=<file>` makes the host's displays the file's lines (`real`,
`real asleep`, `standin`, `standin asleep`, `lid closed`, `screens asleep`), read
at each change, with Sill's display only said to be made and removed; and
`SILL_TEST_MAKE_GUARD=<folder>` gives it the guard in a folder of its own.
`Scripts/headless-check/live.py OUT all` runs 29 scenarios on loopback test hosts
(about 8 minutes; `swift build -c release` first), and
`Tests/checks/virtual-display-api` and `virtual-desktop` check the rules. No agent
or test makes a real display on a Mac someone uses: the steps that need one are
Noah's, in the step file of 2026-11-18 (`docs/steps/2026-11-18-virtual-desktop-2a.md`).

The Virtual Desktop (phase 2b of `docs/virtual-desktop-plan.md` as revised
2026-11-18; #281, #91): a desktop of Sill's own after this Mac's screens, the
Desktop button's last stop. Off by default; turned on in Settings › Displays'
"Add a desktop for your devices", the menu's Virtual Desktop item, a paired
device's Settings panel (home or away; an unpaired one's switch is disabled), or
the CLI's `--virtual-desktop[=device|main|WxH@S[:HZ]]` (`virtualDesktop`,
`virtualDesktopSize`, `virtualDesktopHz` in `me.saffer.sill.mac`). A device steps
onto it with its Desktop button (its dashed screen over "Virtual"); a device that
turns it on is shown it at once. It is made then, at the device's size by default
(the space its picture has, the viewport's panel, as a window on the virtual
display is fitted to it: the pane under the bar or the upper half's with the
controls showing, the whole room with Full Screen; at Retina, grown to 800
points and held to 4096, as for a Mac with no screen; on an iPhone, which says
its screen in its viewport, pixel for pixel: the space counted in the iPhone's
own pixels, made as a 2x desktop of that many, grown to at least 540 points
a side and 800 on the longer, the least macOS keeps sharp, as Noah's probes
P3 and P4 found it, so with its controls showing an iPhone 15 Pro's is 1297 ×
540 on its side and 866 × 540 upright, the picture scaled; the size that works
if macOS does not keep it), refreshing as fast as the fastest connected
device's own screen (120 Hz, or 60 with only 60 Hz screens; 120 for a device that does
not say), or at 80 where 80 is the highest rate a connected device asks for or the Frame Rate
limit is 80 (back to 120 in place if it was made at 120, else by making it again), unless another Refresh Rate was chosen (lowered in
place, for a faster device that left once it has been away as long as the display itself
waits; made again to be higher, about 3 seconds of the main display; the limit holds what is sent: of 120 refreshes every second or every fourth
is taken, exactly, `EvenCap`), or the main display's mode,
a size chosen in Settings › Displays, or one typed there (Custom…: pixels,
Retina, 24 to 120 Hz, up to the largest budget of the devices this Mac knows,
twice a device's screen each way at 120 Hz; a device with a smaller budget gets
the picture scaled, and a picture wider than this Mac's encoder takes is scaled
to fit it) (taken as a device shows it anew); kept while a device that has shown it is
connected, whatever that device shows now, and 30 s after (Settings › Displays'
Keep it after your device disconnects: 5 or 30 seconds, 30 by default; the CLI's
--virtual-desktop-wait=5|30, 5 by default), or, with Remove it when no device shows it on (off
by default; --virtual-desktop-only-while-shown), only while a device shows it and
that wait after; while locked until the unlock; removed at once off console or when turned off; at most one make or
removal every 3 s and ten a minute; never the main display beside a real
screen. The windows on it move to the main display as it goes and come back as
it returns (Accessibility; memory only), and Quit moves them first. It follows
the device it is for in place while it shows (Noah's probes P2b and P2c of
2026-11-23, `Scripts/display-modes-probe/p2b|p2c`; `VirtualDesktopSize.InPlace`):
Full Screen turned on or off at once, a turn after 1 s steady, never sooner than
1 s after the last follow; a change that keeps it wide (or tall) takes about
0.3 s (one applySettings:), one that turns it about 0.7 s (applySettings: with
the turned size alone lands at 1x, then a CoreGraphics switch to its 2x mode), and
the Desktop restarts once, at the new size; a step refused or late falls back
to the size it had and waits for its next make, as does a size past the backing
it was made with (a square of 4096 pixels for This device, which holds every
iPhone's and iPad's space both ways). A device
that steps onto it takes it over, and so does the next device to ask for the
Desktop on it once the one it was for has left. It is the same display as a
Mac with no screen's (one display in two roles): with no real screen it is that
display. Sill.log: "Desktop: display 3 of 3 (Virtual Desktop), asked by iPad
mini.", "Virtual Desktop 1446×800 pt @2× at 120 Hz id 7: made in 412 ms for iPad
mini (its picture: 1117×618 pt).", "Virtual Desktop: iPad mini hid its controls;
followed in place in 320 ms: 1218×800 pt @2× at 120 Hz.", "Virtual Desktop: iPad
mini turned; followed in place in 650 ms: 800×1218 pt @2× at 120 Hz." (with a
detail line of its steps before it), "…showed its controls; …", "Virtual
Desktop: iPhone shows it now; …", "…; not followed in place: macOS
refused the switch to its 2x mode (complete 1001); back at 1218×800 pt @2× in
980 ms; the next one is made at 800×1218 pt.", "Virtual Desktop: the devices that showed it have been gone for 30 s; moved 3
windows to Built-in Retina Display and removed it.", "Virtual Desktop: 2 of 3
windows back in their places (1 was moved on the Mac).", "Virtual Desktop: kept
while this Mac is locked; …", "Virtual Desktop: waited 2.1 s before making it (3
s since the last change).", "Settings from iPad mini: virtual desktop off → on".
On test hosts only: `SILL_TEST_VIRTUAL_DESKTOP=1` with `SILL_TEST_DISPLAYS` (its
screens) says it makes it, as one more stop, and makes none;
`SILL_TEST_VD_GRACE=<s>` replaces Settings' 5 or 30 s; `SILL_TEST_VD_STEPS` makes its said
display refuse a switch or never land, or draw its line at 744 points (`short-1x`);
`SILL_TEST_ENCODER=widest=4096,fps=31` says what its encoder carries;
`Scripts/desktop-check/live.py OUT`
runs its scenarios; `Tests/checks/virtual-desktop` checks its rules. The real
trials (it makes a display) are Noah's, in the step file of 2026-11-18
(`docs/steps/2026-11-18-virtual-desktop-2b.md`).

Start on the Virtual Desktop (2026-12-22; `DesktopDisplays`): a device's own switch (its Settings › Picture and Display,
under the Virtual Desktop's), off by default. With it on, a device that connects while nothing streams is shown the
Virtual Desktop at once, never the main screen first, and its Desktop button counts from it: the first dot, then the
Mac's screens in their order. The Mac waits up to a second for the device's size and, just after the Virtual Desktop went,
the rest of the 3 s between two changes of its display. Its switch off, a Mac that cannot make it or an older Sill for
Mac: the main screen, as before. Locked: the lock screen, then the Virtual Desktop at the unlock. A device back within the
30 s in which the Mac keeps the last screen a device stepped to returns to that screen, and one that joins another
device's stream sees that. Sill.log: "Desktop: starting on the Virtual Desktop, as iPad mini asks.", and when its capture
does not start "Desktop: the Virtual Desktop did not stream; starting on the main display.".
`Scripts/desktop-check/start.py OUT` runs its scenarios on test hosts; `Tests/checks/desktop-displays` checks its rules.

Open Apps on the Virtual Desktop (2026-11-29; `VirtualDesktopApps`): while a device shows the Virtual Desktop, an app it
picks from its Apps list opens there, and the device stays on it: nothing is picked. An app that was not running is opened
as before (without taking focus) and its first standard window, within 30 s, is moved onto it; one open already has its
main window (else its frontmost) moved over, made to fit the Virtual Desktop's visible area if it is larger, at the same
share of the room as where it was; one on it already is brought forward. Either way its app is made active and the window
key, so the device's keys go to it. The windows it brought over go back where they were when the Virtual Desktop goes, and
come back with the others when it returns. A window in full screen on a real screen, a move Accessibility refuses, or no
Accessibility at all: picked as before, one line. On by default; Settings › Displays' "Open apps on the Virtual Desktop"
under its switch (disabled while it is off), a paired device's Settings (its row under the Virtual Desktop's), the CLI's
`--no-virtual-desktop-apps` (`virtualDesktopApps` in `me.saffer.sill.mac`). A tapped thumbnail, or the Apps list anywhere
else, picks as before. Sill.log: "Virtual Desktop: opening Notes there for iPad mini; its first window goes onto it when it
appears.", "Virtual Desktop: Mail's window moved onto it for iPad mini, from (40,60,1600×1000) to (1512,25,1218×775), made
to fit.", "Virtual Desktop: Mail's window is on it already; brought forward for iPad mini.", "Virtual Desktop: Keynote's
window stays where it is (Accessibility did not move it there); picked it as before.", "Virtual Desktop: Pages showed no
window within 30 s; …", "Virtual Desktop: 2 windows opened on it from a device went back where they were.". On test hosts
only: `SILL_TEST_VD_APPS` (with `SILL_TEST_VIRTUAL_DESKTOP`) says its apps and their windows, and moves nothing;
`Scripts/desktop-check/apps.py OUT` runs its scenarios; `Tests/checks/vd-apps` checks its rules. The real trial is
Noah's, in its step file (`docs/steps/2026-11-29-vd-apps.md`).

The gear at the end of the bar opens Settings: the Mac's streaming settings,
changed from the device, and Disconnect at the bottom. After the Mac's settings
come the device's own: This iPad (or iPhone), with Larger Picture on an iPhone
(below; off unless turned on), then the rows about touch: Touch Mode (below;
Direct Touch unless Trackpad is chosen), Hold, Then Drag (on unless turned off),
Reverse Scrolling (below; off unless turned on), Follow the Pointer (below, Pinch
zoom; off unless turned on), and Three-Finger Gestures (below,
Trackpad gestures; on unless turned off), on an iPad Pencil Pressure and Tilt (below, Apple Pencil;
off unless turned on) with the three switches under it; on an iPhone Duo Laptop Keyboard, with Controls in the Crease and
Swipe to Type under it; and, on a Mac running the iPad app, Send ⌘ Shortcuts (below; on
unless turned off). Bar and Keys has what is only about the bar: Key Row, Arrow Keys on an iPhone, Function Keys, Sound Key, Hold
to Lock Modifiers, Hide Aa, Hold to Show Window Controls and Hide Thumbnails While Typing (Start in Full Screen and Shake to Show Controls stay on Picture and Display). None of them is ever sent to the Mac, and last come Take
the Tour, What's New and Set Up Sill Again.

A Debug build on a device or simulator that never had Sill opens with the first-time setup
(docs/first-run-setup-plan.md), as a Release build does; with any `-Sill…` launch argument it does not.

On the iPhone Duo (docs/iphone-duo-plan.md) the layout follows the hinge,
which iOS 27.1 reports with the fold's place. Open, Sill is on the inner
display (951×669 sideways, 669×951 upright); while streaming the status bar
hides in every pose, so the picture has the top upright and the full width
sideways; every other screen keeps it. Half folded sideways, the
book pose, the picture runs across the fold, but nothing you touch sits on
it: the thumbnails end short of it, the bar's buttons begin past it,
Settings has a column on each page (the Mac's under its name, this device's
under Done), and the tour's cards, the window lights, the link's line and
the connect screen stay on one side. Half folded upright, the laptop pose, the picture is above the fold and the bar, the keys
and the trackpad below it, Settings has the Mac's part above it and this
device's below, and the connect screen's list scrolls above the
fold; with the software keyboard up there, the key row alone sits between the
fold and the keyboard (its Keyboard cap takes the keyboard down) and the bar
comes back with the keyboard down (issue #215); under a keyboard too tall for
that room (the emoji and Chinese keyboards, 445 pt), the row sits in the fold's
crease (docs/iphone-duo-plan.md). With Laptop Keyboard on (Settings › Keyboard and
Dictation › Keys, off unless turned on, issue #403) the lower half is Sill's own
keyboard, a Mac's 64 keys, over a trackpad, both at once: a tap on its keyboard
key puts it away for the bar and the key row, whose Keyboard cap brings it back,
and a hold brings up iOS's own, which nothing else does there, Keyboard for
Text Fields and Keyboard When Apps Opens included (`LaptopKeyboard`, `LaptopKeys`, and `TypingPalms`
for the hands that rest on the trackpad). Between the picture and the keys, across
the bend, the bar's and the key row's controls are then a strip of icons, Controls
in the Crease (on unless turned off; `CreaseStrip`), where a finger that misses
does nothing; under both in Settings, Swipe to Type (a trial, off unless turned on)
types the word a finger swipes from letter to letter, in text fields alone (`SwipeToType`), and Word
Suggestions offers three words there for the letters tapped, none put in without a tap on it (`TapSuggestions`); open flat upright, the
picture takes its own shape across the width and the trackpad the rest, or, with Use When Open Flat
on (under Laptop Keyboard, off unless turned on, `LaptopFlat`), it has the laptop pose's layout. An iPad
held upright has it too with Laptop Keyboard on, in any window at least as large as the Duo's inner screen (669 × 951 points,
`LaptopScreen`), its keys larger with the width. Closed, the cover is a phone (below) beside its
camera's strip. Folding moves the session to the other display, and every
layout is what it was on any other device.

On a phone held upright (and on the Duo's outer display) the picture sits in
a fixed 16:10 pane at the top: a 16:9 window gets black bars above and below
it, and nothing under it moves. Under it come Apps, Aa, Keyboard, Desktop and
Settings, as wide as the row; the window thumbnails; esc, tab, ctrl, opt, cmd
and shift; and the trackpad in the rest. The Keyboard button stays above the
software keyboard, so it always takes it down. There is no Spotlight key there:
Spotlight is cmd, then space on the keyboard. Nor, unless Arrow Keys or Function
Keys is on (Settings › Bar and Keys › Keys, both off unless turned on;
issues #287 and #297, `PhoneKeyRow`), are there arrow keys or F1 to F12: with
them on, ← ↓ ↑ →, then F1 to F12, follow shift and the row slides sideways, as
the thumbnails do. It always comes to rest with whole caps: as many as fit at
44 pt or wider, never fewer than six (six at 375 pt, seven at 402, eight at 440
and on the iPhone Duo's cover); one slide brings the arrows in beside shift, the
next puts F1 at the left edge, the next the group after, and dots under the row
say which. For a Mac with sound, Sound comes right after shift, between Mic and Camera
(`SoundKey`; on unless Sound Key is turned off in the same place), and the caps stand a little closer
where it takes that to keep one more in view. Held, an arrow repeats on the Mac as an iPad's does. A function cap
has a Mac keyboard's icon over its F number: a tap does what the icon shows, a
touch held for half a second is the F key itself (`FunctionKey`; Standard Function
Keys turns the two around, and a Mac before 0.7.1 gets the F keys alone).
VoiceOver's actions on every cap, such as Show the arrow keys, take the row to
each other group. The row's height is the same, so nothing else moves. The trackpad counts a stroke down it as far as the same stroke across a 16:10
picture, however tall it is. On its side, and on an iPad (a narrow window
included), everything is as it was.

A person can also make the row their own (Settings › Bar and Keys › Key Row; `KeyRowLayout`, `KeyRowKeys`, `KeyRowEditor`; Noah,
2026-12-27): start from one of eleven presets, drag keys into order, make each Regular, Wide or Extra Wide, pin some so they are on
every page, on the right or the left, and add new ones: shortcuts such as Undo and Show Desktop, symbols, a Key Combo, a Snippet.
Every key is 45 by 45 points on every device. The iPhone Duo keeps a row for each of its two screens. Until something is changed the
row is the one above, and Reset Key Row brings it back. A key goes to the Mac as the shortcut or the text it is, so any Mac with
Sill takes it: a Mac that says it takes one by its character presses the key its own keyboard layout has it on (⌘Z is wherever Z
is), and any other the key in the US place. Seventeen keys only Sill for Mac can do (a shortcut of the person's, the speakers, a window's
half, Control Center and more: `KeyRowMac`, kind 67) are there while the Mac says it does them; in a row they keep their places meanwhile.

The key row stays above the software keyboard too, whatever its height
(`PhoneKeyboardLift`, from the keyboard's real top as UIKit reports it): a
keyboard that would come within 10 pt of it (a third-party keyboard with a bar
of its own, an input method's candidates, an iPhone SE's own, any keyboard on
the iPhone Duo's cover) lifts row 1, the thumbnails and the key row together
until it is 10 pt clear, and while it is up the picture's frame keeps its shape
in the room left above them; the Mac's window is not resized. Apple's keyboard
moves nothing on the other iPhones. With Larger Picture the room stays the
estimate's below, and the same lift applies over a taller keyboard. Hide
Thumbnails While Typing (Settings › This iPhone, off by default) tucks the
thumbnails and the Menus button away whenever the keyboard is up, so the key
row sits under the buttons and more of the trackpad shows above the keyboard.

Larger Picture (Settings › This iPhone, off by default; issue #58,
docs/larger-picture-plan.md) gives a phone held upright more picture while a
window streams: the thumbnails go, and the picture gets every point that keeps
the key row 10 pt above the software keyboard (a room of 424×422 pt on an 18
Pro Max against 424×265; 377×340 on a 15 Pro). The Desktop keeps the usual
arrangement, since Aa never resizes it and the extra height could only be black
under it, and so does the moment nothing streams (Noah's test of 2026-10-15;
`PhonePortraitLayout.largerPicture(switchOn:streaming:)`, from the window
list's source), so a switch between the Desktop and a window changes the
arrangement and sends a new viewport, as a rotation does. The trackpad is then exactly the keyboard's
footprint, so nothing moves when the keyboard comes up. The picture's frame
takes the picture's own shape at the top of that room: a 16:10 window looks as
it did until the Mac fits it to the room (Aa set, or the virtual display),
since the viewport is the whole room. Windows come from Apps (an open app,
tapped again, shows its next window) and from the Mac's Window menu, behind
Menus, which joins row 1 after Apps. The keyboard's height is measured, not
read: `PhonePortraitLayout.keyboardHeight(for:)` gives it from the stream
screen's shape and width (233 pt with a Home button; with Face ID 320 from 414
pt wide, 301 from 390, 310 from 375). The iPhone Duo has no switch: its cover's
keyboard was never measured, so the cover stays as it is. Nor does an iPhone
where it would not make the picture larger: Display Zoom makes an SE, a mini or
a 6.1-inch iPhone 320 pt wide, where the room above the keyboard is shorter
than today's picture and row 1's six buttons would be under 44 pt
(`PhonePortraitLayout.largerPictureGains`). The Apps drawer opens above row 1,
over the picture's room, so neither keyboard covers it, the Mac's or the one
its search field brings. A change of the switch, or of what streams, shows when
Settings closes, so nothing under it changes while it is open (no new viewport
goes to the Mac meanwhile).

The first time a Mac's picture shows on a device, and nothing is touched, sent,
used (by any means, VoiceOver's double tap included) or opened in the second
after it, a short tour dims the screen and lights one part at a time, one card
for each, each a few rows in the words of the screen: the picture (tap, hold,
drag, pinch; on an iPad the Pencil), the bar from the windows to Desktop (a
window's hold, Menus, and Desktop stepping through the Mac's screens to the
Virtual Desktop), the Settings button (Full Screen and its way back, Disconnect,
Take the Tour and What's New), and upright the key row and the trackpad (on an
iPhone with Arrow Keys). Three cards sideways, four upright. A row about what
this Mac or this device lacks is left out or reworded. A card stays beside what
it lights at every text size, its words scrolling there. Skip ends it for good
on that device (in Take the Tour it only closes it); a step passed stays passed;
the automatic reconnect's session keeps the decision the last one made; after a
tour taken sideways, the upright card comes the first time the device is held
upright and left alone for a second. Settings › Take the Tour shows it again.

After an update that brings one, a device that used an earlier Sill gets What's
New instead, once, by the same rule: one card that lights the Settings button
and says what the release adds and where each switch is (for 0.7 the Virtual
Desktop, Hold, Then Drag, on an iPhone Arrow Keys and Hide Thumbnails While
Typing, and what Sill on the Mac does with no screen and when the last device
leaves), with Done and Open Settings; a fresh install, whose tour names what it
needs, does not get it. Settings › What's New, under Take the Tour, shows it
again. Nothing reaches the Mac while either shows, and they send nothing. What
the tour remembers is three keys in the app's own defaults, `Sill.tourSeen`,
`Sill.tourSkipped` and `Sill.tourVersion` (3 since 0.7): 0.6's memory keeps its
basics and owes What's New; an older one, or none (0.5 and 0.5.1 stored none),
shows the basics once more (delete the app, or `xcrun simctl uninstall`, to see
it afresh). Debug builds show it by themselves only with `-SillTourState`, and
write the version only with `-SillTourState saved`, so a Debug build never uses
up the What's New that a TestFlight or App Store build shows once (the harness
below). docs/first-run-walkthrough-plan.md has the rules ("The tour, sleeker,
for 0.7"); `iOSClient/TourPolicy.swift` is them, checked in `Tests/checks/tour`.

Every connection starts with the device's hello (its Sill version, build and
name, sent only to the Mac it connects to). A later Mac that needs a newer Sill
on the device answers with a notice instead of a stream: the connect screen
shows the Mac's words ("Update Sill on your iPad to keep using Mac mini. It
needs version 1.2 or later."), with "Update Sill in the App Store" under them,
and the device does not reconnect by itself. Today's Macs refuse no device.

The project is a plain Xcode project checked in by hand: its source files, an
asset catalog, two Info.plists (Info.plist, and Info-Debug.plist for Debug
with the test service type), the privacy manifest `PrivacyInfo.xcprivacy`, and
the package reference. Nothing else. A new source file needs its four
`project.pbxproj` entries added by hand.

## Permissions

- The first launch opens Settings on Permissions. Screen Recording and
  Accessibility are granted to **Sill**, not Terminal: what Terminal has for
  the `SillHost` command-line tool does not carry over. Screen Recording takes
  effect after a relaunch (macOS offers Quit & Reopen; the pane has Relaunch
  Sill); Accessibility works at once.
- System Settings › Privacy & Security keeps Accessibility under another name on
  macOS 27: Device Control and Data Access on 27.0 to 27.2, System & App
  Protection Override from 27.3, where an app is added with + and Override
  System Protections. The Accessibility list there is only for assistive apps.
  Sill's words follow the Mac's version (`AccessibilityPlace`); the link and the
  `tccutil` service are the same.
- Keep one copy, in /Applications, and launch it from Finder, `open` or the
  login item. Running `Sill.app/Contents/MacOS/Sill` from Terminal makes
  Terminal the responsible process, with Terminal's permissions.
- Grants survive rebuilds because every build is signed with the same
  identity. If they ever go stale (the switch is on in System Settings but Sill
  still can't capture or click): quit Sill, run `tccutil reset ScreenCapture
  me.saffer.sill.mac` and `tccutil reset Accessibility me.saffer.sill.mac`,
  then `defaults delete me.saffer.sill.mac askedScreenRecording` and
  `defaults delete me.saffer.sill.mac askedAccessibility`, open Sill again and
  use Allow… in Settings › Permissions. The `defaults` step matters: Sill
  shows each system alert only once and remembers that it did, so without it
  Allow… only opens System Settings, where the reset has removed Sill from both
  lists. (Adding /Applications/Sill.app to both lists with + works too.)
- Removable Volumes (Privacy & Security › Files & Folders) has its row too: the
  Apps list reads external drives when a device connects, and a files folder
  can be on one. Sill never asks for it; macOS asks the first time Sill reads
  such a drive, so until then the row says "Not asked yet" and Sill is not in
  Files & Folders. `tccutil reset SystemPolicyRemovableVolumes
  me.saffer.sill.mac` makes macOS ask again.
- Documents, Desktop and Downloads have a row for the Open key of a device's key
  row. macOS has no public way to say how that permission stands, so the row
  says how opening each went last time (`openKeyFolders` in Sill's settings);
  Allow… opens the folder on the Mac, which makes macOS ask. `tccutil reset
  SystemPolicyDocumentsFolder me.saffer.sill.mac` makes it ask again
  (`SystemPolicyDesktopFolder`, `SystemPolicyDownloadsFolder`).

## Settings from a device

A connected iPhone or iPad changes the same settings from its own Settings
panel (the gear, the last button of its bar; Frame Rate there is that device's own since 2026-12-27, and raises the Mac's only where
that would hold it): Quality, Resolution, Frame Rate,
Prioritize Encoding Speed, Virtual Display, Send Audio (a beta: The Mac's
sound, below) and Direct Wireless Connection, with exactly the Mac's choices.
Direct Wireless Connection widens who can reach the Mac, so only a device whose
key is on the Mac's list of paired devices changes it, and only at home: the
Mac refuses it, on or off, from away, from an unpaired device at a door that
lets any device in (Require pairing off) and at SillHost's plain door ("Settings
from iPad (iPad14,1) refused: direct wireless (only a paired device)"), and the
device's switch is disabled there ("Change this on Mac mini, or from a device
paired with it."; kind 16's `sessionPaired`). A device paired during its session
(Pair This iPad…) can change it from then on.
Sill.app saves a device's change like a menu click,
and its Settings window and menu show it; the change applies to every connected
device, and a streaming setting restarts the stream for a moment. A device away
from home sets the away quality instead (Remote access, below). To put one
setting back to its default, quit Sill, run `defaults delete
me.saffer.sill.mac <key>` (`bitrate`, `maxFPS`, `captureScale`, `awayBitrate`,
`awayCaptureScale`, `prioritizeSpeed`, `virtualDisplay`, `sendAudio` or
`directWireless`) and open Sill again.

## The Mac's sound (beta)

Send Audio is a beta (2026-10-20; docs/audio-plan.md's header says what ends
it), on by default in Sill.app since 2026-10-27 (`HostConfig.app`; the CLI's
`--audio` opts in): Sill.app's status menu ("Send Audio (Beta)") and
Settings › Streaming ("Send audio (beta)"), the CLI's `--audio`, whose line
says "(beta)", or a device's Settings panel, whose Send Audio switch has a
"Beta" tag: a device's change applies to every connected device and Sill.app
saves it, as Quality's (Noah, 2026-10-27; the log says "Settings from
‹device›: send audio off → on"). A Mac from the beta (2026-10-20 to 27)
refuses a device's change, and the device's switch goes back. It
sends the sound of what streams to every connected device that plays it: the
streamed window's app (every window of it: macOS captures sound per app), or
every app but Sill for the Desktop. The Mac keeps playing it too. It comes
from a second, audio-only ScreenCaptureKit stream, so rotating, Aa, a quality
change or the encoder's fallback never interrupt it, and it needs no
permission beyond Screen Recording. A window staged on Sill's virtual display
has its app's sound taken on that display (issue #365), so when that display
is made again (a frame rate change, a larger window) the sound starts again on
the new one, a short break. A capture that fails or ends by itself is tried
again by itself, 10 s after its start and then less often while it keeps
failing (20, 40, 80, then every 160 s), each try logged as "Audio: trying
Safari's sound again."; a pick, a rotation or Send Audio off and on tries at
once, once 10 s have passed. AAC-ELD at 128 kbps, 10 ms packets, as
kind 43 on the session's own connection, only to a device whose hello lists
the codec (a device from before 2026-09-27 is sent none); away from home the
sound's bytes count in remote pacing's backlog, which drops frames and never
the sound. The log says what the sound is of ("Audio: capturing Safari's sound
(every window of it).") and why it stops; the stats line gains `aud.in`,
`aud.out`, `aud.sent`, `aud.drop` and `aud.gap` while it runs. `defaults
delete me.saffer.sill.mac sendAudio` puts it back to off. docs/audio-plan.md
has the design.

On the device, the Settings panel's Mute switch (right under Send Audio, off by default, for every
Mac with sound, Send Audio on or off) mutes it on that device alone, remembered across launches
(`Sill.soundMuted`), and so does a tap on Sound in the key row, whose menu, on press and hold, has Send Audio
too (`SoundKey`; Sound Key in Settings › Bar and Keys › Keys takes the key away); the Mac sends it no
sound then, and stops capturing the sound once no connected device has heard it for 5 s. It plays mixed with the device's own
audio, on silent too, as a video app does, and never in the background but
in Picture in Picture.
Headphones taken out mute it and say so. The device keeps it a little behind
the picture, never ahead: the console's `audio:` lines (DEBUG) say how far each
second, and each jump with its size and cause. The simulator never opens an
output: its engine renders offline (manual rendering), and `-SillSoundVolume 0`
turns the player down besides, so a test makes no sound; in manual rendering
the console says where each click of a synthetic host's test tone was heard.

## A device's microphone on the Mac (beta)

An iPhone or iPad with **Share Microphone** on in its Sill settings sends what its microphone hears to the Mac,
where apps choose **Sill Microphone** as any microphone (docs/microphone-plan.md). Sill Microphone is an Audio
Server Plug-in (`Sources/SillMicrophone/`, C) that ships inside Sill.app at `Contents/Library/Audio/Sill
Microphone.driver`; macOS loads such plug-ins only from `/Library/Audio/Plug-Ins/HAL`, so it is installed once by a
person:

1. Sill for Mac › Settings › Streaming › **Use iPhone and iPad microphones (beta)** (off until turned on).
2. **Install Sill Microphone…**: macOS asks for an administrator's password in its own prompt. Sill copies the
   plug-in from itself into a folder only root can change, checks its signature, moves it into
   `/Library/Audio/Plug-Ins/HAL` and restarts the Mac's sound (every app's sound stops for a moment).
3. Settings › Permissions shows its row, "Installed", with Open Sound Settings…; Sound › Input lists Sill Microphone.

**Remove Sill Microphone…** in the same section removes it the same way. For Terminal instead (the same steps,
without the signature check):

```
sudo ditto "/Applications/Sill.app/Contents/Library/Audio/Sill Microphone.driver" "/Library/Audio/Plug-Ins/HAL/Sill Microphone.driver" && sudo killall coreaudiod
sudo rm -rf "/Library/Audio/Plug-Ins/HAL/Sill Microphone.driver" && sudo killall coreaudiod
```

Only Sill.app (bundle ID `me.saffer.sill.mac`) can feed it: the plug-in refuses any other process on its hidden
feed device, so the bare `SillMenuBar` binary and the CLI never take a device's microphone. A test host takes one
into a file instead (`SILL_TEST_MIC_SINK`, docs/BUILD-AND-RUN.md). The plug-in's C is checked against a stand-in
host by `Tests/checks/mic-plugin`, the setup's words and scripts by `Tests/checks/mic-setup`.

## Windows sized for a device

An app may refuse to make its window as small as the picture: Notes is at least
709 points wide, and an iPhone upright asks for 377×340. Fill the Picture (issue
#518, on conradwhitmore's #385; on by default) then asks it for the smallest size
of the picture's own shape that holds the size it insists on, 709×640, so the
window fills the picture instead of coming with black bars. The text is no
smaller for it: with the bars the picture was drawn at that scale too. It works
on the virtual display and, where the Mac's own screen has room for the size,
without it. A window that cannot grow (System Settings is 740 points wide on an
iPad's 1117) keeps its bars. An app that does not keep the size it is given is
left at the one it takes after two losses, until another window, a turn or
another text size. The switch is in Sill for Mac's Settings › Displays (`defaults
read me.saffer.sill.mac fillPicture`), in a device's Settings under Virtual
Display, for every device, and the CLI's `--no-fill-picture`. Sill.log: "Fill the
Picture: Notes is at least 709×340 pt for a picture of 377×340; asking for
709×640.", then a second "Moved …" line; `vd.filled` in the `[1s]` lines.

Without the virtual display (the command-line host's default; Sill.app's once
it is turned off), Aa (text size) on the device resizes the window
it streams on the Mac itself, through Accessibility, to the device's panel at
that scale (a window in full screen is not resized: "Window sizing: ‹app› —
‹title› is full screen; not resizing."). Aa starts at Off, its leftmost
detent, one step below 0.5× (issue #179): the device sends no scale, and no
window is resized until Aa is set. Off again puts the windows Sill sized back
to their own frames at once, as when they stop streaming, and the stream
restarts at the window's own size; the `[1s]` lines count it as `win.fitOff`.
Only the device whose own scale it was ends a fit that way: another device's
viewport without a scale ends nobody's. While a window streams on the virtual
display Aa has no Off (no scale is 1× there, so an untouched Aa reads 1×); with
Virtual Display on but the window streaming where it is (the virtual display
not available on that macOS, off for the session, or a staging that failed:
the Settings panel's note says which), Off is there, since no scale leaves the
window alone (`TextScale.offersOff`, from the running stream's
`onVirtualDisplay` while a window streams). Aa sizes a window,
never the Desktop: while the Desktop streams, or nothing for a second, no bar
has it (Hide Aa When It Can’t Be Used, on by default since 2026-12-27:
`AaButton`); with that off every bar dims it, its ruler does not open, and
VoiceOver hears "Available for a window." (`TextScale.selectable`; Noah,
2026-10-29). Sill for Mac 0.5.1 takes Off only as
a stop to the fitting: it never puts a window it sized back (that came with
issue #57, after 0.5.1), so the window keeps the size Sill gave it until it is
resized on the Mac. A Mac built from main since #57 and before this change puts
it back when it stops streaming.
`Sources/StreamProtocol/TextScale.swift` is the rule (the detents, Off, what
ends a fit, where Aa can be used), checked in `Tests/checks/protocol`.
The window goes back to its own frame when it stops streaming:
another window or the Desktop picked, the last device disconnecting (with
several connected, the first to leave changes nothing), the stream stopping
(the window closed, a stream that failed to start), and Sill quitting (Quit,
logout, a `kill` or hangup, and Ctrl-C of `SillHost`). Moved on the Mac
meanwhile, it gets its own size back where it is now, kept on its display;
resized on the Mac after Sill last sized it, or full screen, it is left as it
is (full screen, it keeps the size Sill gave it when it leaves full screen). A
resize on the Mac while it streams, from any edge or corner, is undone by the
next fit within about two seconds, so it does not count, and the window still
goes back to its old place; a move and a resize both made before that fit are
taken as the window's edges show them. A window that enters or leaves full
screen while it streams is off the window list for a second or two: it keeps
streaming through three of the catalog's looks, as a window on the virtual
display does, and goes back at the stop like any other (a pick, Disconnect or
Quit within that second can still leave it at the size Sill gave it). A busy
app that does not answer the size in time is still recorded ("… did not answer
the size in time; if it takes it later, it still goes back."). Turning the
virtual display on while such a window streams stages it with that frame as its
way home. Each window acted on gets one line in the log: "Restored Safari —
Apple Developer to (212,95,1280×800)", "…, its own size where it was moved",
"Left … at (…): it was resized on the Mac", "Left … as it is: it is full
screen", or "Could not restore …" (an app that does not answer Accessibility is
left where it is rather than wait out a second for each write). The frames are
kept in memory only: after a crash or `kill -9` the window stays at the size
Sill gave it. `Sources/SillHost/WindowRestore.swift` is the rule and the
sequences that fit a window and put it back (over `WindowRestore.Access`, which
`WindowSizer.AXWindows` answers through Accessibility), checked in
`Tests/checks/window-restore` against a stand-in Mac;
docs/restore-window-frames-plan.md has the reasons, and The restore probe
(below) checks it against a real window.

The host takes a device's viewport (kind 9, the panel's size and Aa's scale)
only within bounds: each side 1 to 16384 points, a text scale 0.25 to 4 or
none (`ViewportBounds` in `Sources/StreamProtocol/Viewport.swift`, checked in
`Tests/checks/viewport-bounds`). Any other, or a payload that does not decode,
is refused whole and the last viewport stands, with one line naming the device
("Viewport from iPad (iPad14,1) refused: width 1e+300 (1 to 16384 points)", at
most one a second per connection, so a device on two at once, as during a move,
can give two; `vp.refused` in the stats line counts every one). Every device
build sends a viewport within them, and a device holds what
it sends to them. Until 2026-10-29 a side of 1e300 points reached the fit
above, whose log line made an Int of it, which traps: one message from any
device a Mac admitted ended Sill and every device's session (security scan,
finding 4). A window on the virtual display is asked at most 65536 points a
side, the most a host takes (16384 points at 0.25), so every viewport is asked
for as before: the placement fits the window to the display, and a full-screen
window's crop keeps the panel's shape, which a hold at the display's own 4096
would lose for a panel larger than the display at Aa's smaller steps (an iPad's
Stage Manager window on a large display). A device's stats report is its own
numbers too: the host adds up the sound's late packets it reports for its
`client …` line without trapping, the sum stopping at Int.max
(`ClientStats.lateSince`; until 2026-10-29 two reports of Int.max within the
line's 1.5 s ended Sill, found in the review of finding 4).

The lights a held thumbnail shows (close, minimize, full screen; kind 15) press
the window's own buttons through Accessibility, on the host's main actor, each
element with a timeout: 1 s for Close's button, which is a new element every
time (it had the system's default of several seconds, so an app whose close
asks about unsaved changes, or one that hangs, held up input, picks and
settings for every device that long; issue #101). The log says what came of
each: "Window 104 close: done", "refused", or, after 1 s, "no answer in time
(the app is busy, or asking about unsaved changes); it may still act" (a
minimize or full screen with no answer says only that the app is busy, and
that the window may still minimize, or go in or out of full screen). "done"
means the app took the press, whatever it asks next: a close that asks about
unsaved changes in a sheet (a document's, as in TextEdit) most likely answers
at once and leaves the sheet on the Mac, while one that asks in an alert of its
own, or an app that hangs, gives "no answer in time".
`Scripts/menu-check/run.sh close` presses Close on the menus' test app's Slow
Close window (below).

A window in the Mac's own full screen, on a screen of the Mac's, streams as it
is, where it is (`FullScreenPick.way`; Noah, 2026-12-21, on trial): never taken
out of full screen, never moved, never sized. An app in full screen has a Space
of its own, so the window stays in the list while another Space shows, marked
(`WindowInfo.fullScreen`), and while it shows, so do the windows of the desktop
it covers; a pick, a touch or a light brings the window's Space to its display
first, which the log says: "Spaces: Keynote's window was in a Space no screen
showed; it shows after 707 ms (the window server brought it).", or that it did
not come in 2.5 s, when touches land nowhere, for another window is there. A
device then sees the window's part of its display, with its app's windows alone
(in full screen the toolbar is one of its own) and the menu bar while macOS
shows it: "Full screen: Keynote is in the Mac's full screen; it streams as it
is, from (0,0,1512×982)."; with another Space over it, the window alone, as it
last drew itself.

When that app brings another app's window forward, in full screen on the same
display, at most 4 s after a device's own tap, key or controller button, the
stream goes to that window (`FullScreenPick.Handover`; Noah, 2026-12-25), with
nothing raised by Sill: "Full screen: Slay the Spire 2 came forward in full
screen over Steam Helper, 1.5 s after Noah’s iPhone Duo's input; it streams
now.", then the lines of a pick. Otherwise the device stays on what it picked,
with one line that says why: "…, which streams on: no device sent a tap, a key
or a button." (or how long ago the last was, or that the switch is off). The
switch is "Follow apps in full screen" in Settings › Displays, on by default.
Moves, scrolls and a controller's sticks are no such input.

The toolbar's window is no thumbnail: "Catalog: leaving out
Google Chrome's window 8173, untitled, 1512×158 at 1512,0: the toolbar of its
window in full screen, not a window." `SillHost --print-windows` prints what the
list makes of this Mac's windows and Spaces, read only and without titles.

Full Screen among a held thumbnail's lights is on the display the device is
shown (`FullScreenWhere`; Noah, 2026-12-24). macOS makes a window full screen
on the display it is on, so while the Desktop shows (a screen's stop or the
Virtual Desktop), a window on another display is moved there first, as picking
it there moves it, and then made full screen; the Desktop streams on: "Full
screen: Mail's window, moved from (40,60,1300×800) to the Virtual Desktop for
iPad mini, is in full screen there." On the Virtual Desktop it goes back where
it was as that goes. One that does not go into full screen within 3 s (a sheet
up), or whose app has none, goes back where it was: "Full screen: Pages's window
stays where it was, not in full screen on DELL U2723QE for iPad mini (it did not
go into full screen)." and "Window 93 fullScreen: refused". On that display
already, in full screen already (Exit Full Screen), or while one window streams
by itself, the light is the window's own, where it is.
`Scripts/desktop-check/fullscreen.py OUT` runs it on a test host with
`SILL_TEST_VD_APPS`; `Tests/checks/full-screen-where` checks its rules.

## A sleeping display

While the Mac's display is asleep (the Mac idle, or locked) macOS draws nothing
new, so the stream is black (issue #134). The host tells macOS that someone is
using the Mac, as a key press on it does (`IOPMAssertionDeclareUserActivity`
with `kIOPMUserActiveLocal`, the declaration `caffeinate -u` makes), when a
person is at a device: when its session connects (every connection), and when
it opens an app or sends input (a touch, a key, text, a scroll, a pointer move,
a trackpad gesture, a menu item chosen, a window's buttons), at most once every
5 s. Never for what the device sends by itself: no pick counts (the device asks
for the Desktop on its own when a connection starts, when the Mac stopped the
Desktop it streamed and when the window it watched closed, and picks again what
it watched after a move; a person's pick is followed by their input), nor its
viewport, settings, menu fetches or clipboard, nor a pointer move within 2 s
after the host's own stream restart or new frame size (the device moves its own
pointer to the middle of a new frame by itself). A display that was asleep
powers on (a locked Mac wakes to its lock screen), and the stream shows it
again once it is on, as when someone wakes it at the Mac. Nothing is held: the
display sleeps again by the Mac's own setting (System Settings › Lock Screen),
counted from the last declaration, which can be up to 5 s before the device's
last input. So a device left connected and untouched lets the display sleep,
the picture goes black, and the device's next input wakes it again.

A tap on a black picture wakes the display without clicking (PR #228): a left
or right press whose spot is on a display that reads asleep (`CGDisplayIsAsleep`
of the display under it: the source's, the virtual display for a window staged
there) is held back, the pointer moves there instead, and the press declares
user activity at once, whatever the 5 s; its release is held back too, whenever
it comes, and the moves between them are plain moves, so nothing is clicked or
dragged where nobody can see. Each device's presses are its own. While the display keeps
reading asleep, presses are held back for 5 s from the first and then go on
(a display a press does not wake, or one whose picture is live while macOS
reads it asleep); a gap of 5 s between presses starts afresh. Keys, text and
scrolls go on as they are: ⌘, ⌥ or ⌃ pressed alone on a keyboard attached to
the device, a scroll, or a pointer move on the trackpad wakes the display too.
Shift alone does not: the device's text system takes it, and it reaches the Mac
only in what it shifts (`ForwardedKeys.goesAsKey`); nor do the key row's
modifiers, which only latch, sending nothing by themselves.
Every session the host admits counts: a paired device, any device at home with
Require pairing off, and with the CLI's plain home door (no `--pairing`) any
device on this Mac's networks or over Direct Wireless; a request to pair does
not. A connection the device opens by itself counts as a connect too (its
reconnect after a dropped connection, a move to the cable, to Wi-Fi or home
from away), and so does its own pointer move to a new frame's middle when it
reaches the Mac more than 2 s after the new stream's first parameter sets left
(a slow link): either can wake a sleeping display once with nobody at the
device. It wakes a display, never a Mac that is asleep, and cannot light a
closed laptop's display.

The log says "Woke the display for iPad (iPad14,1), which connected." (or
"…, which opened an app.", "…, which sent input.", "…, which pressed a window’s
button.", "…, which chose a menu item.", "…, which made a trackpad gesture.",
"…, which clicked while the display was asleep; the click was held back.")
when the main display read asleep just before a declaration and on 0.5 s after
it, once for one wake (two devices connecting together share it). Any other
declaration says "Declared activity for iPad (iPad14,1), which sent input." at
most once a minute, a woke line counting as that minute's, with ", but the
display read asleep 0.5 s later." when it did (a closed lid, a display slow to
wake). The stats line counts each declaration as `disp.wake` and each press
held back as `disp.heldPress`, and `pmset -g
assertions` lists it as `UserIsActive named: "Sill: a device is using this
Mac"` (its "Timeout will fire in" should count down from the display-sleep
setting, as WindowServer's does after a key press). A test host
(`--synthetic`, in the CLI and in the app alike) declares nothing and touches
no display: it counts `disp.wakeDry` instead, so a test client's connect and
input show what a real host would declare. TEST ONLY:
`SILL_TEST_DISPLAY_ASLEEP=<file>` makes a test host's display read asleep while
that file exists (only a `--synthetic` host takes it), so a test client's tap
shows the waking click: with `SILL_TEST_INPUT_LOG=1` and a scripted pointer
(`SILL_TEST_POINTER_PATH`, so input lands on the test pattern) the log has a
"pointer move" where the press was and no "left mouse up" for it.

TEST ONLY: `SILL_TEST_USER_ACTIVE=remote` declares the user as connected over
the network (`kIOPMUserActiveRemote`) instead of in front of the Mac. Every
real host takes it, Sill.app included, and says so in a "TEST:" line at start
(a test host ignores it with a line; `local` is the default). IOPMLib.h says
parts of the system are kept at different power levels by where the user is,
and sends network clients that need the framebuffer to it, so it may keep the
picture live with the panel dark (issue #133), or wake nothing: untried. To
try it, quit Sill, then `open --env SILL_TEST_USER_ACTIVE=remote
/Applications/Sill.app`; the next plain launch declares local again.
`Sources/SillHost/DisplayWake.swift` is the rule (`Tests/checks/display-wake`),
`DisplayActivity.swift` the call.

On the device (PR #230): while one of Sill's windows the person can see (its
scene in front) streams, the device's own auto-lock is held off
(`UIApplication.isIdleTimerDisabled`) until 10 minutes after the person last
used it: input they sent to the Mac, one of the stream screen's controls, the
start of a session they started (a tap on the Mac, Connect Remotely, a
pairing), or the moment the window came to the front. Nothing the device does
by itself counts: the automatic reconnect carries the start of the session it
reconnects, the Desktop it asks for again after the Mac stopped one starts no
session, and its pointer's move to a new frame's middle is not the person's
input, so a link or a Mac that keeps dropping never holds a device with nobody
at it awake. A picture being read or watched
does not lock under them, and a device left alone still locks by its own
Auto-Lock setting, 10 minutes later than it would have; its session then ends as
before, so no device left on a desk keeps the Mac streaming all night. The Mac's
display can sleep before that by its own setting (counted from the same input):
the device then shows black, lit, until a tap wakes it. `DeviceIdlePolicy`
(`iOSClient/DeviceIdlePolicy.swift`, `Tests/checks/device-idle`) is the rule;
`DeviceIdleTimer` (StreamScreen.swift) lists the open windows afresh at every
look (each window's `WindowSessionObserver` gives its session and its window,
both weak), so a window that closed counts for nothing and one window's stream
screen going away leaves another's hold alone. DEBUG: the console's `idle:`
lines; `-SillIdleLimit <s>` sets the limit for one run.

## Trackpad gestures

Three fingers on the device's glass, on the portrait trackpad or over the
stream, are the Mac's own trackpad gestures: swipe up for Mission Control, down
for App Exposé, left or right for the Space beside (the content follows the
fingers, as on a Mac), pinch for Apps (Launchpad before macOS 26) and spread for
Show Desktop. The device decides the gesture when one of the three fingers
lifts, from how far they travelled together since they came down (a pinch or a
spread led by the thumb is no swipe, however far the thumb goes), and sends only
its name (kind 28). From the moment three fingers are down, before any has
moved, a stroke clicks, drags and scrolls nothing, however slowly they came and
with a thumb resting on the glass too; three fingers that take longer than
0.15 s to come down decide nothing, and a thumb resting there is not one of
the three.
One- and two-finger strokes are what they always were. The Mac presses its own
keyboard shortcut for that action, as System Settings › Keyboard › Keyboard
Shortcuts has it at that moment (Mission Control, and Launchpad & Dock), so a
shortcut changed there is followed and one turned off does nothing. While a
window streams, a gesture shows the Desktop first, since none of these views is
in a window's picture; the opposite gesture closes what one opened (a swipe
down after Mission Control, a pinch after Show Desktop), until a click, a key or
text from a device, a window picked, an app launched or one of the Mac's menu
items chosen from one, or the last device leaving; a view closed with the Mac's
own keyboard comes back with the same gesture made twice more. Four fingers do
the same where iPadOS lets them through (Settings › Multitasking & Gestures); a
Magic Keyboard trackpad's own three- and four-finger gestures stay with iPadOS.
VoiceOver keeps three-finger gestures for itself, so with it on the rows of
Settings › This iPad do them instead (each row is an accessibility action, for
Voice Control and Switch Control too).

Sill's log names what each gesture did: "Gesture from iPad (iPad14,1): swipe up
→ Mission Control (shortcut 108: key 160, fn)", or "… pinch → nothing: no
shortcut for Show Apps is on in Keyboard Shortcuts", which says which shortcut
to turn on. A Mac from before them gets no gesture, and the device's group says
to update Sill on it. Should a gesture's shortcut leave its modifiers set on
the Mac (a tap after it would be a control-click), the log says "Gestures: after
a gesture's shortcut this Mac's modifier keys still read …" once. A synthetic
host (`SillHost --synthetic`) posts none: it
logs the shortcut it would post with "(not posted: a test host)", so
`python3 Scripts/sillclient.py PORT 8 none --gesture=swipeUp@3` tests the wire
without touching the Mac, and `SILL_TEST_HOTKEYS=108=off` (or `defaults`) gives
such a host a table of its own instead of this Mac's shortcuts.

## Touch Mode

A finger on the picture is the pointer where it touches: a tap clicks there, a
drag scrolls, a hold right-clicks or drags (Direct Touch). Touch Mode, in Settings ›
This iPad (This iPhone on a phone), the first of the rows about touch (issue
#178, contributed in #222; not on a Mac running the iPad app, which has no touch
screen, `TouchMode.offered`), offers Trackpad instead: the whole picture works as the Mac's trackpad,
the portrait trackpad's own surface laid over it (`TrackpadView`'s
`overPicture`). Drag to move the pointer, tap to click, tap with two fingers to
right-click, touch and hold then drag to drag, drag two fingers to scroll; three
fingers make the Mac's gestures as on the portrait trackpad. This device's own
arrow shows in every layout, full screen included, and the tour's picture card
says what the trackpad does. In the layouts that already have a trackpad below
the picture, the picture is a second one. A pinch does not zoom the picture in
Trackpad mode (the zoom goes back to the whole picture when the mode changes);
the Apple Pencil, and a trackpad or mouse connected to an iPad, still click,
drag, hover and scroll where they point, as in Direct Touch
(`TouchMode.taker`). It is Direct Touch unless Trackpad is chosen
(`Sill.touchMode`), the device's own, never sent to the Mac: nothing goes out
that the portrait trackpad does not already send, so it works with every Sill
for Mac. `iOSClient/PointerPresence.swift`'s `TouchMode` is the rule, checked in
`Tests/checks/pointer-presence`, and `Tests/touchrig` (`RIG_ONLY=pad`) drives
the pad over the picture with full screen's swipe in listening.

With a Mac that offers it (macOS 27.3, Native Touch on in Sill for Mac's Settings ›
Streaming), Touch Mode has a third choice, Native Touch, marked Experimental wherever
it is met: the fingers go to a touchscreen the Mac makes, and its apps decide what
they do. One badge stands after the title "Touch Mode", by the mode that is chosen, with
every Mac (`TouchMode.badge`, `TouchModeBadge`): Recommended in green in Direct Touch,
Experimental in amber in Native Touch, none in Trackpad. It keeps the room of the widest,
so the choices stay where they are as one is picked, and where title, badge and choices
do not fit on one line the choices go under the title. A tap on the badge says why
(`TouchMode.why`): a small card by it with an X (`BadgeCard`, `SettingsPane.Layout.note`),
wherever the row is; Experimental's words are the ones under the row, and one more
sentence. On the Mac, Experimental stands
after the name on both of Native Touch's rows (`NativeTouchName`). macOS can begin a window drag by itself
after a tap at a window's top and then takes every touch away until a mouse button
goes down outside that app, so a line under both switches says the way out
(docs/steps/2026-12-26-native-touch-stops.md).

Hold, Then Drag and Follow the Pointer are Direct Touch's
(`TouchMode.directTouchRowsAct`): in Trackpad mode the pad over the picture takes
every finger, with a trackpad's own touch and hold, then drag, and no pinch
reaches the picture, so neither switch has anything to do there. Settings dims
both while Trackpad is chosen, each keeping its value and its footnote saying
why. The pad over the picture carries what the key row latched and locked as the
picture's input view does: upright, while the row shows them; on the device's
side, nothing (`ModifierLock.carried`).

## Reverse Scrolling

A finger dragged over the picture scrolls the Mac's content the way it moves,
as on the iPad itself, and so do two fingers on the portrait trackpad, as a
Mac's trackpad does with Natural Scrolling on. Reverse Scrolling, in the
Settings panel's This iPad group (This iPhone on a phone; issue #143), turns
both around, the coast after a flick too: a drag down then moves the content
up. It is off unless turned on (`Sill.reverseScroll`), the device's own, never
sent to the Mac, so it works with every Sill for Mac (a scroll it turned around
says so, `reversed`, so that a swipe across a message in Mail still goes the way
the fingers go, #334). A trackpad or mouse
connected to the iPad (below) is left alone: its scroll events come already
turned the way iPadOS's own Natural Scrolling setting says (with the
trackpad's and the mouse's settings, under Settings › General), and turning
them again would undo it; the switch's footnote says so on an iPad. Each
scroll reads the switch as it begins and keeps that direction to the end of
its coast. `Sources/StreamProtocol/ScrollDirection.swift` is the rule, checked
in `Tests/checks/protocol`.

## Holding a window's thumbnail

Touch and hold a window's thumbnail in the bar and its lights show beside it
(close, minimize, full screen), as a held Home Screen icon offers its menu;
keep holding and drag to move the thumbnail to another place in the bar. How
long the hold is, Hold to Show Window Controls in the Settings panel's This
iPad group (This iPhone on a phone; issue #113), goes from 0.2 to 2 s in tenths
of a second with the stepper's − and +, and is 0.5 s unless changed, as iOS's
own long press is (it was a fixed 1.5 s). It is the device's own
(`Sill.thumbnailHold`, a Double in seconds), never sent to the Mac, so it works
with every Sill for Mac. Every bar's thumbnails (sideways, an iPad's window bar
upright, a phone's row 2) take a change at once, the drag's start with it; the
drag's own rules (12 pt before the hold is a scroll of the strip, 8 pt after
it lifts the thumbnail) and the picture's long press (a right click, or with
Hold, Then Drag on a right click or a drag, 0.45 s) do not change. VoiceOver reads the row as "Hold to show window controls, 0.5
seconds", adjustable: a swipe up or down is a tenth.
`iOSClient/ThumbnailHold.swift` is the rule, checked in
`Tests/checks/thumbnail-hold`.

## Holding on the picture

A finger held on the picture for 0.45 s is the Mac's right button or its left
while Hold, Then Drag is on, as it is unless turned off, in the Settings panel's
This iPad group (This iPhone on a phone; issue #178, PR #292 by addhumal).
Lifted where it was pressed (within 8 pt), it right-clicks there, at the lift;
moved on past 8 pt, it presses the left button where it was pressed and drags to
where it lifts, so a window, a slider or a selection moves under the finger. A
tap still clicks and a finger that moves before the hold still scrolls; a
three-finger stroke or a cancel mid-drag lets the button up and clicks nothing.
With the switch off, the hold right-clicks there at once, as before #292, and
the finger's moves and lift send nothing. The switch is on unless turned off
(`Sill.holdThenDrag`, `TouchHold.defaultOn`): Noah's decision of 2026-11-20,
once he had tried it ("hold and drag works as expect it, make it on by
default"), over the rule that new behaviour is off unless turned on, so an
update from 0.6 moves the right click from the hold to the lift until the switch
is turned off. It is the device's own, never sent to the Mac, read as each hold
begins, and the tour's picture card says the drag while it is on. No wire
change: the drag is the left button's down, moves and up, as the Pencil's, which
every Sill for Mac takes. `iOSClient/TouchHold.swift` is the rule, the switch
with it, checked in `Tests/checks/touch-hold`; `RIG_ONLY=hold
Tests/touchrig/run.sh NAME` drives the real overlay with synthesized touches
(`RIG_HOLD=off`, the switch off: the right click at the hold, as before).

## Pinch zoom

Two fingers on the picture zoom it as a photo zooms in Photos (issue #65): spread
them and the picture grows about the point between them, up to 5×, and moves
with them, the point under the fingers staying under them. On a zoomed picture
any two fingers move it and pinch it, and one finger is still the Mac's (a tap
clicks, a hold right-clicks or, with Hold, Then Drag on, drags, a drag scrolls), landing on what shows under it, as
the Pencil, a hover and the iPad's own pointer do. On the whole picture two
fingers scroll the Mac as before, unless they pinch first (their spacing changes
12 pt, and more than the point between them moves). A slight pinch out leaves
the picture zoomed; only a pinch all the way out gives back the whole picture (a
lift within 2 % of it counts). Three fingers are the Mac's gestures (above), and
a zoom they interrupt is undone. The zoom is the device's alone: nothing is sent,
the Mac's window and the viewport stay as they are, and the Mac's pointer is not
involved (no zoom about it, no view following it). The pointer the device draws,
the Mac's or the portrait trackpad's, keeps its size at the zoomed place. A turn,
the other layout, Split View or a fold keeps the zoom on the same point of the
picture; another window or the Desktop gives the whole picture again.
`iOSClient/StreamZoom.swift` is the rule, checked in `Tests/checks/stream-zoom`.

Follow the Pointer, in Settings › This iPad (This iPhone on a phone), after
Reverse Scrolling (PR #327 by wedi-dev, for issue #311), is off unless turned on
(`Sill.followPointer`, `StreamZoom.FollowPointer`), the device's own, never sent
to the Mac. On, while the picture is zoomed, the portrait trackpad's pointer
moves it: a pointer within 44 pt of the pane's edge (a quarter of a small pane)
moves the picture just far enough to bring it back inside, stopping at the
picture's own edges, and the pad's travel is divided by the zoom, so the pointer
moves as far on screen at 5× as at 1× (a held button's drag too; the pad's
two-finger scroll is the same either way). Off, both are as before: the picture
moves only under two fingers, and the pad moves the pointer as far across the
frame at any zoom. Nothing else moves the picture by itself: a finger on it, the
Pencil, the iPad's own pointer and the Mac's pointer (kind 26) never do. The
portrait stream screen gives every trackpad on it the picture's zoom and follow
(`TrackpadFollow`, in the environment), which `TrackpadSurface.moveCursor` reads
at each move and follows only with the switch on: the upright pad, and Trackpad
mode's pad over the picture, which has nothing to follow (no pinch reaches the
picture there), so Trackpad mode dims the switch.

## Picture in Picture

Settings › This iPad (This iPhone) › Picture in Picture (issue #291, off by
default: `PictureInPicturePolicy.defaultOn`): with it on, while a window or the
Desktop streams and its picture shows, leaving Sill (home, another app) lets iOS
take the picture into its Picture in Picture window, where it keeps playing,
with the Mac's sound when Send Audio is on and Mute is off. Sill never starts it
itself: iOS does, through the automatic start, and only while the person's own
Start PiP Automatically setting is on (an iPhone's Settings › General ›
Picture in Picture; iPadOS 26 moved the iPad's); App Review rejects an app
that starts it on its way to the background. The window
shows the video layer alone: no pointer, no covers' words, the whole picture
whatever the zoom; a locked Mac's lock screen, or black for another user's. Its
pause freezes the picture and the sound while the Mac keeps sending (the device
drops the frames before decoding), so play is live at once (a keyframe asked
for, kind 44); ten minutes paused stops it. The session's end (a goodbye, a loss
no move carries, Disconnect), Sill's window in front again (the window's return
button, or opening Sill) and the device's lock (with a passcode, iOS says so
about ten seconds after) stop it; a move to the cable, to Wi-Fi or home keeps
it. While it plays the picture counts as watched (an interrupted picture is
asked for again), the sound as heard, and the automatic reconnect and the
browsers as in the foreground; nothing reaches the Mac from it (iOS sends a
background app no touch or key, and the device's own pointer move waits). The
viewport and the frame rate stay as they were: no restart on the Mac. With
several Sill windows the one used last offers it. The app has the audio
background mode for it (UIBackgroundModes `audio`, both Info.plists); the sound
still never plays in the background otherwise. The audio session stays
`.playback` mixing with other audio, held active on a device while a picture is
offered or shows, so another app's music never stops.
`iOSClient/PictureInPicturePolicy.swift` is the rule, checked in
`Tests/checks/picture-in-picture`; `iOSClient/PictureInPicture.swift` carries it
out (AVKit's controller, its delegates, `PictureInPictureHub`).
docs/picture-in-picture-plan.md has the plan, what Apple documents and does not,
the open questions and the device tests. Its console lines (DEBUG) start with
`pip:`.

## A pinch and a turn for the Mac

Settings › This iPad (This iPhone) › Pinch (issue #260, PR #261 by mrandika, and
its review of 2026-11-18): Zoom Picture, the default, is the pinch zoom above,
and nothing goes to the Mac. Zoom on ‹Mac› sends a pinch to the Mac as its own
trackpad's magnify gesture, so Maps, Safari or Preview zoom their own content:
fingers on the picture at the point where they landed (the Mac's pointer goes
there first, as apps zoom about it), two fingers on the on-screen trackpad and
a trackpad connected to an iPad where the pointer is. Rotate on ‹Mac›, a switch
under it, off unless turned on, sends two fingers turning as the Mac's rotate
gesture too (Preview, Photos, Maps). Both are the device's own, never sent.
Under Zoom on ‹Mac› the picture never zooms; a zoom made before is undone as the
choice changes. Who a stroke of fingers belongs to is the pinch zoom's one rule:
two fingers scroll unless they pinch (or, with the turn on, turn) first, and a
stroke is the Mac's scroll or its pinch, never both. A connected trackpad's pinch
and turn are iPadOS's transform events, which carry no touch, so its clicks and
the Apple Pencil are never held back by them.

The Mac gets `InputEvent.magnify` and `InputEvent.rotate` (kind 8) only when its
window list says `pinch` 1 or more; a Mac before it shows the row dimmed, the
picture zooming there whatever is stored, with "Update Sill on ‹Mac› to send
pinches to its apps." On the Mac each is the window server's gesture event (type
29; subtype 8 with the magnification in field 113, subtype 5 with the degrees in
field 114; the phase in field 132), private numbers that AppKit reads: the
magnify's were tried on macOS 27.2 by the PR's author, the rotate's wait for a
device test. A gesture left open (a device that dropped off) ends after a
second, and at the host's end.

`iOSClient/PinchRouting.swift` (who a pinch belongs to, the switches, the rows'
words, `MacPinchSent`) is checked in `Tests/checks/pinch-routing`; the stroke's
rule for the Mac (`StreamZoom.Stroke.Target.mac`) in `Tests/checks/stream-zoom`;
the Mac's side, `Sources/SillHost/PinchGestures.swift`, in
`Tests/checks/pinch-gestures`. `-Sill.pinchZoomsMac 1` and `-Sill.rotateOnMac 1`
set the switches for one run, `-SillSettingsScroll pinch` opens the panel at
them, and a synthetic host's input log (`SILL_TEST_INPUT_LOG=1`) prints each
gesture event it would post: `Test input: magnify 0.05 (phase 2) at 756,474`.

## Recording the stream

Settings › This iPad (This iPhone) › Start Recording (issue #284, built on #303; docs/recording-plan.md): Settings
closes, 3, 2, 1 counts over the picture, and a red light shows the movie's time and size ("0:42 · 126 MB", "· 4
min left" when space is low). The movie is the stream as it came, never re-encoded (the Mac's HEVC frames, its
sound decoded on the device and written as AAC when Send Audio and Record Sound are on), in Files › On My iPad ›
Sill › Sill Recordings: a new movie for each picture size, "Sill 2026-11-18 at 14.03.12.mov", " (2)" and so on.
It stops at Stop (pinned at the top of Settings while it records), when the session ends, when Sill or its window
leaves the screen (Picture in Picture too), at the device's lock, when space falls under 1 GB, or when the writer
fails; the note after it says where the movie went. The Mac's menu and Sill.log say that a device records
(`ClientStats.recording`, `RecordingNotice`). `iOSClient/RecordingPolicy.swift`, `RecordingClock.swift` (with
`RecordingTimeline`) and `RecordedSound.swift` are the rules, checked in `Tests/checks/recording`;
`StreamRecorder.swift` carries them out and `StreamClient+Recording.swift` runs a recording; `SillDocuments.swift`
is the one owner of Documents. Its console lines (DEBUG) start with `recording:`.

`Scripts/recording-check/run.sh` is the recording rig: after `swift build -c release`, the app's own
StreamRecorder records a synthetic test host's stream on 127.0.0.1 (no encoder of the Mac's: the host's software
encoder, and the recorder writes the frames as they came) in ten cases of under a minute each (the test tone's
clicks within 5 ms, a still window lasting to the stop, a new size making a second movie, a Mac that skips the
keyframe asks, a killed device's movie still opening, the space rule stopping it, a locked Mac's placeholder in a
movie of its own), and `moviecheck` reads every movie with AVFoundation. The harness's recording arguments
(`-SillRecording`, `-SillRecordingNote`, `-SillRecordingSpace`, `-SillRecordFor`) are in docs/BUILD-AND-RUN.md,
and `Scripts/harness-photos/recording.cases` photographs them.

## A hardware keyboard and trackpad on the device

With a keyboard attached to the iPhone or iPad (a Magic Keyboard, a Smart
Keyboard, a Bluetooth keyboard: whatever GameController counts as one), what is
typed goes to the Mac as soon as the picture shows, without the Keyboard
button: the stream's input view takes the keyboard by itself at a session's
start, after a rotation or a reconnect, and again when the Settings panel, Pair
This iPad…, the first-run tour, the Apps list or the Menus pull-down closes.
While one of those is open its own keys win: Esc closes Settings, skips the tour
or cancels pairing, and nothing reaches the Mac. Each Sill window is its own:
Settings open in one window leaves Esc to the stream in another, and Esc closes
only the panel of the window it was pressed in. When the keyboard goes, the
input view lets go. It draws nothing meanwhile (an empty input view, no
shortcuts bar), so no on-screen keyboard comes up over the stream even where
iPadOS and GameController disagree about the keyboard. The Keyboard button
keeps its meaning for the software keyboard: it lights only when you asked for
it; with a keyboard attached, pressing it brings back iPadOS's own keyboard
views (its small bar, from which the on-screen keyboard can be shown), and
pressing it again takes them down while keys still reach the Mac. That
automatic hold is not yours, so the first-run tour still shows to someone with
a keyboard. `iOSClient/HardwareKeyboardPolicy.swift` is the rule, checked in
`Tests/checks/hardware-keyboard`; docs/hardware-keyboard-plan.md has the rest.

The iPad app on a Mac with Apple silicon (#129) counts as having a keyboard
attached from its launch (`HardwareKeyboardPolicy.isAttached`), so the stream
takes the keyboard there as it does on an iPad with one. There the input view
also claims ⌘W, ⌘C, ⌘V, ⌘X, ⌘Z, ⌘A and the other shortcuts of
`ForwardedKeys.shortcutCommandKeys` (each with ⇧, ⌃ and ⌥, never ⌘Q) with key
commands, in case the Mac's own menu bar takes them before `pressesBegan`: a
key command names a character, so the shortcut goes to the Mac as the key a US
keyboard types that character with, and on a layout that types it with another
key (AZERTY, QWERTZ) the Mac reads another shortcut. Which takes each shortcut
on a Mac (the key commands, the menu bar or `pressesBegan`) is for a Debug build
there to show: the `hwkey:` lines, with the key commands and without them
(`-SillMacKeyCommands 0`, or the switch below); docs/steps/2026-11-18-pr263-ready.md
has what to try. The key commands are behind a switch of their own, Send ⌘
Shortcuts to ‹Mac› (Settings › This iPad › Keys, shown on a Mac alone; on
unless turned off, `MacKeyCommands`, `-Sill.macKeyCommands 0` for one run),
read at each ask, so turning it off gives the shortcuts back to whatever takes
them first on that Mac; its footnote says the layout it is made for.

Esc reaches the Mac from `pressesBegan`, as every other key, and also through key
commands for Esc with each combination of ⌃, ⌥, ⇧ and ⌘ that ask for priority
over iPadOS's text and focus systems, since an iPad has been seen keeping a
hardware Escape from `pressesBegan` (#67). One key press goes out once,
whichever channel brings it (`ForwardedKeys`). Debug builds print a line for
every hardware key the input view sees and how it came, `hwkey: usage 41 down
via keyCommand (shift): to the Mac`, and `-SillKeyProbe 1` adds GameController's
own view of each key. Control-[ reaches the Mac as Control plus the [ key,
which iTerm2, zsh's vi mode and Zed's vim mode take as Escape. Return and Tab
with Shift held reach the Mac as keys carrying it, so Shift-Return starts a new
line in a chat box that sends on Return, and Shift-Tab moves focus back
(`ForwardedKeys.shiftedKeyUsages`); alone they go through iPadOS's text system,
as every typed character does. The key row's shift, latched, does the same for
the on-screen keyboard's return and tab.

The key row's ctrl, opt, cmd and shift latch for the next key, character or
click, and the use spends them. With Hold to Lock Modifiers on (Settings ›
This iPad › Keys; off unless turned on, `-Sill.holdToLockModifiers 1` for one
run), a finger held on one for a second (`ModifierLock.holdSeconds`, #268)
locks it instead: it stays on through every use until its cap is tapped again,
so ⌘ locked and Z typed three times is three undos. A small lock marks the cap;
where a long press shows a cap large (the accessibility text sizes) the lock is
the "Lock until released" accessibility action instead. Each cap's hold is its
own (`ModifierHold`), so ⌘ held while another finger taps ⇧ still locks.
`latched` is still what every sender reads; `locked` (StreamScreen keeps both,
so a turn of the device drops neither) is the part of it a use leaves, and a
spent latch goes back to it. Only while a key row is on screen to show them do
they ride anything (`ModifierLock.carried`): on the device's side, in full
screen and under the laptop pose's Keyboard toggle nothing typed or clicked
carries them (before, ⌘ locked upright and "quit" typed sideways went out as
⌘Q), and upright again the row shows them as they were. Turning the switch off
lets every lock go. Nothing is held down on the Mac meanwhile, since a modifier
goes out around the key or click that uses it, so a lock left on when the
stream ends leaves nothing set there.

A key held down repeats on the Mac as a key of the Mac's own keyboard does
(#162). Sill for Mac repeats it: an event it posts never repeats by itself (the
HID system repeats only the keyboards it reads), so a held arrow, Forward Delete
or ⌘Z used to reach the Mac once. After the Mac's own Delay Until Repeat, at its
Key Repeat Rate (System Settings › Keyboard: NSEvent's `keyRepeatDelay` and
`keyRepeatInterval`, read at each key's down, 0.5 s and 1/30 s on the Mac this
was built on), each repeat is the key's down again with the autorepeat flag
(what an app sees as `isARepeat`) and the modifiers in force at that moment: ⌥
let go while ← stays down turns word jumps into single steps, ⇧ pressed while
→ repeats starts a selection. Every key repeats but the modifiers, Caps Lock, fn
and the media keys, one key at a time, the last pressed. The repeat stops at the
key's up, at another key's down or typed text, at a trackpad gesture's shortcut,
when the device leaves or Sill quits, and when input has nowhere to land
(nothing streams, or a switch dropped what was held); it waits while input is
held for an app's activation, and it waits while the device is quiet: half a
second without a word from it (a device pings four times a second) stops the
repeats until it is heard again, and they start over after the delay, since a
stalled network can hold a key's up back for seconds before the Mac gives the
device up. A key's first repeat also waits for a word from the device heard no
earlier than 0.3 s before it is due (`KeyRepeat.firstWord`): the link keeps the
device's messages in order, so a word heard then says the key was still down,
and a key only tapped (a letter typed, a Delete) whose up a stall holds back is
never repeated, which a ping sent during the tap, before its up, would otherwise
have allowed for half a second. A key held down has its word in time, its device
pinging every quarter of a second; a late ping makes the first repeat wait for
it. Which keys get it: those a device sends to the Mac as keys, a
hardware keyboard's arrows, Esc, Forward Delete, Home, End, Page Up and Down,
the F-keys and any key with ⌘, ⌃ or ⌥ held (⌘Z, ⌥⌫, ⌥←), its letters, digits,
punctuation, Space, Delete, Return and Tab whenever the Mac types them (below),
and the portrait key row's esc, tab and arrows, which stay down while a finger is on them (down at the
touch, up at the release; what is latched goes down with the key and is spent at
the touch; `HeldCap`), but for a phone's esc and tab at the accessibility text
sizes, whose long press shows the cap large and stays a tap. In a row that slides
the scroll view keeps a touch back until it knows it is no slide, so a quick tap
is told as its action first and its press after it: the action sends the whole
press, and the press told late sends nothing (`HeldCap.latePress`). An Esc that reaches
the Mac through its key command (an iPad that keeps it from `pressesBegan`)
repeats as iPadOS repeats a key command. What iPadOS's text system types reaches
the Mac as typed text, never as a key held down, so the Mac never repeats it:
iPadOS types a held letter once (then its press and hold shows the letter's
accents, or nothing), and repeats Delete and Space itself at its own timing,
each repeat a separate press on the Mac. That is the on-screen keyboard's
typing, and a hardware keyboard's characters while iPadOS types them. The repeat
needs no wire change: every device gets it from a Mac with this build, a hardware
keyboard's letters from a device with this build too.
`Sources/SillHost/KeyRepeat.swift` is the rule, checked in `Tests/checks/key-repeat`;
the key row's caps are `HeldCap` in `iOSClient/KeyChords.swift`, checked in
`Tests/checks/key-strokes`. A host that posts counts `in.keyRepeat` in its `[1s]`
lines; a `--synthetic` one with `SILL_TEST_INPUT_LOG=1` prints each repeat
(`Test input: key 123 repeat (none)`) and when they start (`Test input: key 123
repeats after 0.50 s, every 0.033 s`).

Who types a hardware keyboard's characters (`KeyTyping`, decided as each key
goes down): with a Sill for Mac that repeats held keys (its window lists say
`keyRepeat` 1), the keyboard selected on the device in the Latin alphabet
(English, French, German, Spanish…), nothing composed and no modifier latched on
the key row, the Mac does. Its letters, digits, punctuation, Space, Delete,
Return, Tab and Shift then go to the Mac as keys, as from a keyboard plugged
into it, so the Mac repeats a held one at its own Delay Until Repeat and Key
Repeat Rate, its own keyboard layout and dead keys make the characters (⌥E, then
E, is é on the Mac's ABC or U.S. layout), Shift held is the Mac's (a held
letter's repeats follow it; a click with it held is a shift-click), and iPadOS's
text system never sees them. Before, it typed a held letter once and then showed
its accents (E's è é ê…, in a popover over the picture that stays after the
release) or nothing, never a repeat, and it repeated Delete and Space itself at
its own timing, each repeat a separate press on the Mac (Noah's iPad mini, with
a Bluetooth keyboard and with the Mac's own through Universal Control,
2026-10-29; in the iPad simulator with `Tests/keyrig`: one `insertText` for P
held 2.3 s, the popover for E, and 20 separate Deletes and Spaces in 2.3 s, the
first after about 0.4 s and then one every 0.105 s). With a Sill for Mac from
before key repeat nothing changes: iPadOS's text system types them as it always
did (sent as keys, such a Mac would type each once, where iPadOS repeats Delete
and Space itself).

A known limit: the device's own hardware keyboard layout (Settings › General ›
Keyboard › Hardware Keyboard) and its Key Repeat setting no longer apply to
those keys. The Mac's input source does, as for its own keyboard: a French
AZERTY keyboard types AZERTY only while the Mac's input source is French, and
the same keys with the Mac on ABC type QWERTY's letters. So does the Mac's own
press and hold: each repeat carries the autorepeat flag, so in an app that uses
macOS's press and hold (TextEdit, Notes, and VS Code until it is turned off for
it; `ApplePressAndHoldEnabled`, on by default) a held letter shows the Mac's
accent menu or types once, and in one that repeats (Terminal, iTerm2, or any app
with it off: `defaults write -g ApplePressAndHoldEnabled -bool false`) it
repeats. Caps Lock's state is the device's, and a letter typed while it is on
reaches the Mac with Shift, so it is a capital whatever the Mac makes of a posted
caps lock flag; what else Caps Lock does is a choice ("Other languages", below).
Every key goes out as a keyboard's own event would: with fn and the keypad's flag
on the arrows and fn on the function keys, which the Mac's own shortcuts look for
(Control-Left, F11), and with which key of a pair is down (`KeyEventFlags`).

iPadOS and iOS keep Command-Space, Command-Tab and a few more for themselves and
tell no app of them, so with a keyboard attached Settings › Keys has Use Option as
⌘: an Option key that is ⌘ on the Mac (`HardwareKeyMap`; issue #549).

A keyboard in another script (Russian, Greek, Hebrew, Arabic, Thai, the Indic
scripts…) and an input method's keyboard (Chinese, Cantonese, Japanese, Korean,
Vietnamese, Hawaiian, the transliteration keyboards) keep iPadOS's typing: what
it types reaches the Mac as typed text, which the Mac never repeats (a held
letter types once there, and iPadOS repeats Delete and Space itself), since an
input method has to see its first letter, and another script's keyboard says
which characters are meant, which the Mac's layout would not give. Vietnamese
and Hawaiian are the Latin alphabet's two keyboards whose input methods compose
(their input managers say so in the iOS 27.0 simulator runtime's TextInput
bundles: `KeyTyping.composingLatin`); every other one is in another script.
Latin keyboards that compose a letter with its accents (Czech, Slovak, Faroese,
Navajo, Guarani…) are the Mac's like any Latin keyboard: a hardware keyboard's
dead keys make those, and the Mac's input source has its own. To type
another script with the Mac's repeats, select a keyboard in the Latin alphabet
on the device and that script's input source on the Mac. While a modifier is
latched on the key row a hardware key goes through iPadOS's text system as
before, so the latched shortcut is made. The keypad and the two extra keys of
ISO keyboards (Non-US `\` and Non-US #) also stay iPadOS's whoever types: no Sill
for Mac before 2026-11-29 has the last two as keys. With ⌥ (a Spanish keyboard's
backslash is ⌥ with the key left of 1, Non-US `\` on Apple's ISO keyboards) they go
to the Mac as keys only when its window list says `keyRepeat` 2 or more, so its own
layout types them; to a Mac before, iPadOS types them (`ISOKeys`,
`ForwardedKeys.isoTyped`); with ⌘ or ⌃ they are shortcuts, keys to every Mac. With no keyboard selected (iPadOS
gives none), the Mac types only if every keyboard set up would have it type.
Debug builds say which way each key went and why:
`hwkey: usage 19 down via pressesBegan (none): to the Mac; the Mac types: en-US`,
`…: the text system's; iPadOS types: zh-Hant` (or
`…: the Mac repeats no key (a Sill for Mac before key repeat)`), and
`textinput: the keyboard is now ru-RU; a hardware keyboard's characters: iPadOS types: ru-RU`
at each switch.
`KeyTyping` is in `iOSClient/TextComposition.swift`, checked in
`Tests/checks/text-composition`; the keys it covers are
`ForwardedKeys.characterUsages` in `iOSClient/KeyChords.swift`, checked in
`Tests/checks/key-strokes`.

Over the picture, two fingers on a Magic Keyboard's trackpad (or a Magic
Trackpad or Magic Mouse) scroll the window under the pointer as a finger does,
with the same coast after a flick, and a mouse's wheel scrolls it in plain
steps. Clicks and drags with the trackpad were already the pointer's. Over the
portrait layout's on-screen trackpad a hardware trackpad's scroll does nothing.

On a device so far: the iPad mini with the Mac's keyboard and trackpad reaching
it through Universal Control (2026-10-15, the plan's Results): the automatic
hold, letters, Esc (through `pressesBegan`), ⌘W and two-finger scrolling all
reached the Mac, and Esc closed Settings without reaching it. A Magic Keyboard
itself, and which channel brings its Esc, are still untested.

## Other languages and dictation

The stream's input view is a text input (`UITextInput`, issue #138), so typing in
a language whose input method composes its text, and dictation, reach the Mac.
(A hardware keyboard's keys with a keyboard in the Latin alphabet selected go to
the Mac as keys instead, typed by the Mac's own layout and repeated when held: the
hardware keyboard section above. Every input method's keyboard, and every other
script's, types through iPadOS as described here.)
An input method (Chinese Zhuyin or Pinyin, Japanese, Korean and the like)
composes on the device: what it is composing shows at the top middle of the
picture, its candidates show where iPadOS puts them (on the on-screen keyboard,
or with a hardware keyboard beside the composition), and only the text chosen
goes to the Mac, typed as any text is. While it composes, every key is the input
method's (the arrows move through its candidates, Return chooses, Esc does what
that input method does with it, and a shortcut such as Command-S goes to it too,
not to the Mac), so nothing of it reaches the Mac until it is chosen. What is
still composed when the input view stops taking the keyboard (Settings, the Apps
list or the tour opens, the device turns) goes to the Mac as it stands, as a
text field on the device keeps it, and so does what is still
composed when a click, a key or a pick is about to move the Mac's caret (a tap on
the picture, say, though not one on the black bars beside it, which clicks
nothing and sends nothing): it goes first, where the caret was, as a tap elsewhere
in a text field keeps a composition. Dictation types what is said, and the
corrections it makes a moment later go to the Mac as backspaces back to the first
change, then the rest typed again. Korean builds each syllable in the text
itself, not in a composition: as each letter comes, its keyboard selects the
syllable it is building, deletes it and types it again. The input view keeps
what the text system selects of what was typed for its next edit, as a text
field does (text typed over the selection, a backspace, or a composition that
starts over it replaces it), so at each letter the Mac gets backspaces over the
syllables being rebuilt and those syllables again, and 한글 arrives once.

The input view follows the keyboards and
dictation languages set up in the device's Settings › General › Keyboard
(Keyboards, and Dictation Languages under Dictation). With keyboards in two
languages or more there, Control-Space switches between them on the device, as
in any text field there and as on a Mac with several input sources. With
keyboards in one language (Emoji and dictation aside), Control-Space goes to the
Mac as before: Xcode's completions, VS Code's suggestions, the Mac's own input
source switch. Control-Shift-Space, Control-Option-Space and
Control-Command-Space always go to the Mac. A key held down on the Mac when
Control-Space switches the device's keyboard comes up there at the Space
(`ForwardedKeys.keyboardSwitch`): on a Mac another key's down stops the held one
repeating, and this Space is one the Mac never hears, so a letter held across it
went on repeating as Control-P. The Globe key switches the device's keyboard
too.

iPadOS says that the keyboard changed only about a second after the press, so
until then the device's own text system types what follows, which has the new
keyboard already: the first letters after a switch to Chinese are composed there
and never reach the Mac as English ones (`KeyboardSwitchWait`, issue #513). A key
typed that way is no key held on the Mac, which repeats only its own, so that
moment ends as soon as anything says what the press did. Caps Lock with keyboards
in two languages may only have made capitals: the next key's flags say so, and it
goes to the Mac as ever. And a letter typed as it is comes from a Latin keyboard:
while it is still held it goes to the Mac as the key, in place of its text, and
the Mac repeats it. A digit or a point is typed alike by every keyboard, so one
held as the very first key after a switch is typed once until iPadOS says so, and
so is a letter where a Vietnamese or a Hawaiian keyboard is set up, which compose
in the Latin alphabet.

The Mac's input source follows a switch made on a hardware keyboard (issue #482):
the device names the language of the keyboard now selected, and the Mac selects the
source that types what comes next as it is meant (`InputSourceFollow` on the device,
`InputSourceSwitch` on the Mac, which presses its own Select the previous input
source where that goes there). For English that is ABC, or whichever Latin source the
Mac has, as the keys themselves are sent. For Russian it is the Mac's Russian, if it has
it. For Chinese, Japanese and the like it is ABC again, never the Mac's own Pinyin: the
device has composed the text already, and an input method on the Mac could compose the
Latin letters in it a second time.

Settings › Keys › Caps Lock changes that while a keyboard is attached. Language on the
Mac sends every key to the Mac, whichever keyboard is selected on the device, and Caps
Lock switches the Mac's input source, so the Mac's own input method composes, as with a
keyboard plugged into it; its list of characters is a window of its own, so it shows
while the Desktop streams and not in one window's picture. This iPad Only leaves the
Mac's input source alone, and Hyper Key makes Caps Lock ⌃⌥⇧⌘. With one language on the
device, Automatic's Caps Lock switches the Mac's input source if the Mac's own does
("Use the Caps Lock key to switch to and from ABC").

Whenever the keyboard switches while the input view holds it, with
a hardware keyboard or the on-screen one, the new keyboard's name shows over the
picture for a second (not Emoji's or dictation's, and not while something is
being composed).

A correction needs what is just before the Mac's caret, so the device remembers
what was typed since the caret last moved some other way, and forgets it at
anything that may move the caret: a click or a key from any part of Sill (the
picture, the portrait trackpad, the key row, a hardware keyboard, Esc, and
Shift-Return and Shift-Tab, which go as keys), another window or the Desktop
picked by anyone, an app opened, a window's buttons, a menu item, a
three-finger gesture. A Return or a Tab typed as text (a hardware one without
Shift, the on-screen keyboard's return key, dictation's "new line", alone or
in the middle of what is being dictated) goes whole and keeps what was typed,
but makes everything up to it final: in a chat it may have sent the line, in a
terminal run the command, in a form moved to the next field. A correction that
would change anything before the last Return or Tab typed sends nothing, rather
than backspacing over it and typing the line and the Return again (the message
sent twice, the command run twice, backspaces into the next field), whether
the text system hands back the range it took or builds it again from offsets it
kept; what follows the Return or the Tab, in the same text or typed after it,
is corrected as any typing is. So dictation that hears "new line" in the middle
of a sentence types no word twice (in every way of sending its updates the
verifications modelled), and a late touch to the line before the Return (its
capital, its full stop) is left out, in an editor too, where that line keeps
the words it had. Such a correction also takes with it whatever it adds after
the Return, and dictation that sends its whole utterance again with each update
carries a word it revised before the Return into every update after, each of
which then sends nothing too, so the words said after that never reach the Mac.
Heard as "send the bill", "send the bill⏎deploy", "send the build⏎deploy it",
"send the build⏎deploy it now" and "Send the build.⏎Deploy it now." (⏎ the
Return), such updates leave the Mac with "send the bill⏎deploy", in an editor
too: " it now" never arrives (the third verification's harness). Nothing is
sent twice either way, and where dictation types new words at the caret and
makes each revision a replacement of its own, every word arrives and only the
revision is left out; which way iPadOS's dictation goes is for the testers'
"new line" step on a device to show (below). A later change could apply such an
update's text from after its k-th Return or Tab, k being the Returns and Tabs
in what is final, instead of refusing all of it. The person's own backspace
still goes back across a Return (in an editor it joins the lines; in a chat
that sent the line it deletes nothing), and what was before the deleted Return
stays final. Korean's keyboard rebuilds the character before the syllable it is
building together with it, so right after a Return it deletes the Return with
the syllable and types both again: only the syllable goes from the Mac and
back, and the Return goes once.

After a click, a key or a pick, a correction of what was forgotten sends
nothing when the text system hands back the range it took before (dictation's
last touch to a phrase, its punctuation or capitals, arriving just after a
click), or builds one again from offsets it kept that starts past what was
typed since. One built again that starts where what was typed began (the usual
case: a phrase dictated right after a click, a pick or the start of the
session starts there) cannot be told from a range taken since, and its
correction is typed where the caret is now: its words a second time. That
holds for a click, a key or a pick, as it did before. After a Return or a Tab
nothing is forgotten: the same correction would change what is final, and
sends nothing.
Typing on the Mac itself, and another device's input, Sill does not see: a
correction made right after either can land in the wrong place. Past 4,000
characters typed with no click, key or pick in between (a Return or a Tab
typed is none), all but the last 1,000 are forgotten.
Scribble never writes over the picture (the Apple Pencil is the Mac's mouse
there), and Writing Tools, math results and grammar suggestions are off in the
input view, as autocorrection and predictions are: each would rewrite text the
Mac already has. To VoiceOver the input view is still no element, as before it
was a text input (it would read as an unlabeled text field over the picture,
first on the screen); what an input method composes is a label it can read.

`iOSClient/TextComposition.swift` is the rule, checked in
`Tests/checks/text-composition`. Debug builds print `hwkey: usage 44 down via
pressesBegan (control): iPadOS's keyboard switch` for a Control-Space that
stays on the device, and a `textinput:` line for each call iPadOS's text system
makes and for what went to the Mac (`textinput: setMarkedText "ㄋㄧ" (2,0)`,
`textinput: unmarkText`, `textinput: sent "你好"`, `textinput: selected (0,2) of
what was typed, for the next edit`, `textinput: sent "\n"; what was typed up to
its last Return or Tab is final: 15 of 15 units`, `textinput: replace (0,14)
with "Send the build.", it would change what went before a Return or a Tab
typed: nothing sent`, and each time the input view
takes the keyboard `textinput: first responder; the keyboards set up: en-US,
zh-Hant, emoji; this one zh-Hant`): what to read in Xcode's console when an
input method or dictation types something twice, or not at all.

On a device so far: the pull request's author, on an iPad Air (4th generation)
with a Magic Keyboard against Sill for Mac 0.5.1, typed Zhuyin on the Magic
Keyboard and on the on-screen keyboard, switched with Control-Space and the
Globe key, and dictated in Chinese (2026-10-17). In the iPad simulator (iOS
27.0, keys from `Tests/keyrig`'s virtual keyboard, against `SillHost
--synthetic` on loopback with `SILL_TEST_INPUT_LOG=1`, 2026-10-26): Zhuyin
(ㄋㄧˇㄏㄠˇ, then Return), Pinyin (nihao, then Space), Japanese (nihonn, then
Return) and Korean (2-Set's g k s r m f) each reached the host once, as 你好,
你好, 日本 and 한글; a tap on the picture mid-composition sent the composition
first, then the click; Control-Space stayed on the device with keyboards in two
languages and reached the host with one; Esc and Command-S reached it as keys,
and Command-S pressed mid-composition went to the input method, nothing of it to
the host. Again on the tree merged with main at 36e7212, the same day, with the
same results. With the verification's fixes, on the tree merged with main at
c215514: a phrase typed, then Return, reached the host as its letters and one
"\n", and what was typed was forgotten right after it; a tap on the black bars
mid-composition sent nothing, and one on the picture the composition, then the
click; and with a Debug step of the verification's own standing in for
dictation (its text typed, then replaced through the range it held), a
correction after a hardware Return sent nothing, where the build before the
fix sent 15 backspaces and the line again, and one with no Return went as
before. With the second verification's fix (2026-10-27): the same step's text
with a Return inside it went whole, the last pass over its whole phrase sent
nothing, and a correction of only the words after its Return went as
backspaces and those words; Korean typed after a Return (2-Set's g k s r m f,
Return, then again) reached the host as 한글, Return, 한글, Return, once (its
keyboard deletes the Return with the first syllable after it and types both
again, and the Return was not sent twice); Zhuyin's 你, Return, 你, Return
once; and a Backspace right after a Return deleted it.
That simulator did not read the keyboards written to its `AppleKeyboards`
preference; launching Sill with `-AppleLanguages '(zh-Hant-TW, en-US)'
-AppleLocale zh_TW` (or `ko-KR`, `ja-JP`, `zh-Hans-CN`) gives it that
language's own keyboards. Not yet on a device: Pinyin, Japanese, Korean,
English dictation and its corrections, Return pressed right after dictating
(in Messages, Slack or Terminal: the line goes once), dictation with "new line"
said in the middle of a sentence and the talking going on (in TextEdit and in
Messages or Slack, in English and in Chinese: every word arrives once, and
nothing is sent twice), Control-Space with one keyboard, a shortcut
mid-composition, an Apple Pencil over the picture, and
VoiceOver.

## The clipboard

Text goes both ways between the Mac and a device (kind 32; the plan and its
results are in docs/clipboard-plan.md). On the Mac, Settings › General's "Share
clipboard with devices" (saved as `shareClipboard`, on by default, applied at
once; `-SillSetAfter '<s> shareClipboard=0'` in the bare app) and the CLI's
`--no-clipboard`; on the device, Settings › This iPad's Share Clipboard
(`Sill.shareClipboard`, on by default), shown while the Mac's window list says
`clipboard` 1. With both on, the device subscribes with an empty kind 32 and
the Mac sends it the text copied on the Mac while it is subscribed, four looks
a second at the pasteboard's change count. What was on the clipboard when the
first device subscribed is never sent, nor what came from another device through Universal Clipboard
(`com.apple.is-remote-clipboard`: reading it would fetch it from there), nor
the Mac's own write; a pasteboard with no items yet is looked at again for up
to a second (an app clears it, then writes, and only the clear moves the
count). The host reads and writes the pasteboard on a queue of its own, never
on the main actor, which waits only for a device's text to be written. The
device writes the Mac's text with
`.localOnly` and a 10-minute expiration. The other way, Sill never reads the
device's clipboard by itself (iOS would ask "Allow Paste?"): when it becomes
active and the clipboard's change count is new while it holds text, a chip
near the bar offers "Paste on ‹Mac›" with the system's Paste control
(UIPasteControl), whose tap reads it without asking; the Settings group has the
same button. The Mac writes it for this Mac only (`.currentHostOnly`), marked
with its launch ID so it never sends it back, and passes it to its other
subscribers. The device counts it as sent only once the Mac has read it: a ping
with a 16-byte random payload goes after the text through the same door, and
its pong is the receipt (the Mac echoes a ping only after reading all before
it); none within max(4 s, 4 × the worst round trip) says "Didn’t reach ‹Mac›.
Try Paste again." and offers the chip again. With the device's Paste on ‹Mac›
Right Away on (Settings › This iPad, under Share Clipboard;
`Sill.pasteRightAway`, on by default, never sent), the receipt also presses ⌘V
on the Mac 50 ms later (`ClipboardPolicy.pastesOnReceipt` and `pasteDelay`;
`KeyChord.paste`, ⌘'s own key around V, so nothing stays held there), only for
a receipt in time, while something streams and the Mac still shares its
clipboard, never while the tour shows, and the device says "Pasted on
‹Mac›."; the wait lets the Mac's write, on a queue of its own, finish first (on
loopback a ⌘V right behind the receipt beat it in 120 of 125 pastes:
docs/clipboard-plan.md, "Paste right away"), and since the review the Mac
writes a device's text before it takes that device's next message, so a busy
Mac cannot take the text and the keys back to back. ⌘V is V's place on a U.S.
keyboard: under a layout that moves V for shortcuts (Dvorak: ⌘K) it presses
another shortcut, so such a Mac wants the switch off. Off, the device says "Sent to
‹Mac›’s clipboard" and the person presses ⌘V. The other way stays the
person's: no iOS app pastes into another. The chip's 20 s run only while it is
on screen with Sill active,
never under VoiceOver, and VoiceOver is told when it first shows. Text is capped
at 256 KB. A device's subscriptions and texts are limited to four a second; its
stop never is. The log says "Clipboard: iPad (iPad14,1) shares the clipboard."
and "… stopped sharing the clipboard." and nothing per copy, never what was
copied; the stats line has `clip.sent` and `clip.recv` in seconds they happen.

macOS 15.4 and later can ask before an app reads the clipboard on its own
(NSPasteboard's `accessBehavior`; System Settings › Privacy & Security › Paste
from Other Apps). Sill for Mac reads the pasteboard only while macOS allows
every read: while it would ask (its alert at every copy) or denies, the look
reads nothing, what is copied meanwhile is never sent, the log says so once,
and Settings › General says why under the switch, with "Allow in System
Settings…" (which, while macOS has not asked about Sill yet, makes one read on
that click so macOS asks and lists Sill there). A device's text is still
written. To try it with Sill.app: `defaults write me.saffer.sill.mac
EnablePasteboardPrivacyDeveloperPreview -bool yes`, relaunch Sill, and
`defaults delete me.saffer.sill.mac EnablePasteboardPrivacyDeveloperPreview`
after.

A synthetic host never touches this Mac's clipboard: it shares a pasteboard of
its own, `me.saffer.sill.test.<pid>`, or the one TEST ONLY
`SILL_TEST_PASTEBOARD=<name>` names, which a test writes and reads with
`NSPasteboard(name:)`; `SILL_TEST_CLIPBOARD_LOG=1` prints each decision ("change
4 not sent (marked)") with sizes, never text; `SILL_TEST_CLIPBOARD_ACCESS` gives
its pasteboard macOS's answer (`allowed`, `notAsked`, `asks`, `denied`, or the
path of a file holding one, read at each look). `sillclient.py --clipboard`
subscribes and prints each kind 32, `--copy=TEXT@T` (or `--copy-bytes=N@T`)
sends text as a device's Paste does, `--raw32='{"stop":true}@T'` stops, and
`--expect=clipboard=TEXT` (or `none`) checks the last one at exit. In the
harness, `-SillClipboardChip 1` puts the chip on the mock's stream and
`-SillClipboardNote sent|long|notsent|pasted` its note; `-Sill.shareClipboard 0`
turns the device's switch off for one run, and `-Sill.pasteRightAway 0` its
Paste on ‹Mac› Right Away. Live against a synthetic host on loopback,
`-SillSettingsScript '3 paste TEXT'` sends TEXT as the Paste control hands it
over (the receipt, the ⌘V after it and the note included; through
`sillrelay.py --blackhole-after S` the receipt never comes, nor the ⌘V); with
`SILL_TEST_INPUT_LOG=1` and `SILL_TEST_POINTER_PATH` (a synthetic Desktop takes
input only with a scripted pointer) the host prints the ⌘V it would post, and
DEBUG `-SillPasteDelay <s>` moves it after the receipt (0: right behind it);
`-SillSettings 1 -SillSettingsCloseAt <s>` holds the Settings panel over the
chip until then; the console's "clipboard: …" lines say what happened.

Images (generation 2, #300 finished; docs/clipboard-plan.md, "Generation 2: images"). On the Mac,
Include images under Share clipboard with devices (saved as `shareClipboardImages`, on by default,
applied at once; `-SillSetAfter '<s> shareClipboardImages=0'` in the bare app) and the CLI's
`--no-clipboard-images`: off, the lists say `clipboard` 1 and no image is read, sent or taken. On the
device, Include Images under Paste on ‹Mac› Right Away (`Sill.clipboardImages`, off unless turned on,
`-Sill.clipboardImages 1` for one run), shown while the Mac says 2: on, the subscription says
`{"accepts":2}`, the Paste control takes an image too (text wins), the chip lights for one, and the
Mac's copied image (a screenshot, an image copied in any app; never a Finder copy's icon) is written
to the device's clipboard as its text is. Images go as they are when PNG or JPEG within 8 MB, else
made smaller to fit (upright, photographs as JPEG), and 2 MB away from home. An image is one message:
while it crosses, the device's picture waits and comes back with a keyframe. A Paste over 256 KB says
"Sending to ‹Mac›…" until its receipt, which waits for its bytes at 2 Mbit/s too. The log says
"Clipboard: iPad (iPad14,1) shares the clipboard, images too." and "Clipboard: … takes no images
now." when its switch moves. `sillclient.py --clipboard-images` subscribes taking images and prints
each image's size and type, `--copy-image=FILE@T` sends a file's bytes as a device's Paste of an image;
in the harness `-SillMockClipboard 1` is a Mac that shares text alone (no Include Images row) and
`-SillClipboardNote sending|unreadable` the image's notes.

## Apple Pencil

An Apple Pencil on the stream draws in a Mac app as a drawing tablet's pen does
(docs/pencil-pressure-plan.md): a harder press gives a heavier line, and a
tilted Pencil shades, in apps that read pressure and tilt from macOS's tablet
events (`NSEvent.pressure` and `tilt`). An app that talks to a tablet driver of
its own may not. Everywhere else the Pencil is the mouse, as it always was: it
clicks, drags, selects and hovers. The device sends each stroke as kind 45, every
reading the Pencil gives (up to 240 a second), and the Mac posts the mouse
events it would post anyway with the tablet fields on them, and tells apps the
pen came into range before its first point and left after its last. On an
iPad and Pencil that support hover, the Pencil moves the pointer while it
hovers, with the Mac cursor under it when that is an app's own, a drawing app's brush
outline (never a standard arrow, I-beam or hand; hidden while the tip draws), with
Brush Outline While Hovering on (below), and leaves range a tenth of a second after it is neither touching nor
hovering, however long it is held still; one that cannot hover leaves a second
after its last stroke. The Pencil's button is its own: a stroke draws while
another pointer holds the Mac's button (the Mac's trackpad, the portrait
trackpad's press-and-hold), goes on when that pointer lets go, and ends at the
Pencil's own lift; mouse input never takes the pen out of range.

Each point of a stroke reaches the Mac timed by the Pencil's own clock: the
device sends how many milliseconds after the stroke's start each point came,
and the Mac times the stroke's events by that, never later than now. So a stroke
whose points crossed Wi-Fi in a burst keeps the spacing it was drawn with, for
an app that reads a stroke's speed from its events' times (pull request #381's
idea). `SILL_TEST_PEN_CLOCK=arrival` on the Mac times each event as it is posted
instead, to compare the two in a drawing app.

A Pencil's down on a sleeping display only wakes it, as a click does: the
pointer moves there, the stroke draws nothing, and its lift is held back too.

It is all off until Settings › This iPad › Pencil Pressure and Tilt
(`Sill.pencilPressure`, never sent to the Mac) is turned on; off, the Pencil is
the mouse, the way out for a Mac app that mishandles tablet events. A stroke
keeps the way it began. A Mac from before it gets the mouse, and the switch's
footnote says to update Sill on it. Under it, while it is on and the Mac takes
a pen, each only for a stroke or a hover that goes as a pen's:

- Ignore Fingers While Drawing (`Sill.pencilIgnoreFingers`, on unless turned
  off): while the Pencil's tip is on the glass, and for half a second after it
  lifts, a finger stroke on the stream or the portrait trackpad sends nothing,
  so a palm resting on the glass neither clicks nor scrolls nor ends the stroke.
  A palm already resting for a moment before the tip first lands is a long
  press, a right-click, before Sill can know a Pencil is coming.
- Smooth Pencil Lines (`Sill.pencilSmoothing`, off unless turned on): a stroke's
  moves go through a 1€ filter (#381's) before they reach the Mac, which
  steadies a slow, shaky line; the line then follows the tip about a tenth of a
  second behind on a slow stroke and under 20 ms on a fast one. Never a tap: a
  stroke's down and its lift go where the tip touched and lifted.
- Brush Outline While Hovering (`Sill.pencilBrushOutline`, off unless turned
  on): while the Pencil hovers, the Mac cursor shows under it when it is an
  app's own (above).

The Mac's log has no line of the Pencil's own: a pen's down in a
streamed window is a "Click at …" line as a finger's tap is, and the stats lines
count the Pencil's events (`in.pen`, `in.penProximity`).

`swift run -c release SillHost --pen-selftest` builds the events the host
would post, turns each into the `NSEvent` an app would get and prints what
AppKit reads, posting nothing; its "Event clock" lines show the unit the stroke
clock writes (nanoseconds since the Mac started, CLOCK_UPTIME_RAW's). `PenProbe` is the probe that settled whether
apps take synthesized tablet events: `--canvas` is a window that draws what it
receives and prints its readings, and `--post-to-this-mac` posts three test
strokes where the pointer is after a countdown (it moves your pointer and
draws, so run it by hand over an empty canvas; the terminal needs
Accessibility). A synthetic host posts none of it: with `SILL_TEST_INPUT_LOG=1`
it prints the pen entering, each point's pressure and tilt, and the pen
leaving.

## Files and photos

Files go between a paired iPhone or iPad and the Mac (kinds 34 and 49; the plan is docs/files-plan.md: the Mac's
receiving, the protocol and the device's sending are in, and on the branch `files-to-device` the Mac's files to the
device; the drop on the picture and the Mac's Open panel in the stream come next). On the device, Settings › This iPad has Send Files to ‹Mac›… (the system's Files picker) and Send Photos
to ‹Mac›… (the Photos picker, originals, no library access), and Sill is in other apps' share sheets for any file;
the chip over the stream follows the transfer, with Cancel. The device's sender (`DeviceFiles`) reads each file in
place 64 KiB at a time, and SessionLink hands a file's parts to the connection only into what the person's input,
pings and stats leave. On the Mac, Settings › General's "Share files with devices" (saved as `shareFiles`, on by
default, applied at once; `-SillSetAfter '<s> shareFiles=0'` in the bare app) and the CLI's `--no-files`; the CLI
takes files only with an identity (`--pairing` or `--remote`), since files come only from a paired session. A
device offers its files (kind 49 `offer`: names and sizes before any byte); the Mac answers by FilePolicy (off,
not paired, locked, two offers a second, one transfer a device and four in all, 500 files, 100 GB, 2 GB left
free); the device then sends 64 KiB parts (kind 34, #66's `FileChunk`) within a window of acknowledged bytes
(512 KiB at home while idle, less while the person uses the stream or is away), each file's `end` with its
SHA-256, and the Mac answers `done` once every file is kept. Kept files land in Downloads › Sill (`filesFolder`
another folder), written first under a name of Sill's own in the hidden `.Sill Incoming` beside them, then
quarantined with Sill as the agent, given a Where from, made 0644 and moved into place without replacing
anything; nothing partial survives a cancel, a lock, a cut-off, the device leaving or a quit. Logs say counts and
sizes ("Files: saved 2 files (12 MB) from iPad in Downloads/Sill in 4.1 s."), never a name.

The other way: a device's hello says `files` 1, and the Mac offers it files its person chose (Sill's menu) or answers
its Get Files from ‹Mac›… (a `pick`: the Mac's Open panel, so the window list says `files` 2 where the Mac answers
picks). The device asks before taking files it did not ask for while Ask Before Receiving Files is on (its switch,
on by default), takes the answer to its own pick at once, writes each 64 KiB part as it comes, acknowledges it (the
Mac sends within that window, one part at a time on a send path of the server's own that waits while the picture
needs the link: never ahead of a keyframe, never more than 64 KiB waiting), and keeps each file, checked, in
Documents › From ‹Mac› (On My iPad › Sill in the Files app). The chip ends with Show and, for photos and videos,
Save to Photos (add-only access); Save Photos and Videos to Photos (off by default) does it by itself.

Headless (TEST ONLY, on a test host): a synthetic host keeps files in `$TMPDIR/sill-test-files-<pid>`, never
~/Downloads; `SILL_TEST_FILES_DIR=<dir>` another folder, `SILL_TEST_FILES_LOG=1` each decision with its sizes,
`SILL_TEST_FILES_FREE=<bytes>` the free space the rule reads, `SILL_TEST_FILES_PICK=<path>[:<path>…]` a device's
pick answered with these files and no Open panel (the list then says `files` 2; one line says on which display the panel
would be; `SILL_TEST_FILES_PICK_WAIT=<s>|none` and `SILL_TEST_FILES_PICK_VIEW=…` in docs/BUILD-AND-RUN.md), `SILL_TEST_FILES_OFFER='<s>
<path>[:<path>…]'` these files offered s seconds after a device that takes files connects, as Sill's menu would.
`sillclient.py` sends files as a device does (`--send-file=PATH[,X,Y]@T`, a folder's files as one transfer;
`--files-window`, `--files-pace`, `--cancel-files@T`, `--raw49`, `--raw34`, `--expect-files=OP[:REASON]`), takes them
(`--accept-files=DIR`, `--decline-files`, `--ignore-files`, `--pick-files@T`, `--cancel-receive@T`,
`--receive-pace=B`, `--expect-received=N`; any of them makes its hello say `files` 1) and prints each kind 49 but the
acknowledgements. `python3 Scripts/files-check/live.py OUT [send|refuse|hostile|lock|give|pickplace|all]` runs the gates
(docs/files-plan.md §12.2, H3 to H6) against synthetic `--pairing` hosts on loopback, each under a minute, into a
new or empty OUT (it refuses one an earlier run filled, whose files would count as this run's);
`live.py OUT h2 --base=MAIN_SILLHOST` compares the CLI's stdout with main's (H2: every line masked, the per-second
counters by name), and `h2 --logs=DIR` judges the logs a run saved again.
`Tests/checks/device-files/run.sh` runs the device's sender against the Mac's own FileHub over loopback, with no host
and no simulator. In the app's layout harness, `-SillFilesHost` and `-SillFiles` show the rows and the chip in each
state (docs/BUILD-AND-RUN.md).

## The Mac's menus on the device

The app a device streams keeps its menu bar on the Mac, and the device shows
it: on an iPad with iPadOS 26 or later in the iPad's own menu bar (move the
pointer to the top edge, or swipe down from it), and behind the Menus button in
Sill's bar, between the window thumbnails and Aa (on a phone held upright, at
the end of the thumbnails' row). A window too narrow for the button and a whole
thumbnail beside it (a Slide Over) leaves the button out. With two Sill windows
open, the iPad's menu bar shows none of the Mac's menus, since nothing says
which window's session a choice there would reach; each window's Menus button
still has its own. With the Desktop streaming, the menus are the frontmost
app's, as the Mac's own menu bar shows. Each menu is read from the Mac as it
opens, so what is checked, dimmed or listed (Open Recent, the Window menu) is
what the Mac shows then; an item chosen on the device is chosen on the Mac, as
if clicked there. The Mac's keyboard shortcuts show under the items, as text:
typed on a hardware keyboard they reach the Mac as keys, as before, never the
device's menus. The Apple menu and Sill's own are never shown.

It needs Accessibility for Sill on the Mac, as the device's clicks do; without
it the button shows where to allow it. Opening a menu of a window streamed on
its own makes its app active on the Mac, as a click from the device does, since
an app's menus read differently while it is in the background (Copy, Close and
Minimize dimmed). A Mac from before this change sends no menus, and the device
then shows no Menus button; a device from before it never asks, and the Mac
reads nothing for it. An app that draws its menus in its own window (Blender's
File and Edit) has there only what its menu bar lists; tap the rest in the
picture.

## A locked Mac

While the Mac's screen is locked, or it is switched to another user (or to the
login window) while your session runs in the background, a device sees none of
it (docs/locked-mac-plan.md). The host streams the display while your own screen is locked (the lock
screen itself) and, while another user has the console, a placeholder, a black
still with no capture at all, in place of the window or the Desktop; the window list is
empty and says `locked` (and `offConsole` while another user is on the
console); no thumbnail is taken, no icon, installed app, sound, clipboard,
pointer or cursor shape goes out; a window picked, an app launched, a window's
traffic lights, the Mac's menus and trackpad gestures are refused; no virtual
display is made for a window (Sill's own display for a Mac with no working
screen is the one exception, made at a locked screen so the password can be
typed there, never from a switched-out session), and the display is not woken
from a switched-out session. At a
locked screen the device shows the lock screen with no cover (a paired iPad or
iPhone can type the Mac's password there), and the Apps drawer and the Settings
panel's header say "Mac mini is locked. Unlock it to see its windows." While
another user has the console it covers its picture: "Another user started
controlling this Mac." and "Log in to your account to reactivate screen sharing
with Sill." (Noah, 2026-11-02), which the drawer and the header say in one line.
Only a paired device's keys and taps reach a locked screen; while the Mac is
switched to another user nothing does, but the up of a key or a button held
down. A window that streamed when the lock began goes home and comes back once
the Mac is unlocked, unless something else was picked meanwhile; the unlock
counts only after every witness has said so for 2 s (macOS locks itself again a
second after each return to the console). Sill.log says "Locked: …" and
"Unlocked: …", and at most one line a minute for each kind of request it
refused.

### This account while another user is on the screen

Show this account while another user is on the screen (Settings › Devices; off
by default; `offConsoleView` in `me.saffer.sill.mac`; `SillHost
--off-console-view`; docs/off-console-plan.md, issue #316) is for a Mac another
account holds from startup, or one you switch away from, reached only through
Sill. While it is on and the console's own user (the dynamic store, never a
notification) is another user, loginwindow or nobody, devices see this session's
own desktop and windows instead of the placeholder: thumbnails, icons and the
installed apps go, a window picked streams where it is (never on Sill's virtual
display), and the list says `offConsoleView` to a device whose hello said it
shows it (`Hello.offConsoleView` 1; any other device gets the locked list as
before). Nothing a device sends acts on that session: no input, launch, window
button, menu, gesture, raise or Aa size, and no sound, clipboard, pointer,
cursor shape, virtual display or display wake. The device keeps the picture,
covers nothing and says over it "Your account’s own desktop, not this Mac’s
screen. Taps and keys reach it once your account is back on the screen." This
session's own locked screen on the console is as before. Sill.log says
"Locked: another user, or the login window, is on this Mac's screen; devices see
this session's own desktop and windows instead, …". To try it headless:
`SILL_TEST_LOCK_IGNORE_MAC=1 SILL_TEST_LOCKED_FILE=$F SILL_TEST_LOOPBACK=1
SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1
.build/release/SillHost --synthetic --off-console-view`, `echo 2 > $F`, and a
client with `--hello=0.6.1 --off-console-view` (sillclient.py): the test
pattern goes on and its lists say `offConsoleView=1`; without the flag the
placeholder. A real second account is the only way to see a real session off
console (`-SillMacLocked view` draws the device's side in the harness).

The host reads the lock on a queue of its own, never on the main actor: the
console's user (the dynamic store), the screen's lock state (notify(3)'s
`com.apple.sessionagent.screenIsLocked`), both watched, and the session
dictionary, bounded, read at start and to confirm an unlock; Sill.app also hears loginwindow's and
NSWorkspace's notifications, delivered at once whether it is active or not. The
server drops everything of the Mac the moment the reading says locked, whatever
the main actor is doing. Anything it cannot read counts as locked.

Testing it headless (test hosts only: `--synthetic`, as the pairing hooks;
Sill.app ignores each with a line):

- `SILL_TEST_LOCKED=1`: the screen locked for the run.
- `SILL_TEST_LOCKED_FILE=<path>`: read at each look, once a second while a
  device is connected: `1` the screen locked, `2` switched to another user,
  `3` macOS not answering (with `SILL_TEST_LOCK_IGNORE_MAC`), anything else nothing. `echo 1 > $F`, `echo 2 > $F`, `echo 0 > $F` lock,
  switch and unlock a running host.
- `SILL_TEST_LOCK_NOTIFY=<name>`: the screen's lock state from a notify name of
  your own, under `me.saffer.sill.test.`; set it with `notify_set_state` and
  `notify_post` (Python's ctypes has both) for the immediate path the CLI has.
- `SILL_TEST_LOCK_NOTE='<s> <name>[; <s> <name>]'`: a notification delivered
  to the host's handler s seconds after it starts (`screenIsLocked`,
  `screenIsUnlocked`, `sessionDidMoveOffConsole`, `sessionDidMoveOnConsole`,
  `sessionDidResignActive`, `sessionDidBecomeActive`, or their full names), as
  it would be: nothing is posted, so no other app hears it.
- `SILL_TEST_LOCK_IGNORE_MAC=1`: this Mac's own witnesses (the console's user, the screen's
  state, the session dictionary) read as unlocked and the dictionary is never read, so the hooks
  above alone decide; `Scripts/lock-check/live.py` sets it, so it runs while this Mac is locked.
- `SILL_TEST_LOCK_LOG=1`: each look's witnesses and reading.

`sillclient.py`'s window list line ends in `locked=1` (and `offConsole=1`)
while the host says so; `--dump=DIR` saves what arrived when, the parameter
sets and the keyframes; `--raw7` (an app launch, for a bundle under
`me.saffer.sill.test.` only) and `--raw15` (a window's traffic light) send what
a locked Mac refuses. `Scripts/lock-check/live.py OUT` runs a test host through
locks, a switch, the unlock's settle, the flap and a start while locked, with
clients reading frames, and decodes their keyframes
(`Scripts/lock-check/build.sh` builds the decoder, VideoToolbox's software
one): every verdict on one line. Never lock this Mac or
switch its user to test it, and never post a notification by those names: other
apps listen to them. The iOS harness's `-SillMacLocked 1|2|unlocking` draws the
mock Mac locked, switched, or just unlocked.

## Lock this Mac when the last device leaves

Settings › Devices' Lock this Mac when the last device leaves (off by default; `lockAfterSession` in
`me.saffer.sill.mac`; docs/privacy-mode-plan.md, part 1, issues #283 and #275) is for a Mac you unlock from afar:
30 seconds after the last session of any kind ends, unless one comes back, Sill locks the Mac (login.framework's
`SACLockScreenImmediate`, the call macOS's own Lock Screen makes) and puts its display to sleep (`pmset
displaysleepnow`). A paired device unlocks it again by typing the password at the lock screen (A locked Mac, above).
Two switches show under it while it is on: Turn off its display too (`lockSleepsDisplay`, on by default; off, the lock
screen stays lit until macOS turns the display off) and Only after a device away from home (`lockOnlyAfterAway`, off
by default; on, a visit whose sessions were all at home, such as an iPad beside the Mac, never locks it: a session away
from home, through a VPN, over the internet or through a relay on the Mac, has to be among the visit's, and a device
back within a wait goes on with the same visit).
What counts: every registered session, of either door, paired or not, and one cut off as it leaves; never a
connection that only pairs, one the device gate refuses or one an update's hold sends away. A device's move to
another route never reaches zero sessions, and a reconnect within the 30 s ends the wait ("Privacy: a device
connected again within 30 s; this Mac won’t be locked."). At the wait's end nothing is locked when the Mac is locked
already, another user (or the login window) is on its screen, or it has no display a device could type its
password at (#298). A Mac with no screen (a Mac mini with no monitor) locks on Sill's own display (A Mac with no working
screen, above; Noah, 2026-12-08), but only while a device that comes back can get in again: that display there, its switch
on, no Try Again waiting, Screen Recording, Accessibility, and a paired device among the visit's, since only a paired one
types at a lock screen; otherwise Sill.log says "Privacy: not locking this Mac: it has no screen, and …", and Settings ›
Devices what to set right. macOS's own stand-in for a Mac with no screen never counts, nor does the display Sill makes for a
picked window. The lock is confirmed by SessionLock's reading (A locked Mac, above) within 3 seconds; when macOS
has no such call, or the Mac still reads unlocked, the log says so, Settings shows "Sill couldn’t lock this Mac the
last time: …", and the display sleeps instead, whatever Turn off its display too says (which locks a Mac that asks for
its password at once after display sleep). A quit, a logout or an update's restart never locks; a force
quit leaves nothing behind that locks later. After a crash Sill opens itself again, once, and goes on as if the connection
had dropped: it locks after 30 seconds unless a device is back. The switches apply at once (turning the first off ends a wait under way,
and so does turning on Only after a device away from home for a visit with none away), no device can change them, and
while a wait runs Sill.app holds App Nap off so the wait keeps its time. Sill.log says each step with "Privacy:".

Only Sill.app itself ever locks a Mac or puts its display to sleep (`PrivacyPolicy.locksForReal`: Sill.app's own
executable, not `--synthetic`). The CLI, the bare `SillMenuBar` binary and every test host make the dry run, whatever
the switch says: "Privacy (dry run): would lock this Mac now; nothing is locked." and its start line says so. The bare
app takes `-SillSetAfter '<s> lockAfterSession=1'` (and `lockSleepsDisplay=0|1`, `lockOnlyAfterAway=0|1`), which it
saves in its own domain like any change (`defaults delete SillMenuBar lockAfterSession` puts it back), and draws the
switches' states in `-SillRenderPreviews` (`pane-devices-lock*`). Try the real lock only in Sill.app, as the step
file's list for Noah says, never on a Mac someone else is using.

Headless, on test hosts only (`--synthetic`): `SillHost --synthetic --lock-after-session[=away][,nosleep]` is the dry
run (`away`: only after a device away from home; `nosleep`: its display left on); without `--synthetic` the CLI
ignores the flag with one line. TEST ONLY: `SILL_TEST_PRIVACY_GRACE=<s>` (the wait, 0.5 to 600 s),
`SILL_TEST_PRIVACY_DISPLAYS=<n>` (the displays a password could be typed at) and `SILL_TEST_PRIVACY_NO_SYMBOL=1` (the
call answers as on a macOS without it); the lock's confirmation is `SILL_TEST_LOCKED_FILE`'s (`echo 1 > $F` once the
host says it would lock). With `SILL_TEST_HEADLESS` the displays are that list's, and Sill's own as that host says it made
it. `Scripts/privacy-check/live.py OUT` runs every case (`all`, or `wait back move locked offconsole nodisplay nosymbol
quit crash pairing gate off nosleep away choice choicedrop choicedefault screenless screenlessrestart screenlessoff
screenlessguard screenlessunpaired screenlesstaken`), each host under a minute; `away` pairs a test client at `--remote`'s
door by its link, a session from this Mac there being a relay on it, away from home; the cases that pair need a python with
TLS 1.3 (not macOS's own /usr/bin/python3).

## Direct Wireless Connection

Direct Wireless Connection (Settings › General, and the status menu) lets an
iPhone or iPad connect when it is near the Mac but shares no Wi-Fi network with
it, the way AirDrop does: Sill then also advertises over, and accepts
connections from, peer-to-peer Wi-Fi (AWDL). It is off by default, also after
updating from a Sill that always used AWDL, because while it is on the Mac's
Wi-Fi keeps leaving its network's channel (up to ~100 ms twice a second), which
made Wi-Fi streams stutter. Since 0.7.1 it rests while a device is connected
another way (Ethernet, Wi-Fi, the cable, from away): 2 s after the device
connects the Mac stops offering the direct path, without dropping anyone, and
offers it again once no device has been connected for 10 s. The switch stays on
meanwhile. So a second device can connect directly only while no device is
connected another way; one connected directly keeps the path offered. With no
device connected the Mac's Wi-Fi still pays, so after two weeks on without a
direct connection Sill for Mac says so once, in the menu and in Settings, with
Turn Off and Keep On. With it on, a device that shares a network with the
Mac still streams over the network: one that got onto AWDL anyway moves there by
itself, without dropping the stream, once the network has listed the Mac for
two seconds (and only to that same Mac, never to another of the same name).
Turning it on or off applies at once and never restarts the stream, though
turning it off disconnects a device that is still connected directly (a second
and a half later); it comes back over the network if it shares one. From an
iPhone or iPad, only one you paired changes it (Settings from a device, above).
A device finds a Mac this way by itself once it has seen the Mac with it on, or
when you tap Search Nearby on its connect screen; such a Mac shows as "Direct".
With it on, anyone nearby running Sill can find the Mac and ask to pair, which
opens its pairing window (at most three times in ten minutes); only devices you
paired connect, unless Require pairing is off (Pairing at home, below).
Turning Wi-Fi off in Control Center does not end a direct connection (it
leaves the radio on for AirDrop); Settings › Wi-Fi does.

## Pairing at home

Sill.app's home door speaks TLS 1.3 with each end pinned to the other's key,
as Remote Access does, and one list of paired devices serves both: a device
paired at home connects nearby and, with Remote Access on, from away, and one
paired for Remote Access connects at home with no further step.

- **On the same network, or nearby with Direct Wireless Connection:** a Mac
  this device has not paired with reads "Not paired". Tap it: the Mac opens
  its pairing window by itself, in front of what you are doing but without
  taking the keyboard, and the device opens its camera. Point it at the QR
  code, or choose Enter Code Instead and type the 12 digits. Cancel on the Mac
  closes a window you did not ask for. A Mac opens at most three such windows
  in ten minutes, and none for ten minutes to a device after you click Cancel
  on the Mac or after five wrong codes; the device then says to choose Pair
  iPhone or iPad… in the Sill menu, which always works. A locked Mac shows no
  code ("Unlock Mac mini, then tap it again."), and an ask from the Mac itself
  (the Simulator, another app) never opens a window: pair those with Pair
  iPhone or iPad….
- **Over the USB cable:** an unpaired iPhone or iPad on the Mac's cable reads
  "Wired". Plug it in with Sill open on it, or tap the row, and the Mac asks:
  "Allow “Den” to pair with this Mac?", in a window in front that takes no
  keyboard, with Allow and Don't Allow (Sill's menu says "Click to answer.").
  The device says "Click Allow on Mac mini to pair this iPad.", or to unlock
  the Mac first: the question then comes up at the unlock. Only Allow pairs;
  it needs no code. Asked by plugging in alone, the device then waits for a
  tap to connect. After Don't Allow the Mac doesn't ask about that device
  again until it's plugged in again (a third time in ten minutes: not for ten
  minutes), and closing the window is Don't Allow; unplugging the device takes
  the question away. **Pair over the USB cable without asking** (Settings ›
  Devices, off by default, kept in the keychain with Require pairing) brings
  back pairing by itself: a tap on the row pairs while the Mac is unlocked, and
  the Mac shows a notice with Remove for ten seconds. Devices already paired
  stay paired and are never asked about; one with an older Sill says to click
  Allow and tap again (CableAsk, docs/home-pairing-plan.md §15). Both ends check
  that the connection really is the cable (the Mac: an IPv6 link-local source
  under the iPhone's or iPad's own USB interface, never an address of the Mac
  itself; the device: an interface with nothing but link-local addresses), so
  a USB Ethernet adapter, or an iPhone sharing its connection over USB, gets
  the code window instead. One key per iPhone or iPad pairs this way: another
  key of the same device (another app, say) gets the code window until the
  first is removed.
- **Settings › Devices** on the Mac lists the paired devices, how each paired
  and when and how it last connected, with Remove (the device can no longer
  connect: "Mac mini removed this iPad. Tap it to pair again.") and rename
  (double-click). **Require pairing** is on by default. Off, any device at
  home, and any app on the Mac, connects without pairing, still encrypted;
  turned on again, it disconnects the devices that are not paired ("Mac mini
  now asks devices to pair."). A device connected without pairing reconnects
  by itself only to the key it connected to: another key under the Mac's name
  ends the reconnect ("Mac mini answered with another key, so this iPad didn’t
  reconnect. Tap it to connect."; the DEBUG console's "home: the session
  ended: otherKey"), and a tap connects with any key, as before. A tap whose
  dial does not connect leaves that pin as it was (a reconnect that follows
  the tap pins the same key), and a Debug build no longer reconnects by itself
  to a plain door (the CLI's `SillHost` without `--pairing`, an older
  Sill.app) under that name: tap it. Sill keeps Require pairing beside the
  paired devices in the keychain, not in its defaults: in the data-protection
  keychain in the Sill for Mac you download (0.4.0 and later), and in the
  login keychain in a Sill.app you build yourself without the Developer ID
  provisioning profile.
  now asks devices to pair."). Sill keeps it beside the paired devices in the
  keychain, not in its defaults: in the data-protection keychain in the Sill
  for Mac you download (0.4.0 and later), and in the login keychain in a
  Sill.app you build yourself without the Developer ID provisioning profile.
  Remove, Require pairing turned on and Remote Access or internet access
  turned off cut a device off at once: from then on nothing it sends reaches
  the Mac but the up of a key or a button it holds down, input held for it
  while an app came forward included, and a menu item it chose that still
  waits for its turn is not chosen; its connection closes within a quarter of
  a second, and a key or a button it still holds then goes up (the `[1s]`
  lines count what was dropped as `in.revoked`).
- **Through Screen Sharing** (a Mac without a display, or one you use from afar
  with Screen Sharing, Apple Remote Desktop or a VNC app such as Screens): Sill
  keeps its pairing window out of what these apps show, so through them Pair
  iPhone or iPad… seems to open nothing (issue #108). Turn on **Show the
  pairing window to screen sharing** in Settings › Devices (off by default; it
  applies at once, to a window already open too), then tap the Mac's row on
  the device, or choose Pair iPhone or iPad… in the Sill menu: the window, its
  QR code and its code show in the remote view. What the switch changes is
  what Screen Sharing, Apple Remote Desktop and VNC viewers see: while it is
  on, anyone who can see the Mac's screen through them can read a code, so
  turn it off once the device has paired. A screen recording, or the screen
  shared in a video call, may show the code either way: ScreenCaptureKit is
  reported to ignore the window's `.none` from macOS 15. The switch covers the
  pairing window alone, whoever opened it; the cable notice and Sill's other
  windows are as before, and no device streaming the Mac sees the
  window either way (the Desktop stream leaves Sill's own windows out). Sill.log
  says "Pairing window: shown to screen sharing …" when it turns on, and at
  each launch while it is on; the bare app takes `-SillSetAfter '<s>
  showPairingWindowToScreenSharing=1'`. Over the USB cable there is no
  code to read: the Mac's question shows in the remote view, where Allow can be
  clicked.
- **Older builds:** a device from before pairing at home dials the home door
  without TLS and can no longer connect to this Sill.app; the menu says "An
  iPhone or iPad Needs Sill Updated". Update the device first, then the Mac. A
  Release build of the iPhone and iPad app never connects without TLS ("Update
  Sill" on the row of a Mac with an older Sill); a Debug build still dials an
  older Sill.app's plain door until it has seen that Mac speak TLS (launch it
  once with `-SillForgetHomeTLS 1` to forget).
- **A row keeps its Mac's TXT record** (the door's `p` and the recognition tag)
  for as long as the same browser keeps listing that Mac, whatever interfaces
  come and go: with the USB cable pulled, iPadOS listed the Mac on its other
  interfaces with no record at all (2026-10-27: until this rule the row read
  "Update Sill"). A name that leaves the browser's results is forgotten, and so
  is all a browser saw once Sill makes it again (back from the background, or
  after it failed): a service that took the Mac's name meanwhile is read only
  with what it advertises itself, so a Mac that really went back to an older
  Sill, or another service under its name, reads "Update Sill" once it is listed
  afresh. Only within one browser's listing can another service that takes the
  name without a removal the browser reports be read as the Mac
  (DiscoveryPolicy.rowRecords says what follows). The DEBUG console's
  `discovery:` lines say "TXT record kept" or "no TXT record".
- **The command-line host** keeps its plain, open door (The command-line host,
  above). With `--pairing` it prints its code and link in Terminal, and again
  after each device's ask; with `--pair-cable` too, a device on the USB cable
  pairs by itself (nothing there can ask, so without it the device gets the
  code); `--print-cable` prints what the cable rule reads on
  each interface and exits. On `--synthetic`, `SILL_TEST_REQUIRE_PAIRING=0`
  (TEST ONLY) turns Require pairing off at that door for the run, as the bare
  app's `-requirePairing NO` does, so an unpaired device's session can be tried
  headless (`sillclient.py --tls --identity=DIR --pin=none`).
- **To start over:** remove the device in Settings › Devices, or on the device
  touch and hold the Mac's row and choose Forget. The Sill for Mac you download
  (0.4.0 and later) keeps the paired devices, Require pairing's setting and the
  Mac's key in the data-protection keychain, under its own access group, not in
  the login keychain; remove devices in Settings › Devices. A Sill.app you build
  yourself without the Developer ID provisioning profile keeps them in Keychain
  Access › login (the key "Sill Remote Access" and the passwords of service
  `me.saffer.sill.remote`); deleting those makes that build new to every
  device, and every device pairs again. The two keychains are separate, so
  switching between the download and a build of your own also changes the
  Mac's key.

## Remote access (away from home)

Sill reaches your Mac from anywhere through a VPN you already run, or through a
port forward on your router. There is no Sill server: the iPhone or iPad dials
the Mac itself. It is off until you turn it on, and only devices you paired can
connect (TLS 1.3, each end pinned to the other's key).

1. On the Mac: Sill › Settings › Remote Access, turn on Remote access. Sill
   listens on TCP port 7455 (Change… picks another) and lists the addresses a
   device will use: your Tailscale address and its MagicDNS name, another VPN,
   this network's address.
2. Pair each device once, at home or away (a device already paired at home is
   paired for this too): Pair iPhone or iPad… in the Sill menu shows a QR code
   and a 12-digit code for five minutes. On the device, tap Add a Mac… at the
   bottom of the connect screen and point it at the code, or choose Enter Code
   Instead and type the address and the code the window shows. With Tailscale,
   the address is the Mac's MagicDNS name or the Tailscale IP address under it;
   otherwise it is this network's address, with another VPN's address under it
   when the Mac runs one. A device connected at home without pairing (Require
   pairing off) can use Pair This iPad… in the Away from home group of its
   Settings panel instead: it asks the Mac for a code, as a tap on a "Not
   paired" row does.
3. Away from home the Mac is a "Remote" row about 3 s after the connect screen
   opens (the local network gets the first 3 s); tap it. After a drop the device
   reconnects by itself, first on the local network, then remotely. The
   device's Settings panel says how it is connected ("Connected through
   Tailscale · 48 ms"), and the Mac's menu shows the route of each device.

The device learns the Mac's addresses for afar at every session (home or away)
while Remote Access is on, from the list the Mac sends, and keeps the VPN ones
(Tailscale's name and addresses, another VPN's) for 90 days after the Mac last
listed them, even once a later list lacks them: a Mac whose VPN was off while
the device connected at home is still reached through it away from home once
the VPN is on again. Those remembered addresses are dialed after the Mac's
current ones, pinned to the Mac's key like every remote dial, at most four of
them; Forget on the device forgets them with the Mac (docs/remote-access-plan.md
§7.2).

The ways in:

- **Tailscale** (the easy one): install it on the Mac and on the device, signed
  in to the same tailnet. Nothing else to set up.
- **WireGuard or another VPN into your home network** (on the router, say):
  the device reaches the Mac's home address through the tunnel. The tunnel's
  AllowedIPs on the device must include your home subnet (192.168.1.0/24, for
  example), or nothing reaches it.
- **A port forward** (Settings › Remote Access › Allow connections from the
  internet, off by default): forward TCP 7455 on the router to the Mac's
  address shown there, and reserve that address for the Mac. The pane shows
  the router's internet address when the router says it, or explains when your
  provider shares one address among many customers (CGNAT) or there are two
  routers in a row (double NAT); then a port forward cannot work and a VPN can.
  If your internet address changes, add a dynamic DNS name as the address name.
  Turning the switch off disconnects devices that came in from the internet.

If it doesn't connect:

- "didn't answer": the Mac is asleep or off, or the VPN is off on the Mac.
  While a device is connected remotely Sill keeps the Mac from going to sleep
  by itself (the display may still sleep, and a device's input wakes it: A
  sleeping display, above), but it cannot wake a sleeping Mac:
  for a Mac that should stay reachable, prevent automatic sleeping in System
  Settings › Energy (or Battery).
- "Tailscale looks off on this iPad or on ‹Mac›": turn it on for both; the device
  can't tell which end is off (#309). The line under it says which way Sill's
  connection went: "over cellular, not through your VPN" is this end's (iOS sent it
  around the VPN), "through your VPN" the Mac's. Copy beside it takes
  every address tried, for a bug report, with no name or address in it (#525).
- "This iPad has no address for ‹Mac› away from home": the Mac was paired at
  home while its Remote Access was off, and tells a device its addresses only
  while that is on. Turn it on, then connect once at home.
- Tailscale's Shields Up on the Mac blocks every incoming connection, and a
  tailnet ACL must let the device reach the Mac on port 7455.
- Testing a port forward from inside your home network can fail on routers
  without "hairpin" NAT: test over cellular.
- "no longer accepts this iPad": the device was removed on the Mac (Settings ›
  Devices); pair it again.

Away from home has its own quality (docs/remote-bundle-plan.md). While every
connected device is away, through a VPN, over the internet or through a relay
on the Mac itself (a userspace Tailscale or WireGuard node, an SSH tunnel, a
proxy: the remote door sees it come from this Mac, loopback or one of the Mac's
own addresses, and the log says "Remote client connected: … through a relay on
this Mac (127.0.0.1:…)"; issue #326, docs/away-through-relay-plan.md), the Mac
streams at the away quality, Low at Standard resolution until you change it,
and its log says "Away from home: …"; a device at home connected at the same
time brings the home quality back for every device ("Home quality again: …"). A
device away that picks a Quality or Resolution sets the away pair, never the
home one; Sill.app saves both (`awayBitrate` and `awayCaptureScale` beside
`bitrate` and `captureScale`), Settings › Streaming shows both, and the menu's
Quality says "Away from home now: …" while the away pair runs. The device's
Settings panel says which runs ("Away: Low · Standard"). Over a VPN or the
internet, the device asks for up to 60 fps even if its screen shows 120, which
halves what the Mac sends. High Frame Rate Away (Settings › Connection and
Security, only on a screen that shows more than 60, off by default, this
device's own: `StreamFrameRate`) lets it ask for up to 120 there too. Low Power
Mode still holds the request to 60 and the Mac's Frame Rate the stream
(`StreamRate.stream`). The encoder's target is the quality's bits per 60 fps
times the rate (`StreamRate.bitrate`), exactly twice at 120, and the warning
under the switch counts from it: at Low, up to 3.6 GB an hour instead of 1.8.
When the link cannot carry a stream the switch made fast, the callout and the
stream's line offer 60 fps first (its button turns the switch off), before any
quality is given up.

When the link cannot carry the quality (the Mac held frames back in three
seconds of five), the Mac says so in its log ("Link to iPad …: cannot carry Pro
…") and on the device's row in its menu, and tells the device, whose Settings
panel offers a quality that fits in 70 % of what the link carried, with a
button; a line over the picture says the same while the panel is closed. Every
device is judged, at home too. From a Mac too old to judge the link, the panel
suggests Low or Standard resolution when the round trip stays over 250 ms, as
before.

Coming home: a session through the remote door moves to the home network by
itself about 2 s after the network lists the Mac, by the same make-before-break
hand-over as a move off Direct Wireless, and the Mac goes back to the home
quality in one restart. It dials the home door over TLS, pinned to the Mac's
key the session already trusts, never plain: a Mac whose home door is plain (a
Sill for Mac from before 0.4.0, the CLI without `--pairing`), one that removed
this device or one to pair with again keeps the session remote. It chooses
among the rows carrying the Mac's tag one by one: a row that turns out not to
be the Mac (another key, another launch) is not dialed again while it is
listed, and the Mac's own row is still tried. A session made with Connect
Remotely stays remote.

The command-line host: `swift run -c release SillHost --remote` opens the
remote door for one run on any free port (`--remote=PORT` for a fixed one, but
not Sill.app's 7455 while it has Remote Access on), with a new identity each
run, and prints the pairing code and link in Terminal (again whenever a device
asks); `--internet` also admits paired devices from outside this Mac's networks
and VPNs; `--print-reachability` lists the addresses a device would get and
exits. A device paired with the CLI must pair again after it restarts; Sill.app
is the host to pair with for good.

To start over on the Mac: quit Sill, then `for k in remoteAccess remotePort
internetAccess remoteAddressName remoteDevicesSeen; do defaults delete
me.saffer.sill.mac $k; done`. The downloaded Sill for Mac (0.4.0 and later)
keeps the Mac's identity, its paired devices and Require pairing in the
data-protection keychain, not the login keychain: remove devices in Settings ›
Devices. A Sill.app you build yourself without the Developer ID provisioning
profile keeps them in Keychain Access › login: the key "Sill Remote Access" and
the passwords of service `me.saffer.sill.remote`. Deleting those makes that
build new to every device, which must pair again. On the device, a paired
Mac's row has Forget in its menu (touch and hold).

## Translations

Both apps are in English, Japanese (ja), Simplified and Traditional Chinese
(zh-Hans, zh-Hant), German (de), French (fr), Spanish (es), Korean (ko) and Brazilian
Portuguese (pt-BR), and follow the device's language
(on the Mac, System Settings › General › Language & Region, or Sill alone
under Applications). The English in the source is the key: a translation that
is missing shows the English.

- What gets translated: a SwiftUI literal (`Text("…")`, `Button("…")`, a
  `Toggle`'s title) by itself; text that reaches the screen as a `String` (an
  AppKit menu item, an alert, a status line, a sentence built in a policy)
  only through `String(localized:)`. A sentence is one key whole, never
  English fragments joined, so a language can order it its own way; plurals
  are whole sentences too. An `Int` interpolated into a localized string is
  formatted for the locale (7,455), so ports, sizes and codes go in as
  `String(n)`, and a `SillVersion` as `String(describing:)`.
- One English word at two places that need different words, or different forms, in
  another language ("Home", a group of Macs and a controller's button; "Low", a
  quality and a smoothing) has a key of its own at one of them:
  `String(localized: "Home (controller button)", defaultValue: "Home", comment:
  "…")`. The screen says the defaultValue, a translator sees both the English and
  the comment, and `Tests/checks/localization` holds the catalogs to it. The same
  goes for a noun put into a sentence: `ConnectionTest.Viewer.Inside` has "this
  Mac" as who does it, to whom it is done, and after a preposition. Never compare
  a word a person reads with an English literal: it is another word there.
- What stays English: what a host sends on the wire for a device to show
  (`VirtualDesktopWords.note` and its parts, `virtualDesktopName`, the sound's
  notes), so a device and a Mac of different builds read each other as
  before; Sill.log and the harness's lines; macOS's own errors.
- Where it is: `Packaging/Localizable.xcstrings` (Sill for Mac, compiled into
  Sill.app by `make-app.sh`) and `iOSClient/Localizable.xcstrings` (compiled
  by Xcode), with an `InfoPlist.xcstrings` beside each for the permission
  prompts (Sill Camera's one is `Packaging/CameraExtension-InfoPlist.xcstrings`).
  A sentence StreamProtocol says is in both.
- After changing words a person reads, run `Scripts/sync-strings.sh` and commit
  the catalogs with the change: it adds the new keys and marks the ones the
  source no longer says (`--drop-stale` takes them out). It needs Xcode, builds
  nothing and takes about four minutes. `Tests/checks/localization` fails
  until then. What must stay English though it looks like words for people
  goes in that check's `english.txt`, with why.
- To look: Sill.app's executable with `-AppleLanguages "(ja)"`; on the
  device, the app's language in Settings › Apps › Sill, which Sill's own
  Settings › Look › Language opens (on the Mac, Settings › General ›
  Language). Both rows show only while Sill has more than one language.

### Adding a language, or finishing one

You need a spreadsheet, not Xcode. German (`de`) as the example:

1. `Scripts/strings.py export de > de.csv` writes every sentence of both apps:
   the English, the translation, its state, which app says it.
2. Fill in Translation. `%@` stands for a name and `%lld` for a number: keep
   each once. In another order, number them as they come in the English:
   `%2$@ … %1$@`. Use Apple's own words for macOS and iOS (Settings,
   Accessibility, Screen Recording), never translate "Sill", and keep it plain
   and short. An English word that comes twice has another Key and a Comment on
   where it shows: give each the word that fits there. State is `translated` for what someone who speaks the language has
   read, `needs review` for a draft. A row left empty shows the English.
3. `Scripts/strings.py import de de.csv` puts them into the catalogs, or says
   which rows have a placeholder wrong and changes nothing.
4. For a new language, `Scripts/strings.py add de` lists it in both apps.
5. `Tests/checks/localization/run.sh`, then a pull request with the
   catalogs, `Packaging/Info.plist` and the iOS project.

`Scripts/strings.py missing ja` lists what a language still lacks. A draft that no
native speaker has read is `needs review`; docs/localization-glossary.md holds each
language's words, and a reviewer follows it or corrects it there. A language
whose nouns have more forms than one and many (Polish, Russian) needs its counts
written as plural variations, in Xcode or in the catalog's JSON: the table leaves
those out, and the check says when a form is missing. If you can't run the
scripts, ask for the table in an issue and attach it filled in.

## Test tools

None of these needs a device. `docs/BUILD-AND-RUN.md` has the complete list,
with the test-only environment variables and the recipes for headless tests of
Direct Wireless Connection and remote access.

### The pure checks

`Tests/checks/run-all.sh` compiles the files that decide things (the rules, not
the views: discovery and the session's path, the wire format, pairing and the
doors, what a host takes of a device's input, the encoder's bookkeeping, where
the layouts put things, and so on) on their own with a check each, and runs
them: over an hour for all of them, no device, permission or encoder, so name
the ones your change touches. `--mutants` also checks that each check fails when
its file is changed in one place (many hours). Each check says what it checks in its own folder's `README.md`, and
`Tests/checks/list.sh` prints them all: no list of them is kept by hand, here or
anywhere (`Tests/checks/README.md` says how to add one). CI
(`.github/workflows/ci.yml`) runs them on every push to a pull request that is not a draft, on a
draft only when asked (docs/release-checklist.md, "A draft is checked only when asked"), and on
`main`, a third of them on each of three Macs (`run-all.sh --shard`), beside `swift build -c release`
and the iOS app's build for the simulator; "Build and check" is green when all of it passed;
its mutants run, by hand, reads the checks with mutants from the folders.

### The test client and the relay

`Scripts/sillclient.py PORT [seconds] [desktop|none|window:ID] [flags…]` speaks
the wire format as a device would, and prints what the host sends. For
example, a device's settings change, checked against the host's answer:

```
python3 Scripts/sillclient.py PORT 8 desktop --set=bitrate=25000000@3 --expect=bitrate=25000000
```

Its docstring lists every flag: timed changes and picks, stats as a named
device, the remote door with pairing, the Mac's menus (`--menus`, `--fetch`,
`--press`), a keyframe request (`--keyframe@T`: the summary's "keyframes at"
shows the one it brought), a literal viewport (`--raw9=JSON@T`, which a host
refuses outside its bounds, with a line: Windows sized for a device, above),
and more. It checks every argument
before it connects, and a bad one exits 2. The synthetic hosts do not
advertise over Bonjour, so this client, or the simulator's `-SillConnect`, is
how to reach them; `lsof -nP -iTCP -sTCP:LISTEN -a -p <pid>` finds the port.

Input (`--move`, `--tap`, `--key`, `--input`) goes only to a `--synthetic` host
on this Mac, which posts nothing. With `SILL_TEST_INPUT_LOG=1` such a host
prints each event it would have posted, a key with its flags and a click with
the modifiers the last key would have left for it and where it goes, a scroll
with its point deltas, phase and place (`Test input: scroll dy -12 dx 0,
gesture changed (none) at 833,442`; positive dy moves the content down, and a
trackpad's or a wheel's scroll lands where the pointer is, every event of it), and the
check each key's up arms (`KeyUpCheck`, read on a real host a quarter of a
second later), so what a device's keys and buttons leave behind (the Spotlight
key's ⌘, a modifier held when a device leaves or the host stops, a button
whose stream stopped under a drag) can be seen without touching the Mac:

```
SILL_TEST_INPUT_LOG=1 SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_POINTER_PATH=$T/path .build/release/SillHost --synthetic
python3 Scripts/sillclient.py PORT 3 desktop --input='{"key":{"hidUsage":44,"down":true,"modifiers":1048576}}@1' \
    --input='{"key":{"hidUsage":44,"down":false,"modifiers":1048576}}@1.05' --tap=0.5,0.5@1.5
```

(`$T/path` holds one line, `0 756 474`: the scripted pointer gives the test
pattern a place for input to land.) `--key=USAGE,HOLD@T` holds the key HOLD
seconds before its up. When the Mac stops serving a device (Remove, Require
pairing turned on, Remote Access or internet access turned off), such a host
says where that device's input stops landing (`Test input: iPad is no longer
served: only the up of a key or a button it holds down goes from here on.`):
after it, only those ups are posted for it, and the rest is counted as
`in.revoked`. `--gesture=NAME[,FINGERS]@T` sends a
pattern a place for input to land.) `--key=USAGE,HOLD@T` holds a key down for
HOLD seconds, pinging four times a second meanwhile as a device does (the host
repeats a held key only while its device is heard from), and `--ping=0.25` pings
so for a whole run (a key held with `--input`). The left arrow held 1.2 s, with
the input log on:

```
python3 Scripts/sillclient.py PORT 6 desktop --key=80,1.2@2
```

prints `Test input: key 123 down (none)`, `Test input: key 123 repeats after
0.50 s, every 0.033 s`, about twenty `Test input: key 123 repeat (none)` from
half a second on, then `Test input: key 123 up (none)`. `--gesture=NAME[,FINGERS]@T` sends a
trackpad gesture (kind 28), and, like the input flags, only to a `--synthetic`
host on this Mac, which posts nothing. The clipboard's flags (`--clipboard`,
`--copy`, `--copy-bytes`, `--raw32`, `--expect=clipboard=`) are under The
clipboard, above: with `SILL_TEST_PASTEBOARD` the host's pasteboard is a
private one, never this Mac's clipboard.

`--pen=PHASE[,X,Y[,P[,ALT,AZ]]]@T` (or `--raw45=JSON@T`) sends an Apple
Pencil's message (kind 45), like the input flags only to a `--synthetic` host
on this Mac, which posts nothing:

```
python3 Scripts/sillclient.py PORT 5 desktop --pen=hover,0.3,0.5@1.5 --pen=down,0.3,0.5,0.2@2 \
    --pen=move,0.4,0.5,0.8,1.0,0@2.2 --pen=up,0.4,0.5@2.4 --pen=leave@2.6
```
`SILL_TEST_DESKTOP_FAIL=<n>` (a `--synthetic` host only) makes the first n starts of the Desktop's capture fail where the capture would start, as ScreenCaptureKit's "Start stream failed … The stream is nil" did on 2026-10-28: with 1 the host's one more try streams it; with 2 that try fails too, nothing streams, and a device asks for the Desktop again when its 10 s spacing ends (the console's `session: … asking for it again`).
`SILL_TEST_NO_SCREEN=1` (a `--synthetic` host only) keeps the window catalog off ScreenCaptureKit altogether: the window list stays empty and no thumbnail is taken, so a headless test host asks macOS for no screen recording, which otherwise counts against the grant of whatever launched it and brings up macOS's reminder after every rebuilt binary.

A TLS door (the remote door, and the home door of `--pairing` and Sill.app)
charges an address for each connection that ends without being admitted, and
for each pairing connection's kind 19 (`--pair-ask`, `--pair-url`,
`--pair-code`): a tenth of a failure, a tenth for each second it waited at
least, one more for every 2 s it waited beyond the first 2 (up to its
deadline: 4 s for the handshake, 4 s more for a kind 19, so a `--pair-hold`
longer than that is cut, and refused), and at least one when the door refused
it. Five failures in a minute refuse the address for 5 minutes (twelve in 5
minutes from an IPv6 /64's addresses, the /64, one address counting six at
most), and a paired key that gets in clears its address. So a test that
abandons or fails many connections from 127.0.0.1 (a run of `--pair-hold`s,
five `--expect-tls-fail`s, a client that connects and closes again and again,
or keeps one waiting unadmitted for a minute, fifty pairing requests a minute)
meets that backoff as an attacker would (`--flood`'s resets mostly never reach
the door), and the host says so ("Home door backed off 127.0.0.1 for 300 s:
its connections waited without being admitted, or were refused.");
`SILL_TEST_BACKOFF_SECONDS=<s>` shortens it on a test host.

`Scripts/sillrelay.py --listen 0 --to HOST:PORT [--delay-ms N] [--rate-mbps R]
[--blackhole-after S] [--record PREFIX]` sits between a client and a host, and
slows or cuts the link. TLS passes through.

A saved Mac's remembered VPN addresses (Remote access, above) on a simulator of
your own, against a `--synthetic --remote` host: pair with the host's link
(`-SillPairURL`), then write a saved record whose list is a vpn-kind
`localhost` at a relay's port (`{"host":"localhost","port":Q,"kind":"vpn","via":"Tailscale"}`,
`sillrelay.py --listen Q --to 127.0.0.1:P`) through the app's own preferences,
`xcrun simctl spawn UDID defaults write <the app's data container>/Library/Preferences/me.saffer.sill.plist Sill.savedMacs -string '<JSON>'`
(`xcrun simctl get_app_container UDID me.saffer.sill data`), and dial it with
`-SillDialSaved 1`: the host's kind 18, which never lists that address, leaves
it remembered (the console's "VPN addresses remembered: localhost …"). Start
the host on another port behind the same relay and dial again: the Mac's list
answers nothing, and the remembered address, last in the dial's list
("(remembered)"), connects. A loopback path has no tunnel, so a remembered
address that stays silent reads as this device's VPN off.

### The pacing harness

`Scripts/pacing/run.sh` measures how the host paces a session away from home,
this tree's StreamServer.swift against origin/main's (`--base REF` for
another), with no encoder, Screen Recording or device: the host fed fake frames
of chosen sizes, a shaped path (a rate, a delay, a queue, a dip, a dead path)
and a stand-in device that reads, pings and judges liveness as the app does,
all on 127.0.0.1. It prints each case against its gate
(docs/remote-bundle-plan.md §11), and the link's gates from what this tree's
host judged of each device's link ("Link: behind …" in its log): about 25
minutes, `--full` about 45, and it waits while the Mac is busy (a load average
of 20 or more), since a busy Mac makes a stalled path of any link. `--list`
shows the cases.

### The sound harness

`Scripts/audio/run.sh` checks the Mac's sound end to end with no encoder,
capture, speaker or device (docs/audio-plan.md H5, H6, H8): the real
StreamServer and the sound's host files with the test tone (440 Hz and a click
at each whole second of the wall clock) and fake frames, both doors on
127.0.0.1, and `Scripts/audiocheck.swift`, a device that decodes every packet
and finds each click where its stamp says; at home, 1024-frame chunks, pauses
and a source change on two devices, and away through Scripts/pacing's
bottleneck and the relay. About 7 minutes; `--cases` and `--list` as for the
pacing harness. `Scripts/pacing/run.sh --sound` runs the pacing cases without
and with the sound (the host's and the stand-in device's `--audio`), so its
gates judge the run with sound.

### The menus' test app

`Scripts/menufixture.swift` is a small AppKit app with menus of known contents
(marks, shortcuts, a dimmed item, one retitled at every look, a slow action,
submenus three deep, 300 and 600 items) that can never come to the front, and
whose one window is off every display. Signals change its menus the way apps
do: SIGUSR1 and SIGUSR2 give Probe › Rebuilt a new menu, SIGHUP inserts an item
at the top of Probe in place, and SIGALRM gives Probe itself a new menu. A
synthetic host started with `SILL_TEST_MENU_PID=<its pid>` streams the test
pattern with the fixture's menus, so the menus are read and chosen without
touching a real app; the fetches and choices of `sillclient.py` refuse to run
without that variable (a fetch carries the title its menu was shown under, as a
device's does: the host reads a menu only under that title).
`Scripts/menu-check/run.sh` runs the host's menu reader and mirror against the
fixture without a host (it needs Accessibility for whatever runs it, and an
unlocked screen: nothing presses a menu under the login window), and its
`close` step WindowSizer's Close against the fixture's second window, Slow
Close, also off every display, whose close holds the fixture 4 s: the press
must come back within its own 1 s, as no answer. The file's header says how to
build and run it.

### The update harness

`Tests/update-harness/run.sh [--keep]` (docs/one-click-update-plan.md §11, G2) compiles
UpdateInstaller and the pure update files with its own `main.swift`, makes test apps
(a tiny executable signed ad hoc as `me.saffer.sill.updater-test`, versions 0.9 to
1.2, some changed after signing), zips them with ditto and with `make-zip.py`'s
hostile kinds, starts `server.py`, a stand-in for GitHub's release API and download
hosts on 127.0.0.1, and runs every case: the installs, each refusal with the
installed copy's tree unchanged, the requests (Sill's User-Agent, no credential or
cookie), the launch check against a running process, where an app runs (a folder
made read-only, a link, a disk image writable and read-only, made with hdiutil
under `.build` and never browsable), the staging folders, a stop beside the
release, and the watcher (a new copy that proves itself, quits at once, never
proves itself, writes another token; the old copy changed while it waited; a
process that isn't the new copy, never stopped). The trust, the
endpoints and the update key are the harness's own; nothing in Sill.app can take
them. With the genuine v0.6.1 zip in `.build/updater-scratch/release-v0.6.1` (a
read-only `gh release download v0.6.1 --repo Saffsanity/sill --pattern Sill.zip`),
it also runs `Trust.release`'s every rule, with the harness's key, against Sill's
real signature: installed over a 0.6.0, refused for the same version, a tag that
isn't its version, another team, a tampered, an ad hoc and an unstapled copy, and
each slice's cdhash as codesign prints it. It never touches /Applications, a
keychain or Sill's defaults, and launches no app (the launch check's and the
watcher's test executables run directly, never through Launch Services: the
watcher's launcher there is `launch.sh`, Sill.app's is `/usr/bin/open`);
everything is under `.build/update-harness`, removed at the end.
`Tests/update-harness/mutants.py [NAME…]` changes UpdateInstaller in one place
at a time, and runs the harness on each copy (each must fail it; several
minutes each; names pick some).
`Tests/update-harness/sign-test.sh` runs `Scripts/sign-update.sh` against a
stand-in `gh` (in `.build/update-sign-test`) serving the genuine v0.6.1 (and a
release run's record and artifact for `--run`), with a throwaway key file and the
tests' key (`UpdateManifest.testKeySeed`, which no Sill trusts, the only key the
test-only `SILL_SIGN_TEST_BUILT_FROM` goes with) and the signer installed in a
scratch folder: nothing is uploaded anywhere, and the login keychain is never used.

### The restore probe

`Scripts/restore-probe/run.sh` checks that a window Sill sized goes back, with
the real `WindowSizer.resize` and the restore the host runs, against a window
of its own (`owner.swift`, in a bundle that never comes to the front, at the
lower left behind every other window): fourteen steps (a stop, a rotation's
re-fit, moved, moved then re-fitted, resized, an app's minimum, a window that
closes, the nudge at a display's edge, a window that cannot be resized, an app
that does not answer, the virtual display's way home worked out without a
display, two windows, an app stopped with `SIGSTOP` during a fit so its size
goes unanswered and lands once it runs again, and the left edge dragged in
before a re-fit), each frame before, during and after, in about 35 s. It
touches no other window, posts no input and makes no virtual display, and the
front app must not change. It needs Accessibility and Screen Recording for the
terminal, and an unlocked screen: while the screen is locked the window server
shows a new window transformed and Accessibility lists none, so it says so and
exits 2.

### Test arguments for the bare app

`.build/release/SillMenuBar` is Sill.app without its bundle. It keeps its
settings in the defaults domain `SillMenuBar` (delete it after), and takes:

- `--synthetic`: the test pattern, off Bonjour; the port is in the "Status:
  Test Pattern Mode" line.
- `-SillLogFile <path>`, `-SillSetAfter '<s> key=value[,key=value][; <s> …]'`
  and `-SillQuitAfter <s>`.
- `-SillRenderPreviews <dir>`: the Settings panes, the menu's cards, the
  glyphs and `menu.txt`, with no permission needed. Render them from
  `.build/Sill.app/Contents/MacOS/Sill` to see what Sill.app looks like: only
  the bundle's copy records the real SDK, and the bare binary draws the pre-26
  look.
- A setting as a launch argument, such as `-maxFPS 60`, for one run. Sill.app
  takes these too.
- The Settings window on a short screen (issue #59):
  `-SillSettingsAfter '<s> <tab>[; <s> <tab> …]'` opens Settings on that tab
  (its name or the start of one: `remote`, `general`, `displays`, `virtual`) s seconds
  after launch, as the menu does, and 0.6 s later prints the window's frame,
  the pane's whole height and how much of it shows ("shows 596 of 909,
  scrolls"), the visible frame it fits in and the cap. A step can also be
  `close`, `report` (print the window as it stands), `end` (scroll the pane
  to its last row) or `height=<points>`
  (as `-SillTestScreenHeight`, `0` for the screen's own, then the screens'
  change is posted as the Dock or a display would). `-SillTestScreenHeight
  <points>` makes the window fit the top `<points>` of the screen's visible
  frame, as if the screen were that short with the Dock at its bottom, and
  `-SillSettingsShot <dir>` writes each step's window (title bar, toolbar and
  pane) to `<dir>/settings-<s>s-<tab>.png`. The window's frame is saved in
  the `SillMenuBar` domain (`NSWindow Frame SillSettings`); a launch argument
  of that name places it for one run. For example:

  ```
  SILL_TEST_LOOPBACK=1 SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 \
    .build/release/SillMenuBar --synthetic -SillTestScreenHeight 700 \
    -SillSettingsAfter '2 general; 4 remote; 6 height=500; 8 height=0' -SillQuitAfter 10
  ```

Sill.app itself ignores every `-Sill…After` argument, `-SillTestScreenHeight`,
`-SillSettingsShot` and `-requirePairing`, with one line each. Sill.app here is
its code wherever it runs from, known by what it is, not by its folder's name
(`AppIdentity`, `Tests/checks/test-host`): signed as `me.saffer.sill.mac` or
with any certificate (or a signature it can't read), a bundle whose identifier
is Sill's, or a `.app`. Only the bare binary as `swift build` makes it (the
linker's ad hoc signature, no Info.plist) takes the hooks; a copy of it in a
scratch bundle with Sill's Info.plist ignores them too. Sill.app's code in a
folder that is not a `.app` (a renamed copy, a link to its executable, that
scratch bundle) says why first, a renamed copy of Sill.app as: "Running from
…/Sill.bin, which is not a .app, as Sill.app itself (signed
me.saffer.sill.mac): it takes no test hook."

`--encoder-selftest` and `--virtual-display-selftest` work in the app too.

### The iOS debug harness

Debug builds of the iOS app take launch arguments that set up a screen in the
simulator:

- `-SillLayout 951x669` or `669x951` (the inner display of iPhone Duo, in
  landscape and portrait), `466x678` or `678x466` (its cover), or a phone's
  stream screen (its screen less the status bar: `402x812` for an iPhone 18
  Pro upright, `440x894` for a Pro Max): a fake screen of that size. The
  Duo's four sizes have the safe area that display gives Sill (the home
  indicator's 34; on the inner display the status bar's strip, 84 pt at the
  right sideways and 82 at the top upright, but on the stream screen with
  `-SillHinge half` or `flat`, upright or sideways, which hides it; on the
  cover its camera's 84 pt strip, at the right upright and the left on its
  side);
  `-SillSafeArea T,L,B,R` sets another.
  The first guesses, `1000x710`, `710x1000`, `500x710` and `710x500`, still
  work, with none. One larger than the simulator is drawn scaled down to fit,
  laid out at its own size. One that reaches into the simulator's own safe
  area (a phone's whole size on that phone) runs its trackpad past its bottom
  edge: photograph it on a larger simulator, or in the normal app.
- `-SillHinge half|flat|closed` stands in for the Duo's hinge and fold (a
  40 pt band across the middle of the fake screen's longer side): `half` is
  the book pose sideways and the laptop pose upright. Without it the harness
  knows no hinge, even on the Duo's simulator. To fold and turn that
  simulator itself, `Tests/duorig/run.sh UDID pose book` (or `laptop`,
  `flat-portrait`, `flat-landscape`, `closed-upright`, `closed-side`) and
  `run.sh UDID shot <pose> FILE.png` (TEST ONLY: Device Hub's own events,
  posted inside the simulator; its README).
- `-SillLive 1`: a real client inside that frame. Otherwise the Mac is a mock,
  and `-SillActive none|desktop|<windowID>` picks what it streams.
- `-SillDrawer 1`, `-SillSettings 1` (with `-SillSettingsCase …` for the
  settings of the mock Mac) and `-SillConnectCase …`: the drawer, Settings or
  the connect screen in a given state. Settings is a whole-screen pane
  (docs/settings-pane-plan.md): the console's `settings: …` line says how it
  sits on the screen ("two columns 423.5 pt wide, the Mac's at 16, this
  device's at 511.5, their scroll views 0–455.5 and 495.5–951, the fold
  455.5–495.5 between (951×669, 34 pt kept at the bottom)" in the book pose;
  "one column 600 pt wide at 266.5, its scroll view 0–1133 (…)" on an iPad
  mini on its side; the last the home indicator's room it was given), and
  `-SillSettingsEnd 1` starts each of its parts at its end. Large type and
  right to left need no flag of Sill's: the system's own launch arguments,
  `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXL`
  and `-AppleTextDirection YES -NSForceRightToLeftWritingDirection YES`, set them
  for one run (`Scripts/harness-photos/settings-pane-duo.cases` and
  `settings-pane-ipad.cases` photograph the pane with them).
- `-SillConnectCase tiles`: the connect screen's tiles (six, in Home, Work and
  Other: the Mac mini twice, its Wired row taken for it by its name and its
  Remote row, with its one picture; two more saved Macs with a picture each;
  the Office iMac, not saved, and the Mac mini (2), no picture kept, with the
  placeholder); `-SillVideoSize 1920x1080` gives the pictures that shape. `-Sill.connectionStyle list` (or `tiles`) and
  `-Sill.macGroups '{"HOMEPAIRING6":"Home"}'` set the arrangement and the
  saved Macs' groups, by Mac ID, for one run, in the mock and in the normal
  app; the groups are never written back. With neither the argument nor a
  stored choice the arrangement is tiles, the default since 2026-10-27, so
  every connect case shows tiles unless `-Sill.connectionStyle list` gives
  the list main showed by default before. A launch argument outranks the
  switch beside the title, so to try the switch write the default instead
  (with Sill not running, `plutil -replace Sill.connectionStyle -string list
  "$(xcrun simctl get_app_container <udid> me.saffer.sill data)/Library/Preferences/me.saffer.sill.plist"`;
  a `simctl spawn … defaults write` never reaches the app), or let `-SillStyleToggleAt <s>[,<s>…]` toggle
  it at those seconds after the connect screen shows, as the switch does (the
  choice is stored); the console says `connect: tiles (Sill.connectionStyle
  unset)` as each connect screen shows, and `connect: tiles → list at 4.0 s`
  at each toggle.
- `-SillHUD 1`: fps, frame age, round trip and frame size over the stream.
- With tiles on, the console's `tiles:` lines say whether Disconnect asked the
  Mac for a keyframe, when it came, and how the picture was decoded or why
  none was kept. In a live session to a synthetic host on this Mac's
  loopback, `-SillSettingsScript '8 disconnect'` takes the panel's Disconnect
  8 s after the first window list; `SILL_TEST_KEYFRAME_IGNORE=1` on the host
  stands in for a Mac that skips the request (the picture is the keyframe
  kept, 300 ms later).
- `-SillLayerFail <s>[,<s>…]` (the normal app and `-SillLive 1`): at each of
  these seconds after the launch's first picture a frame that cannot decode
  goes onto the display layer, so the picture's recovery runs for real (the
  layer's notification, the flush, one ask for a keyframe, the Mac's keyframe;
  If the picture freezes, below). Against a synthetic host with
  `SILL_TEST_STILL_AFTER=3`, a still window whose picture comes back only
  through that ask, `-SillLayerFail 6,6.6,12` shows the spacing: one ask at
  once, then a repeat held for 4 s and one for 8 s; the host logs one
  "Keyframe for …" per ask and no second "Synthetic capture". With
  `SILL_TEST_KEYFRAME_IGNORE=1` on that host the first ask goes unanswered,
  and the device asks again 4 s later ("keyframe: no keyframe 4.0 s after the
  last ask; asked again"). `-SillKeyframeLost <n>` throws the first n
  keyframes that end a wait away, as though the layer still read failed when
  they came: the picture counts as back and lost again ("flushed with the
  keyframe it waited for"), and the next ask waits a repeat's 4 s.
- `-SillBrowserFail N` (the normal app and `-SillLive 1`): each of the first N
  network browsers is reported failed as iOS reports a suspended app's
  (-65569), so the device makes it again after 1, 2, 4… s; the simulator's
  browsers use this Mac's own mDNSResponder, which never cuts them. Sending the
  app to the background and back (`xcrun simctl launch <udid>
  com.apple.Preferences`, then `xcrun simctl launch <udid> me.saffer.sill`)
  makes the network browser again, and the nearby one if it runs. The console
  says "browser: …", and the automatic reconnect's dials "reconnect: …".
  `-SillConnectCase asleep` shows the connect screen's line after three dials
  that did not connect.
- `-SillConnect 127.0.0.1:PORT`: connect by address, also in the normal app.
  There, and under `-SillLive 1`, `-SillDrawer 1`, `-SillSettings 1` and
  `-SillScaleOpen 1` open theirs 1.5 s after the stream starts (the Aa ruler
  only while a window streams: over a synthetic host's Desktop Aa is hidden,
  and the console says the ruler stays closed). `-SillScaleScript '5 1; 9 off'`
  sets Aa's value at those seconds as the ruler's release does, whatever
  streams, so a synthetic host's `[1s]` lines show `win.fitOff` for a scale
  then Off.
  `-SillDrawerSearch <text>` makes the open drawer search for that text with
  the keyboard up for its field.
- `-SillKeyboard 1` brings the software keyboard up in a live session (in the
  mock it only lights the button), and `-SillKeyboardToggle 5,8.5` toggles it
  at those seconds as the Keyboard button does. A simulator shows it only
  while UIKit there counts no hardware keyboard: a fresh one (keys from
  `Tests/keyrig` make it count one for good).
- `-SillHardwareKeyboard 1` or `0`: a hardware keyboard attached, or not, for
  the run, whatever GameController says. A simulator's GameController always
  counts the simulator's own keyboard, so the input view takes the keyboard by
  itself there unless this says `0` (it draws nothing either way). The console
  prints `keyboard: …` for what the rule does and `hwkey: …` for every key.
  `-SillKeyProbe 1` adds GameController's own view of each key,
  `-SillEscViaCommand 1` hands Esc on from `pressesBegan` so its key commands
  take it, `-SillMacKeyCommands 0` or `1` turns the ⌘ shortcuts' key commands
  off or on (on by default only on a Mac running the iPad app, #129), and
  `-SillTurnAt 6,12` turns an iPhone's scene at those seconds.
- `-SillInputTest 1`, with `-SillConnect` on this Mac's loopback: the portrait
  key row taps cmd, esc, shift and ctrl and the trackpad strokes, taps and
  scrolls, through their own code, once; in every layout the stream's input
  view then sends Esc and ⇧Esc through its key command, a trackpad's scroll
  with its coast and a wheel's. A synthetic host posts nothing (it
  counts input as `in.dry`), but a real host, Sill.app included, posts it on
  this Mac: point it only at a synthetic host, or put a relay that drops
  input in front of the host.
- The console prints `viewport: 386×241 pt, scale off, 60 fps` for each
  viewport the stream screen sends the Mac, and on a phone held upright
  `trackpad: 412×389 pt, vertical span 257.5 pt` when the pad or its span
  changes and `keyboard: up, 320 pt tall, its top at 574 pt in the stream
  screen; the key row ends 10 pt above it, …` once the keyboard has moved.
  `keyboard frame: top 455.5, 495.5 pt tall` (or `none`) is the software
  keyboard as UIKit reports it, and on the Duo's inner display upright
  `keyboard: the row 500–551 (51 pt): the glass at 555, 59 pt under the
  fold's edge at 496 (read: 0,555 669×396; reported 455.5)` where the key row
  goes alone, `keyboard: the toggle at 14,395 (44 pt): …` where the Keyboard
  toggle stands in at the picture's bottom leading corner (the left one; the
  right one right to left) under a tall keyboard (the emoji keyboard,
  Pinyin) or a glass not known, `keyboard: nothing yet (a reading on its
  way)`, or `keyboard: none` (#215, docs/iphone-duo-plan.md, "The keyboard
  toggle"). How each glass was read: `keyboard: change: …` (a show, a
  switch, a fold), `keyboard: looked: …` (the keyboard's own views, until it
  is first put away), `keyboard: assumed …` (the last readings, at once),
  `keyboard: reload …` and `keyboard: read …` (a reload of the input views
  and the report it brings), `keyboard: remembered: …` (the hints, kept as
  `Sill.keyboardHints`; delete that key, or the app, to start with none).
  `-SillKeyboardProbe 1` prints every keyboard notification with its begin
  and end frames, its duration and whether it is a reading, and the
  keyboard's views when a look tells nothing; `-SillKeyboardReadDelays
  '0.05,0.1'` and `-SillKeyboardReloadCap N` change when and how often it
  reloads, for tests. On the iPhone Duo simulator folded into the laptop pose
  (`Tests/duorig/run.sh UDID pose laptop`), the mock at its own size,
  `-SillLayout 669x951 -SillHinge half -SillKeyboardToggle 1.5`, raises the
  real keyboard under the row; the emoji key, ABC and the Globe key need a
  tap inside the simulator (the Simulator app's window, or XCUITest), and
  `-AppleLanguages '(zh-Hans-CN, en-US)' -AppleLocale zh_CN` gives Sill the
  Chinese (Pinyin) keyboard beside English. A switch behaves differently
  before and after the keyboard is first put away (iOS reports it only
  before): test both.
- Arrow Keys and Function Keys: `-Sill.arrowKeys 1` turns an iPhone's switch on
  for one run (in the normal app too), `-Sill.functionKeys 1` any device's, so the
  key row upright slides, with the arrows and F1 to F12 after shift;
  `-SillKeyScroll toggles|arrows|functions|end|<page, from 1>` starts it on that page,
  `-SillSpecialKeys 0` is a Mac from before the icons, and `-SillSettings 1
  -SillSettingsScroll keys` shows the switches in their Keys group. The pure
  rules, `PhoneKeyRow` and `FunctionKey`, are checked by
  `Tests/checks/phone-key-row` and `Tests/checks/function-keys`.
- Send ⌘ Shortcuts: `-SillSettingsMac 1` shows its row in the Keys group, and no
  Touch Mode, on a simulator as on a Mac running the iPad app (nothing else acts as on a Mac),
  `-SillSettingsScroll commands` opens Settings at it, and `-Sill.macKeyCommands 0`
  turns it off for one run (in the normal app too).
- Larger Picture: `-Sill.largerPicture 1` turns the device's switch on for
  one run (in the normal app too); it acts while a window streams, which the
  mock does unless `-SillActive desktop` (or `none`) says otherwise, and the
  console's `larger picture: the switch on, the Desktop streams: the standard
  arrangement` says what the rule made of the switch and the source;
  `-SillVideoSize 848x844` gives the mock's
  frame another shape, so the harness draws a window the Mac fitted to the
  picture's room (2800x1800 otherwise); `-SillLargerPictureToggle 4,8`
  switches it at those seconds as the panel's switch does (leave out
  `-Sill.largerPicture`, which would hold it).
- Picture in Picture: `-Sill.pictureInPicture 1` turns the device's switch on
  for one run (in the normal app too); `-SillPiPSupported 1|0` says iOS has it
  or not, for the panel's photos (`-SillSettings 1 -SillSettingsScroll pip`),
  while AVKit's own answer decides whether a controller is made. Live, with the
  switch on: `-SillPiPStartAt <s>` starts it s seconds after the picture is first
  offered, as iOS does as Sill leaves (a Debug build only: a stand-in for
  leaving); `xcrun simctl launch UDID com.apple.Preferences` then sends Sill to
  the background and `xcrun simctl launch UDID me.saffer.sill` brings it back;
  `-SillPiPPauseAt 5,9` presses the window's pause, then play;
  `-SillPiPLockAt <s>` locks the device as iOS says it; `-SillPiPSession
  active|inactive` holds the audio session active while a picture is offered
  or shows (a device's default), or never (the simulator's). The console's
  `pip:` lines say what happened.
- Full screen (docs/full-screen-plan.md): `-SillFullScreen 1` starts with
  Sill's controls hidden (in the mock, live and in the normal app), and with
  it `-SillFullScreenReveal 0.4` catches the swipe in 40% of the way, its
  preview photographed; `-SillFullScreenHint 1` (or `hold`, kept up; `refused`, the
  card of a Settings › Full Screen that hid nothing) the hint;
  `-SillFullScreenRoom screen|housing|safe` where the hidden picture goes;
  `-SillFullScreenToggle 3,6`, `-SillFullScreenSwipe 9` and `-SillShakeAt 12`
  hide or show (as Settings › Full Screen and the swipe in do), play a swipe
  in and shake at those seconds; `-SillFullScreenTakeBack 2` plays one taken
  back (it springs back), and `-SillRevealSlow 20` makes the swipe in's own
  animations twenty times slower, so a photo catches them mid-way;
  `-Sill.shakeToShowControls 0` turns Shake to Show Controls off for one run. The console's `full screen:` lines say what
  happened, and in a Debug build `reveal:` lines give every touch the swipe in
  judged at the left edge (where it landed, why it was let go, when it began)
  and each lift's travel, speed and verdict; `full screen: Sill's window
  fills the screen: …` gives the window's and the screen's frames.
  `-SillSettings 1 -SillSettingsScroll fullscreen` opens the panel at the
  rows (after Frame Rate). The swipe in itself is proved in the touch rig:
  `RIG_ONLY=edge Tests/touchrig/run.sh NAME` (the controls shown, then hidden),
  `RIG_ONLY=reveal RIG_ORIENT=landscape` on an iPhone-idiom simulator for the
  hidden strokes on its side, then `Tests/touchrig/compare.py --edge` against
  main's surfaces, and `compare.py --all` for every other stroke.
- `-SillAXDump <s>`: `s` seconds after the stream screen shows, the console
  lists its accessibility elements in the order the tree hands them to
  VoiceOver. SwiftUI builds that tree only for an assistive technology, so on
  a private simulator first `xcrun simctl spawn UDID defaults write
  com.apple.Accessibility ApplicationAccessibilityEnabled -bool true`.
- `-SillIdiom pad`: a screen taller than wide and narrower than 600 pt is
  drawn as an iPad draws such a window (the compact halves), not as a phone
  does, so an iPhone simulator can photograph it; `phone` the other way
  round. The Settings panel's "This iPad" or "This iPhone" follows it too.
- Pairing at home: `-SillServiceType _silltest._tcp` (only test hosts
  registered under that type are rows), `-SillHomeDoor paired|open|plain`
  (what a `-SillConnect` address counts as), `-SillCableTest 1` (this
  device's path counts as the cable) and the connect screen's `home…` cases;
  `docs/BUILD-AND-RUN.md` has them all.
- `-Sill.trackpadGestures 0` turns the device's Three-Finger Gestures off for
  one run, `-SillSettingsScroll gestures` opens the Settings panel at that
  group, and `-SillVoiceOver 1` shows it as with VoiceOver on. Under `-SillLive 1`, `-SillInputScript '3 gesture swipeUp'` sends a
  gesture through the app's own path, only to a test host on this Mac.
- `-Sill.pencilPressure 0` turns Pencil Pressure off for one run, and
  `-SillSettingsScroll pencil` opens the Settings panel at it (an iPad's).
  Under `-SillLive 1`, `-SillInputScript` takes `pen hover|down|move|up,X,Y[,P[,ALT,AZ]]`
  and `pen away`: an Apple Pencil over the stream, with no Pencil, through the
  app's own path (as a pen's, or the mouse's with the switch off or a Mac that
  takes no pen), only to a test host on this Mac.
- `-SillZoom '2.5@0.3,0.4; 3 0.1'` zooms the picture (in the mock, live and in
  the normal app): at 1 s by 2.5 about that fraction of its pane, at 3 s by 0.1,
  a pinch all the way out, each as a pinch's step and the lift's settle. Under
  `-SillLive 1`, `-SillInputScript '2 pinch 2.5@0.3,0.4; 4 touch 0.5,0.5; 5 tap
  0.25,0.25'` pinches through the stroke rule's own path, taps at a fraction of
  the pane on screen (the console says where in the frame it went out) and at a
  fraction of the frame (where the zoom shows it), only to a test host on this
  Mac. `-SillHitTest '6 500,40; 500,300'` prints what UIKit's hit test finds at
  those window points at 6 s (the zoomed picture is never a touch's target).
- `-Sill.touchMode trackpad` sets the device's Touch Mode to Trackpad for one
  run (in the normal app too), and `-SillSettingsScroll touch` opens the
  Settings panel at its row.
- `-Sill.reverseScroll 1` turns the device's Reverse Scrolling on for one run
  (in the normal app too), and `-SillSettingsScroll reverse` opens the Settings
  panel at its switch. Under `-SillLive 1`, in a layout with the portrait
  trackpad (`-SillLayout 710x1000`), `-SillInputScript '3 drag 0,60; 6
  padscroll 0,40; 9 scroll 0,40; 12 wheel 0,-30'` drags a finger over the
  picture, scrolls two fingers on the pad (both with their coast), and scrolls
  a connected trackpad and a mouse's wheel, each through the app's own path and
  only to a test host on this Mac. A synthetic host with `SILL_TEST_INPUT_LOG=1`
  and `SILL_TEST_POINTER_PATH` prints each scroll's deltas, so the switch shows
  in their sign: the drag's and the pad's turn around, the trackpad's and the
  wheel's never.
- `-Sill.followPointer 1` turns the device's Follow the Pointer on for one run
  (in the normal app too), and `-SillSettingsScroll follow` opens the Settings
  panel at its switch. Following itself needs the portrait trackpad's pointer to
  move over a zoomed picture (`-SillZoom`), which the pad's DEBUG input script
  does only in a session with a test host on this Mac (`-SillLive 1` or
  `-SillConnect`, then `-SillInputScript '3 pad 120,0'`).
- `-Sill.thumbnailHold 0.3` holds the thumbnails' hold at 0.3 s for one run
  (in the normal app too; the stepper's changes are saved for the next run,
  this one keeps 0.3), and `-SillSettingsScroll hold` opens the Settings panel
  at its stepper. The console says `thumbnails: hold 0.3 s` when a bar's
  thumbnails first read the length and at each change.
- `-Sill.holdThenDrag 0` turns the device's Hold, Then Drag off for one run
  (in the normal app too; PR #292; on unless turned off since 2026-11-20, and
  `-Sill.holdThenDrag 1` turns it on), `-SillSettingsScroll holddrag` opens the
  Settings panel at its switch, and with `-SillTourState fresh -SillTour touch`
  the tour's picture card shows the drag in the hold's row, or with the switch
  off the right click alone. The hold itself is a finger's, which no launch
  argument makes: the touch rig's `RIG_ONLY=hold` (with `RIG_HOLD=off`, the
  switch off) drives the real overlay instead.
- `-SillMacMenu code|blender|long|stale|noaccess|none|slow|timeout|refuse`: the
  mock Mac's menus. `-SillMenusOpen 1` opens the Menus pull-down after launch,
  `-SillMenusOpen 'File/Open Recent'` opens it on that menu, and
  `-SillMenuPress 'File/Save'` chooses that item. Live, both act only on the
  test app's menus through a test host (dialled by `-SillConnect` to a loopback
  address, no host version, menufixture's top level) and print "refused"
  otherwise. `-SillMenusAt <s>` opens the pull-down `s` seconds after the
  button shows, and `-SillMenusCloseAfter <s>` closes it `s` seconds later. On
  an iPad, `-SillMenuDump 1` prints the main menu after each build,
  `-SillMenuBarLayout perMenu|replace|one` moves the Mac's menus in it, and
  `-SillSecondWindow 1` opens a second window 2 s after launch (the bar then
  gets none of the Mac's menus).
- The first-run tour, in the mock, under `-SillLive 1` and in the normal app:
  `-SillTourState fresh|landscape|done|skipped|saved` turns the automatic tour
  on (a Debug build never shows it by itself otherwise; `saved` reads and
  writes the real keys, `Sill.tourVersion` and its upgrade included, the others
  last one run, `landscape` the sideways steps seen), `-SillTour
  touch|bar|sharing|settings|laptop` starts it at that step, and the stand-ins
  `-SillTourPress next@S|skip@S`, `-SillTourActivityAt S`, `-SillTakeTourAt S`
  and `-SillTourVoiceOver 1` press, touch, take it from Settings and speak as
  VoiceOver would. `-SillOrientation landscape` turns the normal app sideways
  in a phone simulator. The console's `tour:` lines say what happened;
  ContentView's comment has the whole contract.
- Away from home and the link: `-SillSettingsCase away`, `awaymixed`,
  `awayhome`, `linkbehind`, `linkmixed`, `linklow` or `linkstalled` (the
  Settings panel's header, callout and footnote in each case), and
  `-SillLinkLine behind` (the line over the stream). In a live session,
  `-SillSettingsScript '3 set bitrate=15000000; 20 suggestion'` changes a
  setting, or takes the link callout's button, at those seconds after the
  first window list, only against a synthetic host on this Mac's loopback;
  `-SillMoveHomeTest to:HOST:PORT` (with `-SillDialSaved 1`) lists the saved
  Mac on the network a second into a remote session, at a home door that
  speaks TLS, so the move home runs against a synthetic host with `--remote
  --pairing` (dialed pinned to the saved Mac's key, never plain), and
  `-SillDialSaved remotely` dials it as Connect Remotely does.
  `docs/BUILD-AND-RUN.md` has the host side (`SILL_TEST_REMOTE_ORIGIN`,
  `SILL_TEST_PATTERN=noise`).

### The touch rig

`Tests/touchrig/run.sh NAME` compiles the real `TrackpadView.swift` and
`InputOverlay.swift` into a scratch app for the iOS simulator, drives both
surfaces with synthesized one- to five-finger touches, and logs every event
each would send the Mac (nothing leaves the app). `--rev REV` builds the
surfaces as they are at REV, and `Tests/touchrig/compare.py BASE.log NEW.log
[OFF.log]` checks that one- and two-finger strokes send what they sent before
(and the same right after a gesture as made fresh) and that each stroke of three
or more fingers, placed slowly, beside a resting thumb or with a brief extra
contact too, sends its one gesture, or nothing, and nothing else. Where the
sources have the picture's zoom it also runs the overlay's zoom strokes (a
spread, two fingers on a zoomed picture, a pinch all the way out, a drifting
two-finger scroll, a pinch led by one finger, a spread that one finger lifts
from, three fingers on a zoomed picture, a scroll that a second finger joins),
each ending with a `zoom:` line. Reverse
Scrolling is off there (`Stubs.swift`), so every scroll goes the natural way,
as at a revision from before the switch. It runs on a simulator of its own
(`SILL_TOUCHRIG_SIM`, made and deleted when missing), never XCUITest or a
recording.

### The key rig

`Tests/keyrig/run.sh UDID keys 29,04,e3:down,1a,e3:up` presses Esc, A and ⌘W on
a hardware keyboard inside a simulator, and `run.sh UDID point 'move
300,200|wheel -3'` moves a mouse's pointer and turns its wheel (TEST ONLY:
private interfaces, posted inside the simulator from a virtual HID device of its
own, as the Duo rig does; never on the Mac). UIKit routes them as a real
keyboard's and mouse's, so the stream's input view, its key commands, the
tour's and the Settings panel's Esc and the wheel's pan run as on a device.
With `SillHost --synthetic` and `SILL_TEST_INPUT_LOG=1` (and
`SILL_TEST_POINTER_PATH`, without which a test host's Desktop takes no input)
the host prints what each key would post. Only on a simulator of your own:
after its keys, UIKit there counts a hardware keyboard for good. Its README
has what it showed.

## Measuring latency

Each connected device reports what it sees every second, and the host logs
every other report:
`client iPad (iPad14,1): 58 fps, frame age 9/24 ms, rtt 7/80 ms`. Frame age is
the host's encode-output timestamp to the device receiving the frame (clocks
assumed synced), taken for every frame; RTT is a ping round trip, four pings a
second. Each pair is the last second's median over the worst since the
previous line, and "–" marks a second without a sample (a still window streams
no frames). An older iOS build reports single values
(`frame age 8 ms, rtt 7 ms`). Measured 2026-09-22 on 5 GHz Wi-Fi: frame age
8–10 ms, RTT 6–9 ms. Capture, encode, decode and display add roughly 30–50 ms
more, so glass-to-glass is about 40–60 ms.

For the true glass-to-glass number, open a millisecond stopwatch page in the
streamed window, photograph the Mac and the device in one shot, and subtract.
In a DEBUG build, `-SillHUD 1` overlays fps, frame age, RTT and frame size on
the device.

Targets: under 60 ms on 5 GHz Wi-Fi is the v1 bar. Under 40 ms is Mirage-class.

If the device's round trip climbs in a 5→100→200→300 ms sawtooth while nothing
is streaming, that is its Wi-Fi radio dozing on a quiet link. The host keeps the
link lightly busy (`net.tick` in the stats line) whenever a session is live.
Spikes of up to ~100 ms about twice a second while streaming are AWDL taking
the Mac's radio off the channel: Direct Wireless Connection should be off, and
AirDrop, Sidecar and Universal Control can hold AWDL on too.

## Troubleshooting

### If devices can't connect

- The macOS firewall (System Settings › Network › Firewall) keeps a rule per
  path, and one Mac held two for Sill at once (a user's report, 2026-10-29):
  `/Applications/Sill.app` allowed and `/Applications/Sill.app/Contents/MacOS/Sill`
  blocked (`/usr/libexec/ApplicationFirewall/socketfilterfw --listapps`). Sill's
  port then took nothing from the network while the Mac itself connected fine
  (the firewall never filters loopback), System Settings showed Sill allowed,
  and `--getappblocked` on the bundle said "permitted". `sudo
  /usr/libexec/ApplicationFirewall/socketfilterfw --unblockapp
  /Applications/Sill.app/Contents/MacOS/Sill` fixed it.
- The host asks the firewall at launch, whenever its listener comes up (Direct
  Wireless replaces it), when a device gets in from the network while the last
  answer said none could (that answer is stale; a connection over loopback
  says nothing) and, in Sill.app, whenever its status menu opens (a block that
  came after launch, such as a Deny in the firewall's own prompt: the glyph at
  once, Devices Can’t Connect from the menu's next opening, as the menu is
  built before the answer) and whenever Settings › General opens or Sill
  becomes active over it; never on a timer. FirewallCheck asks
  `--getglobalstate`, then, only while the firewall is on (off, Block all and a
  state that doesn't read decide alone), `--getblockall`, `--getappblocked` for
  the running executable and for its bundle, and `--listapps`, each in a
  process of its own given 2 s (then SIGTERM, and SIGKILL a second later, so a
  tool that hangs leaves nothing running): read-only, no privileges, nothing
  changed. FirewallRule (pure, `Tests/checks/firewall`) reads the answers: on,
  with a rule that blocks the executable or its bundle (its own answer or the
  list's, either one enough) or with Block all incoming connections, devices on
  the network cannot connect; allowed only once the list was read (a path's
  own "permitted" never stands in for it: the report's bundle said it), else
  unknown, and the log says why. Settings › General then says so, with the
  Terminal command that unblocks what is blocked (the running executable's own
  path, quoted for the shell when it needs it) and Copy, or for Block all where
  to turn it off; the menu says "Devices Can’t Connect" (it opens General); the
  log says it once, "Firewall: the macOS firewall blocks Sill’s executable, so
  devices on the network cannot connect. In Terminal: sudo …", and once more
  when it no longer does. Sill never runs the command itself: it needs an
  administrator.
- Measured on macOS 27.0.1 as an ordinary user, without Full Disk Access (as
  Sill.app runs): each question answers in 4–8 ms with no prompt. Asked in one
  run, the tool is killed (status 137, nothing printed) when `--getstealthmode`
  or `--getallowsigned` follows `--getappblocked`, or `--listapps` follows it
  with an app bundle's path; `--getglobalstate`, `--getblockall` and another
  `--getappblocked` after it, `--listapps` after an executable's path, and each
  question alone answer every time: hence a process each. An option it does
  not know ends with status 255.
  `/Library/Preferences/com.apple.alf.plist`, which older Macs kept, does not
  exist there. Answers that don't read put "Firewall: couldn’t read the macOS
  firewall’s settings (…)" in the log once, and nothing on screen.
- TEST ONLY: `SILL_TEST_FIREWALL=executable|bundle|both|all|off|allowed|unreadable`,
  or the path of a file whose first word is one of them (read again at each
  check), gives a test host the answers macOS 27 prints in that case instead
  of asking (`executable` is the report's Mac). Honoured only by a host that
  does not advertise and is not Sill.app itself; anywhere else one line says
  it is ignored. The bare app's `-SillRenderPreviews` draws General with the
  line (`pane-general-firewall-*`), the line alone in each case
  (`pane-firewall-*`) and the menu's `firewall-blocked` and
  `firewall-blocks-all` samples; `-SillPrintMenuAfter <s>` prints General's
  firewall line with the menu.
- Connections that never finish their TLS handshake (issue #314,
  docs/stalled-handshake-plan.md): "Home door: 5 connections in the last minute
  never finished their TLS handshake (4 timed out, 1 closed by the other end
  after waiting), so no key was checked and none counts as a refusal. They came
  from 192.168.1.30 on en0. A firewall or a content filter on this Mac may be
  holding them." ("Remote access: …" at the remote door), at most once a minute,
  and `door.stalled` in the `[1s]` lines. Three in a row from devices on this
  Mac's own networks, with none through since, also put "Devices Can’t Finish
  Connecting" in Sill.app's menu (a click opens System Settings › Network), until
  one gets in or ten minutes pass without another, and at the home door the
  listener is replaced once on its own port: "Home door: 3 connections in a row
  never finished their TLS handshake, from …. Replacing the listener once, on its
  own port.", then "…: a device got in again, 14 s after the listener was
  replaced, so that may have helped." or "…: 3 more connections never finished
  after the listener was replaced, so that didn’t help." Something accepted the connection and held it before Sill saw a TLS
  hello: a macOS 27.3 beta's firewall did, with Sill allowed in its rules, every
  connection over the Mac's LAN address stalling 4 s and then reset, and
  `openssl s_client -connect <the Mac's LAN address>:<port> -brief` from the Mac
  itself shows it (`write:errno=54` after about 4 s; against 127.0.0.1 the
  handshake completes at once). Such a connection is no refusal and costs its
  address only a tenth of a failure while the door has a place for everyone,
  so a device whose dials stall is not backed off for 5 minutes; while every
  shared waiting place is held it pays its hold, as since finding 9.
- A device that never sees the Mac on a home network (people have asked): the
  router's AP isolation (client or wireless isolation) keeps them apart; off, or a cable.

### What to try if it's slow

- Look at the rate first. The capture line says what is asked and of which
  display ("Capture started: 2804×1700 @120 fps … asked every 4.2 ms of a 120
  Hz display"); a stream that runs at 60 for a 120 Hz device is held there by
  the Frame Rate setting ("Settings from …: frame rate limit 120 → 60 fps"),
  by a display that refreshes at 60, or by the software encoder (StreamRate;
  a device's Stats for Nerds says which). `cap.complete` is how many pictures
  changed in the second: a still screen gives one or two. On a faster display of
  the Mac's own (Frame Rate at 60 on a MacBook's 120 Hz screen) the capture is asked
  for the stream's rate alone ("asked every 15.7 ms of a 120 Hz display, for 60 a
  second"), to spare power. On the 120 Hz Virtual Desktop with Frame Rate at 60 it says
  "one refresh in 2 taken (every 16.7 ms)" and `cap.leftOut` counts the rest;
  `cap.gap 16.7/16.7` is the time between two taken, the second's average and
  longest, which in motion are the same; `cap.held` counts those that waited for
  their slot because nothing newer came: the last change of a movement, or an app
  that draws beside the slots, for two of them.
- Read the host's stats line. `enc.mailboxDrop` counts captured frames the
  encoder had no room for, so `enc.out` well under `cap.complete` with the
  difference in `enc.mailboxDrop` means the encoder takes longer than a frame
  interval. `enc.ms 8.3/11.0` is the time a frame spent in it, the second's
  average and longest, and `enc.age` the same from the capture's stamp until
  the frame left the encoder, its wait included: the Mac's part of the
  latency. At the Retina Desktop's size that is either its slow state (about
  30 ms a frame, so 33 fps with ~24 drops a second; it can set in after a few
  seconds of few frames, at any bitrate; at 2804×1700 23 to 25 ms, 40 to 44 of
  60) or another app encoding at the same
  time (a screen recording, the Simulator's recorder, or the Claude app's iOS
  Simulator panel, beside which a Retina Desktop ran at 33–36 fps). The stats
  line can read alike for both: a test-pattern Retina stream beside that panel
  alone read about 32 fps with about 27 drops a second. The kernel's encoder
  log tells them apart (`Scripts/encoder-check/hbparse.py` reads it; its
  header says how to fetch it): while another app shares the encoder, it lists
  that app's session beside Sill's, and hbparse.py marks those windows
  "(shared)"; in the slow state Sill's session is alone. Its C/F column is the
  engine's figure, not Sill's time per frame, and moves with how many frames
  the engine completes in all: about 14 ms in the slow state alone, about 10
  beside the Simulator panel. Since 2026-12-23 the hardware is told to expect
  60,000 frames a second, because it goes slow after three seconds' worth of
  frames at the rate it is told (measured on an M2 Pro;
  docs/steps/2026-12-22-encoder-second-place.md), so the slow state should be
  rare; `defaults write me.saffer.sill.mac Sill.encoderExpectedRate stream`
  goes back to the stream's own rate, to compare. The host still gives a stream in
  the slow state (25 ms a frame, or longer than the capture's own interval while
  a tenth of the frames or more are lost) a new
  encoder session about 2 s into the motion, which runs at the full rate
  again, and says so in its log ("Encoder (hardware HEVC …): frames took 29
  ms each …; a new session takes 9 ms …"); if a new session is no faster
  (another app sharing the encoder, say), the log says that and the stream
  keeps it.
- Resolution: Standard (`captureScale: 1`, four times fewer pixels to encode
  on a Retina display; it never hit the slow state). On a display that is not
  Retina (1x: an external 2560×1440 display at its own resolution, say) the
  two capture alike: a capture never runs above its display's own pixel scale
  (CaptureScale, from ScreenCaptureKit's `pointPixelScale`), so Retina there
  is 1x already and Standard changes nothing. The capture line says which
  ("Capture started: 2560×1440 … filter (2560.0, 1440.0) scale 1.0, capturing
  at 1x, the display's own (2x asked)").
- Prioritize encoding speed (`prioritizeSpeed: true`).
- Lower bitrate, or wire the phone to the Mac and repeat to isolate Wi-Fi.
- Check the Mac's Console for "dropped" from the capture; raise `queueDepth`.

### If the picture freezes

- Read the host's stats line. `cap` counting with `enc.out` stuck at zero means
  the encoder, not the capture. `cap` at zero means the window is not
  repainting (covered on the Mac, or the app is idle).
- Black windows, thumbnails too: the Mac's display is probably asleep. A
  device's connect or input wakes it (A sleeping display, above): tap the
  picture, which only wakes it and moves the pointer there, or move the
  pointer on the trackpad, or press ⌘ on a keyboard attached to the device (not
  Shift, which sends nothing by itself). The log's "Woke the display for …"
  says it was asleep and is on again.
- A picture that stops until Sill for Mac is reopened: 0.6.2 and earlier; from 0.7.0 the
  capture starts again by itself (`CaptureRestart`, docs/steps/2026-11-29-capture-restart.md).
- The Mac has one hardware video encoder, shared by every app. When it keeps
  a frame for 1.5 s the log says "switching to the software encoder" and the
  stream restarts on the CPU at 1x (Standard: half the resolution each way on
  a Retina display, the same on a 1x one), up to 60 fps (a launch probe
  with no answer, "Hardware encoder probe: no answer", starts there). Almost
  always the encoder is busy, not broken: the iOS Simulator's screen recorder
  (`xcrun simctl io … recordVideo`) runs at a higher priority in the encoder
  and held Sill's frames for 1.8 s and 8.6 s on 2026-09-24, and any other big
  encode at the same time (a video export, a render, a second SillHost) costs
  Sill frames too. The host then tests the hardware at the stream's size every
  30 s while a device is connected (longer while it stays busy) and goes back
  to it by itself once it keeps up ("Hardware encoder is back"): 45 fps in the
  test, or for a frame too big for that even on a free engine (a Retina 6K
  desktop), most of what the engine does alone at that size; "answers but
  is busy" means another app still holds it, and "the stalled frame came back
  after N s; the encoder was busy, not stuck" confirms it was busy. A
  stuck encoder is rarer (2026-09-22: every new session in every process took
  a frame and never returned it, for about three hours): `swift run -c release
  SillHost --encoder-selftest` settles it in five seconds without any
  permission, and a reboot fixes it. After 8 checks whose frames never came
  back the host stops checking and says so, and the menu shows "Hardware
  Encoder Stuck" until one of those frames does come back ("so it is not
  stuck; checks resume").
- On the device, a picture iOS stopped (Sill in the background, another app
  taking the decoder) or one that could not decode is flushed, and the device
  asks the Mac for a keyframe (kind 44; `KeyframeRecovery`, issue #101): the
  host's log says "Keyframe for ‹device›: its picture was interrupted." and the
  picture is back a round trip later, a still window's too (the encoder
  encodes its last frame again; every device gets that keyframe, as when one
  joins). One ask per interruption while its keyframe is due, held while Sill
  is not active and owed again after a trip away, 2 s apart at least; an ask
  whose keyframe has not come within 4 s (or four of the worst round trips on a
  slow link) is made again, and a keyframe the layer throws away with its flush
  counts as the picture back and lost again. A picture that fails again within
  10 s of its keyframe, or an ask that goes unanswered, waits 4, 8, 16, then
  32 s for the next ask, so a decoder that cannot keep up never costs every
  device a keyframe every 2 s, and a trip to the background starts that at 2 s
  again; the host takes at most one a second from a device ("Keyframe requests
  ignored: …"). It never picks the source again, which would restart every
  device's stream and, in regular mode, raise the window. A Mac from before
  kind 44 (Sill for Mac 0.5.1) skips every ask without a line, and the picture
  comes back with the stream's next keyframe, as before: the encoder makes one
  every fps × 4 frames it encodes (4 s of a window that keeps changing at 60
  fps, longer for one that changes less, and none while it stays still), when
  a device joins or when the stream restarts, never because the window
  changed. Meanwhile the device asks again after 4, 8 and 16 s, then every
  32 s. The DEBUG console says "display: the picture was interrupted …",
  "keyframe: …" and "display: the picture is back, N ms after it was
  interrupted"; `-SillLayerFail` (The iOS debug harness) makes it happen on a
  simulator, whose layer never stops for a trip to the background.
- `swift run -c release SillHost --synthetic` streams a moving test pattern as
  the Desktop source with no Screen Recording needed: if the device shows the
  bar sweeping, the encoder, fallback and network are fine and the problem is
  capture or permissions.
- `swift run -c release CaptureProbe <window> [seconds] [--encode] [--software]
  [--synthetic]` isolates capture from encode from the network; with `--enc
  [--v=a,b,…]` it encodes a real window as Sill does, in variants
  (`Sources/CaptureProbe/EncodeTest.swift` lists them).

### A tile with no picture in the window strip

- The strip lists the apps' own windows (`CatalogWindows`, issue #114): those
  on the Mac's normal layer, larger than 100 × 100 points, none of Sill's, and
  no helper's: no LayerProbeParent, no window of macOS's own interface (Stage
  Manager's strip and, from macOS 27, the wallpaper, both WindowManager's; the
  Dock and Mission Control, Control Center, the menu bar's extras,
  notifications and widgets, the screenshot tools) and no untitled window of a
  process with no bundle (a tool's overlay, such as a window border). The log
  names each owner it leaves out, once: "Catalog: leaving out the windows of
  WindowManager (com.apple.WindowManager): they are macOS's own, not an
  app's."
- A tile that still shows no picture: pick it, and the log's "Selecting window
  N ‹app› — ‹title› …" line names its owner. The device shows macOS's generic
  app icon on a tile whose app has no icon of its own (WindowManager,
  SystemUIServer, Notification Center and the screenshot tools have none), and
  two letters of the app's name where the Mac sent no icon at all (an owner
  with no bundle).

## The sizzle reel

`Tools/ReelRenderer/` renders Sill's sizzle reel (its last render, v3.1, is
`design/reel/v3/Sill-sizzle-v3.1.mp4`, which git ignores with the rest of
`design/reel/`; neither the site nor the README shows a reel yet). It draws
the devices, the type and the app icon in code
around clips and stills of the real app, synthesises its own score and writes
the film with Apple's software H.264 encoder: SwiftUI, Core Graphics, Core
Image and AVFoundation, nothing else. It is a package of its own, which the
root `Package.swift` does not name, so `swift build` here and CI leave it
alone. Its README has how the v3.1 reel was made from
`design/reel/v3/SHOTLIST-v3.md`, the shot list's format, the rules every cut
keeps (plain device bezels, a drawn pointer, the software encoder while Sill
streams, no downloaded music), how to add a beat for a new feature, and what
a new cut needs from a person: real clips of the app, which go in its `work/`
folder and never in git. `Scripts/placeholders.swift` there stands in for every
clip and still, so a cut's timing can be watched before any footage exists.

## Releasing

Distribution: a release is a commit tagged `v` + the version both apps carry,
set together since 0.5.1 (Packaging/Info.plist's CFBundleShortVersionString
and the iOS project's MARKETING_VERSION in both configurations; `v0.5.1` for
0.5.1: bump both, commit, `git tag v0.5.1`, `git push origin v0.5.1`), and its
GitHub release in Saffsanity/sill is published (not a draft, not a prerelease)
with the notarized disk image and zip attached; every Sill.app's update check
reads that repository's releases alone and compares the tag with the version
it runs.
`Scripts/release.sh` makes the downloads. It runs `make-app.sh --release`
(which refuses a HEAD without that tag, and any signature but Developer ID),
zips the app, sends it to Apple's notary service and waits, staples the
ticket, zips it again so the download carries the ticket, checks a copy
unpacked from that zip with `stapler validate` and `spctl`, then puts the
stapled app in the disk image (`Scripts/make-dmg.sh`: Sill.app beside a link
to Applications over a background with an arrow, the window laid out by a
`.DS_Store` that `Scripts/dmg-layout` writes without Finder), signs it, has
Apple notarize it too, staples and checks it (`hdiutil verify`, `stapler
validate`, `spctl -t open --context context:primary-signature`, the app
inside), and prints both files' paths and SHA-256. With `--publish` it then
makes the GitHub Release (Sill.dmg, Sill.zip and their `.sha256` files),
and refuses to start unless origin has the tag and it names HEAD (gh would
otherwise make the tag from the default branch); a `SILL_RELEASE_REPO` other
than Saffsanity/sill gets a warning, since no Sill.app offers a release
published there. It needs
`SILL_CAMERA_EXTENSION=1`, `SILL_SIGN_IDENTITY='Developer ID Application: … (9B2KKVM937)'` and
`SILL_NOTARY_PROFILE` (a profile saved with `xcrun notarytool
store-credentials sill-notary`), and refuses to start without them. Give
both on the release command itself, never in your shell profile: `make-app.sh`
signs every build with `SILL_SIGN_IDENTITY` when it is set, `--install`
included. `--dry-run` needs only the identity, makes the zip and a disk image
signed with it, and stops before anything goes to Apple; it builds any
commit, and only warns that HEAD lacks the tag. A release and a nightly also
stop before anything goes to Apple when Sill Camera isn't inside the app or the
app lacks the entitlements to install it, feed it or make game controllers (the
profile's: docs/release-checklist.md, part 1 §5); a dry run warns.
`Scripts/make-dmg.sh --sign - .build/Sill.app /tmp/Sill.dmg` makes an ad hoc
image of any build, to look at its window. The window is 660 x 432 points: its
picture (`design/DMGBackground.svg`, 660 x 400, white to every edge) and
macOS 27's 32-point title bar, so the whole picture shows there, with a strip
of white below it under macOS 14's and 15's 28-point bar;
`Tests/checks/dmg-layout` checks the `.DS_Store` and the background's alias
that the layout tool writes.
The one-time setup and each release's steps are in docs/release-checklist.md.
A Developer ID signature has a different designated requirement, so
permissions are granted once more.
Update Now (docs/one-click-update-plan.md) installs a release only once it
carries `Sill.zip.manifest`, signed with Noah's update key: `Scripts/sign-update.sh
v<version>`, on his Mac, right after the release is published (never in CI), of a
zip built on his Mac or, with `--run ID`, the zip a release.yml run kept once
GitHub's record of that run names his tag's commit. It
checks the published zip as the checklist checks a download, compares what the
tag's source trusts (its update keys, the pinned requirement, the trust and the
endpoints) with what the signer recorded when it was installed and stops on any
difference, requires the app to name the tag's commit (`SillCommit` in its
Info.plist, which `make-app.sh` writes, "+changes" for a build with changes) and
GitHub's tag to name it too, refuses a nightly (`SillChannel`), shows the updater's
own changes since the last release it signed and asks (whatever `--yes` says), signs
the manifest (the tag, version, build, size, SHA-256, each
slice's cdhash and the time) with the key in his login keychain (`--key-file
PATH` for a key in a file) after asking in person with the whole SHA-256 shown,
reads it back with the key the tagged source carries, uploads it and reads it
back. The signer is built with the hardened runtime and refused without it. A
release no Sill may install gets a stop (`update-manifest stop`, then `gh
release upload`: docs/one-click-update-plan.md §15.4). Every manifest it signs
goes in the signing record beside the signer (`signed.txt`), and
`Scripts/sign-update.sh --audit` compares every release on GitHub with it, drafts
and pre-releases too: each manifest (one that verifies with the key but isn't in the
record is a release Noah didn't sign), each `Sill.zip` since the first release
signed, every release signed still listed (`--pulled vX` marks one he pulled), and none
marked pulled back again;
`--notify` posts a notification then and whenever the audit couldn't run; its
LaunchAgent, every four hours, is his choice: docs/release-checklist.md part 1 §7.
`Scripts/sign-update.sh --new-key` makes the key once (docs/release-checklist.md,
part 1 §7); its public key goes into `UpdateManifest.releaseKeys`.
`make-app.sh --release` embeds `Packaging/embedded.provisionprofile` (the
Developer ID provisioning profile, git-ignored) and signs with
`Packaging/SillRelease.entitlements`, so Sill keeps its key and paired devices
in the data-protection keychain, as 0.4.0 and later do; without the profile it
builds on the login keychain and says so, a build for trying out only:
`release.sh` refuses to release one, since a Mac updating from 0.4.0 or
later would get a new key and pair every device again
(docs/release-checklist.md, Part 1 §5).
The release workflow (`.github/workflows/release.yml`) runs on a pushed tag
`v<version>`: it checks and builds, and with the repository variable
`SILL_SIGN_IN_CI` set to `true` it also signs, notarizes and publishes with
`release.sh --publish` (docs/release-checklist.md, "Releasing from GitHub
Actions"), in the environment `release`: only a `v*` tag may use it, Noah
approves each run before it starts, and the signing secrets are that
environment's, not the repository's. Its checkout is the commit the run was
started for, with every tag as origin has it, and it stops when the tag no
longer names that commit (a tag moved after the run began), so there
`--publish` checks the local tag (`SILL_RELEASE_TAG`) rather than ask origin.
Pushing the tag, which a `--publish` from your Mac needs first, starts it too
(with `SILL_SIGN_IN_CI` on, its publish job then waits for Noah's approval).
Since the nightlies the release workflow embeds the profile too (the secret
`SILL_PROVISION_PROFILE`, decoded to `Packaging/embedded.provisionprofile`),
so with `SILL_SIGN_IN_CI` on a pushed tag publishes a release on the
data-protection keychain, as one from your Mac. Apple's answers and logs for
both submissions are the run's artifact `notary-v<version>` for 30 days: when
the job's log says a notary log lists issues, read them there.

Homebrew: Sill for Mac is also the cask `sill` in Sill's own tap,
[Saffsanity/homebrew-sill](https://github.com/Saffsanity/homebrew-sill), so
`brew install --cask saffsanity/sill/sill` installs it (that command taps
the repository and trusts the one cask, which Homebrew 6 and later need for a
tap that isn't Homebrew's own). The cask names the release's `Sill.dmg` by
its version and SHA-256, so each release bumps it once it is published
(docs/release-checklist.md, part 2), and the tap's `brew test-bot` workflow
checks every pull request, downloading the image. It moves to Homebrew's main
repository once it qualifies (docs/release-checklist.md, part 1 §6). On a Mac
where Sill.app runs from /Applications, try the cask only with `brew install
--cask --appdir=<a scratch folder>`, and never `brew uninstall --zap`, which
trashes the running Sill's settings and log.

The iOS app goes to App Store Connect (TestFlight, then the App Store) from
`Scripts/release-ios.sh`: a Release archive signed by Xcode's automatic
signing on team 9B2KKVM937, exported as `.build/ios/export/Sill.ipa` and
checked (the version and build, the export compliance key, the Local Network
and camera strings, the privacy manifest, an App Store signature and
profile), and with `--upload` uploaded. `--bump` gives each upload of a
version the next build number, alone in a commit; both refuse uncommitted
changes, so every uploaded build is a commit's. It signs and uploads
through the Apple Account in Xcode › Settings › Accounts, or through an App
Store Connect API key with the Admin role (`--api-key`, `--api-issuer`),
and it needs Xcode 27.1 or a later 27 (the iOS 27.1 SDK the iPhone Duo's
layouts need: the app it checks must say it was built with it).
`--privacy-report` lists what the archive's privacy manifest declares and the
required-reason APIs its binary uses. `--build-number N` builds with N for the
run only (xcodebuild's `CURRENT_PROJECT_VERSION=N`; the project is never
changed), and `--whats-new FILE`, with `--upload` and `--api-key`, sets the
build's What to Test once App Store Connect has processed it. The app shows the
version and build it was built with at the bottom of its connect screen and of
its Settings panel ("Sill 0.6.2 (1400)", `iOSClient/VersionLabel.swift`): N for
such a build, the project's own 4 for one from Xcode. The TestFlight
workflow (`.github/workflows/testflight.yml`) runs it on GitHub, by hand and
from main only (its job runs in the environment `nightly`, which only main may
use, and holds the App Store Connect key), with the commit count as the build
number, and uploads only a commit on main's own line (another branch's count
can be a later nightly's). docs/release-checklist.md,
"TestFlight", has the App Store Connect side, the record field by field.

Nightlies (`.github/workflows/nightly.yml`; docs/release-checklist.md,
"Nightlies"): every night main moved (09:17 UTC, while the repository variable
`SILL_NIGHTLY` is `true`) and by hand, from main only: both builds run in the
environment `nightly`, which holds the nine secrets. `Scripts/release.sh
--nightly --publish` builds main's head as a release, universal as releases
are since 0.6.0 (`SILL_UNIVERSAL=1`) and with Sill Camera inside
(`SILL_CAMERA_EXTENSION=1`, as release.yml's; make-app.sh takes `SILL_RELEASE_NIGHTLY=1`
for an untagged HEAD), as `Sill-nightly-<yyyymmdd>-<sha7>.dmg` and `.zip` on the
rolling pre-release `nightly` (the seven newest kept, never "latest");
`release-ios.sh --build-number <commit count>` uploads the iOS build, and
`Scripts/asc.swift` (App Store Connect's API: an ES256 token from the .p8 key
with CryptoKit, Foundation only) waits for App Store Connect to process it,
sets What to Test and gives it to every internal TestFlight group, and to the
public beta group only while `SILL_NIGHTLY_PUBLIC_BETA` is `true`. The night's
notes replace a build's What to Test only when that run uploaded it (`asc.swift
distribute --replace-whats-new`): a build App Store Connect had already, uploaded
by hand from main's head or by an earlier run, keeps its own and gets the notes
only if it has none; `asc.swift whats-new` always replaces.
`Tests/checks/asc` runs asc.swift against a stand-in App Store Connect on
127.0.0.1 (throwaway keys, every run sandboxed to loopback).
`Scripts/nightly-notes.sh` writes both apps' words from the pull requests
merged since the last release tag. A nightly says the version main says, the
version of main's next release (0.8.0 since branch `version-0-8-0`; 0.7.1, never released, from 2026-12-09 until then; 0.7.0 from 2026-12-08 until then; 0.6.3 from App Review's approval of 0.6.2, on the App Store since 2026-11-17, until then; 0.6.2
from 0.6.1's approval on 2026-11-12 until then; 0.6.1 from 0.6.0's approval until then; 0.6.0 from 2026-10-31, 0.5.5 the pre-release number before), with the commit
count as its build, as in "Sill nightly 0.8.0 (4600)"; the update check never offers a nightly (Update Now
does, with Use nightly builds on: above), and offers one nothing until a release newer than its version exists. A nightly reads the
release's data-protection keychain items, so a device paired with one stays
paired with the other. `swift Scripts/asc.swift groups --key-file … --key-id …
--issuer …` lists the app's TestFlight groups (reads only).

## Known limitations

- TCP: one lost packet stalls everything behind it. The real transport is UDP
  or QUIC with FEC; measure before deciding.
- The encoder is fixed to one size, so a resized window restarts the pipeline
  (a brief black frame on the device).
- A window Sill sized for a device goes back when it stops streaming, but not
  after a crash or `kill -9`: the frames are kept in memory only.
- On the virtual display, a window of an app with a second copy running is
  captured with Sill's whole display but Sill's own and macOS's own windows
  (issue #331): another app's window that lands on Sill's display shows in its
  stream until the stage sends it home (at the next pick or a click it covers),
  and a system process missing from the list would show if it drew there. The
  sound of a window streams through its app's filter on the main display,
  unchanged (by every sign by process, so the right copy's: unmeasured).
- Single window at a time. Every connection runs over TLS 1.3 to paired
  devices only (with Require pairing off, to any device at home, still
  encrypted); only the command-line host without `--pairing` keeps a plain,
  open home door. The device reconnects by itself when the Mac drops it (The
  iOS app, above). Whether its dials wake a Mac asleep behind a Bonjour Sleep
  Proxy (an Apple TV or HomePod, with Wake for network access on) is
  untested; from away they cannot (Remote access, above).
- Bonjour at home, your VPN or a port forward away (Remote access above).
  iCloud auto-pairing comes with milestone 5.

## Layout

- `Sources/`: the Swift package. `StreamProtocol` (the wire format, shared
  with the iOS app), `SillHost` (the host library), `SillHostCLI` (the
  `SillHost` command), `SillMenuBar` (Sill.app) and three probes.
- `iOSClient/`: the iPhone and iPad app, `Sill.xcodeproj`.
- `Packaging/`: Sill.app's Info.plist and entitlements, and the iOS app's
  export options for App Store Connect.
- `Scripts/`: `make-app.sh` (builds Sill.app), `release.sh` (the notarized
  disk image and zip people download), `make-dmg.sh` and `dmg-layout/` (the
  disk image, and the tool that lays out its window), `release-ios.sh` (the
  iOS app's build for App Store Connect and TestFlight), `sillclient.py` (a
  wire-format test client), `sillrelay.py` (a relay that slows or cuts the
  link, for tests), `sillfeed.py` (a stand-in for GitHub's releases feed,
  for the update check's tests), `pacing/` (the pacing harness, above),
  `audio/` and `audiocheck.swift` (the sound harness and its device, above),
  `menufixture.swift` and `menu-check/` (the menus' test app, and the menu
  reader's checks and a window's Close against it), and `restore-probe/` (a window Sill sized goes
  back, against a window of its own, above).
- `Tests/checks/`: the pure checks (above). `Tests/touchrig/`: the touch rig
  (above). `Tests/duorig/`: folds and turns the iPhone Duo simulator (TEST
  ONLY, above). `Tests/keyrig/`: a hardware keyboard and mouse for the
  simulator (TEST ONLY, above). `.github/`: the CI, release and TestFlight workflows, and the
  Sponsor button.
- `site/`: the website, plain HTML for GitHub Pages: home, download, privacy
  policy, terms of service and support, with the App Store badge
  (`app-store-badge.svg`) and the image link previews show (`preview.jpg`).
  Preview it with `python3 -m http.server 8000 --directory site`.
- `docs/`: the brief, the plans, `app-store-metadata.md` (what App Store
  Connect asks for) and `release-checklist.md` (the order of work for a
  release).
- `design/`: the app icon, the disk image's background, and the iPad App
  Store screenshots the README shows (`screenshots/`).
- `Tools/ReelRenderer/`: the sizzle reel's renderer and its scripts (The
  sizzle reel, above).
