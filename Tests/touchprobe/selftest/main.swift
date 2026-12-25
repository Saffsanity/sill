// TEST ONLY: `Tests/touchprobe/run.sh selftest` compiles this with Descriptors.swift, Script.swift and Report.swift and
// runs it. It makes no device, opens no window and posts nothing: it checks that each descriptor reads back as the
// layout the reports are packed in, that the script's frames are what the README says, and that the report sorts
// made-up events into the verdicts it should.
import Foundation

var failures = 0, passes = 0
func check(_ ok: Bool, _ what: String) {
    if ok { passes += 1 } else { failures += 1; print("FAIL: \(what)") }
}

let dig = 0x0D, desk = 0x01

for kind in [DescriptorKind.touchscreen, .touchpad, .pen] {
    let name = "\(kind)"
    let d = Digitizer.descriptor(kind, widthMM: 344.6, heightMM: 215.4)
    let layout = HIDLayout(d)
    check(layout.problems.isEmpty, "\(name): descriptor reads cleanly: \(layout.problems)")
    let usage = kind == .touchscreen ? 0x04 : kind == .touchpad ? 0x05 : 0x02
    check(Array(d.prefix(8)) == [0x05, 0x0D, 0x09, UInt8(usage), 0xA1, 0x01, 0x85, 0x01], "\(name): starts Digitizer page, its usage, Application, report ID 1: \(Digitizer.hex(Array(d.prefix(8))))")
    check(d.last == 0xC0, "\(name): ends with End Collection")
    let empty = Digitizer.report(kind, contacts: [], scanTime: 0)
    check((layout.inputBits[1] ?? 0) == (empty.count - 1) * 8, "\(name): input report is \(layout.inputBits[1] ?? 0) bits, packer makes \((empty.count - 1) * 8)")
    check(layout.inputBits.keys.sorted() == [1], "\(name): one input report, ID 1")
    let x = layout.inputs(page: desk, usage: 0x30), y = layout.inputs(page: desk, usage: 0x31)
    check(x.allSatisfy { $0.size == 16 && $0.logicalMin == 0 && $0.logicalMax == 32767 }, "\(name): X is 16 bits, 0...32767")
    check(y.allSatisfy { $0.size == 16 && $0.logicalMin == 0 && $0.logicalMax == 32767 }, "\(name): Y is 16 bits, 0...32767")
    // The physical size, read straight from the bytes: Physical Maximum (0x46) 3446 then 2154 (0.1 mm), unit cm (0x65 0x11), exponent -2 (0x55 0x0E).
    let hex = Digitizer.hex(d)
    check(hex.contains("46 76 0d") && hex.contains("46 6a 08"), "\(name): physical maxima 3446 and 2154 (0.1 mm)")
    check(hex.contains("55 0e 65 11"), "\(name): X and Y in 0.1 mm (cm, exponent -2)")
    check(Digitizer.descriptor(kind, widthMM: 0, heightMM: 0) == Digitizer.descriptor(kind, widthMM: 300, heightMM: 200), "\(name): an unknown size falls back to 300 x 200 mm")

    if kind == .pen {
        let bits = [0x42, 0x44, 0x3C, 0x45, 0x32].map { layout.inputs(page: dig, usage: $0) }
        check(bits.allSatisfy { $0.count == 1 && $0[0].size == 1 }, "pen: tip, barrel, invert, eraser, in range, one bit each")
        check(bits.map { $0.first?.bit ?? -1 } == [0, 1, 2, 3, 4], "pen: those bits in order from bit 0")
        let pressure = layout.inputs(page: dig, usage: 0x30)
        check(pressure.count == 1 && pressure[0].logicalMax == 1023, "pen: tip pressure 0...1023")
        check(x.count == 1 && y.count == 1, "pen: one X, one Y")
        check(Digitizer.featureReport(.pen) == nil && layout.featureBits.isEmpty, "pen: no feature report")
        let r = Digitizer.report(.pen, contacts: [Contact(id: 0, touching: true, x: 0.5, y: 0.25, pressure: 1)], scanTime: 0)
        check(r == [1, 0b1_0001, 0x00, 0x40, 0x00, 0x20, 0xFF, 0x03], "pen: touching at 0.5, 0.25, full pressure packs as 01 11 00 40 00 20 ff 03: \(Digitizer.hex(r))")
        check(layout.value(bits[0][0], in: r) == 1 && layout.value(bits[4][0], in: r) == 1 && layout.value(bits[1][0], in: r) == 0, "pen: tip and in range read back on, barrel off")
        check(layout.value(x[0], in: r) == 16384 && layout.value(y[0], in: r) == 8192 && layout.value(pressure[0], in: r) == 1023, "pen: X, Y, pressure read back")
        let hover = Digitizer.report(.pen, contacts: [Contact(id: 0, touching: false, x: 0.5, y: 0.25)], scanTime: 0)
        check(hover[1] == 0b1_0000 && hover[6] == 0 && hover[7] == 0, "pen: a lift is in range, tip off, no pressure")
        check(Digitizer.report(.pen, contacts: [], scanTime: 0)[1] == 0, "pen: no contact is out of range")
        continue
    }

    // Fingers: ten collections, each with its own tip, in range, touch valid, untouch, contact ID, X and Y.
    let tips = layout.inputs(page: dig, usage: 0x42), ranges = layout.inputs(page: dig, usage: 0x32), ids = layout.inputs(page: dig, usage: 0x51)
    check(tips.count == 10 && ranges.count == 10 && ids.count == 10 && x.count == 10 && y.count == 10, "\(name): ten fingers' tip, in range, ID, X, Y")
    check(Set(tips.map(\.collection)).count == 10 && zip(tips, x).allSatisfy { $0.collection == $1.collection }, "\(name): each finger's fields in its own collection")
    check(tips.allSatisfy { $0.path == [usage, 0x22] }, "\(name): each finger is a Finger (0x22) collection in the application collection")
    check(tips.map(\.bit) == (0..<10).map { $0 * 48 }, "\(name): six bytes a finger: \(tips.map(\.bit))")
    let confidence = layout.inputs(page: dig, usage: 0x47), untouch = layout.inputs(page: dig, usage: 0x34)
    check(confidence.count == 10 && confidence.map(\.bit) == tips.map { $0.bit + 2 }, "\(name): touch valid for every finger, bit 2")
    check(untouch.count == 10 && untouch.map(\.bit) == tips.map { $0.bit + 3 }, "\(name): untouch for every finger, bit 3")
    check(ids.allSatisfy { $0.logicalMin == 0 && $0.logicalMax == 29 }, "\(name): contact IDs under 30")
    let count = layout.inputs(page: dig, usage: 0x54), scan = layout.inputs(page: dig, usage: 0x56)
    check(count.count == 1 && scan.count == 1 && scan[0].size == 16 && scan[0].logicalMax == 65535, "\(name): one contact count, one 16-bit scan time")
    let maxFeature = layout.fields.filter { $0.feature && $0.usage == 0x55 && $0.page == dig }
    check(maxFeature.count == 1 && maxFeature[0].reportID == 2, "\(name): Contact Count Maximum is feature report 2")
    let feature = Digitizer.featureReport(kind) ?? []
    check((layout.featureBits[2] ?? 0) == (feature.count - 1) * 8, "\(name): the feature answer has the feature report's length")
    check(feature.count > 1 && layout.value(maxFeature[0], in: feature) == 10, "\(name): the feature answer says 10 contacts")
    if kind == .touchpad {
        let pad = layout.fields.filter { $0.feature && $0.usage == 0x59 }
        check(pad.count == 1 && layout.value(pad[0], in: feature) == 0, "touchpad: Pad Type 0 in the feature answer")
        check(layout.inputs(page: 0x09, usage: 0x01).count == 1, "touchpad: one button")
    }

    // A known frame by hand: contact 1 touching at 0, 1; scan time 0x1234; one contact.
    let known = Digitizer.report(kind, contacts: [Contact(id: 1, touching: true, x: 0, y: 1)], scanTime: 0x1234)
    var expect: [UInt8] = [1, 0x07, 0x01, 0x00, 0x00, 0xFF, 0x7F] + [UInt8](repeating: 0, count: 54) + [0x34, 0x12, 0x01]
    if kind == .touchpad { expect.append(0) }
    check(known == expect, "\(name): a known frame packs as expected: \(Digitizer.hex(known))")

    // Two contacts, one lifting, read back field by field.
    let frame = [Contact(id: 3, touching: true, x: 0.25, y: 0.5), Contact(id: 7, touching: false, x: 0.75, y: 0.1)]
    let r = Digitizer.report(kind, contacts: frame, scanTime: 70000)
    check(layout.value(tips[0], in: r) == 1 && layout.value(ranges[0], in: r) == 1, "\(name): finger 1 down and in range")
    check(layout.value(tips[1], in: r) == 0 && layout.value(ranges[1], in: r) == 0, "\(name): finger 2 lifting: tip and range off")
    check(layout.value(confidence[0], in: r) == 1 && layout.value(confidence[1], in: r) == 1, "\(name): touch valid on the finger down and on the one lifting")
    check(layout.value(untouch[0], in: r) == 0 && layout.value(untouch[1], in: r) == 0, "\(name): no untouch on a touch or a lift")
    let back = Digitizer.report(kind, contacts: [Contact(id: 3, touching: true, x: 0.25, y: 0.5, cancelled: true)], scanTime: 0)
    check(layout.value(tips[0], in: back) == 1 && layout.value(untouch[0], in: back) == 1, "\(name): a cancel is tip and untouch together")
    check(layout.value(ids[0], in: r) == 3 && layout.value(ids[1], in: r) == 7, "\(name): contact IDs 3 and 7")
    check(layout.value(x[0], in: r) == 8192 && layout.value(y[0], in: r) == 16384, "\(name): finger 1 at 8192, 16384")
    check(layout.value(x[1], in: r) == 24575 && layout.value(y[1], in: r) == 3277, "\(name): finger 2 at 24575, 3277")
    check(layout.value(count[0], in: r) == 2, "\(name): contact count 2, the lifting one included")
    check(layout.value(scan[0], in: r) == 70000 & 0xFFFF, "\(name): scan time wraps at 16 bits")
    check((2..<10).allSatisfy { layout.value(tips[$0], in: r) == 0 && layout.value(x[$0], in: r) == 0 && layout.value(confidence[$0], in: r) == 0 && layout.value(ids[$0], in: r) == 0 }, "\(name): unused slots are zero")
}

