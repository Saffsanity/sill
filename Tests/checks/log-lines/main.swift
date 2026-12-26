// What Sill's log says of its asks of macOS's capture service (CaptureAsks) and of the words of text focus (TextFocusWhy,
// TextFocusLines), and how much of it a minute (LineBudget). Pure: nothing is captured, no field is read, no file written.
import CoreGraphics
import Foundation

var checks = 0
var failures = 0
func eq<T: Equatable>(_ got: T, _ want: T, _ name: String) {
    checks += 1
    if got == want { print("ok: \(name)") } else { failures += 1; print("FAIL: \(name): \(got), not \(want)") }
}

// MARK: - So many a minute

do {
    var b = LineBudget(most: 2)
    eq([b.take(at: 0), b.take(at: 1), b.take(at: 2), b.take(at: 59.9)], [0, 0, nil, nil], "two a minute, the rest left out")
    eq([b.take(at: 60), b.take(at: 60.5), b.take(at: 61)], [2, nil, 1], "room again as each is a minute old, and how many were left out, once")
    eq(b.take(at: 200), 0, "none since")
}

// MARK: - The asks

let window = CaptureAsk(what: .start, of: .window(display: 163, sills: true))
eq(window.words, "start the picture of a window on Sill's display 163", "a window on Sill's display")
eq(CaptureAsk(what: .restart, of: .window(display: 1, sills: false)).words, "restart the picture of a window on display 1", "a restart, on the Mac's own")
eq(CaptureAsk(what: .stop, of: .window(display: nil, sills: false)).words, "stop the picture of a window on no display known", "a window on none")
eq(CaptureAsk(what: .start, of: .desktop(display: 88, sills: true)).words, "start the picture of the Desktop, Sill's display 88", "the Desktop, on Sill's")
eq(CaptureAsk(what: .stop, of: .desktop(display: 1, sills: false)).words, "stop the picture of the Desktop, display 1", "the Desktop's stop")
eq(CaptureAsk(what: .start, of: .appSound(display: 163, sills: true)).words, "start the sound of one app, Sill's display 163", "one app's sound")
eq(CaptureAsk(what: .stop, of: .macSound(display: 1)).words, "stop the sound of the whole Mac, display 1", "the whole Mac's")
eq(CaptureAsk(what: .start, of: .desktop(display: nil, sills: true)).words, "start the picture of the Desktop, Sill's display", "a display of Sill's without its number")

