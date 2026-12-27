import CoreGraphics
import Foundation

/// A finger's way over the keys, matched against the ways of words: the published method (Kristensson and Zhai's SHARK2, UIST
/// 2004: where the way goes, held against the word's own way from key to key, with how common the word is), with one thing
/// more: the letters must lie on the way in their order, which bears a corner cut better than points compared one by one.
/// Distances are in keys (one letter to the next), so the board may be any width. The weights were tuned on made-up swipes
/// (docs/steps/2026-12-27-swipe-typing.md); real ones may move them.
///
/// Pure: Foundation and CoreGraphics, checked in Tests/checks/swipe-typing.
struct SwipeMatcher: Sendable {
    struct Tuning: Sendable {
        /// How far a finger passes a letter by (one sigma), in keys.
        var letter = 0.43
        /// How much the two ways' distance from each other counts beside the letters.
        var way = 4.3
        /// How much a word's rarity counts, a bit of it.
        var rarity = 0.46
        /// How far from the landing and the lift the first and last letter may lie, in keys, and how much longer or shorter
        /// a word's way may be.
        var reach = 1.45
        var length = 0.55
    }
    struct Guess: Equatable { let word: Int; let cost: Double }

    /// Each letter's middle, a to z.
    let centers: [CGPoint]
    /// From one letter's middle to the next in its row, and from row to row.
    let pitch: CGFloat
    var tuning = Tuning()
    static let samples = 40

    init(centers: [CGPoint], pitch: CGFloat) {
        self.centers = centers.map { CGPoint(x: $0.x / pitch, y: $0.y / pitch) }
        self.pitch = pitch
    }

    /// `points` at equal steps along the way.
    static func resampled(_ points: [CGPoint], _ n: Int) -> (points: [CGPoint], length: Double) {
        var length = 0.0
        for i in 1..<max(1, points.count) { length += hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y) }
        guard points.count > 1, length > 0 else { return (Array(repeating: points.first ?? .zero, count: n), 0) }
        var out: [CGPoint] = [points[0]], i = 1, done = 0.0
        out.reserveCapacity(n)
        for k in 1..<n {
            let want = length * Double(k) / Double(n - 1)
            while i < points.count - 1, done + hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y) < want {
                done += hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y); i += 1
            }
            let a = points[i - 1], b = points[i], step = hypot(b.x - a.x, b.y - a.y), t = step > 0 ? min(1, max(0, (want - done) / step)) : 0
            out.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
        }
        return (out, length)
    }

    /// The likeliest words for `path` (points on the board), best first. A word that begins with another letter than the one
    /// the finger landed on counts too: looking only at that letter's words was worse (86.7 % right first, not 90.8 %).
    func match(_ path: [CGPoint], in words: SwipeWords, count: Int = 3) -> [Guess] {
        guard path.count > 1 else { return [] }
        let n = Self.samples
        let (points, length) = Self.resampled(path.map { CGPoint(x: $0.x / pitch, y: $0.y / pitch) }, n)
        func near(_ p: CGPoint) -> [Int] { (0..<26).filter { hypot(centers[$0].x - p.x, centers[$0].y - p.y) <= tuning.reach } }
        let firsts = near(points[0]), lasts = near(points[n - 1])
        // Every letter's distance from every point, once: the words only add them up.
        var away = [Double](repeating: 0, count: 26 * n)
        let sharp = 1 / (2 * tuning.letter * tuning.letter)
        for c in 0..<26 { for j in 0..<n {
            let dx = centers[c].x - points[j].x, dy = centers[c].y - points[j].y
            away[c * n + j] = (dx * dx + dy * dy) * sharp
        } }
        var best: [Guess] = []
        var row = [Double](repeating: 0, count: n), corners: [CGPoint] = []
        for a in firsts { for b in lasts { for w in words.buckets[a * 26 + b] {
            let rare = Double(words.rarity[w]) / 4 * tuning.rarity
            let limit = best.count == count ? best[count - 1].cost : .infinity
            if rare >= limit { break }                                   // the bucket goes from common to rare
            let key = words.key(w)
            corners.removeAll(keepingCapacity: true)
            var own = 0.0
            for c in key {
                let p = centers[Int(c)]
                if let q = corners.last { if q == p { continue }; own += hypot(p.x - q.x, p.y - q.y) }
                corners.append(p)
            }
            guard abs(log((own + 0.7) / (length + 0.7))) < tuning.length else { continue }
            // The letters in their order along the way: each at the point that suits it, none before the last one's. The
            // first is at the landing, the last at the lift.
            var cost = rare + away[a * n] + away[b * n + n - 1]
            if cost >= limit { continue }
            for j in 0..<n { row[j] = 0 }
            for c in key.dropFirst().dropLast() {
                var least = Double.infinity
                for j in 0..<n { least = min(least, row[j]); row[j] = least + away[Int(c) * n + j] }
            }
            cost += row.min() ?? 0
            if cost >= limit { continue }
            // The two ways held against each other, point by point.
            var apart = 0.0
            if corners.count > 1 {
                var i = 1, done = 0.0, step = hypot(corners[1].x - corners[0].x, corners[1].y - corners[0].y)
                for j in 0..<n {
                    let want = own * Double(j) / Double(n - 1)
                    while i < corners.count - 1, done + step < want {
                        done += step; i += 1
                        step = hypot(corners[i].x - corners[i - 1].x, corners[i].y - corners[i - 1].y)
                    }
                    let t = step > 0 ? min(1, (want - done) / step) : 0
                    let dx = corners[i - 1].x + (corners[i].x - corners[i - 1].x) * t - points[j].x
                    let dy = corners[i - 1].y + (corners[i].y - corners[i - 1].y) * t - points[j].y
                    apart += dx * dx + dy * dy
                }
            } else { for j in 0..<n { apart += pow(corners[0].x - points[j].x, 2) + pow(corners[0].y - points[j].y, 2) } }
            cost += tuning.way * apart / Double(n) * sharp
            if cost >= limit { continue }
            let at = best.firstIndex { cost < $0.cost } ?? best.count
            best.insert(Guess(word: w, cost: cost), at: at)
            if best.count > count { best.removeLast() }
        } } }
        return best
    }
}