// The builder's encodings.
var b = HIDBuilder(); b.logical(0, 255); b.logical(-1, 127); b.logical(0, 65535); b.unitExponent(-2); b.unit(0x1001)
check(b.bytes == [0x15, 0x00, 0x26, 0xFF, 0x00, 0x15, 0xFF, 0x25, 0x7F, 0x15, 0x00, 0x27, 0xFF, 0xFF, 0x00, 0x00, 0x55, 0x0E, 0x66, 0x01, 0x10],
      "builder: 255 and 65535 take room for their sign; exponent -2 is 0x0E: \(Digitizer.hex(b.bytes))")
check(!HIDLayout([0x05, 0x0D, 0xA1, 0x01, 0x81, 0x02]).problems.isEmpty, "parser: an unclosed collection and a usage-less field are problems")
check(!HIDLayout([0x81, 0x02]).problems.isEmpty, "parser: a main item outside any collection is a problem")

// The script.
let corners = ProbeScript.frames(.corners, maxContacts: 5)!, cancel = ProbeScript.frames(.cancel, maxContacts: 5)!
for step in ProbeStep.allCases {
    let ids = Set(ProbeScript.frames(step, maxContacts: 10)!.flatMap { $0.contacts.map(\.id) })
    check(ids.allSatisfy(Digitizer.contactIDs.contains), "script \(step.rawValue): contact IDs 1 to 29, never 0: \(ids.sorted())")
}
let tap = ProbeScript.frames(.tap, maxContacts: 5)!, drag = ProbeScript.frames(.drag, maxContacts: 5)!, pinch = ProbeScript.frames(.pinch, maxContacts: 5)!
check(ProbeScript.frames(.pinch, maxContacts: 1) == nil, "script: a pen skips the pinch")
check(corners.filter { $0.contacts.isEmpty }.count == 5 && corners.last!.t < 5 * ProbeScript.cornerEvery, "script corners: five taps, each ended before the next")
check(zip(corners, corners.dropFirst()).allSatisfy { $1.t > $0.t }, "script corners: times rise")
check(cancel.filter { $0.contacts.contains(where: \.cancelled) }.count == 1 && cancel[cancel.count - 3].contacts[0].cancelled && !cancel[cancel.count - 2].contacts[0].touching,
      "script cancel: one frame taken back, then the lift")
