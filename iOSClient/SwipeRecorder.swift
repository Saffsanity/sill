#if DEBUG
import CoreGraphics
import Foundation

/// DEBUG alone, in no build people get: the shape of each swipe on Laptop Keyboard, kept on this device so that real swipes can be
/// measured against the matcher (Noah's own, first: Swipe to Type is a trial). Nothing sends it anywhere; it is copied off by hand,
/// on his word (docs/BUILD-AND-RUN.md). A line of `Library/Application Support/SwipeRecordings.jsonl` a swipe:
/// - `at`, `x`, `y`: the points, from the landing (at 0 s) to the lift, on the board; `keys`: the letters' middles there, a to z.
/// - `meant`: the word, only where a tap on one of the three choices said which it was.
/// - `undone`: the word was taken back with delete.
/// What is typed key by key is never in it, nor the app, the field, the time of day, or the matcher's guess.
struct SwipeRecord: Codable, Equatable {
    var at: [Double]
    var x: [Double]
    var y: [Double]
    var keys: [[Double]]
    var meant: String?
    var undone: Bool?

    init(points: [CGPoint], times: [Double], centers: [CGPoint]) {
        func tenth(_ v: CGFloat) -> Double { (Double(v) * 10).rounded() / 10 }
        let start = times.first ?? 0
        at = times.map { (($0 - start) * 1000).rounded() / 1000 }
        x = points.map { tenth($0.x) }
        y = points.map { tenth($0.y) }
        keys = centers.map { [tenth($0.x), tenth($0.y)] }
    }

    var points: [CGPoint] { zip(x, y).map { CGPoint(x: $0, y: $1) } }
    var centers: [CGPoint] { keys.map { CGPoint(x: $0.first ?? 0, y: $0.last ?? 0) } }

    static func read(_ text: String) -> [SwipeRecord] {
        text.split(separator: "\n").compactMap { try? JSONDecoder().decode(SwipeRecord.self, from: Data($0.utf8)) }
    }
}

/// Holds the last swipe until it is known what became of it, then writes its line.
final class SwipeRecorder {
    static let shared = SwipeRecorder(file: try? FileManager.default
        .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        .appendingPathComponent("SwipeRecordings.jsonl"))
    /// About 4 MB; no more is written after it.
    static let most = 4_000_000

    /// Under the device's lock. The check's own recorder takes none: a Mac writes no such file while its screen is locked,
    /// and that is when the checks run by themselves.
    static let protection: Data.WritingOptions = .completeFileProtection

    private let file: URL?
    private let options: Data.WritingOptions
    private var last: SwipeRecord?
    private let queue = DispatchQueue(label: "sill.swipe-recorder", qos: .utility)

    init(file: URL?, options: Data.WritingOptions = SwipeRecorder.protection) { self.file = file; self.options = options }

    func swiped(_ points: [CGPoint], _ times: [Double], centers: [CGPoint]) {
        over()
        last = SwipeRecord(points: points, times: times, centers: centers)
    }
    func meant(_ word: String) { last?.meant = word }
    func undone() {
        last?.undone = true
        over()
    }
    /// Nothing more becomes of the last one.
    func over() {
        guard let record = last, let file, var line = try? JSONEncoder().encode(record) else { return }
        last = nil
        line.append(0x0A)
        let options = options
        queue.async {
            let size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
            guard size < Self.most else { return }
            if size == 0 {
                try? line.write(to: file, options: options)
                var kept = file, values = URLResourceValues()
                values.isExcludedFromBackup = true
                try? kept.setResourceValues(values)
            } else if let handle = try? FileHandle(forWritingTo: file) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: line)
            }
        }
    }
    /// Waits for what was written (the check's).
    func flush() { queue.sync {} }
}
#endif
