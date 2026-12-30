import AppKit
import Foundation

// PenTablet (Sources/SillHost/PenTablet.swift) against docs/pencil-pressure-plan.md §4.1: an Apple
// Pencil's messages (kind 45) as what the Mac posts. Compiled with StreamProtocol's sources as one
// module (build.sh).
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}

typealias Post = PenTablet.Post
final class Connection {}
let ipadConnection = Connection(), phoneConnection = Connection()
let ipad = ObjectIdentifier(ipadConnection), phone = ObjectIdentifier(phoneConnection)

func sample(_ x: Double, _ y: Double, p: Double? = nil, alt: Double? = nil, az: Double? = nil) -> PenSample {
    PenSample(x: x, y: y, p: p, alt: alt, az: az)
}
func message(_ phase: String, _ samples: PenSample...) -> PenInput { PenInput(phase: phase, samples: samples.isEmpty ? nil : samples) }
func place(_ x: Double, _ y: Double) -> PenTablet.Place { PenTablet.Place(x: x, y: y) }
func hovering(_ tiltX: Double = 0, _ tiltY: Double = 0) -> PenPoint { PenPoint(pressure: 0, tiltX: tiltX, tiltY: tiltY, tipDown: false) }
func drawing(_ pressure: Double, _ tiltX: Double = 0, _ tiltY: Double = 0, at elapsed: Double? = nil) -> PenPoint {
    PenPoint(pressure: pressure, tiltX: tiltX, tiltY: tiltY, tipDown: true, elapsed: elapsed)
}
let lifted = PenPoint(pressure: 0, tipDown: false)
func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

// MARK: A stroke

do {
    var pen = PenTablet()
    check(!pen.inProximity && !pen.tipDown, "a new tablet: out of range, the tip up")
    check(pen.take(message(PenInput.hover, sample(0.3, 0.5)), from: ipad, now: 0) == [.enter, .move(place(0.3, 0.5), hovering())],
          "the first hover: the pen enters, then moves without pressure")
    check(pen.inProximity && !pen.tipDown, "in range after a hover")
    check(pen.take(message(PenInput.hover, sample(0.31, 0.5)), from: ipad, now: 0.01) == [.move(place(0.31, 0.5), hovering())],
          "a second hover: only the move")
    check(pen.take(message(PenInput.down, sample(0.31, 0.5, p: 0.2)), from: ipad, now: 0.02) == [.down(place(0.31, 0.5), drawing(0.2))],
          "a down in range: the button down with its pressure")
    check(pen.tipDown, "the tip is down")
    check(pen.take(message(PenInput.move, sample(0.32, 0.5, p: 0.4), sample(0.33, 0.5, p: 0.6), sample(0.34, 0.5, p: 0.8)), from: ipad, now: 0.03)
          == [.move(place(0.32, 0.5), drawing(0.4)), .move(place(0.33, 0.5), drawing(0.6)), .move(place(0.34, 0.5), drawing(0.8))],
          "a move: every sample, oldest first, each with its pressure")
    check(pen.take(message(PenInput.up, sample(0.34, 0.5)), from: ipad, now: 0.04) == [.up(place(0.34, 0.5), lifted)],
          "an up: the button up there, without pressure")
    check(!pen.tipDown && pen.inProximity, "the tip up, the pen still in range")
    check(pen.take(message(PenInput.up, sample(0.34, 0.5)), from: ipad, now: 0.05) == [], "a second up: nothing")
    check(pen.take(message(PenInput.leave), from: ipad, now: 0.06) == [.leave], "a leave: the pen leaves")
    check(!pen.inProximity, "out of range")
    check(pen.take(message(PenInput.leave), from: ipad, now: 0.07) == [], "a second leave: nothing")
}

// A Pencil that cannot hover: the down comes first.
do {
    var pen = PenTablet()
    check(pen.take(message(PenInput.down, sample(0.5, 0.5, p: 0.3)), from: ipad, now: 0) == [.enter, .down(place(0.5, 0.5), drawing(0.3))],
          "a down out of range: the pen enters first")
    check(pen.take(message(PenInput.down, sample(0.5, 0.5, p: 0.3)), from: ipad, now: 0.01) == [], "a down with the tip down: nothing")
    check(pen.take(message(PenInput.down, sample(0.5, 0.5, p: 0.3)), from: ipad, now: 0.01) == [] && pen.tipDown,
          "nor when the Mac's button reads up: the pen's own down still has no up")
    check(pen.take(message(PenInput.cancel), from: ipad, now: 0.02) == [.up(nil, lifted)], "a cancel without a sample: the button up where the pointer is")
    check(pen.take(message(PenInput.cancel), from: ipad, now: 0.03) == [], "a cancel with the tip up: nothing")
    _ = pen.take(message(PenInput.down, sample(0.5, 0.5, p: 0.3)), from: ipad, now: 0.04)
    check(pen.take(message(PenInput.cancel, sample(0.6, 0.6)), from: ipad, now: 0.05) == [.up(place(0.6, 0.6), lifted)], "a cancel with a sample: the button up there")
}

// Messages out of order.
do {
    var pen = PenTablet()
    check(pen.take(message(PenInput.move, sample(0.2, 0.2, p: 0.9)), from: ipad, now: 0) == [.enter, .move(place(0.2, 0.2), hovering())],
          "a move with the tip up (its down was lost): enters, and moves without pressure")
    check(pen.take(message(PenInput.up, sample(0.2, 0.2)), from: ipad, now: 0.01) == [], "an up without a down: nothing")
    _ = pen.take(message(PenInput.down, sample(0.2, 0.2, p: 0.5)), from: ipad, now: 0.03)
    check(pen.take(message(PenInput.hover, sample(0.4, 0.4)), from: ipad, now: 0.04) == [.up(place(0.4, 0.4), hovering())],
          "a hover with the tip down (its up was lost): the button up there")
    check(!pen.tipDown && pen.inProximity, "the tip up after it, still in range")
    _ = pen.take(message(PenInput.down, sample(0.2, 0.2, p: 0.5)), from: ipad, now: 0.05)
    check(pen.take(message(PenInput.leave), from: ipad, now: 0.06) == [.up(nil, lifted), .leave], "a leave with the tip down: the button up, then the pen leaves")
    check(!pen.tipDown && !pen.inProximity, "nothing left of it")
}

// What is not usable posts nothing and changes nothing.
do {
    var pen = PenTablet()
    _ = pen.take(message(PenInput.down, sample(0.3, 0.5, p: 0.5)), from: ipad, now: 0)
    _ = pen.take(message(PenInput.up, sample(0.3, 0.5)), from: ipad, now: 0)   // in range, its second running
    let before = (pen.inProximity, pen.tipDown, pen.leavesIn(now: 0.5))
    var nan = sample(0.5, 0.5, p: 0.5); nan.x = .nan
    let unusable: [PenInput] = [
        PenInput(phase: "squeeze", samples: [sample(0.5, 0.5)]), PenInput(phase: PenInput.down), PenInput(phase: PenInput.down, samples: []),
        PenInput(phase: PenInput.down, samples: [sample(0.5, 0.5), sample(0.5, 0.5)]), PenInput(phase: PenInput.move),
        PenInput(phase: PenInput.move, samples: Array(repeating: sample(0.5, 0.5), count: 33)), PenInput(phase: PenInput.move, samples: [nan]),
        PenInput(phase: PenInput.cancel, samples: [sample(0.5, 0.5), sample(0.5, 0.5)]), PenInput(phase: PenInput.hover),
    ]
    for input in unusable {
        check(pen.take(input, from: ipad, now: 0.4) == [], "not usable, nothing posted: \(input.phase) with \(input.samples?.count ?? 0)")
    }
    check((pen.inProximity, pen.tipDown, pen.leavesIn(now: 0.5)) == before, "and nothing changed: not even the time it leaves at")
    var wild = sample(0.5, 0.5); wild.p = 1.8
    check(pen.take(PenInput(phase: PenInput.down, samples: [wild]), from: ipad, now: 0.6) == [.down(place(0.5, 0.5), drawing(1))],
          "a pressure over 1 is clamped, not refused")
}

// MARK: Mouse input
// As with Sidecar's Pencil (recorded, docs/pencil-pressure-plan.md §13): the pen is a device of its
// own. Mouse input (kind 8) never reaches the tablet: no leave, no end to a stroke. These are the
// pen's side of it, with another source's button held or let go meanwhile.

