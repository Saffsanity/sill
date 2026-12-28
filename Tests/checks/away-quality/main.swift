// Away from home on the host (docs/remote-bundle-plan.md §5, the rules under H7–H9 and H13):
// HostConfig's away pair, DeviceSettings' view of it and AwayPolicy, compiled as one module with
// StreamProtocol's HostSettings.swift (build.sh strips `import StreamProtocol`):
//
//   Tests/checks/away-quality/build.sh . .build/checks/away-quality/check && .build/checks/away-quality/check
//
// What it checks: `standard` starts away at Low · Standard; `validated()` bounds the away pair as the
// home one; `changes(to:)` names the away pair's changes as the log does ("away bitrate 4 → 15 Mbps
// per 60 fps", "away points → Retina"); `effective(away:)`; a device's state shows the pair its
// connection controls, and a change from away lands on the away pair and never on the home one, the
// rest as at home; the whitelist is the same from both routes; who counts as away; when the away
// quality is the target (and that the flag stays with nobody connected); and the two lines. Also
// HostConfig's other defaults: Share clipboard, Send Audio, and Sill.app's `app` (the CLI's
// `standard` with the virtual display on); and Direct Wireless, a paired device's alone at home
// (`accepted`'s `paired`, and `DeviceSettings.paired`: the security scan's finding 8, 2026-10-29).
import CoreGraphics
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print("\(ok ? "ok" : "FAIL") \(what)")
    if !ok { failures += 1 }
}
func eq<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b, "\(what): \(a)" + (a == b ? "" : " (want \(b))")) }

let standard = HostConfig.standard

// MARK: HostConfig

eq(standard.awayBitrate, 4_000_000, "standard: away at Low")
eq(standard.awayCaptureScale, 1, "standard: away at Standard")
eq(standard.bitrate, 15_000_000, "standard: home at Balanced, as before")
eq(standard.captureScale, 2, "standard: home at Retina, as before")
check(standard.validated() == standard, "standard is valid as it is")

do {
    var c = standard
    c.awayBitrate = 0; c.awayCaptureScale = 0
    eq(c.validated().awayBitrate, 1_000_000, "validated: an away bitrate under 1 Mbps is 1 Mbps")
    eq(c.validated().awayCaptureScale, 1, "validated: an away scale of 0 is Standard")
    c.awayBitrate = 250_000_000; c.awayCaptureScale = 3
    eq(c.validated().awayBitrate, 200_000_000, "validated: an away bitrate over 200 Mbps is 200 Mbps")
    eq(c.validated().awayCaptureScale, 2, "validated: an away scale of 3 is Retina")
    c.awayBitrate = 12_345_678; c.awayCaptureScale = 1.5
    eq(c.validated().awayBitrate, 12_345_678, "validated: a hand-set away bitrate inside the bounds stays")
    eq(c.validated().awayCaptureScale, 2, "validated: 1.5 is Retina")
    c.awayCaptureScale = 1.49
    eq(c.validated().awayCaptureScale, 1, "validated: 1.49 is Standard")
    // The two pairs are bounded apart: one never borrows the other's value.
    c = standard
    c.captureScale = 1; c.awayCaptureScale = 2
    eq(c.validated().captureScale, 1, "validated: the home scale is its own")
    eq(c.validated().awayCaptureScale, 2, "validated: the away scale is its own")
    c.bitrate = 250_000_000; c.awayBitrate = 4_000_000
    eq(c.validated().awayBitrate, 4_000_000, "validated: the away bitrate is its own")
}

do {
    var to = standard
    to.awayBitrate = 15_000_000
    eq(standard.changes(to: to), "away bitrate 4 → 15 Mbps per 60 fps", "changes: the away bitrate")
    to = standard
    to.awayCaptureScale = 2
    eq(standard.changes(to: to), "away points → Retina", "changes: the away scale")
    var from = standard
    from.awayBitrate = 15_000_000
    to = from
    to.awayBitrate = 8_000_000; to.awayCaptureScale = 2
    eq(from.changes(to: to), "away bitrate 15 → 8 Mbps per 60 fps, away points → Retina", "changes: both (H9's line)")
    to = standard
    to.bitrate = 8_000_000; to.captureScale = 1; to.awayBitrate = 15_000_000; to.awayCaptureScale = 2
    eq(standard.changes(to: to), "bitrate 15 → 8 Mbps per 60 fps, Retina → points, away bitrate 4 → 15 Mbps per 60 fps, away points → Retina",
       "changes: the home pair, then the away pair")
    to = standard
    to.awayBitrate = 8_500_000
    eq(standard.changes(to: to), "away bitrate 4 → 8.5 Mbps per 60 fps", "changes: a bitrate that is not whole megabits")
}

do {
    var c = standard
    c.bitrate = 40_000_000; c.captureScale = 2
    check(c.effective(away: true) == (4_000_000, 1), "effective(away: true) is the away pair")
    check(c.effective(away: false) == (40_000_000, 2), "effective(away: false) is the home pair")
}

// What each quality asks of the pipeline (HostConfig.runs): Very Low Standard and at most 30 fps, every other what is chosen.
do {
    for raw in SettingsChoices.bitrate + [1_000_000, 2_000_000, 12_000_000, 200_000_000] {
        for scale in [1.0, 2.0] {
            for fps in SettingsChoices.maxFPS + [24] {
                var c = standard
                c.maxFPS = fps
                c.bitrate = raw; c.captureScale = CGFloat(scale); c.awayBitrate = 40_000_000; c.awayCaptureScale = 2
                let least = raw == 1_500_000
                check(c.runs(away: false) == (raw, least ? 1 : CGFloat(scale), least ? min(30, fps) : fps), "\(raw) at \(scale), \(fps) fps: \(c.runs(away: false))")
                check(c.runs(away: true) == (40_000_000, 2, fps), "…and nothing of it away")
                c.awayBitrate = raw; c.awayCaptureScale = CGFloat(scale); c.bitrate = 40_000_000; c.captureScale = 2
                check(c.runs(away: true) == (raw, least ? 1 : CGFloat(scale), least ? min(30, fps) : fps), "the same away: \(c.runs(away: true))")
                check(c.runs(away: false) == (40_000_000, 2, fps), "…and nothing of it at home")
            }
        }
    }
    var c = standard
    c.awayBitrate = 1_500_000; c.awayCaptureScale = 2
    check(c.validated().awayBitrate == 1_500_000, "Very Low is within what the pipeline takes")
    check(c.streamSettings(away: true).captureScale == 2 && c.streamSettings(away: true).maxFPS == 120 && c.streamSettings(away: true).bitrate == 1_500_000,
          "a device is told what is chosen, so Retina and 120 fps are back with the next quality")
    eq(AwayPolicy.awayLine(c), "Away from home: every connected device is away; streaming at Very Low · Standard (1.5 Mbps per 60 fps, points). The home quality stays Balanced · Retina.",
       "the line away names what runs")
    check(standard.bitrate != 1_500_000 && standard.awayBitrate == 4_000_000, "never a default, at home or away")
    eq([HostConfig.mbps(750_000), HostConfig.mbps(1_500_000), HostConfig.mbps(8_000_000)], ["0.75", "1.5", "8"], "figures under a megabit")
    let took = DeviceSettings.accepted(HostSettingsChange(bitrate: 1_500_000), virtualDisplayAvailable: true, virtualDesktopAvailable: true, fromRemote: true, paired: true)
    check(took.0.bitrate == 1_500_000 && took.refused.isEmpty, "a device may pick it, away too")
}

// Share clipboard with devices (docs/clipboard-plan.md), HostConfig's other knob since: on in
// `standard`, named in the log's line, and the Mac's alone, so no change a device sends moves it.
do {
    check(standard.shareClipboard, "standard: Share clipboard with devices on")
    var off = standard
    off.shareClipboard = false
    eq(standard.changes(to: off), "share clipboard on → off", "changes: the clipboard's switch")
    eq(off.changes(to: standard), "share clipboard off → on", "changes: and back")
    check(!off.validated().shareClipboard && standard.validated().shareClipboard, "validated keeps it either way")
    let made = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                          virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                          requirePairing: true, shareClipboard: false, sendAudio: false, shareClipboardImages: true, offConsoleView: false,
                          lockAfterSession: false, lockSleepsDisplay: true, lockOnlyAfterAway: false,
                          darkenScreen: .off, darkenKeysLock: true, headlessDisplay: true,
                          virtualDesktop: false, virtualDesktopSize: "device", virtualDesktopHz: 0,
                          darkenWait: .short, darkenHidesPointer: true, virtualDesktopApps: true, shareFiles: true, filesFolder: nil,
                          darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true, virtualDesktopWait: .short)
    check(!made.shareClipboard, "a HostConfig made with it off has it off (as Sill.app's settings make one)")
    let all = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                 directWireless: true)
    check(!off.applying(all).shareClipboard && !off.applyingAway(all).shareClipboard
          && standard.applying(all).shareClipboard && standard.applyingAway(all).shareClipboard,
          "a device's change never moves it, at home or away")
}

