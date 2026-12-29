import Foundation
import AppKit
import CoreGraphics
import StreamProtocol
import SillHostCore

// Line-buffer stdout so the log reads live when piped or redirected (Swift's print is fully
// buffered off a terminal, which hides the stats line until exit).
setvbuf(stdout, nil, _IOLBF, 0)

// What this run was given, read before anything starts: an argument SillHost doesn't know, or a value it doesn't take, ends
// it here with one line on stderr and exit status 2, and `--help` with the list (HostArguments.swift). Everything below
// reads its arguments from this alone; a run whose arguments are right prints what it always did.
let arguments = HostArgument.read(CommandLine.arguments).orExit()

// Knobs for the spike: maxFPS, captureScale, bitrate (per 60 fps), prioritizeSpeed. They live in
// Sources/SillHost/HostConfig.swift now (`HostConfig.standard`); the menu bar app's Settings start from
// `HostConfig.app`. Change, rebuild, measure.
var config = HostConfig.standard

// Optional. Streams the first window whose app name or title matches, before any client asks.
// Normally left off: the client picks a window from its bar.
let preselect = arguments.words.first

// `SillHost --synthetic`: the Desktop source streams a moving test pattern instead of the screen,
// so the encoder, its software fallback and the network can be checked without Screen Recording.
let synthetic = arguments.has(.synthetic)

// `SillHost --virtual-display`: a picked window is moved onto its own HiDPI virtual display and
// that display is captured, so the window keeps repainting whatever covers its old spot on the
// Mac. Off by default here (Sill.app has it on since 2026-10-27: HostConfig.app). Needs the AppKit
// event loop below: without it this process never sees the display's modes (VirtualDisplay.swift,
// "Event loop").
let virtualDisplay = arguments.has(.virtualDisplay)
config.virtualDisplay = virtualDisplay

// `SillHost --direct-wireless`: also advertise over, and accept connections from, peer-to-peer
// Wi-Fi (AWDL), so a device with no network in common can connect. Off by default: while it is on
// the Mac's radio leaves its Wi-Fi channel up to ~97 ms every 524 ms, which is the stutter in
// CLAUDE.md. A device paired at the --pairing door can still turn it on or off (no other device
// can: DeviceSettings.accepted); that lasts until SillHost quits.
config.directWireless = arguments.has(.directWireless)

// `SillHost --no-clipboard`: share nothing of the clipboard with devices for this run (kind 32,
// docs/clipboard-plan.md). On by default, as in Sill.app: a device whose Share Clipboard is on is
// sent the text copied on this Mac while it is connected, and its own text becomes this Mac's.
// A --synthetic host shares a pasteboard of its own, never this Mac's clipboard.
config.shareClipboard = !arguments.has(.noClipboard)

// `SillHost --no-clipboard-images`: the clipboard's text alone for this run, as Sill.app's Include images
// off (docs/clipboard-plan.md, "Generation 2"): the lists say `clipboard` 1, so devices offer no images,
// and none is read, sent or taken here. Images on by default, as in Sill.app: an image copied here goes to
// a device whose Include Images is on, made smaller to fit 8 MB (2 MB away from home). Without the flag
// the output is what it always was.
config.shareClipboardImages = !arguments.has(.noClipboardImages)

// `SillHost --no-files`: take no files from devices for this run (kinds 34 and 49, docs/files-plan.md). On by
// default, as in Sill.app, but only with an identity (--pairing or --remote): the plain door has no pairing, and
// files come only from a paired device. A --synthetic host keeps them in a folder of its own, never ~/Downloads.
config.shareFiles = !arguments.has(.noFiles)

// `SillHost --let-devices-unlock`: Let devices unlock this Mac for this run (kind 51, UnlockTyping;
// docs/unlock-biometric-plan.md): a paired device's Unlock with Face ID has this Mac type its password at its own
// lock screen. Off by default, as in Sill.app. A --synthetic host posts nothing (its test log says one line, never
// the keys). Without the flag the output is what it always was.
config.unlockByDevices = arguments.has(.letDevicesUnlock)
// `SillHost --no-device-shortcuts`: Devices Can Run Your Shortcuts off for this run (kind 67, MacKeyHub), on without it.
config.shortcutsByDevices = !arguments.has(.noDeviceShortcuts)

