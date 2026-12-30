import Foundation

/// What can be told of the Mac's one radio without asking macOS for anything: the channel its Wi-Fi network is on, and whether
/// peer-to-peer Wi-Fi (AWDL, what AirDrop, Handoff and Sidecar run on) is on beside it. While both are used the radio has to be on
/// two channels, so it leaves the network's for moments, and every round trip and frame of those moments waits
/// (docs/steps/2026-12-30-wifi-says.md). Read by RadioWatch; said in the log and, while it is so, in Settings and in a
/// Connection Test (`leaves`).
///
/// Pure (Foundation only): Tests/checks/radio-air.
struct RadioAir: Equatable, Sendable {
    /// A Wi-Fi channel: its number, its band and its width in MHz (nil: macOS gives none).
    struct Channel: Equatable, Sendable {
        enum Band: Int, Sendable { case two = 2, five = 5, six = 6 }
        var number: Int
        var band: Band
        var width: Int?

        /// The channels AWDL meets on: 6, and 44 or 149 by the country. Nothing says which of the two: the country's name needs
        /// Location Services, and a Mac that may use both (the list macOS gives) says no more.
        static let peers: [Channel] = [.init(number: 6, band: .two), .init(number: 44, band: .five), .init(number: 149, band: .five)]

        /// Whether the radio has to leave this channel while AWDL is on: true where none of AWDL's channels is in what it hears
        /// here. Nil, not known, where one is: it stays for some of the turns, and for which depends on the country. Never false,
        /// since AWDL uses channels of two bands.
        var leftForPeers: Bool? { Self.peers.contains(where: hears) ? nil : true }

        /// Whether `other` lies in what a radio on this channel hears, or may: a width that is not known counts as the widest.
        func hears(_ other: Channel) -> Bool {
            guard band == other.band else { return false }
            if number == other.number { return true }
            switch band {
            case .two: return (width ?? 40) > 20 && abs(number - other.number) <= 4
            case .five:
                // Wide channels are fixed groups of 20 MHz ones, four apart by number, counted from the start of their stretch.
                guard let from = [36, 100, 149].last(where: { $0 <= number }), other.number >= from else { return false }
                let group = max(1, (width ?? 160) / 20) * 4
                return (number - from) / group == (other.number - from) / group
            case .six: return false
            }
        }

        /// "channel 101, 6 GHz, 160 MHz wide".
        var words: String { "channel \(number), \(band == .two ? "2.4" : "\(band.rawValue)") GHz" + (width.map { ", \($0) MHz wide" } ?? "") }
    }

    /// Nil: the Wi-Fi is off or has no network.
    var channel: Channel?
    /// Nil: not known (since Sill started it has neither gone off nor sent anything).
    var peersOn: Bool?

    /// Peer-to-peer Wi-Fi is on, and the radio has to leave the network's channel for it. Never guessed: false unless both are known.
    var leaves: Bool { peersOn == true && channel?.leftForPeers == true }

    /// The second's line in the log: `wifi.ch 101  wifi.GHz 6  wifi.awdl 1`, each only where it is known (2 for 2.4 GHz).
    var counters: [String: Int] {
        var out: [String: Int] = [:]
        if let channel { out["wifi.ch"] = channel.number; out["wifi.GHz"] = channel.band.rawValue }
        if let peersOn { out["wifi.awdl"] = peersOn ? 1 : 0 }
        return out
    }

    /// For the line about round trips that jump: "This Mac's Wi-Fi: channel 101, 6 GHz, 160 MHz wide, which peer-to-peer Wi-Fi has
    /// to leave."
    var words: String {
        guard let channel else { return "This Mac's Wi-Fi: no channel." }
        return "This Mac's Wi-Fi: \(channel.words)" + (leaves ? ", which the radio leaves for peer-to-peer Wi-Fi." : ".")
    }
}

/// Whether AWDL is on, from what macOS lets every app read. The interface's own flags do not say it: awdl0 is "up", "running" and
/// "active" on every Mac with Wi-Fi, used or not. Two things do (macOS's log of 2026-12-30, 25 times on and off in seven hours):
/// - as it goes off, awdl0 gets a new address, every time and at no other moment;
/// - as it goes on, something is sent over awdl0, a second before to two seconds after: 23 of the 25; the other two lasted 3 s.
/// Nothing was sent while it was off but once, 3 s after it went off, hence `settles`. What it receives says nothing: that came
/// with AWDL off too.
///
/// So it is on when awdl0 has sent something since it last went off. A short one that sends nothing is missed, never one made up.
///
/// Pure (Foundation only): Tests/checks/radio-air.
struct PeerWiFi: Equatable, Sendable {
    /// What is sent this soon after it went off, in seconds, belongs to what was.
    static let settles = 5.0

    private(set) var on: Bool?
    /// What awdl0 had sent by the last moment it was taken for off, or when the watch began.
    private var sent: Int?
    private var wentOff = -Double.infinity

    /// `sent`: awdl0's packets sent since the Mac started; nil without one. Whether it is on already is not known.
    init(sent: Int?) { self.sent = sent }

    /// awdl0's address changed.
    mutating func off(now: Double) { on = false; sent = nil; wentOff = now }

    /// Whenever somebody wants to know, and once `settles` after it went off.
    mutating func look(sent count: Int?, now: Double) {
        guard let count else { on = nil; sent = nil; return }
        guard let before = sent else {
            if now - wentOff >= Self.settles { sent = count }
            return
        }
        // Fewer than before: the interface is another one.
        if count < before { on = nil; sent = count } else if count > before { on = true }
    }
}
