import Foundation

/// What one side knows of one connection of its own, for the line about its protection and the card a tap on that line opens
/// (docs/post-quantum-plan.md, step 2). Read as the connection begins; nothing here changes by itself.
public struct ConnectionFacts: Equatable, Sendable {
    public var exchange: KeyExchange
    /// How it runs, in the app's words: "Wi‑Fi", "Wired", "through Tailscale". Nil where nobody can say.
    public var route: String?
    /// When this connection began: a session that moves to another route begins another.
    public var since: Date?
    /// When the two paired; nil for a peer that is not paired, whose identity nothing vouches for.
    public var pairedAt: Date?

    public init(exchange: KeyExchange, route: String? = nil, since: Date? = nil, pairedAt: Date? = nil) {
        self.exchange = exchange; self.route = route; self.since = since; self.pairedAt = pairedAt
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
    /// The card: the two sides under its picture, its title, its sentences, its rows.
    public let me: String
    public let other: String
    public let title: String
    public let sentences: [String]
    public let rows: [Row]

    /// `now`, `calendar` and `locale` for the two dates alone.
    public init(_ facts: ConnectionFacts, side: KeyExchange.Side, ownSystem: Int, now: Date,
                calendar: Calendar = .current, locale: Locale = .current) {
        let exchange = facts.exchange, needs = exchange.needs(side, ownSystem: ownSystem)
        mark = exchange.quantumSafe ? .safe : .lock
        line = exchange.line(side, ownSystem: ownSystem)
        title = exchange.quantumSafe ? KeyExchange.safe : KeyExchange.classical
        switch side {
        case .mac(let device, _): me = "This Mac"; other = device
        case .device(let mac, let device): me = "This \(device)"; other = mac == "the Mac" ? "The Mac" : mac
        }
        var said = [exchange.quantumSafe ? Self.safeSentence : Self.classicalSentence]
        if let needs { said.append("Needs \(needs).") }
        sentences = said
        var rows = [Row("Key exchange", exchange.group)]
        if facts.pairedAt != nil { rows.append(Row("Identity", "From pairing")) }
        if let connected = Self.connected(facts.route, since: facts.since, now: now, calendar: calendar, locale: locale) {
            rows.append(Row("Connected", connected))
        }
        if let paired = facts.pairedAt { rows.append(Row("Paired", Self.day(paired, now: now, calendar: calendar, locale: locale))) }
        self.rows = rows
    }

    static let safeSentence = "A recording of this connection should stay closed, even to a quantum computer."
    static let classicalSentence = "Computers today can\u{2019}t open it. A recording might be opened one day, with a large enough quantum computer."

    /// "Wi‑Fi, since 10:42 AM", "Through Tailscale, just now"; another day's with its day. Said once, as the card opens: it
    /// counts nothing.
    static func connected(_ route: String?, since: Date?, now: Date, calendar: Calendar, locale: Locale) -> String? {
        var when: String?
        if let since {
            if now.timeIntervalSince(since) < 60 { when = "just now" } else {
                var time = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar)
                time.timeZone = calendar.timeZone
                let clock = since.formatted(time)
                when = "since " + (calendar.isDate(since, inSameDayAs: now) ? clock : "\(day(since, now: now, calendar: calendar, locale: locale)), \(clock)")
            }
        }
        let said = [route, when].compactMap { $0 }.joined(separator: ", ")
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
    public static let hint = "Shows what protects this connection."
    /// The card's page beside the iPhone Duo's fold, and its name for VoiceOver.
    public static let page = "This Connection"
}
