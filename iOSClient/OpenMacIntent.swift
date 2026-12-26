import AppIntents
import Foundation

// What the Control Center button does (iOS 18 and later). In both targets, as iOS asks of a control that opens its app: the
// button is drawn in the extension, and iOS runs the action inside Sill, which it opens for it. So nothing travels in a link
// that another app could open, and no pass is needed (QuickOpen).

/// Hands a request to the Sill window the person sees. The app sets `taker`; in the extension there is none and nothing runs.
@MainActor
enum QuickOpenDoor {
    /// The window used last (`StreamClient.takeQuickOpens`), which says whether it took the request: one closed since takes none.
    static var taker: ((QuickOpen.Request) -> Bool)? {
        didSet { if let request = waiting, taker?(request) == true { waiting = nil } }
    }
    /// One asked for before Sill had a window to take it: as Sill starts, or after its last window was closed.
    private static var waiting: QuickOpen.Request?

    static func open(_ request: QuickOpen.Request) { waiting = taker?(request) == true ? nil : request }
}

/// The Mac and what to open on it, as one thing iOS can hand on (QuickWidget.word).
@available(iOS 18.0, *)
struct QuickOpenTarget: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Mac"
    static let defaultQuery = Query()

    var id: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "Mac") }

    struct Query: EntityQuery {
        func entities(for identifiers: [String]) async throws -> [QuickOpenTarget] { identifiers.map(QuickOpenTarget.init) }
    }
}

@available(iOS 18.0, *)
struct OpenMacIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open a Mac"
    /// The button's own: not an action of its own in Shortcuts or Spotlight.
    static let isDiscoverable = false
    /// iOS asks for this device to be unlocked first, and runs the action then; an unlocked Apple Watch does not stand in for it.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Mac") var target: QuickOpenTarget

    init() {}
    init(word: String) { target = QuickOpenTarget(id: word) }

    @MainActor
    func perform() async throws -> some IntentResult {
        // No Mac chosen or none paired: Sill is in front, on its first screen, and that is all.
        if let request = QuickWidget.request(word: target.id) { QuickOpenDoor.open(request) }
        return .result()
    }
}