// `SillHost --audio`: Send Audio for this run, a beta (docs/audio-plan.md): every connected device that
// plays the Mac's sound (its hello lists a codec) gets the streamed app's sound, or every app's for the
// Desktop, or with --synthetic a test tone. Off by default, as in Sill.app: the Mac keeps playing its
// own sound. A device can turn it on or off from its Settings panel, as in Sill.app (DeviceSettings);
// that lasts until SillHost quits. Without it the output is what it always was.
let audioFlag = arguments.has(.audio)
config.sendAudio = audioFlag

// `SillHost --off-console-view`: show this account while another user is on the screen, for this run
// (docs/off-console-plan.md, issue #316): while another user's session, the login window or nobody holds
// this Mac's console, devices see this session's own desktop and windows, to look at, and nothing they send
// acts on it. Off by default, as in Sill.app (Settings › Devices): such a Mac shows nothing of this session.
config.offConsoleView = arguments.has(.offConsoleView)

// `SillHost --lock-after-session[=away][,nosleep]`, with --synthetic only: Lock this Mac when the last device leaves for
// this run, as a dry run (docs/privacy-mode-plan.md, part 1): 30 s after the last session ends the host says it would
// lock this Mac and put its display to sleep, and does neither (--lock-wait=5: 5 s after a device that left). `away`: only after a device away from home; `nosleep`:
// Turn off its display too off; `afterunlock` (run 9 of PR #400): Not if you unlocked it here meanwhile off (it counts only
// with --darken, which tells the lock each unlock). The switches are Sill.app's (Settings › Devices), whose lock is the only one that locks
// a Mac (PrivacyPolicy.locksForReal: the CLI's never does); without --synthetic this run ignores the flag with one line.
// Without it the output is what it always was.
if arguments.has(.lockAfterSession) {
    let values = (arguments.value(.lockAfterSession) ?? "").split(separator: ",").map(String.init)
    if !synthetic {
        print("--lock-after-session ignored: it is Sill.app's (Settings › Devices). SillHost takes it only with --synthetic, where it locks nothing and says what it would do.")
    } else {
        config.lockAfterSession = true
        config.lockOnlyAfterAway = values.contains("away")
        config.lockSleepsDisplay = !values.contains("nosleep")
        config.lockNotAfterUnlockHere = !values.contains("afterunlock")
    }
}

// `SillHost --lock-wait=5|30`, with --synthetic only, as --lock-after-session: Wait before locking for this run (30 s by
// default, as Sill.app's; Noah, 2026-12-08). A dropped connection still waits 30 s. Without it the output is what it was.
if let value = arguments.value(.lockWait) {
    if !synthetic {
        print("\(arguments.typed(.lockWait)) ignored: SillHost takes it only with --synthetic, where it locks nothing and says what it would do.")
    } else if let wait = Int(value).flatMap(HostConfig.LockWait.init(rawValue:)) {
        config.lockWait = wait
    }
}