do {
    var pen = PenTablet()
    _ = pen.take(message(PenInput.hover, sample(0.3, 0.5)), from: ipad, now: 0)
    check(pen.take(message(PenInput.down, sample(0.3, 0.5, p: 0.5)), from: ipad, now: 0.1) == [.down(place(0.3, 0.5), drawing(0.5))],
          "a down goes whoever holds the left button: the pen's button is its own (Sidecar, step 4)")
    check(pen.take(message(PenInput.move, sample(0.4, 0.5, p: 0.6)), from: ipad, now: 0.2) == [.move(place(0.4, 0.5), drawing(0.6))],
          "and its stroke drags with pressure, whoever lets go meanwhile (Sidecar, steps 4 and 5)")
    check(pen.take(message(PenInput.up, sample(0.4, 0.5)), from: ipad, now: 0.3) == [.up(place(0.4, 0.5), lifted)],
          "its own up ends it")
    check(pen.inProximity && !pen.tipDown, "still in range after the stroke, as a hover (Sidecar, step 8)")
    check(pen.take(message(PenInput.hover, sample(0.5, 0.5)), from: ipad, now: 0.4) == [.move(place(0.5, 0.5), hovering())],
          "a hover after mouse input needs no new enter")
}

// MARK: Leaving by itself

do {
    var pen = PenTablet()
    check(pen.leavesIn(now: 5) == nil && pen.idle(now: 5) == [], "out of range: nothing to wait for")
    _ = pen.take(message(PenInput.hover, sample(0.3, 0.5)), from: ipad, now: 10)
    check(pen.hovering && pen.leavesIn(now: 10) == nil, "hovering: no wait at all")
    check(pen.idle(now: 70) == [] && pen.inProximity, "a minute of hovering held still: still in range (Sidecar, step 1)")
    check(pen.take(message(PenInput.leave), from: ipad, now: 71) == [.leave] && !pen.hovering, "it leaves by its leave")
    // A Pencil that cannot hover: after its up nothing comes, and the Mac lets it go.
    _ = pen.take(message(PenInput.down, sample(0.3, 0.5, p: 0.5)), from: ipad, now: 80)
    check(!pen.hovering && pen.leavesIn(now: 99) == nil && pen.idle(now: 99) == [], "with the tip down it never leaves by itself")
    check(pen.tipDown && pen.inProximity, "a stroke held for a minute is still a stroke")
    _ = pen.take(message(PenInput.up, sample(0.3, 0.5)), from: ipad, now: 99)
    check(PenTablet.idleLeave == 1, "a second")
    check(pen.leavesIn(now: 99.25).map { near($0, 0.75) } == true, "0.25 s after the up: 0.75 s to go")
    check(pen.idle(now: 99.99) == [] && pen.inProximity, "at 0.99 s: still in range")
    check(pen.leavesIn(now: 100) == 0 && pen.leavesIn(now: 300) == 0, "due, and never negative")
    check(pen.idle(now: 100) == [.leave] && !pen.inProximity, "a second after the up: the pen leaves (a Pencil that cannot hover)")
    check(pen.idle(now: 101) == [], "once")
    // A move with the tip up (its down was lost) is no hover: it may still time out.
    _ = pen.take(message(PenInput.move, sample(0.3, 0.5)), from: ipad, now: 200)
    _ = pen.take(message(PenInput.move, sample(0.4, 0.5)), from: ipad, now: 200.9)
    check(pen.idle(now: 201.5) == [] && pen.leavesIn(now: 201.5).map { near($0, 0.4) } == true, "a message moves the time: 0.4 s to go")
    check(pen.idle(now: 201.9) == [.leave], "and then it leaves")
    // Hovering again after an up: in range for good again.
    _ = pen.take(message(PenInput.down, sample(0.3, 0.5, p: 0.5)), from: ipad, now: 300)
    _ = pen.take(message(PenInput.up, sample(0.3, 0.5)), from: ipad, now: 300.1)
    _ = pen.take(message(PenInput.hover, sample(0.3, 0.5)), from: ipad, now: 300.2)
    check(pen.idle(now: 330) == [] && pen.inProximity, "a hover after the up: no timeout")
    // A stroke after a hover ends the hover: after its up the second runs again, unless a hover
    // comes (a Pencil lifted and held still says so as it lifts; one gone says leave).
    _ = pen.take(message(PenInput.down, sample(0.3, 0.5, p: 0.5)), from: ipad, now: 340)
    _ = pen.take(message(PenInput.up, sample(0.3, 0.5)), from: ipad, now: 340.1)
    check(!pen.hovering && pen.idle(now: 341.1) == [.leave], "a hover, a stroke, then nothing: the pen leaves a second after the up")
    _ = pen.take(message(PenInput.hover, sample(0.3, 0.5)), from: ipad, now: 350)
    _ = pen.take(message(PenInput.move, sample(0.4, 0.5)), from: ipad, now: 350.1)
    check(!pen.hovering && pen.idle(now: 351.1) == [.leave], "a hover, then a move with the tip up: the second runs again")
    _ = pen.take(message(PenInput.hover, sample(0.3, 0.5)), from: ipad, now: 360)
    // Another device's leave is not this pen's, nor its time.
    check(pen.take(message(PenInput.leave), from: phone, now: 331) == [] && pen.hovering && pen.idle(now: 340) == [],
          "another device's leave changes nothing of a hovering pen")
}

// MARK: Devices

do {
    var pen = PenTablet()
    _ = pen.take(message(PenInput.down, sample(0.3, 0.5, p: 0.5)), from: ipad, now: 0)
    check(pen.take(message(PenInput.hover, sample(0.7, 0.7)), from: phone, now: 0.1) == []
          && pen.take(message(PenInput.down, sample(0.7, 0.7, p: 1)), from: phone, now: 0.1) == []
          && pen.take(message(PenInput.up, sample(0.7, 0.7)), from: phone, now: 0.1) == []
          && pen.take(message(PenInput.leave), from: phone, now: 0.1) == [],
          "while one device draws, another's pen posts nothing")
    check(pen.tipDown && pen.inProximity, "and the stroke goes on")
    check(pen.deviceLeft(phone) == [], "the other device leaving changes nothing")
    check(pen.deviceLeft(ipad) == [.up(nil, lifted), .leave], "the drawing device leaving: the button up where the pointer is, the pen out of range")
    check(!pen.tipDown && !pen.inProximity && pen.deviceLeft(ipad) == [], "once")
}
do {
    var pen = PenTablet()
    _ = pen.take(message(PenInput.hover, sample(0.3, 0.5)), from: ipad, now: 0)
    check(pen.take(message(PenInput.leave), from: phone, now: 0.1) == [] && pen.inProximity, "another device's leave is not this pen's")
    check(pen.take(message(PenInput.hover, sample(0.6, 0.6)), from: phone, now: 0.2) == [.move(place(0.6, 0.6), hovering())],
          "with the tip up another device's pen takes over, already in range")
    check(pen.deviceLeft(ipad) == [] && pen.inProximity, "the first device leaving then changes nothing")
    check(pen.deviceLeft(phone) == [.leave], "the second leaving: the pen leaves")
}
do {
    var pen = PenTablet()
    check(pen.releaseAll() == [], "the host's end with no pen: nothing")
    _ = pen.take(message(PenInput.hover, sample(0.3, 0.5)), from: ipad, now: 0)
    check(pen.releaseAll() == [.leave], "the host's end with a pen in range: it leaves")
    _ = pen.take(message(PenInput.down, sample(0.3, 0.5, p: 0.5)), from: ipad, now: 1)
    check(pen.releaseAll() == [.up(nil, lifted), .leave] && pen.releaseAll() == [], "the host's end mid-stroke: the button up, the pen out of range, once")
}

// MARK: Pressure and tilt

