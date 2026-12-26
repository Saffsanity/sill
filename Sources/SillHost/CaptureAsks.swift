import Foundation

/// One thing Sill asks of macOS's capture service: to start or to stop the capture of something. What is captured is named
/// by its kind and its display's number alone, never by a window's title or an app's name.
struct CaptureAsk: Equatable, Sendable {
    enum What: Equatable, Sendable {
        case start
        /// The start of what streamed a moment ago: a resize, another rate, a capture that macOS had stopped.
        case restart
        case stop
    }

    enum Of: Equatable, Sendable {
        case window(display: UInt32?, sills: Bool)
        case desktop(display: UInt32?, sills: Bool)
        /// The sound of one app, or of every app but Sill.
        case appSound(display: UInt32?, sills: Bool)
        case macSound(display: UInt32?)
    }

    var what: What
    var of: Of

    var words: String {
        let verb: String
        switch what {
        case .start: verb = "start"
        case .restart: verb = "restart"
        case .stop: verb = "stop"
        }
        func on(_ display: UInt32?, _ sills: Bool) -> String { display.map { "\(sills ? "Sill's display" : "display") \($0)" } ?? (sills ? "Sill's display" : "no display known") }
        switch of {
        case .window(let display, let sills): return "\(verb) the picture of a window on \(on(display, sills))"
        case .desktop(let display, let sills): return "\(verb) the picture of the Desktop, \(on(display, sills))"
        case .appSound(let display, let sills): return "\(verb) the sound of one app, \(on(display, sills))"
        case .macSound(let display): return "\(verb) the sound of the whole Mac, \(on(display, false))"
        }
    }
}

/// What the log says of the asks, each by a number that ties it to its answer: as it is asked, as it is answered or fails,
/// and while it stands with no answer. On 2026-12-25 starts stood for up to 58.6 s, and no log held when Sill had asked
/// (docs/steps/2026-12-26-log-lines.md); one that is never answered left nothing at all. A value: times are the caller's
/// monotonic seconds. Pure; `Tests/checks/log-lines`.
struct CaptureAskBook {
    /// How long an ask has stood when that is said, in seconds.
    static let stands: [Double] = [1, 5, 30]
    /// So many asks a minute have their line, and so many lines a minute tell of trouble (no answer yet, a failure).
    static let mostAsks = 30, mostTrouble = 30

    private struct Open {
        let ask: CaptureAsk
        let at: Double
        /// A line has named this number, so its answer has one too.
        var named: Bool
    }
    private var last = 0
    private var open: [Int: Open] = [:]
    private var asks = LineBudget(most: mostAsks), trouble = LineBudget(most: mostTrouble)

    /// About to be asked: its number, and the lines to write first.
    mutating func asked(_ ask: CaptureAsk, at now: Double) -> (number: Int, lines: [String]) {
        last += 1
        let left = asks.take(at: now)
        open[last] = Open(ask: ask, at: now, named: left != nil)
        guard let left else { return (last, []) }
        return (last, (left > 0 ? ["Capture asks: \(left) before this one not written (at most \(Self.mostAsks) a minute are)."] : [])
                + ["Capture ask \(last): \(ask.words)."])
    }

    /// Looked at while it may still stand: the lines, and how long until the next look (nil: answered, or no more looks).
    mutating func looked(_ number: Int, at now: Double) -> (lines: [String], next: Double?) {
        guard let one = open[number] else { return ([], nil) }
        let stood = now - one.at
        let next = Self.stands.first { $0 > stood + 0.001 }.map { $0 - stood }
        guard stood >= Self.stands[0] - 0.001 else { return ([], next) }
        return (tell("no answer yet after \(Self.seconds(stood))", number, at: now), next)
    }

    /// Answered: `failure` is its error's domain and code, nil when it did what was asked. A second answer says nothing.
    mutating func answered(_ number: Int, failure: String?, at now: Double) -> [String] {
        guard let one = open[number] else { return [] }
        let after = Self.seconds(now - one.at)
        defer { open[number] = nil }
        if let failure { return tell("failed after \(after), \(failure)", number, at: now) }
        return one.named ? ["Capture ask \(number): answered after \(after)."] : []
    }

    /// A line of trouble, which names what was asked: the ask's own line may have been left out.
    private mutating func tell(_ what: String, _ number: Int, at now: Double) -> [String] {
        guard let one = open[number], let left = trouble.take(at: now) else { return [] }
        open[number]?.named = true
        return (left > 0 ? ["Capture asks: \(left) lines of trouble before this one not written (at most \(Self.mostTrouble) a minute are)."] : [])
            + ["Capture ask \(number): \(what) (\(one.ask.words))."]
    }

    static func seconds(_ s: Double) -> String { String(format: "%.3f s", locale: Locale(identifier: "en_US_POSIX"), max(0, s)) }
}

/// The asks as they are made, from any thread, into Sill's log alone (never the CLI's stdout). It changes nothing of a
/// start or a stop, and runs a look 1 s after each ask, no more once it is answered.
final class CaptureAsks: @unchecked Sendable {
    static let shared = CaptureAsks { HostLog.shared.append($0) }

    private let lock = NSLock()
    private var book = CaptureAskBook()     // under `lock`, as is the writing, so an ask's line is before its answer's
    private let write: (String) -> Void

    init(write: @escaping (String) -> Void) { self.write = write }

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    /// Right before macOS is asked. The number is for `answered`.
    func ask(_ ask: CaptureAsk) -> Int {
        let number: Int = lock.withLock {
            let (number, lines) = book.asked(ask, at: Self.now)
            lines.forEach(write)
            return number
        }
        look(at: number, in: CaptureAskBook.stands[0])
        return number
    }

    func answered(_ number: Int, _ error: Error?) {
        let failure = error.map { let e = $0 as NSError; return "\(e.domain) \(e.code)" }
        lock.withLock { book.answered(number, failure: failure, at: Self.now).forEach(write) }
    }

    private func look(at number: Int, in seconds: Double) {
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { [self] in
            let next: Double? = lock.withLock {
                let (lines, next) = book.looked(number, at: Self.now)
                lines.forEach(write)
                return next
            }
            if let next { look(at: number, in: next) }
        }
    }
}