for (name, frames) in [("tap", tap), ("drag", drag), ("pinch", pinch)] {
    check(frames.last?.contacts.isEmpty == true, "script \(name): ends with an empty frame")
    let lift = frames[frames.count - 2]
    check(!lift.contacts.isEmpty && lift.contacts.allSatisfy { !$0.touching }, "script \(name): the frame before the end lifts every contact")
    check(frames.dropLast(2).allSatisfy { $0.contacts.allSatisfy(\.touching) }, "script \(name): touching until the lift")
    check(zip(frames, frames.dropFirst()).allSatisfy { $1.t > $0.t }, "script \(name): times rise")
    check(frames.allSatisfy { $0.contacts.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) } }, "script \(name): every point inside the window")
}
check(tap.count == 12 && abs(tap[tap.count - 2].t - 0.08) < 0.001, "script tap: 10 frames down over 80 ms, then lift and empty (\(tap.count))")
let dragDown = drag.prefix { $0.contacts.first?.x == 0.3 }
check(abs(Double(dragDown.count) * ProbeScript.interval - 0.4) < 0.01, "script drag: 0.4 s still before it moves")
check(drag.dropLast(2).last?.contacts.first?.x == 0.7, "script drag: ends at 0.7")
check(pinch.dropLast(2).allSatisfy { $0.contacts.count == 2 } && pinch.dropLast(2).last.map { abs($0.contacts[1].x - $0.contacts[0].x - 0.1) < 1e-9 } == true,
      "script pinch: two fingers, ending 0.1 of the window apart")

