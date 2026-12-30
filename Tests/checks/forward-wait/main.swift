// ForwardWait (Sources/SillHost/ForwardWait.swift): what a device's input waits for while the streamed window's app comes to
// the front. Found by reading on 2026-12-30: a key, which lands on no point, waited for the window under its point.
// Tests/checks/forward-wait/run.sh compiles it.
import Foundation

var passed = 0, failed = 0
func check(_ ok: Bool, _ what: String) {
    if ok { passed += 1 } else { failed += 1 }
    print("\(ok ? "ok  " : "FAIL") \(what)")
}

check(!ForwardWait.over(front: false, staged: false, pointed: false, onTop: false), "a key: not before its app is in front")
check(ForwardWait.over(front: true, staged: false, pointed: false, onTop: false), "a key: as soon as its app is in front, whatever window is on top")
check(!ForwardWait.over(front: true, staged: false, pointed: true, onTop: false), "a click: not while another app's window is under it")
check(ForwardWait.over(front: true, staged: false, pointed: true, onTop: true), "a click: its app in front and its window under it")
check(!ForwardWait.over(front: false, staged: false, pointed: true, onTop: true), "a click: not on its window while another app is active, or it would only bring it forward")
check(ForwardWait.over(front: true, staged: true, pointed: true, onTop: false), "on Sill's own display: its app in front is enough")
check(!ForwardWait.over(front: false, staged: true, pointed: false, onTop: true), "...and needed")
var asked = 0
func looks() -> Bool { asked += 1; return true }
_ = ForwardWait.over(front: true, staged: false, pointed: false, onTop: looks())
_ = ForwardWait.over(front: false, staged: false, pointed: true, onTop: looks())
check(asked == 0, "the Mac's window list is read for a click whose app is in front, and for nothing else")

// MARK: The coordinator's looks, every 20 ms for at most 0.6 s

let every = 20, longest = 600       // ms; read from the coordinator below
/// When the input goes, in ms after it came. `front`, `top`: when its app is in front and its window on top; nil, never.
func goes(front: Int?, top: Int?, pointed: Bool, staged: Bool, rule: Bool) -> (ms: Int, came: Bool) {
    var t = 0
    while t < longest {
        let isFront = front.map { t >= $0 } ?? false, isTop = pointed && (top.map { t >= $0 } ?? false)
        if rule ? ForwardWait.over(front: isFront, staged: staged, pointed: pointed, onTop: isTop) : isFront && (staged || isTop) { return (t, true) }
        t += every
    }
    return (longest, false)
}
var seed: UInt64 = 20261230
func random(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
var letters = 0, early = 0, late = 0, lateBefore = 0, now = 0, before = 0, others = 0, neverCame = 0, neverWaited = 0
for _ in 0..<20_000 {
    let front = random(20) == 0 ? nil : 50 + random(151), top = front.map { $0 + random(40) }
    let pointed = random(2) == 0, staged = random(4) == 0
    let new = goes(front: front, top: top, pointed: pointed, staged: staged, rule: true)
    let old = goes(front: front, top: top, pointed: pointed, staged: staged, rule: false)
    if let front, new.ms < front { early += 1 }
    guard !pointed, !staged else { if new != old { others += 1 }; continue }
    guard let front else { neverCame += 1; if new.ms == longest, !new.came { neverWaited += 1 }; continue }
    letters += 1; now += new.ms; before += old.ms
    if !new.came || new.ms >= front + every { late += 1 }
    if old.ms == longest, !old.came { lateBefore += 1 }
}
check(early == 0, "20,000 random activations: nothing goes before its app is in front (\(early))")
check(late == 0, "...a letter goes at the first look after that (\(late) of \(letters) not)")
check(lateBefore == letters && letters > 5_000, "...where the rule as it was held every one of the \(letters) for the whole 0.6 s, as if its app never came")
check(before / letters == 600 && now / letters < 150, "...on the average \(now / max(letters, 1)) ms, not \(before / max(letters, 1))")
check(others == 0, "...a click, and everything on Sill's own display, goes when it did (\(others) not)")
check(neverWaited == neverCame && neverCame > 100, "...an app that never comes is still waited for, 0.6 s, and counted")

// MARK: Its use

let host = (try? String(contentsOfFile: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Sources/SillHost/StreamCoordinator.swift", encoding: .utf8)) ?? ""
func body(_ start: String) -> String {
    guard let a = host.range(of: start), let b = host.range(of: "\n    }\n", range: a.upperBound..<host.endIndex) else { return "" }
    return String(host[a.upperBound..<b.lowerBound])
}
let raise = body("    private func raiseIfInteracting(")
check(raise.contains("let active = Self.activePID(trustAppKit: self.appKitLoop) == pid\n") && raise.contains("ForwardWait.over(front: active, staged: staged, pointed: point != nil,"),
      "the coordinator goes by it: the active app, and whether the input has a point")
check(raise.contains("onTop: point.flatMap { Self.topmostWindow(at: $0) }?.pid == pid) { came = true; break }"), "...and the window under that point, its app's")
check(raise.contains("Task.sleep(for: .milliseconds(\(every)))") && host.contains("activationTimeout: TimeInterval = 0.6"), "it looks every \(every) ms, for 0.6 s")

print("\(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