/// Whether a finger on the keys swipes a word, or only slipped off a key, or left for the trackpad. As it moves it is asked
/// again; `swipe` is for good until it lifts or leaves the keys, `never` too.
struct SwipeGate: Equatable {
    enum Verdict: Equatable { case notYet, swipe, never }
    /// Farther than a finger slides on its key (LaptopKeyboard.Board.slide), in points off the cap, and onto another letter.
    static let off: CGFloat = 14
    /// The finger has left its key by then, in seconds from its landing: the key is down on the Mac all that time, and one
    /// held longer repeats there or opens the accents.
    static let start = 0.35
    private(set) var verdict: Verdict
    private let cap: CGRect
    private let landed: Double
    /// The space bar's lower edge: past it the finger is on its way to the trackpad.
    private let floor: CGFloat

    /// `letter`: the finger landed on a letter's cap. `chord`: ctrl, opt or cmd is held or latched, or fn is on. `alone`: no
    /// other finger is on the keys, but one that holds shift.
    init(cap: CGRect, letter: Bool, chord: Bool, alone: Bool, floor: CGFloat, at time: Double) {
        self.cap = cap
        self.floor = floor
        landed = time
        verdict = letter && !chord && alone ? .notYet : .never
    }
    /// The finger is at `point`, over a letter (`letter`) or not.
    mutating func moved(to point: CGPoint, letter: Bool, at time: Double) {
        if point.y > floor { verdict = .never; return }
        guard verdict == .notYet else { return }
        if cap.insetBy(dx: -Self.off, dy: -Self.off).contains(point) {
            if time - landed > Self.start { verdict = .never }
            return
        }
        if letter { verdict = .swipe }
    }
    /// Another finger landed on the keys: somebody types with two hands and slipped.
    mutating func another() { verdict = .never }
}