check(PenTablet.pressureFloor == 0.01, "the floor")
check(PenTablet.point(sample(0, 0, p: 0), tipDown: true).pressure == 0.01, "no pressure with the tip down: the floor")
check(PenTablet.point(sample(0, 0, p: 0.005), tipDown: true).pressure == 0.01, "under the floor: the floor")
check(PenTablet.point(sample(0, 0, p: 0.37), tipDown: true).pressure == 0.37, "a pressure as it is")
check(PenTablet.point(sample(0, 0), tipDown: true).pressure == 1, "none sent with the tip down: full, as a mouse's")
check(PenTablet.point(sample(0, 0, p: 0.9), tipDown: false).pressure == 0, "none with the tip up, whatever was sent")
check(PenTablet.point(sample(0, 0, p: 0.5), tipDown: true).tipDown && !PenTablet.point(sample(0, 0, p: 0.5), tipDown: false).tipDown, "the tip as given")
check(PenPoint(pressure: 3, tiltX: -4, tiltY: 9, tipDown: true) == PenPoint(pressure: 1, tiltX: -1, tiltY: 1, tipDown: true), "a point clamps: pressure 0…1, tilt −1…1")
check(PenPoint(pressure: -1, tipDown: false).pressure == 0, "and never under 0")

func tilt(_ altitude: Double?, _ azimuth: Double?) -> (x: Double, y: Double) { PenTablet.tilt(altitude: altitude, azimuth: azimuth) }
func isTilt(_ got: (x: Double, y: Double), _ x: Double, _ y: Double) -> Bool { near(got.x, x) && near(got.y, y) }
check(isTilt(tilt(.pi / 2, 0), 0, 0) && isTilt(tilt(.pi / 2, 2.2), 0, 0), "upright: no tilt, whatever the azimuth")
check(isTilt(tilt(0, 0), 1, 0), "flat, its top along +x: fully right")
check(isTilt(tilt(0, .pi), -1, 0), "flat, its top along −x: fully left")
check(isTilt(tilt(0, .pi / 2), 0, -1), "flat, its top down the frame: fully toward the user (−y)")
check(isTilt(tilt(0, -.pi / 2), 0, 1), "flat, its top up the frame: fully away (+y)")
check(isTilt(tilt(.pi / 4, 0), sin(.pi / 4), 0), "leaning 45° right: sin 45°")
check(isTilt(tilt(.pi / 3, .pi / 4), 0.5 * cos(.pi / 4), -0.5 * sin(.pi / 4)), "leaning 30° down and right: half, along the azimuth")
check(isTilt(tilt(nil, 1), 0, 0) && isTilt(tilt(1, nil), 0, 0) && isTilt(tilt(nil, nil), 0, 0), "without both angles: no tilt")
check(isTilt(tilt(-0.4, 0), 1, 0) && isTilt(tilt(2.5, 0), 0, 0), "an altitude out of range is clamped: flat, upright")
check(tilt(.pi / 2, 0).x.sign == .plus && tilt(.pi / 2, 0).y.sign == .plus, "never −0")
do {
    let point = PenTablet.point(sample(0, 0, p: 0.5, alt: 0, az: .pi / 2), tipDown: true)
    check(abs(point.tiltX) < 1e-4 && abs(point.tiltY + 1) < 1e-4, "a sample's angles reach its point (as the wire rounds them, to 4 places)")
    var pen = PenTablet()
    let posts = pen.take(message(PenInput.hover, sample(0.5, 0.5, alt: .pi / 4, az: 0)), from: ipad, now: 0)
    check(posts == [.enter, .move(place(0.5, 0.5), hovering(PenTablet.tilt(altitude: PenSample(x: 0, y: 0, alt: .pi / 4).alt, azimuth: 0).x, 0))],
          "a hover carries its tilt, and no pressure")
}

// MARK: For kind 8's rules, and with nowhere to land

check(PenTablet.pointerEvent(for: message(PenInput.hover, sample(0.3, 0.4))) == .pointer(.move, x: 0.3, y: 0.4), "a hover amounts to a move")
check(PenTablet.pointerEvent(for: message(PenInput.move, sample(0.1, 0.1), sample(0.3, 0.4))) == .pointer(.move, x: 0.3, y: 0.4), "a move to a move, at its last sample")
check(PenTablet.pointerEvent(for: message(PenInput.down, sample(0.3, 0.4))) == .pointer(.leftDown, x: 0.3, y: 0.4), "a down to the left button's")
check(PenTablet.pointerEvent(for: message(PenInput.up, sample(0.3, 0.4))) == .pointer(.leftUp, x: 0.3, y: 0.4), "an up to its release")
check(PenTablet.pointerEvent(for: message(PenInput.cancel, sample(0.3, 0.4))) == .pointer(.leftUp, x: 0.3, y: 0.4), "a cancel to its release")
check(PenTablet.pointerEvent(for: message(PenInput.cancel)) == .pointer(.leftUp, x: 0, y: 0), "a cancel without a sample too")
check(PenTablet.pointerEvent(for: message(PenInput.leave)) == nil && PenTablet.pointerEvent(for: message("squeeze")) == nil, "a leave and an unknown phase to nothing")
check(PenTablet.pointerEvent(for: PenInput(phase: PenInput.down)) == nil, "a down without a sample to nothing")
// Which messages open the pointer's settle (StreamServer): those with a sample, never a leave.
for phase in [PenInput.hover, PenInput.down, PenInput.move, PenInput.up, PenInput.cancel] {
    check(PenTablet.movesPointer(message(phase, sample(0.3, 0.4))), "a \(phase) with a sample moves the pointer")
    check(PenTablet.movesPointer(payload: Wire.encode(message(phase, sample(0.3, 0.4)))), "and so does its payload")
}
check(!PenTablet.movesPointer(message(PenInput.leave)), "a leave moves no pointer, as a pen leaving a tablet moves no cursor")
check(!PenTablet.movesPointer(payload: Wire.encode(message(PenInput.leave))), "nor does its payload")
check(!PenTablet.movesPointer(message(PenInput.cancel)), "nor does a cancel without a sample (its up goes where the pointer is)")
check(!PenTablet.movesPointer(message("squeeze", sample(0.3, 0.4))) && !PenTablet.movesPointer(payload: Data("{".utf8)),
      "nor an unknown phase or a payload that does not decode")
check(!PenTablet.movesPointer(PenInput(phase: PenInput.down)), "nor a down without its sample (skipped)")
for (phase, down, up) in [(PenInput.hover, false, false), (PenInput.down, false, false), (PenInput.move, false, false),
                          (PenInput.up, true, false), (PenInput.cancel, true, false), (PenInput.leave, true, true), ("squeeze", false, false)] {
    check(PenTablet.stillGoes(message(phase, sample(0.5, 0.5)), tipDown: true) == down, "nowhere to land, the pen's tip down: \(phase) \(down ? "goes" : "is dropped")")
    check(PenTablet.stillGoes(message(phase, sample(0.5, 0.5)), tipDown: false) == up, "nowhere to land, its tip up: \(phase) \(up ? "goes" : "is dropped")")
}

// MARK: The Mac's cursor: standard, or an app's own (CursorClass, kind 50)

do {
    let standards: Set<Int> = [11, 22, 33]
    check(CursorClass.isStandard(fingerprint: 22, standards: standards, bitmapWidths: [32, 64], pointWidth: 32),
          "a standard cursor's fingerprint (the pointing hand: 1× and 2×): standard")
    check(!CursorClass.isStandard(fingerprint: 44, standards: standards, bitmapWidths: [68], pointWidth: 68),
          "Affinity's brush outline (68×68, one 1× image): an app's own")
    check(!CursorClass.isStandard(fingerprint: 44, standards: standards, bitmapWidths: [25, 50], pointWidth: 25),
          "another app's tool cursor (25×25, 1× and 2×): an app's own")
    check(CursorClass.isStandard(fingerprint: 44, standards: [], bitmapWidths: [28, 56, 140, 280], pointWidth: 28),
          "the window server's arrow (1×, 2×, 5×, 10×) with no table to match (the CLI): standard")
    check(CursorClass.isStandard(fingerprint: 44, standards: [], bitmapWidths: [23, 46, 115, 230], pointWidth: 23), "and its I-beam")
    check(!CursorClass.isStandard(fingerprint: 44, standards: [], bitmapWidths: [28, 56, 140], pointWidth: 28), "three images, none 10×: an app's own")
    check(!CursorClass.isStandard(fingerprint: 44, standards: [], bitmapWidths: [28, 56, 280], pointWidth: 28),
          "three images, one 10× (not the window server's set of four): an app's own")
    check(!CursorClass.isStandard(fingerprint: 44, standards: [], bitmapWidths: [10, 20, 40, 80], pointWidth: 10), "four images, the widest 8×: an app's own")
    check(!CursorClass.isStandard(fingerprint: 44, standards: [], bitmapWidths: [28, 56, 140, 280], pointWidth: 0), "no point size: an app's own (shown)")
    check(!CursorClass.isStandard(fingerprint: 44, standards: [], bitmapWidths: [], pointWidth: 28), "no images: an app's own")
}

