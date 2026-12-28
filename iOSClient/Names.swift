import Foundation
import StreamProtocol

/// This device's own name in Sill (issue #118, PR #199 by addhumal; docs/names-plan.md): on iOS 16 and later
/// `UIDevice.current.name` is "iPad" or "iPhone", so two iPads of one model looked alike on the Mac. The Name row
/// in Settings › This iPad stores it under `Sill.customDeviceName`; it goes in a pairing request, and in the hello
/// and the stats of a session pinned to a saved Mac's key, never to any other Mac. Pure (Foundation and
/// StreamProtocol): Tests/checks/names.
enum CustomDeviceName {
    static let key = "Sill.customDeviceName"

    /// The stored name as this device's own (NameRules.own): nil while none is set, or it is only "iPad".
    static func own(stored: String?) -> String? { NameRules.own(stored) }

    /// What a pairing request names this device: its own name, else iOS's (the generic word).
    static func pairingName(stored: String?, system: String) -> String {
        own(stored: stored) ?? (NameRules.clean(system).isEmpty ? "iPad" : NameRules.clean(system))
    }

    /// The name a hello or a stats report carries: on a session pinned to a saved Mac's key the own name, or ""
    /// for none (so the Mac drops a name this device no longer has); on any other session nothing, so no unpaired
    /// Mac and no open door learns it.
    static func sent(stored: String?, pinned: Bool) -> String? { pinned ? (own(stored: stored) ?? "") : nil }

    /// "iPad (iPad14,1)": the model description `device` carries, from the model word and the hardware
    /// identifier, never from a name, so a host's device word and card symbol keep working.
    static func modelDescription(word: String, identifier: String) -> String {
        identifier.isEmpty ? word : "\(word) (\(identifier))"
    }

    /// What the field stores when it is committed (Return, or leaving it; never each keystroke): the cleaned
    /// name, or nil (the key removed) for an empty one, which means the default.
    static func committed(_ draft: String) -> String? {
        let clean = NameRules.clean(draft)
        return clean.isEmpty ? nil : clean
    }

    enum Copy {
        static let rowTitle = String(localized: "Name")
        static func footnote(device: String) -> String {
            String(localized: "Macs you paired list this \(device) by this name; no other Mac gets it. A Mac can also give it a name of its own in Sill\u{2019}s Settings there.")
        }
        static func notPaired(mac: String, device: String) -> String {
            String(localized: "\(mac) isn\u{2019}t paired with this \(device), so it doesn\u{2019}t get this name.")
        }
    }
}

/// What this device calls a Mac (docs/names-plan.md, "MacTitles"): the person's own name for a saved Mac (Rename…
/// in its menu, kept on this device only under `Sill.macNicknames`, Mac ID to name), shown only where that Mac is
/// proven (a row its TXT tag resolved, its Remote row, a session pinned to its key); every other row, a row taken
/// by its name alone among them, keeps the Mac's own name. Pure: Tests/checks/names.
/// Where a Mac's window order (the bar's arrangement) is kept on this device: under its saved Mac ID when the session is
/// pinned to it, so a new name for the Mac (its own, from Sill for Mac's Settings) keeps the order; else under the name
/// its window list gives, as before names. A nickname never moves it either way.
enum WindowOrderKeys {
    static func key(macID: String?, listed: String) -> String {
        if let macID, !macID.isEmpty { return "Sill.windowOrder.id." + macID }
        return "Sill.windowOrder." + listed
    }

    /// The keys an order is read from, in order: its own, then the listed name's, where builds before kept it.
    static func reads(macID: String?, listed: String) -> [String] {
        let own = key(macID: macID, listed: listed), byName = key(macID: nil, listed: listed)
        return own == byName ? [own] : [own, byName]
    }

    /// A window list's name differs from the session's (`was`, "" before its first list): the first list loads the
    /// Mac's order; a later one is the same Mac renamed while connected, which keeps the order on screen (saved again
    /// under its key).
    static func loads(was: String, now: String) -> Bool { was.isEmpty && !now.isEmpty }
}

