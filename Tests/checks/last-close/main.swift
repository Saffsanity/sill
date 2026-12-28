import Foundation

var ran = 0, failed = 0
func check(_ what: String, _ ok: Bool) { ran += 1; if !ok { failed += 1; print("FAILED \(what)") } }
func same<T: Equatable>(_ what: String, _ got: T, _ want: T) {
    ran += 1
    if got != want { failed += 1; print("FAILED \(what)\n   got  \(got)\n   want \(want)") }
}
typealias L = LastClose
let at: (Double) -> String = { "t\(Int($0))" }
func run(_ pid: Int32 = 7) -> L.Run { L.Run(app: "Sill 0.8.0 (3000)", system: "iOS 27.1", pid: pid, now: 100) }

// The network, as iOS says it.
same("Wi-Fi", L.Link.of(online: true, uses: [.wifi], available: [.wifi, .cellular]), .wifi)
same("Wi-Fi in use, cellular listed first", L.Link.of(online: true, uses: [.wifi], available: [.cellular, .wifi]), .wifi)
same("cellular", L.Link.of(online: true, uses: [.cellular], available: [.cellular]), .cellular)
same("Ethernet", L.Link.of(online: true, uses: [.wired], available: []), .ethernet)
same("a VPN over cellular", L.Link.of(online: true, uses: [.tunnel], available: [.tunnel, .cellular]), .cellular)
same("a VPN over Wi-Fi, with cellular beside it", L.Link.of(online: true, uses: [.tunnel], available: [.wifi, .cellular]), .wifi)
same("a VPN over nothing iOS names", L.Link.of(online: true, uses: [.tunnel], available: [.tunnel]), .other)
same("nothing", L.Link.of(online: true, uses: [], available: []), .other)
same("offline, whatever is listed", L.Link.of(online: false, uses: [.wifi], available: [.wifi]), .none)
same("its words", L.Net(link: .cellular, vpn: true, lowData: true).words, "on cellular data, with a VPN, in Low Data Mode")
same("its plain words", L.Net(link: .wifi).words, "on Wi-Fi")
same("no network's words", L.Net().words, "with no network")

// A run's own words, each change once.
var r = run()
check("a run begins in the background, with nothing", r.place == .background && r.session == nil && !r.closedByItself && !r.connected)
check("on the screen", r.moved(to: .front, now: 101) && r.closedByItself && r.at == 101)
check("on the screen, said again", !r.moved(to: .front, now: 102) && r.at == 101)
let cell = L.Net(link: .cellular, vpn: true)
check("the network", r.network(cell, now: 103) && r.at == 103)
check("the network, said again", !r.network(cell, now: 104) && r.at == 103)
check("a picture without a session", !r.picture(now: 104))
check("an end without a session", !r.ended("x", now: 104) && r.session == nil)
check("a dial", r.dials(true, now: 105) && r.dialing && r.at == 105)
check("a dial, said again", !r.dials(true, now: 106) && r.at == 105)
r.connected(.vpn, now: 107)
check("connected: the dial is over", !r.dialing && r.connected && r.at == 107 && r.session == L.Session(began: 107, way: .vpn))
check("the first picture", r.picture(now: 108) && r.session?.step == .picture && r.at == 108)
check("the next picture", !r.picture(now: 109) && r.at == 108)
check("its end", r.ended("posix(54)", now: 110) && !r.connected && r.session?.how == "posix(54)" && r.session?.ended == 110 && r.at == 110)
check("its first reason stands", !r.ended("its connection closed", now: 111) && r.session?.how == "posix(54)" && r.at == 110)
check("no picture after the end", { var x = run(); x.connected(.home, now: 1); _ = x.ended("a", now: 2); return !x.picture(now: 3) }())
r.connected(.internet, now: 112)
check("the next session is new", r.connected && r.session?.how == nil && r.session?.step == .connected)
check("a reason is one short line", { var x = run(); x.connected(.home, now: 1); _ = x.ended("a\nb" + String(repeating: "c", count: 200), now: 2)
    return x.session?.how?.contains("\n") == false && x.session!.how!.count <= 80 && x.session!.how!.hasPrefix("a b") }())
