// TEST ONLY (Tests/touchrig, never in the app): drives the real TrackpadSurface (TrackpadView.swift) and
// InputOverlayView (InputOverlay.swift) with synthesized one- to five-finger touches (TouchSynth), and
// logs every InputEvent each would send to the Mac and every gesture it decides. Nothing leaves the
// process: `send` and `sendGesture` only log. H7 of docs/trackpad-gestures-plan.md runs it twice, on
// the surfaces before the gestures and on this branch's, and compare.py judges the two logs.
//
// Environment (simctl launch's SIMCTL_CHILD_ prefix): RIG_SWITCH=off makes `sendGesture` answer false,
// as StreamClient does with the device's switch off; RIG_HOLD=off turns the device's Hold, Then Drag off
// (#292; on by default, as on a fresh install); RIG_TRACE=1 also logs recognizer transitions.
import UIKit

// MARK: - Log

final class RigLog {
    static var t0 = CACurrentMediaTime()
    static var lines: [String] = []
    static func log(_ s: String) {
        let ms = Int((CACurrentMediaTime() - t0) * 1000)
        lines.append(String(format: "%5d ", ms) + s)
    }
    static func flush(_ title: String) {
        print("=== \(title)")
        lines.forEach { print($0) }
        lines = []
    }
}

func f(_ d: Double) -> String { String(format: "%.4f", d) }
func describe(_ e: InputEvent) -> String {
    switch e {
    case .pointer(let a, let x, let y): return "pointer.\(a.rawValue)(\(f(x)),\(f(y)))"
    case .scroll(_, _, let dx, let dy): return "scroll(\(f(dx)),\(f(dy)))"
    case .scrollGesture(let p, _, _, let against): return "scrollGesture.\(p.rawValue)" + (against == true ? " against" : "")
    case .magnify(let p, _, _, let a): return "magnify.\(p.rawValue)(\(f(a)))"
    case .rotate(let p, _, _, let d): return "rotate.\(p.rawValue)(\(f(d)))"
    case .key(let u, let d, let m): return "key(0x\(String(u, radix: 16)) \(d ? "down" : "up") mods=0x\(String(m, radix: 16)))"
    case .text(let s): return "text(\(s.debugDescription))"
    case .inputSource(let l): return "inputSource(\(l ?? "caps lock"))"
    case .specialKey(let n, let m): return "specialKey(\(n) mods=0x\(String(m, radix: 16)))"
    case .combination(let c, let m): return "combination(\(c) mods=0x\(String(m, radix: 16)))"
    }
}

// MARK: - Recognizer tracing (RIG_TRACE=1)

final class Tracer: NSObject {
    static let shared = Tracer()
    private var names: [ObjectIdentifier: String] = [:]
    private var observations: [NSKeyValueObservation] = []
    private var last: [ObjectIdentifier: UIGestureRecognizer.State] = [:]
    func trace(_ g: UIGestureRecognizer, as name: String) {
        let id = ObjectIdentifier(g)
        names[id] = name
        observations.append(g.observe(\.state, options: [.new]) { [weak self] g, _ in
            guard let self, self.last[id] != g.state else { return }
            self.last[id] = g.state
            if g.state != .changed { RigLog.log("  [\(self.names[id] ?? "?")] \(g.state.rawValue) n=\(g.numberOfTouches)") }
        })
    }
}

// MARK: - Scenarios

enum Step {
    case begin([CGPoint])
    case move([CGPoint])
    case end([Int])
    case cancel
    case wait(Int)
    /// The picture's zoom (#65): set to `factor` about a point of the overlay (from 1×), and logged.
    case zoom(CGFloat, CGPoint)
    case logZoom
    /// Full screen (docs/full-screen-plan.md): the surfaces against the window's left edge (true), or back
    /// inside their margins.
    case edgeLayout(Bool)
    /// The swipe in from the left edge listening (the controls hidden), or not (shown: nothing listens).
    case reveal(Bool)
    /// A measuring pan on the overlay (beside everything, taking nothing) says where UIKit lets a pan begin.
    case measure(Bool)
    /// Trackpad mode (TouchMode, #178): a third surface, the trackpad laid over the overlay as the app lays it over
    /// the picture, shown (true) or hidden again.
    case padOver(Bool)
    /// Zoom from the Trackpad (#508) on or off for the on-screen trackpad's strokes, whose picture is the rig's own.
    case trackpadZooms(Bool)
}

