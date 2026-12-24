import Foundation
import CoreGraphics

/// The touch controller's trackpad (docs/game-controller-plan.md §10): its shape in the room TouchPadLayout's controls leave
/// in the middle. Not in the app yet: Noah has a mockup drawn from it to say yes or no to
/// (Scripts/trackpad-mockup), and until then nothing draws it or gives it a touch. Pure; checked with Tests/checks/gamepad.
///
/// **It takes only what is left.** The controls are an input and none is moved or resized. The shape is a trapezoid with curved
/// sides, the largest that fits: flat at the top and the foot, level with the highest and the lowest control (or under View and
/// Menu, or over the sticks, where the room between those is too narrow), widest at one height and never wider again above or
/// below it, hollowed round each control beside it (an arc about the control's own centre) and round at every corner. No point
/// of it is nearer than `margin` to anything drawn of a control.
///
/// Both sides are the same, mirrored about the middle of View and Menu, as those and the sticks are. Only where that would cost
/// more than a quarter of it (an iPhone upright, whose face buttons reach further in than its D-pad) does each side
/// follow its own neighbours. Beside the Duo's fold it is on the right of it, in the right hand's half, never across it.
///
/// Smaller than `least`, it is left out: nil.
///
/// How it is found: a coin with the corners' radius is moved everywhere it can go in the middle; the pad is what it covers.
enum TouchPadTrackpad {
    /// The least room between the pad and what is drawn of any control: a little more than the controls keep from one another
    /// (TouchPadLayout.gap), as a thumb rests on a stick and would drag the pointer.
    static let margin: CGFloat = 12
    /// The radius of its corners: the roundest that keeps `cornerShare` of the largest pad any of them leaves.
    static let corners: [CGFloat] = [28, 22, 16]
    static let cornerShare: CGFloat = 0.92
    /// Widest as high up as keeps this much of the largest: a few points gained under a shoulder are only a notch in its side.
    static let highShare: CGFloat = 0.95
    /// Both sides the same while that keeps this much of what each side following its own neighbours would have.
    static let evenShare: CGFloat = 0.75
    /// No part of it is narrower than this, a finger's room: none goes between View and Menu upright, or a phone's sticks.
    static let narrowest: CGFloat = TouchPadLayout.minHit
    /// The widest it gets: an iPad's middle is wider than two thumbs reach across.
    static let widest: CGFloat = 520
    /// Less than this across or down, or less than `leastArea` in all, is no use as a trackpad.
    static let least = CGSize(width: 120, height: 88)
    static let leastArea: CGFloat = 10_000