// `SillHost --darken=away|any [--darken-keys=lock|pass]`, with --synthetic only: Darken this Mac's screen for this run, as a
// test host's dry run (docs/privacy-mode-plan.md, part 2): while a device away from home (away) or any device (any) is
// connected, and 5 s after, the host says it would darken this Mac's displays, and draws nothing; a key or click on the
// Mac (SILL_TEST_PRIVACY_INPUT on a test host) would lock it, or with --darken-keys=pass only show the hint. SillHost has
// no window to darken a screen with; without --synthetic this run ignores both with one line each. Without them the
// output is what it always was.
if let value = arguments.value(.darken) {
    if !synthetic {
        print("\(arguments.typed(.darken)) ignored: SillHost takes it only with --synthetic, where it darkens nothing and says what it would do.")
    } else if let scope = HostConfig.Darken(rawValue: value) {
        config.darkenScreen = scope
    }
}
if let value = arguments.value(.darkenKeys) {
    if !synthetic {
        print("\(arguments.typed(.darkenKeys)) ignored: SillHost takes it only with --synthetic, where it darkens nothing and says what it would do.")
    } else {
        config.darkenKeysLock = value == "lock"
    }
}
// `--darken-wait=5|30` (Stay dark after the last device leaves: 5 s by default) and `--darken-pointer=hide|show` (Hide the
// pointer too: hidden by default), with --synthetic only, as the two above: the dry run says it would hide the pointer
// (never touching it) and waits that long after the last device leaves.
if let value = arguments.value(.darkenWait) {
    if !synthetic {
        print("\(arguments.typed(.darkenWait)) ignored: SillHost takes it only with --synthetic, where it darkens nothing and says what it would do.")
    } else if let wait = Int(value).flatMap(HostConfig.DarkenWait.init(rawValue:)) {
        config.darkenWait = wait
    }
}
if let value = arguments.value(.darkenPointer) {
    if !synthetic {
        print("\(arguments.typed(.darkenPointer)) ignored: SillHost takes it only with --synthetic, where it darkens nothing and says what it would do.")
    } else {
        config.darkenHidesPointer = value == "hide"
    }
}
// Run 9 of PR #400, with --synthetic only, as those above: `--darken-drops=cover|wait` (Stay dark 30 seconds if a
// connection drops: on, `cover`, by default; `wait`: every departure waits --darken-wait's) and
// `--darken-voiceover=lock|pass` (Starting VoiceOver on this Mac locks it: on, `lock`, by default; a test host hears
// VoiceOver only from its input file, `voiceover on`).
if let value = arguments.value(.darkenDrops) {
    if !synthetic {
        print("\(arguments.typed(.darkenDrops)) ignored: SillHost takes it only with --synthetic, where it darkens nothing and says what it would do.")
    } else {
        config.darkenCoversDrops = value == "cover"
    }
}
if let value = arguments.value(.darkenVoiceOver) {
    if !synthetic {
        print("\(arguments.typed(.darkenVoiceOver)) ignored: SillHost takes it only with --synthetic, where it darkens nothing and says what it would do.")
    } else {
        config.darkenVoiceOverLocks = value == "lock"
    }
}
// Run 9, known defect 2, with --synthetic only: `--darken-speakers=silence|play` (Silence this Mac's speakers too: off,
// `play`, by default; a test host only says what it would silence, and takes System Audio Recording as allowed).
if let value = arguments.value(.darkenSpeakers) {
    if !synthetic {
        print("\(arguments.typed(.darkenSpeakers)) ignored: SillHost takes it only with --synthetic, where it darkens nothing and says what it would do.")
    } else {
        config.darkenSilencesSpeakers = value == "silence"
    }
}

// `SillHost --no-headless-display`: with --virtual-display, make no display of Sill's own when this Mac has no working
// screen (PR #200, issues #61 and #298; HostConfig.headlessDisplay). On by default, as in Sill.app (Settings › Virtual
// Display): a device's Desktop on a closed-lid Mac with nothing attached, or a Mac mini with no monitor, gets a display
// the size of that device. Without --virtual-display none is made either way (it needs the AppKit loop).
config.headlessDisplay = !arguments.has(.noHeadlessDisplay)

