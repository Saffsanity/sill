import Foundation

/// Whether a connection's keys came from a post-quantum key exchange, and what a person is told of it
/// (docs/post-quantum-plan.md, step 2). It is measured, never guessed: it is made only from the two TLS hellos
/// that really passed on that connection (`TLSHello.Observation`, read by TLSGroupObserver on each side of it by
/// itself), so nothing is asked of the other side and nothing is on the wire for it. Where the hellos were not
/// read there is no KeyExchange, and nothing is shown.
///
/// The words are the plan's (its section 3, step 2), one line on each side: Sill for Mac's Settings › Devices, under a
/// device that is connected now, and the header of the device's Settings panel. A status line, not a choice: no switch.
///
/// Pure: Foundation and TLSHello, checked in Tests/checks/tls-hello.
public struct KeyExchange: Equatable, Sendable {
    /// The keys came from a hybrid of a classical and a post-quantum exchange (X25519MLKEM768 today): a recording of
    /// the session stays closed to a quantum computer.
    public let quantumSafe: Bool
    /// The device's hello offered such a group at all. When it did and the session is classical, the Mac did not take it.
    public let deviceOffered: Bool
    /// The group by name, "X25519MLKEM768" or "X25519": Stats for Nerds' row.
    public let group: String

    /// Nil when the group is not known (a hello that was not read whole, a connection that is not TLS).
    public init?(_ o: TLSHello.Observation) {
        guard let g = o.group, let client = o.client else { return nil }
        quantumSafe = TLSHello.isPostQuantum(g)
        deviceOffered = client.groups.contains(where: TLSHello.isPostQuantum)
        group = TLSHello.name(g)
    }

    /// One made up, for the previews of Sill for Mac and the device's harness (`offered`: by the device).
    public static func sample(offered: Bool, chosen: Bool) -> KeyExchange {
        let groups = offered ? [TLSHello.x25519MLKEM768, TLSHello.x25519] : [TLSHello.x25519]
        return KeyExchange(TLSHello.Observation(
            client: .init(groups: groups, keyShares: groups, offersTLS13: true, size: 0),
            server: .init(group: chosen ? TLSHello.x25519MLKEM768 : TLSHello.x25519, isRetry: false, version: 0x0304, size: 0)))!
    }

    /// The first system whose TLS has the hybrid group, on both sides: macOS 26 and iOS 26.
    public static let firstSystem = 26

    /// Which side says it.
    public enum Side: Equatable, Sendable {
        /// Sill for Mac about a connected device, by the name the Mac shows for it; `kind` "iPad" for an iPad, whose system
        /// has a name of its own, else "iPhone".
        case mac(device: String, kind: String)
        /// The device about its Mac; `device` is the word for itself, "iPhone" or "iPad".
        case device(mac: String, device: String)
    }

    /// What a classical connection needs to be quantum-safe: the side whose hello lacked the group, by what the hellos
    /// said. `ownSystem` is this side's own major version, so a side that is new enough is never told that it is not
    /// (its TLS left the group out for a reason of its own): nil then, and for a connection that needs nothing.
    public func needs(_ side: Side, ownSystem: Int) -> String? {
        guard !quantumSafe else { return nil }
        let ownOld = ownSystem < Self.firstSystem
        var needs: [String] = []
        switch side {
        case .mac(let device, let kind):
            if !deviceOffered { needs.append(Self.later(Self.system(kind), on: device)) }
            if ownOld { needs.append(String(localized: "macOS \(String(Self.firstSystem)) or later on this Mac")) }
        case .device(let mac, let device):
            if !deviceOffered, ownOld { needs.append(String(localized: "\(Self.system(device)) \(String(Self.firstSystem)) or later on this \(device)")) }
            if deviceOffered { needs.append(Self.later("macOS", on: mac)) }
        }
        return needs.dropFirst().reduce(needs.first) { all, one in all.map { String(localized: "\($0) and \(one)") } }
    }

    private static func later(_ system: String, on name: String) -> String { String(localized: "\(system) \(String(firstSystem)) or later on \(name)") }

    /// The line, with what the connection needs where it is not quantum-safe.
    public func line(_ side: Side, ownSystem: Int) -> String {
        guard !quantumSafe else { return Self.safe }
        return needs(side, ownSystem: ownSystem).map { String(localized: "Encrypted, not quantum-safe: needs \($0)") } ?? Self.classical
    }

    /// An iPad's system goes by its own name.
    private static func system(_ kind: String) -> String { kind == "iPad" ? "iPadOS" : "iOS" }
    /// "iPad" or "iPhone", from the model a device says ("iPad14,1", "iPad (iPad14,1)"), else from its name.
    public static func kind(model: String?, name: String) -> String { (model ?? name).contains("iPad") ? "iPad" : "iPhone" }

    public static let safe = String(localized: "Quantum-safe connection")
    public static let classical = String(localized: "Encrypted, not quantum-safe")

    /// Stats for Nerds' row, in the panel's Network section: the group by name, and what it is. English, as every figure there.
    public var statsLine: String { "Key exchange \(group) \u{00B7} \(quantumSafe ? "quantum-safe" : "not quantum-safe")" }

    /// This side's own major system version, for `line`.
    public static var thisSystem: Int { ProcessInfo.processInfo.operatingSystemVersion.majorVersion }
}