do {
    var b = CaptureAskBook()
    let one = b.asked(window, at: 100)
    eq(one.number, 1, "the first ask's number"); eq(one.lines, ["Capture ask 1: start the picture of a window on Sill's display 163."], "a line as it is asked")
    eq(b.answered(1, failure: nil, at: 100.085), ["Capture ask 1: answered after 0.085 s."], "and at its answer")
    eq(b.answered(1, failure: nil, at: 101), [], "a second answer says nothing")
    let gone = b.looked(1, at: 101)
    eq(gone.lines, [], "nor does an answered one stand"); eq(gone.next, nil, "and it is not looked at again")
    eq(b.asked(window, at: 102).number, 2, "the next number")
    eq(b.answered(2, failure: "com.apple.x -3805", at: 102.02), ["Capture ask 2: failed after 0.020 s, com.apple.x -3805 (start the picture of a window on Sill's display 163)."], "a failure: how it failed, and what was asked")
}
do {
    // The start of 2026-12-25 02:46: 58.6 s.
    var b = CaptureAskBook()
    let n = b.asked(window, at: 0).number
    var lines: [String] = [], at = CaptureAskBook.stands[0], looks: [Double] = []
    while true {
        looks.append((at * 1000).rounded() / 1000)
        let (said, next) = b.looked(n, at: at)
        lines += said
        guard let next else { break }
        at += next
    }
    eq(looks, [1, 5, 30], "looked at after 1, 5 and 30 s, no more")
    eq(lines, ["1.000", "5.000", "30.000"].map { "Capture ask 1: no answer yet after \($0) s (start the picture of a window on Sill's display 163)." }, "said each time")
    eq(b.answered(n, failure: nil, at: 58.6), ["Capture ask 1: answered after 58.600 s."], "and its answer, whenever it comes")
}
do {
    var b = CaptureAskBook()
    let n = b.asked(window, at: 0).number
    let early = b.looked(n, at: 0.5)
    eq(early.lines, [], "a look too soon says nothing"); eq(early.next, 0.5, "and looks again when it is due")
    let late = b.looked(n, at: 7)
    eq(late.lines.count, 1, "a look that comes late says it once"); eq(late.lines[0].contains("after 7.000 s"), true, "with how long it was"); eq(late.next, 23, "and goes on to the next")
}
do {
    // A busy minute.
    var b = CaptureAskBook()
    var lines: [String] = []
    for i in 0..<200 {
        let at = Double(i) / 10
        let ask = b.asked(window, at: at)
        lines += ask.lines + b.answered(ask.number, failure: nil, at: at + 0.01)
    }
    eq(lines.count, 60, "200 asks in 20 s: 30 of them, each with its answer")
    let quiet = b.asked(window, at: 70)
    eq(quiet.lines, ["Capture asks: 170 before this one not written (at most 30 a minute are).", "Capture ask 201: start the picture of a window on Sill's display 163."], "the next says how many are missing")
    var c = CaptureAskBook()
    for _ in 0..<30 { _ = c.asked(window, at: 0) }
    let silent = c.asked(CaptureAsk(what: .stop, of: .macSound(display: 1)), at: 0)
    eq(silent.lines, [], "one left out"); eq(silent.number, 31, "has its number all the same")
    eq(c.looked(31, at: 1).lines, ["Capture ask 31: no answer yet after 1.000 s (stop the sound of the whole Mac, display 1)."], "and is written once it stands")
    eq(c.answered(31, failure: nil, at: 1.5), ["Capture ask 31: answered after 1.500 s."], "with its answer")
    var d = CaptureAskBook()
    var trouble = 0
    for i in 0..<200 { let at = Double(i) / 10; let n = d.asked(window, at: at).number; trouble += d.answered(n, failure: "x -1", at: at).count }
    eq(trouble, 30, "200 failures in 20 s: 30 lines")
    let n = d.asked(window, at: 90).number
    eq(d.answered(n, failure: "x -1", at: 90).first, "Capture asks: 170 lines of trouble before this one not written (at most 30 a minute are).", "and how many are missing")
}
do {
    // As it runs: its own clock, its own look a second later.
    final class Kept: @unchecked Sendable { let lock = NSLock(); var lines: [String] = []; func add(_ s: String) { lock.withLock { lines.append(s) } }; var all: [String] { lock.withLock { lines } } }
    let kept = Kept(), asks = CaptureAsks { kept.add($0) }
    let quick = asks.ask(window), slow = asks.ask(CaptureAsk(what: .stop, of: .macSound(display: 1)))
    asks.answered(quick, nil)
    eq(kept.all.count, 3, "two asks and an answer")
    let end = Date().addingTimeInterval(20)
    while kept.all.count < 4, Date() < end { Thread.sleep(forTimeInterval: 0.02) }
    asks.answered(slow, NSError(domain: "com.apple.x", code: -3805, userInfo: [NSLocalizedDescriptionKey: "a window's title"]))
    let all = kept.all
    eq(all.count, 5, "the one that stood, and its end")
    eq(all.count > 3 && all[3].hasPrefix("Capture ask 2: no answer yet after ") && all[3].hasSuffix(" (stop the sound of the whole Mac, display 1)."), true, "said by itself")
    eq(all.last?.contains(", com.apple.x -3805 (stop the sound") == true && !all.contains { $0.contains("title") }, true, "an error by its domain and code, never its words")
}

// MARK: - Why

typealias Why = TextFocusWhy
func look(_ role: String?, _ settable: Bool, under: TextFocusLook.Under = .unknown, cursor: Bool = false, terminal: Bool = false) -> TextFocusLook {
    TextFocusLook(focus: .element(.init(role: role, valueSettable: settable)), terminal: terminal, under: under, textCursor: cursor)
}
func words(_ l: TextFocusLook, assumed: Bool = false, tapped: Bool = false, settled: Double? = nil, unanswered: Int = 0) -> String? {
    Why(l, assumed: assumed, tapped: tapped, settled: settled, unanswered: unanswered)?.words
}
eq(words(look("AXTextArea", true)), "what has the keyboard takes text (AXTextArea, its value can be set)", "a field")
eq(words(look("AXTextArea", false)), "what has the keyboard takes no text (AXTextArea, its value can't be set)", "a read-only one")
eq(words(look("AXSlider", true)), "what has the keyboard takes no text (AXSlider, its value can be set)", "a slider")
eq(words(look(nil, false)), "what has the keyboard takes no text (no role, its value can't be set)", "an element that says nothing")
eq(words(TextFocusLook(answer: -25212)), "the app in front names nothing that has the keyboard (macOS answered no value, -25212)", "nothing named")
eq(words(TextFocusLook(answer: -25212, appNamedOne: true)), "macOS names nothing that has the keyboard, though the app in front does (macOS answered no value, -25212)", "macOS and the app do not agree")
eq([-25211, -25205, -25202, -25200, 0].map { words(TextFocusLook(answer: $0)) ?? "" }.map { String($0.drop { $0 != "(" }) },
   ["(macOS answered Accessibility is off for it, -25211)", "(macOS answered not supported, -25205)", "(macOS answered it is gone, -25202)", "(macOS answered -25200)", "(macOS named something else)"], "macOS's answers")