// `SillHost --virtual-desktop[=device|main|WxH@S[:HZ]]` (WxH@S: one of Sill for Mac's sizes, or since 2026-11-25 one of your
// own, in points at 1x or 2x; HZ 24 to 120): the Virtual Desktop for this run (phase 2b of
// docs/virtual-desktop-plan.md; HostConfig.virtualDesktop): a desktop of Sill's own after this Mac's screens, the Desktop
// button's last stop, made while a device shows it and 5 s after (--virtual-desktop-wait). By default the size and rate of the device that shows it
// (`device`); `main` the main display's mode, or a size from Sill for Mac's list ("1920x1080@2"), and a rate after a colon
// (30, 60, 80, 120). Off by default, as in Sill.app (Settings › Displays). Runs the AppKit loop as --virtual-display does (every
// display Sill makes needs it). A paired device can turn it off and on for the run. Without it the output is as it was.
let virtualDesktopFlag = arguments.has(.virtualDesktop)
if virtualDesktopFlag {
    config.virtualDesktop = true
    if let value = arguments.value(.virtualDesktop) {
        // A size of the list or one of your own (part B, 2026-11-25: up to the largest current iPad's budget, since the CLI
        // knows no device yet: VirtualDesktopBudget), and a rate of 24 to 120 Hz; anything else was refused with its sentence.
        guard let chosen = VirtualDesktopSize.flag(value) else { exit(2) }
        config.virtualDesktopSize = chosen.size
        config.virtualDesktopHz = chosen.hz
    }
}
// The AppKit loop: the virtual display's, and the Virtual Desktop's.
let appKitLoop = virtualDisplay || virtualDesktopFlag

// `SillHost --no-virtual-desktop-apps`: an app picked from a device's Apps list while it shows the Virtual Desktop is picked
// as before (its window streams alone) for this run (HostConfig.virtualDesktopApps, VirtualDesktopApps). On by default, as
// in Sill.app: such an app opens on the Virtual Desktop and the devices stay there. A paired device can turn it off and on
// for the run. Only a device on Sill 0.7.x follows it: a newer one has Bring Windows to the Desktop, its own switch
// (DesktopBring). Without it the output is as it was.
let noVirtualDesktopApps = arguments.has(.noVirtualDesktopApps)
if noVirtualDesktopApps { config.virtualDesktopApps = false }

// `SillHost --no-fill-picture`: a window whose app won't make it as small as the device's picture comes with black bars for
// this run, as before (HostConfig.fillPicture, StageFill). On by default, as in Sill.app (Settings › Displays): such a window
// is made wider or taller until it fills the picture. A device can turn it off and on for the run.
if arguments.has(.noFillPicture) { config.fillPicture = false }

// `SillHost --virtual-desktop-only-while-shown`: the Virtual Desktop goes its wait after no device shows it, for this run, as
// before 2026-12-24 (HostConfig.virtualDesktopOnlyWhileShown). Off by default, as in Sill.app (Settings › Displays, Remove it
// when no device shows it): it stays while a device that showed it is connected. Without it the output is as it was.
let virtualDesktopOnlyWhileShown = arguments.has(.virtualDesktopOnlyWhileShown)
if virtualDesktopOnlyWhileShown { config.virtualDesktopOnlyWhileShown = true }

// `SillHost --virtual-desktop-mirrored`: this Mac's screens show the Virtual Desktop too, for this run
// (HostConfig.virtualDesktopMirrored, ScreenMirror). Off by default, as in Sill.app (Settings › Displays, Show it on this
// Mac's screens too). Without it the output is as it was.
let virtualDesktopMirrored = arguments.has(.virtualDesktopMirrored)
if virtualDesktopMirrored { config.virtualDesktopMirrored = true }

// `SillHost --hdr=sdr|hdr`: Color, as Settings has it: the Virtual Desktop as an HDR display, it and the Mac's own HDR screens streamed in 10 bits while every connected
// device's screen shows HDR (HostConfig.hdr, HDRPolicy). SDR without it (the wire's words, "off" and "pq", are taken too), as in Sill.app (Settings › Displays). A
// paired device can change it for the run. A value it doesn't know ends it with one line.
if let value = arguments.value(.hdr) {
    guard let choice = HDRChoice.typed(value) else { exit(2) }
    config.hdr = choice
}

