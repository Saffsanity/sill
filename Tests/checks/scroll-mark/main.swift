import AppKit
import Foundation

// ScrollMark (Sources/SillHost/ScrollMark.swift), issue #334: a sideways swipe from a device went the wrong way in Mail. An
// event made in software says its deltas go against the fingers, and Sill's follow them; the mark says so. Events are
// built here as InputInjector.postScroll builds them and read back as the Mac's apps read them (NSEvent): nothing is posted.
// With the wire's side: what a device says of a scroll it turned around (ScrollDirection.reversedMark, InputEvent).

/// The wire's JSON as Switcher.swift has it, whose window list this check has no use for (all of StreamProtocol takes half a minute to compile).
enum Wire {
    static func decode<T: Decodable>(_ type: T.Type, from data: Data) -> T? { try? JSONDecoder().decode(type, from: data) }
}

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}

/// One event of a scroll as InputInjector posts it: point deltas, a phase or a coast's, and the mark.
func event(dx: Int32, dy: Int32, phase: Int64 = 0, momentum: Int64 = 0, reversed: Bool? = nil, marked: Bool = true) -> CGEvent {
    let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: dy, wheel2: dx, wheel3: 0)!
    let phased = phase != 0 || momentum != 0
    if phased {
        e.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        e.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: Int64(dy))
        e.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: Int64(dx))
        e.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
        e.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
    }
    if marked { ScrollMark.set(ScrollMark.followsFingers(phased: phased, reversed: reversed), on: e) }
    return e
}
/// Which way the fingers went across, as an app works it out for a swipe: the delta's way when the event says it follows the
/// device's own direction inverted (natural scrolling), else the other way.
func fingers(_ e: CGEvent, line: Int = #line) -> Double {
    guard let n = NSEvent(cgEvent: e) else { check(false, "AppKit reads no event here", line: line); return .nan }
    return n.isDirectionInvertedFromDevice ? n.scrollingDeltaX : -n.scrollingDeltaX
}
/// The same event after a trip through its own data, as it travels between programs.
func carried(_ e: CGEvent) -> CGEvent { CGEvent(withDataAllocator: nil, data: e.data!)! }

// MARK: The cause

// Two fingers go left over a message: the device's delta follows them, to the left. As Sill sent it, an app heard right.
check(fingers(event(dx: -12, dy: 0, phase: 2, marked: false)) > 0, "0.7.0: a swipe to the left reads as one to the right (the report)")
check(fingers(event(dx: -12, dy: 0, phase: 2)) < 0, "marked: a swipe to the left is one to the left")
check(fingers(event(dx: 12, dy: 0, phase: 2)) > 0, "and one to the right, right")

// MARK: The mark

for v in [false, true] {
    let e = event(dx: -12, dy: 3, phase: 2, marked: false)
    ScrollMark.set(v, on: e)
    let n = NSEvent(cgEvent: e)
    check(n?.isDirectionInvertedFromDevice == v && ScrollMark.isSet(on: e) == v, "the field is the one AppKit reads: \(v)")
    check(n?.scrollingDeltaX == -12 && n?.scrollingDeltaY == 3 && n?.hasPreciseScrollingDeltas == true, "it changes nothing of how far the content goes")
    check(NSEvent(cgEvent: carried(e))?.isDirectionInvertedFromDevice == v, "and goes with the event wherever it goes: \(v)")
}
do {
    let e = event(dx: -12, dy: 0, phase: 2)
    ScrollMark.set(false, on: e)
    check(NSEvent(cgEvent: e)?.isDirectionInvertedFromDevice == false && !ScrollMark.isSet(on: e), "a mark can be taken off again")
}
check(ScrollMark.field.rawValue == 137, "the field's number")

