import Foundation
import CoreGraphics

/// The touch controller's trackpad (docs/game-controller-plan.md §10): its shape in the room TouchPadLayout's controls leave
/// in the middle, and when its pane of glass is drawn (`Pane`). TouchPadPane draws it, TouchPadView lays Sill's own trackpad
/// (TrackpadSurface) in it; Scripts/trackpad-mockup draws it on every device. Pure; checked with Tests/checks/gamepad.
///
/// **One plain shape, away from the controls** (Noah, 2026-12-25, of the first mockup, whose pad filled the room and went
/// round the sticks: "I don't want that entire area to have a weird oblong cutout", "you don't want someone's finger sliding
/// off of the joystick right onto the trackpad", "away from the buttons, kind of the same way that it would be on a
/// PlayStation controller"): a trapezoid, wide and low, flat at the top and the foot, a little narrower at the foot than at
/// the top, its two sides straight and its four corners round. It is for a moment's use of the pointer, not for filling
/// the room.
///
/// **It takes only what is left.** The controls are an input and none is moved or resized. The pad is the largest such
/// trapezoid that stands in the middle of View and Menu (or, where none fits there, near it), wholly above the sticks, `margin` from everything drawn of a
/// control and `stickMargin` from a stick. It never goes down between the sticks or round one.
///
/// The Duo's fold is nothing to it: half open like a book it stands across the fold as it does flat (Noah, 2026-12-25: "Let it
/// go across the fold. That's fine. If people want to touch there, that's their prerogative."). Smaller than `least`, it is
/// left out: nil.
enum TouchPadTrackpad {
    /// The least room between the pad and what is drawn of a control: more than the controls keep from one another
    /// (TouchPadLayout.gap), as a thumb that means a button must not land on the pad.
    static let margin: CGFloat = 16
    /// And from a stick, where a thumb rests and slides off.
    static let stickMargin: CGFloat = 20
    /// How far each side comes in toward the foot, for each point down: the lean of its sides.
    static let leans: [CGFloat] = [0.18, 0.26]
    /// Wide and low: never taller than this share of its top's width.
    static let tallest: CGFloat = 0.6
    /// The radius of its corners: this share of its height, between the two.
    static let cornerShare: CGFloat = 0.22
    static let corner: ClosedRange<CGFloat> = 12...24
    /// The widest it gets: an iPad's middle is wider than a trackpad needs to be.
    static let widest: CGFloat = 400
    /// And the tallest.
    static let highest: CGFloat = 170
    /// Less than this across or down is no use as a trackpad.
    static let least = CGSize(width: 100, height: 52)

    /// A piece of the outline, in order round it, clockwise as seen. An arc's angles are in radians, y down: one that turns
    /// `outward` is a corner (its angle grows).
    enum Piece: Equatable {
        case line(from: CGPoint, to: CGPoint)
        case arc(center: CGPoint, radius: CGFloat, from: CGFloat, to: CGFloat, outward: Bool)
    }

    struct Shape: Equatable {
        let pieces: [Piece]
        let path: CGPath

        init(pieces: [Piece]) {
            self.pieces = pieces
            let p = CGMutablePath()
            for (i, piece) in pieces.enumerated() {
                switch piece {
                case .line(let a, let b):
                    if i == 0 { p.move(to: a) }
                    p.addLine(to: b)
                case .arc(let c, let r, let from, let to, let outward):
                    if i == 0 { p.move(to: CGPoint(x: c.x + r * cos(from), y: c.y + r * sin(from))) }
                    p.addArc(center: c, radius: r, startAngle: from, endAngle: to, clockwise: !outward)
                }
            }
            p.closeSubpath()
            path = p
        }
        /// Whether a touch at `p` is the pad's: what is drawn is what it takes. No control's drawing is within `margin` of it.
        func contains(_ p: CGPoint) -> Bool { path.contains(p) }
        var bounds: CGRect { path.boundingBoxOfPath }
        /// The room for words in it: as wide as it is `inset` over its foot, that far off its top and foot.
        var inside: CGRect {
            guard pieces.count == 8, case .line(let right, let left) = pieces[4], case .arc(_, let r, _, _, _) = pieces[3] else { return .zero }
            let b = bounds, inset: CGFloat = 6, round = (r * r - (r - inset) * (r - inset)).squareRoot()
            return CGRect(x: left.x - round, y: b.minY + inset, width: right.x - left.x + 2 * round, height: b.height - 2 * inset).insetBy(dx: 2, dy: 0)
        }
        /// In square points, by Green's theorem over the pieces.
        var area: CGFloat {
            pieces.reduce(0) { sum, piece in
                switch piece {
                case .line(let a, let b): return sum + (a.x * b.y - b.x * a.y) / 2
                case .arc(let c, let r, let from, let to, _):
                    return sum + r * (r * (to - from) + c.x * (sin(to) - sin(from)) - c.y * (cos(to) - cos(from))) / 2
                }
            }
        }
    }

