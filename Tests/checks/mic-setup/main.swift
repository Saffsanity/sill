// The mic-setup check: MicrophoneSetup (Sources/SillHost/MicrophoneSetup.swift): Sill Microphone's states from what
// is read, every word Sill for Mac says of it (the Settings section, its row in Settings › Permissions, the menu),
// and the scripts macOS's administrator prompt runs: their quoting (run through /bin/sh and osascript, which only
// echo), their order, and what they refuse.
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { failures += 1; print("FAIL \(what)") } }
typealias M = MicrophoneSetup
typealias C = MicrophoneSetup.Copy

// The actual route controller, with a fake Core Audio device list. Never write the test Mac's input.
do {
    var current: String? = "desk"
    var saved: String?
    var writes = [String]()
    var allow = true
    var delayed = false
    func driver() -> M.InputRoute {
        M.InputRoute(previous: saved, read: { current }, select: { expected, uid in
            guard allow, expected == current else { return false }
            writes.append(uid)
            if !delayed { current = uid }
            return true
        }, save: { saved = $0 })
    }
    let tap = UUID(), second = UUID()
    let route = driver()
    let sill = M.microphoneUID
    _ = route.update(nil, at: 0)
    check(writes.isEmpty, "idle does nothing")
    check(route.update(tap, at: 1) == true && current == sill && saved == "desk", "tap selects and saves")
    _ = route.update(second, at: 2)
    check(writes == [sill] && saved == "desk", "takeover preserves the first input")
    _ = route.update(nil, at: 3)
    check(current == "desk" && saved == nil && writes == [sill, "desk"], "stop restores")
    _ = route.update(tap, at: 4)
    current = "headset"
    check(route.update(tap, at: 5) == false && current == "headset", "manual override wins")
    _ = route.update(tap, at: 6)
    _ = route.update(nil, at: 7)
    check(current == "headset" && saved == nil && writes.count == 3, "no reclaim or restore over user choice")
    current = sill
    _ = route.update(tap, at: 8)
    _ = route.update(nil, at: 9)
    check(current == sill && saved == nil && writes.count == 3, "preexisting default stays put")
    current = "desk"; allow = false
    check(route.update(tap, at: 10) == false && saved == nil, "failed select is reported")
    allow = true
    _ = route.update(second, at: 11)
    allow = false
    _ = route.update(nil, at: 12)
    check(saved == "desk" && current == sill, "unplugged input kept for recovery")
    allow = true
    _ = driver().update(nil, at: 13)
    check(current == "desk" && saved == nil, "restart can recover the previous input")
    saved = "desk"; current = "new"
    _ = driver().update(nil, at: 14)
    check(current == "new" && saved == nil, "restart respects later choices")
    let asyncRoute = driver()
    delayed = true
    check(asyncRoute.update(tap, at: 15) == nil, "wait for readback")
    _ = asyncRoute.update(nil, at: 15.05)
    current = sill; delayed = false
    _ = asyncRoute.update(nil, at: 16)
    check(current == "new" && saved == nil, "undo late completion after quick off")
    delayed = true
    _ = asyncRoute.update(tap, at: 20)
    check(asyncRoute.update(tap, at: 21.1) == nil && saved == "new", "slow select retains original")
    current = sill
    check(asyncRoute.update(tap, at: 21.2) == true, "slow selection confirmed")
    _ = asyncRoute.update(nil, at: 22)
    check(asyncRoute.update(second, at: 22.05) == nil, "pending restore cannot confirm a rapid re-tap")
    current = "new"; delayed = false
    check(asyncRoute.update(second, at: 22.1) == true && current == sill, "re-tap applies after restore")
    _ = asyncRoute.update(nil, at: 23)
    check(current == "new" && saved == nil, "re-tap returns to the original")
    let slowOff = driver()
    delayed = true
    _ = slowOff.update(tap, at: 30)
    _ = slowOff.update(nil, at: 31.1)
    current = sill; delayed = false
    _ = slowOff.update(nil, at: 31.3)
    check(current == "new", "off still restores a select that completed past one second")
    let lost = driver()
    delayed = true
    _ = lost.update(tap, at: 32)
    _ = lost.update(nil, at: 37)
    delayed = false
    check(lost.update(second, at: 38) == true && current == sill, "fresh tap retries an unobserved selection")
    delayed = true
    _ = lost.update(nil, at: 39)
    delayed = false
    _ = lost.update(nil, at: 59)
    check(current == "new" && saved == nil, "retry a restore with no readback")
    let retry = driver()
    delayed = true
    _ = retry.update(tap, at: 35)
    _ = retry.update(nil, at: 36)
    allow = false
    check(retry.update(second, at: 37) == false && saved == "new", "failed retry retains original for late write")
    current = sill; delayed = false; allow = true
    _ = retry.update(nil, at: 38)
    check(current == "new" && saved == nil, "undo a late first write after a refused retry")
    let quit = driver()
    _ = quit.update(tap, at: 40)
    allow = false
    _ = quit.update(nil, at: 41)
    allow = true
    quit.finish(at: 41.1, wait: {})
    check(current == "new" && saved == nil, "quit bypasses a failed restore’s cooldown")
    let pendingQuit = driver()
    delayed = true
    _ = pendingQuit.update(tap, at: 50)
    pendingQuit.finish(at: 50.01) { current = sill; delayed = false }
    check(current == "new" && saved == nil, "quit drains selection and restores")
    let userWins = driver()
    _ = userWins.update(tap, at: 60)
    delayed = true
    _ = userWins.update(nil, at: 61)
    _ = userWins.update(second, at: 61.01)
    current = "manual"; delayed = false
    check(userWins.update(second, at: 62) == false && saved == nil && current == "manual",
          "a third device during delayed restore cancels the re-tap")
}