/// UIKit's own pan threshold, measured: a pan beside every other recognizer, taking no touch, that logs its
/// translation as it begins (full screen's swipe in judges a touch at the left edge after 8 pt, before a pan
/// would begin, so a drag it lets go is not even late: docs/full-screen-plan.md).
final class PanProbe: NSObject, UIGestureRecognizerDelegate {
    let pan = UIPanGestureRecognizer()
    override init() {
        super.init()
        pan.addTarget(self, action: #selector(moved))
        pan.cancelsTouchesInView = false
        pan.delaysTouchesEnded = false
        pan.delegate = self
        pan.isEnabled = false
    }
    @objc func moved() {
        if pan.state == .began {
            let t = pan.translation(in: pan.view)
            RigLog.log(String(format: "[measure] a pan begins at %.1f pt (%.1f, %.1f)", hypot(t.x, t.y), t.x, t.y))
        }
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
let panProbe = PanProbe()

enum Gesture {
    static let spacing: CGFloat = 62

    static func fingers(_ n: Int, around c: CGPoint) -> [CGPoint] {
        // A slight arc, as fingers of one hand land.
        let offsets: [CGPoint]
        switch n {
        case 5: offsets = [CGPoint(x: -2, y: 0.4), CGPoint(x: -1, y: 0.2), CGPoint(x: 0, y: -0.15), CGPoint(x: 1, y: 0.1), CGPoint(x: 2, y: 0.5)]
        case 4: offsets = [CGPoint(x: -1.5, y: 0.25), CGPoint(x: -0.5, y: -0.15), CGPoint(x: 0.5, y: -0.2), CGPoint(x: 1.5, y: 0.2)]
        case 3: offsets = [CGPoint(x: -1, y: 0.2), CGPoint(x: 0, y: -0.15), CGPoint(x: 1, y: 0.1)]
        case 2: offsets = [CGPoint(x: -0.5, y: 0), CGPoint(x: 0.5, y: -0.1)]
        default: offsets = [.zero]
        }
        return offsets.map { CGPoint(x: c.x + $0.x * spacing, y: c.y + $0.y * spacing) }
    }

    /// Lands `start` one finger per `stagger` frames (0: all in one event), holds `hold` frames, moves
    /// every finger to `end` over `frames` frames, then lifts one per `liftStagger` frames.
    static func stroke(_ start: [CGPoint], to end: [CGPoint], frames: Int, stagger: Int = 1, hold: Int = 0,
                       liftStagger: Int = 1) -> [Step] {
        var steps: [Step] = []
        if stagger == 0 { steps.append(.begin(start)) } else {
            for (i, p) in start.enumerated() {
                steps.append(.begin([p]))
                if i < start.count - 1, stagger > 1 { steps.append(.wait(stagger - 1)) }
            }
        }
        if hold > 0 { steps.append(.wait(hold)) }
        for k in 1...max(frames, 1) {
            let t = CGFloat(k) / CGFloat(max(frames, 1))
            steps.append(.move(zip(start, end).map { CGPoint(x: $0.x + ($1.x - $0.x) * t, y: $0.y + ($1.y - $0.y) * t) }))
        }
        if liftStagger == 0 { steps.append(.end(Array(0..<start.count))) } else {
            for i in 0..<start.count {
                steps.append(.end([0]))
                if i < start.count - 1, liftStagger > 1 { steps.append(.wait(liftStagger - 1)) }
            }
        }
        return steps
    }

    static func swipe(_ n: Int, at c: CGPoint, dx: CGFloat, dy: CGFloat, frames: Int = 10, stagger: Int = 1,
                      hold: Int = 0, liftStagger: Int = 1) -> [Step] {
        let s = fingers(n, around: c)
        return stroke(s, to: s.map { CGPoint(x: $0.x + dx, y: $0.y + dy) }, frames: frames, stagger: stagger,
                      hold: hold, liftStagger: liftStagger)
    }

    static func pinch(_ n: Int, at c: CGPoint, scale: CGFloat, frames: Int = 12, stagger: Int = 1) -> [Step] {
        let s = fingers(n, around: c)
        let centroid = CGPoint(x: s.map(\.x).reduce(0, +) / CGFloat(n), y: s.map(\.y).reduce(0, +) / CGFloat(n))
        let e = s.map { CGPoint(x: centroid.x + ($0.x - centroid.x) * scale, y: centroid.y + ($0.y - centroid.y) * scale) }
        return stroke(s, to: e, frames: frames, stagger: stagger)
    }

    static func tap(_ n: Int, at c: CGPoint, holdFrames: Int = 4) -> [Step] {
        let s = fingers(n, around: c)
        return [.begin(s), .wait(holdFrames), .end(Array(0..<n))]
    }
}

/// Every scenario, the same on both surfaces: the one- and two-finger strokes whose events must not
/// change, and the three-, four- and five-finger strokes of the plan's §2.1 table.
func scenarios(_ c: CGPoint) -> [(String, [Step])] {
    var out: [(String, [Step])] = [
        ("1-finger tap", Gesture.tap(1, at: c)),
        ("1-finger drag right 120", Gesture.swipe(1, at: c, dx: 120, dy: 0, frames: 12)),
        ("1-finger hold 0.6 s, then move 60 and lift", Gesture.swipe(1, at: c, dx: 60, dy: 30, frames: 10, hold: 36)),
        ("2-finger scroll up 150 (flick)", Gesture.swipe(2, at: c, dx: 0, dy: -150, frames: 8)),
        ("2-finger scroll down 90, slowly", Gesture.swipe(2, at: c, dx: 0, dy: 90, frames: 40)),
        ("2-finger tap", Gesture.tap(2, at: c)),
        ("3-finger swipe up, landing 16 ms apart", Gesture.swipe(3, at: c, dx: 0, dy: -180, frames: 10)),
        ("3-finger swipe up, landing together", Gesture.swipe(3, at: c, dx: 0, dy: -180, frames: 10, stagger: 0, liftStagger: 0)),
        ("3-finger swipe left, landing 16 ms apart", Gesture.swipe(3, at: c, dx: -200, dy: 0, frames: 10)),
        ("3-finger swipe right, landing 16 ms apart", Gesture.swipe(3, at: c, dx: 200, dy: 0, frames: 10)),
        ("3-finger swipe down, landing 50 ms apart", Gesture.swipe(3, at: c, dx: 0, dy: 180, frames: 10, stagger: 3)),
        ("3-finger pinch in (to 0.45)", Gesture.pinch(3, at: c, scale: 0.45)),
        ("3-finger spread (to 1.8)", Gesture.pinch(3, at: c, scale: 1.8)),
        ("3-finger rest 0.6 s, then swipe up", Gesture.swipe(3, at: c, dx: 0, dy: -180, frames: 10, stagger: 1, hold: 36)),
        ("3-finger tap", Gesture.tap(3, at: c)),
    ]
    let f3 = Gesture.fingers(3, around: c)
    var nudge: [Step] = [.begin([f3[0]])]
    for k in 1...3 { nudge.append(.move([CGPoint(x: f3[0].x, y: f3[0].y - CGFloat(k) * 4)])) }
    nudge.append(.begin([f3[1]])); nudge.append(.begin([f3[2]]))
    for k in 1...10 {
        nudge.append(.move([CGPoint(x: f3[0].x, y: f3[0].y - 12 - CGFloat(k) * 17), CGPoint(x: f3[1].x, y: f3[1].y - CGFloat(k) * 17),
                            CGPoint(x: f3[2].x, y: f3[2].y - CGFloat(k) * 17)]))
    }
    nudge += [.end([0]), .end([0]), .end([0])]
    out.append(("3-finger swipe up, first finger moves 12 pt before the others land", nudge))
    // Two scrolling, then a third lands 133 ms after the first and all carry on: never a gesture.
    let two = Gesture.fingers(2, around: c)
    let third = CGPoint(x: c.x + 1.5 * Gesture.spacing, y: c.y)
    var late: [Step] = [.begin([two[0]]), .begin([two[1]])]
    for k in 1...6 { late.append(.move(two.map { CGPoint(x: $0.x, y: $0.y - CGFloat(k) * 10) })) }
    late.append(.begin([CGPoint(x: third.x, y: third.y - 60)]))
    for k in 1...10 {
        let d = 60 + CGFloat(k) * 12
        late.append(.move((two + [third]).map { CGPoint(x: $0.x, y: $0.y - d) }))
    }
    late += [.end([0]), .end([0]), .end([0])]
    out.append(("2 fingers scroll 60, a 3rd lands 133 ms after the first, all move 120 more", late))
    // Three moving, one lifts, two carry on: the lift decides.
    var r: [Step] = [.begin([f3[0]]), .begin([f3[1]]), .begin([f3[2]])]
    for k in 1...5 { r.append(.move(f3.map { CGPoint(x: $0.x, y: $0.y - CGFloat(k) * 12) })) }
    r.append(.end([2]))
    for k in 1...10 { r.append(.move(f3.prefix(2).map { CGPoint(x: $0.x, y: $0.y - 60 - CGFloat(k) * 12) })) }
    r += [.end([0]), .end([0])]
    out.append(("3 fingers move 60, one lifts, two move 120 more", r))
    out.append(("4-finger swipe up, landing 16 ms apart", Gesture.swipe(4, at: c, dx: 0, dy: -180, frames: 10)))
    out.append(("5-finger swipe up, landing 16 ms apart", Gesture.swipe(5, at: c, dx: 0, dy: -180, frames: 10)))
    out.append(("3-finger swipe up then cancelled mid-way", Array(Gesture.swipe(3, at: c, dx: 0, dy: -180, frames: 10).prefix(8)) + [.cancel]))
    return out + reviewScenarios(c, nudge: nudge)
}

#if ZOOM
/// The picture's zoom (#65, #196), the overlay only: who two fingers belong to (the Mac's scroll or the
/// picture), the zoom each stroke leaves (`zoom:` lines), and what reaches the Mac meanwhile.
func zoomScenarios(_ c: CGPoint) -> [(String, [Step])] {
    var out: [(String, [Step])] = []
    let two = Gesture.fingers(2, around: c)
    out.append(("2-finger spread to 2.5 about a still midpoint", [.zoom(1, c)] + Gesture.pinch(2, at: c, scale: 2.5) + [.logZoom]))
    out.append(("zoomed 2x: 2-finger scroll up 150", [.zoom(2, c)] + Gesture.swipe(2, at: c, dx: 0, dy: -150, frames: 8) + [.logZoom]))
    out.append(("zoomed 2x: 1-finger drag right 120", [.zoom(2, c)] + Gesture.swipe(1, at: c, dx: 120, dy: 0, frames: 12) + [.logZoom]))
    out.append(("zoomed 2x: 1-finger tap", [.zoom(2, c)] + Gesture.tap(1, at: CGPoint(x: c.x + 40, y: c.y - 30)) + [.logZoom]))
    out.append(("at 2.5x: 2-finger pinch in to 0.3 (all the way out)", [.zoom(2.5, c)] + Gesture.pinch(2, at: c, scale: 0.3) + [.logZoom]))
    // A two-finger scroll whose fingers drift 8 pt apart over 150: the Mac's, as before.
    let drift = [CGPoint(x: two[0].x - 4, y: two[0].y - 150), CGPoint(x: two[1].x + 4, y: two[1].y - 150)]
    out.append(("at 1x: 2-finger scroll up 150, the fingers drifting 8 pt apart", [.zoom(1, c)] + Gesture.stroke(two, to: drift, frames: 8) + [.logZoom]))
    // A pinch led by one finger: one still, the other 120 pt further away.
    let led = [two[0], CGPoint(x: two[1].x + 120, y: two[1].y)]
    out.append(("at 1x: a spread led by one finger, 120 pt", [.zoom(1, c)] + Gesture.stroke(two, to: led, frames: 12) + [.logZoom]))
    // A spread to 2, then one finger lifts and the other moves 100 pt: nothing for the Mac (#196's first version
    // scrolled it by the pan's whole translation, outside a gesture).
    let spread = two.map { CGPoint(x: c.x + ($0.x - c.x) * 2, y: c.y + ($0.y - c.y) * 2) }
    var lift: [Step] = [.zoom(1, c)] + Array(Gesture.stroke(two, to: spread, frames: 10).dropLast(2))
    lift.append(.end([0]))
    for k in 1...10 { lift.append(.move([CGPoint(x: spread[1].x - CGFloat(k) * 10, y: spread[1].y - CGFloat(k) * 4)])) }
    lift += [.end([0]), .logZoom]
    out.append(("at 1x: a spread to 2, one finger lifts, the other moves 100", lift))
    out.append(("zoomed 2x: 3-finger spread (to 1.8)", [.zoom(2, c)] + Gesture.pinch(3, at: c, scale: 1.8) + [.logZoom]))
    // One finger scrolling 30 pt, then a second lands and both spread: a scroll, never a zoom.
    var join: [Step] = [.zoom(1, c), .begin([two[0]])]
    for k in 1...3 { join.append(.move([CGPoint(x: two[0].x, y: two[0].y - CGFloat(k) * 10)])) }
    join.append(.begin([CGPoint(x: two[1].x, y: two[1].y - 30)]))
    for k in 1...10 { join.append(.move([CGPoint(x: two[0].x - CGFloat(k) * 8, y: two[0].y - 30), CGPoint(x: two[1].x + CGFloat(k) * 8, y: two[1].y - 30)])) }
    join += [.end([0]), .end([0]), .logZoom]
    out.append(("at 1x: a 1-finger scroll of 30, a 2nd lands, both spread", join))
    out.append(("at 1.5x: 2-finger pinch in to 0.675 (1.01x) and lift", [.zoom(1.5, c)] + Gesture.pinch(2, at: c, scale: 0.675) + [.logZoom]))
    // A two-finger scroll whose fingers drift 30 pt apart over 150: the Mac's still.
    let wide = [CGPoint(x: two[0].x - 15, y: two[0].y - 150), CGPoint(x: two[1].x + 15, y: two[1].y - 150)]
    out.append(("at 1x: 2-finger scroll up 150, the fingers drifting 30 pt apart", [.zoom(1, c)] + Gesture.stroke(two, to: wide, frames: 8) + [.logZoom]))
    // A spread led by one finger (its midpoint moves, so the finger pan begins too), then the still finger lifts and
    // the other moves on 100 pt: nothing for the Mac (#196's first version sent the pan's whole translation).
    var ledLift: [Step] = [.zoom(1, c)] + Array(Gesture.stroke(two, to: led, frames: 12).dropLast(2))
    ledLift.append(.end([0]))
    for k in 1...10 { ledLift.append(.move([CGPoint(x: led[1].x - CGFloat(k) * 4, y: led[1].y - CGFloat(k) * 10)])) }
    ledLift += [.end([0]), .logZoom]
    out.append(("at 1x: a spread led by one finger, the still one lifts, the other moves on 100", ledLift))
    return out
}
#endif

/// Full screen (docs/full-screen-plan.md) at the left edge, the surfaces laid against the window's left edge so x
/// is the window's. With the controls shown nothing of full screen's listens, so every stroke there must be
/// main's, the first build's flicks among them (`EDGE ON`, on both surfaces; compare.py --edge).
func edgeShownScenarios(_ y: CGFloat) -> [(String, [Step])] {
    func path(_ xs: [CGFloat], dy: CGFloat = 0, rest: Int = 0) -> [Step] {
        var steps: [Step] = [.begin([CGPoint(x: xs[0], y: y)])]
        if rest > 0 { steps.append(.wait(rest)) }
        for (i, x) in xs.dropFirst().enumerated() { steps.append(.move([CGPoint(x: x, y: y + dy * CGFloat(i + 1))])) }
        return steps + [.end([0])]
    }
    return [
        ("EDGE ON a tap at the edge", Gesture.tap(1, at: CGPoint(x: 20, y: y))),
        ("EDGE ON a long press at the edge, 0.6 s", [.begin([CGPoint(x: 24, y: y)]), .wait(36), .end([0])]),
        ("EDGE ON a drag right from the edge", Gesture.swipe(1, at: CGPoint(x: 20, y: y), dx: 120, dy: 0, frames: 12)),
        ("EDGE ON a drag down at the edge", Gesture.swipe(1, at: CGPoint(x: 24, y: y), dx: 2, dy: 150, frames: 12)),
        ("EDGE ON a drag up at the edge", Gesture.swipe(1, at: CGPoint(x: 24, y: y), dx: -2, dy: -150, frames: 12)),
        ("EDGE ON a slow drag left to the edge (40 pt in 0.5 s)", Gesture.swipe(1, at: CGPoint(x: 44, y: y), dx: -40, dy: 0, frames: 30)),
        ("EDGE ON a quick drag left lifted 26 pt in", path([48, 40, 32, 26])),
        ("EDGE ON two fingers from the edge, up 150", Gesture.stroke([CGPoint(x: 20, y: y), CGPoint(x: 80, y: y)],
                                                                 to: [CGPoint(x: 20, y: y - 150), CGPoint(x: 80, y: y - 150)], frames: 8)),
        ("EDGE ON a scroll from the middle off the left edge", Gesture.swipe(1, at: CGPoint(x: 300, y: y), dx: -300, dy: 0, frames: 10)),
        ("EDGE ON a grip resting at the edge, a tap elsewhere", [.begin([CGPoint(x: 6, y: y + 60)]), .wait(18),
                                                                .begin([CGPoint(x: 300, y: y)]), .wait(4), .end([1]), .wait(10), .end([0])]),
        // The first build's hide flicks: nothing of Sill's now, the Mac's scroll as on main.
        ("EDGE ON a flick off the edge from 30 pt", path([30, 15, 2])),
        ("EDGE ON a flick stopped by a case's lip 22 pt in", path([46, 34, 22])),
        ("EDGE ON a flick 45° down from 40 pt", path([40, 26, 12, 2], dy: 13)),
        ("EDGE ON a flick after a 0.1 s rest", path([36, 24, 12, 2], rest: 6)),
    ]
}

/// The controls hidden: the swipe in listens (RevealEdgePan, on the window). A swipe in from the band is the
/// controls' and nothing else (`EDGE REVEAL`); every other stroke is the Mac's, whole and in order, as main's
/// surfaces send it (`EDGE REVEALOFF`). Only on the picture: the trackpad is hidden with the controls.
func edgeHiddenScenarios(_ y: CGFloat) -> [(String, [Step])] {
    func path(_ xs: [CGFloat], dy: CGFloat = 0) -> [Step] {
        var steps: [Step] = [.begin([CGPoint(x: xs[0], y: y)])]
        for (i, x) in xs.dropFirst().enumerated() { steps.append(.move([CGPoint(x: x, y: y + dy * CGFloat(i + 1))])) }
        return steps + [.end([0])]
    }
    func hiddenRun(_ steps: [Step]) -> [Step] { [.reveal(true)] + steps + [.wait(60), .reveal(false)] }
    return [
        ("EDGE REVEAL a swipe in from the very edge", hiddenRun(path([0.5, 30, 70, 120, 180, 240]))),
        ("EDGE REVEAL a swipe in from 20 pt, 30° down", hiddenRun(path([20, 45, 75, 110, 150], dy: 14))),
        ("EDGE REVEAL a slow swipe in from 10 pt (2 pt a frame)", hiddenRun(Gesture.swipe(1, at: CGPoint(x: 10, y: y), dx: 120, dy: 0, frames: 60))),
        // In 180 pt, then back toward the edge at speed: the app springs back (Noah's iPhone on its side, 2026-11-12);
        // finished or taken back, a swipe in sends the Mac nothing.
        ("EDGE REVEAL a swipe in taken back (in 180 pt, then back fast)", hiddenRun(path([0.5, 40, 100, 160, 180, 150, 100, 50, 20]))),
        ("EDGE REVEALOFF a tap in the middle", hiddenRun(Gesture.tap(1, at: CGPoint(x: 300, y: y)))),
        ("EDGE REVEALOFF a drag right in the middle", hiddenRun(Gesture.swipe(1, at: CGPoint(x: 300, y: y), dx: 120, dy: 0, frames: 12))),
        ("EDGE REVEALOFF a drag left from further in than the band", hiddenRun(Gesture.swipe(1, at: CGPoint(x: 60, y: y), dx: -50, dy: 0, frames: 8))),
        ("EDGE REVEALOFF a tap 20 pt from the edge", hiddenRun(Gesture.tap(1, at: CGPoint(x: 20, y: y)))),
        ("EDGE REVEALOFF a long press 20 pt from the edge", hiddenRun([.begin([CGPoint(x: 20, y: y)]), .wait(36), .end([0])])),
        ("EDGE REVEALOFF a drag down from 20 pt", hiddenRun(Gesture.swipe(1, at: CGPoint(x: 20, y: y), dx: 0, dy: 150, frames: 12))),
        ("EDGE REVEALOFF a drag up from 20 pt", hiddenRun(Gesture.swipe(1, at: CGPoint(x: 20, y: y), dx: 1, dy: -150, frames: 12))),
        ("EDGE REVEALOFF a drag left from 22 pt to the edge", hiddenRun(Gesture.swipe(1, at: CGPoint(x: 22, y: y), dx: -20, dy: 0, frames: 10))),
        ("EDGE REVEALOFF a flick off the edge from 20 pt", hiddenRun(path([20, 11, 2]))),
        ("EDGE REVEALOFF two fingers from the band, up 150", hiddenRun(Gesture.stroke([CGPoint(x: 12, y: y), CGPoint(x: 72, y: y)],
                                                                                    to: [CGPoint(x: 12, y: y - 150), CGPoint(x: 72, y: y - 150)], frames: 8))),
    ]
}

/// Trackpad mode (TouchMode, #178): the trackpad laid over the picture (`PADOVER`), against the window's left edge,
/// first with nothing of full screen's listening (`PADOVER ON`), then the controls hidden, the swipe in listening:
/// a swipe in from the band brings the controls and sends nothing (`PADOVER REVEAL`); every other stroke sends
/// what the same stroke sends unheld, its pointer's travel included (`PADOVER REVEALOFF`, judged against `ON`'s
/// twin by compare.py --pad). The pad that answers nothing after the first stroke the swipe in held, the review's
/// finding 1 (its finger counter made to wait), shows as the "after" strokes sending nothing. Each stroke starts
/// at the frame's middle (the rig's feed: the anchor there), so the places compare. Nothing reaches the picture
/// under the pad: the overlay sends nothing in any of them.
func padOverScenarios(_ y: CGFloat) -> [(String, [Step])] {
    let mid = CGPoint(x: 300, y: y)
    let tapThenDrag = Gesture.tap(1, at: mid) + [.wait(20)] + Gesture.swipe(1, at: mid, dx: 120, dy: 0, frames: 12)
    func path(_ xs: [CGFloat], dy: CGFloat = 0) -> [Step] {
        var steps: [Step] = [.begin([CGPoint(x: xs[0], y: y)])]
        for (i, x) in xs.dropFirst().enumerated() { steps.append(.move([CGPoint(x: x, y: y + dy * CGFloat(i + 1))])) }
        return steps + [.end([0])]
    }
    // Every stroke both ways: shown (nothing listens) and hidden (the swipe in listens). The same steps.
    let strokes: [(String, [Step])] = [
        ("a tap in the middle", Gesture.tap(1, at: mid)),
        ("a drag right in the middle", Gesture.swipe(1, at: mid, dx: 120, dy: 0, frames: 12)),
        ("a tap 20 pt from the edge", Gesture.tap(1, at: CGPoint(x: 20, y: y))),
        ("a long press 20 pt from the edge, 0.6 s", [.begin([CGPoint(x: 20, y: y)]), .wait(36), .end([0])]),
        ("a drag down from 20 pt", Gesture.swipe(1, at: CGPoint(x: 20, y: y), dx: 0, dy: 150, frames: 12)),
        ("a drag up from 20 pt", Gesture.swipe(1, at: CGPoint(x: 20, y: y), dx: 1, dy: -150, frames: 12)),
        ("a drag left from 22 pt to the edge", Gesture.swipe(1, at: CGPoint(x: 22, y: y), dx: -20, dy: 0, frames: 10)),
        ("two fingers from the band, up 150", Gesture.stroke([CGPoint(x: 12, y: y), CGPoint(x: 72, y: y)],
                                                            to: [CGPoint(x: 12, y: y - 150), CGPoint(x: 72, y: y - 150)], frames: 8)),
        ("a two-finger tap from the band", [.begin([CGPoint(x: 14, y: y), CGPoint(x: 74, y: y)]), .wait(4), .end([0, 1])]),
        ("after a drag down from 20 pt: a tap and a drag right in the middle",
         Gesture.swipe(1, at: CGPoint(x: 20, y: y), dx: 0, dy: 150, frames: 12) + [.wait(30)] + tapThenDrag),
        ("after a long press 20 pt from the edge: a tap and a drag right in the middle",
         [.begin([CGPoint(x: 20, y: y)]), .wait(36), .end([0]), .wait(30)] + tapThenDrag),
        ("a tap and a drag right in the middle", tapThenDrag),
    ]
    func shown(_ steps: [Step]) -> [Step] { [.padOver(true)] + steps + [.wait(60), .padOver(false)] }
    func hidden(_ steps: [Step]) -> [Step] { [.padOver(true), .reveal(true)] + steps + [.wait(60), .reveal(false), .padOver(false)] }
    var out = strokes.map { ("ON \($0.0)", shown($0.1)) }
    #if REVEAL
    out += strokes.map { ("REVEALOFF \($0.0)", hidden($0.1)) }
    out += [
        ("REVEAL a swipe in from the very edge", hidden(path([0.5, 30, 70, 120, 180, 240]))),
        ("REVEAL a swipe in from 20 pt, 30° down", hidden(path([20, 45, 75, 110, 150], dy: 14))),
        // The swipe in recognized, its waiting recognizers failed: the next strokes are the pad's whole
        // (compare.py: as "ON a tap and a drag right in the middle").
        ("REVEALOFF after a swipe in: a tap and a drag right in the middle", hidden(path([0.5, 30, 70, 120, 180, 240]) + [.wait(60)] + tapThenDrag)),
    ]
    #endif
    return out
}

/// The review's strokes (2026-09-27): fingers placed slowly, a thumb resting on the glass, a pinch led by
/// the thumb, the Mac's own thumb-and-three-finger pinch, a brief extra contact, and one- and two-finger
/// strokes made right after a gesture on the same surface (compare.py holds them to the same strokes made
/// fresh).
func reviewScenarios(_ c: CGPoint, nudge: [Step]) -> [(String, [Step])] {
    var out: [(String, [Step])] = []
    let f3 = Gesture.fingers(3, around: c)
    // Placed slowly: the third finger lands 200 ms after the first (100 ms apart).
    out.append(("3-finger pinch in (to 0.45), landing 100 ms apart", Gesture.pinch(3, at: c, scale: 0.45, stagger: 6)))
    out.append(("3-finger swipe up 180, landing 100 ms apart", Gesture.swipe(3, at: c, dx: 0, dy: -180, frames: 10, stagger: 6)))
    // A thumb resting 0.3 s (under the long press's 0.45 s), then three fingers land 16 ms apart.
    let thumb = CGPoint(x: c.x - 160, y: c.y + 90)
    var rest: [Step] = [.begin([thumb]), .wait(18)]
    for p in f3 { rest.append(.begin([p])) }
    for k in 1...10 { rest.append(.move([thumb] + f3.map { CGPoint(x: $0.x, y: $0.y - CGFloat(k) * 18) })) }
    rest += [.end([1]), .end([1]), .end([1]), .end([0])]
    out.append(("a thumb resting 0.3 s, then three fingers swipe up 180", rest))
    var restPinch: [Step] = [.begin([thumb]), .wait(18)]
    for p in f3 { restPinch.append(.begin([p])) }
    let centre = CGPoint(x: f3.map(\.x).reduce(0, +) / 3, y: f3.map(\.y).reduce(0, +) / 3)
    for k in 1...12 {
        let s = 1 - 0.55 * CGFloat(k) / 12
        restPinch.append(.move([thumb] + f3.map { CGPoint(x: centre.x + ($0.x - centre.x) * s, y: centre.y + ($0.y - centre.y) * s) }))
    }
    restPinch += [.end([1]), .end([1]), .end([1]), .end([0])]
    out.append(("a thumb resting 0.3 s, then three fingers pinch in (to 0.45)", restPinch))
    // Two fingers resting half a second, then a third: silent, and nothing to decide.
    let two = Gesture.fingers(2, around: c)
    var restTwo: [Step] = [.begin([two[0]]), .begin([two[1]]), .wait(30), .begin([CGPoint(x: c.x + 1.5 * Gesture.spacing, y: c.y)])]
    for k in 1...10 { restTwo.append(.move((two + [CGPoint(x: c.x + 1.5 * Gesture.spacing, y: c.y)]).map { CGPoint(x: $0.x, y: $0.y - CGFloat(k) * 18) })) }
    restTwo += [.end([0]), .end([0]), .end([0])]
    out.append(("2 fingers resting 0.5 s, a 3rd lands, all swipe up 180", restTwo))
    // A pinch led by the thumb: two fingers 100 pt apart stay, the thumb 150 pt below travels up 130; and a
    // spread, the thumb 30 pt below travelling down 150.
    let fa = CGPoint(x: c.x - 50, y: c.y - 60), fb = CGPoint(x: c.x + 50, y: c.y - 60)
    let th = CGPoint(x: c.x, y: c.y + 90)
    var led: [Step] = [.begin([fa]), .begin([fb]), .begin([th])]
    for k in 1...12 { led.append(.move([fa, fb, CGPoint(x: th.x, y: th.y - 130 * CGFloat(k) / 12)])) }
    led += [.end([0]), .end([0]), .end([0])]
    out.append(("thumb-led pinch: the thumb up 130 to two still fingers", led))
    let near = CGPoint(x: c.x, y: c.y - 30)
    var ledOut: [Step] = [.begin([fa]), .begin([fb]), .begin([near])]
    for k in 1...12 { ledOut.append(.move([fa, fb, CGPoint(x: near.x, y: near.y + 150 * CGFloat(k) / 12)])) }
    ledOut += [.end([0]), .end([0]), .end([0])]
    out.append(("thumb-led spread: the thumb down 150 from two still fingers", ledOut))
    // The Mac's own pinch: three fingers land, then the thumb below them; the fingers come down 60 and in
    // 20, the thumb up 60. The thumb 110 pt below the fingers stays on the surface on a phone too (at 150
    // an iPhone 17 Pro Max's half-window surface never saw it).
    let macThumb = CGPoint(x: c.x + 20, y: c.y + 110)
    var mac: [Step] = f3.map { .begin([$0]) } + [.begin([macThumb])]
    for k in 1...12 {
        let t = CGFloat(k) / 12
        let fingers = [CGPoint(x: f3[0].x + 20 * t, y: f3[0].y + 60 * t), CGPoint(x: f3[1].x, y: f3[1].y + 60 * t),
                       CGPoint(x: f3[2].x - 20 * t, y: f3[2].y + 60 * t)]
        mac.append(.move(fingers + [CGPoint(x: macThumb.x, y: macThumb.y - 60 * t)]))
    }
    mac += [.end([0]), .end([0]), .end([0]), .end([0])]
    out.append(("4-finger pinch, the thumb landing last (the Mac's pinch)", mac))
    // A slow three-finger swipe up 120 (5 pt a frame, 300 pt/s), with a fourth contact that lands on the
    // second frame and lifts, still, after 25 pt; and the same swipe alone.
    let fourth = CGPoint(x: c.x - 170, y: c.y + 100)
    var brief: [Step] = f3.map { .begin([$0]) } + [.begin([fourth])]
    for k in 1...24 {
        let pts = f3.map { CGPoint(x: $0.x, y: $0.y - CGFloat(k) * 5) }
        brief.append(.move(k <= 5 ? pts + [fourth] : pts))
        if k == 5 { brief.append(.end([3])) }
    }
    brief += [.end([0]), .end([0]), .end([0])]
    out.append(("slow 3-finger swipe up 120 with a brief 4th contact lifting 25 pt in", brief))
    var alone: [Step] = f3.map { .begin([$0]) }
    for k in 1...24 { alone.append(.move(f3.map { CGPoint(x: $0.x, y: $0.y - CGFloat(k) * 5) })) }
    alone += [.end([0]), .end([0]), .end([0])]
    out.append(("slow 3-finger swipe up 120", alone))
    // One- and two-finger strokes half a second after a gesture on the same surface.
    let swipeUp = Gesture.swipe(3, at: c, dx: 0, dy: -180, frames: 10)
    out.append(("after a 3-finger swipe up whose first finger moved 12 pt first: 1-finger drag right 120",
                nudge + [.wait(30)] + Gesture.swipe(1, at: c, dx: 120, dy: 0, frames: 12)))
    out.append(("after a 3-finger swipe up: 2-finger scroll up 150 (flick)", swipeUp + [.wait(30)] + Gesture.swipe(2, at: c, dx: 0, dy: -150, frames: 8)))
    out.append(("after a 3-finger pinch in (to 0.45): 1-finger tap", Gesture.pinch(3, at: c, scale: 0.45) + [.wait(30)] + Gesture.tap(1, at: c)))
    out.append(("after a 3-finger swipe up: 2-finger tap", swipeUp + [.wait(30)] + Gesture.tap(2, at: c)))
    out.append(("after a thumb-led pinch: 1-finger tap", led + [.wait(30)] + Gesture.tap(1, at: c)))
    return out
}

/// The picture's touch and hold (#178, TouchHold), the overlay only: lifted where it was pressed, moved a
/// little, moved on, cancelled mid-move, and the tap and drag beside it.
func holdScenarios(_ c: CGPoint) -> [(String, [Step])] {
    var cancelled = Array(Gesture.swipe(1, at: c, dx: 60, dy: 30, frames: 10, hold: 36).dropLast())
    cancelled.append(.cancel)
    return [
        ("1-finger tap", Gesture.tap(1, at: c)),
        ("1-finger drag right 120", Gesture.swipe(1, at: c, dx: 120, dy: 0, frames: 12)),
        ("1-finger hold 0.6 s, then lift", Gesture.tap(1, at: c, holdFrames: 36)),
        ("1-finger hold 0.6 s, then move 5 and lift", Gesture.swipe(1, at: c, dx: 4, dy: 3, frames: 5, hold: 36)),
        ("1-finger hold 0.6 s, then move 60 and lift", Gesture.swipe(1, at: c, dx: 60, dy: 30, frames: 10, hold: 36)),
        ("1-finger hold 0.6 s, move 60, then cancelled", cancelled),
    ]
}

#if PADZOOM
/// The picture the on-screen trackpad's pinch zooms (Zoom from the Trackpad, #508), filling its pane.
var padPicture = StreamZoom()
let padPane = CGRect(x: 0, y: 0, width: 800, height: 500)

func padZoomScenarios(_ c: CGPoint) -> [(String, [Step])] {
    let mid = CGPoint(x: 400, y: 250), two = Gesture.fingers(2, around: c)
    func on(_ zoom: CGFloat, _ steps: [Step]) -> [Step] { [.trackpadZooms(true), .zoom(zoom, mid)] + steps + [.logZoom] }
    // Two fingers 16 pt further apart each (a pinch, under the 24 pt after which no third finger silences), then a third.
    let apart = [CGPoint(x: two[0].x - 16, y: two[0].y), CGPoint(x: two[1].x + 16, y: two[1].y)]
    func third(_ between: [Step]) -> [Step] {
        var steps: [Step] = [.begin(two)]
        for k in 1...4 { steps.append(.move((0..<2).map { CGPoint(x: two[$0].x + (apart[$0].x - two[$0].x) * CGFloat(k) / 4, y: two[$0].y) })) }
        return steps + [.logZoom] + between + [.begin([CGPoint(x: c.x, y: c.y + 80)]), .wait(4), .end([0, 1, 2])]
    }
    return [
        ("on, at 1x: 2-finger spread to 2.5", on(1, Gesture.pinch(2, at: c, scale: 2.5))),
        ("on, zoomed 2x: 2-finger scroll up 150", on(2, Gesture.swipe(2, at: c, dx: 0, dy: -150, frames: 8))),
        ("on, at 2.5x: 2-finger pinch in to 0.3", on(2.5, Gesture.pinch(2, at: c, scale: 0.3))),
        ("on, zoomed 2x: 2-finger tap", on(2, Gesture.tap(2, at: c))),
        ("on, zoomed 2x: a spread, then a third finger", on(2, third([]))),
        ("on, zoomed 2x: a spread, another window, then a third finger", on(2, third([.zoom(1, mid)]))),
        ("off, at 1x: 2-finger spread to 2.5", [.trackpadZooms(false), .zoom(1, mid)] + Gesture.pinch(2, at: c, scale: 2.5) + [.logZoom]),
    ]
}
#endif

// MARK: - The runner

final class Runner {
    #if ZOOM
    static func zoomText(_ z: StreamZoom) -> String { String(format: "%.3fx offset (%.1f, %.1f)", z.scale, z.offset.width, z.offset.height) }
    #endif
    let window: UIWindow
    let synth: TouchSynth
    /// The rig's root, for the edge layout.
    weak var root: Root?
    var queue: [(String, UIView, [Step])] = []
    var steps: [Step] = []
    var view: UIView!
    var title = ""
    var timer: Timer?
    var done: () -> Void = {}
    var waitLeft = 0

    init(window: UIWindow) {
        self.window = window
        synth = TouchSynth(window: window)
    }

    func add(_ title: String, _ view: UIView, _ steps: [Step]) { queue.append((title, view, steps)) }

    func start(done: @escaping () -> Void) {
        self.done = done
        next()
    }

    private func next() {
        guard !queue.isEmpty else { done(); return }
        let (t, v, s) = queue.removeFirst()
        title = t; view = v
        // Settle 20 frames before and 150 after: momentum, recognizers resetting.
        steps = [.wait(20)] + s + [.wait(150)]
        RigLog.lines = []
        RigLog.t0 = CACurrentMediaTime() + 20.0 / 60
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
    }

    private func tick() {
        if waitLeft > 0 { waitLeft -= 1; return }
        guard !steps.isEmpty else {
            timer?.invalidate(); timer = nil
            if synth.activeCount > 0 { synth.cancelAll() }
            RigLog.flush(title)
            next()
            return
        }
        let step = steps.removeFirst()
        func w(_ p: [CGPoint]) -> [NSValue] { p.map { NSValue(cgPoint: view.convert($0, to: window)) } }
        switch step {
        case .begin(let p): synth.begin(at: w(p)); RigLog.log("[touch] begin \(p.count) → \(synth.activeCount) down")
        case .move(let p):
            // A move names every active finger; a scenario that lifted some moves the rest.
            let active = Int(synth.activeCount)
            synth.move(to: w(Array(p.suffix(active))))
        case .end(let idx): synth.end(IndexSet(idx)); RigLog.log("[touch] end \(idx.count) → \(synth.activeCount) down")
        case .cancel: synth.cancelAll(); RigLog.log("[touch] cancel all")
        case .wait(let n): waitLeft = n - 1
        case .trackpadZooms(let on):
            #if PADZOOM
            UserDefaults.standard.set(on, forKey: PinchRouting.trackpadZoomsKey)
            #endif
            RigLog.log("[pad] zooms the picture \(on)")
        case .zoom(let factor, let at):
            #if PADZOOM
            if view is TrackpadSurface {
                padPicture = StreamZoom()
                padPicture.pinch(factor: factor, from: at, to: at, in: padPane.size)
            }
            #endif
            #if ZOOM
            if let overlay = view as? InputOverlayView {
                var z = StreamZoom()
                z.pinch(factor: factor, from: at, to: at, in: overlay.bounds.size)
                overlay.zoom = z
                RigLog.log("[zoom] set " + Runner.zoomText(overlay.zoom))
            }
            #endif
        case .logZoom:
            #if PADZOOM
            if view is TrackpadSurface { RigLog.log("zoom: " + Runner.zoomText(padPicture)) }
            #endif
            #if ZOOM
            if let overlay = view as? InputOverlayView { RigLog.log("zoom: " + Runner.zoomText(overlay.zoom)) }
            #endif
        case .edgeLayout(let on):
            root?.edge = on
            root?.view.setNeedsLayout()
            root?.view.layoutIfNeeded()
        case .reveal(let on):
            #if REVEAL
            edgeReveal.isEnabled = on
            RigLog.log("[edge] reveal listening \(on)")
            #endif
        case .measure(let on):
            panProbe.pan.isEnabled = on
        case .padOver(let on):
            root?.padOver.isHidden = !on
            RigLog.log("[pad] over the picture \(on)")
        }
    }
}

// MARK: - The app

@objc(RigAppDelegate)
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: "Default", sessionRole: session.role)
        c.delegateClass = SceneDelegate.self
        return c
    }
}

