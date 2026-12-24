import Foundation
import StreamProtocol

/// What a widget's or the control's choice (QuickOpen.Choice) does once its Mac's session lists its windows:
/// the rule, pure, checked by Tests/checks/quick-open with mutants. StreamClient carries it out (`quickOpenTakes`).
///
/// - Desktop: what Sill does on a connection's first list anyway (the auto Desktop, DiscoveryPolicy.autoDesktop);
///   only when the Mac already streams a window to this device does it ask for the Desktop itself.
/// - Last Window: the window this device watched last on that Mac (`LastWindow`, kept on this device alone), by
///   its app and title; when the title changed, that app's first listed window; when the app has none, the Desktop.
/// - Virtual Desktop: the Desktop first, then the Desktop button's own step (kind 47) until the Mac shows its
///   Virtual Desktop's stop (`WindowList.desktopVirtual`): one step at a time, each after a list shows the one
///   before landed, at most one step per stop, and nothing after `giveUpAfter` seconds. A Mac with no Virtual
///   Desktop's stop (its switch off, a Mac from before it) stays on the Desktop.
/// - A pick of the person's own (a thumbnail, the Desktop button) ends it (StreamClient), and a link whose
///   session took longer than `staleAfter` to list is dropped, so nothing changes under the person later.
enum QuickOpenPolicy {
    /// The window this device last watched on a Mac: its app and its title.
    struct LastWindow: Codable, Equatable {
        var bundleID: String
        var title: String
    }

    /// A widget's open, waiting on its Mac's session. Times are seconds on one clock (the system's uptime).
    struct Pending: Equatable {
        var macID: String
        var choice: QuickOpen.Choice
        /// When the link came.
        var since: Double
        /// When the first list of the Mac's session came: the Virtual Desktop's steps are timed from it.
        var firstListAt: Double?
        var stepsSent = 0
        /// The stop the Desktop showed when the last step went: the next waits for a list that shows another.
        var stepFrom: Int?
    }

    /// A window list's facts the rule reads.
    struct List: Equatable {
        var active: StreamSource
        var windows: [WindowInfo]
        /// WindowList.desktopDisplays, desktopDisplay and desktopVirtual (stops count from 1).
        var displays: Int?
        var shown: Int?
        var virtual: Int?
    }

    enum Action: Equatable {
        /// Nothing of the rule's: the list goes on as usual (the auto Desktop included).
        case none
        /// This device asks for a source (StreamClient's `request`, not the person's pick).
        case select(StreamSource)
        /// The Desktop button's step to the next stop (kind 47).
        case stepDesktop
    }

    /// A link that waited longer than this for its session's first list is dropped.
    static let staleAfter: Double = 120
    /// The Virtual Desktop's steps stop this long after the first list.
    static let giveUpAfter: Double = 15

    /// What to do with this list, and what is still pending after it (nil: done).
    static func decide(_ pending: Pending, list: List, last: LastWindow?, now: Double) -> (action: Action, next: Pending?) {
        var p = pending
        if p.firstListAt == nil {
            guard now - p.since <= staleAfter else { return (.none, nil) }
            p.firstListAt = now
        }
        switch p.choice {
        case .desktop:
            return (desktop(list.active), nil)
        case .lastWindow:
            guard let id = window(last, in: list.windows) else { return (desktop(list.active), nil) }
            return (list.active == .window(id) ? .none : .select(.window(id)), nil)
        case .virtualDesktop:
            guard now - (p.firstListAt ?? now) <= giveUpAfter else { return (.none, nil) }
            guard let count = list.displays, count >= 2, let virtual = list.virtual, (1...count).contains(virtual) else {
                return (desktop(list.active), nil)
            }
            switch list.active {
            case .window: return (.select(.desktop), p)
            case .none: return (.none, p)          // the auto Desktop starts it; the next list goes on
            case .desktop: break
            }
            guard let shown = list.shown else { return (.none, p) }
            if shown == virtual { return (.none, nil) }
            if let from = p.stepFrom, from == shown { return (.none, p) }   // the last step has not landed yet
            guard p.stepsSent < count else { return (.none, nil) }
            p.stepsSent += 1
            p.stepFrom = shown
            return (.stepDesktop, p)
        }
    }

    /// The Desktop: asked for only when a window streams; nothing streaming is the auto Desktop's.
    static func desktop(_ active: StreamSource) -> Action {
        if case .window = active { return .select(.desktop) }
        return .none
    }

    /// The window `last` names among `windows`: the same app and title; else that app's first listed window.
    static func window(_ last: LastWindow?, in windows: [WindowInfo]) -> UInt32? {
        guard let last, !last.bundleID.isEmpty else { return nil }
        let app = windows.filter { $0.bundleID == last.bundleID }
        return (app.first { $0.title == last.title } ?? app.first)?.id
    }

    // MARK: - The last window, per Mac, on this device

    /// UserDefaults key (the app's own, never the App Group's), JSON `[Mac ID: LastWindow]`.
    static let lastWindowsKey = "Sill.lastWindows"

    /// The map with `window` as `macID`'s last, the Macs not in `saved` dropped.
    static func remembering(_ map: [String: LastWindow], macID: String, window: WindowInfo, saved: Set<String>) -> [String: LastWindow] {
        var next = map.filter { saved.contains($0.key) }
        guard saved.contains(macID), !window.bundleID.isEmpty else { return next }
        next[macID] = LastWindow(bundleID: window.bundleID, title: window.title)
        return next
    }

    static func decodeLastWindows(_ text: String?) -> [String: LastWindow] {
        guard let data = text?.data(using: .utf8),
              let map = try? JSONDecoder().decode([String: LastWindow].self, from: data) else { return [:] }
        return map
    }

    static func encodeLastWindows(_ map: [String: LastWindow]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(map)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }
}
