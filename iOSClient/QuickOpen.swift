import Foundation

/// Sill's widgets and its Control Center control (the SillWidgets extension) and the app that opens what they
/// name: the one link they make, `sill://connect?mac=<Mac ID>&open=<choice>` (pull request #431's connection link
/// with an optional `open`), and the list of saved Macs the app shares with them.
///
/// What the extension may know is only this file's `Mac`: a Mac's ID and its name as the connect screen shows it.
/// The list lives in the App Group's defaults (`appGroup`), never in the Keychain, and the extension has no
/// Keychain group of the app's: this device's pairing key (DeviceIdentity), the Macs' pins, addresses and
/// recognition keys stay in the app's own Keychain group and defaults, out of the extension's reach. Checked by
/// Tests/checks/quick-open, which also holds the entitlements to that.
///
/// Pure Foundation: compiled into the app and into the extension.
enum QuickOpen {
    /// The App Group the app and the extension share: the list below and nothing else.
    static let appGroup = "group.me.saffer.sill"
    /// The list's key in the App Group's defaults: JSON, `[Mac]`.
    static let macsKey = "Sill.widgetMacs"
    /// At most this many (SavedMacs.cap).
    static let cap = 16
    /// A name longer than this is cut: a widget shows a line or two of it.
    static let nameLimit = 64

    /// What a widget opens on its Mac, chosen when the widget is edited.
    enum Choice: String, CaseIterable, Codable {
        /// The Mac's Desktop, as Sill opens a Mac now: the link without `open`.
        case desktop
        /// The Desktop stepped to the Mac's Virtual Desktop, when the Mac offers one (else the Desktop).
        case virtualDesktop = "virtual"
        /// The window this device watched last on that Mac, when the Mac still has it (else the Desktop).
        case lastWindow = "last"

        /// The value of a link's `open`: none, or one this build does not know, is the Desktop.
        static func from(_ value: String?) -> Choice {
            value.flatMap { Choice(rawValue: $0.lowercased()) } ?? .desktop
        }

        /// The words the widget and its editor show.
        var title: String {
            switch self {
            case .desktop: return "Desktop"
            case .virtualDesktop: return "Virtual Desktop"
            case .lastWindow: return "Last Window"
            }
        }
    }

    /// A saved Mac as the extension sees it: its ID and its name, nothing else.
    struct Mac: Codable, Hashable, Identifiable {
        var id: String
        var name: String
    }

    /// Sill itself, no Mac: what a widget with no Mac opens.
    static let appURL = URL(string: "sill://")!

    /// The link that opens `macID` and then `open`; nil for anything that is not a Mac ID.
    static func url(macID: String, open: Choice) -> URL? {
        guard isMacID(macID) else { return nil }
        let base = "sill://connect?mac=\(macID)"
        return URL(string: open == .desktop ? base : base + "&open=\(open.rawValue)")
    }

    /// 16 characters of the Crockford alphabet, upper case: MacID.isWellFormed's shape, here without
    /// StreamProtocol, which the extension does not take.
    static func isMacID(_ text: String) -> Bool {
        text.count == 16 && text.allSatisfy { macIDAlphabet.contains($0) }
    }
    private static let macIDAlphabet = Set("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

    /// The shared list from the saved Macs' IDs and display names, in the connect screen's order of
    /// pairing: only well-formed IDs, once each, names trimmed and cut, at most `cap`.
    static func shelf(_ macs: [(id: String, name: String)]) -> [Mac] {
        var seen = Set<String>()
        var out: [Mac] = []
        for mac in macs where isMacID(mac.id) && !seen.contains(mac.id) && out.count < cap {
            seen.insert(mac.id)
            out.append(Mac(id: mac.id, name: cleanName(mac.name)))
        }
        return out
    }

    static func cleanName(_ name: String) -> String {
        let flat = name.components(separatedBy: .controlCharacters).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let cut = flat.count > nameLimit ? String(flat.prefix(nameLimit)) : flat
        return cut.isEmpty ? "Mac" : cut
    }

    static func encode(_ list: [Mac]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(list)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    }

    /// The list as the extension reads it: anything unreadable is no Macs, and a record that is not a
    /// Mac ID is dropped (`shelf` again, so the extension never trusts more than the app wrote).
    static func decode(_ text: String?) -> [Mac] {
        guard let data = text?.data(using: .utf8),
              let list = try? JSONDecoder().decode([Mac].self, from: data) else { return [] }
        return shelf(list.map { (id: $0.id, name: $0.name) })
    }
}
