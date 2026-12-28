import Foundation
// What swift_bodies.py must read: { a brace in a comment, "a quote
/* and /* a nested */ { one */
protocol Told { func told() -> Int; var name: String { get }; init(x: Int) }
let top = 5, other = "a } brace \(["k": 1].map { "\($0.key)){" }.count) in a string"
struct Sample: Told {
    static let wait = 0.6, glint = 0.65          // two in one line
    static let table: [String: [Int]] = [
        "one": [1, 2], "two": [3],
    ]
    static let words = #"raw "quoted { "#
    static let long = 1
        + 2
        + 3
    private(set) var x: Int = 3 { didSet { count += 1 } }
    var count = 0
    var made: () -> Int = { let k = 4; return k }
    var name: String { "sample" }
    var both: Int { get { x + 1 } set { x = newValue - 1 } }
    var kind: Kind { switch x { case 0: .none; default: .some } }
    enum Kind: String { case none = "no", some = "yes"; var short: String { String(rawValue.prefix(1)) } }
    init(x: Int) { self.x = x }
    subscript(i: Int) -> Int { x * i }
    static func < (a: Sample, b: Sample) -> Bool { a.x < b.x }
    func told() -> Int { count }
    mutating func set(_ v: Int = 7, by step: Int = 1, _ more: [Int] = [1, 2], _ f: (Int) -> Int = { $0 + 1 }) {
        x = f(v)
            * step
    }
    func outer(_ n: Int) -> Int {
        func inner(_ m: Int) -> Int { m * 2 }
        var sum = 0
        for i in 0..<n where i != 3 {
            if i > 5 { break }
            sum += inner(i)
        }
        return sum
    }
    func generic<T: Comparable>(_ a: T, _ b: T) -> [T] where T: Hashable {
        a < b ? [a, b] : [b, a]
    }
    func nothing() { print("""
        { "three" \(x) }
        """) }
}
