import AppIntents
import Foundation

// What the widgets and the control know of the saved Macs: QuickOpen's list in the App Group's defaults, IDs and
// names only. The extension reads nothing else of the app's: no Keychain item, no pin, no address (QuickOpen.swift;
// Tests/checks/quick-open holds the extension to it).

enum SharedMacs {
    static func read() -> [QuickOpen.Mac] {
        QuickOpen.decode(UserDefaults(suiteName: QuickOpen.appGroup)?.string(forKey: QuickOpen.macsKey))
    }
}

/// A saved Mac, as a widget's or the control's editor lists it.
struct MacEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Mac"
    static var defaultQuery = MacQuery()

    var id: String
    var name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    init(_ mac: QuickOpen.Mac) { self.init(id: mac.id, name: mac.name) }
}

struct MacQuery: EntityQuery {
    func entities(for identifiers: [MacEntity.ID]) async throws -> [MacEntity] {
        let macs = SharedMacs.read()
        return identifiers.compactMap { id in macs.first { $0.id == id }.map(MacEntity.init) }
    }

    func suggestedEntities() async throws -> [MacEntity] { SharedMacs.read().map(MacEntity.init) }

    func defaultResult() async -> MacEntity? { SharedMacs.read().first.map(MacEntity.init) }
}

/// What to open on the Mac (QuickOpen.Choice), as the editor lists it.
enum OpenChoice: String, AppEnum {
    case desktop
    case virtualDesktop = "virtual"
    case lastWindow = "last"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Open"
    static var caseDisplayRepresentations: [OpenChoice: DisplayRepresentation] = [
        .desktop: DisplayRepresentation(title: "Desktop"),
        .virtualDesktop: DisplayRepresentation(title: "Virtual Desktop"),
        .lastWindow: DisplayRepresentation(title: "Last Window"),
    ]

    var choice: QuickOpen.Choice { QuickOpen.Choice(rawValue: rawValue) ?? .desktop }

    /// The symbol the app's own controls use for it: the Desktop button's, the Virtual Desktop's, a window.
    var symbol: String {
        switch self {
        case .desktop: return "desktopcomputer"
        case .virtualDesktop: return "rectangle.dashed"
        case .lastWindow: return "macwindow"
        }
    }
}

/// One Mac as a widget draws it: its ID (nil: none saved), the name it shows, what it opens and the link.
struct MacTile: Hashable {
    var id: String?
    var name: String
    var open: OpenChoice

    var url: URL { id.flatMap { QuickOpen.url(macID: $0, open: open.choice) } ?? QuickOpen.appURL }

    /// The configured Mac under its current name; a Mac no longer saved keeps the name it was chosen by (the
    /// app then says it isn't saved). None configured: the first saved Mac; none saved: Sill itself.
    static func resolve(_ chosen: MacEntity?, open: OpenChoice, saved: [QuickOpen.Mac]) -> MacTile? {
        if let chosen {
            let name = saved.first { $0.id == chosen.id }?.name ?? chosen.name
            return MacTile(id: chosen.id, name: name, open: open)
        }
        return saved.first.map { MacTile(id: $0.id, name: $0.name, open: open) }
    }

    static let none = MacTile(id: nil, name: "Pair a Mac in Sill", open: .desktop)
}
