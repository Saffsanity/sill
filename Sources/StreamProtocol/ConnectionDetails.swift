import Foundation

/// What one side knows of one connection of its own, for the line about its protection and the card a tap on that line opens
/// (docs/post-quantum-plan.md, steps 2 and 3). Read as the connection begins, the standing once more as its proof comes or the
/// wait for one ends; nothing here changes by itself.
public struct ConnectionFacts: Equatable, Sendable {
    /// Where a connection stands with the other side's post-quantum identity (QuantumIdentity).
    public enum Standing: Equatable, Sendable {
        /// The other side says nothing of having one: an older Sill, or a system without ML-DSA.
        case none
        /// It says it proves one, and has not on this connection: for a moment at each one's beginning.
        case waiting
        case proved
        /// It has shown one before and not this time, the wait for it over (an older Sill put back, a key that could not be
        /// read, or somebody who took the field out): shown and logged, never refused (the plan's step 6 is that).
        case missing
    }

    /// Nil where the hellos were not read: nothing is said of them.
    public var exchange: KeyExchange?
    public var standing: Standing
    /// How it runs, in the app's words: "Wi‑Fi", "Wired", "through Tailscale". Nil where nobody can say.
    public var route: String?
    /// When this connection began: a session that moves to another route begins another.
    public var since: Date?
    /// When the two paired; nil for a peer that is not paired, whose identity nothing vouches for.
    public var pairedAt: Date?

    public init(exchange: KeyExchange?, standing: Standing = .none, route: String? = nil, since: Date? = nil, pairedAt: Date? = nil) {
        self.exchange = exchange; self.standing = standing; self.route = route; self.since = since; self.pairedAt = pairedAt
    }
}

/// The line and the card in words (Noah's choice of 2026-12-25 on the mockup: the line plain, the card with the lattice).
/// Sill for Mac's Settings › Devices and the device's Settings draw the same ones (Sources/SillMenuBar/ConnectionCard.swift).
///
/// Pure: Foundation, KeyExchange and TLSHello, checked in Tests/checks/tls-hello.
public struct ConnectionDetails: Equatable, Sendable {
    /// What the symbol before the line, the mark in Stats for Nerds and the card's picture say. Never more than the line does.
    public enum Mark: Equatable, Sendable {
        /// Encrypted, not quantum-safe: a plain lock.
        case lock
        /// The connection is quantum-safe.
        case safe
        /// It is, and the other side proved an identity that is.
        case both
    }

    public struct Row: Equatable, Sendable, Identifiable {
        public var name: String
        public var value: String
        public var id: String { name }
        public init(_ name: String, _ value: String) { self.name = name; self.value = value }
    }

    public let mark: Mark
    /// The line, whole.
    public let line: String
    /// One more under it: a newer key the other side has shown before and not this time.
    public let more: String?
    /// Both, for VoiceOver.
    public var spoken: String { more.map { String(localized: "\(line). \($0)") } ?? line }
    /// The card: the two sides under its picture, its title, its sentences, its rows.
    public let me: String
    public let other: String
    public let title: String
    public let sentences: [String]
    public let rows: [Row]