#if REVEAL
/// The swipe in from the left edge, on the rig's window as the app puts it on Sill's (FullScreenEdges) while its
/// controls are hidden: off but for the hidden strokes.
let edgeReveal = RevealEdgePan(target: nil, action: nil)
final class RevealLog: NSObject {
    @objc func changed(_ g: UIPanGestureRecognizer) {
        switch g.state {
        case .began: RigLog.log("[edge] reveal began")
        case .ended: RigLog.log(String(format: "[edge] reveal ended at %.0f pt, %.0f pt/s", g.translation(in: g.view).x, g.velocity(in: g.view).x))
        case .cancelled, .failed: RigLog.log("[edge] reveal cancelled")
        default: break
        }
    }
}
let revealLog = RevealLog()
#endif

final class Root: UIViewController {
    let trackpad = TrackpadSurface(frame: .zero)
    let overlay = InputOverlayView(frame: .zero)
    /// Trackpad mode (TouchMode, #178): the trackpad over the picture, the overlay's frame exactly, hidden but for
    /// the PADOVER strokes. Where the sources have Trackpad mode (`PADOVER`) it is the app's pad over the picture
    /// (`overPicture`); before, the same surface as the on-screen trackpad, as #222's first version laid it.
    #if PADOVER
    let padOver = TrackpadSurface(frame: .zero, overPicture: true)
    #else
    let padOver = TrackpadSurface(frame: .zero)
    #endif
    /// The surfaces laid against the window's left edge, for the EDGE strokes.
    var edge = false
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        trackpad.backgroundColor = UIColor(white: 0.12, alpha: 1)
        overlay.backgroundColor = UIColor(white: 0.2, alpha: 1)
        view.addSubview(trackpad)
        view.addSubview(overlay)
        view.addSubview(padOver)
        padOver.isHidden = true
        overlay.addGestureRecognizer(panProbe.pan)
        trackpad.send = { RigLog.log("trackpad send \(describe($0))") }
        overlay.send = { RigLog.log("overlay  send \(describe($0))") }
        padOver.send = { RigLog.log("padover  send \(describe($0))") }
        // Each of its strokes starts at the frame's middle: the anchor there, as the feed gives the app's pad the
        // pointer's place (adopted at every stroke's first finger), so a stroke's places compare with its twin's.
        padOver.feed = { (CGPoint(x: 0.5, y: 0.5), 0) }
        #if PADOVER
        padOver.pointerTouch = { phase, touch, _ in RigLog.log("padover  hands on \(touch.type.rawValue) phase \(phase.rawValue)") }
        #endif
        overlay.videoSize = CGSize(width: 1512, height: 948)
        #if PADZOOM
        trackpad.picture = TrackpadFollow(zoom: { padPicture }, follow: { padPicture.followTrackpadPointer($0, videoRect: padPane) },
                                          pinch: { padPicture.pinchAtPointer(factor: $0, pointer: $1, videoRect: padPane) },
                                          set: { padPicture = $0 })
        #endif
        #if GESTURES
        let on = ProcessInfo.processInfo.environment["RIG_SWITCH"] != "off"
        trackpad.sendGesture = { g, n in RigLog.log("trackpad gesture \(g.rawValue) fingers \(n)" + (on ? "" : " (switch off: not sent)")); return on }
        overlay.sendGesture = { g, n in RigLog.log("overlay  gesture \(g.rawValue) fingers \(n)" + (on ? "" : " (switch off: not sent)")); return on }
        padOver.sendGesture = { g, n in RigLog.log("padover  gesture \(g.rawValue) fingers \(n)" + (on ? "" : " (switch off: not sent)")); return on }
        #endif
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        var b = view.bounds.inset(by: view.safeAreaInsets).insetBy(dx: 16, dy: 16)
        if edge { b = CGRect(x: 0, y: b.minY, width: view.bounds.width, height: b.height) }
        let h = (b.height - 16) / 2
        trackpad.frame = CGRect(x: b.minX, y: b.minY, width: b.width, height: h)
        overlay.frame = CGRect(x: b.minX, y: b.minY + h + 16, width: b.width, height: h)
        padOver.frame = overlay.frame
    }
}

