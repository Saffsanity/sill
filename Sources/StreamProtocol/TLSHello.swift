import Foundation

/// TLS 1.3's two hellos, read as they cross the wire in plain: which key-exchange groups the client
/// offered and sent a key share for, which one the server chose, whether it asked for another
/// (a HelloRetryRequest), and how big each hello was (docs/post-quantum-plan.md, step 1). Nothing
/// here touches a key or a byte after the hellos: from the server's next message on, TLS 1.3
/// encrypts everything.
///
/// Apple's TLS has no public call that picks or reports the group, so this is how Sill learns it:
/// TLSGroupObserver reads the hellos below TLS in both apps, and the gate's relay
/// (Scripts/tls-check) reads them between a test client and a synthetic host. Pure, and checked by
/// Tests/checks/tls-hello on hand-built and captured hellos, with mutants.
///
/// RFC 8446 §4 and §5: a record is type (1), legacy version (2), length (2), then up to 2^14 bytes;
/// a handshake message is type (1), length (3), body, and may span records. A ClientHello's
/// extensions carry `supported_groups` (10) and `key_share` (51); a ServerHello's carries the one
/// chosen share, or, in a HelloRetryRequest (a ServerHello whose random is the RFC's constant), the
/// group the client must send a share for instead.
public enum TLSHello {
    /// The hybrid of X25519 and ML-KEM-768 (draft-ietf-tls-ecdhe-mlkem): post-quantum and classical
    /// together, the session safe while either holds.
    public static let x25519MLKEM768: UInt16 = 0x11EC
    public static let x25519: UInt16 = 0x001D
    public static let secp256r1: UInt16 = 0x0017

    /// RFC 8701's GREASE values (0x0A0A, 0x1A1A, … 0xFAFA): a client offers one, with a one-byte
    /// share, to keep servers tolerant of groups they don't know; never chosen. Apple's TLS sends one.
    public static func isGrease(_ group: UInt16) -> Bool { group & 0x0F0F == 0x0A0A && group >> 8 == group & 0xFF }

    /// The group's name as the IANA registry has it, short; an unknown one in hex.
    public static func name(_ group: UInt16) -> String {
        if isGrease(group) { return "GREASE" }
        switch group {
        case 0x0017: return "P-256"
        case 0x0018: return "P-384"
        case 0x0019: return "P-521"
        case 0x001D: return "X25519"
        case 0x001E: return "X448"
        case 0x0100: return "ffdhe2048"
        case 0x0101: return "ffdhe3072"
        case 0x0200: return "MLKEM512"
        case 0x0201: return "MLKEM768"
        case 0x0202: return "MLKEM1024"
        case 0x11EB: return "SecP256r1MLKEM768"
        case 0x11EC: return "X25519MLKEM768"
        case 0x11ED: return "SecP384r1MLKEM1024"
        case 0x6399: return "X25519Kyber768Draft00"
        default: return String(format: "0x%04X", group)
        }
    }

    /// Whether `group` protects the session against a future quantum computer: an ML-KEM (or its
    /// draft, Kyber) inside, alone or as a hybrid.
    public static func isPostQuantum(_ group: UInt16) -> Bool {
        switch group {
        case 0x0200, 0x0201, 0x0202, 0x11EB, 0x11EC, 0x11ED, 0x6399: return true
        default: return false
        }
    }

    public struct ClientHello: Equatable, Sendable {
        /// `supported_groups`, in the client's order of preference.
        public var groups: [UInt16]
        /// The groups the client sent a key share for, in its order.
        public var keyShares: [UInt16]
        /// Whether `supported_versions` offers TLS 1.3 (0x0304).
        public var offersTLS13: Bool
        /// The handshake message's size in bytes, its 4-byte header included (the records add 5
        /// bytes each).
        public var size: Int
        public init(groups: [UInt16], keyShares: [UInt16], offersTLS13: Bool, size: Int) {
            self.groups = groups; self.keyShares = keyShares; self.offersTLS13 = offersTLS13; self.size = size
        }
    }