eq(words(TextFocusLook()), "the app in front names nothing that has the keyboard (macOS was not asked)", "a made-up look")
eq(words(look("AXTextArea", false, terminal: true)), "a terminal is in front (AXTextArea)", "a terminal")
eq(words(look("AXGroup", false, terminal: true)), "what has the keyboard takes no text (AXGroup, its value can't be set)", "a terminal's other view")
eq(words(TextFocusLook(terminal: true)), "a terminal is in front (it names nothing that has the keyboard)", "a terminal that says nothing")
eq(words(TextFocusLook(answer: -25212), assumed: true), "the app in front names nothing that has the keyboard, and the last tap in it was on text", "taken to be there")
eq(words(TextFocusLook(focus: .noAnswer)), nil, "a look with no answer says nothing")
eq([.locked, .noPermission, .noAppInFront, .anotherInFront, .unknownApp, .nothingStreams].map { words(TextFocusLook(notAsked: $0)) },
   ["this Mac is locked", "Accessibility is not allowed", "no app is in front", "the app that streams is not in front", "Sill does not know whose window streams", "nothing streams"], "no app asked")
eq([.nothingStreams, .lockedPicture, .locked, .nobodyAsks, .testHost].map { Why(stopped: $0).words },
   ["nothing streams", "a locked Mac's still streams", "this Mac is locked", "no device asks any more", "a test host looks at no field of this Mac's"], "no longer looked at")
eq(words(look("AXTextField", true, under: .field), tapped: true), "what has the keyboard takes text (AXTextField, its value can be set); the tap is on it", "a tap on it")
eq(words(look("AXTextField", true, cursor: true), tapped: true), "what has the keyboard takes text (AXTextField, its value can be set); the Mac shows its text cursor at the tap", "by the text cursor")
eq(words(look("AXTextField", true), tapped: true), "what has the keyboard takes text (AXTextField, its value can be set); the tap is inside its frame", "by its frame")
eq(words(look("AXGroup", false), settled: 0.1304, unanswered: 1), "what has the keyboard takes no text (AXGroup, its value can't be set); so for 130 ms; 1 look before it had no answer in time", "how long it was so, and a look that had no answer")
eq(words(look("AXGroup", false), unanswered: 3), "what has the keyboard takes no text (AXGroup, its value can't be set); 3 looks before it had no answer in time", "three")
eq(["AXSecureTextField", "AXSecure"].map { Why.said($0) }, ["a role of the app's own", "a role of the app's own"], "nor one that says what kind of field it is")
eq(["AXTextArea", "", nil, "my secret", "AXDear Ann", "AX" + String(repeating: "a", count: 39), "AXWebArea2"].map { Why.said($0) },
   ["AXTextArea", "no role", "no role", "a role of the app's own", "a role of the app's own", "a role of the app's own", "a role of the app's own"], "only a role made as macOS's are is repeated")
do {
    var secret = look("AXTextField", true)
    if case .element(var e) = secret.focus { e.subrole = "AXSecureTextField"; secret.focus = .element(e) }
    secret.secureInput = true
    eq(words(secret), words(look("AXTextField", true)), "a password's field is said as any other")
    eq(TextFocusPolicy.missed(look("Dear Ann", false, cursor: true)), "a role of the app's own", "a tap on text that takes none: its role alike")
}

// MARK: - The reasons as the tracker gives them