// Where a point lands.
let window = CGRect(x: 1600, y: 100, width: 800, height: 600), display = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
let f = ProbeScript.displayFraction(x: 0.5, y: 0.5, window: window, display: display)
check(abs(f.x - (2000 - 1512) / 1920.0) < 1e-9 && abs(f.y - 400 / 1080.0) < 1e-9, "mapping: the window's middle as a fraction of a second display")
check(ProbeScript.globalPoint(x: 0, y: 1, window: window) == CGPoint(x: 1600, y: 700), "mapping: bottom left of the window")

// The report's sorting.
func ev(_ t: Double, _ source: ProbeEvent.Source, _ kind: String, type: Int = 1, subtype: Int = -1, touchType: String = "", x: Double = 100, display: UInt32 = 1) -> ProbeEvent {
    ProbeEvent(t: t, source: source, kind: kind, type: type, subtype: subtype, touchType: touchType, x: x, y: 100, displayID: display)
}
let step = PlayedStep(step: .tap, start: 10, end: 10.1, aimX: 100, aimY: 100, played: true, pointerBefore: (0, 0), pointerAfter: (30, 40))
let touches = ProbeReport.summarize(step, events: [ev(10.01, .recognizer, "touch.began", touchType: "direct"), ev(10.01, .local, "event"),
                                                   ev(10.05, .recognizer, "touch.ended", touchType: "direct"), ev(12, .view, "mouse.down")])
check(touches.verdict == .realTouches && touches.directTouches == 2 && touches.mouse == 0, "report: direct touches in the step make REAL TOUCHES; a later click is not the step's")
check(touches.pointerMoved == 50 && touches.nearestMiss == 0 && touches.displays == [1], "report: pointer travel, miss and display")
let emulated = ProbeReport.summarize(step, events: [ev(10.02, .view, "mouse.moved", type: 5, subtype: 3), ev(10.02, .view, "mouse.down", subtype: 3),
                                                    ev(10.09, .view, "mouse.up", type: 2, subtype: 3), ev(10.02, .local, "event")])
check(emulated.verdict == .mouseFromTouch && emulated.mouse == 3 && emulated.mouseDowns == 1, "report: mouse marked touch is MOUSE FROM TOUCH, the monitor's copy not counted")
let plain = ProbeReport.summarize(step, events: [ev(10.02, .view, "scroll"), ev(10.03, .view, "pointer.entered")])
check(plain.verdict == .mouse && plain.otherGestures == 0, "report: a scroll is MOUSE OR TRACKPAD; entering is not input")
let away = ProbeReport.summarize(step, events: [ev(10.02, .global, "mouse.down", subtype: 3, x: 3000, display: 2)])
check(away.verdict == .elsewhere && away.mouse == 0 && away.displays == [2], "report: another app's click is OUTSIDE THE PROBE, on its display")
check(ProbeReport.summarize(step, events: []).verdict == .nothing, "report: nothing is NOTHING")
check(ProbeReport.summarize(step, events: [ev(10.02, .local, "touch.directTouchEvent", type: 37, touchType: "direct")]).verdict == .realTouches, "report: a type 37 event the view never got still counts")
check(ProbeReport.summarize(step, events: [ev(10.02, .view, "mouse.down", subtype: 1)]).verdict == .tablet, "report: mouse marked tablet point is PEN")
check(ProbeReport.trialVerdict([touches, emulated]) == .realTouches && ProbeReport.trialVerdict([plain, StepSummary(step: .pinch, played: false)]) == .mouse,
      "report: a trial's verdict is its strongest step's")
