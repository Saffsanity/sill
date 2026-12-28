import Foundation

/// At most so many lines of a kind in any minute of the log, and how many were left out, for the next line that is written
/// to say. A value: times are the caller's monotonic seconds. Pure; `Tests/checks/log-lines`.
struct LineBudget {
    static let span = 60.0
    let most: Int
    private var written: [Double] = []
    private var left = 0

    init(most: Int) { self.most = most }

    /// Nil: the line is left out. Else it is written, and this many were not since the last one that was.
    mutating func take(at now: Double) -> Int? {
        written.removeAll { now - $0 >= Self.span }
        guard written.count < most else { left += 1; return nil }
        written.append(now)
        defer { left = 0 }
        return left
    }
}
