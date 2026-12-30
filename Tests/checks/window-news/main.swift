// WindowNews (Sources/SillHost/WindowNews.swift): what a device's click or key did to a window reaches the devices sooner than
// the catalog's 2 s clock. Tests/checks/window-news/run.sh compiles it. All time here is made up.
import CoreGraphics
import Foundation

var passed = 0, failed = 0
func check(_ ok: Bool, _ what: String) {
    if ok { passed += 1 } else { failed += 1 }
    print("\(ok ? "ok  " : "FAIL") \(what)")
}
typealias Seen = WindowNews.Seen
func w(_ id: UInt32, _ x: CGFloat = 0, _ width: CGFloat = 800) -> Seen { Seen(id: id, frame: CGRect(x: x, y: 40, width: width, height: 600)) }

// MARK: The rule

var n = WindowNews()
check(!n.watches(now: 0), "nobody has touched anything: nothing is watched")
check(n.expects(for: 6, now: 10) && n.watches(now: 10) && n.watches(now: 15.9) && !n.watches(now: 16), "a click: six seconds from then")
check(!n.expects(for: 6, now: 12) && n.watches(now: 17.9), "...another in them: six from that one, already awake")
_ = n.expects(for: 20, now: 13); _ = n.expects(for: 6, now: 14)
check(n.watches(now: 32.9) && !n.watches(now: 33), "an app opened: twenty, which a click after it does not shorten")
check(n.expects(for: 6, now: 40), "...and over, a click begins again")

func after(_ looked: Set<Seen>?, _ reads: [Set<Seen>?], watched: UInt32? = 1, held: Bool = false) -> [Bool] {
    var n = WindowNews()
    n.looks(looked)
    return reads.map { n.reads($0, watched: watched, held: held) }
}
check(after([w(1)], [[w(1)], [w(1)]]) == [false, false], "nothing changed: no look")
check(after([w(1)], [[w(1), w(2)], [w(1), w(2)]]) == [false, true], "a new window: once it has stood still for a reading")
check(after([w(1), w(2)], [[w(2)], [w(2)]]) == [false, true], "the streamed one closed: the same")
check(after([w(1)], [[w(3)], [w(3)]]) == [false, true], "another tab, a window of its own: the same")
check(after([w(1)], [[w(1, 0, 700)], [w(1, 0, 600)], [w(1, 0, 500)], [w(1, 0, 500)]]) == [false, false, false, true], "one being resized: not before it rests")
check(after([w(1)], [[w(1), w(2)], [w(1)], [w(1)]]) == [false, false, false], "one that came and went: no look")
check(after([w(1)], [[w(1), w(2)], [w(1), w(2)]], held: true) == [false, false], "a button is held: not before it is let go")
check(after([w(2)], [[w(3)], [w(3)]]) == [false, false], "the streamed one was gone at the last look: the next ones are the clock's, as full screen counts them")
check(after([w(2)], [[w(3)], [w(3)]], watched: nil) == [false, true], "the Desktop streams: any change")
check(after(nil, [[w(3)], [w(3)]]) == [false, false] && after([w(1)], [nil, nil]) == [false, false], "the window server does not say: the clock alone")

// MARK: The catalog's loop, in made-up time