    /// When the pad's pane is drawn (Noah, 2026-12-25: "generally hidden most of the time […] like a piece of glass getting hit by
    /// sunlight and appearing", "it should stay until the person lifts their finger. I would say, under half a second is pretty
    /// good"): from the fingers on it and the clock. It takes touches all the same, drawn or not. Nothing here ticks: whoever
    /// draws it looks again at `next`, and with nothing under way there is none.
    struct Pane: Equatable {
        /// What there is of it with no finger on it (`rest(overPicture:contrast:)`).
        enum Rest { case nothing, line, pane }
        /// `rest`: only that. `lit`: the pane and its light. `leaving`: from there back to `rest`, within `fade`.
        enum Look { case rest, lit, leaving }
        /// Seconds: it comes, it stays after the last finger lifts (so a tap is seen whole), it goes. Gone 0.4 after the lift.
        static let appear = 0.16, linger = 0.1, fade = 0.3
        /// The one glint as the controller appears: this long after (Settings, whose switch turned it on, has slid away), this long.
        static let wait = 0.6, glint = 0.65

        private(set) var rest = Rest.nothing
        private(set) var fingers = 0
        /// The controller has shown it: no second glint, however often it is laid out again.
        private(set) var appeared = false
        /// Lit without a finger: from, to. The past, at first.
        private var from = -Double.infinity, to = -Double.infinity

        /// Over the picture nothing, so the game is not covered; clear of it the pane itself (Noah: "You don't need to hide the
        /// trackpad in portrait because it's not on top of the picture"). `contrast`: iOS's Increase Contrast, whose person asked
        /// to see where things are: a thin still line over the picture.
        static func rest(overPicture: Bool, contrast: Bool) -> Rest { overPicture ? (contrast ? .line : .nothing) : .pane }

        func look(at now: Double) -> Look {
            if fingers > 0 || (now >= from && now < to) { return .lit }
            return now >= to && now < to + Self.fade ? .leaving : .rest
        }

        /// When the look changes by itself; nil while it does not.
        func next(after now: Double) -> Double? {
            fingers > 0 ? nil : [from, to, to + Self.fade].first { $0 > now }
        }

        /// `n` fingers are on it now. Whether light spreads through it from where this one landed: as it lights up, once, not for
        /// a second finger nor for one that lands again before it began to go.
        mutating func touched(_ n: Int, at now: Double) -> Bool {
            let was = look(at: now), before = fingers
            fingers = max(0, n)
            if fingers == 0, before > 0 { (from, to) = (now, now + Self.linger) }
            return fingers > 0 && was != .lit
        }

        /// It is laid out: `rest` there. The first time over the picture it glints; `moved`, elsewhere than before. Where the
        /// pane was and now is not (Full Screen, upright), it goes as from under a finger; turned on its side it is just gone.
        mutating func stands(_ rest: Rest, moved: Bool, at now: Double) {
            if rest == .pane {
                (from, to) = (-.infinity, -.infinity)
            } else if !appeared {
                (from, to) = (now + Self.wait, now + Self.wait + Self.glint)
            } else if self.rest == .pane, !moved {
                (from, to) = (now, now)
            }
            appeared = true
            self.rest = rest
        }
    }