    public struct ServerHello: Equatable, Sendable {
        /// The group of the server's key share, or the group a HelloRetryRequest asks for; nil
        /// when the hello has no `key_share` (TLS 1.2, or a resumption without a new key).
        public var group: UInt16?
        /// A HelloRetryRequest: the client's shares had none the server takes, so it costs a round trip.
        public var isRetry: Bool
        /// `supported_versions`' choice (0x0304 for TLS 1.3), nil when absent (TLS 1.2).
        public var version: UInt16?
        public var size: Int
        public init(group: UInt16?, isRetry: Bool, version: UInt16?, size: Int) {
            self.group = group; self.isRetry = isRetry; self.version = version; self.size = size
        }
    }

    public enum Message: Equatable, Sendable {
        case client(ClientHello)
        case server(ServerHello)
    }

    public enum Parse: Equatable, Sendable {
        /// The first message is not complete yet.
        case needMore
        case done(Message)
        /// Not a TLS hello, or a malformed one; the reason in a few words.
        case invalid(String)
    }

    /// The most a direction's bytes are kept for: a hello is a few KB (one with an ML-KEM share
    /// about 1.6 KB), and a reader gives up past this.
    public static let maxBytes = 65536

    /// RFC 8446 §4.1.3: a HelloRetryRequest is a ServerHello with this random.
    static let retryRandom: [UInt8] = [
        0xCF, 0x21, 0xAD, 0x74, 0xE5, 0x9A, 0x61, 0x11, 0xBE, 0x1D, 0x8C, 0x02, 0x1E, 0x65, 0xB8, 0x91,
        0xC2, 0xA2, 0x11, 0x16, 0x7A, 0xBB, 0x8C, 0x5E, 0x07, 0x9E, 0x09, 0xE2, 0xC8, 0xA8, 0x33, 0x9C,
    ]

    /// The first handshake message in `bytes` (the start of one direction of a connection), read
    /// out of as many records as it spans: a ClientHello or a ServerHello.
    public static func parse(_ bytes: [UInt8]) -> Parse {
        var message: [UInt8] = []
        var at = 0
        while true {
            if message.count >= 4 {
                let length = Int(message[1]) << 16 | Int(message[2]) << 8 | Int(message[3])
                if length + 4 > maxBytes { return .invalid("a handshake message of \(length) bytes") }
                if message.count >= length + 4 { return hello(type: message[0], body: Array(message[4..<(4 + length)])) }
            }
            guard bytes.count - at >= 5 else { return bytes.count > maxBytes ? .invalid("no hello in \(bytes.count) bytes") : .needMore }
            guard bytes[at] == 22 else { return .invalid("a record of type \(bytes[at]), not a handshake") }
            guard bytes[at + 1] == 3 else { return .invalid("not TLS") }
            let length = Int(bytes[at + 3]) << 8 | Int(bytes[at + 4])
            guard length > 0, length <= 16384 else { return .invalid("a record of \(length) bytes") }
            guard bytes.count - at - 5 >= length else { return .needMore }
            message += bytes[(at + 5)..<(at + 5 + length)]
            at += 5 + length
        }
    }

    static func hello(type: UInt8, body: [UInt8]) -> Parse {
        let size = body.count + 4
        var r = Reader(body)
        switch type {
        case 1:
            guard r.skip(2 + 32), let session = r.u8(), session <= 32, r.skip(Int(session)),
                  let suites = r.u16(), suites >= 2, suites % 2 == 0, r.skip(Int(suites)),
                  let compression = r.u8(), compression >= 1, r.skip(Int(compression)),
                  let extensions = extensionsBlock(&r) else { return .invalid("a malformed ClientHello") }
            var hello = ClientHello(groups: [], keyShares: [], offersTLS13: false, size: size)
            for (kind, data) in extensions {
                var e = Reader(data)
                switch kind {
                case 10:
                    guard let n = e.u16(), n % 2 == 0, n == e.left, let list = e.list16(n) else { return .invalid("malformed supported_groups") }
                    hello.groups = list
                case 51:
                    guard let n = e.u16(), n == e.left else { return .invalid("malformed key_share") }
                    while e.left > 0 {
                        guard let group = e.u16(), let k = e.u16(), k > 0, e.skip(Int(k)) else { return .invalid("malformed key_share") }
                        hello.keyShares.append(UInt16(group))
                    }
                case 43:
                    guard let n = e.u8(), n % 2 == 0, Int(n) == e.left, let list = e.list16(Int(n)) else { return .invalid("malformed supported_versions") }
                    hello.offersTLS13 = list.contains(0x0304)
                default: break
                }
            }
            return .done(.client(hello))
        case 2:
            guard let random = r.bytes(2 + 32).map({ Array($0.dropFirst(2)) }), let session = r.u8(), session <= 32, r.skip(Int(session)),
                  r.skip(2 + 1), let extensions = extensionsBlock(&r) else { return .invalid("a malformed ServerHello") }
            let retry = random == retryRandom
            var hello = ServerHello(group: nil, isRetry: retry, version: nil, size: size)
            for (kind, data) in extensions {
                var e = Reader(data)
                switch kind {
                case 51:
                    // A retry names only the group; a ServerHello its share: group, length, key.
                    guard let group = e.u16() else { return .invalid("malformed key_share") }
                    if !retry {
                        guard let k = e.u16(), k > 0, Int(k) == e.left else { return .invalid("malformed key_share") }
                    } else if e.left != 0 { return .invalid("malformed key_share") }
                    hello.group = UInt16(group)
                case 43:
                    guard data.count == 2, let v = e.u16() else { return .invalid("malformed supported_versions") }
                    hello.version = UInt16(v)
                default: break
                }
            }
            return .done(.server(hello))
        default:
            return .invalid("a handshake message of type \(type), not a hello")
        }
    }

