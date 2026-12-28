// FilterSigns (Sources/SillHost/FilterSigns.swift) on its own, and FilterLog.swift and Door.swift read as text (issue #314:
// on the reporters' Macs macOS's network filter failed inside Sill before the firewall was asked, and only macOS's own
// log said so).
import Foundation

var failures = 0, passes = 0
func check(_ ok: Bool, _ what: String) { if ok { passes += 1; print("ok   \(what)") } else { failures += 1; print("FAIL \(what)") } }
typealias F = FilterSigns

// MARK: Which lines tell a failure (the three the reporters of #314 found with `log show`, as macOS wrote them)

let unasked = "Got an error on the XPC connection when sending a new flow message: Connection interrupted"
let unanswered = "Received invalid reply from , dropping"
let noKey = "Filter failed to retrieve client crypto key"
check(F.sign(unasked) == .unasked && F.sign(unanswered) == .unanswered && F.sign(noKey) == .noKey, "each of the three lines is its own failure")
check(F.sign(unasked.uppercased()) == .unasked && F.sign("  " + noKey.lowercased() + " (5)") == .noKey, "in any case, with anything around them")
check(["", "Socket is not connected", "Filter extension exit timer expired for (null) - notify that extension failed",
       "Handle flow with processPID: 512", "KNOWN APP FLOW: return known verdict: 1", "sending a flow message", "invalid", "crypto key"]
        .allSatisfy { F.sign($0) == nil }, "no other line of the filter's is one: a flow handled, a verdict, half of the words")
check(F.subsystem == "com.apple.networkextension", "the subsystem the filter's client logs under")

/// One line of macOS's log, as the predicate asks it.
final class Entry: NSObject {
    @objc let subsystem: String, composedMessage: String
    init(_ message: String, of subsystem: String = "com.apple.networkextension") { self.subsystem = subsystem; composedMessage = message }
}
check([unasked, unanswered, noKey, unasked.uppercased(), "  " + noKey.lowercased() + " (5)"].allSatisfy { F.lines.evaluate(with: Entry($0)) }, "each of the three is asked of macOS's log")
check(["", "Socket is not connected", "Handle flow with processPID: 512", "KNOWN APP FLOW: return known verdict: 1", "crypto key"].allSatisfy { !F.lines.evaluate(with: Entry($0)) }
      && !F.lines.evaluate(with: Entry(unasked, of: "com.apple.network")), "no other line of the filter's is, and none of another subsystem")

// MARK: Counted

check(F.count([]) == [:], "nothing read: nothing counted")
check(F.count([unasked, "Handle flow", unasked, noKey, unasked, unasked]) == [.unasked: 4, .noKey: 1], "each failure by itself, the other lines not at all")
check(F.count([unanswered, unanswered]) == [.unanswered: 2] && F.count(["x", "y"]) == [:], "one kind alone, and none")

// MARK: Sill.log's line

check(F.line(door: "Home door", .read([.unasked: 4, .noKey: 2]), minutes: 10)
        == "Home door: macOS’s own log has its network filter failing inside Sill in the last 10 minutes: it could not ask about a new connection 4 times, it had no key for the filter 2 times. Each can hold a connection before the firewall is asked about Sill (issue 314).",
      "failures found: how often each, in one order, and what it means")
check(F.line(door: "Remote access", .read([.noKey: 1, .unanswered: 3, .unasked: 1]), minutes: 10)
        == "Remote access: macOS’s own log has its network filter failing inside Sill in the last 10 minutes: it could not ask about a new connection once, the answer it got was none 3 times, it had no key for the filter once. Each can hold a connection before the firewall is asked about Sill (issue 314).",
      "all three, once said as once, for the door that had the run")
check(F.line(door: "Home door", .read([:]), minutes: 10)
        == "Home door: macOS’s own log has no failure of its network filter inside Sill in the last 10 minutes, of the three kinds known from issue 314.",
      "none found: said, and no more than that")
check(F.line(door: "Home door", .read([.unasked: 0]), minutes: 10) == F.line(door: "Home door", .read([:]), minutes: 10), "a count of none is none")
check(F.line(door: "Home door", .unreadable, minutes: 10)
        == "Home door: macOS’s own log could not be read, so whether its network filter fails inside Sill is not known.",
      "the log not handed over: said too, and nothing claimed")
check(F.line(door: "Home door", .read([.unasked: 1]), minutes: 5).contains("in the last 5 minutes") && F.line(door: "Home door", .read([:]), minutes: 5).contains("in the last 5 minutes"),
      "the time is the one it was read for, with failures and with none")
// The loopback gate (Scripts/door-check/live.py) tells the run's own lines from this one by their words.
for reading in [F.Reading.read([.unasked: 1]), .read([:]), .unreadable] {
    let l = F.line(door: "Home door", reading, minutes: 10)
    check(!l.contains("never finished") && !l.contains("in a row") && !l.contains("got in again") && l.hasPrefix("Home door: macOS’s own log "),
          "the line begins as no other of the door's does, with none of the run's own words: \(l.prefix(60))…")
}

// MARK: The reading and the door, read as text

let root = ProcessInfo.processInfo.environment["SILL_CHECK_ROOT"] ?? FileManager.default.currentDirectoryPath
func text(_ path: String) -> String {
    for r in [root, FileManager.default.currentDirectoryPath] { if let t = try? String(contentsOfFile: r + "/" + path, encoding: .utf8) { return t } }
    print("FAIL cannot read \(path)"); exit(1)
}
let log = text("Sources/SillHost/FilterLog.swift"), door = text("Sources/SillHost/Door.swift")
check(log.contains("try OSLogStore(scope: .currentProcessIdentifier)") && !log.contains(".system") && !log.contains("OSLogStore.local"),
      "the log is read for this process alone: no other's, and no permission asked")
check(log.contains("matching: FilterSigns.lines)"), "macOS is asked for the failures' lines alone, so that the filter's other lines cannot use up the most that is read")
check(log.contains("at: store.position(date: since),") && log.contains("for case let entry as OSLogEntryLog in entries where entry.date >= since {"),
      "from the time asked, by each line's own date too")
check(log.contains("if messages.count >= most { break }") && log.contains("static let most = 5_000"), "a log that floods is not read to its end")
check(log.contains("then(.read(FilterSigns.count(messages)))") && !log.contains("print("), "counts leave it, never a line of macOS's log")
check(log.contains("} catch {\n                then(.unreadable)"), "a log that cannot be read is said so")
check(log.contains("queue.async {") && log.contains("DispatchQueue(label: \"sill.filter-log\", qos: .utility)"), "on a queue of its own, not the door's")
let say = door.components(separatedBy: "        case .say(let replace):").dropFirst().first.map { String($0.prefix(900)) } ?? ""
check(say.contains("FilterLog.read(last: StallRun.span) { print(FilterSigns.line(door: door, $0, minutes: Int(StallRun.span / 60))) }"),
      "the door asks when a run is said, for the run's own ten minutes, and prints the line with its name")
check(door.components(separatedBy: "FilterLog.read(").count == 2, "once a run: nowhere else")
if let at = say.range(of: "print(StallRun.sayLine("), let ask = say.range(of: "FilterLog.read(") {
    check(at.lowerBound < ask.lowerBound, "after the line that says the run")
} else { check(false, "after the line that says the run") }

print(failures == 0 ? "ALL PASS (\(passes))" : "\(failures) FAILED of \(passes + failures)")
exit(failures == 0 ? 0 : 1)
