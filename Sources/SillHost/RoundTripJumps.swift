import Foundation

/// Notices a radio that leaves its channel, in what a device reports every second: its round trips are quick, but in about every
/// other two seconds one takes 60 ms and more, and the picture hitches as often and oftener, since a ping goes four times a second
/// and a frame sixty. Noah's log of 2026-12-25 to 12-30 had it for hours with the Mac on Wi-Fi, all of a session or none of it (in
/// half of the two seconds then, in 1 to 3 of 100 on every other link), and nothing in the log said when it began,
/// when it ended or what the Mac was doing (docs/steps/2026-12-30-radio-jumps.md). The size and the rhythm are those of
/// peer-to-peer Wi-Fi (docs/steps/2026-09-22-trackpad-stutter.md); what held the radio then is not known, and this does not
/// guess: it says that it happens, and what can be read of the Mac at that moment (RadioState).
///
/// One for each device, on StreamServer's network queue; a line as it begins and one as it ends. Not for a device away from
/// home, whose way has reasons of its own to jump.
///
/// Pure (Foundation only): Tests/checks/round-trip-jumps.
struct RoundTripJumps {
    /// A round trip this long is a jump, in ms.
    static let jump = 60
    /// Only beside usual ones this short: a link that is slow throughout is another matter.
    static let usual = 20
    /// Looked at two seconds at a time, the last `windows` of them.
    static let window = 2.0
    static let windows = 30
    /// It has begun once this many of them hold a jump, however few there are yet, and ended with this few left in a full
    /// minute: between the two nothing changes, so a link at the edge does not write a line after another.
    static let begins = 12, ends = 3
    /// No report for this long, and what came before says nothing of now.
    static let silence = 10.0

    enum Event: Equatable {
        /// `jumps` of the last `of` windows, the worst round trip in them, and the usual one, in ms.
        case began(jumps: Int, of: Int, worst: Int, usual: Int)
        /// After `seconds`, in which `jumps` of `windows` windows held one.
        case ended(seconds: Int, jumps: Int, windows: Int)
        /// The device left while it went on.
        case left(seconds: Int, jumps: Int, windows: Int)
    }

    private var last: [(median: Int, worst: Int)] = []
    private var open: (at: Double, medians: [Int], worst: Int)?
    private var heard = -Double.infinity
    /// While it goes on: since when, and the windows since.
    private(set) var going: (since: Double, jumps: Int, windows: Int)?

    init() {}

    /// It goes on now, by a device that still says something.
    func goesOn(now: Double) -> Bool { going != nil && now - heard <= Self.silence }

    /// The device's second: its round trips' median and worst in ms, below 0 or nil where it had none. `now`: the uptime.
    mutating func report(median: Int, worst: Int?, now: Double) -> Event? {
        guard median >= 0, let worst, worst >= 0 else { return nil }
        if now - heard > Self.silence { last = []; open = nil }
        heard = now
        guard let window = open, now - window.at >= Self.window - 0.5 else {
            open = open.map { ($0.at, $0.medians + [median], max($0.worst, worst)) } ?? (now, [median], worst)
            return nil
        }
        open = (now, [median], worst)
        return closed(median: window.medians.sorted()[window.medians.count / 2], worst: window.worst, at: window.at, now: now)
    }

    private mutating func closed(median: Int, worst: Int, at: Double, now: Double) -> Event? {
        last.append((median, worst))
        if last.count > Self.windows { last.removeFirst() }
        if let g = going { going = (g.since, g.jumps + (worst >= Self.jump ? 1 : 0), g.windows + 1) }
        let jumps = last.filter { $0.worst >= Self.jump }.count
        if let g = going {
            guard last.count == Self.windows, jumps <= Self.ends else { return nil }
            going = nil
            return .ended(seconds: Int((now - g.since).rounded()), jumps: g.jumps, windows: g.windows)
        }
        let usual = last.map(\.median).sorted()[last.count / 2]
        guard jumps >= Self.begins, usual <= Self.usual else { return nil }
        going = (at - Double(last.count - 1) * Self.window, jumps, last.count)
        return .began(jumps: jumps, of: last.count, worst: last.map(\.worst).max() ?? worst, usual: usual)
    }

    /// The device left.
    mutating func leaves(now: Double) -> Event? {
        defer { self = RoundTripJumps() }
        return going.map { .left(seconds: Int((now - $0.since).rounded()), jumps: $0.jumps, windows: $0.windows) }
    }

    // MARK: The log's lines

    /// `device`: its name for the log; `link`: this Mac's end of its connection ("Wi-Fi (en0)"); `direct`: Sill's own Direct
    /// Wireless Connection ("off", "resting", "on"); `then`: what `awdl0` had carried as it began.
    static func line(_ event: Event, device: String, link: String, direct: String, radio: RadioState, then: Int?) -> String {
        switch event {
        case .began(let jumps, let of, let worst, let usual):
            return "Round trips to \(device) jump: \(jump) ms or more in \(jumps) of the last \(of) stretches of 2 s, up to \(worst), with \(usual) the usual. "
                + "This Mac's end: \(link). Peer-to-peer Wi-Fi (awdl0): \(radio.peers). "
                + (radio.air.map { $0.words + " " } ?? "")
                + "Sill's Direct Wireless: \(direct). Sill in another account of this Mac: \(radio.otherAccount.map { $0 ? "running" : "no" } ?? "not known")."
        case .ended(let seconds, let jumps, let windows):
            return "Round trips to \(device) are steady again after \(seconds) s with a jump in \(jumps) of \(windows) stretches of 2 s. \(carried(radio, then))\(after(radio))"
        case .left(let seconds, let jumps, let windows):
            return "Round trips to \(device) still jumped as it left, after \(seconds) s with a jump in \(jumps) of \(windows) stretches of 2 s. \(carried(radio, then))\(after(radio))"
        }
    }

    /// awdl0 is up on every Mac with Wi-Fi, used or not; what went through it says how much it was used.
    private static func carried(_ radio: RadioState, _ then: Int?) -> String {
        guard let now = radio.packets, let then, now >= then else { return "What went through awdl0 meanwhile is not known." }
        return "Through awdl0 meanwhile: \(now - then) packets."
    }

    /// Whether AWDL is on as it ends: the two going off together is what tells.
    private static func after(_ radio: RadioState) -> String {
        guard let on = radio.air?.peersOn else { return "" }
        return on ? " Peer-to-peer Wi-Fi is on." : " Peer-to-peer Wi-Fi is off."
    }
}

/// What can be read of the Mac's radio and of who may hold it, without asking for anything: `RadioState.now()`
/// (RadioState+Read.swift), read as the jumps begin and end alone.
struct RadioState: Equatable {
    /// The peer-to-peer Wi-Fi interface is up; nil without one.
    var peerUp: Bool?
    /// The packets it has sent and received since the Mac started.
    var packets: Int?
    /// A Sill runs in another account of this Mac (one that was switched away from): it has a Direct Wireless setting of its own.
    var otherAccount: Bool?
    /// The channel of the Mac's Wi-Fi and whether AWDL is on (RadioWatch); nil where nobody watches it (the CLI, a test host).
    var air: RadioAir?

    /// "up, on": the interface's own flag, which is up on every Mac with Wi-Fi, and whether AWDL is on.
    var peers: String {
        guard let peerUp else { return "not there" }
        return (peerUp ? "up" : "down") + (air?.peersOn.map { $0 ? ", on" : ", off" } ?? "")
    }
}