// Include images (docs/clipboard-plan.md, "Generation 2"; #300 finished): the Mac owner's say on the
// clipboard's images, under Share clipboard with devices: on in `standard` and `app` (each device's Include
// Images is off until turned on, the one opt-in), named in the log's line, kept by `validated`, stored as
// made, and the Mac's alone, so no change a device sends moves it.
do {
    check(standard.shareClipboardImages && HostConfig.app.shareClipboardImages, "standard and app: Include images on")
    var off = standard
    off.shareClipboardImages = false
    eq(standard.changes(to: off), "clipboard images on → off", "changes: Include images")
    eq(off.changes(to: standard), "clipboard images off → on", "changes: and back")
    var both = standard
    both.shareClipboard = false
    both.shareClipboardImages = false
    eq(standard.changes(to: both), "share clipboard on → off, clipboard images on → off", "changes: both, Share clipboard first")
    check(!off.validated().shareClipboardImages && standard.validated().shareClipboardImages, "validated keeps it either way")
    let made = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                          virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                          requirePairing: true, shareClipboard: true, sendAudio: false, shareClipboardImages: false, offConsoleView: false,
                          lockAfterSession: false, lockSleepsDisplay: true, lockOnlyAfterAway: false,
                          darkenScreen: .off, darkenKeysLock: true, headlessDisplay: true,
                          virtualDesktop: false, virtualDesktopSize: "device", virtualDesktopHz: 0,
                          darkenWait: .short, darkenHidesPointer: true, virtualDesktopApps: true, shareFiles: true, filesFolder: nil,
                          darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true, virtualDesktopWait: .short)
    check(!made.shareClipboardImages && made.shareClipboard, "a HostConfig made with it off has it off, Share clipboard on (as Sill.app's settings make one)")
    let all = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                 directWireless: true)
    check(!off.applying(all).shareClipboardImages && !off.applyingAway(all).shareClipboardImages
          && standard.applying(all).shareClipboardImages && standard.applyingAway(all).shareClipboardImages,
          "a device's change never moves it, at home or away")
}

// Use iPhone and iPad microphones (docs/microphone-plan.md §3.3), the Mac's alone: off in `standard` and `app`,
// named in the log's line, kept by `validated`, and never moved by a device's change.
do {
    check(!standard.deviceMicrophone && !HostConfig.app.deviceMicrophone, "standard and app: device microphones off")
    var on = standard
    on.deviceMicrophone = true
    eq(standard.changes(to: on), "device microphones off → on", "changes: the device microphones' switch")
    eq(on.changes(to: standard), "device microphones on → off", "changes: and back")
    check(on.validated().deviceMicrophone && !standard.validated().deviceMicrophone, "validated keeps it either way")
    let made = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                          virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                          requirePairing: true, shareClipboard: true, sendAudio: false, shareClipboardImages: true, offConsoleView: false,
                          lockAfterSession: false, lockSleepsDisplay: true, lockOnlyAfterAway: false,
                          darkenScreen: .off, darkenKeysLock: true, headlessDisplay: true,
                          virtualDesktop: false, virtualDesktopSize: "device", virtualDesktopHz: 0,
                          darkenWait: .short, darkenHidesPointer: true, virtualDesktopApps: true, shareFiles: true, filesFolder: nil,
                          darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true, virtualDesktopWait: .short,
                          deviceMicrophone: true)
    check(made.deviceMicrophone, "a HostConfig made with it on has it on (as Sill.app's settings make one)")
    let all = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                 directWireless: true, sendAudio: true)
    check(on.applying(all).deviceMicrophone && on.applyingAway(all).deviceMicrophone && !standard.applying(all).deviceMicrophone
          && !standard.applyingAway(all).deviceMicrophone, "a device's change never moves it, at home or away")
}
// Show this account while another user is on the screen (docs/off-console-plan.md, issue #316), the Mac's alone:
// off in `standard` and `app`, named in the log's line, kept by `validated`, and never moved by a device's change.
do {
    check(!standard.offConsoleView && !HostConfig.app.offConsoleView, "standard and app: the off-console view off")
    var on = standard
    on.offConsoleView = true
    eq(standard.changes(to: on), "off-console view off → on", "changes: the off-console view's switch")
    eq(on.changes(to: standard), "off-console view on → off", "changes: and back")
    check(on.validated().offConsoleView && !standard.validated().offConsoleView, "validated keeps it either way")
    let made = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                          virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                          requirePairing: true, shareClipboard: true, sendAudio: false, shareClipboardImages: true, offConsoleView: true,
                          lockAfterSession: false, lockSleepsDisplay: true, lockOnlyAfterAway: false,
                          darkenScreen: .off, darkenKeysLock: true, headlessDisplay: true,
                          virtualDesktop: false, virtualDesktopSize: "device", virtualDesktopHz: 0,
                          darkenWait: .short, darkenHidesPointer: true, virtualDesktopApps: true, shareFiles: false, filesFolder: "/tmp/x",
                          darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true, virtualDesktopWait: .short)
    check(made.offConsoleView, "a HostConfig made with it on has it on (as Sill.app's settings make one)")
    let all = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                 directWireless: true)
    check(on.applying(all).offConsoleView && on.applyingAway(all).offConsoleView
          && !standard.applying(all).offConsoleView && !standard.applyingAway(all).offConsoleView,
          "a device's change never moves it, at home or away")
}

// Lock this Mac when the last device leaves (docs/privacy-mode-plan.md, part 1; #283), the Mac's alone: off in `standard`
// and `app`, named in the log's line, kept by `validated`, set by a HostConfig made with it, never moved by a device's
// change at home or away, and no other knob moved by it.
do {
    check(!standard.lockAfterSession && !HostConfig.app.lockAfterSession, "standard and app: the lock when the last device leaves off")
    var on = standard
    on.lockAfterSession = true
    eq(standard.changes(to: on), "lock when the last device leaves off → on", "changes: the lock's switch")
    eq(on.changes(to: standard), "lock when the last device leaves on → off", "changes: and back")
    check(on.validated().lockAfterSession && !standard.validated().lockAfterSession, "validated keeps it either way")
    let made = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                          virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                          requirePairing: true, shareClipboard: true, sendAudio: false, shareClipboardImages: true, offConsoleView: false,
                          lockAfterSession: true, lockSleepsDisplay: true, lockOnlyAfterAway: false, darkenScreen: .off, darkenKeysLock: true,
                          headlessDisplay: true, virtualDesktop: false, virtualDesktopSize: "device", virtualDesktopHz: 0,
                          darkenWait: .short, darkenHidesPointer: true, virtualDesktopApps: true, shareFiles: true, filesFolder: nil,
                          darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true, virtualDesktopWait: .short)
    check(made.lockAfterSession && !made.offConsoleView, "a HostConfig made with it on has it on, and the off-console view as given")
    let all = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                 directWireless: true, sendAudio: true)
    check(on.applying(all).lockAfterSession && on.applyingAway(all).lockAfterSession
          && !standard.applying(all).lockAfterSession && !standard.applyingAway(all).lockAfterSession,
          "a device's change never moves it, at home or away")
    var others = on
    others.lockAfterSession = false
    check(others == standard, "turning it on moves no other knob")
}

// Its two switches (the review of PR #402: Noah's "a toggle wherever sensible"), the Mac's alone like it: Turn off its
// display too on and Only after a device away from home off in `standard` and `app` (the plan's open decisions 6 and
// 5), each named in the log's line both ways, kept by `validated` whatever the lock's switch says, set by a HostConfig
// made with it, never moved by a device's change at home or away, and moving no other knob.
do {
    check(standard.lockSleepsDisplay && HostConfig.app.lockSleepsDisplay, "standard and app: its display off with the lock")
    check(!standard.lockOnlyAfterAway && !HostConfig.app.lockOnlyAfterAway, "standard and app: every session counts, home or away")
    var lit = standard
    lit.lockSleepsDisplay = false
    eq(standard.changes(to: lit), "its display off with the lock on → off", "changes: the display's switch")
    eq(lit.changes(to: standard), "its display off with the lock off → on", "changes: and back")
    var away = standard
    away.lockOnlyAfterAway = true
    eq(standard.changes(to: away), "lock only after a device away from home off → on", "changes: the scope's switch")
    eq(away.changes(to: standard), "lock only after a device away from home on → off", "changes: and back")
    var all3 = standard
    all3.lockAfterSession = true
    all3.lockSleepsDisplay = false
    all3.lockOnlyAfterAway = true
    eq(standard.changes(to: all3),
       "lock when the last device leaves off → on, its display off with the lock on → off, lock only after a device away from home off → on",
       "changes: all three in one line, in the pane's order")
    check(!lit.validated().lockSleepsDisplay && away.validated().lockOnlyAfterAway && standard.validated().lockSleepsDisplay
          && !standard.validated().lockOnlyAfterAway, "validated keeps both either way, with the lock's switch off")
    let made = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                          virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                          requirePairing: true, shareClipboard: true, sendAudio: false, shareClipboardImages: true, offConsoleView: false,
                          lockAfterSession: true, lockSleepsDisplay: false, lockOnlyAfterAway: true, darkenScreen: .off, darkenKeysLock: true,
                          headlessDisplay: true, virtualDesktop: false, virtualDesktopSize: "device", virtualDesktopHz: 0,
                          darkenWait: .short, darkenHidesPointer: true, virtualDesktopApps: true, shareFiles: true, filesFolder: nil,
                          darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true, virtualDesktopWait: .short)
    check(!made.lockSleepsDisplay && made.lockOnlyAfterAway && made.lockAfterSession, "a HostConfig made with them has them as given")
    let change = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                    directWireless: true, sendAudio: true)
    check(!lit.applying(change).lockSleepsDisplay && !lit.applyingAway(change).lockSleepsDisplay
          && standard.applying(change).lockSleepsDisplay && standard.applyingAway(change).lockSleepsDisplay,
          "a device's change never moves the display's switch, at home or away")
    check(away.applying(change).lockOnlyAfterAway && away.applyingAway(change).lockOnlyAfterAway
          && !standard.applying(change).lockOnlyAfterAway && !standard.applyingAway(change).lockOnlyAfterAway,
          "a device's change never moves the scope's switch, at home or away")
    var back = all3
    back.lockAfterSession = false
    back.lockSleepsDisplay = true
    back.lockOnlyAfterAway = false
    check(back == standard, "the three move no other knob")
}

