import Foundation

/// Kind 62 (docs/connection-test-plan.md, "The wire"): the Connection Test between a device and the Mac, both ways, its type in
/// the first byte as kinds 46, 48 and 55 have.
///
/// - Type 1, device → host: JSON `Ask`, one step at a time: `start`, `down`, `up`, `upEnd`, `picture`, `result`, `end`.
/// - Type 2, host → device: JSON `Answer` to a step by its word (`to`), or `to` "end" by itself when the Mac ends it.
/// - Type 3, both ways: padding, only between a `down` and its answer (host → device) and between an `up`'s answer and the
///   device's `upEnd` (device → host). Its bytes mean nothing and nobody keeps them.
///
/// Additive (docs/COMPATIBILITY.md): a device sends it only to a host whose window list says `connectionTest` 1 or more, a host
/// only to a device whose hello said so; every field optional, words as strings. An older peer never says it and gets none.
public enum ConnectionTestWire {
    /// What a hello and a window list say.
    public static let generation = 1
    /// The most a type 1 or 2 may weigh; one larger is dropped whole.
    public static let maxJSON = 16 * 1024

    public static func takes(_ said: Int?) -> Bool { (said ?? 0) >= generation }

    public enum Step: String, CaseIterable, Sendable { case start, down, up, upEnd, picture, result, end }

    public struct Ask: Codable, Equatable, Sendable {
        /// The test it belongs to, any number of the device's.
        public var test: Int?
        /// `Step`'s raw value.
        public var step: String?
        /// The device counts itself away from home; the Mac's own word counts too.
        public var away: Bool?
        /// With `result`: the whole test, for Sill for Mac's Settings.
        public var report: ConnectionTest.Report?
        public init(test: Int, step: Step, away: Bool? = nil, report: ConnectionTest.Report? = nil) {
            self.test = test; self.step = step.rawValue; self.away = away; self.report = report
        }
    }

    public struct Answer: Codable, Equatable, Sendable {
        public var test: Int?
        public var to: String?
        /// To `start`: the Mac's own side, and why it will not do the speeds or the picture (`ConnectionTest.Skip`).
        /// To any other step, `speedSkip` or `pictureSkip` alone says it is not done.
        public var mac: ConnectionTest.Side?
        public var speedSkip: String?
        public var pictureSkip: String?
        /// The Mac counts this device as away from home.
        public var away: Bool?
        /// To `upEnd`: what got through to the Mac, in Mb/s. To `down`: the share of it TCP sent again, in percent.
        public var mbps: Double?
        public var resent: Double?
        /// To `picture`, twice: as it begins, `seconds` alone; at its end what the Mac put in and its encoder's figures.
        public var seconds: Double?
        public var picture: ConnectionTest.Picture?
        public init(test: Int?, to step: Step) { self.test = test; to = step.rawValue }

        /// A Mac's figures as a device may count with them (any Mac's: an unpaired one's too).
        public func cleaned() -> Answer {
            var a = self
            a.mac = mac?.cleaned(); a.picture = picture?.cleaned()
            a.mbps = ConnectionTest.real(mbps); a.resent = ConnectionTest.real(resent)
            a.seconds = ConnectionTest.real(seconds).map { min($0, ConnectionTest.Limits.picture) }
            return a
        }
    }

    public enum Message: Equatable, Sendable {
        case ask(Ask), answer(Answer), padding(Int)

        /// Nil for what is none: empty, a type nobody knows, a JSON too large or not one.
        public static func parse(_ data: Data) -> Message? {
            guard let type = data.first else { return nil }
            if type == 3 { return .padding(data.count) }
            guard data.count <= maxJSON + 1 else { return nil }
            let body = Data(data.dropFirst())
            switch type {
            case 1: return Wire.decode(Ask.self, from: body).map { ask in
                var ask = ask
                ask.report = ask.report?.cleaned()
                return .ask(ask)
            }
            case 2: return Wire.decode(Answer.self, from: body).map { .answer($0.cleaned()) }
            default: return nil
            }
        }
    }

