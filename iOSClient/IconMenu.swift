import Foundation

/// The Macs in the menu iOS shows when Sill's icon is held on the Home Screen (Noah, 2026-12-25, "Suggested: yes"): which
/// ones, in which order, under which name and picture, and what a tap on one asks for. IconMenuDoor.swift gives the rows to
/// iOS and takes the tap.
///
/// A row says a Mac's name, as the connect screen does, and draws its kind. iOS keeps the rows while Sill is not running and
/// shows them to whoever holds the unlocked device, so there is nothing else in them: only the Mac's ID goes with a row,
/// unseen, and never an address, a key, an app or a window's title.
///
/// Pure; checked by Tests/checks/icon-menu.
enum IconMenu {
    /// What a row is called to iOS, and where in it the Mac's ID stands. iOS hands back rows an earlier build made: never renamed.
    static let type = "me.saffer.sill.mac", key = "mac"
    /// iOS shows four of an app's rows at most, and cuts the rest without a word.
    static let cap = 4

    struct Row: Equatable {
        var macID: String
        var name: String
        /// An SF Symbol's name: the Mac's own kind (MacIcon).
        var symbol: String
    }

    /// The saved Macs, the one used last first; one never connected to counts from its pairing. `name`: what this device calls
    /// a Mac (StreamClient.displayName).
    static func rows(_ saved: [SavedMac], name: (String) -> String) -> [Row] {
        func usedAt(_ mac: SavedMac) -> Date { mac.lastConnectedAt ?? mac.pairedAt }
        return saved.sorted { (usedAt($0), $1.macID) > (usedAt($1), $0.macID) }.prefix(cap).map { mac in
            Row(macID: mac.macID, name: QuickOpen.line(name(mac.macID)) ?? "Mac", symbol: MacIcon.symbol(mac.kind))
        }
    }

    /// The Mac of a row iOS hands back; nil for anything that is not one of these rows.
    static func macID(type: String, mac: Any?) -> String? {
        guard type == Self.type, let id = mac as? String, QuickOpen.isMacID(id) else { return nil }
        return id
    }

    /// What a tap on a Mac asks for: its Desktop, where its row on the connect screen starts too. Nil while this device streams
    /// from that very Mac: Sill comes to the front on what it showed, since the row names the Mac and nothing on it.
    static func request(_ macID: String, connected: Bool, session: String?) -> QuickOpen.Request? {
        connected && session == macID ? nil : QuickOpen.Request(macID: macID, target: .desktop)
    }
}