// How often the cursor is read (CursorPace): one look every 50 ms.
do {
    var pace = CursorPace()
    var at = 100.0
    /// The reads in `seconds` of looks, the count of events `each` at each.
    func reads(_ seconds: Double, events each: (Int) -> UInt32) -> Int {
        var n = 0
        for k in 0..<Int((seconds * 20).rounded()) { if pace.reads(events: each(k), at: at) { n += 1 }; at += 0.05 }
        return n
    }
    check(reads(1, events: { _ in 7 }) == 20, "as it starts: every look")
    let idle = reads(10, events: { _ in 7 })
    check((18...22).contains(idle), "nothing touched: twice a second (\(idle) in 10 s)")
    check(reads(0.05, events: { _ in 8 }) == 1, "the Mac's own mouse or keys: at the very next look")
    check(reads(0.9, events: { _ in 8 }) == 18, "…and every look for a second after")
    check(reads(3, events: { UInt32($0) + 9 }) == 60, "while they go on: every look")
    _ = reads(5, events: { _ in 90 })
    pace.used(at: at)
    check(reads(0.5, events: { _ in 90 }) == 10, "a device's input: the same")
    _ = reads(5, events: { _ in .max })
    check(reads(0.5, events: { _ in 3 }) == 10, "the count wraps: input all the same")
}

// MARK: The device (PenStrokes)

check(PenStrokes.leaveDelay == 0.1 && PenStrokes.palmLinger == 0.5, "a tenth of a second before a leave; half a second of quiet after the tip lifts")
for (on, connected, host, generation, want) in [(true, true, 1 as Int?, 1, true), (true, true, 2, 1, true), (false, true, 1, 1, false),
                                               (true, false, 1, 1, false), (true, true, nil, 1, false), (true, true, 0, 1, false), (true, true, 1, 2, false)] {
    check(PenStrokes.penMode(switchOn: on, connected: connected, hostPencil: host, generation: generation) == want,
          "as a pen: switch \(on), connected \(connected), the Mac says \(host.map(String.init) ?? "nothing"), this build's \(generation): \(want)")
}
check(PenStrokes.pressure(force: 0, maximum: 4.1667) == 0 && PenStrokes.pressure(force: 4.1667, maximum: 4.1667) == 1, "no force 0, all of it 1")
check(near(PenStrokes.pressure(force: 1.25, maximum: 5), 0.25), "a quarter of the most it reports: 0.25")
check(PenStrokes.pressure(force: 9, maximum: 4) == 1 && PenStrokes.pressure(force: -1, maximum: 4) == 0, "clamped to 0…1")
check(PenStrokes.pressure(force: 1, maximum: 0) == 0 && PenStrokes.pressure(force: .nan, maximum: 4) == 0 && PenStrokes.pressure(force: 1, maximum: .infinity) == 0,
      "no maximum, or a force that is no number: no pressure")

func reading(_ x: Double, _ y: Double, p: Double? = nil, alt: Double? = nil, az: Double? = nil, at time: Double) -> PenStrokes.Reading {
    PenStrokes.Reading(x: x, y: y, pressure: p, altitude: alt, azimuth: az, time: time)
}
check(PenStrokes.message(PenInput.down, reading(0.123456, 0.5, p: 0.31, alt: 1.0, az: 0.5, at: 77.25)) == PenInput(phase: "down", samples: [PenSample(x: 0.12346, y: 0.5, p: 0.31, alt: 1, az: 0.5)]),
      "a down: one sample, rounded as the wire carries it, no time")
check(PenStrokes.message(PenInput.hover, reading(0.2, 0.3, alt: 0.9, az: -1, at: 5)).samples?.first?.p == nil, "a hover carries no pressure")
check(PenStrokes.message(PenInput.up, reading(0.2, 0.3, at: 5)).checked() != nil && PenStrokes.message(PenInput.cancel, reading(0.2, 0.3, at: 5)).checked() != nil,
      "an up and a cancel are messages a Mac takes")
check(PenStrokes.moves([], since: 1) == [], "no readings: no message")
// The times: milliseconds since the stroke's down (the Pencil's own clock, which the Mac's stroke clock
// times the stroke's events by), an elapsed time only; none on the down itself or on a hover.
check(PenStrokes.message(PenInput.up, reading(0.2, 0.3, at: 5.25), since: 5).samples?.first?.t == 250, "an up 0.25 s after its down: t 250 ms")
check(PenStrokes.message(PenInput.cancel, reading(0.2, 0.3, at: 7.0123), since: 7).samples?.first?.t == 12.3, "a cancel's time, to 0.1 ms")
check(PenStrokes.message(PenInput.hover, reading(0.2, 0.3, at: 9)).samples?.first?.t == nil, "a hover: no time")
check(PenStrokes.message(PenInput.up, reading(0.2, 0.3, at: 5), since: 5).samples?.first?.t == nil
      && PenStrokes.message(PenInput.up, reading(0.2, 0.3, at: 4.9), since: 5).samples?.first?.t == nil,
      "a reading at its down's time, or before it: no time (never 0 written out, never negative)")
check(PenStrokes.moves([reading(0.1, 0.5, at: 3)], since: nil).first?.samples?.first?.t == nil, "a stroke whose down is not known: no time")
do {
    let frame = 1.0 / 240
    let three = PenStrokes.moves([reading(0.1, 0.5, p: 0.2, at: 10 + frame), reading(0.2, 0.5, p: 0.3, at: 10 + 2 * frame),
                                  reading(0.3, 0.5, p: 0.4, at: 10 + 3 * frame)], since: 10)
    check(three == [PenInput(phase: "move", samples: [PenSample(x: 0.1, y: 0.5, p: 0.2, t: 4.2), PenSample(x: 0.2, y: 0.5, p: 0.3, t: 8.3),
                                                      PenSample(x: 0.3, y: 0.5, p: 0.4, t: 12.5)])],
          "a callback's three readings: one move, oldest first, each its milliseconds since the stroke's down")
    let many = (0..<70).map { reading(Double($0) / 100, 0.5, p: 0.5, at: 20 + Double($0 + 1) * frame) }
    let messages = PenStrokes.moves(many, since: 20)
    check(messages.map { $0.samples?.count ?? 0 } == [32, 32, 6], "70 readings after a stall: 32, 32 and 6")
    check(messages.allSatisfy { $0.phase == PenInput.move && $0.checked() != nil }, "each a move a Mac takes")
    check(messages.flatMap { $0.samples ?? [] }.map(\.x) == many.map { PenSample(x: $0.x, y: 0).x }, "every reading sent, in order")
    let times = messages.flatMap { $0.samples ?? [] }.compactMap(\.t)
    check(times.count == 70 && zip(times, times.dropFirst()).allSatisfy { $0 < $1 }, "every sample timed, rising across the messages")
    check(messages[0].samples?.first?.t == 4.2 && messages[2].samples?.first?.t == 270.8,
          "the 1st and the 65th reading: 4.2 and 270.8 ms since the down, whichever message carries them")
    check(PenStrokes.moves(Array(many.prefix(32)), since: 20).count == 1 && PenStrokes.moves(Array(many.prefix(33)), since: 20).count == 2,
          "32 fit one message, 33 take two")
}

// A stroke's mode is fixed as the tip lands.
do {
    var strokes = PenStrokes()
    check(strokes.stroke == nil && !strokes.hovering && !strokes.told && !strokes.canHover, "a new one: nothing")
    check(strokes.touchEnded(now: 1) == nil, "an end without a stroke: none")
    check(strokes.touchBegan(penMode: true, at: 1.5) == .pen && strokes.stroke == .pen && strokes.told, "the tip lands in pen mode: a pen's stroke, and the Mac is told")
    check(strokes.strokeBegan == 1.5, "the stroke's samples count their times from the down")
    check(strokes.touchEnded(now: 2) == .pen && strokes.stroke == nil && strokes.strokeBegan == nil, "its end goes as a pen's, and the stroke's start is forgotten")
    _ = strokes.touchBegan(penMode: true, at: 3)
    check(strokes.gone() && strokes.strokeBegan == nil, "the surface going forgets it too")
    var mouse = PenStrokes()
    check(mouse.touchBegan(penMode: false, at: 1) == .mouse && mouse.stroke == .mouse && !mouse.told, "the tip lands in mouse mode: the mouse's, and the Mac is told of no pen")
    check(mouse.hover(isPencil: true, penMode: true) == .ignore, "a hover during a stroke is not sent")
    check(mouse.touchEnded(now: 2) == .mouse, "its end goes as the mouse's")
}

