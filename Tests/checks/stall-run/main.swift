// StallRun (Sources/SillHost/StallRun.swift) on its own, and its wiring in Door.swift, StreamServer.swift,
// RemoteAccess.swift, TestHooks.swift and StatusText.swift read as text (issue #314: macOS's own network filter held
// every connection of a device's before Sill saw a byte; the log said it, the menu never did).
import Foundation

var failures = 0, passes = 0
func check(_ ok: Bool, _ what: String) { if ok { passes += 1; print("ok   \(what)") } else { failures += 1; print("FAIL \(what)") } }
typealias R = StallRun

// MARK: What counts

check(["lan", "direct"].allSatisfy { R.counts(origin: $0, fromThisMac: false) }, "another device's on this Mac's networks or peer-to-peer Wi-Fi counts")
check(["vpn", "internet", "loopback", "relay", ""].allSatisfy { !R.counts(origin: $0, fromThisMac: false) },
      "a VPN's (a path that died under the dial), the internet's (a scanner's open port), loopback's and a relay's on this Mac never do")
check(["lan", "direct", "vpn", "loopback", "internet"].allSatisfy { !R.counts(origin: $0, fromThisMac: true) }, "nor one from this Mac itself, by whichever address")

// MARK: The run

check(R.says == 3 && R.span == 600 && R.replaceEvery == 3600, "three in a row, ten minutes, an hour")
var r = R()
check(!r.said && r.count == 0, "a new door has no run")
check(r.stalled(from: "a", now: 0) == .nothing && r.stalled(from: "a", now: 5) == .nothing && !r.said, "one and two in a row say nothing")
check(r.stalled(from: "b", now: 10) == .say(replace: true) && r.said, "the third says it, and has the listener replaced")
check(r.from == ["a", "b"], "where they came from, each once, in order: \(r.from)")
r.replaced(now: 10)
check(r.stalled(from: "a", now: 15) == .nothing && r.stalled(from: "a", now: 20) == .nothing && r.stalled(from: "a", now: 25) == .noHelp, "three more after the listener was replaced: that did not help")
check((0..<20).allSatisfy { r.stalled(from: "a", now: 30 + Double($0) * 5) == .nothing } && r.said, "…said once, however many follow, and the menu keeps its line")
check(r.gotIn(now: 140) == .over(replacedAgo: 130) && !r.said && r.count == 0, "a device that gets in ends it, 130 s after the listener was replaced")
check(r.gotIn(now: 150) == .quiet, "the next one in says nothing")

r = R()
_ = r.stalled(from: "a", now: 0); _ = r.stalled(from: "a", now: 5)
check(r.gotIn(now: 6) == .quiet && r.count == 0, "a device that gets in after two ends the count without a word")
check(r.stalled(from: "a", now: 7) == .nothing && r.stalled(from: "a", now: 8) == .nothing && r.stalled(from: "a", now: 9) != .nothing, "…and three are needed again")
check(r.from == ["a"], "the sources are the run's own")

// Not replaced: the remote door, the CLI, a replacement already under way.
r = R()
for k in 0..<3 { _ = r.stalled(from: "a", now: Double(k)) }
check((3..<30).allSatisfy { r.stalled(from: "a", now: Double($0)) == .nothing }, "a run whose listener was not replaced never says it did not help")
check(r.gotIn(now: 30) == .over(replacedAgo: nil), "…and its end names no replacement")

// Once an hour at most.
r = R()
for k in 0..<3 { _ = r.stalled(from: "a", now: Double(k)) }
r.replaced(now: 2); _ = r.gotIn(now: 60)
var second: [R.Step] = []
for k in 0..<3 { second.append(r.stalled(from: "a", now: 100 + Double(k))) }
check(second.last == .say(replace: false), "a run within the hour is said, its listener left alone")
check(r.gotIn(now: 200) == .over(replacedAgo: nil), "…and ends without the earlier run's replacement")
second = []
for k in 0..<3 { second.append(r.stalled(from: "a", now: 3602 + Double(k))) }
check(second.last == .say(replace: true), "an hour after the last time it is replaced again")