/// The network row a running session's Mac is listed under now, for the session's moves between the cable and Wi-Fi (and
/// off Direct): a Mac given a new name while a device streams is listed under it from then on, and its old row goes. Only
/// where to look: the move itself still checks that the same launch of Sill answers there. Pure: Tests/checks/names.
enum SessionRow {
    /// Of the network's `rows` (`macID`: the saved Mac its tag proves), the session's Mac: `pinned` to a saved Mac, the row
    /// proven to be it, under the name the session goes by (`known`) if it still is, else any; a session of any other Mac,
    /// or one whose rows prove nothing, by its name: `known` while it is listed, else the one the Mac gives itself in its
    /// window list (`said`); never a row proven to be another saved Mac. `proven`: by its tag. Nil: not listed.
    static func find(_ rows: [(name: String, macID: String?)], pinned: String?, known: String, said: String) -> (name: String, proven: Bool)? {
        if let pinned {
            let its = rows.filter { $0.macID == pinned }
            if let row = its.first(where: { $0.name == known }) ?? its.first(where: { $0.name == said }) ?? its.first { return (row.name, true) }
        }
        let open = rows.filter { $0.macID == nil }
        if open.contains(where: { $0.name == known }) { return (known, false) }
        if pinned == nil, rows.contains(where: { $0.name == known }) { return (known, false) }
        if !said.isEmpty, open.contains(where: { $0.name == said }) { return (said, false) }
        return nil
    }
}

enum MacTitles {
    static let nicknamesKey = "Sill.macNicknames"

    /// A row's title: the saved Mac's title (`saved`: its nickname, "(2)" added for a second of it) on a proven
    /// row (`macID` set), else the name the network lists, cleaned.
    static func row(listed: String, macID: String?, saved: (String) -> String?) -> String {
        if let macID, let t = saved(macID) { return t }
        let clean = NameRules.clean(listed)
        return clean.isEmpty ? listed : clean
    }

    /// A session's title: the nickname of the saved Mac its key is pinned to, else the Mac's own name from its
    /// window list (kind 2), cleaned.
    static func session(listed: String, pinnedMacID: String?, nicknames: [String: String]) -> String {
        if let id = pinnedMacID, let n = nickname(nicknames[id]) { return n }
        return NameRules.clean(listed)
    }

    /// A stored nickname, cleaned; nil for none.
    static func nickname(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let clean = NameRules.clean(raw)
        return clean.isEmpty ? nil : clean
    }

    /// The saved Macs' titles: the nickname, else the Mac's own name; the second of one title "Studio (2)", in
    /// pairing order (SavedMacs.displayNames' rule, by title).
    static func titles(_ macs: [(macID: String, name: String, pairedAt: Date)], nicknames: [String: String]) -> [String: String] {
        var out: [String: String] = [:]
        var seen: [String: Int] = [:]
        for mac in macs.sorted(by: { ($0.pairedAt, $0.macID) < ($1.pairedAt, $1.macID) }) {
            let title = nickname(nicknames[mac.macID]) ?? mac.name
            let n = (seen[title] ?? 0) + 1
            seen[title] = n
            out[mac.macID] = n == 1 ? title : "\(title) (\(n))"
        }
        return out
    }

    /// Rename… saved: an empty name removes the nickname (the Mac's own name shows again).
    static func setting(_ raw: String?, for macID: String, in nicknames: [String: String]) -> [String: String] {
        var next = nicknames
        next[macID] = nickname(raw)
        return next
    }

    /// A record retired for a newer one of the same Mac (a re-pairing with a new key) gives its nickname to that
    /// one, unless that one has its own (as groups are carried).
    static func carrying(from old: String, to new: String, in nicknames: [String: String]) -> [String: String] {
        guard old != new, let n = nicknames[old] else { return nicknames }
        var next = nicknames
        next[old] = nil
        if next[new] == nil { next[new] = n }
        return next
    }

    /// Only the saved Macs' nicknames are kept: Forget removes one with its record.
    static func pruned(_ nicknames: [String: String], saved: Set<String>) -> [String: String] {
        nicknames.filter { saved.contains($0.key) }
    }

    static func decode(_ text: String?) -> [String: String] {
        guard let data = text?.data(using: .utf8),
              let raw = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return raw.compactMapValues { nickname($0) }
    }

    static func encode(_ nicknames: [String: String]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(nicknames)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    enum Copy {
        static let rename = String(localized: "Rename\u{2026}")
        static let alertTitle = String(localized: "Rename Mac")
        static func alertMessage(own: String, device: String) -> String {
            String(localized: "Only this \(device) uses this name. Leave it empty to use \u{201C}\(own)\u{201D}.")
        }
        /// VoiceOver's label for a nicknamed row: "Studio, Mac mini".
        static func spoken(title: String, own: String) -> String { title == own ? title : "\(title), \(own)" }
    }
}