// The leave.
do {
    var strokes = PenStrokes()
    check(strokes.hover(isPencil: true, penMode: true) == .pen && strokes.hovering && strokes.canHover && strokes.told, "a hover in pen mode goes as a pen's")
    strokes.hoverEnded(now: 10)
    check(!strokes.leaveDue(now: 10.05), "0.05 s after the hover ended: not yet")
    check(strokes.leaveDue(now: 10.1) && !strokes.told, "0.1 s after, neither touching nor hovering: the Pencil left")
    check(!strokes.leaveDue(now: 10.2), "once")
    // A hover that ends because the tip landed.
    _ = strokes.hover(isPencil: true, penMode: true)
    strokes.hoverEnded(now: 20)
    _ = strokes.touchBegan(penMode: true, at: 0)
    check(!strokes.leaveDue(now: 20.11), "the hover ended as the tip landed: no leave")
    _ = strokes.touchEnded(now: 21)
    _ = strokes.hover(isPencil: true, penMode: true)
    check(!strokes.leaveDue(now: 21.11), "the tip lifted and the hover began again: no leave")
    strokes.hoverEnded(now: 22)
    check(strokes.leaveDue(now: 22.11), "then the Pencil leaves: one leave")
    // The tip lifts straight out of range.
    _ = strokes.hover(isPencil: true, penMode: true); strokes.hoverEnded(now: 30); _ = strokes.touchBegan(penMode: true, at: 0); _ = strokes.touchEnded(now: 31)
    check(!strokes.leaveDue(now: 31.05) && strokes.leaveDue(now: 31.1), "a Pencil that can hover, lifted straight out of range: a leave 0.1 s after the lift")
}
do {
    var strokes = PenStrokes()   // a Pencil that cannot hover
    _ = strokes.touchBegan(penMode: true, at: 0)
    _ = strokes.touchEnded(now: 10)
    check(!strokes.leaveDue(now: 10.2) && strokes.told, "a Pencil that cannot hover sends no leave between strokes (the Mac lets its pen go by itself)")
    check(strokes.gone() && !strokes.told, "the surface going away: the Mac hears it left")
    check(!strokes.gone(), "once")
    var mouse = PenStrokes()
    check(mouse.hover(isPencil: true, penMode: false) == .mouse && mouse.canHover && !mouse.told, "a hover in mouse mode goes as the mouse's")
    mouse.hoverEnded(now: 5)
    check(!mouse.leaveDue(now: 5.2) && !mouse.gone(), "and no leave follows: the Mac was told of no pen")
    check(mouse.hover(isPencil: true, penMode: true) == .pen && mouse.told, "the switch turned on mid-hover: the next hover goes as a pen's")
}

// The stale hover as the tip lifts (an iPad Pro M4, iPadOS 27.0.1): one hover update while the tip is
// still down, carrying where the Pencil hovered before it landed. Sent as a move with the button
// down, it drew a line from the stroke's end back to its start, in both modes.
for penMode in [true, false] {
    var strokes = PenStrokes()
    _ = strokes.hover(isPencil: true, penMode: penMode)
    strokes.hoverEnded(now: 10)
    _ = strokes.touchBegan(penMode: penMode, at: 0)
    check(strokes.hover(isPencil: true, penMode: penMode) == .ignore, "\(penMode ? "pen" : "mouse") mode: a Pencil hover while the tip is down goes nowhere")
    check(strokes.hover(isPencil: false, penMode: penMode) == .ignore, "\(penMode ? "pen" : "mouse") mode: nor one that does not look like the Pencil's")
    check(!strokes.hovering, "and it does not count as hovering")
    _ = strokes.touchEnded(now: 11)
    check(strokes.hover(isPencil: true, penMode: penMode) == (penMode ? .pen : .mouse), "after the touch, hovers go again")
}
do {
    var strokes = PenStrokes()
    _ = strokes.hover(isPencil: true, penMode: true)
    strokes.hoverEnded(now: 10)
    _ = strokes.touchBegan(penMode: true, at: 0)
    _ = strokes.hover(isPencil: true, penMode: true)                // the stale one
    _ = strokes.touchEnded(now: 11)                                  // lifted straight out of range: no hover after
    check(strokes.leaveDue(now: 11.1), "a stale hover during the touch does not keep the Pencil hovering: the leave still comes")
    var fresh = PenStrokes()
    check(fresh.hover(isPencil: false, penMode: true) == .mouse && !fresh.hovering && !fresh.canHover,
          "the iPad's own pointer hovering: a pointer move, and no Pencil hovering")
}

// A resting palm.
do {
    var palm = PenStrokes.Palm()
    check(!palm.silent(strokeBeganAt: 5), "no Pencil yet: fingers speak")
    palm.pencil(touching: true, at: 20)
    check(palm.silent(strokeBeganAt: 10) && palm.silent(strokeBeganAt: 20.5) && palm.silent(strokeBeganAt: 0), "the tip on the glass: every finger stroke says nothing")
    check(palm.silent(strokeBeganAt: 30), "also one that begins long into the Pencil's stroke")
    palm.pencil(touching: false, at: 25)
    check(palm.silent(strokeBeganAt: 10), "a finger stroke from before the tip lifted stays silent to its end")
    check(palm.silent(strokeBeganAt: 25.4) && palm.silent(strokeBeganAt: 25.5), "one that begins within half a second of the lift: silent")
    check(!palm.silent(strokeBeganAt: 25.51) && !palm.silent(strokeBeganAt: 40), "one that begins later speaks")
    palm.pencil(touching: true, at: 41)
    check(palm.silent(strokeBeganAt: 40), "the tip lands again during it: silent")
    palm.pencil(touching: false, at: 42)
    check(palm.silent(strokeBeganAt: 40) && !palm.silent(strokeBeganAt: 43), "and to its end; the next one speaks")
}

// A Pencil's session through both ends: what the device sends, as the Mac posts it.
do {
    var device = PenStrokes()
    var mac = PenTablet()
    var posts: [Post] = []
    func send(_ input: PenInput, at now: Double) {
        guard let taken = Wire.decode(PenInput.self, from: Wire.encode(input)) else { check(false, "\(input.phase) does not survive the wire"); return }
        posts += mac.take(taken, from: ipad, now: now)
    }
    if device.hover(isPencil: true, penMode: true) == .pen { send(PenStrokes.message(PenInput.hover, reading(0.3, 0.5, alt: .pi / 4, az: 0, at: 1)), at: 1) }
    device.hoverEnded(now: 1.2)
    if device.touchBegan(penMode: true, at: 1.2) == .pen { send(PenStrokes.message(PenInput.down, reading(0.3, 0.5, p: 0.2, alt: .pi / 2, az: 0, at: 1.2)), at: 1.2) }
    check(!device.leaveDue(now: 1.31), "no leave as the tip lands")
    for message in PenStrokes.moves([reading(0.32, 0.5, p: 0.4, alt: .pi / 2, az: 0, at: 1.21), reading(0.34, 0.5, p: 0.6, alt: .pi / 2, az: 0, at: 1.214)],
                                    since: device.strokeBegan) { send(message, at: 1.214) }
    // The stale hover as the tip lifts, at where the Pencil hovered before it landed: nothing goes.
    check(device.hover(isPencil: true, penMode: true) == .ignore, "the stale hover as the tip lifts is not sent")
    let began = device.strokeBegan
    if device.touchEnded(now: 1.4) == .pen { send(PenStrokes.message(PenInput.up, reading(0.34, 0.5, at: 1.4), since: began), at: 1.4) }
    if device.leaveDue(now: 1.5) { send(PenInput(phase: PenInput.leave), at: 1.5) }
    let tilt = PenTablet.tilt(altitude: PenSample(x: 0, y: 0, alt: .pi / 4).alt, azimuth: 0)
    var liftedAt200 = lifted
    liftedAt200.elapsed = 200
    check(posts == [.enter, .move(place(0.3, 0.5), hovering(tilt.x, tilt.y)), .down(place(0.3, 0.5), drawing(0.2)),
                    .move(place(0.32, 0.5), drawing(0.4, at: 10)), .move(place(0.34, 0.5), drawing(0.6, at: 14)), .up(place(0.34, 0.5), liftedAt200), .leave],
          "a hover, a stroke and the Pencil leaving, end to end, each point of the stroke with its time since the down: \(posts)")
    check(!mac.inProximity && !mac.tipDown && !device.told, "both ends agree nothing is left")
}