    /// The pad among `controls` (TouchPadLayout.controls); nil where there is no room for a useful one. A few milliseconds in
    /// a release build at the most: asked for only when the controls change.
    static func shape(controls: [TouchPadLayout.Control]) -> Shape? {
        func control(_ k: TouchPadLayout.Kind) -> TouchPadLayout.Control? { controls.first { $0.kind == k } }
        guard let view = control(.button(.view)), let menu = control(.button(.menu)),
              let l = control(.stick(right: false)), let r = control(.stick(right: true)) else { return nil }
        let box = controls.reduce(view.frame) { $0.union($1.frame) }
        let middle = (view.center.x + menu.center.x) / 2
        // What it keeps away from: each control as the line down its middle and how far its drawing and its margin reach from it.
        let stops = controls.map { c -> Stop in
            let f = c.frame, half = min(f.width, f.height) / 2
            var isStick = false
            if case .stick = c.kind { isStick = true }
            let reach = half + (isStick ? stickMargin : margin)
            if c.round { return Stop(from: c.center, to: c.center, reach: reach) }
            return f.width >= f.height ? Stop(from: CGPoint(x: f.minX + half, y: f.midY), to: CGPoint(x: f.maxX - half, y: f.midY), reach: reach)
                : Stop(from: CGPoint(x: f.midX, y: f.minY + half), to: CGPoint(x: f.midX, y: f.maxY - half), reach: reach)
        }
        // Wholly above the sticks.
        let lowest = min(min(l.frame.minY, r.frame.minY) - stickMargin, box.maxY)
        let from = box.minX, to = box.maxX
        let step = max(2, (lowest - box.minY) / 60)
        func best(about x: CGFloat, over start: Trapezoid? = nil) -> Trapezoid? {
            var found = start
            let reach = min(x - from, to - x, widest / 2)
            guard reach >= least.width / 2 else { return nil }
            var top = box.minY
            while top + least.height <= lowest {
                // The least pad with the roundest corners is part of every pad from here down: where it does not fit, none does.
                let open = leans.filter { Trapezoid(x: x, top: top, foot: top + least.height, half: least.width / 2, lean: $0, corner: corner.upperBound).clear(of: stops) }
                var foot = open.isEmpty ? top : min(lowest, top + highest)
                while foot - top >= least.height {
                    for lean in open {
                        // The narrowest that would be larger than the one found (`area`): one look says no for nearly
                        // every height, so only those that do better are widened as far as they go.
                        let h = foot - top, better = found.map { (($0.area + 1) / h + lean * h) / 2 } ?? 0
                        var t = Trapezoid(x: x, top: top, foot: foot, half: max(least.width / 2, h / tallest / 2, better), lean: lean)
                        guard t.half <= reach, t.clear(of: stops) else { continue }
                        var most = reach
                        if !Trapezoid(x: x, top: top, foot: foot, half: most, lean: lean).clear(of: stops) {
                            var low = t.half
                            for _ in 0..<10 {
                                let mid = (low + most) / 2
                                if Trapezoid(x: x, top: top, foot: foot, half: mid, lean: lean).clear(of: stops) { low = mid } else { most = mid }
                            }
                            most = low
                        }
                        t.half = (most * 2).rounded(.down) / 2
                        if t.area > (found?.area ?? 0) + 1 { found = t }
                    }
                    foot -= step
                }
                top += step
            }
            return found
        }
        // In the middle of View and Menu; only where nothing fits there (an iPhone SE upright, whose X button reaches further in
        // than its D-pad), wherever near it the largest fits.
        if let even = best(about: middle) { return even.shape }
        return stride(from: middle - 48, through: middle + 48, by: 4).reduce(nil) { best(about: $1, over: $0) ?? $0 }?.shape
    }

    /// A control to keep away from: the line down its middle, and how far from that line the pad must stay.
    private struct Stop {
        var from: CGPoint, to: CGPoint, reach: CGFloat
    }