// Darken this Mac's screen (docs/privacy-mode-plan.md, part 2; #133, #323), the Mac's alone: off in `standard` and `app`,
// its keys locking once it is on, named in the log's line both ways, kept by `validated`, set by a HostConfig made with
// them, never moved by a device's change at home or away, and no other knob moved by them.
do {
    check(standard.darkenScreen == .off && HostConfig.app.darkenScreen == .off, "standard and app: darkening off")
    check(standard.darkenKeysLock && HostConfig.app.darkenKeysLock, "standard and app: a key on the dark Mac locks it, once darkening is on")
    eq(HostConfig.Darken.allCases.map(\.rawValue), ["off", "away", "any"], "the scopes' names (the CLI's --darken=away|any)")
    var on = standard
    on.darkenScreen = .away
    eq(standard.changes(to: on), "darken the screen off → away", "changes: darkening's switch")
    var any = on
    any.darkenScreen = .any
    eq(on.changes(to: any), "darken the screen away → any", "changes: its scope")
    eq(any.changes(to: standard), "darken the screen any → off", "changes: and off")
    var pass = on
    pass.darkenKeysLock = false
    eq(on.changes(to: pass), "a key on the dark Mac locks → passes", "changes: its keys")
    eq(pass.changes(to: on), "a key on the dark Mac passes → locks", "changes: and back")
    check(any.validated().darkenScreen == .any && !pass.validated().darkenKeysLock && standard.validated().darkenKeysLock,
          "validated keeps both either way")
    let made = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                          virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                          requirePairing: true, shareClipboard: true, sendAudio: false, shareClipboardImages: true, offConsoleView: false, lockAfterSession: false,
                          lockSleepsDisplay: true, lockOnlyAfterAway: false, darkenScreen: .any, darkenKeysLock: false,
                          headlessDisplay: true, virtualDesktop: false, virtualDesktopSize: "device", virtualDesktopHz: 0,
                          darkenWait: .short, darkenHidesPointer: true, virtualDesktopApps: true, shareFiles: true, filesFolder: nil,
                          darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true, virtualDesktopWait: .short)
    check(made.darkenScreen == .any && !made.darkenKeysLock && !made.lockAfterSession, "a HostConfig made with them has them, and the lock as given")
    let all = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                 directWireless: true, sendAudio: true)
    check(any.applying(all).darkenScreen == .any && any.applyingAway(all).darkenScreen == .any
          && standard.applying(all).darkenScreen == .off && standard.applyingAway(all).darkenScreen == .off,
          "a device's change never moves darkening, at home or away")
    check(!pass.applying(all).darkenKeysLock && !pass.applyingAway(all).darkenKeysLock
          && standard.applying(all).darkenKeysLock && standard.applyingAway(all).darkenKeysLock,
          "nor its keys")
    var others = pass
    others.darkenScreen = .off
    others.darkenKeysLock = true
    check(others == standard, "they move no other knob")
}

// Under it (run 6 of PR #400, Noah, 2026-11-24): Stay dark after the last device leaves, 5 s or 30 s, and Hide the
// pointer too, the Mac's alone like it: 5 s and the pointer hidden in `standard` and `app`, the two waits' seconds,
// each named in the log's line both ways, kept by `validated`, set by a HostConfig made with them, never moved by a
// device's change at home or away, and moving no other knob.
do {
    check(standard.darkenWait == .short && HostConfig.app.darkenWait == .short, "standard and app: dark 5 s after the last device leaves")
    check(standard.darkenHidesPointer && HostConfig.app.darkenHidesPointer, "standard and app: the pointer hidden on the dark screen")
    eq(HostConfig.DarkenWait.allCases.map(\.rawValue), [5, 30], "the two waits, in seconds (the CLI's --darken-wait=5|30, the saved value)")
    eq(HostConfig.DarkenWait.allCases.map(\.seconds), [5.0, 30.0], "and as the rule's seconds")
    var long = standard
    long.darkenWait = .long
    eq(standard.changes(to: long), "dark after the last device leaves 5 → 30 s", "changes: the wait")
    eq(long.changes(to: standard), "dark after the last device leaves 30 → 5 s", "changes: and back")
    var shown = standard
    shown.darkenHidesPointer = false
    eq(standard.changes(to: shown), "the pointer on the dark screen hidden → shown", "changes: the pointer's switch")
    eq(shown.changes(to: standard), "the pointer on the dark screen shown → hidden", "changes: and back")
    check(long.validated().darkenWait == .long && !shown.validated().darkenHidesPointer && standard.validated().darkenHidesPointer,
          "validated keeps both either way")
    let made = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                          virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                          requirePairing: true, shareClipboard: true, sendAudio: false, shareClipboardImages: true, offConsoleView: false, lockAfterSession: false,
                          lockSleepsDisplay: true, lockOnlyAfterAway: false, darkenScreen: .away, darkenKeysLock: true,
                          headlessDisplay: true, virtualDesktop: false, virtualDesktopSize: "device", virtualDesktopHz: 0,
                          darkenWait: .long, darkenHidesPointer: false, virtualDesktopApps: true, shareFiles: true, filesFolder: nil,
                          darkenCoversDrops: false, darkenVoiceOverLocks: false, lockNotAfterUnlockHere: false, virtualDesktopWait: .short)
    check(made.darkenWait == .long && !made.darkenHidesPointer && made.darkenKeysLock, "a HostConfig made with them has them as given")
    check(!made.darkenCoversDrops && !made.darkenVoiceOverLocks && !made.lockNotAfterUnlockHere, "and run 9's three as given")
    let all = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                 directWireless: true, sendAudio: true)
    check(long.applying(all).darkenWait == .long && long.applyingAway(all).darkenWait == .long
          && standard.applying(all).darkenWait == .short && standard.applyingAway(all).darkenWait == .short,
          "a device's change never moves the wait, at home or away")
    check(!shown.applying(all).darkenHidesPointer && !shown.applyingAway(all).darkenHidesPointer
          && standard.applying(all).darkenHidesPointer && standard.applyingAway(all).darkenHidesPointer,
          "nor the pointer's switch")
    var both = long
    both.darkenHidesPointer = false
    eq(standard.changes(to: both), "dark after the last device leaves 5 → 30 s, the pointer on the dark screen hidden → shown",
       "changes: both in one line")
    var back = both
    back.darkenWait = .short
    back.darkenHidesPointer = true
    check(back == standard, "they move no other knob")
}

// Run 9 of PR #400 (the darkening's known defects 1, 12 and 3): Stay dark 30 seconds if a connection drops, Starting
// VoiceOver on this Mac locks it, and under the lock Not if you unlocked it here meanwhile, the Mac's alone like the
// darkening's others: on in `standard` and `app`, each named in the log's line both ways, kept by `validated`, never moved
// by a device's change at home or away, and moving no other knob.
do {
    check(standard.darkenCoversDrops && HostConfig.app.darkenCoversDrops, "standard and app: dark 30 s after a dropped connection")
    check(standard.darkenVoiceOverLocks && HostConfig.app.darkenVoiceOverLocks, "standard and app: VoiceOver starting on the dark Mac locks it")
    check(standard.lockNotAfterUnlockHere && HostConfig.app.lockNotAfterUnlockHere, "standard and app: the lock spares a visit unlocked here")
    var drops = standard
    drops.darkenCoversDrops = false
    eq(standard.changes(to: drops), "dark 30 s after a dropped connection on → off", "changes: the drop's switch")
    eq(drops.changes(to: standard), "dark 30 s after a dropped connection off → on", "changes: and back")
    var voice = standard
    voice.darkenVoiceOverLocks = false
    eq(standard.changes(to: voice), "VoiceOver on the dark Mac locks it → passes", "changes: VoiceOver's switch")
    eq(voice.changes(to: standard), "VoiceOver on the dark Mac passes → locks it", "changes: and back")
    var here = standard
    here.lockNotAfterUnlockHere = false
    eq(standard.changes(to: here), "no lock after an unlock here on → off", "changes: the lock's new switch")
    eq(here.changes(to: standard), "no lock after an unlock here off → on", "changes: and back")
    check(!drops.validated().darkenCoversDrops && !voice.validated().darkenVoiceOverLocks && !here.validated().lockNotAfterUnlockHere
          && standard.validated().darkenCoversDrops, "validated keeps all three either way")
    let all = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                 directWireless: true, sendAudio: true)
    check(!drops.applying(all).darkenCoversDrops && !drops.applyingAway(all).darkenCoversDrops
          && !voice.applying(all).darkenVoiceOverLocks && !voice.applyingAway(all).darkenVoiceOverLocks
          && !here.applying(all).lockNotAfterUnlockHere && !here.applyingAway(all).lockNotAfterUnlockHere
          && standard.applying(all).darkenCoversDrops && standard.applyingAway(all).lockNotAfterUnlockHere,
          "a device's change never moves them, at home or away")
    var three = drops
    three.darkenVoiceOverLocks = false
    three.lockNotAfterUnlockHere = false
    eq(standard.changes(to: three),
       "dark 30 s after a dropped connection on → off, VoiceOver on the dark Mac locks it → passes, no lock after an unlock here on → off",
       "changes: all three in one line")
    var back = three
    back.darkenCoversDrops = true
    back.darkenVoiceOverLocks = true
    back.lockNotAfterUnlockHere = true
    check(back == standard, "they move no other knob")
}