r.memoryWarning(leftMB: 90, now: 113); r.memoryWarning(leftMB: 40, now: 114); r.memoryWarning(leftMB: 70, now: 115); r.memoryWarning(leftMB: nil, now: 116)
check("memory warnings: how many, and the least left", r.warnings == 4 && r.leastMB == 40 && r.at == 116)

// Which ends count.
func ends(_ place: L.Place, quit: Bool = false, pid: Int32 = 7) -> L.Run { var x = run(pid); _ = x.moved(to: place, now: 200); x.quit = quit; return x }
check("on the screen", ends(.front).closedByItself)
check("on its way out", ends(.leaving).closedByItself)
check("in the background: iOS making room", !ends(.background).closedByItself)
check("the person closed it", !ends(.front, quit: true).closedByItself && !ends(.leaving, quit: true).closedByItself)
let old = L.Record(run: ends(.front, pid: 3))
same("kept: the run that closed by itself", L.kept(ends(.front), before: old), L.Record(run: ends(.front)))
same("kept: the one before, after a run that ended well", L.kept(ends(.background), before: old), old)
same("kept: the one before, with no run", L.kept(nil, before: old), old)
same("kept: nothing", L.kept(ends(.background), before: nil), nil)

// iOS's report.
func frame(_ name: String, _ at: Int, _ sub: [String: Any]? = nil) -> [String: Any] {
    var f: [String: Any] = ["binaryName": name, "offsetIntoBinaryTextSegment": at, "address": 99]
    if let sub { f["subFrames"] = [sub] }
    return f
}
let quiet: [String: Any] = ["threadAttributed": false, "callStackRootFrames": [frame("libsystem", 1)]]
let guilty: [String: Any] = ["threadAttributed": true, "callStackRootFrames": [frame("Sill", 10, frame("SwiftUI", 20, frame("UIKitCore", 30)))]]
func json(_ stacks: [[String: Any]]) -> Data { try! JSONSerialization.data(withJSONObject: ["callStackPerThread": true, "callStacks": stacks]) }
same("the calls of the thread that crashed", L.Crash.calls(json([quiet, guilty]), limit: 9), ["Sill +10", "SwiftUI +20", "UIKitCore +30"])
same("no more than asked", L.Crash.calls(json([quiet, guilty]), limit: 2), ["Sill +10", "SwiftUI +20"])
same("none marked: the first", L.Crash.calls(json([quiet]), limit: 9), ["libsystem +1"])
same("wrapped in its own name", L.Crash.calls(try! JSONSerialization.data(withJSONObject: ["callStackTree": ["callStacks": [guilty]]]), limit: 1), ["Sill +10"])
same("no stacks", L.Crash.calls(Data("[]".utf8), limit: 9) + L.Crash.calls(Data("x".utf8), limit: 9) + L.Crash.calls(json([]), limit: 9), [])
let crash = L.Crash(pid: 7, type: 6, code: 1, signal: 5, termination: "Namespace SIGNAL,\nCode 5", exception: nil, stacks: json([quiet, guilty]))
same("a trap", crash.words, "EXC_BREAKPOINT, SIGTRAP, code 1, “Namespace SIGNAL, Code 5”, in Sill +10, SwiftUI +20, UIKitCore +30")
same("an exception, and numbers with no name", L.Crash(pid: nil, type: 77, code: 0, signal: 99, termination: nil, exception: "NSRangeException: beyond", stacks: nil).words,
     "exception 77, signal 99, “NSRangeException: beyond”")
same("nothing known", L.Crash(pid: nil, type: nil, code: nil, signal: nil, termination: nil, exception: nil, stacks: nil).words, "no more is known")
check("long words are cut", L.Crash(pid: nil, type: nil, code: nil, signal: nil, termination: String(repeating: "a", count: 900),
                                    exception: String(repeating: "b", count: 900), stacks: nil).words.count <= 406)
same("the names", [1, 2, 3, 5, 6, 10, 11, 12].map { L.Crash(pid: nil, type: $0, code: nil, signal: nil, termination: nil, exception: nil, stacks: nil).words },
     ["EXC_BAD_ACCESS", "EXC_BAD_INSTRUCTION", "EXC_ARITHMETIC", "EXC_SOFTWARE", "EXC_BREAKPOINT", "EXC_CRASH", "EXC_RESOURCE", "EXC_GUARD"])