// `SillHost --virtual-desktop-wait=5|30`: how long the Virtual Desktop stays once its devices are gone (or no device shows
// it, with the flag above), for this run (HostConfig.virtualDesktopWait, VirtualDesktopLife's grace): 5 s by default (Sill.app's
// is 30 s since 2026-12-26: Settings › Displays, Keep it after your device disconnects), or 30 s. A test host's SILL_TEST_VD_GRACE still wins over it. Without it the
// wait is 5 s.
if let wait = arguments.value(.virtualDesktopWait).flatMap({ Int($0) }).flatMap(HostConfig.VirtualDesktopWait.init(rawValue:)) {
    config.virtualDesktopWait = wait
}

// `SillHost --remote[=PORT]`: the remote door for this run (TLS 1.3, paired devices only), on
// PORT or any free port, so it never collides with Sill.app's 7455. A new in-memory identity and
// trust list every run. A pairing window is always open (a fresh one after each use or expiry);
// its code and link are printed here, to this process's stdout only, and again when a device
// near the Mac asks (kind 21). `--internet` also admits sources outside this Mac's networks and
// VPNs. TEST ONLY: SILL_TEST_REMOTE_DIR=<dir> keeps the identity and pairings in a 0700
// directory, on a --synthetic host only.
let internetFlag = arguments.has(.internet)
if arguments.has(.remote) {
    config.remoteAccess = true
    config.internetAccess = internetFlag
    config.remotePort = arguments.value(.remote).flatMap { Int($0) } ?? 0
}

// `SillHost --pairing`: the home door speaks TLS 1.3 with both keys pinned and pairing required
// (docs/home-pairing-plan.md §5), as Sill.app's does: a device pairs once, with the code or link printed
// here, or over the USB cable by itself with `--pair-cable` (Sill.app's Pair over the USB cable without
// asking; without it nothing here can ask, so a device on the cable gets the code). A throwaway identity (the one --remote uses when
// both are given); a pairing window is always open, and its code goes to this process's stdout
// only. Without it the home door stays plain and open, as it always was: a development host.
let pairingFlag = arguments.has(.pairing)
if arguments.has(.pairCable) { config.cablePairsByItself = true }
/// `--name=NAME`: this Mac's name for Sill for this run (docs/names-plan.md), as Settings › General's Name sets it in
/// Sill.app: kinds 2, 18 and 20, the pairing link, and the Bonjour name (a test registration's too, under
/// SILL_TEST_SERVICE_TYPE). Without it, the computer name, as before.
let nameFlag = arguments.value(.name)

// TEST ONLY: SILL_TEST_REQUIRE_PAIRING=0 on a --synthetic host: --pairing's TLS home door lets any
// device in, still over TLS, as Sill.app's does with Require pairing off (Settings › Devices), so an
// unpaired device's session can be tried headless. Anywhere else TestHooks says it is ignored (the
// bare app takes `-requirePairing NO` instead).
if synthetic, ProcessInfo.processInfo.environment["SILL_TEST_REQUIRE_PAIRING"] == "0" { config.requirePairing = false }

// `SillHost --print-reachability`: the addresses this Mac would give devices away from home, as
// its Remote Access pane lists them, read once (read-only SystemConfiguration); then exits.
if arguments.has(.printReachability) {
    for line in ReachabilityReport.lines() { print(line) }
    exit(0)
}

// `SillHost --print-cable`: what the USB cable rule reads on this Mac (read-only IOKit and
// CGSession): each interface it looks at, whether it is the cable to an iPhone or iPad, and whether
// the console is unlocked; then exits.
if arguments.has(.printCable) {
    for line in CableReport.lines() { print(line) }
    exit(0)
}

// `SillHost --print-windows`: this Mac's windows and Spaces, and what the devices' list makes of each (a tile, one in full
// screen, or left out and why), read once, no title printed and nothing captured, moved or asked for; then exits. For a
// thumbnail that should not be there, or a window that is not (issues #456, #457, #422).
if arguments.has(.printWindows) {
    for line in WindowsReport.lines() { print(line) }
    exit(0)
}

