// A device's input that goes nowhere (LostInput, LostInputBook, LostInputs), what Native Touch's rules drop
// (NativeTouchState.takeLost) and an Apple Pencil beside another's (PenTablet). Nothing is posted.
import CoreGraphics
import Foundation

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL line \(line): \(what())") }
}
final class Device {}
let phone = Device(), tablet = Device()
let a = ObjectIdentifier(phone), b = ObjectIdentifier(tablet)

// MARK: The words

let heads = ["Input: ", "Keys: ", "Pinch: ", "Apple Pencil: ", "Clicks: ", "Native Touch: ", "Controllers: "]
for w in LostInput.allCases {
    check(w.rawValue.range(of: #"^(in|win|touch|pad|disp)\.[a-zA-Z]+$"#, options: .regularExpression) != nil, "\(w): \(w.rawValue) is no counter's name")
    guard let l = w.line else { continue }
    check(heads.contains { l.hasPrefix($0) } && l.hasSuffix(".") && !l.contains("\n") && l.count < 200, "\(w): \(l)")
    if w.rawValue.hasPrefix("touch.") { check(l.hasPrefix("Native Touch: "), "\(w) says whose it is") }
    if w.rawValue.hasPrefix("pad.") { check(l.hasPrefix("Controllers: "), "\(w) says whose it is") }
}
let lines = LostInput.allCases.compactMap(\.line)
check(Set(lines).count == lines.count, "no two say the same")
check(LostInput.touchNotReady.line == "Native Touch: touches are held back: the touchscreen for this display is not ready yet.", "the line of the night of 2026-12-26")
// Nobody would miss these, or they have a line of their own already.
let quiet: Set<LostInput> = [.unknownKind, .heldRelease, .switched, .noAccessibility, .notFinite, .gestureTooMany, .gestureNothing, .inputSourceNothing,
                             .penNothing, .forwardUnlisted, .forwardUnlooked, .touchSame, .touchTakenBack]
check(Set(LostInput.allCases.filter { $0.line == nil }) == quiet, "only what nobody would miss, or has its own line, says nothing")

// MARK: Once a session

var book = LostInputBook()
check(book.line(.noPlace, a) != nil && book.line(.noPlace, a) == nil && book.line(.noPlace, a) == nil, "once a session, never a line a touch")
check(book.line(.away, a) != nil, "another cause has its own")
check(book.line(.noPlace, b) != nil && book.line(.noPlace, b) == nil, "another session has its own")
check(book.line(.touchSame, a) == nil, "none where there are no words")
check(book.line(.touchReportFailed, nil) != nil && book.line(.touchReportFailed, nil) == nil, "of no session: once a run")
book.forget(a)
check(book.line(.noPlace, a) != nil && book.line(.noPlace, b) == nil, "a new session hears it again, the other does not")
check(book.line(.touchReportFailed, nil) == nil, "and the run's are said still")

/// What `work` printed.
func printed(_ work: () -> Void) -> [String] {
    let path = NSTemporaryDirectory() + "lost-input-\(getpid()).txt"
    fflush(stdout)
    let was = dup(1), file = open(path, O_CREAT | O_TRUNC | O_WRONLY, 0o600)
    dup2(file, 1); work(); fflush(stdout); dup2(was, 1); close(file); close(was)
    defer { unlink(path) }
    return ((try? String(contentsOfFile: path, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
}
let out = printed {
    LostInputs.count(.noPlace, from: a, person: false)
    LostInputs.count(.noPlace, from: a)
    LostInputs.count(.noPlace, from: a)
    LostInputs.count(.touchSame, from: a)
    LostInputs.forget(a)
    LostInputs.count(.noPlace, from: a)
    LostInputs.count(.noPlace, from: b, person: false)      // its moves alone: no line
    Stats.shared.dump()
}
check(out.filter { $0 == LostInput.noPlace.line }.count == 2 && out.count == 3, "a line for each session's first that a person would miss: \(out)")
check(out.last == "   stats: in.noPlace 5  touch.same 1", "each counts, said or not: \(out.last ?? "")")

// MARK: What Native Touch's rules drop

typealias F = TouchFrame.Finger
let display = NativeTouchPolicy.Target(displayID: 1, uuid: "00000000-0000-0000-0000-000000000001", bounds: CGRect(x: 0, y: 0, width: 1000, height: 500))
let whole = display.bounds
func names(_ s: inout NativeTouchState) -> [String] { s.takeLost().map { $0.why.rawValue + ($0.session == a ? " a" : $0.session == b ? " b" : " none") } }
func asked() -> NativeTouchState {
    var s = NativeTouchState()
    _ = s.update(NativeTouchPolicy.Mac(on: true, macOS: NativeTouchPolicy.macOS, entitled: true, accessibility: true))
    _ = s.update(shown: true, target: display)
    _ = s.asks(true, a); _ = s.asks(true, b)
    return s
}
func ready() -> NativeTouchState { var s = asked(); _ = s.made(display, taken: true, at: 1); return s }
let down = [F(id: 1, x: 0.5, y: 0.5)], moved = [F(id: 1, x: 0.6, y: 0.5)], up = [F(id: 1, x: 0.6, y: 0.5, end: F.up)]

var s = ready()
_ = s.took(down, from: a, in: whole, at: 1); _ = s.took(moved, from: a, in: whole, at: 1.1); _ = s.took(up, from: a, in: whole, at: 1.2)
check(names(&s) == [], "a tap that goes loses nothing")
s = asked()
_ = s.took(down, from: a, in: whole, at: 1)
check(names(&s) == [], "no touchscreen yet: it waits")
_ = s.made(display, taken: true, at: 3)
check(names(&s) == ["touch.notReady a"], "it waited too long")
_ = s.took(moved, from: a, in: whole, at: 1.1); _ = s.took(up, from: a, in: whole, at: 1.2)
check(names(&s) == ["touch.barred a", "touch.barred a"], "and it counts for nothing until it has left, the lift included")
check(s.takeLost().isEmpty, "told once")
_ = s.took(down, from: a, in: whole, at: 2)
check(names(&s) == [], "the next one goes")
_ = s.took(down, from: b, in: whole, at: 2.1)
check(names(&s) == ["touch.otherDevice b"], "another device's fingers are down")
_ = s.took(down, from: a, in: whole, at: 2.2)
check(names(&s) == ["touch.same a"], "the same again")
_ = s.sourceChanged()
check(names(&s) == ["touch.takenBack a"], "taken back as the window changed")
_ = s.sourceChanged()
check(names(&s) == [], "nothing down, nothing taken back")
// No touchscreen yet and one device waits for it already: what `took` itself holds back, not what waited.
s = asked()
_ = s.took(down, from: a, in: whole, at: 1)
_ = s.took(down, from: b, in: whole, at: 1.1)
check(names(&s) == ["touch.notReady b"], "one waits already: another device's are held back, and it is said")
_ = s.took(moved, from: a, in: whole, at: 3)
check(names(&s) == ["touch.notReady a"], "still no touchscreen after too long: its next one says so")
s = ready()
_ = s.took(down, from: a, in: CGRect(x: 2000, y: 0, width: 100, height: 100), at: 1)
check(names(&s) == ["touch.outside a"], "off the display")
_ = s.took(moved, from: a, in: whole, at: 1.1); _ = s.took(up, from: a, in: whole, at: 1.2)
check(names(&s) == ["touch.outside a", "touch.outside a"], "it stays out until it has left, and says why, not that nothing changed")
_ = s.took(up, from: a, in: whole, at: 1.3)
check(names(&s) == ["touch.neverLanded a"], "a lift of a finger that never landed here is no rest")
_ = s.took(down, from: a, in: whole, at: 1.4); _ = s.took(up, from: a, in: whole, at: 1.5)
check(names(&s) == [], "a tap that landed and lifted loses nothing")

// MARK: Another device's Pencil

var pen = PenTablet()
let drawn = PenInput(phase: PenInput.down, samples: [PenSample(x: 0.5, y: 0.5)])
check(!pen.isAnothers(than: b), "no pen yet")
_ = pen.take(drawn, from: a, now: 1)
check(pen.isAnothers(than: b) && !pen.isAnothers(than: a) && pen.take(drawn, from: b, now: 1.1).isEmpty, "one draws: the other's does nothing, and it is known why")
_ = pen.take(PenInput(phase: PenInput.up, samples: drawn.samples), from: a, now: 1.2)
check(!pen.isAnothers(than: b) && !pen.take(drawn, from: b, now: 1.3).isEmpty, "lifted: the other's draws")

// MARK: The device's own, on a Debug build (scan.py: a Release build has none of it)

check(Set(UnsentInput.allCases.map(\.rawValue)).count == UnsentInput.allCases.count && UnsentInput.allCases.allSatisfy { !$0.rawValue.hasSuffix(".") }, "each its own words")
let said = printed {
    for _ in 0..<3 { UnsentInput.note(.noSession); UnsentInput.note(.covered, by: "PadView"); UnsentInput.note(.covered, by: "Sheet") }
    UnsentInput.sessionBegan()
    UnsentInput.note(.noSession)
}
check(said == ["unsent: input with no session to send it on", "unsent: a touch over the picture went to what lies over it: PadView",
               "unsent: a touch over the picture went to what lies over it: Sheet", "unsent: input with no session to send it on"],
      "each once a session, a view that had the touch once each: \(said)")

print(failures == 0 ? "ok   \(checks) checks" : "\(failures) of \(checks) FAILED")
exit(failures == 0 ? 0 : 1)
