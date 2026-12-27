import Foundation

/// The time written into the picture (docs/latency-plan.md): the Mac tool (Scripts/latency) draws its clock as black and white
/// squares at every refresh, and the device reads it back out of the picture it shows, so one picture says when it was drawn.
///
/// A row of 17 squares that alternate, black at both ends, which says where the code is and how big a square is; under it
/// four rows of 17: 52 bits and 16 that check them. White all round it, one square wide. Squares this big come through any
/// bitrate; a square neither clearly black nor clearly white, or a sum that does not fit, and the picture counts as not read:
/// never as a wrong time.
///
/// The Connection Test's picture carries it too (docs/connection-test-plan.md): the host draws it, the device reads it.
///
/// Pure: Foundation only. Compiled into both apps, the Mac's tools and Tests/checks/latency.
public enum LatencyCode {
    public static let columns = 17
    /// The alternating row and the four with bits.
    public static let rows = 5

    /// What a code says.
    public struct Reading: Equatable {
        /// The Mac's wall clock as it drew, in tenths of a millisecond, the last `timeWrap` of them.
        public var time: Int
        /// The clicks the window has had, the last `tapWrap` of them.
        public var taps = 0
        /// Tenths of a millisecond from the last click to this drawing; `tapAgeNone`: longer ago, or none yet.
        public var tapAge = LatencyCode.tapAgeNone
        /// Tenths of a millisecond from this drawing to the display's refresh it is for, by macOS's word; `refreshNone`: not known.
        public var toRefresh = LatencyCode.refreshNone
        public init(time: Int, taps: Int = 0, tapAge: Int = LatencyCode.tapAgeNone, toRefresh: Int = LatencyCode.refreshNone) {
            self.time = time; self.taps = taps; self.tapAge = tapAge; self.toRefresh = toRefresh
        }
    }

    public static let timeBits = 26, tapBits = 6, ageBits = 12, refreshBits = 8
    public static let timeWrap = 1 << timeBits         // 1 h 51 min
    public static let tapWrap = 1 << tapBits
    public static let tapAgeNone = (1 << ageBits) - 1
    public static let refreshNone = (1 << refreshBits) - 1

    /// A reading from the Mac's clock (seconds since 1970) and what goes with it (seconds; nil: none).
    public static func reading(at wall: Double, taps: Int, tapAge: Double?, toRefresh: Double?) -> Reading {
        func tenths(_ s: Double?, none: Int) -> Int {
            guard let s, s.isFinite, s >= 0, s * 10_000 < Double(none) else { return none }
            return min(none - 1, Int((s * 10_000).rounded()))
        }
        let time = Int((wall * 10_000).rounded().truncatingRemainder(dividingBy: Double(timeWrap)))
        return Reading(time: time, taps: ((taps % tapWrap) + tapWrap) % tapWrap, tapAge: tenths(tapAge, none: tapAgeNone), toRefresh: tenths(toRefresh, none: refreshNone))
    }

    /// The whole time (seconds since 1970) a reading's `time` stands for: the one nearest `near`.
    public static func whole(_ time: Int, near: Double) -> Double {
        let wrap = Double(timeWrap), n = near * 10_000
        return (Double(time) + ((n - Double(time)) / wrap).rounded() * wrap) / 10_000
    }

    // MARK: The bits

    private static func bits(_ r: Reading) -> [Bool] {
        var out: [Bool] = []
        for (value, count) in [(r.time, timeBits), (r.taps, tapBits), (r.tapAge, ageBits), (r.toRefresh, refreshBits)] {
            for b in (0..<count).reversed() { out.append((value >> b) & 1 == 1) }
        }
        return out
    }

    /// CRC-16 (CCITT, 0xFFFF first), a bit at a time.
    public static func check(_ bits: [Bool]) -> Int {
        var crc = 0xFFFF
        for b in bits {
            let top = (crc >> 15) & 1 == 1
            crc = (crc << 1) & 0xFFFF
            if top != b { crc ^= 0x1021 }
        }
        return crc
    }

    /// The squares, row by row, true for black.
    public static func squares(_ r: Reading) -> [[Bool]] {
        var all = bits(r)
        let sum = check(all)
        for b in (0..<16).reversed() { all.append((sum >> b) & 1 == 1) }
        return [(0..<columns).map { $0 % 2 == 0 }] + (0..<4).map { row in Array(all[row * columns..<(row + 1) * columns]) }
    }

    public static func reading(_ squares: [Bool]) -> Reading? {
        guard squares.count == 4 * columns else { return nil }
        let body = squares.count - 16
        func number(_ from: Int, _ count: Int) -> Int { squares[from..<(from + count)].reduce(0) { $0 << 1 | ($1 ? 1 : 0) } }
        guard number(body, 16) == check(Array(squares[..<body])) else { return nil }
        var at = 0
        func next(_ count: Int) -> Int { defer { at += count }; return number(at, count) }
        return Reading(time: next(timeBits), taps: next(tapBits), tapAge: next(ageBits), toRefresh: next(refreshBits))
    }

