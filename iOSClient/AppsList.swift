import Foundation
import StreamProtocol

// The Apps list's sections, its sort and this device's favorites (Noah, 2026-12-23: "add the ability to show favorites below
// Open Now but before All apps in the Apps button list, and also the ability to sort it different ways after opening it …
// and using the filter last selected for the next use"; docs/steps/2026-12-23-apps-favorites.md).
//
// Pure, checked in Tests/checks/apps-list; the list itself is AppDrawer (StreamScreen), the button AppsSortButton.

/// How All apps is sorted. Open now keeps the thumbnails' order and Favorites the person's own.
enum AppSort: String, CaseIterable {
    case aToZ, zToA, lastUsed, lastUpdated

    /// This device's, for every Mac: the one chosen last, which the list opens with. Never sent.
    static let key = "Sill.appsSort"
    static let standard = AppSort.aToZ

    static func stored(_ raw: String?) -> AppSort { raw.flatMap(AppSort.init(rawValue:)) ?? standard }

    var title: String {
        switch self {
        case .aToZ: return String(localized: "A to Z")
        case .zToA: return String(localized: "Z to A")
        case .lastUsed: return String(localized: "Last Used")
        case .lastUpdated: return String(localized: "Last Updated")
        }
    }

    /// The date it needs of the Mac (kind 63), nil for the two by name.
    var dates: String? {
        switch self {
        case .aToZ, .zToA: return nil
        case .lastUsed: return AppDates.used
        case .lastUpdated: return AppDates.updated
        }
    }

    /// The one the list shows: a Mac that knows no dates (Sill before this) shows A to Z, and the choice stays for the others.
    func shown(macHasDates: Bool) -> AppSort { dates == nil || macHasDates ? self : Self.standard }

    /// The date to ask the Mac for now, if any: only while the list is open (`searches`: and shows All apps) and sorted by it.
    /// So a Mac never looks through its apps for a list nobody has open, or one sorted by name.
    static func asks(open: Bool, showsAll: Bool, sort: AppSort, macHasDates: Bool) -> String? {
        open && showsAll && macHasDates ? sort.dates : nil
    }
}

enum AppsList {
    enum Copy {
        static let open = String(localized: "Open now", comment: "A heading: the apps that are open on the Mac at the moment, not a command")
        static let favorites = String(localized: "Favorites"), all = String(localized: "All apps")
        static let button = String(localized: "Sort and Favorites")
        static let sortTitle = String(localized: "Sort All Apps By")
        static let show = String(localized: "Show Favorites"), edit = String(localized: "Edit Favorites"), done = String(localized: "Done")
        static let add = String(localized: "Add to Favorites"), remove = String(localized: "Remove from Favorites")
        static let up = String(localized: "Move Up"), down = String(localized: "Move Down")
        /// Under a sort the Mac is too old for.
        static func update(mac: String) -> String { String(localized: "Update Sill on \(mac)") }
        /// VoiceOver's, for an open app that is a favorite.
        static let mark = String(localized: "Favorite")
    }

    struct Sections: Equatable {
        var favorites: [AppInfo]
        var all: [AppInfo]
    }

    /// The two sections under Open now, before a search narrows them. Each app is in the list once: one with a window is in
    /// Open now (`open`) alone, a favorite in Favorites, in the person's order, and the rest in All apps. A favorite the Mac
    /// does not list (its disk is away) is not shown, and is kept. `showsFavorites` off: favorites are in All apps.
    static func sections(apps: [AppInfo], open: Set<String>, favorites: [String], showsFavorites: Bool,
                         sort: AppSort, dates: AppDates?) -> Sections {
        let closed = apps.filter { !open.contains($0.bundleID) }.filter { !SillItself.isIt($0.bundleID) }     // an older Mac lists itself
        let byID = Dictionary(closed.map { ($0.bundleID, $0) }, uniquingKeysWith: { first, _ in first })
        let chosen = showsFavorites ? favorites.compactMap { byID[$0] } : []
        let taken = Set(chosen.map(\.bundleID))
        return Sections(favorites: chosen, all: sorted(closed.filter { !taken.contains($0.bundleID) }, by: sort, dates: dates))
    }

    /// `sections` for the list on screen, which asks for them at every draw: at each letter typed in its search field, and at each
    /// piece of news from the Mac while it is open. Sorted again only when something they come of changed. Main thread.
    final class Kept {
        private struct Of: Equatable {
            var apps: [AppInfo], open: Set<String>, favorites: [String], showsFavorites: Bool, sort: AppSort, dates: AppDates?
        }
        private var of: Of?
        private var made = Sections(favorites: [], all: [])
        /// How often it sorted.
        private(set) var sorts = 0

        func sections(apps: [AppInfo], open: Set<String>, favorites: [String], showsFavorites: Bool, sort: AppSort, dates: AppDates?) -> Sections {
            let now = Of(apps: apps, open: open, favorites: favorites, showsFavorites: showsFavorites, sort: sort, dates: dates)
            if now != of {
                of = now
                sorts += 1
                made = AppsList.sections(apps: apps, open: open, favorites: favorites, showsFavorites: showsFavorites, sort: sort, dates: dates)
            }
            return made
        }
    }

    /// By date: the newest first, one day's by name, and an app without a date last, A to Z. By Last Updated the apps that
    /// are part of macOS come after the others: an update of macOS dates all of them anew at once.
    static func sorted(_ apps: [AppInfo], by sort: AppSort, dates: AppDates?) -> [AppInfo] {
        let byName = apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        guard let of = sort.dates else { return sort == .zToA ? Array(byName.reversed()) : byName }
        guard let dates, dates.of == of else { return byName }
        let system = Set(dates.system ?? [])
        func rank(_ app: AppInfo) -> Int {
            dates.dates[app.bundleID] == nil ? 2 : system.contains(app.bundleID) ? 1 : 0
        }
        return byName.enumerated().sorted { a, b in
            let ra = rank(a.element), rb = rank(b.element)
            if ra != rb { return ra < rb }
            let da = dates.dates[a.element.bundleID] ?? 0, db = dates.dates[b.element.bundleID] ?? 0
            return da != db ? da > db : a.offset < b.offset
        }.map(\.element)
    }

