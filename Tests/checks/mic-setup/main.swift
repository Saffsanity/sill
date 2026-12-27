// The mic-setup check: MicrophoneSetup (Sources/SillHost/MicrophoneSetup.swift): Sill Microphone's states from what
// is read, every word Sill for Mac says of it (the Settings section, its row in Settings › Permissions, the menu),
// and the scripts macOS's administrator prompt runs: their quoting (run through /bin/sh and osascript, which only
// echo), their order, and what they refuse.
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { failures += 1; print("FAIL \(what)") } }
typealias M = MicrophoneSetup
typealias C = MicrophoneSetup.Copy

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
// 2026-12-22: what a person hears of a refusal, and of a sound that keeps stopping.
check(C.refused(device: "iPhone") == "iPhone’s microphone kept starting over. Sill takes it again within a minute."
      && C.refused(device: nil) == "A device’s microphone kept starting over. Sill takes it again within a minute.", "the menu's line while one is refused")
check(C.restless == "This Mac’s sound keeps stopping Sill Microphone. Sill tries again by itself; if it stays silent, restart the Mac.", "Settings' line while its sound keeps stopping")
check(C.failed(.install, detail: nil) == "Sill Microphone wasn’t installed." && C.failed(.remove, detail: "x") == "Sill Microphone wasn’t removed. x"
      && C.failed(.restart, detail: String(repeating: "y", count: 500)).count == "This Mac’s sound wasn’t restarted. ".count + 200, "a failure, its detail cut")
var words = [C.switchTitle, C.footnote, C.install, C.update, C.restart, C.remove, C.rowTitle, C.rowExplanation, C.installed, C.openSound,
             C.installPrompt, C.removePrompt, C.restartPrompt, C.rowWord, C.restless, C.refused(device: nil)] + all.compactMap(C.line) + all.map(C.rowButton)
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
check(at("/usr/bin/ditto") > at("tmp=") && at("/usr/sbin/chown") > at("/usr/bin/ditto") && at("/bin/chmod -R -N") > at("/usr/sbin/chown")
      && at("/bin/chmod -R u=rwX,go=rX") > at("/bin/chmod -R -N") && at("/usr/bin/xattr -crs") > at("/usr/sbin/chown")
      && at("/usr/bin/codesign") > at("/bin/chmod -R u=rwX,go=rX") && at("/usr/bin/codesign") > at("/usr/bin/xattr")
      && at("/bin/rm -rf") > at("/usr/bin/codesign") && at("/bin/mv") > at("/bin/rm -rf") && at("/usr/bin/killall") > at("/bin/mv"),
      "copy, make it root's and nobody else's to write, check, replace, then restart the sound, in that order")
check(parts.contains("/bin/mv \"$tmp/Sill Microphone.driver\" '/Library/Audio/Plug-Ins/HAL/Sill Microphone.driver'"), "into the HAL folder")
check(parts.contains("/usr/sbin/chown -R root:wheel \"$tmp/Sill Microphone.driver\"") && parts.filter { $0.contains("chown") }.count == 1,
      "the copy is root's before it is checked, not once it is in place")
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

