import AppIntents
import Foundation
import UIKit

// What a widget's form and the button's offer: the saved Macs, what to open on one, which apps. All from the shelf the app
// writes (QuickOpen.Shelf); the extension reads nothing else of Sill's (Tests/checks/quick-widget holds it to that).

/// The shelf as it is now.
enum Shelf {
    /// `waits`: it is there and cannot be read yet (the device has not been unlocked since it started).
    static func read() -> (shelf: QuickOpen.Shelf?, waits: Bool) {
        guard let file = QuickOpen.file else { return (nil, false) }
        switch QuickOpen.read(file) {
        case .none: return (nil, false)
        case .unreadable: return (nil, true)
        case .data(let data): return (QuickOpen.decode(data), false)
        }
    }

    /// The icons of `apps`, by their names on the shelf.
    static func icons(_ apps: [QuickOpen.App]) -> [String: UIImage] {
        apps.reduce(into: [:]) { out, app in
            guard let name = app.icon, out[name] == nil, let file = QuickOpen.iconFile(name) else { return }
            out[name] = UIImage(contentsOfFile: file.path)
        }
    }
}

struct MacEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Mac"
    static let defaultQuery = MacQuery()

    var id: String
    var name: String
    var kind: String?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", image: .init(systemName: MacIcon.symbol(kind)))
    }

    init(_ mac: QuickOpen.Mac) { id = mac.id; name = mac.name; kind = mac.kind }
    /// One chosen that is no longer saved here: still the choice, so its widget says to pair a Mac and never opens another.
    init(gone id: String) { self.id = id; name = "Not Paired" }
}

struct MacQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [MacEntity] {
        let macs = Shelf.read().shelf?.macs ?? []
        return identifiers.map { id in macs.first { $0.id == id }.map(MacEntity.init) ?? MacEntity(gone: id) }
    }

    func suggestedEntities() async throws -> [MacEntity] { (Shelf.read().shelf?.macs ?? []).map(MacEntity.init) }
}

/// What to open on the Mac: a place, or one of its apps (QuickWidget.Place).
struct PlaceEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Open"
    static let defaultQuery = PlaceQuery()

    var place: QuickWidget.Place
    var id: String { place.id }

    var displayRepresentation: DisplayRepresentation {
        switch place {
        case .desktop: return DisplayRepresentation(title: "\(place.title)")
        case .virtualDesktop: return DisplayRepresentation(title: "\(place.title)", image: .init(systemName: QuickWidget.virtualSymbol))
        case .lastWindow: return DisplayRepresentation(title: "\(place.title)", image: .init(systemName: QuickWidget.windowSymbol))
        case .app: return DisplayRepresentation(title: "\(place.title)")
        }
    }

    /// The choices for the Mac with this ID (nil: the one used last).
    static func offered(on macID: String?) -> [PlaceEntity] {
        QuickWidget.places(on: QuickWidget.mac(macID, on: Shelf.read().shelf)).map(PlaceEntity.init)
    }
}

struct PlaceQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [PlaceEntity] {
        identifiers.compactMap { QuickWidget.Place(id: $0).map(PlaceEntity.init) }
    }

    func suggestedEntities() async throws -> [PlaceEntity] { PlaceEntity.offered(on: nil) }
    func defaultResult() async -> PlaceEntity? { PlaceEntity(place: .desktop) }
}

/// Favorites or the apps used last (Noah, 2026-12-25: "Let the user choose between favorites and the ones you used last").
enum AppsChoice: String, AppEnum {
    case favorites, recent

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Apps"
    static let caseDisplayRepresentations: [AppsChoice: DisplayRepresentation] = [.favorites: "Favorites", .recent: "Used Last"]

    var choice: QuickWidget.Apps { self == .favorites ? .favorites : .recent }
}