// MARK: The stroke clock (PenClock: pull request #381's idea, on the stroke's own times)

check(PenTablet.point(PenSample(x: 0.5, y: 0.5, p: 0.5, t: 12.5), tipDown: true).elapsed == 12.5
      && PenTablet.point(PenSample(x: 0.5, y: 0.5), tipDown: false).elapsed == nil, "a point carries its sample's time, and none without one")
check(PenClock.minStep == 0.0005, "two times at least half a millisecond apart")
do {
    var clock = PenClock()
    check(clock.during(drawing(0.5, at: 10), now: 100) == nil, "no stroke down: no time (the event keeps macOS's)")
    check(clock.down(drawing(0.3), now: 100) == 100, "the down: timed as it is posted")
    check(clock.anchor == 100, "and the stroke's clock starts there")
    // Samples that crossed the network in a burst keep the spacing they were drawn with.
    let burst = [4.2, 8.3, 12.5, 16.7].map { clock.during(drawing(0.5, at: $0), now: 100.200) }
    check(burst.map { $0.map { ($0 - 100) * 1000 } }.enumerated().allSatisfy { i, ms in abs((ms ?? -1) - [4.2, 8.3, 12.5, 16.7][i]) < 1e-6 },
          "a burst 0.2 s late: each timed at the down's time plus its own t, \(burst)")
    check(clock.during(lifted, now: 100.3) == nil, "a point without its time: none")
    var up = lifted; up.elapsed = 30
    check(near(clock.during(up, now: 100.3) ?? 0, 100.030), "the up at its own time too")
    clock.end()
    check(clock.anchor == nil && clock.during(drawing(0.5, at: 40), now: 100.4) == nil, "after the up: nothing until the next down")
}
do {
    // The down came later than the rest (its message was held up): a point its time would put in the
    // future is timed now, and the stroke's clock moves back with it.
    var clock = PenClock()
    _ = clock.down(drawing(0.3), now: 50)
    check(clock.during(drawing(0.5, at: 30), now: 50.010) == 50.010, "30 ms in, but only 10 ms since the down arrived: timed now, never later")
    check(near(clock.anchor ?? 0, 49.980), "the stroke's clock moved back 20 ms")
    check(near(clock.during(drawing(0.5, at: 34), now: 50.020) ?? 0, 49.980 + 0.034), "the next one by the moved clock")
}
do {
    // In order: never before the last time given, at least minStep after it, unless that passes now.
    var clock = PenClock()
    _ = clock.down(drawing(0.3), now: 10)
    let a = clock.during(drawing(0.5, at: 5), now: 10.1) ?? 0
    let b = clock.during(drawing(0.5, at: 5), now: 10.1) ?? 0
    let c = clock.during(drawing(0.5, at: 3), now: 10.1) ?? 0
    check(near(a, 10.005) && near(b, 10.0055) && near(c, 10.006), "the same time twice, then an earlier one: half a millisecond apart, in order (\(a), \(b), \(c))")
    let d = clock.during(drawing(0.5, at: 1_000_000), now: 10.2) ?? 0
    check(d == 10.2, "a time far past now: now")
    let e = clock.during(drawing(0.5, at: 1_000_001), now: 10.2) ?? 0
    check(e == 10.2, "and one more at the same now: still now, never after it")
    let f = clock.down(drawing(0.3, at: 1e300), now: 10.2)
    check(f == 10.2 && clock.during(drawing(0.5, at: .greatestFiniteMagnitude), now: 10.3) == 10.3, "huge times: held to now, no trap")
}
do {
    // A down that carries a time of its own (none from a device): the stroke counts from its t 0.
    var clock = PenClock()
    _ = clock.down(drawing(0.3, at: 5), now: 20)
    check(near(clock.anchor ?? 0, 19.995) && near(clock.during(drawing(0.5, at: 15), now: 21) ?? 0, 20.010), "a down at 5 ms: the stroke's 15 ms 10 ms after it")
}
check(PenClock.timestamp(1.5) == 1_500_000_000 && PenClock.timestamp(470_740.345632041) == 470_740_345_632_041,
      "a time as nanoseconds on the event clock")
check([0, -1, .nan, .infinity, 1e10].allSatisfy { PenClock.timestamp($0) == 0 }, "anything else: 0, which macOS replaces with the time it posts at")
do {
    func mode(_ value: String?) -> (Bool, String?) {
        let m = PenClock.mode(environment: value.map { [PenClock.variable: $0] } ?? [:]); return (m.arrival, m.line)
    }
    check(PenClock.variable == "SILL_TEST_PEN_CLOCK", "the TEST ONLY variable's name")
    check(mode(nil) == (false, nil) && mode("") == (false, nil), "unset: the stroke clock, and no line")
    check(mode("arrival") == (true, "TEST: an Apple Pencil's events are timed as they are posted, not by the Pencil's own clock (SILL_TEST_PEN_CLOCK=arrival)."),
          "arrival: no stroke clock, said once")
    check(mode("stroke") == (false, "TEST: an Apple Pencil's events are timed by the Pencil's own clock, as without SILL_TEST_PEN_CLOCK."), "stroke: as without it")
    check(mode("ARRIVAL").0 == false && mode("x<y>").1 == "SILL_TEST_PEN_CLOCK ignored: it takes arrival or stroke; a Pencil's events are timed by its own clock.",
          "anything else: ignored, and its value never echoed")
}
// Random strokes with random network delays: the times never pass now, never go back, and keep the
// Pencil's spacing exactly while nothing held them.
do {
    var rnd = Random(state: 0x5111_175)
    var strokes = 0, kept = 0, held = 0
    for _ in 0..<3_000 {
        var clock = PenClock()
        var now = Double(rnd.below(1_000_000))
        var last = 0.0
        for _ in 0..<(1 + rnd.below(4)) {
            strokes += 1
            now += rnd.unit() * 2
            let down = clock.down(drawing(0.3), now: now)
            if down < last || down > now { check(false, "a down timed \(down) after \(last), now \(now)"); break }
            last = down
            var t = 0.0, previous: (time: Double, t: Double)? = nil
            for _ in 0..<(1 + rnd.below(60)) {
                t += [4.1667, 4.1667, 8.333, 0, 30][rnd.below(5)]
                now += [0, 0, 0.004, 0.0042, 0.03, 0.25][rnd.below(6)]          // bursts and stalls
                guard let time = clock.during(drawing(0.5, at: t), now: now) else { check(false, "a point of a stroke untimed"); break }
                if time > now + 1e-12 { check(false, "timed after now: \(time) > \(now)") }
                if time < last { check(false, "timed back: \(time) < \(last)") }
                if let p = previous, t - p.t >= 1, abs((time - p.time) - (t - p.t) / 1000) < 1e-9 { kept += 1 } else if previous != nil { held += 1 }
                previous = (time, t); last = time
            }
            clock.end()
        }
    }
    check(strokes > 6_000 && kept > 50_000 && held > 1_000, "\(strokes) random strokes: \(kept) intervals kept as drawn, \(held) held to now or to order")
}

// MARK: Smooth Pencil Lines (PenSmoothing: pull request #381's 1€ filter)

check(PenSmoothing.minCutoff == 1.1 && PenSmoothing.beta == 11 && PenSmoothing.derivativeCutoff == 4 && PenSmoothing.rate == 240,
      "#381's numbers: 1.1 Hz, 11 Hz a frame width a second, 4 Hz, 240 readings a second")