    /// The extensions block that ends the hello: a 2-byte length that must reach exactly to the
    /// end, then type, length and data each.
    static func extensionsBlock(_ r: inout Reader) -> [(UInt16, [UInt8])]? {
        guard let n = r.u16(), n == r.left else { return nil }
        var out: [(UInt16, [UInt8])] = []
        while r.left > 0 {
            guard let kind = r.u16(), let k = r.u16(), let data = r.bytes(Int(k)) else { return nil }
            out.append((UInt16(kind), data))
        }
        return out
    }

    struct Reader {
        let b: [UInt8]
        var at = 0
        init(_ b: [UInt8]) { self.b = b }
        var left: Int { b.count - at }
        mutating func skip(_ n: Int) -> Bool { guard n >= 0, left >= n else { return false }; at += n; return true }
        mutating func u8() -> Int? { guard left >= 1 else { return nil }; at += 1; return Int(b[at - 1]) }
        mutating func u16() -> Int? { guard left >= 2 else { return nil }; at += 2; return Int(b[at - 2]) << 8 | Int(b[at - 1]) }
        mutating func bytes(_ n: Int) -> [UInt8]? { guard n >= 0, left >= n else { return nil }; at += n; return Array(b[(at - n)..<at]) }
        mutating func list16(_ n: Int) -> [UInt16]? {
            guard n % 2 == 0, left >= n else { return nil }
            var out: [UInt16] = []
            for _ in 0..<(n / 2) { out.append(UInt16(u16()!)) }
            return out
        }
    }

    /// One direction of one connection, read until its first hello is complete (or is not a hello):
    /// `add` the bytes as they pass, in order; once `result` is set, nothing more is kept.
    public struct Flight: Sendable {
        public private(set) var result: Parse = .needMore
        var bytes: [UInt8] = []
        public init() {}
        public var isFinished: Bool { result != .needMore }
        /// Whether any byte has passed and the hello is not complete yet.
        public var hasBytes: Bool { !bytes.isEmpty }
        /// What has passed, for `Reach`.
        public var hello: Reach.Hello {
            switch result {
            case .done: return .whole
            case .invalid: return .some
            case .needMore: return hasBytes ? .some : .none
            }
        }
        /// Returns whether the flight is finished (now or before).
        @discardableResult
        public mutating func add<S: Sequence>(_ more: S) -> Bool where S.Element == UInt8 {
            guard !isFinished else { return true }
            bytes += more
            result = TLSHello.parse(bytes)
            if isFinished { bytes = [] }
            return isFinished
        }
    }