// The Virtual Desktop's wait (Noah, 2026-11-29: "a choice in Settings of 5 or 30 seconds"; HostConfig.virtualDesktopWait,
// Settings › Displays' Keep it after your device disconnects), the Mac's alone like the dark's: 30 s in `app` (Noah,
// 2026-12-26), 5 s in `standard` (the CLI's lines as they were), the two waits' seconds, named in the log's line both ways, kept by `validated`, set by a HostConfig
// made with it, never moved by a device's change at home or away, and moving no other knob.
do {
    check(HostConfig.app.virtualDesktopWait == .long && standard.virtualDesktopWait == .short,
          "app (Sill.app): the Virtual Desktop kept 30 s once its devices are gone; standard (the CLI): 5 s")
    eq(HostConfig.VirtualDesktopWait.allCases.map(\.rawValue), [5, 30], "the two waits, in seconds (the CLI's --virtual-desktop-wait=5|30, the saved value)")
    eq(HostConfig.VirtualDesktopWait.allCases.map(\.seconds), [5.0, 30.0], "and as the rule's seconds")
    var long = standard
    long.virtualDesktopWait = .long
    eq(standard.changes(to: long), "virtual desktop kept after no device shows it 5 → 30 s", "changes: the Virtual Desktop's wait")
    eq(long.changes(to: standard), "virtual desktop kept after no device shows it 30 → 5 s", "changes: and back")
    check(long.validated().virtualDesktopWait == .long && standard.validated().virtualDesktopWait == .short, "validated keeps it either way")
    let made = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                          virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                          requirePairing: true, shareClipboard: true, sendAudio: false, shareClipboardImages: true, offConsoleView: false, lockAfterSession: false,
                          lockSleepsDisplay: true, lockOnlyAfterAway: false, darkenScreen: .off, darkenKeysLock: true,
                          headlessDisplay: true, virtualDesktop: true, virtualDesktopSize: "device", virtualDesktopHz: 0,
                          darkenWait: .short, darkenHidesPointer: true, virtualDesktopApps: true, shareFiles: true, filesFolder: nil,
                          darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true, virtualDesktopWait: .long)
    check(made.virtualDesktopWait == .long && made.darkenWait == .short, "a HostConfig made with it has it as given, apart from the dark's")
    let all = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                 directWireless: true, sendAudio: true)
    check(long.applying(all).virtualDesktopWait == .long && long.applyingAway(all).virtualDesktopWait == .long
          && standard.applying(all).virtualDesktopWait == .short && standard.applyingAway(all).virtualDesktopWait == .short,
          "a device's change never moves it, at home or away")
    var off = HostSettingsChange(token: 2)
    off.virtualDesktop = false
    off.virtualDesktopApps = false
    var on = HostSettingsChange(token: 3)
    on.virtualDesktop = true
    on.virtualDesktopApps = true
    check(standard.applying(off).virtualDesktopWait == .short && standard.applyingAway(off).virtualDesktopWait == .short
          && long.applying(on).virtualDesktopWait == .long && long.applyingAway(on).virtualDesktopWait == .long
          && long.applying(off).virtualDesktopWait == .long && standard.applying(on).virtualDesktopWait == .short,
          "nor a device's change of the Virtual Desktop's own switches, either way")
    var both = long
    both.darkenWait = .long
    eq(standard.changes(to: both), "dark after the last device leaves 5 → 30 s, virtual desktop kept after no device shows it 5 → 30 s",
       "changes: the two waits in one line, each its own")
    var back = long
    back.virtualDesktopWait = .short
    check(back == standard, "it moves no other knob")
}

// Follow apps in full screen (HostConfig.followsFullScreenApps): on in `standard` and `app`; named in the log's line both ways,
// kept by `validated`, and the Mac's alone: no device's change moves it.
do {
    check(standard.followsFullScreenApps && HostConfig.app.followsFullScreenApps, "standard and app: Follow apps in full screen on")
    var off = standard
    off.followsFullScreenApps = false
    eq(standard.changes(to: off), "follow apps in full screen on → off", "changes: Follow apps in full screen")
    eq(off.changes(to: standard), "follow apps in full screen off → on", "changes: and back")
    check(!off.validated().followsFullScreenApps && standard.validated().followsFullScreenApps, "validated keeps it either way")
    check(!off.applying(HostSettingsChange(maxFPS: 60)).followsFullScreenApps && !off.applyingAway(HostSettingsChange(maxFPS: 60)).followsFullScreenApps, "a device's change leaves it")
}

// HDR (HostConfig.hdr): off in `standard` and `app`; named both ways; reported to every
// device; set from a paired session alone, home or away, as the Virtual Desktop, on only where this Mac can, off always,
// and to one of its three words alone; moving no other knob.
do {
    check(standard.hdr == .off && HostConfig.app.hdr == .off, "standard and app: HDR off")
    var pq = standard
    pq.hdr = .pq
    eq(standard.changes(to: pq), "Color SDR → HDR", "changes: HDR")
    eq(pq.changes(to: standard), "Color HDR → SDR", "changes: and back")
    check(pq.validated().hdr == .pq && pq.streamSettings(away: true).hdr == "pq" && standard.streamSettings(away: false).hdr == "off", "kept by validated, and reported")
    func change(_ w: String) -> HostSettingsChange { var c = HostSettingsChange(token: 1); c.hdr = w; return c }
    for remote in [false, true] {
        for paired in [false, true] {
            for can in [false, true] {
                for w in ["off", "hlg", "pq", "PQ", "dolby"] {
                    let (ok, refused) = DeviceSettings.accepted(change(w), virtualDisplayAvailable: true, virtualDesktopAvailable: true, hdrAvailable: can,
                                                                fromRemote: remote, paired: paired)
                    let takes = paired && (w == "off" || (can && ["hlg", "pq"].contains(w)))
                    check(ok.hdr == (takes ? w : nil) && refused.isEmpty == takes, "HDR \(w) (away \(remote), paired \(paired), the Mac can \(can)): \(takes ? "taken" : "refused")")
                }
            }
        }
    }
    check(standard.applying(change("pq")) == pq && standard.applyingAway(change("pq")) == pq && pq.applying(change("off")) == standard
          && pq.applying(HostSettingsChange(maxFPS: 60)).hdr == .pq, "it moves no other knob, and a change without it leaves it")
    check(standard.applying(change("hlg")) == standard && pq.applying(change("hlg")) == standard, "HLG, which no Mac offers, from a test build's device: SDR")
}

// Native Touch (HostConfig.nativeTouch): on in Sill.app alone (Noah, 2026-12-26), the Mac's alone, and named as it changes.
do {
    check(!standard.nativeTouch && HostConfig.app.nativeTouch, "Native Touch: on in Sill.app, off in the CLI, which can make no touchscreen")
    var off = HostConfig.app
    off.nativeTouch = false
    check(!off.validated().nativeTouch && HostConfig.app.validated().nativeTouch, "Native Touch: validated keeps it either way")
    check(HostConfig.app.changes(to: off) == "native touch on → off" && off.changes(to: .app) == "native touch off → on", "Native Touch: its change named: \(HostConfig.app.changes(to: off))")
    check(!off.applying(HostSettingsChange(maxFPS: 60, sendAudio: true)).nativeTouch, "Native Touch: a device's change leaves it")
}

// Fill the Picture (issue #518; HostConfig.fillPicture): on in `standard` and `app`, and in a HostConfig made without it;
// named in the log's line both ways, kept by `validated`, reported to every device, and any device's to set, on or off, from
// home or away, paired or not, as Virtual Display's off is; moving no other knob.
do {
    check(standard.fillPicture && HostConfig.app.fillPicture, "standard and app: Fill the Picture on")
    var off = standard
    off.fillPicture = false
    eq(standard.changes(to: off), "fill the picture on → off", "changes: Fill the Picture")
    eq(off.changes(to: standard), "fill the picture off → on", "changes: and back")
    check(!off.validated().fillPicture && standard.validated().fillPicture, "validated keeps it either way")
    check(standard.streamSettings(away: false).fillPicture == true && off.streamSettings(away: true).fillPicture == false, "reported to a device as it is, home or away")
    for value in [true, false] {
        var change = HostSettingsChange(token: 1)
        change.fillPicture = value
        for (vd, remote, paired) in [(true, false, true), (false, true, false), (false, false, false), (true, true, true)] {
            let (ok, refused) = DeviceSettings.accepted(change, virtualDisplayAvailable: vd, virtualDesktopAvailable: false, fromRemote: remote, paired: paired)
            check(ok.fillPicture == value && refused.isEmpty, "a device sets it \(value ? "on" : "off") (away \(remote), paired \(paired))")
        }
        var wants = standard
        wants.fillPicture = value
        check(standard.applying(change) == wants && standard.applyingAway(change) == wants && off.applying(change) == wants, "and it moves no other knob")
    }
    check(off.applying(HostSettingsChange(maxFPS: 60)).fillPicture == false, "a change without it leaves it")
}

