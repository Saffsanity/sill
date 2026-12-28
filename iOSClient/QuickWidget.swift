import Foundation

/// What each of Sill's widgets and its Control Center button shows and what a tap on it asks for, from the shelf alone
/// (QuickOpen.Shelf) and what the person chose in its form. Pure Foundation, for the app and the extension; the drawing is
/// QuickWidgetViews'. Checked by Tests/checks/quick-widget.
///
/// Noah, 2026-12-25: the square one is the Mac, its name and what opens, never a picture of its screen; the wide one is
/// offered three ways, a Mac and its apps, places first, several Macs; the person chooses favorites or the apps used last; a
/// Mac is drawn as the Mac it is (MacIcon).
enum QuickWidget {
    /// The widgets' names to iOS. Never renamed: a widget on somebody's Home Screen is known by it.
    enum Kind {
        static let mac = "me.saffer.sill.mac", apps = "me.saffer.sill.apps", places = "me.saffer.sill.places", macs = "me.saffer.sill.macs"
        static let control = "me.saffer.sill.open"
    }

    // MARK: - What the person chooses

    /// Open, in the form of the square widget, the Lock Screen's and the button's.
    enum Place: Hashable {
        case desktop, virtualDesktop, lastWindow
        case app(id: String, name: String)

        /// What iOS keeps of the choice. An app's name is in it, so that a widget set to an app keeps its words once the app
        /// has left the shelf's lists.
        var id: String {
            switch self {
            case .desktop: return "desktop"
            case .virtualDesktop: return "virtual"
            case .lastWindow: return "last"
            case .app(let id, let name): return "app:\(id):\(name)"
            }
        }

        init?(id: String) {
            switch id {
            case "desktop": self = .desktop
            case "virtual": self = .virtualDesktop
            case "last": self = .lastWindow
            default:
                let parts = id.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
                guard parts.count == 3, parts[0] == "app", QuickOpen.isAppID(parts[1]) else { return nil }
                // One set to Sill itself, which was offered until 2026-12-27: the Mac's Desktop.
                self = QuickOpen.isSill(parts[1]) ? .desktop : .app(id: parts[1], name: QuickOpen.line(parts[2]) ?? parts[1])
            }
        }

        var title: String {
            switch self {
            case .desktop: return String(localized: "Desktop")
            case .virtualDesktop: return String(localized: "Virtual Desktop")
            case .lastWindow: return String(localized: "Last Window")
            case .app(_, let name): return name
            }
        }

        var target: QuickOpen.Target {
            switch self {
            case .desktop: return .desktop
            case .virtualDesktop: return .virtualDesktop
            case .lastWindow: return .lastWindow
            case .app(let id, _): return .app(id)
            }
        }
    }

    /// Apps, in the form of the two wide widgets that show some.
    enum Apps: String, CaseIterable { case favorites, recent }

    /// The places offered for a Mac: the three every Mac has, then its apps, the favorites first.
    static func places(on mac: QuickOpen.Mac?) -> [Place] {
        [.desktop, .virtualDesktop, .lastWindow] + (mac.map { apps($0, .favorites, atMost: .max) } ?? []).map { .app(id: $0.id, name: $0.name) }
    }

    // MARK: - From the shelf

    /// The Mac a widget is for: the one chosen, while it is still saved here; until one is chosen, the one used last.
    static func mac(_ chosen: String?, on shelf: QuickOpen.Shelf?) -> QuickOpen.Mac? {
        guard let shelf else { return nil }
        guard let id = chosen ?? shelf.last else { return shelf.macs.first }
        return shelf.macs.first { $0.id == id }
    }

    /// A Mac's apps to show: the chosen list in its order; the other one fills what is left. No app twice.
    static func apps(_ mac: QuickOpen.Mac, _ choice: Apps, atMost count: Int) -> [QuickOpen.App] {
        let first = choice == .favorites ? mac.favorites : mac.recent, second = choice == .favorites ? mac.recent : mac.favorites
        return Array((first + second.filter { app in !first.contains { $0.id == app.id } }).prefix(count))
    }

    // MARK: - What is drawn

    /// The small mark beside the Mac when what opens is not its Desktop.
    enum Mark: Equatable { case none, symbol(String), app(QuickOpen.App) }

    static let virtualSymbol = "rectangle.dashed", windowSymbol = "macwindow", pairSymbol = "plus"

    /// One Mac: its shape, its name, what opens. `request` nil: there is no such Mac, and a tap just opens Sill, on its first screen.
    struct Face: Equatable {
        var symbol: String
        var name: String
        var detail: String
        var mark: Mark = .none
        var request: QuickOpen.Request?

        /// As VoiceOver reads it.
        var spoken: String { "\(name), \(detail)" }
    }