same("the signals", [4, 5, 6, 8, 9, 10, 11].map { L.Crash(pid: nil, type: nil, code: nil, signal: $0, termination: nil, exception: nil, stacks: nil).words },
     ["SIGILL", "SIGTRAP", "SIGABRT", "SIGFPE", "SIGKILL", "SIGBUS", "SIGSEGV"])

// Which run a report is about.
func with(_ c: L.Crash?, _ x: L.Run, told: Bool = false) -> L.Record { L.Record(run: x, crash: c, told: told) }
let other = L.Crash(pid: 8, type: 1, code: nil, signal: nil, termination: nil, exception: nil, stacks: nil)
let nameless = L.Crash(pid: nil, type: 1, code: nil, signal: nil, termination: nil, exception: nil, stacks: nil)
same("its own", L.reported(crash, kept: with(nil, ends(.front), told: true), last: ends(.front)), with(crash, ends(.front)))
same("one with no number", L.reported(nameless, kept: with(nil, ends(.front)), last: nil), with(nameless, ends(.front)))
same("a second one", L.reported(crash, kept: with(crash, ends(.front)), last: ends(.front)), nil)
same("another run's", L.reported(other, kept: with(nil, ends(.front)), last: ends(.front)), nil)
same("the last run's, that went in the background", L.reported(other, kept: with(crash, ends(.front)), last: ends(.background, pid: 8)),
     with(other, ends(.background, pid: 8)))
same("one with no number is not the last run's", L.reported(nameless, kept: nil, last: ends(.background)), nil)
same("nobody's", L.reported(other, kept: nil, last: nil), nil)

// The Mac's line.
check("told of one on the screen", L.tells(with(nil, ends(.front))))
check("told once", !L.tells(with(nil, ends(.front), told: true)) && !L.tells(with(crash, ends(.front), told: true)))
check("not told of one on its way out", !L.tells(with(nil, ends(.leaving))))
check("told of any that iOS reports", L.tells(with(crash, ends(.leaving))) && L.tells(with(crash, ends(.background))))
var away = ends(.front); _ = away.network(cell, now: 1); away.connected(.vpn, now: 2)
same("connected", L.note(with(crash, away)),
     "Sill closed by itself here last time (on cellular data, with a VPN, connected away, through a VPN). iOS: \(crash.words)")
var dial = ends(.front); _ = dial.network(L.Net(link: .cellular), now: 1); _ = dial.dials(true, now: 2)
same("connecting", L.note(with(nil, dial)), "Sill closed by itself here last time (on cellular data, connecting). iOS: no report")
_ = away.ended("x", now: 3)
same("neither", L.note(with(nil, away)), "Sill closed by itself here last time (on cellular data, with a VPN). iOS: no report")
check("what matters comes before the Mac's log cuts it, at 200", L.note(with(crash, { var x = away; x.connected(.internet, now: 4); return x }())).prefix(200).contains("SIGTRAP"))

// The words copied.
var full = run()
_ = full.moved(to: .front, now: 101); _ = full.network(cell, now: 102); full.connected(.vpn, now: 103); _ = full.picture(now: 104)
full.memoryWarning(leftMB: 40, now: 105)
same("connected, its picture up", L.story(with(crash, full), when: at),
     "Closed by itself after t105: Sill 0.8.0 (3000), iOS 27.1, on cellular data, with a VPN. Connected since t103, away, through a VPN, with its picture. "
     + "Too little memory, said 1 time, 40 MB left. iOS's report: \(crash.words).")
_ = full.moved(to: .leaving, now: 106); _ = full.ended("nothing came for 7 s", now: 107); full.memoryWarning(leftMB: nil, now: 108); _ = full.dials(true, now: 109)
same("connecting again, on its way out", L.story(with(nil, full), when: at),
     "Closed by itself after t109: Sill 0.8.0 (3000), iOS 27.1, on cellular data, with a VPN, on the screen but not in use. "
     + "The session before it (away, through a VPN, with its picture) ended: nothing came for 7 s. It was connecting to a Mac. "
     + "Too little memory, said 2 times, 40 MB left. iOS's report: none (it may have been closed in the app switcher, or the device turned off).")