// States.
check(M.state(installed: nil, bundled: nil, feedFound: false) == .unavailable, "no plug-in anywhere: unavailable")
check(M.state(installed: nil, bundled: 1304, feedFound: false) == .missing, "inside Sill only: missing")
check(M.state(installed: nil, bundled: 1304, feedFound: true) == .missing, "removed but still loaded: missing")
check(M.state(installed: 1304, bundled: 1304, feedFound: false) == .notLoaded, "installed, no feed: not loaded")
check(M.state(installed: 1200, bundled: 1304, feedFound: true) == .old, "older than Sill's: old")
check(M.state(installed: 1304, bundled: 1304, feedFound: true) == .setUp, "the same: set up")
check(M.state(installed: 1400, bundled: 1304, feedFound: true) == .setUp, "newer: set up")
check(M.state(installed: 1304, bundled: nil, feedFound: true) == .setUp, "a bare binary with it installed: set up")
check(M.ready(.setUp) && M.ready(.old) && !M.ready(.notLoaded) && !M.ready(.missing) && !M.ready(.unavailable), "ready: loaded, any version")
check(M.buildNumber("1304") == 1304 && M.buildNumber(1304) == 1304, "a build number")
check(M.buildNumber("13a") == nil && M.buildNumber("") == nil && M.buildNumber("-3") == nil && M.buildNumber(-3) == nil
      && M.buildNumber("1234567890") == nil && M.buildNumber("１２") == nil && M.buildNumber(nil) == nil, "no other")

// Selecting the hidden output can itself post a configuration change. Resetting it on
// every notification made the Duo start seven recordings and hit the host's limit.
check(M.feedChange(feed: 7, output: 7, running: true) == .keep, "selecting the feed leaves a running engine alone")
check(M.feedChange(feed: 7, output: 7, running: false) == .resume, "restart the same stopped engine on its feed")
for running in [true, false] {
    check(M.feedChange(feed: 7, output: 8, running: running) == .reset, "never resume on another output")
    check(M.feedChange(feed: nil, output: 7, running: running) == .reset, "the feed disappeared")
    check(M.feedChange(feed: 7, output: nil, running: running) == .reset, "the output cannot be read")
    check(M.feedChange(feed: nil, output: nil, running: running) == .reset, "two missing devices never match")
}