    /// No Mac paired, or the chosen one forgotten.
    static let pair = Face(symbol: pairSymbol, name: "Sill", detail: String(localized: "Pair a Mac"))
    /// The shelf cannot be read yet: no word about whether there is a Mac.
    static let waiting = Face(symbol: MacIcon.unknown, name: "Sill", detail: String(localized: "Open a Mac"))

    static func face(_ mac: QuickOpen.Mac?, _ place: Place) -> Face {
        guard let mac else { return pair }
        var face = Face(symbol: MacIcon.symbol(mac.kind), name: mac.name, detail: place.title, request: .init(macID: mac.id, target: place.target))
        switch place {
        case .desktop: break
        case .virtualDesktop: face.mark = .symbol(virtualSymbol)
        case .lastWindow: face.mark = .symbol(windowSymbol)
        case .app(let id, let name):
            // As the shelf has it now, else as it was chosen.
            let app = (mac.favorites + mac.recent).first { $0.id == id } ?? .init(id: id, name: name)
            face.detail = app.name
            face.mark = .app(app)
        }
        return face
    }

    /// One tap of a wide widget's row.
    struct Tile: Equatable {
        enum Picture: Equatable { case symbol(String), app(QuickOpen.App) }
        var picture: Picture
        var title: String
        var spoken: String
        var request: QuickOpen.Request
    }

    /// A Mac and what is one tap away on it. The rest of the widget opens `head`'s: the Desktop.
    struct Row: Equatable {
        var head: Face
        var tiles: [Tile]
        /// Instead of tiles, when there are none.
        var hint: String?
    }

    static let across = 4

    /// A Mac and its apps.
    static func apps(on mac: QuickOpen.Mac?, _ choice: Apps) -> Row {
        guard let mac else { return Row(head: pair, tiles: [], hint: String(localized: "Pair a Mac in Sill to open it from here.")) }
        let tiles = apps(mac, choice, atMost: across).map { tile($0, on: mac) }
        return Row(head: face(mac, .desktop), tiles: tiles, hint: tiles.isEmpty ? String(localized: "Apps you open on this Mac will show here.") : nil)
    }

    /// Places first: the Desktop, drawn as the Mac itself, and the Virtual Desktop, then two apps.
    static func places(on mac: QuickOpen.Mac?, _ choice: Apps) -> Row {
        guard let mac else { return apps(on: nil, choice) }
        let places = [Tile(picture: .symbol(MacIcon.symbol(mac.kind)), title: String(localized: "Desktop"), spoken: String(localized: "Desktop on \(mac.name)"), request: .init(macID: mac.id, target: .desktop)),
                      Tile(picture: .symbol(virtualSymbol), title: String(localized: "Virtual"), spoken: String(localized: "Virtual Desktop on \(mac.name)"), request: .init(macID: mac.id, target: .virtualDesktop))]
        return Row(head: face(mac, .desktop), tiles: places + apps(mac, choice, atMost: across - places.count).map { tile($0, on: mac) })
    }

    private static func tile(_ app: QuickOpen.App, on mac: QuickOpen.Mac) -> Tile {
        Tile(picture: .app(app), title: app.name, spoken: String(localized: "\(app.name) on \(mac.name)"), request: .init(macID: mac.id, target: .app(app.id)))
    }

    /// Several Macs, up to four, each on its Desktop: the ones chosen that are still saved here, each once; until any is
    /// chosen, the first four paired. Empty: none to show, and the widget says to pair one.
    static func macs(_ chosen: [String], on shelf: QuickOpen.Shelf?) -> [Face] {
        guard let shelf else { return [] }
        var seen = Set<String>()
        let its = chosen.isEmpty ? shelf.macs : chosen.filter { seen.insert($0).inserted }.compactMap { id in shelf.macs.first { $0.id == id } }
        return its.prefix(across).map { face($0, .desktop) }
    }

    /// The link a tap opens: only with the shelf's own pass, which makes it this device's.
    static func link(_ request: QuickOpen.Request?, on shelf: QuickOpen.Shelf?) -> URL? {
        guard let request, let shelf else { return nil }
        return QuickOpen.link(request, pass: shelf.pass)
    }

    // MARK: - The button's action

    /// What the button hands its action, in one word of iOS's: the Mac and the place.
    static func word(_ request: (macID: String, place: Place)?) -> String { request.map { "\($0.macID)/\($0.place.id)" } ?? "" }

    static func request(word: String) -> QuickOpen.Request? {
        let parts = word.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, QuickOpen.isMacID(parts[0]), let place = Place(id: parts[1]) else { return nil }
        return .init(macID: parts[0], target: place.target)
    }
}