// Over by itself.
r = R()
for k in 0..<3 { _ = r.stalled(from: "a", now: Double(k)) }
check(!r.isOver(now: 2 + R.span - 1) && r.isOver(now: 2 + R.span), "ten minutes without another: over")
check(r.gotIn(now: 700) == .quiet && r.count == 0, "a device that gets in later says nothing of it")
r = R()
check(!r.isOver(now: 1e9), "no run is ever over")
_ = r.stalled(from: "a", now: 0); _ = r.stalled(from: "a", now: 1)
check(r.stalled(from: "b", now: 700) == .nothing && r.count == 1 && r.from == ["b"], "one long after two others begins a run of its own")

// A model: when the menu's line is up, minute by minute.
/// A device's tries, each stalling (or not, from `works` on), one every `every` s for `minutes`: the first time it is
/// said, and how many times the listener was replaced.
func tries(every: Double, minutes: Double, works: Double = .infinity) -> (said: Double?, replaced: Int, endsSaid: Int, still: Bool) {
    var r = R(), said: Double?, replaced = 0, ends = 0, t = 0.0
    while t < minutes * 60 {
        if t >= works { if case .over = r.gotIn(now: t) { ends += 1 } } else if case .say(let replace) = r.stalled(from: "phone", now: t) {
            if said == nil { said = t }
            if replace { replaced += 1; r.replaced(now: t) }
        }
        t += every
    }
    return (said, replaced, ends, r.said)
}
let phone = tries(every: 6, minutes: 60)
check(phone.said == 12 && phone.replaced == 1 && phone.still, "a phone that retries every 6 s for an hour: said after 12 s, once, the listener replaced once")
let slow = tries(every: 900, minutes: 600)
check(slow.said == nil && slow.replaced == 0, "one try every quarter of an hour, all day, says nothing (a monitor that holds the port open)")
let healed = tries(every: 6, minutes: 10, works: 60)
check(healed.said == 12 && healed.endsSaid == 1 && !healed.still, "devices get in again after a minute: the line goes, said once")

// MARK: The words

let line = R.sayLine(door: "Home door", count: 3, from: "192.168.1.30 on en0", replacing: true)
check(line == "Home door: 3 connections in a row never finished their TLS handshake, from 192.168.1.30 on en0, and none has got in since the first. "
      + "A firewall or a network filter on this Mac may be holding them. Replacing the listener once, on its own port.", "the log's line: \(line)")
check(!R.sayLine(door: "Remote access", count: 3, from: "a", replacing: false).contains("listener"), "without a replacement it names none")
check(R.noHelpLine(door: "Home door") == "Home door: 3 more connections never finished after the listener was replaced, so that didn’t help.", "the line when it did not help")
check(R.overLine(door: "Home door", replacedAgo: 13.6) == "Home door: a device got in again, 14 s after the listener was replaced, so that may have helped.", "the line when a device got in after it")
check(R.overLine(door: "Remote access", replacedAgo: nil) == "Remote access: a device got in again.", "…and without a replacement")
check(R.title == "Devices Can’t Finish Connecting", "the menu's title")
check(R.subtitle(firewallOff: false) == "The macOS firewall or a network filter on this Mac may be holding them.", "the menu's line names the firewall and a filter")
check(R.subtitle(firewallOff: true) == "A network filter or security app on this Mac may be holding them." , "…and not the firewall while it is off")
// A menu item's subtitle does not wrap: no wider than the widest there is ("Streaming with the software encoder, …").
check([true, false].allSatisfy { R.subtitle(firewallOff: $0).count <= 80 }, "one line each")
check(URL(string: R.settings)?.scheme == "x-apple.systempreferences", "the page a click opens is System Settings'")

// MARK: The wiring, read as text