var recovery = M.Recovery()
check(recovery.mayResume(at: 0) && recovery.mayResume(at: 0.1), "allow startup and a second configuration change")
check(!recovery.mayResume(at: 0.2), "bound repeated engine stops")
check(recovery.mayResume(at: 1.1), "a later route change can resume")
var periodic = M.Recovery()
let attempts = (0..<20).filter { periodic.mayResume(at: Double($0) * 1.01) }
check(attempts.count <= 6, "periodic configuration changes back off too")
check([0.0, 1, 5, 20, 80].map { recovery.retryDelay(at: $0) } == [1, 4, 15, 60, 1],
      "failed starts back off, then recover after a quiet minute")

// Words.
let all = M.State.allCases
check(all.count == 5, "five states")
check(C.line(.setUp) == nil && all.filter { $0 != .setUp }.allSatisfy { C.line($0) != nil }, "a line for each state but set up")
check((C.line(.missing) ?? "").contains("administrator’s password") && (C.line(.notLoaded) ?? "").contains("Restart"), "the lines say what is needed")
check(C.button(.missing) == C.install && C.button(.notLoaded) == C.restart && C.button(.old) == C.update
      && C.button(.setUp) == nil && C.button(.unavailable) == nil, "each state's button")
check(C.removable(.setUp) && C.removable(.old) && C.removable(.notLoaded) && !C.removable(.missing) && !C.removable(.unavailable),
      "Remove while installed")
check(C.rowShown(switchOn: true, .missing) && !C.rowShown(switchOn: false, .missing) && C.rowShown(switchOn: false, .setUp)
      && C.rowShown(switchOn: false, .notLoaded) && !C.rowShown(switchOn: true, .unavailable), "the row: switch on, or installed; never unavailable")
check(C.rowAllowed(.setUp) && C.rowAllowed(.old) && !C.rowAllowed(.notLoaded) && !C.rowAllowed(.missing), "Installed once loaded")
check(C.rowButton(.missing) == "Install…" && C.rowButton(.notLoaded) == "Restart Sound…" && C.rowButton(.old) == "Update…"
      && C.rowButton(.setUp) == "Open Sound Settings…", "the row's buttons")
check(C.inUse(device: "iPad") == "Sill Microphone hears iPad." && C.inUse(device: nil) == "Sill Microphone hears a device.", "the menu's line")
check(C.failed(.install, detail: nil) == "Sill Microphone wasn’t installed." && C.failed(.remove, detail: "x") == "Sill Microphone wasn’t removed. x"
      && C.failed(.restart, detail: String(repeating: "y", count: 500)).count == "This Mac’s sound wasn’t restarted. ".count + 200, "a failure, its detail cut")
var words = [C.switchTitle, C.footnote, C.install, C.update, C.restart, C.remove, C.rowTitle, C.rowExplanation, C.installed, C.openSound,
             C.installPrompt, C.removePrompt, C.restartPrompt, C.rowWord] + all.compactMap(C.line) + all.map(C.rowButton)
words += [C.failed(.install, detail: nil), C.failed(.remove, detail: nil), C.failed(.restart, detail: nil)]
check(words.allSatisfy { !$0.contains("'") && !$0.contains("\"") && !$0.contains("...") }, "typographic quotes and ellipses only")
check([C.install, C.update, C.restart, C.remove, C.openSound].allSatisfy { $0.hasSuffix("…") }, "each button that asks more ends in …")
check(C.switchTitle.contains("(beta)") && C.footnote.hasPrefix("Beta.") && C.footnote.contains("Nothing is recorded"), "a beta, and nothing recorded")

