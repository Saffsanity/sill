import Foundation

/// One line in the Mac's log each time the streamed source changes (#532, for #346): what it was, what it became,
/// and why. A device that showed a window and is on the Desktop now, with the window still open, then has its cause
/// in the log: the window left the Mac's window list though still open, the last device left and a new connection
/// asked for the Desktop, the capture stopped, the Mac locked, a pick.
///
/// `StreamCoordinator` writes it from `active`'s didSet, so every change is logged once, whichever path made it, and
/// a restart of the same source (a resize, a rate change, the encoder's fallback) is not a change. The reason is the
/// one `select`'s caller gave; a caller that gave none is named by its function, so no change goes unexplained.
///
/// Pure: Foundation only, checked in Tests/checks/source-change.
enum SourceChange {
    /// Why the source changed.
    enum Why: Equatable, Sendable {
        /// A device picked it (its switcher, its Apps list, its Desktop button) or asked for it by itself: a device
        /// asks for the Desktop on its own at a connection's start and once the Mac stopped what it showed, and the
        /// Mac cannot tell that from a tap (`fromNothing`: nothing streamed when it asked, which is when it does so).
        case picked(device: String, fromNothing: Bool)
        /// Picked on the command line (SillHost's preselect).
        case commandLine
        /// An app opened from a device showed its first window.
        case launched
        /// The window closed: it is gone from the window server.
        case windowClosed
        /// The window left the Mac's window list but is still open (#346's suspect): off the list for three looks.
        case leftList
        /// The window was minimized to the Dock: it is listed still, and the Desktop shows in its place.
        case minimized
        /// The window's tab moved to another window, which streams now.
        case tabMoved
        /// The app that streamed in the Mac's full screen brought another one's forward, after that device's input
        /// (FullScreenPick.Handover).
        case broughtForward(by: String, device: String)
        /// The capture stopped and Sill gave up restarting it.
        case captureStopped
        /// The capture came back after it had stopped.
        case captureBack
        /// The encoder hung, the software one too.
        case encoderStopped
        /// The last device left.
        case lastDeviceLeft
        /// A device came while the window the last one watched was being stopped: it streams again (`streamsAgain`).
        case deviceBack
        /// The Mac locked, or a pick came while it was: the Desktop's placeholder in a window's place.
        case locked
        /// The Mac unlocked: what streamed before the lock comes back.
        case unlocked
        /// The source asked for could not start (`target`: what was asked for), so nothing streams.
        case couldNotStart(target: String)
        /// The Desktop shows for a device's Get Files, with the Mac's Open panel in it (PickPanel).
        case openPanel(device: String)
        /// That panel is closed: what streamed before it comes back.
        case openPanelClosed
        /// Sill is quitting.
        case quitting
        /// A path that gave no reason, named by its function.
        case other(caller: String)
    }

    /// What a source is called in the line: a window as "Safari — Apple Developer" (its app alone when it has no
    /// title), the Desktop as "the Desktop", nothing as "nothing".
    static func name(window app: String, title: String) -> String {
        let a = app.isEmpty ? "a window" : app
        return title.isEmpty ? "\"\(a)\"" : "\"\(a) — \(title)\""
    }
    static let desktop = "the Desktop"
    static let nothing = "nothing"

    /// The reason in words.
    static func words(_ why: Why) -> String {
        switch why {
        case .picked(let device, let fromNothing):
            fromNothing ? "\(device) asked for it, as a device does by itself when nothing streams (a new connection, or the Mac stopped what it showed)"
                        : "\(device) picked it"
        case .commandLine: "picked on the command line"
        case .launched: "an app opened from a device showed its window"
        case .windowClosed: "the window closed"
        case .leftList: "the window left the Mac's window list, though it is still open"
        case .minimized: "the window was minimized"
        case .tabMoved: "the window's tab moved to another window"
        case .broughtForward(let app, let device): "\(app) brought it forward after \(device)'s input"
        case .captureStopped: "the capture stopped and could not be restarted"
        case .captureBack: "the capture came back"
        case .encoderStopped: "the encoder stopped answering"
        case .lastDeviceLeft: "the last device left"
        case .deviceBack: "a device connected as it was being stopped"
        case .locked: "the Mac is locked"
        case .unlocked: "the Mac unlocked"
        case .couldNotStart(let target): "\(target) could not start"
        case .openPanel(let device): "\(device) asked for files, and the Mac's Open panel shows there"
        case .openPanelClosed: "the Mac's Open panel is closed"
        case .quitting: "Sill is quitting"
        case .other(let caller): "the host's own reason (\(caller))"
        }
    }

    /// The reason a change is logged with: the one a path set for it (`set`), else that of the `select` running
    /// (`selecting`: what it goes to and its caller's reason) when the source is what it went to, and when it is not
    /// (nothing, after a failed start), that the source asked for could not start. A change outside any `select`
    /// says so.
    static func why<Source: Equatable>(set: Why?, selecting: (target: Source, why: Why)?, now: Source,
                                       name: (Source) -> String) -> Why {
        if let set { return set }
        guard let selecting else { return .other(caller: "outside a switch") }
        return now == selecting.target ? selecting.why : .couldNotStart(target: name(selecting.target))
    }

    /// A streamed window no longer on the window list: closed when the window server no longer has it, else only
    /// off the list (`stillOpen`).
    static func gone(stillOpen: Bool) -> Why { stillOpen ? .leftList : .windowClosed }

    /// What streamed was stopped as the last device left, and `devices` are connected now that it has: whether it streams
    /// again for them. A window does, unless something streams already. The Desktop does not: a device asks for that by
    /// itself once nothing streams (DiscoveryPolicy.autoDesktop), and for a window that is still listed it asks for nothing.
    static func streamsAgain(window: Bool, nothingStreams: Bool, devices: Int) -> Bool {
        window && nothingStreams && devices > 0
    }

    /// The line: `Source: "Chrome — Meet" → the Desktop: iPhone asked for it, …`.
    static func line(from: String, to: String, why: Why) -> String {
        "Source: \(from) → \(to): \(words(why))."
    }
}