    /// Nil where there is nothing to say: hellos that were not read, and no key missing. `now`, `calendar` and `locale` for the
    /// two dates alone.
    public init?(_ facts: ConnectionFacts, side: KeyExchange.Side, ownSystem: Int, now: Date,
                calendar: Calendar = .current, locale: Locale = .current) {
        let peer: String        // inside a sentence; `other` begins one
        switch side {
        case .mac(let device, _): me = String(localized: "This Mac"); other = device; peer = device
        case .device(let mac, let device): me = String(localized: "This \(device)"); other = mac == String(localized: "the Mac") ? String(localized: "The Mac") : mac; peer = mac
        }
        let standing = facts.standing, missing = standing == .missing ? String(localized: "\(other) didn\u{2019}t show its newer key this time") : nil
        var said: [String] = []
        if let exchange = facts.exchange {
            let safe = exchange.quantumSafe
            mark = !safe ? .lock : standing == .proved ? .both : .safe
            line = mark == .both ? Self.safeBoth : exchange.line(side, ownSystem: ownSystem)
            title = mark == .both ? Self.safeBoth : safe ? KeyExchange.safe : KeyExchange.classical
            more = missing
            said.append(safe ? Self.safeSentence : Self.classicalSentence)
        } else {
            guard let missing else { return nil }
            (mark, line, title, more) = (.lock, missing, String(localized: "Encrypted connection"), nil)
        }
        // The other side's identity: a paired one's alone, and beside a classical connection only a key that is missing.
        switch standing {
        case .proved where mark == .both: said.append(String(localized: "\(other) proved who it is with a key made for that too."))
        case .waiting where mark == .safe: said.append(String(localized: "\(other) hasn\u{2019}t proved its newer key on this connection yet."))
        case .none where mark == .safe && facts.pairedAt != nil: said.append(String(localized: "The Sill on \(peer) has no newer key of its own yet."))
        case .missing: said.append(String(localized: "\(other) showed the key from pairing, but not its newer one. An older Sill on it can be the reason."))
        default: break
        }
        if let needs = facts.exchange?.needs(side, ownSystem: ownSystem) { said.append(String(localized: "Needs \(needs).")) }
        sentences = said
        var rows: [Row] = []
        let identity = String(localized: "Identity")
        if let exchange = facts.exchange { rows.append(Row(String(localized: "Key exchange"), exchange.group)) }
        switch standing {
        case .proved: rows.append(Row(identity, String(localized: "ML-DSA-65, proved")))
        case .waiting: rows.append(Row(identity, String(localized: "Not proved yet")))
        case .missing: rows.append(Row(identity, String(localized: "Newer key not shown")))
        case .none: if facts.pairedAt != nil { rows.append(Row(identity, String(localized: "From pairing"))) }
        }
        if let connected = Self.connected(facts.route, since: facts.since, now: now, calendar: calendar, locale: locale) {
            rows.append(Row(String(localized: "Connected"), connected))
        }
        if let paired = facts.pairedAt { rows.append(Row(String(localized: "Paired"), Self.day(paired, now: now, calendar: calendar, locale: locale))) }
        self.rows = rows
    }

    public static let safeBoth = String(localized: "Quantum-safe connection and identity")
    static let safeSentence = String(localized: "A recording of this connection should stay closed, even to a quantum computer.")
    static let classicalSentence = String(localized: "Computers today can\u{2019}t open it. A recording might be opened one day, with a large enough quantum computer.")

    /// "Wi‑Fi, since 10:42 AM", "Through Tailscale, just now"; another day's with its day. Said once, as the card opens: it
    /// counts nothing.
    static func connected(_ route: String?, since: Date?, now: Date, calendar: Calendar, locale: Locale) -> String? {
        var when: String?
        if let since {
            if now.timeIntervalSince(since) < 60 { when = String(localized: "just now") } else {
                var time = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar)
                time.timeZone = calendar.timeZone
                let clock = since.formatted(time)
                let from = calendar.isDate(since, inSameDayAs: now) ? clock : String(localized: "\(day(since, now: now, calendar: calendar, locale: locale)), \(clock)")
                when = String(localized: "since \(from)")
            }
        }
        let said: String
        switch (route, when) {
        case let (route?, when?): said = String(localized: "\(route), \(when)")
        default: said = route ?? when ?? ""
        }
        return said.isEmpty ? nil : said.prefix(1).uppercased() + said.dropFirst()
    }

    /// "Dec 3", and with its year when that is not this one.
    static func day(_ date: Date, now: Date, calendar: Calendar, locale: Locale) -> String {
        var style = Date.FormatStyle(locale: locale, calendar: calendar).month(.abbreviated).day()
        style.timeZone = calendar.timeZone
        let thisYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        return date.formatted(thisYear ? style : style.year())
    }

    /// VoiceOver's hint on the line.
    public static let hint = String(localized: "Shows what protects this connection.")
    /// The card's page beside the iPhone Duo's fold, and its name for VoiceOver.
    public static let page = String(localized: "This Connection")
}