    /// The words at the right of an app sorted by date. In English, as the rest of Sill; a time still to come (the two
    /// clocks differ) reads as now.
    static func when(_ seconds: Double?, sort: AppSort, now: Date, calendar: Calendar = .current) -> String? {
        guard let seconds, sort.dates != nil else { return nil }
        let date = min(Date(timeIntervalSince1970: seconds), now), ago = now.timeIntervalSince(date)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        if days == 0 {
            if sort == .lastUpdated { return String(localized: "Today") }
            if ago < 60 { return String(localized: "Now") }
            return ago < 3600 ? String(localized: "\(Int(ago / 60)) min. ago") : String(localized: "\(Int(ago / 3600)) hr. ago")
        }
        if days == 1 { return "Yesterday" }
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        return words(days < 7 ? "EEEE" : sameYear ? "MMM d" : "MMM d, yyyy", calendar).string(from: date)
    }

    /// The formatter of those words, made once: a row asks at every draw, and making one takes longer than all it writes in a list.
    private static func words(_ format: String, _ calendar: Calendar) -> DateFormatter {
        if let made = formatters[format], made.calendar == calendar { return made.words }
        let words = DateFormatter()
        words.locale = Locale(identifier: "en_US")
        words.calendar = calendar
        words.timeZone = calendar.timeZone
        words.dateFormat = format
        formatters[format] = (calendar, words)
        formattersMade += 1
        return words
    }
    private static var formatters: [String: (calendar: Calendar, words: DateFormatter)] = [:]
    private(set) static var formattersMade = 0

    /// What the sort's button's menu holds, in its order.
    struct Item: Equatable {
        enum Does: Equatable { case sort(AppSort), show, edit }
        var does: Does
        var title: String
        var note: String? = nil
        var symbol: String? = nil
        var on = false
        var enabled = true
    }

    /// The four sorts, then Show Favorites, and Edit Favorites while they show.
    static func menu(sort: AppSort, showsFavorites: Bool, macHasDates: Bool, mac: String) -> (sorts: [Item], favorites: [Item]) {
        let shown = sort.shown(macHasDates: macHasDates)
        let sorts = AppSort.allCases.map { s -> Item in
            let can = s.dates == nil || macHasDates
            return Item(does: .sort(s), title: s.title, note: can ? nil : Copy.update(mac: mac), on: s == shown, enabled: can)
        }
        let show = Item(does: .show, title: Copy.show, on: showsFavorites)
        return (sorts, showsFavorites ? [show, Item(does: .edit, title: Copy.edit, symbol: "star")] : [show])
    }
}

/// This device's favorite apps, for each Mac its own list, in the order the person gave them. Never sent: the Mac knows
/// nothing of them, so they work with every Sill for Mac.
enum FavoriteApps {
    static let key = "Sill.favoriteApps"
    /// Show Favorites, in the sort's menu: on unless turned off, this device's own.
    static let showKey = "Sill.showFavorites"
    static let showDefaultOn = true

    /// Whose list: a saved Mac's by its identity, whatever its name becomes; one not paired by its name.
    static func mac(id: String?, name: String) -> String { id.map { "id:" + $0 } ?? "name:" + name }

    static func decode(_ stored: Any?) -> [String: [String]] { stored as? [String: [String]] ?? [:] }

    /// The favorites of the Mac now connected. One that was paired since keeps the list it had by its name.
    static func list(_ all: [String: [String]], id: String?, name: String) -> [String] {
        all[mac(id: id, name: name)] ?? (id == nil ? nil : all[mac(id: nil, name: name)]) ?? []
    }

    static func setting(_ list: [String], in all: [String: [String]], id: String?, name: String) -> [String: [String]] {
        var next = all
        next[mac(id: id, name: name)] = list
        return next
    }

    /// A Mac forgotten, or saved anew under another identity (paired again after its key changed): its list goes, or goes along.
    static func moving(from old: String, to new: String?, in all: [String: [String]]) -> [String: [String]] {
        var next = all
        guard let list = next.removeValue(forKey: mac(id: old, name: "")) else { return all }
        if let new, next[mac(id: new, name: "")] == nil { next[mac(id: new, name: "")] = list }
        return next
    }

    /// `app` in or out. A new one goes to the end; one taken out while editing and put back (`before`: the list as Edit
    /// Favorites found it) goes back to its place.
    static func toggled(_ app: String, in list: [String], before: [String]? = nil) -> [String] {
        if list.contains(app) { return list.filter { $0 != app } }
        guard let before, let was = before.firstIndex(of: app) else { return list + [app] }
        var next = list
        let after = before[..<was].last { list.contains($0) }.flatMap { list.firstIndex(of: $0) }
        next.insert(app, at: after.map { $0 + 1 } ?? 0)
        return next
    }

    /// `app` one place up or down among the favorites the list shows (`shown`), past any it does not. Nil at the end.
    static func moved(_ app: String, up: Bool, in list: [String], shown: [String]) -> [String]? {
        guard let at = shown.firstIndex(of: app), list.contains(app) else { return nil }
        let other = at + (up ? -1 : 1)
        guard shown.indices.contains(other) else { return nil }
        var next = list.filter { $0 != app }
        guard let place = next.firstIndex(of: shown[other]) else { return nil }
        next.insert(app, at: up ? place : place + 1)
        return next
    }
}