var bare = ends(.background); bare.warnings = 1
same("no session, in the background", L.story(with(other, bare), when: at),
     "Closed by itself after t100: Sill 0.8.0 (3000), iOS 27.1, network not known, in the background. No session yet. Too little memory, said 1 time. iOS's report: EXC_BAD_ACCESS.")
var early = ends(.front); early.connected(.address, now: 201)
check("connected, no picture", L.story(with(nil, early), when: at).contains("Connected since t201, by address, no picture yet."))
check("nothing said of memory without a warning", !L.story(with(nil, early), when: at).contains("memory"))
same("the ways", [L.Way.home, .vpn, .internet, .address].map(\.words), ["at home", "away, through a VPN", "away, over the internet", "by address"])
same("copied: a run with nothing to tell", L.details(app: "Sill", device: "iPhone18,1, iOS 27.1", now: run(), kept: nil, exits: nil, when: at),
     "Sill\niPhone18,1, iOS 27.1\nNow: network not known\nNever closed by itself")
same("copied: everything", L.details(app: "Sill", device: "D", now: full, kept: with(nil, ends(.front)), exits: "1 for memory", when: at),
     "Sill\nD\nNow: on cellular data, with a VPN\nLast session, away, through a VPN, ended: nothing came for 7 s\n\(L.story(with(nil, ends(.front)), when: at))\niOS's count of the last day: 1 for memory")
var off = run(); _ = off.network(L.Net(), now: 1)
same("copied: no network, said by iOS", L.details(app: "Sill", device: "D", now: off, kept: nil, exits: nil, when: at), "Sill\nD\nNow: with no network\nNever closed by itself")
same("copied: before the first word of this run", L.details(app: "Sill", device: "D", now: nil, kept: nil, exits: nil, when: at), "Sill\nD\nNever closed by itself")
same("a session that runs is no last session", L.details(app: "Sill", device: "D", now: early, kept: nil, exits: nil, when: at), "Sill\nD\nNow: network not known\nNever closed by itself")
same("iOS's count", L.exits([("for a crash", 2), ("for memory", 0), ("for being stuck", 1)]), "2 for a crash, 1 for being stuck")
same("iOS's count, of nothing", L.exits([("for a crash", 0)]), nil)

// Kept on the device and read back.
let whole = with(crash, full, told: true)
same("read back", try? JSONDecoder().decode(L.Record.self, from: JSONEncoder().encode(whole)), whole)

// Random runs: what is said of one follows from what happened to it.
var rng = SystemRandomNumberGenerator(), bad = 0
for _ in 0..<20_000 {
    var x = run(), place = L.Place.background, live = false, quit = false
    for t in 0..<Int.random(in: 1...30, using: &rng) {
        let before = x, now = 101 + Double(t)
        var changed = true
        switch Int.random(in: 0..<7, using: &rng) {
        case 0: place = [.front, .leaving, .background].randomElement(using: &rng)!; changed = x.moved(to: place, now: now)
        case 1: x.connected([.home, .vpn].randomElement(using: &rng)!, now: now); live = true
        case 2: changed = x.picture(now: now)
        case 3: changed = x.ended("e\(t)", now: now); live = false
        case 4: changed = x.dials(Bool.random(using: &rng), now: now)
        case 5: x.memoryWarning(leftMB: Int.random(in: 0...99, using: &rng), now: now)
        default: changed = x.network(L.Net(link: [.wifi, .cellular].randomElement(using: &rng)!), now: now)
        }
        if changed != (x != before) || (changed && x.at != now) { bad += 1 }
    }
    if Int.random(in: 0..<4, using: &rng) == 0 { x.quit = true; quit = true }
    if x.connected != live || x.place != place || x.closedByItself != (!quit && place != .background) { bad += 1 }
    if (L.kept(x, before: nil) != nil) != x.closedByItself { bad += 1 }
}
same("20,000 random runs", bad, 0)

print(failed == 0 ? "ok: \(ran) checks" : "FAILED: \(failed) of \(ran)")
exit(failed == 0 ? 0 : 1)
