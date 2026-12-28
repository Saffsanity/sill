// Native touch (kind 57): the message, the Mac's rules, the touchscreen's reports, the device's fingers, Touch Mode. Pure:
// no device is made, nothing is posted.
import CoreGraphics
import Foundation

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL line \(line): \(what())") }
}
func json<T: Encodable>(_ v: T) -> String {
    let e = JSONEncoder(); e.outputFormatting = .sortedKeys
    return (try? e.encode(v)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
}
typealias F = TouchFrame.Finger
typealias P = NativeTouchPolicy
typealias R = TouchscreenReports.Finger
typealias E = NativeTouchState.Effect

// MARK: The message

check(StreamMessageKind.touches.rawValue == 57, "kind 57")
check(json(TouchFrame(on: true)) == #"{"on":true}"#, "asking: \(json(TouchFrame(on: true)))")
let both = TouchFrame(touches: [F(id: 1, x: 0.512341, y: 0.4), F(id: 2, x: 0.6, y: 0.4, end: F.up)])
check(json(both) == #"{"touches":[{"id":1,"x":0.51234,"y":0.4},{"end":"up","id":2,"x":0.6,"y":0.4}]}"#, "fingers: \(json(both))")
check(json(TouchFrame(touches: [])) == #"{"touches":[]}"#, "none left")
check(Wire.decode(TouchFrame.self, from: Wire.encode(both)) == both, "round trip")
check(Wire.decode(TouchFrame.self, from: Data(#"{"touches":[{"id":1,"x":0.5,"y":0.5,"later":3}],"new":1}"#.utf8))?.checked()?.touches?.count == 1, "a later field is skipped")
check(TouchFrame().checked() == nil, "nothing said is skipped")
check(TouchFrame(on: false).checked() != nil && both.checked() == both, "what is well formed is taken")
check(TouchFrame(touches: [F(id: 0, x: 0, y: 0)]).checked() == nil && TouchFrame(touches: [F(id: 11, x: 0, y: 0)]).checked() == nil, "numbers 1 to 10")
check(TouchFrame(touches: [F(id: 10, x: 0, y: 0)]).checked() != nil, "10 is one")
check(TouchFrame(touches: [F(id: 1, x: 0, y: 0), F(id: 1, x: 1, y: 1)]).checked() == nil, "a number twice")
check(TouchFrame(touches: [F(id: 1, x: 0, y: 0, end: "later")]).checked() == nil, "an end it does not know")
var odd = F(id: 1, x: 0, y: 0); odd.x = .nan
check(TouchFrame(touches: [odd]).checked() == nil, "a place that is no number")
odd.x = 0; odd.y = .infinity
check(TouchFrame(touches: [odd]).checked() == nil, "nor down the frame")
check(NativeTouch.silence > 4 * NativeTouch.repeats, "a Mac waits for several repeats before it takes the fingers back")
var list = WindowList(macName: "Mac", windows: [], active: .none)
check(!json(list).contains("nativeTouch"), "a list without it says nothing")
list.nativeTouch = NativeTouch.ready
check(json(list).contains(#""nativeTouch":2"#) && Wire.decode(WindowList.self, from: Wire.encode(list))?.nativeTouch == 2, "the list's word round trip")

// MARK: The touchscreen's descriptor and reports, read back by a reader of the check's own

struct Field { var report: Int, page: Int, usage: Int, bit: Int, size: Int, max: Int, physical: Int, collection: Int }
func read(_ d: [UInt8]) -> (fields: [Field], bits: [Int: Int], open: Int) {
    struct G { var page = 0, max = 0, phys = 0, size = 0, count = 0, id = 0 }
    var g = G(), stack: [G] = [], usages: [Int] = [], fields: [Field] = [], bits: [Int: Int] = [:], open = 0, opened = 0, i = 0
    while i < d.count {
        let n = [0, 1, 2, 4][Int(d[i] & 3)], tag = d[i] & 0xFC
        var v = 0
        for k in 0..<n { v |= Int(d[i + 1 + k]) << (8 * k) }
        switch tag {
        case 0x04: g.page = v
        case 0x24: g.max = v
        case 0x44: g.phys = v
        case 0x74: g.size = v
        case 0x94: g.count = v
        case 0x84: g.id = v
        case 0xA4: stack.append(g)
        case 0xB4: g = stack.removeLast()
        case 0x08: usages.append(v)
        case 0xA0: open += 1; opened += 1; usages = []
        case 0xC0: open -= 1; usages = []
        case 0x80, 0xB0:
            for k in 0..<g.count {
                let at = bits[g.id, default: 0]
                if v & 1 == 0 { fields.append(Field(report: g.id, page: g.page, usage: usages[min(k, usages.count - 1)], bit: at, size: g.size, max: g.max, physical: g.phys, collection: opened)) }
                bits[g.id] = at + g.size
            }
            usages = []
        default: break
        }
        i += 1 + n
    }
    return (fields, bits, open)
}
func value(_ f: Field, _ r: [UInt8]) -> Int { (0..<f.size).reduce(0) { $0 | (Int(r[1 + (f.bit + $1) / 8] >> ((f.bit + $1) % 8)) & 1) << $1 } }
let desc = TouchscreenReports.descriptor(widthMM: 344.6, heightMM: 215.4)
let layout = read(desc)
// The bytes the test app's trials prove (Tests/touchprobe on branch touch-probe, compared 2026-12-25): a change here is a
// change there, and the trials run again.
func fnv(_ b: [UInt8]) -> UInt64 { b.reduce(0xcbf29ce484222325) { ($0 ^ UInt64($1)) &* 0x100000001b3 } }
check(desc.count == 797 && fnv(desc) == 2803707741766766022, "the descriptor the test app sends: \(desc.count) bytes, \(fnv(desc))")
check(layout.open == 0 && Array(desc.prefix(8)) == [0x05, 0x0D, 0x09, 0x04, 0xA1, 0x01, 0x85, 0x01], "a Digitizer's Touch Screen, report 1")
func fields(_ page: Int, _ usage: Int) -> [Field] { layout.fields.filter { $0.page == page && $0.usage == usage } }
let tips = fields(0x0D, 0x42), ranges = fields(0x0D, 0x32), valids = fields(0x0D, 0x47), untouch = fields(0x0D, 0x34), ids = fields(0x0D, 0x51)
let xs = fields(1, 0x30), ys = fields(1, 0x31), counts = fields(0x0D, 0x54), scans = fields(0x0D, 0x56), most = fields(0x0D, 0x55)
check([tips, ranges, valids, untouch, ids, xs, ys].allSatisfy { $0.count == 10 && Set($0.map(\.collection)).count == 10 }, "ten fingers, each its own")
check(xs.allSatisfy { $0.max == 32767 && $0.size == 16 && $0.physical == 3446 } && ys.allSatisfy { $0.max == 32767 && $0.physical == 2154 }, "X and Y, in the display's own size")
check(ids.allSatisfy { $0.max == 10 } && scans.first?.size == 16 && most.first?.report == 2, "numbers to 10, a scan time, the most fingers in report 2")
check(TouchscreenReports.descriptor(widthMM: 0, heightMM: 200) == TouchscreenReports.descriptor(widthMM: 300, heightMM: 200), "a display with no size is 300 x 200 mm")
let frame = TouchscreenReports.report([R(id: 3, x: 0.25, y: 0.5), R(id: 4, x: 1, y: 0, state: .cancelled), R(id: 9, x: 0.75, y: 0.1, state: .lifted)], scanTime: 70000)
check(frame.count * 8 - 8 == layout.bits[1], "the report is as long as the descriptor says")
check(value(tips[0], frame) == 1 && value(ranges[0], frame) == 1 && value(untouch[0], frame) == 0, "a finger down: tip, in range")
check(value(tips[1], frame) == 1 && value(untouch[1], frame) == 1, "taken back: tip and untouch together")
check(value(tips[2], frame) == 0 && value(ranges[2], frame) == 0 && value(untouch[2], frame) == 0, "lifted: out of range")
check((0..<3).allSatisfy { value(valids[$0], frame) == 1 }, "a finger each time, on its lift too")
check((3..<10).allSatisfy { value(valids[$0], frame) == 0 && value(ids[$0], frame) == 0 && value(tips[$0], frame) == 0 }, "the places after them empty")
check(value(ids[0], frame) == 3 && value(ids[2], frame) == 9 && value(counts[0], frame) == 3 && value(scans[0], frame) == 70000 & 0xFFFF, "numbers, count, time")
check(value(xs[0], frame) == 8192 && value(ys[0], frame) == 16384 && value(xs[1], frame) == 32767 && value(ys[1], frame) == 0, "places")
check(TouchscreenReports.units(-1) == 0 && TouchscreenReports.units(2) == 32767 && TouchscreenReports.units(.nan) == 0, "a place is held to the display")
check(TouchscreenReports.feature == [2, 10], "ten at once")

// MARK: Whether there can be a touchscreen

let uuidA = "37D8832A-2D66-02CA-B9F7-8F30A301B230", uuidB = "00000000-0000-0000-0000-0000000000B2"
func target(_ uuid: String = uuidA, x: Double = 0, y: Double = 0, w: Double = 1600, h: Double = 1000) -> P.Target {
    P.Target(displayID: 7, uuid: uuid, bounds: CGRect(x: x, y: y, width: w, height: h))
}
let good = P.Mac(on: true, macOS: (27, 3), entitled: true, accessibility: true, lock: .unlocked, dark: false)
func why(_ change: (inout P.Mac) -> Void = { _ in }, shown: Bool = true, on t: P.Target? = target(), refused: Set<String> = []) -> P.No? {
    var m = good; change(&m)
    return P.why(m, shown: shown, target: t, refused: refused)
}
check(P.Mac().on == false, "nothing before its switch is read")
check(why() == nil, "all there: it can")
check(why { $0.on = false } == .off, "off")
for (v, no) in [((27, 2), P.No.oldMacOS), ((26, 9), .oldMacOS), ((27, 3), nil), ((27, 4), nil), ((28, 0), nil)] as [((Int, Int), P.No?)] { check(why { $0.macOS = v } == no, "macOS \(v)") }
check(why { $0.entitled = false } == .notApproved, "no approval")
check(why { $0.accessibility = false } == .noAccessibility, "no Accessibility")
check(why { $0.lock = .screenLocked } == nil && why { $0.lock = .offConsole } == .otherUser, "at this Mac's lock screen too (Noah, 2026-12-25); never for another user")
check(why { $0.lock = .offConsole; $0.lockRead = false } == .lockUnread && why { $0.lockRead = false } == .lockUnread && P.Mac().lockRead, "as Sill opens the lock is not read yet: no other user")
check(P.No.lockUnread.words.contains("has read whether this Mac is locked") && !P.No.lockUnread.words.contains("user"), "and the log says that")
check(why { $0.dark = true } == .darkened, "not while Sill keeps the screen dark")
check(why(shown: false) == .nothingShown && why(on: nil) == .noDisplay, "nothing shown; on no display")
check(why(on: target("not one")) == .noDisplay && why(on: target(w: 0)) == .noDisplay && why(on: target(h: 0)) == .noDisplay, "a display with no usable label or no size")
var turned = target(); turned.rotation = 90
check(why(on: turned) == .turned, "a turned display"); turned.rotation = 360
check(why(on: turned) == nil, "a whole turn is none")
check(why(refused: [uuidA]) == .refused && why(refused: [uuidB]) == nil, "refused for that display alone")
check(why { $0.on = false; $0.entitled = false; $0.lock = .screenLocked } == .off && why({ $0.lock = .offConsole }, shown: false) == .otherUser && why({ $0.lock = .screenLocked }, shown: false) == .nothingShown, "the first reason said")
for no in P.No.allCases where ![.off, .lockUnread, .otherUser, .nothingShown].contains(no) { check(no.words.contains("Direct Touch"), "\(no) says what devices use") }

// Whether devices are offered it at all: their third choice under Touch Mode.
check(P.offered(on: true, macOS: (27, 3), entitled: true) && P.offered(on: true, macOS: (28, 0), entitled: true), "the switch on, macOS 27.3 or later, Apple's approval: offered")
check(!P.offered(on: false, macOS: (27, 3), entitled: true), "the switch off: devices hear nothing of it")
check(!P.offered(on: true, macOS: (27, 2), entitled: true) && !P.offered(on: true, macOS: (26, 9), entitled: true), "an older macOS: nothing, though the switch is saved on")
check(!P.offered(on: true, macOS: (27, 3), entitled: false), "a version of Sill without Apple's approval: nothing")
// The hidden switch of the test builds, taken over once.
typealias S = NativeTouchSettings
check(S.formerKey == "SillNativeTouch" && S.pointerKey == "SillNativeTouchPointer", "the hidden switch's key, forgotten; the pointer's stays")
check(S.toSave(former: true, saved: nil) == true && S.toSave(former: false, saved: nil) == false, "what the hidden switch said becomes the switch's")
check(S.toSave(former: nil, saved: nil) == nil, "never set: nothing saved, so the default counts")
check(S.toSave(former: false, saved: true) == nil && S.toSave(former: true, saved: false) == nil, "the switch in Settings wins")

// MARK: Where a finger lands

func near(_ a: (x: Double, y: Double)?, _ x: Double, _ y: Double) -> Bool { a.map { abs($0.x - x) < 1e-9 && abs($0.y - y) < 1e-9 } ?? false }
let whole = target()
check(near(P.place(x: 0.25, y: 0.75, in: whole.bounds, on: whole, landing: true), 0.25, 0.75), "the whole display: the same fractions")
let second = target(x: -1920, y: 200, w: 1920, h: 1080)
check(near(P.place(x: 0.5, y: 1, in: second.bounds, on: second, landing: true), 0.5, 1), "a display left of the main one")
let window = CGRect(x: 400, y: 100, width: 800, height: 500)
check(near(P.place(x: 0, y: 0, in: window, on: whole, landing: true), 0.25, 0.1) && near(P.place(x: 1, y: 1, in: window, on: whole, landing: true), 0.75, 0.6), "a window's corners on its display")
let over = CGRect(x: 1200, y: 0, width: 800, height: 1000)
check(P.place(x: 0.9, y: 0.5, in: over, on: whole, landing: true) == nil, "a finger landing on the part past the edge is on no display")
check(near(P.place(x: 0.9, y: 0.5, in: over, on: whole, landing: false), 1, 0.5), "one moving there is held to the edge")
check(P.place(x: 0.5, y: 0.5, in: .null, on: whole, landing: false) == nil && P.place(x: 0.5, y: 0.5, in: .zero, on: whole, landing: false) == nil, "no rectangle, no place")
check(near(P.place(x: .nan, y: 7, in: whole.bounds, on: whole, landing: true), 0, 1), "a fraction is held to the frame")
// The device's side of it, at every zoom and either way up: the point under the finger, taken through the zoom and the
// picture's bars as InputOverlayView.normalized does, is the same point of the display.
for (pane, video) in [(CGSize(width: 1180, height: 820), CGSize(width: 3200, height: 2000)), (CGSize(width: 820, height: 1180), CGSize(width: 3200, height: 2000)),
                      (CGSize(width: 402, height: 874), CGSize(width: 1000, height: 2100))] {
    let scale = min(pane.width / video.width, pane.height / video.height)
    let shown = CGRect(x: (pane.width - video.width * scale) / 2, y: (pane.height - video.height * scale) / 2, width: video.width * scale, height: video.height * scale)
    for zoom in [1.0, 1.7, 5.0] {
        for spot in [(0.1, 0.2), (0.5, 0.5), (0.93, 0.61)] {
            let offset = CGPoint(x: -0.31 * pane.width * (zoom - 1), y: -0.44 * pane.height * (zoom - 1))
            let glass = CGPoint(x: (shown.minX + spot.0 * shown.width) * zoom + offset.x, y: (shown.minY + spot.1 * shown.height) * zoom + offset.y)
            let flat = CGPoint(x: (glass.x - offset.x) / zoom, y: (glass.y - offset.y) / zoom)
            let sent = F(id: 1, x: (flat.x - shown.minX) / shown.width, y: (flat.y - shown.minY) / shown.height)
            let at = P.place(x: sent.x, y: sent.y, in: whole.bounds, on: whole, landing: true)!
            check(abs(at.x - spot.0) < 1e-5 && abs(at.y - spot.1) < 1e-5, "\(pane) at \(zoom): \(at) for \(spot)")
        }
    }
}
var wide = target(); wide.pixels = CGSize(width: 1600, height: 1000); wide.backing = CGSize(width: 3200, height: 4000)
check(P.extent(wide).x == 0.5 && P.extent(wide).y == 0.25 && P.extent(target()) == (1, 1), "how much of its backing a virtual display uses")
wide.backing = CGSize(width: 800, height: 800)
check(P.extent(wide) == (1, 1), "never more than all of it")
wide.backing = CGSize(width: 3200, height: 4000)
check(near(P.place(x: 1, y: 1, in: wide.bounds, on: wide, landing: true, spansBacking: true), 0.5, 0.25), "scaled to it, if macOS lays the touchscreen over all of it")
check(!P.spansBacking && near(P.place(x: 1, y: 1, in: wide.bounds, on: wide, landing: true), 1, 1), "which waits for the test: not scaled now")

// MARK: The touchscreen and the fingers, step by step

final class Peer {}
let a = Peer(), b = Peer()
let A = ObjectIdentifier(a), B = ObjectIdentifier(b)
func ready(_ t: P.Target = target()) -> NativeTouchState {
    var s = NativeTouchState()
    _ = s.update(good); _ = s.update(shown: true, target: t); _ = s.asks(true, A); _ = s.made(t, taken: true, at: 1)
    return s
}
func reports(_ e: [E]) -> [[R]] { e.compactMap { if case .report(let r) = $0 { return r }; return nil } }
func said(_ e: [E]) -> [Int] { e.compactMap { if case .say(let v) = $0 { return v }; return nil } }
func lines(_ e: [E]) -> [String] { e.compactMap { if case .line(let l) = $0 { return l }; return nil } }
let full = target().bounds

var s = NativeTouchState()
check(s.update(shown: true, target: target()).isEmpty && s.asks(true, A).isEmpty && s.said == 0, "off: nothing is made, said or logged")
s = NativeTouchState()
check(said(s.update(good)).isEmpty, "on, nothing shown yet")
check(s.update(shown: true, target: target()) == [.say(1)], "a display shown: it can, and nothing is made before a device asks")
check(s.asks(true, A) == [.make(target())] && s.screen == .making(target().key), "a device asks: made, for that display")
check(s.asks(true, B).isEmpty, "a second one asks: the same touchscreen")
var e = s.made(target(), taken: true, at: 1)
check(said(e) == [2] && s.isReady, "macOS took it: ready")
check(s.asks(false, B).isEmpty && s.isReady, "one leaves it: it stays for the other")
e = s.asks(false, A)
check(e == [.remove, .say(1)] && s.screen == .none, "the last leaves it: removed")

// What the log says as the touchscreen goes, and as a device asks (2026-12-28: a tap after 04:39:45 came as a click, and nothing said why).
check(s.removedLine == "Native Touch: the touchscreen is gone: no device asks for it now.", "the last device left it: \(s.removedLine ?? "nothing")")
s = ready(); check(s.removedLine == nil, "it is there: nothing")
_ = s.update(shown: true, target: target(uuidB)); check(s.removedLine == nil && s.screen == .making(target(uuidB).key), "another is being made: its own line follows")
s = ready(); _ = s.update(shown: false, target: nil)
check(s.removedLine == "Native Touch: the touchscreen is gone: nothing is shown to a device.", "nothing shown: \(s.removedLine ?? "nothing")")
do { var dark = good; dark.dark = true; s = ready(); let e = s.update(dark); check(lines(e) == ["Native Touch: " + P.No.darkened.words] && s.removedLine == nil, "why it cannot be has its line already") }
s = ready(); _ = s.quit(); check(s.removedLine == "Native Touch: the touchscreen is gone: Sill quits.", "quit")
check(P.asks(true, device: "My iPhone") == "Native Touch: My iPhone asks for it." && P.asks(false, device: "a device").hasPrefix("Native Touch: a device no longer asks for it: another Touch Mode"), "who asks, and who no longer does")

// Refused: Direct Touch, said once, never tried again for that display until the switch is turned off and on.
s = NativeTouchState(); _ = s.update(good); _ = s.update(shown: true, target: target()); _ = s.asks(true, A)
e = s.made(target(), taken: false, at: 1)
check(e.contains(.remove) && said(e) == [0] && lines(e) == ["Native Touch: " + P.No.refused.words], "turned away: removed, not now, and why")
check(s.asks(false, A).isEmpty && s.asks(true, A).isEmpty, "not tried again for that display")
e = s.update(shown: true, target: target(uuidB))
check(e.contains(.make(target(uuidB))) && said(e) == [1], "another display is another question")
var off = good; off.on = false
_ = s.update(off); _ = s.update(shown: true, target: target())
check(s.asking.isEmpty, "off: no device asks any more")
check(s.update(good) == [.say(1)] && s.asks(true, A) == [.make(target())], "turned off and on: a device asks again, and macOS is asked afresh")
s = ready(); e = s.update(off)
check(e == [.remove, .line("Native Touch: off."), .say(0)] && s.asks(false, A).isEmpty && s.update(good) == [.say(1)], "turned off while it is used: removed; on again, not made before a device asks")
s = NativeTouchState(); _ = s.update(good); _ = s.update(shown: true, target: target(uuidB))
check(s.made(target(uuidB), taken: true, at: 1).isEmpty, "an answer about a display no longer shown is no answer")
s = ready(); _ = s.update(shown: true, target: target(uuidB))
check(s.made(target(), taken: true, at: 1).isEmpty && s.made(target(), taken: false, at: 1).isEmpty && s.refused.isEmpty && s.screen == .making(target(uuidB).key),
      "nor is a late one about the display before, while the next one's touchscreen is being made")
s = ready(); var again = target(); again.displayID = 8
check(s.update(shown: true, target: again) == [.remove, .make(again), .say(1)], "the same label on another display (Sill's own, made again): another touchscreen")

// Fingers: down, moving, up.
s = ready()
check(reports(s.took([F(id: 1, x: 0.5, y: 0.5)], from: A, in: full, at: 1)) == [[R(id: 1, x: 0.5, y: 0.5)]], "a finger down")
check(s.took([F(id: 1, x: 0.5, y: 0.5)], from: A, in: full, at: 1.1).isEmpty, "the same again: no report")
check(reports(s.took([F(id: 1, x: 0.6, y: 0.5), F(id: 2, x: 0.1, y: 0.1)], from: A, in: full, at: 1.2)) == [[R(id: 1, x: 0.6, y: 0.5), R(id: 2, x: 0.1, y: 0.1)]], "one moves, one lands: one report")
check(reports(s.took([F(id: 1, x: 0.6, y: 0.5, end: F.up), F(id: 2, x: 0.1, y: 0.1)], from: A, in: full, at: 1.3)) == [[R(id: 1, x: 0.6, y: 0.5, state: .lifted), R(id: 2, x: 0.1, y: 0.1)]], "one lifts")
check(s.owner == A && s.down.count == 1, "the other stays")
e = s.took([F(id: 2, x: 0.1, y: 0.1, end: F.cancel)], from: A, in: full, at: 1.4)
check(reports(e) == [[R(id: 2, x: 0.1, y: 0.1, state: .cancelled)], [R(id: 2, x: 0.1, y: 0.1, state: .lifted)]], "taken back: a cancel, then its lift")
check(s.owner == nil && s.down.isEmpty, "nobody's")
check(s.took([F(id: 5, x: 0.1, y: 0.1, end: F.up)], from: A, in: full, at: 1.5).isEmpty, "a lift of one never down is nothing")
// One lifting beside one taken back is lifted once.
_ = s.took([F(id: 1, x: 0, y: 0), F(id: 2, x: 0.5, y: 0.5), F(id: 3, x: 1, y: 1)], from: A, in: full, at: 2)
e = s.took([F(id: 1, x: 0, y: 0, end: F.up), F(id: 2, x: 0.5, y: 0.5, end: F.cancel), F(id: 3, x: 1, y: 1)], from: A, in: full, at: 2.1)
check(reports(e) == [[R(id: 1, x: 0, y: 0, state: .lifted), R(id: 2, x: 0.5, y: 0.5, state: .cancelled), R(id: 3, x: 1, y: 1)],
                     [R(id: 2, x: 0.5, y: 0.5, state: .lifted), R(id: 3, x: 1, y: 1)]], "a lift, a cancel and one that stays")
e = s.took([], from: A, in: full, at: 2.2)
check(reports(e).first == [R(id: 3, x: 1, y: 1, state: .cancelled)] && s.down.isEmpty, "one no longer named is taken back, never a tap")

// Off the display's edge.
s = ready()
check(s.took([F(id: 1, x: 0.9, y: 0.5)], from: A, in: over, at: 1).isEmpty, "landed past the edge: nothing")
check(s.took([F(id: 1, x: 0.1, y: 0.5)], from: A, in: over, at: 1.1).isEmpty, "nor as it slides on")
_ = s.took([F(id: 1, x: 0.1, y: 0.5, end: F.up)], from: A, in: over, at: 1.2)
check(!s.took([F(id: 1, x: 0.1, y: 0.5)], from: A, in: over, at: 1.3).isEmpty, "a new finger of that number is one")

// What changes under a finger: taken back, and that finger is none until it has left.
func under(_ what: String, _ change: (inout NativeTouchState) -> [E], stays: Bool = false, line: Int = #line) {
    var s = ready()
    _ = s.took([F(id: 1, x: 0.5, y: 0.5)], from: A, in: full, at: 1)
    let e = change(&s)
    check(Array(reports(e).prefix(2)) == [[R(id: 1, x: 0.5, y: 0.5, state: .cancelled)], [R(id: 1, x: 0.5, y: 0.5, state: .lifted)]] && s.down.isEmpty, "\(what): taken back", line: line)
    if let gone = e.firstIndex(of: .remove) {
        check(e.prefix(gone).filter { if case .report = $0 { return true }; return false }.count == 2, "\(what): before the touchscreen goes", line: line)
        check(!stays, "\(what): it goes", line: line)
    } else { check(stays, "\(what): it stays", line: line) }
}
under("another display", { $0.update(shown: true, target: target(uuidB)) })
under("the display's new size", { $0.update(shown: true, target: target(w: 1200)) }, stays: true)
under("another window on it", { $0.sourceChanged() }, stays: true)
under("nothing shown", { $0.update(shown: false, target: nil) })
under("a lock", { var m = good; m.lock = .screenLocked; return $0.update(m) }, stays: true)
do {   // At the lock screen (Noah, 2026-12-25): the touchscreen is there, a finger lands, and the unlock takes it back.
    var s = ready(); var m = good; m.lock = .screenLocked
    _ = s.update(m)
    check(s.isReady && s.why == nil, "locked: the touchscreen stays")
    check(reports(s.took([F(id: 1, x: 0.5, y: 0.5)], from: A, in: full, at: 1)).count == 1 && s.down.count == 1, "a finger lands at the lock screen")
    let e = s.update(good)
    check(Array(reports(e).prefix(2)) == [[R(id: 1, x: 0.5, y: 0.5, state: .cancelled)], [R(id: 1, x: 0.5, y: 0.5, state: .lifted)]] && s.down.isEmpty && !e.contains(.remove) && s.isReady,
          "an unlock: taken back, and the touchscreen stays")
}
under("another user", { var m = good; m.lock = .offConsole; return $0.update(m) })
under("Darken", { var m = good; m.dark = true; return $0.update(m) })
under("the switch", { $0.update(off) })
under("Accessibility taken away", { var m = good; m.accessibility = false; return $0.update(m) })
under("the device's Touch Mode", { $0.asks(false, A) })
under("the device gone", { $0.gone(A) })
under("the device not among those there", { $0.keep([]) })
// While another device still asks, the touchscreen stays, and the one that leaves or changes its mode has its fingers taken
// back all the same (the mutants' first run, 2026-12-25: without these two a finger could stay down on the Mac).
under("the device's Touch Mode, another still asking", { _ = $0.asks(true, B); return $0.asks(false, A) }, stays: true)
under("the device gone, another still asking", { _ = $0.asks(true, B); return $0.gone(A) }, stays: true)
under("Sill quits", { $0.quit() })
under("its silence", { $0.tick(at: 1 + NativeTouch.silence) }, stays: true)
under("a wake", { $0.bar(A) }, stays: true)

s = ready()
_ = s.took([F(id: 1, x: 0.5, y: 0.5)], from: A, in: full, at: 1)
_ = s.sourceChanged()
check(s.took([F(id: 1, x: 0.6, y: 0.5)], from: A, in: full, at: 1.1).isEmpty, "still on the glass: nothing on the new picture")
check(s.took([F(id: 1, x: 0.6, y: 0.5, end: F.up)], from: A, in: full, at: 1.2).isEmpty, "its lift is no tap there")
check(!s.took([F(id: 2, x: 0.6, y: 0.5)], from: A, in: full, at: 1.3).isEmpty, "the next finger is one")
check(s.tick(at: 1.3 + NativeTouch.silence - 0.05).isEmpty && !s.down.isEmpty, "a short quiet changes nothing")
_ = s.took([F(id: 2, x: 0.6, y: 0.5)], from: A, in: full, at: 1.9)
check(s.tick(at: 2.1).isEmpty, "the same fingers again keep it")

// One device's fingers at a time.
s = ready(); _ = s.asks(true, B)
_ = s.took([F(id: 1, x: 0.5, y: 0.5)], from: A, in: full, at: 1)
check(s.took([F(id: 1, x: 0.1, y: 0.1)], from: B, in: full, at: 1.1).isEmpty && s.owner == A, "a second device's finger waits its turn")
_ = s.took([F(id: 1, x: 0.5, y: 0.5, end: F.up)], from: A, in: full, at: 1.2)
check(s.took([F(id: 1, x: 0.2, y: 0.1)], from: B, in: full, at: 1.3).isEmpty, "and is none until it has left")
_ = s.took([], from: B, in: full, at: 1.4)
check(!s.took([F(id: 1, x: 0.2, y: 0.1)], from: B, in: full, at: 1.5).isEmpty && s.owner == B, "then it is")
check(s.gone(A).isEmpty && !s.down.isEmpty, "another's going changes nothing for it")

// Fingers before it is ready.
s = NativeTouchState(); _ = s.update(good); _ = s.update(shown: true, target: target()); _ = s.asks(true, A)
check(s.took([F(id: 1, x: 0.5, y: 0.5)], from: A, in: full, at: 1).isEmpty && s.down.isEmpty, "before macOS took it: no report")
check(reports(s.made(target(), taken: true, at: 1.05)) == [[R(id: 1, x: 0.5, y: 0.5)]] && s.owner == A, "and once it did, the finger that waited")
check(reports(s.took([F(id: 1, x: 0.5, y: 0.5, end: F.up)], from: A, in: full, at: 1.1)) == [[R(id: 1, x: 0.5, y: 0.5, state: .lifted)]], "whose lift is a tap's")

// The picture's display changed and a landing is the first to notice (2026-12-26): the finger waits for the new touchscreen.
let there = target(uuidB, x: -1920, y: 0, w: 1920, h: 1080)
func making(_ line: Int = #line) -> NativeTouchState {
    var s = ready()
    check(s.update(shown: true, target: there).contains(.make(there)), "another display: another touchscreen", line: line)
    check(s.took([F(id: 1, x: 0.5, y: 0.5)], from: A, in: there.bounds, at: 1).isEmpty && s.down.isEmpty, "the landing waits", line: line)
    return s
}
s = making()
check(reports(s.made(there, taken: true, at: 1.05)) == [[R(id: 1, x: 0.5, y: 0.5)]], "the first touch after the display changed is not lost")
s = making()
_ = s.took([F(id: 1, x: 0.6, y: 0.5)], from: A, in: there.bounds, at: 1.02)
_ = s.took([F(id: 1, x: 0.7, y: 0.5)], from: A, in: there.bounds, at: 1.03)
check(s.waiting?.frames.count == 2, "of moves the newest alone")
_ = s.took([F(id: 1, x: 0.7, y: 0.5, end: F.up)], from: A, in: there.bounds, at: 1.04)
_ = s.took([F(id: 2, x: 0.1, y: 0.1)], from: A, in: there.bounds, at: 1.05)
check(reports(s.made(there, taken: true, at: 1.1)) == [[R(id: 1, x: 0.5, y: 0.5)], [R(id: 1, x: 0.7, y: 0.5)], [R(id: 1, x: 0.7, y: 0.5, state: .lifted)], [R(id: 2, x: 0.1, y: 0.1)]],
      "all of it in its order: where it landed, where it went, its lift, the next finger")
check(s.waiting == nil && s.down.count == 1, "and nothing waits any more")
// A pinch: the second finger lands a moment after the first, and moves before the touchscreen is there.
s = making()
_ = s.took([F(id: 1, x: 0.5, y: 0.5), F(id: 2, x: 0.2, y: 0.2)], from: A, in: there.bounds, at: 1.01)
_ = s.took([F(id: 1, x: 0.6, y: 0.5), F(id: 2, x: 0.3, y: 0.2)], from: A, in: there.bounds, at: 1.02)
_ = s.took([F(id: 1, x: 0.7, y: 0.5), F(id: 2, x: 0.4, y: 0.2)], from: A, in: there.bounds, at: 1.03)
check(reports(s.made(there, taken: true, at: 1.05)) == [[R(id: 1, x: 0.5, y: 0.5)], [R(id: 1, x: 0.5, y: 0.5), R(id: 2, x: 0.2, y: 0.2)], [R(id: 1, x: 0.7, y: 0.5), R(id: 2, x: 0.4, y: 0.2)]],
      "each finger lands where it landed, and of moves the newest alone")
s = making()
check(reports(s.made(there, taken: true, at: 1 + NativeTouchState.patience + 0.01)).isEmpty && s.took([F(id: 1, x: 0.5, y: 0.5)], from: A, in: there.bounds, at: 1.6).isEmpty, "too long: none, nor what is left of it")
_ = s.took([F(id: 1, x: 0.5, y: 0.5, end: F.up)], from: A, in: there.bounds, at: 1.7)
check(!s.took([F(id: 2, x: 0.5, y: 0.5)], from: A, in: there.bounds, at: 1.8).isEmpty, "the next finger is one")
s = making()
_ = s.took([F(id: 1, x: 0.5, y: 0.5)], from: A, in: there.bounds, at: 1 + NativeTouchState.patience + 0.1)
check(s.waiting == nil && reports(s.made(there, taken: true, at: 1.7)).isEmpty, "a finger that rests past it waits no more")
check(s.took([F(id: 1, x: 0.6, y: 0.5)], from: A, in: there.bounds, at: 1.8).isEmpty && s.down.isEmpty, "and lands no more as it moves, though the touchscreen is there now")
s = making(); _ = s.asks(true, B)
check(s.took([F(id: 1, x: 0.2, y: 0.2)], from: B, in: there.bounds, at: 1.01).isEmpty && reports(s.made(there, taken: true, at: 1.05)) == [[R(id: 1, x: 0.5, y: 0.5)]], "one device's fingers wait")
check(s.took([F(id: 1, x: 0.3, y: 0.2)], from: B, in: there.bounds, at: 1.1).isEmpty, "the other's are none until they have left")
// What changes while it waits: it goes nowhere, and a finger still down is none until it has left.
func waits(_ what: String, _ change: (inout NativeTouchState) -> [E], line: Int = #line) {
    var s = making()
    var e = change(&s)
    e += s.update(good) + s.update(shown: true, target: there) + s.asks(true, B) + s.made(there, taken: true, at: 1.1)
    check(reports(e).isEmpty && s.waiting == nil && s.isReady, "\(what), while it waits: no touch", line: line)
}
waits("another window", { $0.sourceChanged() })
waits("another display", { $0.update(shown: true, target: target()) })
waits("a lock", { var m = good; m.lock = .screenLocked; return $0.update(m) })
waits("the switch", { $0.update(off) })
waits("the device's Touch Mode, another still asking", { _ = $0.asks(true, B); return $0.asks(false, A) })
waits("the device gone, another still asking", { _ = $0.asks(true, B); return $0.gone(A) })
waits("the device not among those there", { _ = $0.asks(true, B); return $0.keep([B]) })
waits("a wake", { $0.bar(A) })
s = making(); _ = s.asks(true, B); _ = s.asks(false, A)
_ = s.took([F(id: 1, x: 0.5, y: 0.5, end: F.up)], from: A, in: there.bounds, at: 1.01)
_ = s.took([F(id: 2, x: 0.5, y: 0.5)], from: A, in: there.bounds, at: 1.02)
check(s.waiting?.session == A, "fingers wait though their device no longer asks")
_ = s.keep([B])
check(s.waiting == nil, "and go with it")
s = making(); _ = s.sourceChanged(); _ = s.made(there, taken: true, at: 1.1)
check(s.took([F(id: 1, x: 0.5, y: 0.5)], from: A, in: there.bounds, at: 1.2).isEmpty, "still on the glass: none")
s = making()
check(reports(s.made(there, taken: false, at: 1.1)).isEmpty && s.waiting == nil && s.why == .refused, "macOS refused it: Direct Touch from the next finger")
_ = s.took([F(id: 1, x: 0.5, y: 0.5, end: F.up)], from: A, in: there.bounds, at: 1.2)

s = NativeTouchState(); _ = s.update(good); _ = s.update(shown: true, target: target()); _ = s.asks(true, A)
check(s.took([F(id: 1, x: 0.5, y: 0.5, end: F.up)], from: A, in: full, at: 1).isEmpty && s.waiting == nil, "a lift alone waits for nothing")
_ = s.took([F(id: 1, x: 0.5, y: 0.6)], from: A, in: full, at: 1); _ = s.sourceChanged()
_ = s.asks(false, A); _ = s.asks(true, A); _ = s.made(target(), taken: true, at: 1)
check(!s.took([F(id: 1, x: 0.5, y: 0.6)], from: A, in: full, at: 1.2).isEmpty, "a device that asks afresh starts clean")

// The log: each reason once, with the switch on.
s = NativeTouchState()
var old = good; old.macOS = (26, 0)
check(lines(s.update(old)) == ["Native Touch: " + P.No.oldMacOS.words], "an older macOS says so")
check(lines(s.update(shown: true, target: target())).isEmpty, "once")
check(lines(s.update(off)) == ["Native Touch: off."], "turned off")
s = ready(); check(lines(s.update(shown: false, target: nil)).isEmpty, "nothing shown is no line")
s = NativeTouchState()
var opening = good; opening.lock = .offConsole; opening.lockRead = false
check(lines(s.update(opening)) == ["Native Touch: " + P.No.lockUnread.words] && s.update(good).isEmpty, "as Sill opens: the lock not read, then nothing more to say")
s = NativeTouchState(); _ = s.update(opening); opening.lockRead = true
check(lines(s.update(opening)) == ["Native Touch: " + P.No.otherUser.words], "the lock read, and another user is there after all")

// MARK: The device's fingers

check(!NativeTouchStroke.begins(mode: .native, mac: 1) && !NativeTouchStroke.begins(mode: .native, mac: nil) && NativeTouchStroke.begins(mode: .native, mac: 2)
      && !NativeTouchStroke.begins(mode: .direct, mac: 2) && !NativeTouchStroke.begins(mode: .trackpad, mac: 2), "fingers only where the touchscreen is there")
check(NativeTouchStroke.asks(mode: .native, mac: 0, connected: true, inFront: true) && !NativeTouchStroke.asks(mode: .native, mac: nil, connected: true, inFront: true)
      && !NativeTouchStroke.asks(mode: .direct, mac: 2, connected: true, inFront: true) && !NativeTouchStroke.asks(mode: .native, mac: 2, connected: false, inFront: true)
      && !NativeTouchStroke.asks(mode: .native, mac: 2, connected: true, inFront: false), "asked for only while chosen, connected and in front")
var stroke = NativeTouchStroke()
check(stroke.landed(40, at: nil) == nil && stroke.isEmpty, "landed beside the picture: none")
check(stroke.moved([40: (0.5, 0.5)]) == nil && stroke.left(40, cancelled: false) == nil, "nor as it moves on or leaves")
check(stroke.landed(41, at: (0.1, 0.2)) == [F(id: 1, x: 0.1, y: 0.2)], "the first")
check(stroke.landed(42, at: (0.3, 0.4)) == [F(id: 1, x: 0.1, y: 0.2), F(id: 2, x: 0.3, y: 0.4)], "the second, with the first")
check(stroke.moved([42: (0.3, 0.4)]) == nil, "not moved: nothing")
check(stroke.moved([42: (0.5, 0.4)]) == [F(id: 1, x: 0.1, y: 0.2), F(id: 2, x: 0.5, y: 0.4)], "a move says both")
check(stroke.left(41, cancelled: false) == [F(id: 1, x: 0.1, y: 0.2, end: F.up), F(id: 2, x: 0.5, y: 0.4)], "one lifts")
check(stroke.landed(43, at: (0, 0))?.map(\.id) == [2, 3], "the next takes a new number, not the one just left")
check(stroke.left(42, cancelled: true)?.first?.end == F.cancel && stroke.left(43, cancelled: false)?.count == 1 && stroke.isEmpty, "taken back; and the last")
stroke = NativeTouchStroke()
for n in 0..<10 { check(stroke.landed(n, at: (0.5, 0.5))?.count == n + 1, "finger \(n + 1)") }
check(stroke.landed(10, at: (0.5, 0.5)) == nil && stroke.fingers.map(\.id) == Array(1...10), "ten at most")
check(TouchFrame(touches: stroke.fingers).checked() != nil, "and the Mac takes them")
_ = stroke.left(4, cancelled: false)
check(stroke.landed(11, at: (0.1, 0.1))?.map(\.id) == Array(1...10), "a number left is used again when it is the only one")

// A Debug build's line about a touch, and why one is not native: the two agree with `begins`.
for mode in [TouchMode.direct, .trackpad, .native] { for mac in [nil, 0, 1, 2] {
    check((NativeTouchStroke.whyNot(mode: mode, mac: mac) == nil) == NativeTouchStroke.begins(mode: mode, mac: mac), "why not, \(mode) \(String(describing: mac))")
} }
check(NativeTouchStroke.whyNot(mode: .native, mac: 1) == "the Mac's touchscreen is not there yet" && NativeTouchStroke.whyNot(mode: .native, mac: 0) == "the Mac says not now"
      && NativeTouchStroke.whyNot(mode: .native, mac: nil) == "this Mac has no Native Touch" && NativeTouchStroke.whyNot(mode: .direct, mac: 2) == "Touch Mode is Direct Touch", "each its own reason")
check(NativeTouchStroke.line(whyNot: nil, at: (0.42, 0.31), cancelled: false, seconds: 0.083, keyboard: true, top: -230)
      == "picture: a touch native at 0.42,0.31, lifted after 83 ms; keyboard up, picture's top at -230", "a tap's line")
check(NativeTouchStroke.line(whyNot: "the Mac says not now", at: nil, cancelled: true, seconds: 1, keyboard: false, top: 0)
      == "picture: a touch not native (the Mac says not now) off the picture, CANCELLED by iOS after 1000 ms; keyboard down, picture's top at 0", "a cancelled one's")

// The two together: a stroke through a move of the network ends clean on the Mac whatever is lost of its moves.
s = ready(); stroke = NativeTouchStroke()
_ = s.took(stroke.landed(1, at: (0.2, 0.2))!, from: A, in: full, at: 1)
_ = stroke.moved([1: (0.4, 0.4)])           // lost
e = s.took(stroke.left(1, cancelled: false)!, from: A, in: full, at: 1.2)
check(reports(e) == [[R(id: 1, x: 0.4, y: 0.4, state: .lifted)]] && s.down.isEmpty, "a move lost: lifted where it was")

// MARK: A touch the device cancelled, and the log's counts

func cancelled(_ e: [E]) -> Int { e.filter { if case .cancelled(A) = $0 { return true }; return false }.count }
s = ready()
_ = s.took([F(id: 1, x: 0.5, y: 0.5)], from: A, in: full, at: 1)
e = s.took([F(id: 1, x: 0.5, y: 0.5, end: F.cancel)], from: A, in: full, at: 1.1)
check(cancelled(e) == 1 && reports(e).count == 2, "a touch its device cancelled is said once, after its two reports")
_ = s.took([F(id: 2, x: 0.5, y: 0.5)], from: A, in: full, at: 2)
check(cancelled(s.took([F(id: 2, x: 0.5, y: 0.5, end: F.up)], from: A, in: full, at: 2.1)) == 0, "a tap is not one, nor is the next after a cancel")
_ = s.took([F(id: 3, x: 0.5, y: 0.5), F(id: 4, x: 0.6, y: 0.5)], from: A, in: full, at: 3)
check(cancelled(s.took([F(id: 3, x: 0.5, y: 0.5, end: F.up), F(id: 4, x: 0.6, y: 0.5)], from: A, in: full, at: 3.1)) == 0
      && cancelled(s.took([F(id: 4, x: 0.6, y: 0.5, end: F.cancel)], from: A, in: full, at: 3.2)) == 0, "one of two lifted: not all of it")
_ = s.took([F(id: 5, x: 0.5, y: 0.5), F(id: 6, x: 0.6, y: 0.5)], from: A, in: full, at: 4)
check(cancelled(s.took([F(id: 5, x: 0.5, y: 0.5, end: F.cancel), F(id: 6, x: 0.6, y: 0.5)], from: A, in: full, at: 4.1)) == 0
      && cancelled(s.took([F(id: 6, x: 0.6, y: 0.5, end: F.cancel)], from: A, in: full, at: 4.2)) == 1, "both, one after the other: said at the last")
_ = s.took([F(id: 7, x: 0.5, y: 0.5)], from: A, in: full, at: 5)
check(cancelled(s.took([], from: A, in: full, at: 5.1)) == 0, "a finger no longer named is not the device's cancel")
_ = s.took([F(id: 8, x: 0.5, y: 0.5)], from: A, in: full, at: 6)
check(cancelled(s.sourceChanged()) == 0 && cancelled(s.took([F(id: 8, x: 0.5, y: 0.5, end: F.cancel)], from: A, in: full, at: 6.1)) == 0, "nor is what the Mac took back")
check(cancelled(s.took([F(id: 9, x: 0.5, y: 0.5, end: F.cancel)], from: A, in: full, at: 7)) == 0, "nor one that never was on the touchscreen")

var tally = NativeTouchTally()
func counts(_ r: [R]) -> [Int] { let n = tally.took(r); return [n.landed, n.lifted, n.cancelled] }
check(counts([R(id: 1, x: 0, y: 0)]) == [1, 0, 0] && counts([R(id: 1, x: 0.1, y: 0), R(id: 2, x: 0, y: 0)]) == [1, 0, 0], "each finger lands once")
check(counts([R(id: 1, x: 0.1, y: 0, state: .lifted), R(id: 2, x: 0, y: 0)]) == [0, 1, 0], "one lifts")
check(counts([R(id: 2, x: 0, y: 0, state: .cancelled)]) == [0, 0, 1] && counts([R(id: 2, x: 0, y: 0, state: .lifted)]) == [0, 0, 0], "a cancel is no lift")
check(counts([R(id: 2, x: 0, y: 0)]) == [1, 0, 0], "and its number lands again")

// MARK: A finger at a window's top (NativeTouchTitleBar): the hidden choices, the strip, the click, the cure's place

typealias Top = NativeTouchTitleBar
check(Top.Choice() == Top.Choice(way: .touch, points: 52, cure: .off) && Top.Choice.read(way: nil, points: 0, cure: nil) == Top.Choice(), "nothing set: as before, a touch and no cure")
check(Top.Choice.read(way: "click", points: 40, cure: "activate") == Top.Choice(way: .click, points: 40, cure: .activate) && Top.Choice.read(way: "touch", points: 200, cure: "click") == Top.Choice(way: .touch, points: 200, cure: .click), "each choice read")
check(Top.Choice.read(way: "Click", points: -3, cure: "yes") == Top.Choice() && Top.Choice.read(way: "", points: .nan, cure: "") == Top.Choice() && Top.Choice.read(way: nil, points: 201, cure: nil).points == 52 && Top.Choice.read(way: nil, points: 0.5, cure: nil).points == 52, "anything else is the default")
check(S.titleBarKey == "SillNativeTouchTitleBar" && S.titleBarPointsKey == "SillNativeTouchTitleBarPoints" && S.ghostCureKey == "SillNativeTouchGhostCure", "their keys, as TRIAL.md and docs/BUILD-AND-RUN.md have them")
check(Top.Choice(way: .click, points: 40, cure: .click).line == "Native Touch: a finger in the top 40 pt of a window: click; after a tap there: click.", "the log's line")
check(S.testTitleBar(synthetic: false, environment: ["SILL_TEST_TITLE_BAR": "click"]).choice == nil && S.testTitleBar(synthetic: true, environment: [:]).choice == nil, "the test hook on a test host alone")
check(S.testTitleBar(synthetic: true, environment: ["SILL_TEST_TITLE_BAR": "click"]).choice == Top.Choice(way: .click) && S.testTitleBar(synthetic: true, environment: ["SILL_TEST_TITLE_BAR": "touch,30,click"]).choice == Top.Choice(points: 30, cure: .click), "and its three parts")

let chrome = CGRect(x: 100, y: 33, width: 1200, height: 800)
func depth(_ x: Double, _ y: Double, _ points: Double = 52) -> Double? { Top.depth(CGPoint(x: x, y: y), in: chrome, points: points) }
check(depth(700, 56) == 23 && depth(700, 33) == 0 && depth(100, 84.9) != nil, "in the strip, from the window's own top")
check(depth(700, 85) == nil && depth(700, 32) == nil && depth(99, 40) == nil && depth(1300, 40) == nil, "below it, above it, beside it: none")
check(depth(700, 63, 30) == nil && depth(700, 62, 30) == 29, "as deep as the choice says")

// The window's own buttons stay touches: Chrome's, as Accessibility said them on Noah's Mac (2026-12-26), 7 points apart.
func light(_ x: Double) -> CGRect { CGRect(x: chrome.minX + x, y: chrome.minY + 12.5, width: 16, height: 16) }
let lights: [Top.Light: CGRect] = [.close: light(12), .minimize: light(35), .zoom: light(58), .fullScreen: light(58)]
func on(_ x: Double, _ y: Double = 20, _ l: [Top.Light: CGRect]? = lights) -> Top.On { Top.on(CGPoint(x: chrome.minX + x, y: chrome.minY + y), in: chrome) { l } }
check(on(20) == .light(.close) && on(43) == .light(.minimize) && on(66) == .light(.zoom), "on each button; the green one is the zoom button where both are the same")
check(on(8.5) == .light(.close) && on(20, 9) == .light(.close) && on(20, 32) == .light(.close) && on(77.5) == .light(.zoom), "at its edge, 4 points beside it")
check(on(7.5) == .nothing && on(20, 8) == .nothing && on(20, 33) == .nothing && on(78.5) == .nothing && on(100) == .nothing, "further beside it: not on it")
check(on(31.2) == .light(.close) && on(31.8) == .light(.minimize) && on(54.8) == .light(.zoom), "between two: the nearer one")
check(on(66, 20, [.close: light(12), .fullScreen: light(58)]) == .light(.fullScreen) && on(43, 20, [.close: light(12)]) == .nothing && on(20, 20, [:]) == .nothing, "only the buttons a window has")
check(on(5, 14, [.close: CGRect(x: chrome.minX + 5, y: chrome.minY + 14, width: 0, height: 0)]) == .nothing, "one without a size is none")
check(on(1180, 20, [.close: light(1172)]) == .light(.close), "at the right, in a right-to-left language")
check(on(20, 20, nil) == .unread, "not read: said so")
var asks = 0
for x in [600.0, 120, 1080] { _ = Top.on(CGPoint(x: chrome.minX + x, y: 53), in: chrome) { asks += 1; return lights } }
check(asks == 0 && on(119, 20, nil) == .unread && on(1081, 20, nil) == .unread && on(600, 20, nil) == .nothing, "nobody is asked for a finger where no button can be")
check(Top.clicks(.click, on: .nothing) && Top.clicks(.click, on: .unread) && Top.Light.allCases.allSatisfy { !Top.clicks(.click, on: .light($0)) }, "with click: the strip is the mouse's, also where the buttons were not read, but never a button")
check(!Top.clicks(.touch, on: .nothing) && !Top.clicks(.touch, on: .light(.close)), "with touch: all touches")
check(Top.same(chrome, chrome.offsetBy(dx: 4, dy: -4)) && !Top.same(chrome, chrome.offsetBy(dx: 5, dy: 0)) && !Top.same(chrome, chrome.offsetBy(dx: 0, dy: 5)) && !Top.same(chrome, chrome.insetBy(dx: 2.5, dy: 0)) && !Top.same(chrome, CGRect(x: 100, y: 33, width: 1200, height: 805)), "the window list's window and Accessibility's")
check(Top.went(.click, depth: 23.4, app: "Google Chrome", on: .nothing) == "Native Touch: a finger 23 pt under Google Chrome's top went as a click.", "the line of one that went as the mouse")
check(Top.went(.drag, depth: 5, app: "A", on: .unread) == "Native Touch: a finger 5 pt under A's top went as a drag; where the window's buttons are could not be read.", "and where the buttons were not read")
func hook(_ v: String) -> [Top.Light: CGRect]? { S.testTitleBar(synthetic: true, environment: ["SILL_TEST_TITLE_BAR": v]).lights }
check(hook("click") == [:] && hook("click,52,off,buttons")?.count == 3 && hook("click,52,off,unread") == nil && S.testTitleBar(synthetic: true, environment: ["SILL_TEST_TITLE_BAR": "click,52,off,buttons"]).choice == Top.Choice(way: .click), "the test host's buttons")

// The finger as Direct Touch's press.
let pic = CGSize(width: 1512, height: 949)
func ev(_ a: PointerAction, _ x: Double, _ y: Double) -> InputEvent { .pointer(a, x: x, y: y) }
func click(_ steps: [(Double, [F])], from f: F = F(id: 3, x: 0.5, y: 0.02), slop: Double = 8) -> (events: [InputEvent], next: TitleBarStroke.Next) {
    var k = TitleBarStroke(f, at: 10), all: [InputEvent] = [], next = TitleBarStroke.Next.goesOn
    for (t, fingers) in steps { let r = k.took(fingers, at: 10 + t, picture: pic, slop: slop); all += r.events; next = r.next; if next != .goesOn { break } }
    return (all, next)
}
func one(_ x: Double, _ y: Double = 0.02, _ end: String? = nil) -> [F] { [F(id: 3, x: x, y: y, end: end)] }
var c = click([(0.1, one(0.5)), (0.12, one(0.501, 0.02, F.up))])
check(c.events == [ev(.move, 0.501, 0.02), ev(.leftDown, 0.501, 0.02), ev(.leftUp, 0.501, 0.02)] && c.next == .over(.click), "a tap: the pointer's move, a press and a release, all at the lift: \(c)")
check(click([(0.1, one(0.5)), (0.2, one(0.504))]).events.isEmpty, "nothing while it only rests")
c = click([(0.1, one(0.52)), (0.2, one(0.6, 0.1)), (0.3, one(0.7, 0.2, F.up))])
check(c.events == [ev(.move, 0.5, 0.02), ev(.leftDown, 0.5, 0.02), ev(.move, 0.52, 0.02), ev(.move, 0.6, 0.1), ev(.move, 0.7, 0.2), ev(.leftUp, 0.7, 0.2)] && c.next == .over(.drag),
      "a drag begins where the finger landed, at once, and ends where it lifts: \(c)")
c = click([(0.1, one(0.52)), (0.2, one(0.5)), (0.3, one(0.5, 0.02, F.up))])
check(c.events.last == ev(.leftUp, 0.5, 0.02) && c.next == .over(.drag), "a drag that comes back is still a drag")
c = click([(0.1, one(0.5, 0.05))])
check(c.events.first == ev(.move, 0.5, 0.02) && c.events.count == 3, "down the frame too")
check(click([(0.1, one(0.52))], slop: 40).events.isEmpty, "30 points are no drag where the device shows the Mac small")
c = click([(0.46, one(0.5, 0.02, F.up))])
check(c.events == [ev(.move, 0.5, 0.02), ev(.rightDown, 0.5, 0.02), ev(.rightUp, 0.5, 0.02)] && c.next == .over(.rightClick), "held, then lifted: a right click, as TouchHold's")
check(click([(0.44, one(0.5, 0.02, F.up))]).next == .over(.click), "not held long enough: a click")
c = click([(0.1, one(0.5, 0.02, F.cancel))])
check(c.events.isEmpty && c.next == .over(nil), "taken back: nothing pressed")
c = click([(0.1, one(0.52)), (0.2, one(0.6, 0.02, F.cancel))])
check(c.events.last == ev(.leftUp, 0.52, 0.02) && c.next == .over(.drag), "a drag taken back lets the button go, where it was")
let second2 = [F(id: 3, x: 0.5, y: 0.02), F(id: 4, x: 0.6, y: 0.02)]
c = click([(0.05, second2)])
check(c.events.isEmpty && c.next == .touches, "a second finger before anything is pressed: both are touches")
c = click([(0.1, one(0.52)), (0.2, second2)])
check(c.events.last == ev(.leftUp, 0.52, 0.02) && c.next == .barred, "under a drag: the button goes up and the fingers are none")
c = click([(0.1, one(0.52)), (0.2, [F(id: 4, x: 0.6, y: 0.02)])])
check(c.events.last == ev(.leftUp, 0.52, 0.02) && c.next == .barred, "the same where the device no longer names the first")
check(click([(0.1, [])]).next == .over(nil) && click([(0.1, [F(id: 4, x: 0.6, y: 0.02)])]).next == .touches, "gone without a word: nothing pressed")
var letting = TitleBarStroke(F(id: 3, x: 0.5, y: 0.02), at: 0)
check(letting.letGo().isEmpty, "nothing to let go before a drag")
_ = letting.took(one(0.6), at: 0.1, picture: pic, slop: 8)
check(letting.dragging && letting.letGo() == [ev(.leftUp, 0.6, 0.02)] && letting.letGo().isEmpty, "a drag lets go once")
check(TitleBarStroke.hold == TouchHold.press && TitleBarStroke.slop == Double(TouchHold.slop), "Direct Touch's own hold and slop")
check(TitleBarStroke.slopOnMac(picture: pic, panel: nil) == 8 && TitleBarStroke.slopOnMac(picture: pic, panel: .zero) == 8, "a device that has not said its size")
check(abs(TitleBarStroke.slopOnMac(picture: pic, panel: CGSize(width: 756, height: 800)) - 16) < 1e-9 && abs(TitleBarStroke.slopOnMac(picture: pic, panel: CGSize(width: 1512, height: 474.5)) - 16) < 1e-9, "a Mac shown at half its size: twice the points, by the tighter side")
check(TitleBarStroke.slopOnMac(picture: pic, panel: CGSize(width: 3024, height: 3000)) == 8 && TitleBarStroke.slopOnMac(picture: pic, panel: CGSize(width: 100, height: 100)) == 40, "never under 8 nor over 40")

// What macOS says after the lift.
check(Top.line(.tap, depth: 23.4, app: "Google Chrome", buttons: Top.Buttons(session: [0]), before: chrome, now: chrome)
      == "Native Touch: after a tap 23 pt under Google Chrome's top: macOS says buttons down: left (session), none (HID), none (AppKit); the window stays.", "the line")
check(Top.line(.tap, depth: 20, app: "Google Chrome", on: .light(.close), buttons: .init(), before: chrome, now: nil)
      == "Native Touch: after a tap 20 pt under Google Chrome's top, on its close button: macOS says buttons down: none (session), none (HID), none (AppKit); the window is gone.", "a tap on a button says which")
check(Top.line(.tap, depth: 20, app: "A", on: .light(.fullScreen), buttons: .init(), before: chrome, now: chrome).contains("A's top, on its full-screen button: ") && !Top.line(.tap, depth: 20, app: "A", on: .unread, buttons: .init(), before: chrome, now: chrome).contains("button:"), "or none")
check(Top.Buttons(session: [2, 0], hid: [1], appKit: [4]).words == "left and middle (session), right (HID), button 4 (AppKit)", "each reading by itself")
check(Top.line(.rightClick, depth: 5, app: "A", buttons: .init(), before: chrome, now: chrome.offsetBy(dx: 12, dy: -3)).contains("after a right click 5 pt") && Top.line(.tap, depth: 5, app: "A", buttons: .init(), before: chrome, now: chrome.offsetBy(dx: 12, dy: -3)).hasSuffix("the window moved 12,-3."), "a window that moves with no finger")
check(Top.line(.tap, depth: 5, app: "A", buttons: .init(), before: chrome, now: chrome.insetBy(dx: 0, dy: 10)).hasSuffix("the window moved 0,10 and changed its size."), "or changes its size")
check(Top.line(.tap, depth: 5, app: "A", buttons: .init(), before: chrome, now: nil).hasSuffix("the window is gone.") && Top.line(.tap, depth: 5, app: "A", buttons: .init(), before: nil, now: nil).hasSuffix("is not known."), "gone, or never known")

// The empty stretch of the menu bar, on Noah's Mac's own numbers (2026-12-26: the bar, six menus, the camera).
let menuBar = CGRect(x: 0, y: 0, width: 1512, height: 33), camera = CGRect(x: 663.5, y: 0, width: 185, height: 32)
let menus = [CGRect(x: 10, y: 0, width: 34, height: 33), CGRect(x: 279, y: 0, width: 69, height: 33), CGRect(x: 193, y: 0, width: 50, height: 33)]
func unsure(_ s: Top.Spot) -> String { if case .none(let w) = s { return w }; return "" }
check(Top.spot(bar: menuBar, menus: menus, notch: camera, menuOpen: false) == .at(CGPoint(x: 380, y: 17)), "just right of the last menu: \(Top.spot(bar: menuBar, menus: menus, notch: camera, menuOpen: false))")
let second3 = menuBar.offsetBy(dx: -1920, dy: 200)
check(Top.spot(bar: second3, menus: menus.map { $0.offsetBy(dx: -1920, dy: 200) }, notch: nil, menuOpen: false) == .at(CGPoint(x: -1540, y: 217)), "on another display")
check(unsure(Top.spot(bar: nil, menus: menus, notch: camera, menuOpen: false)).contains("no menu bar"), "full screen, or a bar that hides: none")
check(unsure(Top.spot(bar: menuBar, menus: menus, notch: camera, menuOpen: true)).contains("a menu is open"), "never with a menu open, which the click would close")
check(unsure(Top.spot(bar: menuBar, menus: [], notch: camera, menuOpen: false)).contains("could not be read") && unsure(Top.spot(bar: menuBar, menus: [.zero], notch: camera, menuOpen: false)).contains("could not be read"), "menus not read: none is sure")
check(unsure(Top.spot(bar: second3, menus: menus, notch: nil, menuOpen: false)).contains("another display"), "the menus are on another display's bar")
check(unsure(Top.spot(bar: menuBar, menus: [CGRect(x: 10, y: 0, width: 620, height: 33)], notch: camera, menuOpen: false)).contains("camera") && unsure(Top.spot(bar: menuBar, menus: [CGRect(x: 10, y: 0, width: 650, height: 33)], notch: camera, menuOpen: false)).contains("camera"), "no room before the camera")
check(Top.spot(bar: menuBar, menus: [CGRect(x: 10, y: 0, width: 605, height: 33)], notch: camera, menuOpen: false) == .at(CGPoint(x: 647, y: 17)), "just enough")
check(Top.spot(bar: menuBar, menus: menus + [CGRect(x: 860, y: 0, width: 40, height: 33)], notch: camera, menuOpen: false) == .at(CGPoint(x: 932, y: 17)), "menus that go on past the camera")
check(unsure(Top.spot(bar: menuBar, menus: [CGRect(x: 10, y: 0, width: 1460, height: 33)], notch: nil, menuOpen: false)).contains("full"), "a full bar")
check(Top.probes(CGPoint(x: 380, y: 17)) == [CGPoint(x: 380, y: 17), CGPoint(x: 364, y: 17), CGPoint(x: 396, y: 17)], "macOS is asked about the place and both its sides")
check(Top.other(than: 5, finder: 9, running: [5, 7, 9]) == 9 && Top.other(than: 9, finder: 9, running: [9, 7]) == 7 && Top.other(than: 5, finder: nil, running: [5]) == nil, "the other app: Finder, another where the finger was in Finder, or none")
check(Top.after >= 0.05 && Top.after <= 0.1 && Top.pause > 0, "about 60 ms after the lift")

// MARK: Touch Mode

check(TouchMode.choices(mac: nil) == [.direct, .trackpad] && TouchMode.choices(mac: 0) == [.direct, .native, .trackpad], "a third choice only with a Mac that has it; Direct Touch, the default, first, then Native Touch (Noah, 2026-12-26)")
check(TouchMode.stored("native") == .direct && TouchMode.stored("native", mac: 0) == .native, "Native Touch only with a Mac that has it")
for mac in [nil, 0, 1, 2] { check(TouchMode.stored(nil, mac: mac) == .direct && TouchMode.stored("", mac: mac) == .direct, "never chosen: Direct Touch, also where the Mac has Native Touch (Noah, 2026-12-26)") }
check(TouchMode.stored("native", mac: 2) == .native && TouchMode.stored("direct", mac: 2) == .direct && TouchMode.stored("trackpad", mac: 2) == .trackpad && TouchMode.stored("junk", mac: 2) == .direct, "what was chosen stays")

print(failures == 0 ? "ok   native-touch: \(checks) checks" : "FAIL native-touch: \(failures) of \(checks) checks failed")
exit(failures == 0 ? 0 : 1)