    /// How far one connection's TLS got, by its two hellos alone, as one side saw them: what a handshake that never
    /// finished can still say (issue #572, where a device's dials timed out and neither side's log told whether the Mac
    /// had ever had a byte of them). `heard`: what came from the other end; `said`: what this side's TLS wrote. Written is
    /// not arrived: TCP takes a byte before the network does.
    public struct Reach: Equatable, Sendable {
        public enum Hello: Int, Comparable, Sendable {
            /// No byte.
            case none
            /// Bytes that are no whole hello (yet), or none at all.
            case some
            case whole
            public static func < (a: Hello, b: Hello) -> Bool { a.rawValue < b.rawValue }
        }
        public var heard: Hello
        public var said: Hello
        public init(heard: Hello = .none, said: Hello = .none) { self.heard = heard; self.said = said }
        public init(heard: Flight, said: Flight) { self.init(heard: heard.hello, said: said.hello) }
        /// Whether this got further than `other`: what came from the other end first, then what this side wrote.
        public func isFurther(than other: Reach) -> Bool { (heard, said) > (other.heard, other.said) }
    }

    /// What one connection's two hellos said, as one side saw them.
    public struct Observation: Equatable, Sendable {
        public var client: ClientHello?
        public var server: ServerHello?
        /// Why the group is not known: a direction that was not a TLS hello, or a connection that
        /// ended before both hellos passed.
        public var failure: String?
        public init(client: ClientHello? = nil, server: ServerHello? = nil, failure: String? = nil) {
            self.client = client; self.server = server; self.failure = failure
        }

        /// Both directions' flights as they stand; `ended` when the connection is over.
        public init(_ a: Flight, _ b: Flight, ended: Bool = false) {
            for f in [a, b] {
                switch f.result {
                case .done(.client(let c)): client = c
                case .done(.server(let s)): server = s
                case .invalid(let why): failure = failure ?? why
                case .needMore: break
                }
            }
            if failure == nil, ended, server == nil {
                failure = client == nil ? "the connection ended before any hello" : "the connection ended before the ServerHello"
            }
        }

        /// Ready to report: the group is known, or will never be.
        public var isSettled: Bool { failure != nil || (client != nil && server != nil) }

        /// The group the session's keys came from; nil when unknown.
        public var group: UInt16? { failure == nil ? server?.group : nil }
        public var isPostQuantum: Bool { group.map(TLSHello.isPostQuantum) ?? false }
    }

    /// The most groups a line names: a device offers five; the rest are counted.
    static let named = 8
    private static func list(_ groups: [UInt16], none: String) -> String {
        guard !groups.isEmpty else { return none }
        return groups.prefix(named).map(name).joined(separator: " ") + (groups.count > named ? " and \(groups.count - named) more" : "")
    }

    /// How many of these lines a door of the Mac's writes: each connection's, up to `most` in any `window` seconds, so that a
    /// network that opens one connection after another leaves the log to everything else. The next line written says how many
    /// went without one. Times are the caller's, on one clock.
    public struct Lines: Equatable, Sendable {
        public static let most = 20
        public static let window: Double = 60
        private var at: [Double] = []
        private var without = 0
        public init() {}

        /// `line` as it is written at `now`, nil for one that is left out.
        public mutating func take(_ line: String, now: Double) -> String? {
            at.removeAll { now - $0 >= Self.window }
            guard at.count < Self.most else { without += 1; return nil }
            at.append(now)
            defer { without = 0 }
            return line + (without == 0 ? "" : "; \(without) connection\(without == 1 ? "" : "s") before it without a line")
        }
    }

    /// The log line for `o`, after the caller's own words for the connection ("Home door: ",
    /// "remote: "). Facts only: the groups by name and number (GREASE left out, the first `named` of each), the sizes in bytes.
    public static func logLine(_ o: Observation) -> String {
        guard let s = o.server, let group = o.group else {
            if o.failure == nil, o.server != nil { return "key exchange unknown: the ServerHello has no key share" }
            return "key exchange unknown: \(o.failure ?? "no ServerHello")"
        }
        var line = "key exchange \(name(group)) (" + String(format: "0x%04X", group)
            + (isPostQuantum(group) ? ", post-quantum hybrid)" : ", classical)")
        if s.isRetry { line += " after a HelloRetryRequest" }
        if let c = o.client {
            let groups = c.groups.filter { !isGrease($0) }, shares = c.keyShares.filter { !isGrease($0) }
            line += "; offered " + list(groups, none: "no groups") + ", shares " + list(shares, none: "none")
            line += "; ClientHello \(c.size) B"
        }
        line += ", ServerHello \(s.size) B"
        return line
    }
}
