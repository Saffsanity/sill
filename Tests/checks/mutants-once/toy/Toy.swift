import Foundation
enum Grade: String { case low = "low", high = "high" }
struct Toy {
    static let limit = 10, spare = 3
    static func double(_ x: Int, times: Int = 2) -> Int { x * times }
    static func firstOver(_ xs: [Int], _ most: Int) -> Int? {
        var found: Int?
        for x in xs {
            if x > most { found = x; break }
        }
        return found
    }
    static func sum(to n: Int) -> Int {
        var i = 0, sum = 0
        while i < n { i += 1; sum += i }
        return sum
    }
    static func unseen(_ x: Int) -> Int { x + 1 }
    static func clamp(_ x: Int) -> Int { min(x, limit) }
    var grade: Grade { Self.limit > 5 ? .high : .low }
}