// Wait before locking (Noah, 2026-12-08: "Make it a choice of 5 or 30 like darkening has"; HostConfig.lockWait, Settings ›
// Devices under Lock this Mac when the last device leaves), the Mac's alone like the dark's: 30 s in `standard` and `app`
// and in a HostConfig made without it (the lock's old wait, so no Mac's changes by itself), the two waits' seconds,
// named in the log's line both ways, kept by `validated`, set by a HostConfig made with it, never moved by a device's
// change at home or away, and moving no other knob.
do {
    check(standard.lockWait == .long && HostConfig.app.lockWait == .long, "standard and app: the lock 30 s after the last device leaves")
    eq(HostConfig.LockWait.allCases.map(\.rawValue), [5, 30], "the two waits, in seconds (the CLI's --lock-wait=5|30, the saved value)")
    eq(HostConfig.LockWait.allCases.map(\.seconds), [5.0, 30.0], "and as the rule's seconds")
    var short = standard
    short.lockWait = .short
    eq(standard.changes(to: short), "lock after the last device leaves 30 → 5 s", "changes: the lock's wait")
    eq(short.changes(to: standard), "lock after the last device leaves 5 → 30 s", "changes: and back")
    check(short.validated().lockWait == .short && standard.validated().lockWait == .long, "validated keeps it either way")
    let without = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                             virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                             requirePairing: true, shareClipboard: true, sendAudio: false, shareClipboardImages: true, offConsoleView: false,
                             lockAfterSession: true, lockSleepsDisplay: true, lockOnlyAfterAway: false, darkenScreen: .off, darkenKeysLock: true,
                             headlessDisplay: true, virtualDesktop: false, virtualDesktopSize: "device", virtualDesktopHz: 0,
                             darkenWait: .short, darkenHidesPointer: true, virtualDesktopApps: true, shareFiles: true, filesFolder: nil,
                             darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true, virtualDesktopWait: .short)
    check(without.lockWait == .long, "a HostConfig made without it waits 30 s")
    let made = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                          virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                          requirePairing: true, shareClipboard: true, sendAudio: false, shareClipboardImages: true, offConsoleView: false,
                          lockAfterSession: true, lockSleepsDisplay: true, lockOnlyAfterAway: false, darkenScreen: .off, darkenKeysLock: true,
                          headlessDisplay: true, virtualDesktop: false, virtualDesktopSize: "device", virtualDesktopHz: 0,
                          darkenWait: .long, darkenHidesPointer: true, virtualDesktopApps: true, shareFiles: true, filesFolder: nil,
                          darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true, virtualDesktopWait: .long,
                          lockWait: .short)
    check(made.lockWait == .short && made.darkenWait == .long && made.virtualDesktopWait == .long,
          "a HostConfig made with it has it as given, apart from the other two waits")
    let all = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                 directWireless: true, sendAudio: true)
    check(short.applying(all).lockWait == .short && short.applyingAway(all).lockWait == .short
          && standard.applying(all).lockWait == .long && standard.applyingAway(all).lockWait == .long,
          "a device's change never moves it, at home or away")
    var three = short
    three.darkenWait = .long
    three.virtualDesktopWait = .long
    eq(standard.changes(to: three),
       "lock after the last device leaves 30 → 5 s, dark after the last device leaves 5 → 30 s, virtual desktop kept after no device shows it 5 → 30 s",
       "changes: the three waits in one line, each its own")
    var back = short
    back.lockWait = .long
    check(back == standard, "it moves no other knob")
}

// Remove the Virtual Desktop when no device shows it (Noah, 2026-12-24: "a toggle that is off by default, meaning it gets the
// new behavior"; HostConfig.virtualDesktopOnlyWhileShown), the Mac's alone like its wait: off in `standard` and `app`, named in
// the log's line both ways, kept by `validated`, never moved by a device's change, and moving no other knob.
do {
    check(!standard.virtualDesktopOnlyWhileShown && !HostConfig.app.virtualDesktopOnlyWhileShown, "standard and app: the Virtual Desktop stays while its device is connected")
    var only = standard
    only.virtualDesktopOnlyWhileShown = true
    eq(standard.changes(to: only), "virtual desktop removed when no device shows it off → on", "changes: the switch on")
    eq(only.changes(to: standard), "virtual desktop removed when no device shows it on → off", "changes: and off")
    check(only.validated().virtualDesktopOnlyWhileShown && !standard.validated().virtualDesktopOnlyWhileShown, "validated keeps it either way")
    for on in [true, false] {
        var change = HostSettingsChange(token: 1, maxFPS: 60, virtualDisplay: true)
        change.virtualDesktop = on
        change.virtualDesktopApps = on
        check(only.applying(change).virtualDesktopOnlyWhileShown && only.applyingAway(change).virtualDesktopOnlyWhileShown
              && !standard.applying(change).virtualDesktopOnlyWhileShown && !standard.applyingAway(change).virtualDesktopOnlyWhileShown,
              "a device's change never moves it, at home or away (\(on))")
    }
    check(only != standard, "a change of it alone is a change")
    only.virtualDesktopOnlyWhileShown = false
    check(only == standard, "it moves no other knob")
}

// A Mac with no screen's display (PR #200, issues #61 and #298), the Mac's alone: on in `standard` and `app` (Noah on #61: a
// Mac with its lid closed or no monitor gets a display of its own; the gate also needs the AppKit loop), its switch in
// Settings › Virtual Display and the CLI's --no-headless-display (Noah, 2026-11-18: a toggle wherever it makes sense), named
// in the log's line, kept by `validated`, and never moved by a device's change.
do {
    check(standard.headlessDisplay && HostConfig.app.headlessDisplay, "standard and app: Sill's display for a Mac with no screen on")
    var off = standard
    off.headlessDisplay = false
    eq(standard.changes(to: off), "headless display on → off", "changes: the switch")
    eq(off.changes(to: standard), "headless display off → on", "changes: and back")
    check(!off.validated().headlessDisplay && standard.validated().headlessDisplay, "validated keeps it either way")
    let made = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                          virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                          requirePairing: true, shareClipboard: true, sendAudio: false, shareClipboardImages: true, offConsoleView: false,
                          lockAfterSession: false, lockSleepsDisplay: true, lockOnlyAfterAway: false,
                          darkenScreen: .off, darkenKeysLock: true, headlessDisplay: false,
                          virtualDesktop: false, virtualDesktopSize: "device", virtualDesktopHz: 0,
                          darkenWait: .short, darkenHidesPointer: true, virtualDesktopApps: true, shareFiles: true, filesFolder: nil,
                          darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true, virtualDesktopWait: .short)
    check(!made.headlessDisplay, "a HostConfig made with it off has it off (as Sill.app's settings make one)")
    let all = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                 directWireless: true, sendAudio: true)
    check(!off.applying(all).headlessDisplay && !off.applyingAway(all).headlessDisplay
          && standard.applying(all).headlessDisplay && standard.applyingAway(all).headlessDisplay,
          "a device's change never moves it, at home or away")
}

// The Virtual Desktop (phase 2b of docs/virtual-desktop-plan.md as revised 2026-11-18): off in `standard` and `app` (Noah,
// 2026-11-11), named in the log's line, kept by `validated`, laid by a device's change at home and away (one value for the
// Mac), taken only from a paired session, home or away (open decision 11 (a)), on only where this host can make it now,
// off always; not reported to devices before the coordinator makes it (phase 2b's commit 8).
do {
    check(!standard.virtualDesktop && !HostConfig.app.virtualDesktop, "standard and app: the Virtual Desktop off")
    var on = standard
    on.virtualDesktop = true
    eq(standard.changes(to: on), "virtual desktop off → on", "changes: the Virtual Desktop's switch")
    eq(on.changes(to: standard), "virtual desktop on → off", "changes: and back")
    check(on.validated().virtualDesktop && !standard.validated().virtualDesktop, "validated keeps it either way")
    let made = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                          virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                          requirePairing: true, shareClipboard: true, sendAudio: false, shareClipboardImages: true, offConsoleView: false,
                          lockAfterSession: false, lockSleepsDisplay: true, lockOnlyAfterAway: false,
                          darkenScreen: .off, darkenKeysLock: true, headlessDisplay: true,
                          virtualDesktop: true, virtualDesktopSize: "1920x1080@2", virtualDesktopHz: 60,
                          darkenWait: .short, darkenHidesPointer: true, virtualDesktopApps: false, shareFiles: true, filesFolder: nil,
                          darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true, virtualDesktopWait: .short)
    check(made.virtualDesktop, "a HostConfig made with it on has it on (as Sill.app's settings make one)")
    // Its size and rate, the person's choice on the Mac (Noah, 2026-11-18: "allow the user to select resolution"): the
    // device's by default in both, kept by validated when offered, anything else the device's; named in the log's line.
    check(standard.virtualDesktopSize == "device" && HostConfig.app.virtualDesktopSize == "device" && standard.virtualDesktopHz == 0
          && HostConfig.app.virtualDesktopHz == 0, "standard and app: the size and rate the device's")
    check(made.virtualDesktopSize == "1920x1080@2" && made.virtualDesktopHz == 60 && made.validated() == made,
          "a size and a rate offered: kept as made, and by validated")
    // A size the person typed (part B, 2026-11-25) is kept when it can be a display (each side 640 to 8192 pixels, a Retina
    // one 1600 or more on a side), whatever a device's budget (each device gets it scaled to its own); anything else is the
    // device's, as before. A rate typed, 24 to 120 Hz, kept; anything else the device's.
    for bad in ["", "Device", "1920x1080", "1920x1080@3", "700x700@2", "main ", "8192x8192@2", "639x800@1", "01920x1080@1"] {
        var b = made; b.virtualDesktopSize = bad
        check(b.validated().virtualDesktopSize == "device", "validated: a size neither offered nor one that can be a display (\(bad)) is the device's")
    }
    for good in ["device", "main", "1440x900@2", "2560x1440@2", "3440x1440@1", "2752x2064@2", "7680x2160@1", "999x999@2", "8192x640@1"] {
        var g = made; g.virtualDesktopSize = good
        check(g.validated().virtualDesktopSize == good, "validated: \(good) kept")
    }
    for hz in [-1, 1, 23, 121, 144, 240] {
        var b = made; b.virtualDesktopHz = hz
        check(b.validated().virtualDesktopHz == 0, "validated: a rate not allowed (\(hz)) is the device's")
    }
    for hz in [0, 24, 30, 59, 60, 75, 90, 120] {
        var g = made; g.virtualDesktopHz = hz
        check(g.validated().virtualDesktopHz == hz, "validated: \(hz) kept")
    }
    var typedSize = standard
    typedSize.virtualDesktopSize = "2752x2064@2"; typedSize.virtualDesktopHz = 90
    eq(standard.changes(to: typedSize), "virtual desktop size Match the device → Custom: 5504 × 4128 pixels, Retina, virtual desktop rate Automatic → 90 Hz",
       "changes: a typed size and rate, in pixels")
    var sized = standard
    sized.virtualDesktopSize = "1920x1080@2"; sized.virtualDesktopHz = 60
    eq(standard.changes(to: sized), "virtual desktop size Match the device → 1920 × 1080 (Retina), virtual desktop rate Automatic → 60 Hz",
       "changes: its size and rate")
    var mainSized = standard; mainSized.virtualDesktopSize = "main"
    eq(sized.changes(to: mainSized), "virtual desktop size 1920 × 1080 (Retina) → Same as main display, virtual desktop rate 60 Hz → Automatic",
       "changes: back, by words")
    check(standard.applying(HostSettingsChange(token: 1, maxFPS: 60, virtualDesktop: true)).virtualDesktopSize == "device"
          && sized.applyingAway(HostSettingsChange(bitrate: 8_000_000)).virtualDesktopSize == "1920x1080@2",
          "a device's change never moves the size or the rate (phase 3's)")
    check(standard.applying(HostSettingsChange(virtualDesktop: true)).virtualDesktop && !on.applying(HostSettingsChange(virtualDesktop: false)).virtualDesktop,
          "a device's change lays it, on and off")
    check(standard.applyingAway(HostSettingsChange(virtualDesktop: true)).virtualDesktop
          && !on.applyingAway(HostSettingsChange(virtualDesktop: false)).virtualDesktop, "…from away too: one value for the Mac")
    let all = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                 directWireless: true, sendAudio: true)
    check(on.applying(all).virtualDesktop && on.applyingAway(all).virtualDesktop && !standard.applying(all).virtualDesktop
          && !standard.applyingAway(all).virtualDesktop, "a change without it leaves it as it was")
    check(standard.streamSettings(away: false).virtualDesktop == false && on.streamSettings(away: false).virtualDesktop == true
          && on.streamSettings(away: true).virtualDesktop == true && standard.streamSettings(away: true).virtualDesktop == false,
          "reported to every device as it is, home or away (phase 2b's coordinator makes it), never nil from a host that has it")
    let unpairedWords = "virtual desktop (only a paired device)", cannotWords = "virtual desktop (this Mac cannot make it now)"
    for remote in [false, true] {
        for paired in [false, true] {
            for available in [false, true] {
                for vd in [nil, true, false] as [Bool?] {
                    let change = HostSettingsChange(token: 9, maxFPS: 60, sendAudio: true, virtualDesktop: vd)
                    let (ok, refused) = DeviceSettings.accepted(change, virtualDisplayAvailable: true, virtualDesktopAvailable: available,
                                                                fromRemote: remote, paired: paired)
                    let context = "\(remote ? "from afar" : "at home"), \(paired ? "paired" : "unpaired"), \(available ? "can make it" : "cannot"), "
                        + "the Virtual Desktop \(vd.map { $0 ? "on" : "off" } ?? "absent")"
                    let takes = vd != nil && paired && (vd == false || available)
                    eq(ok.virtualDesktop, takes ? vd : nil, "accepted \(context): \(takes ? "taken" : "not taken")")
                    eq(refused, vd == nil || takes ? [] : [paired ? cannotWords : unpairedWords], "accepted \(context): what is refused")
                    check(ok.maxFPS == 60 && ok.sendAudio == true && ok.token == nil, "accepted \(context): the rest of the change, whoever sent it")
                }
            }
        }
    }
}