    /// The pad before its corners are rounded: about `x`, from `top` to `foot`, `half` its width at the top, each side coming in
    /// `lean` for each point down.
    private struct Trapezoid {
        let x: CGFloat, top: CGFloat, foot: CGFloat
        var half: CGFloat
        let lean: CGFloat, corner: CGFloat
        /// `corner`: its corners' radius, by its height unless given.
        init(x: CGFloat, top: CGFloat, foot: CGFloat, half: CGFloat, lean: CGFloat, corner: CGFloat? = nil) {
            (self.x, self.top, self.foot, self.half, self.lean) = (x, top, foot, half, lean)
            self.corner = corner ?? min(max((foot - top) * cornerShare, TouchPadTrackpad.corner.lowerBound), TouchPadTrackpad.corner.upperBound)
        }
        var height: CGFloat { foot - top }
        var footHalf: CGFloat { half - lean * height }
        var area: CGFloat { (half + footHalf) * height }
        /// A side's length for each point it goes down.
        private var slant: CGFloat { (1 + lean * lean).squareRoot() }
        /// The centres of its four corners' circles, from the top left clockwise as seen: the pad is all within `corner` of
        /// what they span.
        var centres: [CGPoint] {
            let c = corner, a = half - lean * c - c * slant, b = half - lean * (height - c) - c * slant
            return [CGPoint(x: x - a, y: top + c), CGPoint(x: x + a, y: top + c), CGPoint(x: x + b, y: foot - c), CGPoint(x: x - b, y: foot - c)]
        }
        /// Whether it keeps its distance from every one of `stops`.
        func clear(of stops: [Stop]) -> Bool {
            let p = centres, c = corner
            guard p[1].x - p[0].x >= 0, p[2].x - p[3].x >= 0 else { return false }
            return stops.allSatisfy { s in
                if inside(s.from, p) || inside(s.to, p) { return false }
                let need = s.reach + c
                return (0..<4).allSatisfy { apart(s.from, s.to, p[$0], p[($0 + 1) % 4]) >= need }
            }
        }
        var shape: Shape {
            let p = centres, c = corner, tilt = atan(lean)
            func at(_ o: CGPoint, _ a: CGFloat) -> CGPoint { CGPoint(x: o.x + c * cos(a), y: o.y + c * sin(a)) }
            // The way out at each side, as an angle (y down): up, right and a little down, down, left and a little down.
            let out: [CGFloat] = [-.pi / 2, tilt, .pi / 2, .pi - tilt, 3 * .pi / 2]
            var pieces: [Piece] = []
            for i in 0..<4 {
                let next = (i + 1) % 4
                pieces.append(.line(from: at(p[i], out[i]), to: at(p[next], out[i])))
                pieces.append(.arc(center: p[next], radius: c, from: out[i], to: out[i + 1], outward: true))
            }
            return Shape(pieces: pieces)
        }
    }

    private static func inside(_ q: CGPoint, _ p: [CGPoint]) -> Bool {
        (0..<4).allSatisfy { i in
            let a = p[i], b = p[(i + 1) % 4]
            return (b.x - a.x) * (q.y - a.y) - (b.y - a.y) * (q.x - a.x) >= 0
        }
    }
    /// How far apart two lines are, each from one point to another; 0 where they cross.
    private static func apart(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint) -> CGFloat {
        func side(_ p: CGPoint, _ q: CGPoint, _ r: CGPoint) -> CGFloat { (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x) }
        if side(a, b, c) * side(a, b, d) < 0, side(c, d, a) * side(c, d, b) < 0 { return 0 }
        func from(_ p: CGPoint, _ q: CGPoint, _ r: CGPoint) -> CGFloat {
            let dx = r.x - q.x, dy = r.y - q.y, l = dx * dx + dy * dy
            let t = l > 0 ? min(1, max(0, ((p.x - q.x) * dx + (p.y - q.y) * dy) / l)) : 0
            return TouchPadLayout.distance(p, CGPoint(x: q.x + t * dx, y: q.y + t * dy))
        }
        return min(from(a, c, d), from(b, c, d), from(c, a, b), from(d, a, b))
    }
}