check(ProbeReport.meaning(touchscreenTrials: [("main", false, .nothing, true)])[0].contains("no virtual device"), "meaning: no device says fix the signing")
check(ProbeReport.meaning(touchscreenTrials: [("main", true, .mouseFromTouch, true)])[0].contains("would add nothing"), "meaning: emulation adds nothing")
check(ProbeReport.meaning(touchscreenTrials: [("main", true, .nothing, true)])[0].contains("does not close the road"), "meaning: nothing alone does not close the road")
check(ProbeReport.meaning(touchscreenTrials: [("main", true, .realTouches, true), ("second", true, .mouse, true)]) ==
      ["Native touch works on main: real touches arrived on that display.", "No real touches on second (MOUSE OR TRACKPAD EVENTS)."], "meaning: per display")

// What the device says of itself: the label, on the kinds that carry it, and only a real UUID.
let uuid = "37D8832A-2D66-02CA-B9F7-8F30A301B230"
check(DeviceLabel.of(.touchscreen, displayUUID: uuid) == DeviceLabel(displayUUID: uuid, displayIntegrated: true, collectionDispatch: true), "label: the touchscreen says its display, that it is on one, and one frame for all fingers")
check(DeviceLabel.of(.touchscreenPlain, displayUUID: uuid) == DeviceLabel(displayUUID: uuid, displayIntegrated: false, collectionDispatch: false), "label: plain says its display alone")
check(DeviceLabel.of(.touchscreenUnlabelled, displayUUID: uuid).displayUUID == nil, "label: unlabelled says no display")
check(DeviceLabel.of(.touchscreen, displayUUID: "1").displayUUID == nil && DeviceLabel.of(.touchscreen, displayUUID: nil).displayUUID == nil, "label: what is no UUID is no label")
check(DeviceLabel.displayUUIDKey == "displayUUID" && DeviceLabel.collectionDispatchKey == "DigitizerCollectionDispatch", "label: the keys' own spelling")

// Where the corner taps land, on a 1000 x 800 display at 1000,0.
func corner(scale: Double, offset: Double, drop: Int = 0) -> StepSummary {
    var p = PlayedStep(step: .corners, start: 10, end: 12.1, aimX: 1500, aimY: 400, played: true, pointerBefore: (0, 0), pointerAfter: (0, 0))
    p.corners = ProbeScript.cornerAims.map { (1000 + $0.x * 1000, $0.y * 800) }
    p.origin = (1000, 0)
    let events = p.corners.enumerated().dropFirst(drop).map { k, a in
        ProbeEvent(t: 10.01 + Double(k) * ProbeScript.cornerEvery, source: .recognizer, kind: "touch.began", type: 37, touchType: "direct",
                   x: 1000 + (a.x - 1000) * scale + offset, y: a.y * scale + offset, displayID: 3)
    }
    return ProbeReport.summarize(p, events: events)
}
check(corner(scale: 1, offset: 0).landing?.exact == true, "landing: on the aims is exact")
let half = corner(scale: 0.5, offset: 0).landing
check(half.map { abs($0.scaleX - 0.5) < 1e-9 && abs($0.scaleY - 0.5) < 1e-9 && !$0.exact && $0.words.contains("OFF: 0.500 x") } == true, "landing: half the display reads as 0.5")
check(corner(scale: 1, offset: 20).landing?.exact == false, "landing: 20 pt off is not exact")
check(corner(scale: 1, offset: 0, drop: 3).landing == nil && corner(scale: 1, offset: 0, drop: 2).landing != nil, "landing: three points are needed")
let taken = PlayedStep(step: .cancel, start: 10, end: 10.2, aimX: 100, aimY: 100, played: true, pointerBefore: (0, 0), pointerAfter: (0, 0))
check(ProbeReport.stepLine(ProbeReport.summarize(taken, events: [ev(10.01, .recognizer, "touch.began", touchType: "direct"), ev(10.17, .recognizer, "touch.cancelled", touchType: "direct")])).contains("taken back, no tap"), "report: a cancel that ends no tap")
check(ProbeReport.stepLine(ProbeReport.summarize(taken, events: [ev(10.01, .recognizer, "touch.began", touchType: "direct"), ev(10.17, .recognizer, "touch.ended", touchType: "direct"), ev(10.18, .recognizer, "gesture.click.ended", type: -1)])).contains("NOT taken back"), "report: a cancel that clicked says so")

print("touchprobe selftest: \(passes) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
