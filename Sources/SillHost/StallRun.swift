import Foundation

/// Connections from devices that never finish their TLS handshake, one after another, with none through since (issue
/// #314, and probably #572): something on this Mac holds them before Sill sees a byte. On the reporters' Macs it was
/// macOS's own network filter, which runs inside Sill's process and answered nothing; with the firewall on, sometimes
/// with it off. Sill's log said so a line at a time and its menu said nothing, while the iPhone said "didn't answer".
///
/// So each door keeps one run of them (Door, on the network queue). The third in a row says it: the status menu
/// (`title`, `subtitle`), a line in the log that names where they came from, and at the home door, in Sill.app, the
/// listener replaced once on its own port (the replacement Direct Wireless uses, which makes the filter meet a new
/// listener); the log then says whether a device got in after that. A device that gets in ends the run, and so do ten
/// minutes without another.
///
/// What counts (`counts`): a connection from another device on this Mac's own networks (its cable among them) or
/// peer-to-peer Wi-Fi, while no device is connected through that door. Not one from this Mac itself (its own connections
/// pass where a device's are held), not one through a VPN (a phone's path that died under its dial looks the same, and
/// nobody is at the Mac to read the menu), and not one from the internet (a scanner opens the port and says nothing, all
/// day): those are the minute's line's alone. Pure (Foundation alone), `now` passed in as seconds on one monotonic clock;
/// checked by Tests/checks/stall-run.
package struct StallRun: Equatable, Sendable {
    /// So many in a row say that something holds them: a tap on the device and its own retries make three within a minute.
    static let says = 3
    /// Without another for this long, the run is over: whoever tried has given up, and what held them may have gone.
    static let span: Double = 600
    /// The listener is replaced once a run, and never sooner than this after the last time (a device that gets in between
    /// two runs would otherwise let a tool that holds the port open replace it all day).
    static let replaceEvery: Double = 3600

    /// How many in a row, and when the last one ended.
    private(set) var count = 0
    private(set) var lastAt = -Double.infinity
    /// Where they came from, each once, in the order they first came.
    private(set) var from: [String] = []
    /// When the listener was last replaced for a run, and whether it was for this one.
    private(set) var replacedAt: Double?
    private(set) var replacedNow = false
    /// How many more stalled since it was replaced.
    private var since = 0

    package init() {}

    /// The menu says it.
    var said: Bool { count >= Self.says }

    /// What the door does about one more.
    enum Step: Equatable {
        /// Nothing yet, or it is said already.
        case nothing
        /// The run is long enough: said in the menu and in the log; `replace`: the home door replaces its listener.
        case say(replace: Bool)
        /// As many again since the listener was replaced: that did not help.
        case noHelp
    }

    /// One more connection of a device's never finished its handshake (`counts`), from `source`.
    mutating func stalled(from source: String, now: Double) -> Step {
        if isOver(now: now) { forget() }
        count += 1
        lastAt = now
        if !from.contains(source) { from.append(source) }
        if count == Self.says { return .say(replace: replacedAt.map { now - $0 >= Self.replaceEvery } ?? true) }
        guard replacedNow else { return .nothing }
        since += 1
        return since == Self.says ? .noHelp : .nothing
    }

    /// The listener was replaced for this run.
    mutating func replaced(now: Double) { replacedAt = now; replacedNow = true; since = 0 }

    /// What a device that got in ends.
    enum End: Equatable {
        /// No run, or one nobody was told of.
        case quiet
        /// The menu's line goes; the log says it, with how long ago the listener was replaced for this run, if it was.
        case over(replacedAgo: Double?)
    }

    /// Another device's handshake finished (whatever its key was good for): nothing holds them.
    mutating func gotIn(now: Double) -> End {
        defer { forget() }
        guard said, !isOver(now: now) else { return .quiet }
        return .over(replacedAgo: replacedNow ? replacedAt.map { now - $0 } : nil)
    }

    /// Ten minutes without another: the menu's line goes.
    func isOver(now: Double) -> Bool { count > 0 && now - lastAt >= Self.span }

    /// The run is over; when the listener was last replaced is remembered.
    mutating func forget() { count = 0; from = []; since = 0; replacedNow = false; lastAt = -.infinity }

    /// Whether a connection says anything about what holds a device's: one from another device on this Mac's own networks or
    /// peer-to-peer Wi-Fi. `origin`: OriginPolicy's word for it.
    static func counts(origin: String, fromThisMac: Bool) -> Bool {
        !fromThisMac && ["lan", "direct"].contains(origin)
    }

    // MARK: The log's lines (the CLI's too, only where connections stall)

    /// The third in a row: how many, from where (`from`, as DoorPolicy.names lists them), and what is done.
    static func sayLine(door: String, count: Int, from: String, replacing: Bool) -> String {
        "\(door): \(count) connections in a row never finished their TLS handshake, from \(from), and none has got in since the first. "
            + "A firewall or a network filter on this Mac may be holding them."
            + (replacing ? " Replacing the listener once, on its own port." : "")
    }

    /// As many again after the listener was replaced.
    static func noHelpLine(door: String) -> String {
        "\(door): \(says) more connections never finished after the listener was replaced, so that didn’t help."
    }

    /// A device got in.
    static func overLine(door: String, replacedAgo: Double?) -> String {
        "\(door): a device got in again" + (replacedAgo.map { ", \(Int($0.rounded())) s after the listener was replaced, so that may have helped." } ?? ".")
    }

    // MARK: The status menu's words

    /// The menu's item while a run is said (StatusText), and the line under it: one sentence, one line. `firewallOff`: the
    /// macOS firewall is known to be off (FirewallRule), so only something else can be holding them.
    package static let title = String(localized: "Devices Can’t Finish Connecting")
    package static func subtitle(firewallOff: Bool) -> String {
        firewallOff ? String(localized: "A network filter or security app on this Mac may be holding them.")
                    : String(localized: "The macOS firewall or a network filter on this Mac may be holding them.")
    }
    /// Where both are: System Settings › Network, which lists Firewall, and VPN & Filters. A click on the item opens it.
    package static let settings = "x-apple.systempreferences:com.apple.Network-Settings.extension"
}