var seed: UInt64 = 20261230
func random(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
struct Run { var noticed: [Double] = [], looks = 0, reads = 0 }
/// One device's `uses` (clicks and keys) and the windows as they are from each time on, over `end` seconds; a look takes 50 ms.
func run(uses: [Double], windows: [(at: Double, now: Set<Seen>)], end: Double, rule: Bool) -> Run {
    func now(_ t: Double) -> Set<Seen> { windows.last { $0.at <= t }!.now }
    var news = WindowNews(), out = Run(), t = 0.0, told = 0, use = 0
    func used(by t: Double) { while use < uses.count, uses[use] <= t { _ = news.expects(for: WindowNews.afterUse, now: uses[use]); use += 1 } }
    while t < end {
        used(by: t)
        if rule { news.looks(now(t)); out.reads += 1 }
        out.looks += 1
        let seen = t
        t += 0.05
        while told + 1 < windows.count, windows[told + 1].at <= seen { told += 1; out.noticed.append(t - windows[told].at) }
        let over = t + 2
        while t < over {
            used(by: t)
            if rule, news.watches(now: t) {
                t = min(over, t + WindowNews.every); out.reads += 1
                if news.reads(now(t), watched: 1, held: false) { break }
            } else {
                t = rule && use < uses.count ? min(over, uses[use]) : over      // a use wakes it
            }
        }
    }
    return out
}
var with: [Double] = [], without: [Double] = [], looks = 0, looksBefore = 0, most = 0.0
for _ in 0..<20_000 {
    // A click or a key at a random time, and what it does 20 to 400 ms on: a window more, one less, another size.
    let use = 3 + Double(random(4000)) / 1000, does = use + 0.02 + Double(random(380)) / 1000
    let change: Set<Seen> = [[w(1), w(2), w(3)], [w(1)], [w(1, 0, 500), w(2)]][random(3)]
    let windows: [(at: Double, now: Set<Seen>)] = [(0, [w(1), w(2)]), (does, change)]
    let a = run(uses: [use], windows: windows, end: 30, rule: true), b = run(uses: [use], windows: windows, end: 30, rule: false)
    with += a.noticed; without += b.noticed; most = max(most, a.noticed.max() ?? 99)
    looks += a.looks; looksBefore += b.looks
}
func mean(_ a: [Double]) -> Double { a.reduce(0, +) / Double(max(1, a.count)) }
check(with.count == 20_000 && without.count == 20_000, "20,000 changes a click made, each noticed")
check(mean(with) < 0.5 && most < 0.65, String(format: "...after %.2f s on the average and %.2f s at most", mean(with), most))
check(mean(without) > 0.95 && mean(without) < 1.2, String(format: "...where the clock alone took %.2f s on the average, %.2f s at most", mean(without), without.max() ?? 0))
check(Double(looks) < Double(looksBefore) * 1.1, "...for \(String(format: "%.1f", Double(looks - looksBefore) / 20_000)) more looks each")

let still = run(uses: [], windows: [(0, [w(1)])], end: 600, rule: true), stillBefore = run(uses: [], windows: [(0, [w(1)])], end: 600, rule: false)
check(still.looks == stillBefore.looks && still.reads == still.looks, "ten minutes in which nobody touches anything: the looks of before, one reading beside each")
let moving = run(uses: Array(stride(from: 0.5, to: 60, by: 0.5)), windows: (0..<600).map { (Double($0) / 10, [w(1, CGFloat($0))]) }, end: 60, rule: true)
check(moving.looks == run(uses: [], windows: [(0, [w(1)])], end: 60, rule: false).looks, "a window on the move for a minute: the clock's looks, no more")
let busy = run(uses: Array(stride(from: 0.1, to: 60, by: 0.1)), windows: [(0, [w(1)])], end: 60, rule: true)
check(busy.reads <= 60 * 4 + busy.looks + 30, "keys all the time: four readings a second and no more (\(busy.reads) in a minute)")

// MARK: Its use

let arguments = CommandLine.arguments
func text(_ i: Int, _ file: String) -> String { (try? String(contentsOfFile: arguments.count > i ? arguments[i] : "Sources/SillHost/" + file, encoding: .utf8)) ?? "" }
let catalog = text(1, "WindowCatalog.swift"), host = text(2, "StreamCoordinator.swift")
func body(_ source: String, _ start: String) -> String {
    guard let a = source.range(of: start), let b = source.range(of: "\n    }\n", range: a.upperBound..<source.endIndex) else { return "" }
    return String(source[a.upperBound..<b.lowerBound])
}
let loop = body(catalog, "    private func pollLoop() async {"), nap = body(catalog, "    private func nap("), changes = body(host, "    private static func changesWindows(")
check(loop.contains("            news.looks(await Self.onScreenNow())\n            await refreshWindows()\n"), "what is on the screens is read just before each look")
check(loop.contains("await nap(soon ? .seconds(FullScreenExit.look) : Self.pollInterval, watching: !soon)"), "not while a window comes out of full screen, which has its own")
check(nap.contains("while !Task.isCancelled, !passOwed {") && nap.contains("guard left > .zero else { return }"), "the wait ends with its time, with a pass owed, and with the poll")
check(nap.contains("Task.sleep(for: watches ? min(left, .seconds(WindowNews.every)) : left)"), "a whole sleep while nothing is watched")
check(nap.contains("news.reads(await Self.onScreenNow(), watched: activeWindowID, held: buttonHeld())"), "by the window that streams, and the buttons held")
check(catalog.contains("newsQueue.async {\n                let list = CGWindowListCopyWindowInfo("), "read off the main thread")
check(host.contains("            if Self.changesWindows(event) { catalog.expectsNews() }     // before it lands: what it changes comes after\n            deliver(event, in: rect, from: device)\n"), "a click or a key says so before it lands")
check(changes.contains("case .buttonDown, .buttonUp, .keyDown: return true") && changes.contains("case .text, .pointerMove, .scroll, .keyUp: return false"), "...never typed text, a move or a scroll")
check(host.contains("            catalog.expectsNews(for: WindowNews.afterLaunch)\n"), "an app opened says so")

print("\(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