// Use iPhone and iPad cameras (docs/camera-plan.md §10), the Mac's alone: off in `standard` and `app` (a switch that
// installs something into macOS starts off), named in the log's line, kept by `validated`, never moved by a device.
do {
    check(!standard.deviceCamera && !HostConfig.app.deviceCamera, "standard and app: device cameras off")
    var on = standard
    on.deviceCamera = true
    eq(standard.changes(to: on), "device cameras off → on", "changes: the cameras' switch")
    eq(on.changes(to: standard), "device cameras on → off", "changes: and back")
    check(on.validated().deviceCamera && !standard.validated().deviceCamera, "validated keeps it either way")
    let made = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                          virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                          requirePairing: true, shareClipboard: true, sendAudio: false, shareClipboardImages: true, offConsoleView: false,
                          lockAfterSession: false, lockSleepsDisplay: true, lockOnlyAfterAway: false,
                          darkenScreen: .off, darkenKeysLock: true, headlessDisplay: true,
                          virtualDesktop: false, virtualDesktopSize: "device", virtualDesktopHz: 0,
                          darkenWait: .short, darkenHidesPointer: true, virtualDesktopApps: true, shareFiles: true, filesFolder: nil,
                          darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true, virtualDesktopWait: .short,
                          deviceCamera: true)
    check(made.deviceCamera, "a HostConfig made with it on has it on")
    let all = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                 directWireless: true, sendAudio: true)
    check(on.applying(all).deviceCamera && on.applyingAway(all).deviceCamera
          && !standard.applying(all).deviceCamera && !standard.applyingAway(all).deviceCamera,
          "a device's change never moves it, at home or away")

    // Crop an upright picture to fill the frame (docs/camera-plan.md §24), under it and the Mac's alone too: on, as with
    // Continuity Camera, in both and in a HostConfig made without it.
    check(standard.cameraFillsUpright && HostConfig.app.cameraFillsUpright && made.cameraFillsUpright, "standard and app: an upright picture fills the frame")
    var whole = standard
    whole.cameraFillsUpright = false
    eq(standard.changes(to: whole), "upright pictures cropped to fill on → off", "changes: the crop's switch")
    eq(whole.changes(to: standard), "upright pictures cropped to fill off → on", "changes: and back")
    check(!whole.validated().cameraFillsUpright && standard.validated().cameraFillsUpright, "validated keeps it either way")
    check(!whole.applying(all).cameraFillsUpright && !whole.applyingAway(all).cameraFillsUpright && standard.applyingAway(all).cameraFillsUpright,
          "a device's change never moves it")
    let kept = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                          virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                          requirePairing: true, shareClipboard: true, sendAudio: false, shareClipboardImages: true, offConsoleView: false,
                          lockAfterSession: false, lockSleepsDisplay: true, lockOnlyAfterAway: false,
                          darkenScreen: .off, darkenKeysLock: true, headlessDisplay: true,
                          virtualDesktop: false, virtualDesktopSize: "device", virtualDesktopHz: 0,
                          darkenWait: .short, darkenHidesPointer: true, virtualDesktopApps: true, shareFiles: true, filesFolder: nil,
                          darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true, virtualDesktopWait: .short,
                          cameraFillsUpright: false)
    check(!kept.cameraFillsUpright, "a HostConfig made with it off has it off")
}

// Open Apps on the Virtual Desktop (2026-11-29; VirtualDesktopApps): on in `standard` and `app` (Noah: "a settings toggle (on
// by default)"), named in the log's line, kept by `validated`, set by a HostConfig made with it, laid by a device's change at
// home and away (one value for the Mac), taken only from a paired session, home or away, on or off, wherever the Virtual
// Desktop stands; reported to every device as it is; moving no other knob, and moved by no other field.
do {
    check(standard.virtualDesktopApps && HostConfig.app.virtualDesktopApps, "standard and app: apps open on the Virtual Desktop")
    var off = standard
    off.virtualDesktopApps = false
    eq(standard.changes(to: off), "apps on the virtual desktop on → off", "changes: its switch")
    eq(off.changes(to: standard), "apps on the virtual desktop off → on", "changes: and back")
    var both = standard
    both.virtualDesktop = true
    both.virtualDesktopApps = false
    eq(standard.changes(to: both), "virtual desktop off → on, apps on the virtual desktop on → off", "changes: after the Virtual Desktop's own, as in its section")
    check(!off.validated().virtualDesktopApps && standard.validated().virtualDesktopApps, "validated keeps it either way")
    let made = HostConfig(maxFPS: 60, captureScale: 1, bitrate: 8_000_000, awayBitrate: 4_000_000, awayCaptureScale: 1, prioritizeSpeed: false,
                          virtualDisplay: false, directWireless: false, remoteAccess: false, remotePort: 7455, internetAccess: false,
                          requirePairing: true, shareClipboard: true, sendAudio: false, shareClipboardImages: true, offConsoleView: false,
                          lockAfterSession: false, lockSleepsDisplay: true, lockOnlyAfterAway: false,
                          darkenScreen: .off, darkenKeysLock: true, headlessDisplay: true,
                          virtualDesktop: true, virtualDesktopSize: "device", virtualDesktopHz: 0,
                          darkenWait: .short, darkenHidesPointer: true, virtualDesktopApps: false, shareFiles: true, filesFolder: nil,
                          darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true, virtualDesktopWait: .short)
    check(!made.virtualDesktopApps && made.virtualDesktop, "a HostConfig made with it off has it off, the Virtual Desktop as given")
    check(!standard.applying(HostSettingsChange(virtualDesktopApps: false)).virtualDesktopApps
          && off.applying(HostSettingsChange(virtualDesktopApps: true)).virtualDesktopApps, "a device's change lays it, on and off")
    check(!standard.applyingAway(HostSettingsChange(virtualDesktopApps: false)).virtualDesktopApps
          && off.applyingAway(HostSettingsChange(virtualDesktopApps: true)).virtualDesktopApps, "…from away too: one value for the Mac")
    let all = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                 directWireless: true, sendAudio: true, virtualDesktop: true)
    check(!off.applying(all).virtualDesktopApps && !off.applyingAway(all).virtualDesktopApps && standard.applying(all).virtualDesktopApps
          && standard.applyingAway(all).virtualDesktopApps, "a change without it leaves it as it was, the Virtual Desktop's switch too")
    var back = standard.applying(HostSettingsChange(virtualDesktopApps: false))
    back.virtualDesktopApps = true
    check(back == standard, "it moves no other knob")
    var vdOn = standard
    vdOn.virtualDesktop = true
    check(!standard.applying(HostSettingsChange(virtualDesktopApps: true)).virtualDesktop
          && vdOn.applying(HostSettingsChange(virtualDesktopApps: false)).virtualDesktop
          && vdOn.applyingAway(HostSettingsChange(virtualDesktopApps: false)).virtualDesktop,
          "a change of it leaves the Virtual Desktop's own switch as it was, on or off, home or away")
    check(standard.streamSettings(away: false).virtualDesktopApps == true && off.streamSettings(away: false).virtualDesktopApps == false
          && off.streamSettings(away: true).virtualDesktopApps == false && standard.streamSettings(away: true).virtualDesktopApps == true,
          "reported to every device as it is, home or away, never nil from a host that has it")
    let unpairedWords = "apps on the virtual desktop (only a paired device)"
    for remote in [false, true] {
        for paired in [false, true] {
            for available in [false, true] {
                for apps in [nil, true, false] as [Bool?] {
                    let change = HostSettingsChange(token: 9, maxFPS: 60, sendAudio: true, virtualDesktopApps: apps)
                    let (ok, refused) = DeviceSettings.accepted(change, virtualDisplayAvailable: true, virtualDesktopAvailable: available,
                                                                fromRemote: remote, paired: paired)
                    let context = "\(remote ? "from afar" : "at home"), \(paired ? "paired" : "unpaired"), \(available ? "can make it" : "cannot"), "
                        + "Open Apps on the Virtual Desktop \(apps.map { $0 ? "on" : "off" } ?? "absent")"
                    let takes = apps != nil && paired
                    eq(ok.virtualDesktopApps, takes ? apps : nil, "accepted \(context): \(takes ? "taken" : "not taken")")
                    eq(refused, apps == nil || takes ? [] : [unpairedWords], "accepted \(context): what is refused")
                    check(ok.maxFPS == 60 && ok.sendAudio == true && ok.token == nil && ok.virtualDesktop == nil,
                          "accepted \(context): the rest of the change as it was")
                }
            }
        }
    }
    let twoRefused = DeviceSettings.accepted(HostSettingsChange(virtualDesktop: true, virtualDesktopApps: false), virtualDisplayAvailable: true,
                                             virtualDesktopAvailable: true, fromRemote: false, paired: false).refused
    eq(twoRefused, ["virtual desktop (only a paired device)", unpairedWords], "an unpaired change of both: each named, the switch first")
}