// `SillHost --encoder-selftest`: no capture, no network. Pushes synthetic frames through the real
// HEVCEncoder (hardware, then software) and reports what came back, so the watchdog and the
// fallback can be exercised without Screen Recording. Exits when done.
if arguments.has(.encoderSelfTest) {
    EncoderSelfTest.run()
}

// `SillHost --menu-selftest[=APP]`: the menus a device would be sent for APP (a pid, or the start of
// a running app's name; the frontmost app without it), one level deep, with each read's time. Read-
// only: nothing is activated or pressed, though each menu read makes the app validate that menu.
// The "=" is needed: a bare argument is the window match above. Exits 0, or 1 when nothing was read.
if arguments.has(.menuSelfTest) {
    MenuSelfTest.run(app: arguments.value(.menuSelfTest))
}

// `SillHost --pen-selftest`: what AppKit reads from the tablet events Sill would post for an Apple
// Pencil's pressure and tilt (docs/pencil-pressure-plan.md, H0). Builds and reads them back only:
// nothing is posted and no permission is needed. Exits 0 when every reading is what was written.
if arguments.has(.penSelfTest) {
    PenSelfTest.run()
}

// ScreenCaptureKit talks to the window server through CoreGraphics, which must be
// initialized on the main thread before any other thread touches it. In a CLI tool
// nothing does that for us, so prime it here and keep stream setup on the main actor.
// Otherwise SCStream aborts with "Assertion failed: (did_initialize), CGS_REQUIRE_INIT".
_ = CGMainDisplayID()

// `SillHost --virtual-display-selftest [Hz] [WxH]`: creates one 1000×700 pt @2× virtual display (or
// W×H points), reports whether this process, CoreGraphics and ScreenCaptureKit see it and the mode it
// came up at, destroys it and exits. Needs no permission for the display itself (SCShareableContent
// needs Screen Recording; it says so). Runs under the AppKit loop like the real thing.
if arguments.has(.virtualDisplaySelfTest) {
    VirtualDisplaySelfTest.run(arguments.words)
}

// Lives as long as the process. A local inside the Task would be released when setup finished.
var coordinator: StreamCoordinator?

func startHost() {
    Task { @MainActor in
        do {
            let remote = config.remoteAccess || pairingFlag ? makeRemoteAccess() : nil
            let c = try StreamCoordinator(config: config, synthetic: synthetic, appKitLoop: appKitLoop, remote: remote,
                                          homePairing: pairingFlag, testHooks: true)
            coordinator = c
            if let nameFlag { c.setMacName(nameFlag) }
            await c.start(preselect: preselect)
            if remote != nil, internetFlag {
                print("Internet access on for this run: the remote door also admits paired devices from outside this Mac's networks and VPNs.")
            }
            remote?.openPairing(requestedBy: nil)
            if synthetic { print("Synthetic mode: pick Desktop on the device (or from a test client) to stream a test pattern.") }
            if virtualDisplay { print("Virtual display mode: a picked window streams from its own HiDPI display; Ctrl-C puts it back.") }
            if virtualDesktopFlag {
                // Its two choices as Sill for Mac's Settings › Displays names them.
                print("Virtual Desktop on for this run (Resolution: \(VirtualDesktopSize.words(config.virtualDesktopSize)), Refresh Rate: "
                      + "\(VirtualDesktopSize.rateWords(config.virtualDesktopHz))): the Desktop's last stop, made while a device shows it; "
                      + "Ctrl-C moves its windows off it.")
            }
            if virtualDesktopOnlyWhileShown { print("The Virtual Desktop goes when no device shows it, for this run, though its device stays connected.") }
            if virtualDesktopMirrored { print("This Mac's screens show the Virtual Desktop too while it is there, for this run.") }
            if noVirtualDesktopApps {
                print("Open apps on the Virtual Desktop off for this run: an app picked from a device's Apps list is picked as before, its window streaming alone.")
            }
            print("\(c.windowCount) windows on screen. Advertising _sill._tcp on the local network.")
            if c.active == .none { print("Nothing is streaming yet: pick a window from the iOS app. Ctrl-C to stop.") }
            if audioFlag {
                print(synthetic ? "Audio on for this run (beta): devices that play sound get a test tone with the test pattern."
                                : "Audio on for this run (beta): devices that play sound get the streamed app's sound, or the whole Mac's for the Desktop.")
            }
            Stats.shared.startPrinting()
        } catch {
            print("Error: \(error)")
            print("If this is a permissions error: System Settings › Privacy & Security › Screen Recording, enable Terminal, then run again.")
            exit(1)
        }
    }
}