@objc(RigSceneDelegate)
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    var runner: Runner?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let ws = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: ws)
        let root = Root()
        w.rootViewController = root
        w.makeKeyAndVisible()
        window = w
        // RIG_ORIENT=landscape: the scene turned on its side first (an iPhone's, the Duo's; iPadOS's windowing
        // refuses), so the hidden strokes run against the interface's left edge sideways, where the system's edge
        // pan read the device's upright left edge (docs/full-screen-plan.md). The run line says what it got.
        var wait = 1.5
        if ProcessInfo.processInfo.environment["RIG_ORIENT"] == "landscape" {
            ws.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { error in
                print("RIG orientation: refused: \(error.localizedDescription)")
            }
            root.setNeedsUpdateOfSupportedInterfaceOrientations()
            wait = 3
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { self.run(root, w) }
    }

    func run(_ root: Root, _ w: UIWindow) {
        print("RIG selfCheck: \(TouchSynth.selfCheck())")
        #if GESTURES
        print("RIG surfaces: with the gestures, switch \(ProcessInfo.processInfo.environment["RIG_SWITCH"] == "off" ? "off" : "on")")
        #else
        print("RIG surfaces: without the gestures")
        #endif
        let turned = w.windowScene.map { $0.effectiveGeometry.interfaceOrientation.isLandscape ? "on its side" : "upright" } ?? "?"
        print("RIG iOS \(UIDevice.current.systemVersion), window \(w.bounds.size) \(turned), safe area \(w.safeAreaInsets), trackpad \(root.trackpad.frame), overlay \(root.overlay.frame)")
        if ProcessInfo.processInfo.environment["RIG_TRACE"] == "1" {
            for g in root.trackpad.gestureRecognizers ?? [] { Tracer.shared.trace(g, as: "T.\(type(of: g))") }
            for g in root.overlay.gestureRecognizers ?? [] { Tracer.shared.trace(g, as: "O.\(type(of: g))") }
            for g in root.padOver.gestureRecognizers ?? [] { Tracer.shared.trace(g, as: "P.\(type(of: g))") }
        }
        #if REVEAL
        edgeReveal.trace = { RigLog.log("[edge] trace " + $0) }
        if ProcessInfo.processInfo.environment["RIG_TRACE"] == "1" { Tracer.shared.trace(edgeReveal, as: "W.RevealEdgePan") }
        edgeReveal.addTarget(revealLog, action: #selector(RevealLog.changed(_:)))
        edgeReveal.isEnabled = false
        w.addGestureRecognizer(edgeReveal)
        print("RIG edge: the swipe in on the window, off but for the hidden strokes; window safe area \(w.safeAreaInsets)")
        #endif
        let runner = Runner(window: w)
        runner.root = root
        self.runner = runner
        let tc = CGPoint(x: root.trackpad.bounds.midX, y: root.trackpad.bounds.midY + 60)
        let oc = CGPoint(x: root.overlay.bounds.midX, y: root.overlay.bounds.midY + 60)
        // RIG_ONLY=zoom: the overlay's zoom strokes alone (#65), a minute instead of five; hold: its touch and hold
        // alone (#178); edge: the strokes at the left edge alone.
        let only = ProcessInfo.processInfo.environment["RIG_ONLY"] ?? ""
        #if HOLD
        // Hold, Then Drag (#292) as the stub reads it, in every run where the overlay asks it: on, as on a fresh
        // install, a hold that moves drags; RIG_HOLD=off, off, a right click at the hold as before. compare.py
        // reads this line: the picture's holds that move are judged only between logs that agree on it.
        print("RIG hold: Hold, Then Drag \(StreamClient.holdThenDragOn ? "on" : "off (RIG_HOLD=off)")")
        #endif
        if only.isEmpty {
            for (title, steps) in scenarios(tc) { runner.add("TRACKPAD \(title)", root.trackpad, steps) }
            for (title, steps) in scenarios(oc) { runner.add("OVERLAY \(title)", root.overlay, steps) }
        }
        if only == "hold" {
            for (title, steps) in holdScenarios(oc) { runner.add("OVERLAY HOLD \(title)", root.overlay, steps) }
        }
        #if ZOOM
        if only.isEmpty || only == "zoom" {
            for (title, steps) in zoomScenarios(oc) { runner.add("OVERLAY ZOOM \(title)", root.overlay, steps) }
        }
        #endif
        // Zoom from the Trackpad (#508): the on-screen trackpad's pinch on the picture. RIG_ONLY=padzoom: these alone.
        #if PADZOOM
        if only.isEmpty || only == "padzoom" {
            for (title, steps) in padZoomScenarios(tc) { runner.add("TRACKPAD ZOOM \(title)", root.trackpad, steps) }
        }
        #endif
        // At the left edge: the surfaces laid against it first (each stroke's first step), back after the last.
        // RIG_ONLY=reveal: the hidden strokes alone, for a device turned on its side (docs/full-screen-plan.md).
        if only.isEmpty || only == "edge" || only == "reveal" {
            let ty = root.trackpad.bounds.midY, oy = root.overlay.bounds.midY
            if only != "reveal" {
                for (title, steps) in edgeShownScenarios(ty) { runner.add("TRACKPAD \(title)", root.trackpad, [.edgeLayout(true)] + steps) }
                for (title, steps) in edgeShownScenarios(oy) { runner.add("OVERLAY \(title)", root.overlay, [.edgeLayout(true)] + steps) }
            }
            for (title, steps) in edgeHiddenScenarios(oy) { runner.add("OVERLAY \(title)", root.overlay, [.edgeLayout(true)] + steps) }
        }
        // Trackpad mode (#178): the trackpad over the picture, against the left edge, the swipe in listening and not.
        // RIG_ONLY=pad: these alone.
        if only.isEmpty || only == "pad" {
            let oy = root.overlay.bounds.midY
            for (title, steps) in padOverScenarios(oy) { runner.add("PADOVER \(title)", root.padOver, [.edgeLayout(true)] + steps) }
        }
        if only.isEmpty || only == "edge" {
            // UIKit's pan threshold, measured on the overlay's middle: one point a frame, right, left, down.
            let mid = CGPoint(x: root.overlay.bounds.midX, y: root.overlay.bounds.midY)
            for (name, dx, dy) in [("right", 1.0, 0.0), ("left", -1.0, 0.0), ("down", 0.0, 1.0)] as [(String, CGFloat, CGFloat)] {
                var steps: [Step] = [.edgeLayout(false), .measure(true), .begin([mid])]
                for k in 1...30 { steps.append(.move([CGPoint(x: mid.x + dx * CGFloat(k), y: mid.y + dy * CGFloat(k))])) }
                steps += [.end([0]), .wait(30), .measure(false)]
                runner.add("MEASURE the pan threshold, a drag \(name) one point a frame", root.overlay, steps)
            }
        }
        runner.start { print("RIG done"); exit(0) }
    }
}

UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(AppDelegate.self))