    // MARK: In a picture

    /// One plane of a picture whose bytes say how bright it is: `step` bytes from pixel to pixel, the first at `base`.
    public struct Plane {
        public var base: UnsafePointer<UInt8>
        public var width: Int, height: Int, row: Int, step: Int
        public init(base: UnsafePointer<UInt8>, width: Int, height: Int, row: Int, step: Int) {
            self.base = base; self.width = width; self.height = height; self.row = row; self.step = step
        }
        @inline(__always) func at(_ x: Int, _ y: Int) -> Int { Int(base[y * row + x * step]) }
    }

    /// Where a code is: the top left corner of its first square, and a square's side, in pixels.
    public struct Place: Equatable { var x: Double, y: Double, side: Double }

    /// The code at `place`; nil where there is none, or one that cannot be read for sure.
    public static func read(_ p: Plane, at place: Place) -> Reading? {
        let end = Double(columns) * place.side, bottom = Double(rows) * place.side
        guard place.side >= 4, place.x >= 0, place.y >= 0, place.x + end <= Double(p.width), place.y + bottom <= Double(p.height) else { return nil }
        // Five points of a square, well inside it: the encoder blurs the edges.
        func square(_ column: Int, _ row: Int) -> Double {
            let x = place.x + (Double(column) + 0.5) * place.side, y = place.y + (Double(row) + 0.5) * place.side, d = place.side / 6
            var sum = 0
            for (dx, dy) in [(0, 0), (-d, -d), (d, -d), (-d, d), (d, d)] {
                sum += p.at(min(p.width - 1, max(0, Int(x + dx))), min(p.height - 1, max(0, Int(y + dy))))
            }
            return Double(sum) / 5
        }
        // The alternating row says what black and white are here.
        let first = (0..<columns).map { square($0, 0) }
        let black = stride(from: 0, to: columns, by: 2).map { first[$0] }, white = stride(from: 1, to: columns, by: 2).map { first[$0] }
        guard let blackest = black.max(), let whitest = white.min(), whitest - blackest > 60 else { return nil }
        let low = black.reduce(0, +) / Double(black.count), high = white.reduce(0, +) / Double(white.count)
        var out: [Bool] = []
        out.reserveCapacity(4 * columns)
        for row in 1..<rows {
            for column in 0..<columns {
                let v = (square(column, row) - low) / (high - low)
                if v < 0.35 { out.append(true) } else if v > 0.65 { out.append(false) } else { return nil }
            }
        }
        return reading(out)
    }

    /// Looks for a code anywhere in the picture, of squares of 8 pixels or more: on every fourth line, seventeen runs of black
    /// and white as long as each other.
    public static func find(_ p: Plane) -> (place: Place, reading: Reading)? {
        guard p.width > columns * 8, p.height > rows * 8 else { return nil }
        var starts = [Int](repeating: 0, count: columns + 1)        // where the last runs began, the oldest first
        for y in stride(from: 2, to: p.height, by: 4) {
            var runs = 0, dark = p.at(0, y) < 128
            for i in 0...columns { starts[i] = 0 }
            var x = 2
            while x < p.width {
                let now = p.at(x, y) < 128
                if now != dark {
                    for i in 0..<columns { starts[i] = starts[i + 1] }
                    starts[columns] = x
                    runs += 1
                    // A black run just ended, the seventeenth of a row that alternates.
                    if dark, runs > columns, let place = place(p, starts, y: y), let reading = read(p, at: place) { return (place, reading) }
                    dark = now
                }
                x += 2
            }
        }
        return nil
    }

    private static func place(_ p: Plane, _ starts: [Int], y: Int) -> Place? {
        let side = Double(starts[columns] - starts[0]) / Double(columns)
        guard side >= 8 else { return nil }
        for i in 0..<columns where abs(Double(starts[i + 1] - starts[i]) - side) > max(3, side / 4) { return nil }
        // Up to where the row begins; the white above it ends the alternation.
        let middles = (0..<columns).map { min(p.width - 1, Int(Double(starts[0]) + (Double($0) + 0.5) * side)) }
        func alternates(_ y: Int) -> Bool { middles.enumerated().allSatisfy { (p.at($0.element, y) < 128) == ($0.offset % 2 == 0) } }
        var top = y
        while top > 0, Double(y - top) < side + 2, alternates(top - 1) { top -= 1 }
        return Place(x: Double(starts[0]), y: Double(top), side: side)
    }
}