// Share files with devices and where they are kept (docs/files-plan.md §9), the Mac's alone: on in `standard` and
// `app` (Downloads › Sill), named in the log's line, kept by `validated`, and never moved by a device's change.
do {
    check(standard.shareFiles && HostConfig.app.shareFiles && standard.filesFolder == nil && HostConfig.app.filesFolder == nil,
          "standard and app: files shared, into Downloads › Sill")
    var off = standard
    off.shareFiles = false
    eq(standard.changes(to: off), "share files on → off", "changes: the files' switch")
    var moved = standard
    moved.filesFolder = "/Volumes/Stick/In"
    eq(standard.changes(to: moved), "files folder Downloads/Sill → another", "changes: the folder, never its path in the log")
    check(!off.validated().shareFiles && moved.validated().filesFolder == "/Volumes/Stick/In", "validated keeps both")
    let all = HostSettingsChange(token: 1, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true, virtualDisplay: true,
                                 directWireless: true)
    check(!off.applying(all).shareFiles && !off.applyingAway(all).shareFiles && moved.applying(all).filesFolder == "/Volumes/Stick/In",
          "a device's change never moves them, at home or away")
}
// Sill.app's defaults (HostConfig.app, which its HostSettings registers): the CLI's with the virtual
// display and Send Audio on (Noah, 2026-10-27), Native Touch on and the Virtual Desktop's wait 30 s (2026-12-26); the CLI keeps
// the first two off unless --virtual-display and
// --audio.
do {
    let app = HostConfig.app
    check(!standard.virtualDisplay, "standard (the CLI): the virtual display off")
    check(!standard.sendAudio, "standard (the CLI): Send Audio off")
    check(app.virtualDisplay, "app (Sill.app): the virtual display on")
    check(app.sendAudio, "app (Sill.app): Send Audio on")
    var sameButTheFour = app
    sameButTheFour.virtualDisplay = standard.virtualDisplay
    sameButTheFour.sendAudio = standard.sendAudio
    sameButTheFour.nativeTouch = standard.nativeTouch
    sameButTheFour.virtualDesktopWait = standard.virtualDesktopWait
    check(sameButTheFour == standard, "app is standard but for the virtual display, Send Audio, Native Touch and the Virtual Desktop's wait")
    check(app.validated() == app, "app is valid as it is")
    eq(standard.changes(to: app), "virtual display off → on, send audio off → on, native touch off → on, virtual desktop kept after no device shows it 5 → 30 s", "changes: the four knobs that differ")
}

// Send Audio after an update (issue #419): an update keeps what its user had. Coming from 0.5.x (the
// update check last saw a release before 0.6.0) it is saved off, once; on 0.6.x, a fresh install, or
// with no release seen, the default stays; a saved choice always wins.
do {
    eq(HostConfig.sendAudioToSave(saved: nil, settled: false, lastReleaseSeen: "v0.5.1"), false, "from 0.5.x: saved off")
    eq(HostConfig.sendAudioToSave(saved: nil, settled: false, lastReleaseSeen: "v0.4.0"), false, "from 0.4.x: saved off")
    eq(HostConfig.sendAudioToSave(saved: nil, settled: false, lastReleaseSeen: "v0.6.0"), nil, "on 0.6.x: the default stays")
    eq(HostConfig.sendAudioToSave(saved: nil, settled: false, lastReleaseSeen: "v0.6.2"), nil, "on 0.6.2: the default stays")
    eq(HostConfig.sendAudioToSave(saved: nil, settled: false, lastReleaseSeen: "v1.0.0"), nil, "on 1.0: the default stays")
    eq(HostConfig.sendAudioToSave(saved: nil, settled: false, lastReleaseSeen: "nightly"), nil, "a nightly: the default stays")
    eq(HostConfig.sendAudioToSave(saved: nil, settled: false, lastReleaseSeen: nil), nil, "a fresh install: the default stays")
    eq(HostConfig.sendAudioToSave(saved: nil, settled: true, lastReleaseSeen: "v0.5.1"), nil, "once only: a later launch saves nothing")
    for saved in [true, false] {
        eq(HostConfig.sendAudioToSave(saved: saved, settled: false, lastReleaseSeen: "v0.5.1"), nil,
           "the user's choice (\(saved ? "on" : "off")) wins")
    }
    check(HostConfig.releaseBeforeSendAudio("0.5.9") && !HostConfig.releaseBeforeSendAudio("0.6"),
          "a tag without the v reads the same")
    check(!HostConfig.releaseBeforeSendAudio("v") && !HostConfig.releaseBeforeSendAudio(""), "no version is not before")
}

// MARK: DeviceSettings

do {
    var c = standard
    c.bitrate = 40_000_000; c.captureScale = 2; c.maxFPS = 60; c.prioritizeSpeed = true; c.directWireless = true
    let away = c.streamSettings(away: true)
    eq(away.bitrate, 4_000_000, "a device away sees the away bitrate")
    eq(away.captureScale, 1, "…and the away scale")
    let home = c.streamSettings(away: false)
    eq(home.bitrate, 40_000_000, "a device at home sees the home bitrate")
    eq(home.captureScale, 2, "…and the home scale")
    for (s, route) in [(away, "away"), (home, "home")] {
        check(s.maxFPS == 60 && s.prioritizeSpeed && !s.virtualDisplay && s.directWireless == true,
              "\(route): the other four are shared")
    }
}

do {
    var c = standard
    c.bitrate = 40_000_000; c.captureScale = 2
    let change = HostSettingsChange(token: 3, maxFPS: 60, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: true, virtualDisplay: true,
                                    directWireless: nil)
    let away = c.applyingAway(change)
    eq(away.awayBitrate, 15_000_000, "applyingAway: the bitrate lands on the away pair")
    eq(away.awayCaptureScale, 2, "applyingAway: the scale lands on the away pair")
    eq(away.bitrate, 40_000_000, "applyingAway: the home bitrate stays")
    eq(away.captureScale, 2, "applyingAway: the home scale stays")
    check(away.maxFPS == 60 && away.prioritizeSpeed && away.virtualDisplay, "applyingAway: the rest as at home")
    let home = c.applying(change)
    eq(home.bitrate, 15_000_000, "applying: the bitrate lands on the home pair")
    check(home.awayBitrate == 4_000_000 && home.awayCaptureScale == 1, "applying: the away pair stays")
    // Only a bitrate: the away scale is left alone, and the state answers in the field asked about.
    let only = c.applyingAway(HostSettingsChange(bitrate: 25_000_000))
    check(only.awayCaptureScale == 1 && only.awayBitrate == 25_000_000, "applyingAway of a bitrate alone keeps the away scale")
    eq(only.streamSettings(away: true).bitrate, 25_000_000, "…and the state a device away is sent answers with it")
    eq(only.streamSettings(away: false).bitrate, 40_000_000, "…while a device at home still sees the home bitrate")
    let scaleOnly = c.applyingAway(HostSettingsChange(captureScale: 2))
    check(scaleOnly.awayCaptureScale == 2 && scaleOnly.awayBitrate == 4_000_000 && scaleOnly.captureScale == 2,
          "applyingAway of a scale alone keeps the away bitrate and the home pair")
    var retinaAway = c
    retinaAway.awayCaptureScale = 2
    let standardPick = retinaAway.applyingAway(HostSettingsChange(captureScale: 1))
    check(standardPick.awayCaptureScale == 1 && standardPick.captureScale == 2,
          "applyingAway of Standard from Retina away keeps the home Retina")
    let empty = c.applyingAway(HostSettingsChange(token: 9))
    check(empty == c, "applyingAway of nothing changes nothing")
    let dw = c.applyingAway(HostSettingsChange(directWireless: true))
    check(dw.directWireless && dw.awayBitrate == 4_000_000, "applyingAway lays a shared field as applying does")
}