let root = ProcessInfo.processInfo.environment["SILL_CHECK_ROOT"] ?? "."
func source(_ path: String) -> String {
    // A mutant's folder holds the one file it changes; the rest are the repository's.
    for base in [root, "."] { if let t = try? String(contentsOfFile: "\(base)/\(path)", encoding: .utf8) { return t } }
    print("FAIL cannot read \(path)"); exit(1)
}
let door = source("Sources/SillHost/Door.swift"), server = source("Sources/SillHost/StreamServer.swift")
let access = source("Sources/SillHost/RemoteAccess.swift"), hooks = source("Sources/SillHost/TestHooks.swift")
let status = source("Sources/SillMenuBar/StatusText.swift")
/// The text of the function that starts with `head`, to the next line that ends one.
func body(_ text: String, _ head: String) -> String {
    guard let r = text.range(of: head) else { return "" }
    let rest = text[r.lowerBound...]
    return String(rest[..<(rest.range(of: "\n    }\n")?.upperBound ?? rest.endIndex)])
}
func ordered(_ text: String, _ parts: String...) -> Bool {
    var from = text.startIndex
    for p in parts {
        guard let r = text.range(of: p, range: from..<text.endIndex) else { return false }
        from = r.upperBound
    }
    return true
}
let ended = body(door, "    private func endedBeforeAdmission(")
check(ordered(ended, "case .refused(let word)?:", "gotIn(p)", "case .olderSill?:", "gotIn(p)"), "door: a handshake it judged ends a run: something came through")
check(ordered(ended, "if !refused, !older, !p.dropped", "!w.ready", "failedHere: error.map(Self.failedHere) ?? false",
              "let reached = DoorPolicy.reached(TLSGroupObserver.reach(of: p.connection, dialed: false))", "stalls.count(DoorPolicy.stallCount(end, reached: reached, from: from(p)))", "stalled(p)"),
      "door: each that never finished is counted with where it came from, and in the run")
check(ordered(body(door, "    private func stateChanged("), "case .ready:", "gotIn(p)", "readyArrived(id, c)"), "door: a finished handshake ends a run, whatever its key was good for")
let one = body(door, "    private func stalled(_ p: Pending) {")
check(ordered(one, "guard isADevices(p), server?.servesDevice(remote: kind == .remote) != true else { return }", "stallRun.stalled(from: from(p), now: now)"),
      "door: only a device's, and none while a device is connected through this door")
check(ordered(one, "case .say(let replace):", "replace && kind == .home && server?.replaceStalledListener() == true", "stallRun.replaced(now: now)", "StallRun.sayLine(", "onStalls?(true)"),
      "door: the home door alone replaces its listener, and the menu is told")
check(ordered(one, "deadline: .now() + StallRun.span + 1", "stallRun.isOver(now: Self.clock())", "stallRun.forget()", "onStalls?(false)"), "door: the menu's line goes once nobody has tried for ten minutes")
check(ordered(body(door, "    private func gotIn(_ p: Pending) {"), "isADevices(p)", "case .over(let ago) = stallRun.gotIn(now:", "onStalls?(false)"), "door: a device that got in takes the menu's line down")
check(ordered(body(door, "    private func isADevices("), "if testHost, Self.testStalls { return true }", "DoorPolicy.isFromThisMac(", "StallRun.counts(origin:"), "door: whose it is, this Mac's own addresses read afresh; the test hook on a test host alone")
let replace = body(server, "    func replaceStalledListener() -> Bool {")
check(ordered(replace, "guard onListenerFailed != nil || (testHost && Door.testStalls), started, swap == .idle, retryItem == nil else { return false }", "beginSwap(retry: true)"),
      "server: the replacement is the listener's own, never the CLI's, and never beside another")
check(ordered(body(server, "    func servesDevice(remote: Bool) -> Bool {"), "$0.route.isRemote == remote", "StallRun.counts(origin: $0.route.origin.rawValue, fromThisMac: false)"),
      "server: a client on this Mac, or one through a VPN, says nothing of the others")
check(ordered(access, "door.onStalls = {", "self?.stallsChanged(.remote, on)", "home.onStalls = {", "self?.stallsChanged(.home, on)"), "both doors tell the menu")
check(ordered(access, "stalling.insert(door)", "stalling.remove(door)", "publish()") && access.contains("remote.connectionsStall = !stalling.isEmpty"), "the menu's line lasts while either door has a run")
check(hooks.contains("\"SILL_TEST_STALLS\""), "SILL_TEST_STALLS is among the hooks a real host says it ignores")
check(ordered(status, "let firewallBlocks =", "let stalls = !homeDoorClosed && firewallBlocks == nil && s.remote?.connectionsStall == true",
              "StallRun.title, subtitle: StallRun.subtitle(firewallOff: s.firewall == .off)", "StallRun.settings"), "the menu shows it only where no line above says why nobody can connect")
check(ordered(status, "glyph: StatusGlyph.State", "|| firewallBlocks != nil || stalls", "glyph = .attention"), "the menu bar's icon asks for the person")

print(failures == 0 ? "ALL PASS (\(passes))" : "\(failures) FAILED of \(passes + failures)")
exit(failures == 0 ? 0 : 1)