check(near(PenSmoothing.alpha(rate: 240, cutoff: 1 / (2 * .pi) * 240), 0.5), "a low-pass at a cutoff of rate/2π takes half of each reading")
do {
    // A tip held still: it stays where it is, nothing drifts.
    var f = PenSmoothing(aspect: 0.625)
    f.begin(reading(0.4, 0.6, p: 0.5, at: 0))
    var out = reading(0, 0, at: 0)
    for i in 1...240 { out = f.smooth(reading(0.4, 0.6, p: 0.5, at: Double(i) / 240)) }
    check(near(out.x, 0.4) && near(out.y, 0.6) && out.pressure == 0.5, "a still tip stays put, its pressure untouched")
}
do {
    // A slow, shaky line (a hand's tremor of ±0.002 at 10 Hz on 0.05 frame widths a second): steadied.
    var f = PenSmoothing(aspect: 1)
    f.begin(reading(0.2, 0.5, at: 0))
    var rawWobble = 0.0, outWobble = 0.0
    for i in 1...480 {
        let t = Double(i) / 240
        let wobble = 0.002 * sin(2 * .pi * 10 * t)
        let out = f.smooth(reading(0.2 + 0.05 * t, 0.5 + wobble, at: t))
        if i > 120 { rawWobble = max(rawWobble, abs(wobble)); outWobble = max(outWobble, abs(out.y - 0.5)) }
    }
    check(outWobble < rawWobble * 0.35, "a slow shaky line: its tremor cut to \(String(format: "%.0f", 100 * outWobble / rawWobble))% of what it was")
}
func lagMs(speed: Double) -> Double {
    var f = PenSmoothing(aspect: 1)
    f.begin(reading(0.1, 0.5, at: 0))
    var out = reading(0, 0, at: 0)
    for i in 1...240 { out = f.smooth(reading(0.1 + speed * Double(i) / 240, 0.5, at: Double(i) / 240)) }
    return (0.1 + speed - out.x) / speed * 1000
}
func lagMs(speed: Double, rate: Double) -> Double {
    var f = PenSmoothing(aspect: 1)
    f.begin(reading(0.1, 0.5, at: 0))
    var out = reading(0, 0, at: 0)
    let n = Int(rate)
    for i in 1...n { out = f.smooth(reading(0.1 + speed * Double(i) / rate, 0.5, at: Double(i) / rate)) }
    return (0.1 + speed - out.x) / speed * 1000
}
check(abs(lagMs(speed: 0.05, rate: 120) - lagMs(speed: 0.05, rate: 240)) < 5, "the same lag at 120 readings a second as at 240: the rate is measured")
do {
    // Two readings a tenth of a millisecond apart are taken as 480 a second at most, and the jump's speed
    // through its own filter: the line moves about a quarter of the way.
    var f = PenSmoothing(aspect: 1)
    f.begin(reading(0.3, 0.5, at: 0))
    let out = f.smooth(reading(0.4, 0.5, at: 0.0001))
    check(out.x > 0.32 && out.x < 0.333, "a jump 0.1 ms after the down: to \(out.x)")
}
let slowLag = lagMs(speed: 0.05), fastLag = lagMs(speed: 1)
check(slowLag > 70 && slowLag < 130, "a slow stroke (a twentieth of the frame a second) follows the tip about 0.1 s behind: \(Int(slowLag)) ms")
check(fastLag > 0 && fastLag < 20, "a fast one (a frame width a second) within 20 ms: \(Int(fastLag)) ms")
do {
    // The speed in frame widths whichever way the stroke goes: a frame wider than tall (aspect 0.5)
    // moving down at half a height a second is as slow as moving right at a quarter width.
    var right = PenSmoothing(aspect: 0.5), down = PenSmoothing(aspect: 0.5)
    right.begin(reading(0.1, 0.1, at: 0)); down.begin(reading(0.1, 0.1, at: 0))
    var r = reading(0, 0, at: 0), d = reading(0, 0, at: 0)
    for i in 1...240 {
        let t = Double(i) / 240
        r = right.smooth(reading(0.1 + 0.25 * t, 0.1, at: t))
        d = down.smooth(reading(0.1, 0.1 + 0.5 * t, at: t))
    }
    check(abs((0.35 - r.x) / 0.25 - (0.6 - d.y) / 0.5) < 1e-9, "the same lag in time across and down a frame half as tall as wide")
}
do {
    var f = PenSmoothing()
    let first = f.smooth(reading(0.3, 0.3, p: 0.7, at: 5))
    check(first == reading(0.3, 0.3, p: 0.7, at: 5), "a first reading without a down: taken as it is, the filter starts there")
    let same = f.smooth(reading(0.3, 0.3, at: 5))
    check(same.x.isFinite && same.y.isFinite && near(same.x, 0.3), "two readings at one time: no division by nothing")
    let bad = f.smooth(reading(.nan, 0.3, at: 6))
    check(bad.x.isNaN && f.smooth(reading(0.31, 0.3, at: 6.01)).x.isFinite, "a reading that is no number: passed on, and the filter starts again after it")
    check(PenSmoothing(aspect: .nan).aspect == 1 && PenSmoothing(aspect: 0).aspect == 1 && PenSmoothing(aspect: 0.75).aspect == 0.75,
          "an aspect that is no number, or none: 1")
}

// MARK: This device's Pencil switches (PencilSettings)

check(PencilSettings.pressureKey == "Sill.pencilPressure" && PencilSettings.ignoreFingersKey == "Sill.pencilIgnoreFingers"
      && PencilSettings.smoothingKey == "Sill.pencilSmoothing" && PencilSettings.brushOutlineKey == "Sill.pencilBrushOutline", "the four keys")
do {
    let fresh = PencilSettings(stored: { _ in nil })
    check(!fresh.pressure && fresh.ignoreFingers && !fresh.smoothing && !fresh.brushOutline,
          "never set: Pencil Pressure and Tilt off, Ignore Fingers While Drawing on, Smooth Pencil Lines and Brush Outline off")
    check(fresh == PencilSettings(), "the same as the defaults")
    let all = PencilSettings(stored: { [PencilSettings.pressureKey: true, PencilSettings.ignoreFingersKey: false,
                                        PencilSettings.smoothingKey: true, PencilSettings.brushOutlineKey: true][$0] })
    check(all.pressure && !all.ignoreFingers && all.smoothing && all.brushOutline, "each as it was set")
}
check(PencilSettings.macTakes(1) && PencilSettings.macTakes(2) && !PencilSettings.macTakes(nil) && !PencilSettings.macTakes(0)
      && !PencilSettings.macTakes(1, generation: 2), "the Mac takes this build's pen: its pencil at least this build's generation")
check(!PencilSettings(pressure: false).showsRowsUnder(hostPencil: 1) && !PencilSettings(pressure: true).showsRowsUnder(hostPencil: nil)
      && PencilSettings(pressure: true).showsRowsUnder(hostPencil: 1), "the rows under it only while it is on and the Mac takes a pen")
for pen in [false, true] {
    for on in [false, true] {
        check(PencilSettings(ignoreFingers: on).palmRule(penMode: pen) == (pen && on), "the palm rule, pen \(pen), switch \(on)")
        check(PencilSettings(smoothing: on).smooths(penMode: pen) == (pen && on), "smoothing, pen \(pen), switch \(on)")
        check(PencilSettings(brushOutline: on).showsOutline(penMode: pen) == (pen && on), "the brush outline, pen \(pen), switch \(on)")
    }
}
check(PencilSettings.pressureFootnote(on: false, hostPencil: 1, mac: "Studio") == "Apple Pencil works as a mouse while this is off.", "off: the mouse")
check(PencilSettings.pressureFootnote(on: true, hostPencil: nil, mac: "Studio") == "Update Sill on Studio to use this.", "a Mac without it: update")
check(PencilSettings.pressureFootnote(on: true, hostPencil: 1, mac: "Studio")
      == "Apple Pencil draws with pressure and tilt in Mac apps that support drawing tablets.", "on: what it does")
check(PencilSettings.pressureTitle == "Pencil Pressure and Tilt" && PencilSettings.ignoreFingersTitle == "Ignore Fingers While Drawing"
      && PencilSettings.smoothingTitle == "Smooth Pencil Lines" && PencilSettings.brushOutlineTitle == "Brush Outline While Hovering", "the titles")
check(PencilSettings.ignoreFingersFootnote == "While Apple Pencil touches the screen, and for half a second after it lifts, your hand and fingers send nothing to the Mac."
      && PencilSettings.smoothingFootnote == "Steadies slow, shaky lines before they reach the Mac. The line follows the tip a little behind."
      && PencilSettings.brushOutlineFootnote == "While Apple Pencil hovers, shows the drawing app’s own brush outline under it.", "the words under them")
check(PenStrokes.palmLinger == 0.5, "the half second the palm rule's words say")