    /// A piece of the outline, in order round it, clockwise as seen. An arc's angles are in radians, y down: one that turns
    /// `outward` is a corner (its angle grows), one that does not is a hollow round a control (its angle falls).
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
        var useful: Bool { bounds.width >= least.width && bounds.height >= least.height && area >= leastArea }
    }

    /// Which shape: the one that fits, or the plain one drawn beside it for Noah to choose from.
    enum Form: Equatable {
        /// Widest at whatever height makes it largest: in under View and Menu too.
        case fitted
        /// Widest at its top, and narrower or the same all the way down.
        case plain
    }

    /// The pad among `controls` (TouchPadLayout.controls), beside `fold` where the Duo's runs down the area; nil where there is
    /// no room for a useful one.
    static func shape(controls: [TouchPadLayout.Control], fold: CGRect? = nil, form: Form = .fitted) -> Shape? {
        func control(_ k: TouchPadLayout.Kind) -> TouchPadLayout.Control? { controls.first { $0.kind == k } }
        guard let view = control(.button(.view)), let menu = control(.button(.menu)),
              let l = control(.stick(right: false)), let r = control(.stick(right: true)) else { return nil }
        let box = controls.reduce(view.frame) { $0.union($1.frame) }
        let middle = (view.center.x + menu.center.x) / 2
        // Too little room between two that stand level: the room between them is theirs.
        let shut = [(view, menu), (l, r)].filter { fold == nil && $0.1.frame.minX - $0.0.frame.maxX - 2 * margin < narrowest }
            .map { a, b -> CGRect in
                // Down to the foot of any control that ends within a few points of theirs, so the pad's edge under them is one line.
                let foot = controls.map(\.frame.maxY).filter { abs($0 - a.frame.maxY) <= 8 }.max() ?? a.frame.maxY
                return CGRect(x: a.center.x, y: a.frame.minY, width: b.center.x - a.center.x, height: foot - a.frame.minY)
            }
        // The heights it may be widest at: between any two controls' centres.
        let centres = [box.minY] + controls.map(\.center.y).sorted()
        let heights = form == .plain ? [box.minY] : zip(centres, centres.dropFirst()).filter { $1 - $0 > 1 }.map { ($0 + $1) / 2 }
        func best(even: Bool) -> Shape? {
            let shapes = corners.compactMap { corner -> Shape? in
                let grown = margin + corner, top = box.minY + corner, foot = box.maxY - corner
                guard foot > top else { return nil }
                func wall(_ x: CGFloat) -> Edge { .wall(x: x, from: top, to: foot) }
                let far = widest / 2 - corner
                let tried = heights.compactMap { height -> Shape? in
                    func stops(_ cs: [TouchPadLayout.Control], _ side: CGFloat) -> [Edge] {
                        cs.flatMap { c -> [Edge] in
                            let own = edges(c.frame, round: c.round, by: grown)
                            // Never wider again above or below its widest: what a control takes there it takes all the way.
                            let x = side > 0 ? c.frame.maxX + grown : c.frame.minX - grown
                            return own + [c.center.y < height ? .wall(x: x, from: top, to: c.center.y) : .wall(x: x, from: c.center.y, to: foot)]
                        }
                    }
                    let between = shut.flatMap { edges($0, round: false, by: grown) }
                    let left = stops(controls.filter { $0.center.x < middle }, 1), right = stops(controls.filter { $0.center.x >= middle }, -1)
                    if let fold {
                        return outlines(left: [wall(fold.maxX + grown)], right: right + [wall(box.maxX - corner)], top: top, foot: foot, corner: corner)
                    }
                    var a = left + [wall(max(box.minX + corner, middle - far))], b = right + [wall(min(box.maxX - corner, middle + far))]
                    if even { (a, b) = (a + b.map { $0.mirrored(about: middle) }, b + a.map { $0.mirrored(about: middle) }) }
                    return outlines(left: a + between, right: b + between, top: top, foot: foot, corner: corner)
                }
                let most = tried.map(\.area).max() ?? 0
                return tried.first { $0.area >= most * highShare }
            }
            let most = shapes.map(\.area).max() ?? 0
            return shapes.first { $0.area >= most * cornerShare }
        }
        guard fold == nil, let even = best(even: true) else { return best(even: false) }
        if let own = best(even: false), even.area < own.area * evenShare { return own }
        return even
    }

    // MARK: Where the coin's centre can go

    /// What stops the coin's centre on one side: a circle round a control's (or a tab's corner's) centre, or an upright wall.
    private enum Edge: Equatable {
        case circle(CGPoint, CGFloat)
        case wall(x: CGFloat, from: CGFloat, to: CGFloat)

        var span: (from: CGFloat, to: CGFloat) {
            switch self {
            case .circle(let c, let r): return (c.y - r, c.y + r)
            case .wall(_, let from, let to): return (from, to)
            }
        }
        /// How far in it reaches at `y`, from the left (`side` 1) or the right (-1).
        func x(_ y: CGFloat, side: CGFloat) -> CGFloat {
            switch self {
            case .circle(let c, let r): return c.x + side * max(0, r * r - (y - c.y) * (y - c.y)).squareRoot()
            case .wall(let x, _, _): return x
            }
        }
        func mirrored(about m: CGFloat) -> Edge {
            switch self {
            case .circle(let c, let r): return .circle(CGPoint(x: 2 * m - c.x, y: c.y), r)
            case .wall(let x, let from, let to): return .wall(x: 2 * m - x, from: from, to: to)
            }
        }
        /// The heights at which two edges cross.
        func crossings(_ o: Edge) -> [CGFloat] {
            switch (self, o) {
            case (.wall, .wall): return []
            case (.wall(let x, _, _), .circle(let c, let r)), (.circle(let c, let r), .wall(let x, _, _)):
                let h = r * r - (x - c.x) * (x - c.x)
                return h < 0 ? [] : [c.y - h.squareRoot(), c.y + h.squareRoot()]
            case (.circle(let a, let r), .circle(let b, let s)):
                let d = TouchPadLayout.distance(a, b)
                guard d > 0, d <= r + s, d >= abs(r - s) else { return [] }
                let along = (d * d + r * r - s * s) / (2 * d), off = max(0, r * r - along * along).squareRoot()
                let y = a.y + along * (b.y - a.y) / d, dy = off * (b.x - a.x) / d
                return [y - dy, y + dy]
            }
        }
    }

    /// The edges of what stands at `f` grown `by`: a round one's circle, else its sides and its four corners' circles.
    private static func edges(_ f: CGRect, round: Bool, by grown: CGFloat) -> [Edge] {
        if round { return [.circle(CGPoint(x: f.midX, y: f.midY), min(f.width, f.height) / 2 + grown)] }
        return [CGPoint(x: f.minX, y: f.minY), CGPoint(x: f.maxX, y: f.minY), CGPoint(x: f.minX, y: f.maxY), CGPoint(x: f.maxX, y: f.maxY)].map { .circle($0, grown) }
            + [.wall(x: f.minX - grown, from: f.minY, to: f.maxY), .wall(x: f.maxX + grown, from: f.minY, to: f.maxY)]
    }

    /// One height's room: from `from` to `to`, with what stops it at either side.
    private struct Band {
        var from: CGFloat, to: CGFloat, left: Edge, right: Edge
    }

    /// The largest useful pad between `left` and `right`: every height split where what stops the coin changes, the heights
    /// with room for it joined, and each such run's outline drawn.
    private static func outlines(left: [Edge], right: [Edge], top: CGFloat, foot: CGFloat, corner: CGFloat) -> Shape? {
        let all = left + right
        var heights = [top, foot]
        for (i, e) in all.enumerated() {
            heights += [e.span.from, e.span.to]
            for o in all[(i + 1)...] { heights += e.crossings(o) }
        }
        heights = heights.filter { $0 >= top && $0 <= foot }.sorted()
        var runs: [[Band]] = [], run: [Band] = []
        for (a, b) in zip(heights, heights.dropFirst()) where b - a > 1e-6 {
            let y = (a + b) / 2
            let stops = (left.filter { $0.span.from < y && $0.span.to > y }.max { $0.x(y, side: 1) < $1.x(y, side: 1) },
                         right.filter { $0.span.from < y && $0.span.to > y }.min { $0.x(y, side: -1) < $1.x(y, side: -1) })
            guard let l = stops.0, let r = stops.1, l.x(y, side: 1) < r.x(y, side: -1) else {
                if !run.isEmpty { runs.append(run); run = [] }
                continue
            }
            run.append(Band(from: a, to: b, left: l, right: r))
        }
        if !run.isEmpty { runs.append(run) }
        return runs.compactMap { trimmed($0, to: narrowest - 2 * corner) }.map { outline($0, corner: corner) }.filter(\.useful).max { $0.area < $1.area }
    }

    /// `run` without its ends narrower than `width`: a run is widest at one height and never wider again above or below it, so each
    /// end is cut where it first gets that narrow.
    private static func trimmed(_ run: [Band], to width: CGFloat) -> [Band]? {
        guard width > 0 else { return run }
        func room(_ b: Band, _ y: CGFloat) -> CGFloat { b.right.x(y, side: -1) - b.left.x(y, side: 1) }
        /// The height between `wide` and `narrow` where `b` gets that narrow.
        func cut(_ b: Band, _ wide: CGFloat, _ narrow: CGFloat) -> CGFloat {
            var (wide, narrow) = (wide, narrow)
            for _ in 0..<40 { let y = (wide + narrow) / 2; if room(b, y) >= width { wide = y } else { narrow = y } }
            return wide
        }
        let out = run.compactMap { b -> Band? in
            switch (room(b, b.from) >= width, room(b, b.to) >= width) {
            case (true, true): return b
            case (true, false): return Band(from: b.from, to: cut(b, b.from, b.to), left: b.left, right: b.right)
            case (false, true): return Band(from: cut(b, b.to, b.from), to: b.to, left: b.left, right: b.right)
            case (false, false): return nil
            }
        }
        return out.isEmpty ? nil : out
    }

    // MARK: Its outline

    /// A stretch of the way round the coin's centre's room: where it goes, and which way is out at its start and its end.
    private struct Stretch {
        var from: CGPoint, to: CGPoint
        var circle: (center: CGPoint, radius: CGFloat)?
        var out: CGVector
        func outward(at p: CGPoint) -> CGVector {
            guard let circle else { return out }
            return CGVector(dx: (circle.center.x - p.x) / circle.radius, dy: (circle.center.y - p.y) / circle.radius)
        }
    }

    /// The outline of what the coin covers as its centre goes everywhere in `run`: each stretch of the centre's own outline
    /// moved out by the coin's radius, and the coin's own edge at every corner of it.
    private static func outline(_ run: [Band], corner: CGFloat) -> Shape {
        var way: [Stretch] = []
        func level(_ a: CGFloat, _ b: CGFloat, _ y: CGFloat, up: Bool) {
            if abs(a - b) > 1e-6 { way.append(Stretch(from: CGPoint(x: a, y: y), to: CGPoint(x: b, y: y), circle: nil, out: CGVector(dx: 0, dy: up ? -1 : 1))) }
        }
        func side(_ e: Edge, from a: CGFloat, to b: CGFloat, _ side: CGFloat) {
            var circle: (center: CGPoint, radius: CGFloat)?
            if case .circle(let c, let r) = e { circle = (c, r) }
            way.append(Stretch(from: CGPoint(x: e.x(a, side: side), y: a), to: CGPoint(x: e.x(b, side: side), y: b), circle: circle, out: CGVector(dx: -side, dy: 0)))
        }
        guard let top = run.first, let foot = run.last else { return Shape(pieces: []) }
        // Along the top, down the right side, back along the foot, up the left side; a step out or in is level.
        level(top.left.x(top.from, side: 1), top.right.x(top.from, side: -1), top.from, up: true)
        for (i, band) in run.enumerated() {
            if i > 0 {
                let was = run[i - 1].right.x(band.from, side: -1), now = band.right.x(band.from, side: -1)
                level(was, now, band.from, up: now > was)
            }
            side(band.right, from: band.from, to: band.to, -1)
        }
        level(foot.right.x(foot.to, side: -1), foot.left.x(foot.to, side: 1), foot.to, up: false)
        for (i, band) in run.enumerated().reversed() {
            side(band.left, from: band.to, to: band.from, 1)
            if i > 0 {
                let now = run[i - 1].left.x(band.from, side: 1), was = band.left.x(band.from, side: 1)
                level(was, now, band.from, up: now > was)
            }
        }
        // Bands stopped by the same edge are one stretch.
        way = way.reduce(into: []) { out, s in
            if let l = out.last, l.circle?.center == s.circle?.center, l.circle?.radius == s.circle?.radius, s.circle != nil || l.out == s.out,
               TouchPadLayout.distance(l.to, s.from) < 1e-6 { out[out.count - 1].to = s.to } else { out.append(s) }
        }
        func angle(_ v: CGVector) -> CGFloat { atan2(v.dy, v.dx) }
        var pieces: [Piece] = []
        for (i, s) in way.enumerated() {
            let a = s.outward(at: s.from), b = s.outward(at: s.to)
            if let circle = s.circle {
                // Out is toward the circle's centre, so the arc is seen from it the other way round.
                let from = angle(a) + .pi
                var to = angle(b) + .pi
                while to > from + 1e-9 { to -= 2 * .pi }
                pieces.append(.arc(center: circle.center, radius: circle.radius - corner, from: from, to: to, outward: false))
            } else {
                pieces.append(.line(from: CGPoint(x: s.from.x + a.dx * corner, y: s.from.y + a.dy * corner), to: CGPoint(x: s.to.x + b.dx * corner, y: s.to.y + b.dy * corner)))
            }
            let next = way[(i + 1) % way.count], from = angle(b)
            var to = angle(next.outward(at: next.from))
            while to < from - 1e-6 { to += 2 * .pi }
            if to - from > 1e-3 { pieces.append(.arc(center: s.to, radius: corner, from: from, to: to, outward: true)) }
        }
        return Shape(pieces: pieces)
    }
}