do {
    var t = TextFocusTracker<Int>()
    func say(_ l: TextFocusLook, _ at: Double, app: Int32? = 7) -> [String?] { t.took(l, app: app, of: t.judging, at: at).map { _ in t.why?.words } }
    eq(t.why, nil, "nothing told, no reason")
    eq(say(look("AXGroup", false), 0), [], "not settled yet")
    eq(say(look("AXGroup", false), 0.13), ["what has the keyboard takes no text (AXGroup, its value can't be set); so for 130 ms"], "none, and what was there")
    eq(say(TextFocusLook(focus: .noAnswer), 0.6), [], "no answer"); eq(say(TextFocusLook(focus: .noAnswer), 1.1), [], "nor now")
    eq(say(look("AXTextArea", true), 1.6), [], "a field"); eq(say(look("AXTextArea", true), 2.1), ["what has the keyboard takes text (AXTextArea, its value can be set); so for 500 ms; 2 looks before it had no answer in time"], "editable, and the looks before it")
    eq(say(TextFocusLook(answer: -25212), 2.6), [], "nothing named"); eq(say(TextFocusLook(notAsked: .anotherInFront), 2.8, app: nil), ["the app that streams is not in front; so for 200 ms"], "the reason is the look's that settled it")
    t.clicked(at: .zero, by: 1, at: 3)
    let tap = t.took(TextFocusLook(textCursor: true, answer: -25212), app: 7, of: .zero, at: 4.8)
    eq(tap.count, 2, "a tap in a silent app, told as a tap and to all"); eq(t.why?.words, "the app in front names nothing that has the keyboard, and the last tap in it was on text; the Mac shows its text cursor at the tap", "and why")
    t.reset(); eq(t.why, nil, "another source: no reason kept")
}

// MARK: - Its lines

do {
    var l = TextFocusLines()
    let on = TextFocus(editable: true), off = TextFocus(editable: false)
    eq(l.told(off, why: "x", at: 0), ["Text focus: none: x"], "none and why")
    eq(l.told(on, why: "y", at: 1), ["Text focus: editable: y"], "editable and why")
    eq(l.told(on.tapped, why: "z", at: 2), ["Text focus: a tap in a text field: z"], "a tap and why")
    eq(l.told(off, why: nil, at: 3), ["Text focus: none"], "no reason known: the word alone")
    eq(l.told(off, why: nil, joined: true, at: 4), ["Text focus: none: a device begins to ask; nothing is found yet"], "a device that begins")
    eq(l.told(on, why: "y", joined: true, at: 5), ["Text focus: editable: a device begins to ask; last found: y"], "one that begins later")
    var written = 0
    for i in 0..<500 { written += l.told(off, why: "x", at: 6 + Double(i) / 50).count }
    eq(written, 54, "60 a minute")
    eq(l.told(off, why: "x", at: 90), ["Text focus: 446 words before this one not written (at most 60 a minute are).", "Text focus: none: x"], "then how many are missing")
}

do {
    // One word for one field: what the log says is the same whatever kind of field the cursor goes to next.
    let off = TextFocus(editable: false), plain = TextFocus(editable: true), other = TextFocus(editable: true, secure: true)
    /// The words the devices are told, as the server hands them over: the state's when it differs, a tap's always.
    func said(_ words: [TextFocus]) -> [String] {
        var l = TextFocusLines()
        return words.enumerated().flatMap { l.told($1, why: "x", at: Double($0)) }
    }
    eq(said([off, plain, other, plain, off]), said([off, plain, off]), "from field to field: one line, as when nothing new is told")
    eq(said([off, plain.tapped, other]), said([off, plain.tapped]), "after a tap in one too")
    eq(said([off, plain.tapped, plain]), said([off, plain.tapped]), "and what the others are told of that tap")
    eq(said([plain, other.tapped, other]), said([plain, plain.tapped]), "a tap has its line, once, whatever the field")
    eq(said([other, off, plain, off, off]).count, 5, "none in between, and none after none: a line each")
    var l = TextFocusLines()
    _ = l.told(plain, why: "x", at: 0)
    eq(l.told(other, why: "x", joined: true, at: 1).count, 1, "a device that begins has its line")
    l.withheld()
    eq(l.told(other, why: "y", at: 2), ["Text focus: editable: y"], "and the first word after a lock")
    var full = TextFocusLines()
    for i in 0..<60 { _ = full.told(off, why: "x", at: Double(i) / 100) }
    _ = full.told(plain, why: "x", at: 1); _ = full.told(other, why: "x", at: 2)
    eq(full.told(off, why: "x", at: 100).first, "Text focus: 1 words before this one not written (at most 60 a minute are).", "one that has no line is not counted among the missing")
}

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