// MARK: Random sessions against a model

/// SplitMix64: the same sessions every run.
struct Random {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func unit() -> Double { Double(next() % 10_001) / 10_000 }
}

/// What the Mac would hold after the posts so far, as InputInjector keeps it: the pen's own button
/// (`penHolds`; kind 8's buttons are apart from it, as Sidecar's Pencil's are) and whether the pen is
/// in range.
struct Mac {
    var penHolds = false, inRange = false
    var problems: [String] = []
    var enters = 0, leaves = 0, penDowns = 0, penUps = 0

    mutating func post(_ posts: [Post]) {
        for item in posts {
            switch item {
            case .enter:
                if inRange { problems.append("an enter while in range") }
                inRange = true; enters += 1
            case .leave:
                if !inRange { problems.append("a leave while out of range") }
                if penHolds { problems.append("a leave with the pen's button down") }
                inRange = false; leaves += 1
            case .move(_, let point):
                if !inRange { problems.append("a point out of range") }
                if point.tipDown != penHolds { problems.append("a move's tip \(point.tipDown) with the pen's button \(penHolds)") }
                if point.tipDown, point.pressure < PenTablet.pressureFloor { problems.append("a drag under the floor") }
                if !point.tipDown, point.pressure != 0 { problems.append("pressure with the tip up") }
            case .down(_, let point):
                if !inRange { problems.append("a down out of range") }
                if penHolds { problems.append("a down with the pen's button down") }
                if !point.tipDown || point.pressure < PenTablet.pressureFloor { problems.append("a down without its tip or pressure") }
                penHolds = true; penDowns += 1
            case .up(_, let point):
                if !inRange { problems.append("an up out of range") }
                if !penHolds { problems.append("an up the pen did not press") }
                if point.tipDown || point.pressure != 0 { problems.append("an up with its tip or pressure") }
                penHolds = false; penUps += 1
            }
        }
    }
}

var random = Random(state: 0x51_11)
var sessions = 0, sessionProblems = 0, posted = 0
let phases = PenInput.phases + ["squeeze"]
for _ in 0..<5_000 {
    var pen = PenTablet()
    var mac = Mac()
    var now = 0.0
    var gone: Set<ObjectIdentifier> = []
    for _ in 0..<80 {
        now += [0.004, 0.004, 0.02, 0.3, 1.2][random.below(5)]
        mac.post(pen.idle(now: now))                      // the injector's wait, whenever it is due
        let device = random.below(4) == 0 ? phone : ipad
        switch random.below(10) {
        case 0...6:
            guard !gone.contains(device) else { continue }
            let phase = phases[random.below(phases.count)]
            let count = [0, 1, 1, 1, 2, 3, 33][random.below(7)]
            let samples = (0..<count).map { _ in sample(random.unit(), random.unit(), p: random.below(5) == 0 ? nil : random.unit() * 1.2,
                                                         alt: random.below(3) == 0 ? nil : random.unit() * 1.6, az: random.unit() * 6.3 - 3.1) }
            let posts = pen.take(PenInput(phase: phase, samples: samples.isEmpty ? nil : samples), from: device, now: now)
            mac.post(posts); posted += posts.count
        case 7, 8:
            break   // mouse input (kind 8) from any device: the tablet is not told of it, and only time passes
        default:
            let posts = pen.deviceLeft(device)
            mac.post(posts); posted += posts.count
            gone.insert(device)
        }
        if pen.inProximity != mac.inRange || pen.tipDown != mac.penHolds {
            mac.problems.append("the tablet says in range \(pen.inProximity), tip \(pen.tipDown); the Mac has \(mac.inRange), \(mac.penHolds)")
        }
        if !mac.problems.isEmpty { break }
    }
    mac.post(pen.releaseAll())
    if mac.inRange || mac.penHolds { mac.problems.append("the host's end left the pen in range or its button down") }
    if mac.penDowns != mac.penUps { mac.problems.append("\(mac.penDowns) downs, \(mac.penUps) ups") }
    if mac.enters != mac.leaves { mac.problems.append("\(mac.enters) enters, \(mac.leaves) leaves") }
    sessions += 1
    if !mac.problems.isEmpty {
        sessionProblems += 1
        if sessionProblems <= 3 { print("FAIL: session \(sessions): \(mac.problems[0])") }
    }
}
check(sessionProblems == 0, "\(sessionProblems) of \(sessions) random sessions broke an invariant")
check(posted > 20_000, "the sessions posted enough to mean something: \(posted)")

// PenEvents: the events themselves, as an app gets them (serialized, read back, through AppKit). Built
// only: nothing is posted. What the pen is (issue #766): an app has the proximity event alone to go by.
func delivered(_ event: CGEvent?) -> (cg: CGEvent, ns: NSEvent)? {
    guard let data = event?.data, let copy = CGEvent(withDataAllocator: nil, data: data), let ns = NSEvent(cgEvent: copy) else { return nil }
    return (copy, ns)
}
for entering in [true, false] {
    let name = entering ? "enter" : "leave"
    guard let (cg, ns) = delivered(PenEvents.proximity(entering: entering, source: nil)), ns.type == .tabletProximity else {
        check(false, "the \(name) is no proximity event"); continue
    }
    check(ns.isEnteringProximity == entering, "the \(name) says entering \(ns.isEnteringProximity)")
    check(ns.pointingDeviceType == .pen, "the \(name)'s pointer type \(ns.pointingDeviceType.rawValue), not a pen's")
    // The rule apps' toolkits go by: a stylus's code has 2 in its low bits, and is not the airbrush's.
    let code = ns.vendorPointingDeviceType
    check(code & 0x0006 == 0x0002 && code & 0x0F06 != 0x0902, "the \(name)'s tool code 0x\(String(code, radix: 16)) is no stylus's")
    check(code == 0x0802, "the \(name)'s tool code 0x\(String(code, radix: 16)), not a general stylus's")
    check(ns.uniqueID >> 32 == 0x0802, "the \(name)'s unique ID 0x\(String(ns.uniqueID, radix: 16)) does not say the tool code above its number")
    check(ns.uniqueID & 0xFFFF_FFFF == 0x5111 && ns.pointingDeviceSerialNumber == 0x5111, "the \(name)'s pen is number \(ns.pointingDeviceSerialNumber)")
    check(ns.deviceID == 0x5111 && ns.pointingDeviceID == 1, "the \(name)'s device \(ns.deviceID), pointer \(ns.pointingDeviceID)")
    check(ns.capabilityMask == 0x05C1, "the \(name)'s capabilities 0x\(String(ns.capabilityMask, radix: 16)), not what a point fills")
    check(cg.getIntegerValueField(.tabletProximityEventVendorID) == 0, "the \(name) names a maker")
}
let pointKinds: [(CGEventType, Bool)] = [(.leftMouseDown, true), (.leftMouseDragged, true), (.leftMouseUp, false), (.mouseMoved, false)]
for (type, tipDown) in pointKinds {
    let pressure = tipDown ? 0.3 : 0
    let mouse = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: 40, y: 30), mouseButton: .left)
    if let mouse { PenEvents.stamp(mouse, with: PenPoint(pressure: pressure, tiltX: 0.5, tiltY: -0.25, tipDown: tipDown)) }
    guard let (cg, ns) = delivered(mouse), ns.subtype == .tabletPoint else { check(false, "type \(type.rawValue): no tablet point"); continue }
    check(ns.deviceID == 0x5111, "type \(type.rawValue): device \(ns.deviceID), not the proximity event's")
    check(abs(Double(ns.pressure) - pressure) <= 1.0 / 65535, "type \(type.rawValue): AppKit reads pressure \(ns.pressure), not \(pressure) in 16 bits")
    check(cg.getDoubleValueField(.mouseEventPressure) == 0, "type \(type.rawValue): the mouse event's own pressure is set, and AppKit then reads its 8 bits")
    check(abs(Double(ns.tilt.x) - 0.5) < 0.001 && abs(Double(ns.tilt.y) + 0.25) < 0.001, "type \(type.rawValue): tilt \(ns.tilt)")
    check(cg.getIntegerValueField(.tabletEventPointButtons) == (tipDown ? 1 : 0), "type \(type.rawValue): the tip's button")
}

print(failures == 0 ? "ok: \(checks) checks, \(sessions) random sessions" : "\(failures) of \(checks) checks failed")
exit(failures == 0 ? 0 : 1)