// Scripts.
func sh(_ script: String) -> String {
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh"); p.arguments = ["-c", script]
    let o = Pipe(); p.standardOutput = o; try! p.run(); p.waitUntilExit()
    return String(decoding: o.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
}
for s in ["plain", "with space", "it's", "'", "''", "a\"b", "$HOME", "`id`", "\\", "a;b", "*", "é ü"] {
    check(sh("printf %s " + M.quote(s)) == s, "quote round-trips \(s)")
}
for s in ["plain", "a\"b", "\\", "\\\"", "it's", "x\\ny"] {
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript"); p.arguments = ["-e", "return " + M.appleScriptString(s)]
    let o = Pipe(); p.standardOutput = o; try! p.run(); p.waitUntilExit()
    let got = String(decoding: o.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    check(got == s + "\n", "an AppleScript string round-trips \(s) (got \(got))")
}
check(M.validTeam("9B2KKVM937") && !M.validTeam("9b2kkvm937") && !M.validTeam("9B2KKVM93") && !M.validTeam("9B2KKVM9370")
      && !M.validTeam("9B2KKVM93\"") && !M.validTeam("9B2KKVM93 "), "a team ID: ten capitals and digits")
check(M.requirement(team: nil) == "identifier \"me.saffer.sill.microphone\"", "ad hoc: the identifier alone")
check(M.requirement(team: "9B2KKVM937") == "identifier \"me.saffer.sill.microphone\" and anchor apple generic and certificate leaf[subject.OU] = \"9B2KKVM937\"",
      "with a team: Apple's certificate for that team")
let app = "/Applications/Noah's Apps/Sill.app"
let install = M.script(.install, app: app, team: "9B2KKVM937") ?? ""
let parts = install.components(separatedBy: "; ")
func at(_ prefix: String) -> Int { parts.firstIndex { $0.hasPrefix(prefix) } ?? -1 }
check(parts.first == "set -eu", "install stops at the first failure")
check(parts.contains("/usr/bin/ditto " + M.quote(app + "/Contents/Library/Audio/Sill Microphone.driver") + " \"$tmp/Sill Microphone.driver\""),
      "it copies the plug-in from the running Sill.app, quoted")
check(parts.contains("/usr/bin/codesign --verify --strict -R=" + M.quote(M.requirement(team: "9B2KKVM937")) + " \"$tmp/Sill Microphone.driver\""),
      "and checks the copy's signature against Sill's team")
check(at("tmp=$(/usr/bin/mktemp -d /private/tmp/") >= 0 && at("trap ") > at("tmp="), "into a folder only root can change, removed at the end")
check(at("/usr/bin/ditto") < at("/usr/bin/codesign") && at("/usr/bin/codesign") < at("/bin/rm -rf")
      && at("/bin/rm -rf") < at("/bin/mv") && at("/bin/mv") < at("/usr/sbin/chown") && at("/usr/sbin/chown") < at("/usr/bin/killall")
      && at("/usr/bin/ditto") > 0, "copy, check, replace, own, then restart the sound, in that order")
check(parts.contains("/bin/mv \"$tmp/Sill Microphone.driver\" '/Library/Audio/Plug-Ins/HAL/Sill Microphone.driver'"), "into the HAL folder")
check(parts.contains("/usr/sbin/chown -R root:wheel '/Library/Audio/Plug-Ins/HAL/Sill Microphone.driver'"), "owned by root")
check(M.script(.install, app: app, team: nil)?.contains(M.quote(M.requirement(team: nil))) == true, "an ad hoc Sill checks the identifier")
check(M.script(.install, app: "Sill.app", team: nil) == nil && M.script(.install, app: "/Applications/Sill", team: nil) == nil
      && M.script(.install, app: "/Applications/Si\nll.app", team: nil) == nil && M.script(.install, app: app, team: "bad team") == nil,
      "no install from a relative path, a non-app, a line break, or a bad team")
check(M.script(.install, app: app + "/", team: nil)?.contains(M.quote(app + "/Contents/Library/Audio/Sill Microphone.driver")) == true, "a trailing slash dropped")
check(M.script(.remove, app: app, team: nil) == "set -eu; /bin/rm -rf '/Library/Audio/Plug-Ins/HAL/Sill Microphone.driver'; /usr/bin/killall coreaudiod || true",
      "remove: that bundle alone, then the sound")
check(M.script(.restart, app: "", team: nil) == "/usr/bin/killall coreaudiod", "restart: the sound alone")
check(M.appleScript("echo hi", prompt: "Sill is …") == "do shell script \"echo hi\" with prompt \"Sill is …\" with administrator privileges",
      "macOS's administrator prompt, with Sill's line")
// The install script parses as sh (sh -n reads it and runs nothing).
let n = Process(); n.executableURL = URL(fileURLWithPath: "/bin/sh"); n.arguments = ["-n", "-c", install]; try! n.run(); n.waitUntilExit()
check(n.terminationStatus == 0, "the install script parses")

print("mic-setup: \(failures == 0 ? "all passed" : "\(failures) failed")")
exit(failures == 0 ? 0 : 1)