// Every event of a gesture and its coast says it, the closing ones, which move nothing, too.
for (what, phase, momentum) in [("began", Int64(1), Int64(0)), ("changed", 2, 0), ("ended", 4, 0), ("the coast's first", 0, 1), ("the coast's next", 0, 2), ("the coast's end", 0, 3)] {
    let still = what.contains("end")
    let e = event(dx: still ? 0 : -9, dy: 0, phase: phase, momentum: momentum)
    check(NSEvent(cgEvent: e)?.isDirectionInvertedFromDevice == true, "\(what): marked")
}
// A wheel's plain deltas go out as they always have.
check(NSEvent(cgEvent: event(dx: 0, dy: 10))?.isDirectionInvertedFromDevice == false, "a wheel's notch is not marked")
check(!ScrollMark.followsFingers(phased: false, reversed: nil) && !ScrollMark.followsFingers(phased: false, reversed: false) && !ScrollMark.followsFingers(phased: false, reversed: true),
      "whatever is said of it")

// MARK: Reverse Scrolling

// The device turned the deltas around: the fingers went left, the content goes right, and the swipe is still to the left.
check(ScrollMark.followsFingers(phased: true, reversed: nil) && ScrollMark.followsFingers(phased: true, reversed: false), "a device that says nothing follows the fingers")
check(!ScrollMark.followsFingers(phased: true, reversed: true), "one that turned them around says so")
for source in ScrollDirection.Source.allCases {
    for on in [false, true] {
        let factor = ScrollDirection.factor(source, reversed: on), mark = ScrollDirection.reversedMark(factor: factor)
        let e = event(dx: Int32(-12 * factor), dy: 0, phase: 2, reversed: mark)
        check(fingers(e) < 0, "fingers to the left on a \(source.rawValue), Reverse Scrolling \(on ? "on" : "off"): a swipe to the left")
        check((mark == true) == (factor == -1), "it is said exactly when the deltas were turned around")
        check(mark != false, "and nothing is said otherwise, as every device before said nothing")
    }
}
// As 0.7.0 posted it, that swipe was right by luck, and the mark alone, without the device's word, would have turned it.
check(fingers(event(dx: 12, dy: 0, phase: 2, marked: false)) < 0 && fingers(event(dx: 12, dy: 0, phase: 2)) > 0, "why the device says it")

// MARK: The wire

func json(_ e: InputEvent) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys      // the wire's own order is any
    return String(decoding: (try? encoder.encode(e)) ?? Data(), as: UTF8.self)
}
let plain = json(.scrollGesture(.began, x: 0.5, y: 0.25)), turned = json(.scrollGesture(.began, x: 0.5, y: 0.25, reversed: true))
check(!plain.contains("reversed") && plain == json(.scrollGesture(.began, x: 0.5, y: 0.25, reversed: nil)), "a scroll that follows the fingers says nothing new: \(plain)")
check(turned.contains(#""reversed":true"#), "one turned around says so: \(turned)")
check(Wire.decode(InputEvent.self, from: Data(#"{"scrollGesture":{"_0":"began","x":0.5,"y":0.25}}"#.utf8)) == .scrollGesture(.began, x: 0.5, y: 0.25), "a device from before is read as it always was")
check(Wire.decode(InputEvent.self, from: Data(#"{"scrollGesture":{"_0":"momentumBegan","x":0.5,"y":0.25,"reversed":true}}"#.utf8)) == .scrollGesture(.momentumBegan, x: 0.5, y: 0.25, reversed: true), "a new one's coast too")
/// A host from before the field: its own InputEvent, this case as it was.
enum InputEventBefore: Codable, Equatable { case scrollGesture(ScrollPhase, x: Double, y: Double) }
for text in [plain, turned] {
    check(Wire.decode(InputEventBefore.self, from: Data(text.utf8)) == .scrollGesture(.began, x: 0.5, y: 0.25), "a host from before reads the gesture and skips the field: \(text)")
}

print(failures == 0 ? "ok: \(checks) checks" : "FAILED: \(failures) of \(checks) checks")
exit(failures == 0 ? 0 : 1)