/// --remote's and --pairing's identity and pairing: in memory (or, TEST ONLY on a --synthetic host,
/// in SILL_TEST_REMOTE_DIR), with the code printed here whenever a window opens or is asked for
/// again. With --pairing alone the window is the home door's only: no remote door, no addresses.
@MainActor
func makeRemoteAccess() -> RemoteAccess {
    var store: IdentityStore = MemoryIdentityStore()
    if synthetic, let dir = ProcessInfo.processInfo.environment["SILL_TEST_REMOTE_DIR"], !dir.isEmpty {
        do { store = try FileIdentityStore(directory: URL(fileURLWithPath: dir)) } catch { print("SILL_TEST_REMOTE_DIR=\(dir) ignored: \(error)") }
    }
    let remote = RemoteAccess(store: store)
    if let problem = remote.identityProblem { print("Remote access unavailable: \(problem)") }
    remote.reopensPairing = true
    remote.logsPairingWindows = false
    remote.userWindowsOpenRemoteDoor = config.remoteAccess
    // TEST ONLY: this host's stand-in for the question's window (CableAsk.testAnswer).
    if let answer = CableAsk.testAnswer(synthetic: synthetic, environment: ProcessInfo.processInfo.environment) {
        remote.onCableQuestion = { [weak remote] question in
            guard let question else { print("Cable question: gone (test)."); return }
            print("Cable question: \(CableAsk.Words.question(asker: question.asker, kind: question.kind)) (test)")
            guard case .answer(let allow, let after) = answer else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(after))
                _ = remote?.answerCableQuestion(question.id, allow: allow)
            }
        }
    }
    var first = true
    // The home door's own line: Require pairing is off only under SILL_TEST_REQUIRE_PAIRING=0.
    let homeDoor = config.requirePairing ? "Pairing required for this run (TLS on the home door)."
                                         : "Pairing not required for this run (TLS on the home door; SILL_TEST_REQUIRE_PAIRING=0)."
    remote.onPairingOffer = { offer in
        if first {
            first = false
            if config.remoteAccess {
                print("Remote access for this run on port \(offer.port) (TLS, paired devices only). Pair with \(offer.groupedCode) or \(offer.url)")
                if pairingFlag { print(homeDoor) }
            } else {
                print("\(homeDoor) Pair with \(offer.groupedCode) or \(offer.url)")
            }
        } else if let who = offer.askedBy {
            print("Pairing: \(who) asked; code \(offer.groupedCode) or \(offer.url)")
        } else {
            print("Pairing: \(offer.again ? "code" : "new code") \(offer.groupedCode) or \(offer.url)")
        }
    }
    return remote
}

if appKitLoop {
    // The window server delivers display reconfiguration through the app's event port, which
    // dispatchMain() never drains; only under NSApplication.run() does this process learn the
    // virtual display's modes. The main dispatch queue (Task { @MainActor }, Stats' timer, the
    // signal sources) is serviced by the app's run loop, so nothing else changes.
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)   // no Dock icon, no app switcher, can never be activated
    HostShutdown.install { coordinator }    // Ctrl-C / kill: put the window back before exiting
    startHost()
    app.run()
} else {
    // A signal ends the process as it always did, a device's keys let go first (HostShutdown).
    HostShutdown.installKeyRelease { coordinator }
    startHost()
    dispatchMain()   // today, byte for byte
}
