import Foundation

/// The menu bar icon's drawings (issue #495; Noah, 2026-12-15: "The Mac's menu bar icon matching the icon you picked
/// on your device"): one for each app icon Sill for iPhone and iPad offers in its Settings, by the same names. A raw
/// value is what a device says on the wire (`Hello.appIcon`, `ClientStats.appIcon`: AppIconChoice's own raw value) and
/// what the defaults keep, so neither ever changes; a title is the device's word for that icon. StatusGlyph draws them.
/// Tests/checks/menu-bar-icon holds the two lists to each other: an icon added to the picker needs its drawing here.
///
/// Which one shows: the app icon of the paired iPhone or iPad that connected last (or changed its icon since) while
/// "Match the menu bar icon to your iPhone or iPad" is on, its default; the one chosen in Settings › General while it is
/// off (`shown`). HostSettings keeps both, and what each paired device said (DeviceIcons).
///
/// Pure: Foundation only, checked in Tests/checks/menu-bar-icon.
enum MenuBarIcon: String, CaseIterable, Identifiable {
    case original
    case community
    case community2
    case windowsill
    case ipadDesktop
    case laptopFold
    case glassPhone
    case retroBlue
    case retroSunshine
    case houseplant
    case pointAndTouch

    var id: String { rawValue }

    /// What shows before any device has said its icon, for one this Sill has no drawing of, and before a choice here.
    static let standard = MenuBarIcon.original

    /// The drawing for the name a device said: a name this Sill does not know (an icon a later Sill added) draws the
    /// original, as iOS shows the original for an icon its build lacks.
    init(name: String) { self = MenuBarIcon(rawValue: name) ?? Self.standard }

    /// The device's word for the icon (AppIconChoice.title).
    var title: String {
        switch self {
        case .original: return String(localized: "Original")
        case .community: return String(localized: "Lifted")
        case .community2: return String(localized: "Mac in Hand")
        case .windowsill: return String(localized: "Windowsill")
        case .ipadDesktop: return String(localized: "iPad Desktop")
        case .laptopFold: return String(localized: "Laptop Fold")
        case .glassPhone: return String(localized: "Glass Phone")
        case .retroBlue: return String(localized: "Sill Blue")
        case .retroSunshine: return String(localized: "Sunshine")
        case .houseplant: return String(localized: "Houseplant")
        case .pointAndTouch: return String(localized: "Point and Touch")
        }
    }

    /// The drawing the menu bar shows: the last device's while it follows, else the one chosen here (the original
    /// before any choice).
    static func shown(follows: Bool, chosen: MenuBarIcon?, devices: DeviceIcons) -> MenuBarIcon {
        guard follows else { return chosen ?? standard }
        return devices.latest.map { MenuBarIcon(name: $0.icon) } ?? standard
    }

    /// Settings' words.
    enum Copy {
        static let follows = String(localized: "Match the menu bar icon to your iPhone or iPad")
        static let now = String(localized: "Showing now")
        static let choose = String(localized: "Menu bar icon")

        /// Beside "Showing now": "Sunshine, from iPhone (iPhone16,1)", or the title alone when nothing says whose.
        static func showing(_ icon: MenuBarIcon, from device: String?) -> String {
            device.map { String(localized: "\(icon.title), from \($0)") } ?? icon.title
        }

        /// Under the switch. `said`: the name the last device said, nil when none has yet.
        static func footnote(follows: Bool, said: String?) -> String {
            guard follows else { return String(localized: "The icon Sill shows in this Mac’s menu bar.") }
            let rule = String(localized: "The menu bar shows the app icon you chose in Sill on your iPhone or iPad. With more than one, the one that connected last decides.")
            guard let said else { return rule + sentenceGap + String(localized: "It changes the next time one connects.") }
            guard MenuBarIcon(rawValue: said) != nil else {
                return rule + sentenceGap + String(localized: "This version of Sill has no drawing of the icon chosen there, so it shows \(MenuBarIcon.standard.title). An update may bring it.")
            }
            return rule
        }

        /// The log's line for a change of the drawing. `said` as in `footnote`; `device`: whose it is, nil before the
        /// paired devices are read (a launch).
        static func line(_ icon: MenuBarIcon, follows: Bool, said: String?, from device: String?) -> String {
            guard follows else { return "Menu bar icon: \(icon.title), chosen on this Mac." }
            guard let said else { return "Menu bar icon: \(icon.title), until a paired device says its own." }
            let whose = device ?? "the device that connected last"
            guard MenuBarIcon(rawValue: said) != nil else {
                return "Menu bar icon: \(icon.title): no drawing here of \(said), the icon on \(whose)."
            }
            return "Menu bar icon: \(icon.title), as on \(whose)."
        }
    }
}

/// The app icon each paired iPhone or iPad last said it shows, the one that said so last at the end: by the first
/// characters of its key, as the "last connected" records are (HostSettings.rememberRemoteDevice). For the drawing in
/// the menu bar only; trust never rests on it. The names are kept as they came (AppIconName.clean), so an icon this Sill
/// has no drawing of shows once an update brings it, with no word from the device.
struct DeviceIcons: Equatable {
    struct Entry: Equatable {
        /// "5KD2Q7": the first characters of the device's key.
        var key: String
        /// The device's name for its icon: "retroSunshine".
        var icon: String
    }

    private(set) var entries: [Entry] = []

    /// The most kept: far more than anyone pairs, so a damaged list never grows.
    static let most = 32

    /// The device whose icon the menu bar follows.
    var latest: Entry? { entries.last }

    /// The device of `key` connected and showed `icon`, or changed to it: it is the last one now. `paired`: the keys on
    /// the trust list; any other's record goes. False when nothing changed, so a device that reconnects every few
    /// seconds writes nothing.
    @discardableResult
    mutating func heard(_ icon: String, from key: String, paired: Set<String>) -> Bool {
        let before = entries
        entries.removeAll { $0.key == key || !paired.contains($0.key) }
        entries.append(Entry(key: key, icon: icon))
        if entries.count > Self.most { entries.removeFirst(entries.count - Self.most) }
        return entries != before
    }

    /// The device of `key` was removed: the one before it decides again. False when it had said nothing.
    @discardableResult
    mutating func forget(_ key: String) -> Bool {
        let before = entries.count
        entries.removeAll { $0.key == key }
        return entries.count != before
    }

    init() {}

    /// As the defaults keep it, the last one at the end: "5KD2Q7 retroSunshine". Anything else in the list is dropped.
    init(saved: [String]) {
        for line in saved.suffix(Self.most) {
            let parts = line.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { continue }
            entries.removeAll { $0.key == parts[0] }
            entries.append(Entry(key: parts[0], icon: parts[1]))
        }
    }

    var saved: [String] { entries.map { "\($0.key) \($0.icon)" } }
}

/// Between two sentences joined into one footnote: a space in English, none in Chinese and Japanese.
private var sentenceGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