do {
    // The whitelist is the same whichever pair the change lands on.
    let change = HostSettingsChange(bitrate: 12_000_000, captureScale: 1.5, directWireless: true)
    let (ok, refused) = DeviceSettings.accepted(change, virtualDisplayAvailable: true, virtualDesktopAvailable: true, fromRemote: true, paired: true)
    check(ok.bitrate == nil && ok.captureScale == nil && ok.directWireless == nil, "accepted: a hand-set bitrate, 1.5 and Direct Wireless from afar are refused")
    eq(refused.count, 3, "accepted: three refusals named")
    let (fine, none) = DeviceSettings.accepted(HostSettingsChange(bitrate: 150_000_000, captureScale: 1), virtualDisplayAvailable: false, virtualDesktopAvailable: false, fromRemote: true, paired: true)
    check(fine.bitrate == 150_000_000 && fine.captureScale == 1 && none.isEmpty, "accepted: every preset and both scales from afar")
}

do {
    // Send Audio is a device's to set too, as Quality is (Noah, 2026-10-27: docs/audio-plan.md, Q8 as
    // revised; the beta's hosts refused it): a device's change of it is applied on or off, at home and
    // away, with the rest of the same change and nothing refused; it lands on the one shared value from
    // either route (`applying`, `applyingAway`), never on a quality pair; the log names it both ways;
    // and a device sees it, whichever pair its connection controls.
    // At home from an unpaired session too (a door that lets any device in): only Direct Wireless is a
    // paired device's alone (below).
    for (remote, paired) in [(false, true), (false, false), (true, true)] {
        for on in [false, true] {
            let change = HostSettingsChange(token: 4, maxFPS: 60, prioritizeSpeed: true, sendAudio: on)
            let (ok, refused) = DeviceSettings.accepted(change, virtualDisplayAvailable: true, virtualDesktopAvailable: true, fromRemote: remote, paired: paired)
            check(ok.sendAudio == on && ok.maxFPS == 60 && ok.prioritizeSpeed == true,
                  "accepted: Send Audio \(on ? "on" : "off") from \(remote ? "afar" : paired ? "home" : "home, unpaired") applied, with the rest of the change")
            check(refused.isEmpty, "accepted: …and nothing refused (\(refused))")
            var from = standard
            from.sendAudio = !on
            let landed = remote ? from.applyingAway(ok) : from.applying(ok)
            check(landed.sendAudio == on && landed.bitrate == from.bitrate && landed.captureScale == from.captureScale
                  && landed.awayBitrate == from.awayBitrate && landed.awayCaptureScale == from.awayCaptureScale,
                  "\(remote ? "applyingAway" : "applying"): Send Audio \(on ? "on" : "off") lands on the shared value, neither quality pair")
        }
    }
    let (alone, none) = DeviceSettings.accepted(HostSettingsChange(token: 5, sendAudio: true), virtualDisplayAvailable: false, virtualDesktopAvailable: false, fromRemote: true, paired: true)
    check(alone == HostSettingsChange(sendAudio: true) && none.isEmpty, "accepted: a change of Send Audio alone is that change, without the token, from afar too")
    var on = standard
    on.sendAudio = true
    check(!standard.sendAudio, "standard: Send Audio off")
    eq(standard.changes(to: on), "send audio off → on", "changes: Send Audio's switch, as the log names it")
    eq(on.changes(to: standard), "send audio on → off", "changes: …and off again")
    check(standard.applying(HostSettingsChange(sendAudio: true)) == on && on.applyingAway(HostSettingsChange(sendAudio: false)) == standard,
          "a device's Send Audio alone moves nothing else, at home or away")
    check(on.streamSettings(away: true).sendAudio == true && on.streamSettings(away: false).sendAudio == true
          && standard.streamSettings(away: true).sendAudio == false && standard.streamSettings(away: false).sendAudio == false,
          "a device sees the Mac's Send Audio, at home and away")
}

// MARK: AwayPolicy

do {
    // Issue #326: a relay on this Mac (a userspace Tailscale or WireGuard node, an SSH tunnel, a proxy)
    // hands the remote door a device from this Mac's own address, wherever the device is: away, as a VPN.
    // Loopback itself never reaches the remote door's routes any more (OriginPolicy.atRemoteDoor names it
    // a relay); were it to, it would be at home, as before.
    for (origin, want) in [(OriginPolicy.Origin.vpn, true), (.internet, true), (.relay, true), (.lan, false), (.loopback, false), (.direct, false)] {
        eq(AwayPolicy.isAway(remoteDoor: true, origin: origin), want, "the remote door from \(origin) is away: \(want)")
        eq(AwayPolicy.isAway(remoteDoor: false, origin: origin), false, "the home door from \(origin) is at home")
    }
}

do {
    // Direct Wireless only from a paired session at home (2026-10-29, the security scan's finding 8):
    // its key on the Mac's trust list (`paired`), and never from away (`fromRemote`, the reason named
    // first). Refused on or off, named once, and the rest of the same change applied whoever sent it.
    let fromAfar = "direct wireless (not from a remote connection)", unpaired = "direct wireless (only a paired device)"
    for remote in [false, true] {
        for paired in [false, true] {
            for dw in [nil, true, false] as [Bool?] {
                let change = HostSettingsChange(token: 7, maxFPS: 60, bitrate: 25_000_000, captureScale: 1, prioritizeSpeed: true,
                                                virtualDisplay: false, directWireless: dw, sendAudio: true)
                let (ok, refused) = DeviceSettings.accepted(change, virtualDisplayAvailable: true, virtualDesktopAvailable: true, fromRemote: remote, paired: paired)
                let context = "\(remote ? "from afar" : "at home"), \(paired ? "paired" : "unpaired"), Direct Wireless \(dw.map { $0 ? "on" : "off" } ?? "absent")"
                let takes = dw != nil && !remote && paired
                eq(ok.directWireless, takes ? dw : nil, "accepted \(context): Direct Wireless \(takes ? "taken" : "not taken")")
                eq(refused, dw == nil || takes ? [] : [remote ? fromAfar : unpaired], "accepted \(context): what is refused")
                check(ok.maxFPS == 60 && ok.bitrate == 25_000_000 && ok.captureScale == 1 && ok.prioritizeSpeed == true
                      && ok.virtualDisplay == false && ok.sendAudio == true && ok.token == nil,
                      "accepted \(context): the rest of the change, whoever sent it")
            }
        }
    }
    // Whose session counts as paired: one with a key, the whole key, on the list now.
    let a = Data(repeating: 0xA1, count: 32), b = Data(repeating: 0xB2, count: 32)
    check(!DeviceSettings.paired(key: nil, trusted: [a, b]), "paired: the plain door (no key) never is")
    check(!DeviceSettings.paired(key: a, trusted: []), "paired: no trust list (a host without an identity), no key is")
    check(!DeviceSettings.paired(key: a, trusted: [b]), "paired: a key not on the list (an open door's unpaired device) is not")
    check(DeviceSettings.paired(key: a, trusted: [b, a]), "paired: a key on the list is")
    check(!DeviceSettings.paired(key: Data(a.prefix(31)), trusted: [a]) && !DeviceSettings.paired(key: a + Data([0]), trusted: [a]),
          "paired: the whole key, not a prefix of one, nor one with a byte more")
}

do {
    eq(AwayPolicy.wanted(devicesAway: [], current: true), true, "nobody connected: the flag stays on")
    eq(AwayPolicy.wanted(devicesAway: [], current: false), false, "nobody connected: the flag stays off")
    eq(AwayPolicy.wanted(devicesAway: [true], current: false), true, "one device, away: the away quality")
    eq(AwayPolicy.wanted(devicesAway: [false], current: true), false, "one device, at home: the home quality")
    eq(AwayPolicy.wanted(devicesAway: [true, true], current: false), true, "two away: the away quality")
    eq(AwayPolicy.wanted(devicesAway: [true, false], current: true), false, "one away, one at home: the home quality")
    eq(AwayPolicy.wanted(devicesAway: [false, true, true], current: true), false, "any at home brings the home quality")
}

do {
    var c = standard
    c.bitrate = 40_000_000
    eq(AwayPolicy.awayLine(c),
       "Away from home: every connected device is away; streaming at Low · Standard (4 Mbps per 60 fps, points). The home quality stays Pro · Retina.",
       "the away line")
    eq(AwayPolicy.homeLine(c, endpoint: "fe80::1c2d:3e4f:5a6b:7c8d%en0.51447"),
       "Home quality again: a device connected at home (fe80::1c2d:3e4f:5a6b:7c8d%en0.51447); streaming at Pro · Retina.",
       "the home line")
    c.awayBitrate = 25_000_000; c.awayCaptureScale = 2; c.bitrate = 12_000_000; c.captureScale = 1
    eq(AwayPolicy.awayLine(c),
       "Away from home: every connected device is away; streaming at High · Retina (25 Mbps per 60 fps, Retina). The home quality stays 12 Mbps · Standard.",
       "the away line at High · Retina, home at a hand-set 12 Mbps")
}

print(failures == 0 ? "away-quality: all passed" : "away-quality: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