// The copy's steps as they are, on a plug-in of the check's own in a Sill.app that another program has opened up: every
// file for anyone to write, an access list that says so too, a set-user-ID program, a quarantine and another attribute,
// and a link to a file outside it, which none of the steps may touch.
// Everything but the ownership (root's alone to give) is run for real; the signature is ad hoc.
do {
    let home = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("sill-mic-setup-\(getpid())")
    let driver = home.appendingPathComponent("Sill.app/" + "Contents/Library/Audio/Sill Microphone.driver").path
    defer { try? FileManager.default.removeItem(at: home) }
    let make = """
    set -e; mkdir -p \(M.quote(driver))/Contents/MacOS \(M.quote(driver))/Contents/Resources; cd \(M.quote(driver))/Contents
    cp /usr/bin/true "MacOS/Sill Microphone"; echo hello > Resources/note.txt
    /usr/bin/plutil -create xml1 Info.plist; /usr/bin/plutil -insert CFBundleIdentifier -string me.saffer.sill.microphone Info.plist
    /usr/bin/plutil -insert CFBundleExecutable -string "Sill Microphone" Info.plist
    /usr/bin/codesign -f -s - \(M.quote(driver)) 2>/dev/null
    chmod -R 0777 \(M.quote(driver)); chmod 4777 "MacOS/Sill Microphone"; chmod -R +a "everyone allow write,delete,append" \(M.quote(driver))
    xattr -w com.apple.quarantine "0081;00000000;Check;" Resources/note.txt; xattr -w sill.check x Resources/note.txt
    echo outside > \(M.quote(home.path))/outside; chmod 0600 \(M.quote(home.path))/outside; xattr -w sill.check x \(M.quote(home.path))/outside; echo made
    """
    check(sh(make).hasSuffix("made\n"), "a plug-in opened up to everyone")
    let whole = M.script(.install, app: home.appendingPathComponent("Sill.app").path, team: nil) ?? ""
    var steps = whole.components(separatedBy: "; ")
    steps = Array(steps[..<(steps.firstIndex { $0.hasPrefix("/bin/mkdir") } ?? 0)]).filter { !$0.hasPrefix("trap ") && !$0.hasPrefix("/usr/sbin/chown") }
    let copying = steps.joined(separator: "; ").replacingOccurrences(of: "/private/tmp/sill-microphone.", with: home.path + "/copy.")
    check(copying.contains(home.path + "/copy.XXXXXX") && steps.count >= 7, "the copy's own steps (\(steps.count))")
    let copy = sh(copying + "; printf %s \"$tmp\"")
    check(copy.hasPrefix(home.path + "/copy."), "they run, and the copy meets the signature it is checked against (\(copy))")
    let there = M.quote(copy + "/Sill Microphone.driver")
    let modes = sh("/usr/bin/find \(there) -exec /usr/bin/stat -f '%Sp %N' {} \\;").split(separator: "\n").map { String($0.prefix(10)) }
    check(modes.count >= 8 && Set(modes) == ["drwxr-xr-x", "-rwxr-xr-x", "-rw-r--r--"] || Set(modes) == ["drwxr-xr-x", "-rwxr-xr-x"],
          "nothing in it is for anyone else to write, and no program runs as another (\(Set(modes)))")
    check(!sh("/bin/ls -leR \(there)").contains("everyone"), "no access list came along")
    // macOS itself marks what a program writes (com.apple.provenance), and lets nobody take that off.
    let left = Set(sh("/usr/bin/xattr -r \(there)").split(separator: "\n").compactMap { $0.components(separatedBy: ": ").last }).subtracting(["com.apple.provenance"])
    check(left.isEmpty, "no quarantine, nor any other attribute (\(left))")
    check(sh("/usr/bin/codesign --verify --strict \(there) 2>&1; printf %s $?") == "0", "its signature still holds")
    // The same steps over a copy that holds a link out of itself: the file it names stays as it was.
    let after = steps.drop { !$0.hasPrefix("/bin/chmod") }.filter { !$0.hasPrefix("/usr/bin/codesign") }.joined(separator: "; ")
    _ = sh("tmp=\(M.quote(copy)); /bin/ln -s \(M.quote(home.path))/outside \(there)/Contents/Resources/link; " + after)
    check(sh("/usr/bin/stat -f %Sp \(M.quote(home.path))/outside") == "-rw-------\n" && sh("/usr/bin/xattr \(M.quote(home.path))/outside").contains("sill.check"),
          "a link in it leads none of the steps to another file")
}

print("mic-setup: \(failures == 0 ? "all passed" : "\(failures) failed")")
exit(failures == 0 ? 0 : 1)