    public static func payload(_ ask: Ask) -> Data { Data([1]) + Wire.encode(ask) }
    public static func payload(_ answer: Answer) -> Data { Data([2]) + Wire.encode(answer) }

    /// One whole message of padding, `ConnectionTest.Limits.piece` bytes with its header: random, so nothing on the way can
    /// make it smaller. Made once a burst.
    public static func padding(now: Double) -> Data {
        var body = Data(count: ConnectionTest.Limits.piece - StreamMessage.headerLength)
        body.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return }
            arc4random_buf(base, raw.count)
        }
        body[body.startIndex] = 3
        return StreamMessage(kind: .connectionTest, timestamp: now, isKeyframe: false, payload: body).serialized()
    }
}

/// The Mac's side of the rule (docs/connection-test-plan.md): one test at a time, each step once and in order, seconds and bytes
/// held whatever a device sends, and over as soon as the device goes quiet, leaves, or another one comes. The host's network
/// queue keeps one. Pure (Tests/checks/connection-test).
public struct ConnectionTestTurn<Owner: Equatable>: Equatable {
    public typealias Skip = ConnectionTest.Skip
    public typealias Step = ConnectionTestWire.Step
    typealias Limits = ConnectionTest.Limits

    public private(set) var owner: Owner?
    public private(set) var test = 0
    public private(set) var away = false
    private var began = 0.0
    private var heard = 0.0
    private var done: [Step] = []
    /// Why the speeds are not done; nil: they may be.
    private var speedSkip: Skip?
    /// The device's padding, while it may send some.
    private var takes = false
    public private(set) var burst = ConnectionTest.Burst()

    public init() {}
    public static func == (a: Self, b: Self) -> Bool { a.owner == b.owner && a.test == b.test && a.done == b.done && a.takes == b.takes }

    /// A device's `start`: whether it is let in. While another device's test runs it is not; its own earlier one is over.
    public mutating func start(_ who: Owner, test: Int, away: Bool, speedSkip: Skip?, now: Double) -> Bool {
        if let owner, owner != who, !expired(now) { return false }
        self = Self()
        owner = who; self.test = test; self.away = away; self.speedSkip = speedSkip
        began = now; heard = now; done = [.start]
        return true
    }

    /// The Mac found a reason after all.
    public mutating func refuseSpeeds(_ why: Skip) { speedSkip = speedSkip ?? why }

    /// A later step of the running test, once each and in order, `up` before its `upEnd`; false: ignored.
    public mutating func takes(_ step: Step, from who: Owner, test: Int, now: Double) -> Bool {
        guard owner == who, self.test == test, !expired(now) else { return false }
        // Every step done comes before this one: never one again, never one back.
        let order = Step.allCases
        guard let i = order.firstIndex(of: step), done.allSatisfy({ (order.firstIndex(of: $0) ?? 0) < i }) else { return false }
        switch step {
        case .down, .up: guard speedSkip == nil else { return false }
        case .upEnd: guard done.contains(.up) else { return false }
        case .start: return false
        case .picture, .result, .end: break
        }
        heard = now
        done.append(step)
        takes = step == .up
        if step == .up { burst = ConnectionTest.Burst() }
        return true
    }

    /// The device's padding: counted while it may come; false: more than it may send, or when it may not, and the test is over.
    public mutating func padding(_ bytes: Int, from who: Owner, now: Double) -> Bool {
        // Left of a test that is over already: nothing.
        guard owner == who else { return true }
        guard takes, burst.bytes + bytes <= Limits.burstBytes(away: away, up: true) + 2 * Limits.piece else { return false }
        heard = now
        burst.came(bytes, at: now)
        return true
    }

    /// The Mac's own side of a step runs (a burst out, the picture): the device has nothing to say meanwhile.
    public mutating func works(now: Double) { if owner != nil { heard = now } }

    public func expired(_ now: Double) -> Bool {
        guard owner != nil else { return false }
        return now - began > Limits.mostSeconds || now - heard > Limits.quiet
    }

    public mutating func end() { self = Self() }
}
