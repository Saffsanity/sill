import CoreGraphics
import Foundation
import StreamProtocol

/// The keys of the key row that open something of macOS's own: Force Quit's window, Notification Center, Control Center, Game
/// Overlay and Ask Siri (kind 67). That a shortcut was pressed says nothing of what macOS did with it: on 2026-12-27 five of them
/// were "done" in the log or on their way to it, and Noah saw nothing (docs/steps/2026-12-27-system-keys.md). So Sill looks:
///
/// - **`MacPanel`**: which windows are the thing a key opens, and what became of it, by the windows on screen before the press and
///   after it. Only who owns a window, its level and its frame are read, in the list macOS gives every app (CGWindowList): no
///   title, no picture, no permission. The words for each end, and the log's line.
/// - **`MacPanelWatch`**: the look before, the press, and the looks after it until there is something to say, two and a half
///   seconds at most.
///
/// Pure (Foundation, CoreGraphics). MacPanelCalls has the calls themselves. Tests/checks/mac-keys.
enum MacPanel {
    typealias No = MacKeyPolicy.No

    static let keys: [MacKey] = [.forceQuit, .notificationCenter, .controlCenter, .gameOverlay, .askSiri]

    /// A window on screen.
    struct Window: Equatable, Sendable {
        var id: UInt32
        /// The name of the program that owns it, for one of macOS's own (in /System or /usr); "" for any other.
        var owner: String
        var layer: Int
        var frame: CGRect
    }

    /// The program whose window a key opens (macOS 27.3, read from its window list and its log on 2026-12-27). Ask Siri's selection is
    /// the screenshot command's.
    static func owner(_ key: MacKey) -> String? {
        switch key {
        case .forceQuit: return "loginwindow"
        case .notificationCenter: return "NotificationCenter"
        case .controlCenter: return "ControlCenter"
        case .gameOverlay: return "GameOverlayUI"
        case .askSiri: return "screencapture"
        default: return nil
        }
    }

    /// Whether `window` is what the key opens. Notification Center's program also owns the widgets on the desktop, far below every
    /// window, and the notifications that come and go: Notification Center itself is one window as big as its display. Control
    /// Center's program may show small things too (a volume's picture): Control Center was 934 points high.
    static func shows(_ key: MacKey, _ window: Window, displays: [CGRect]) -> Bool {
        guard let owner = owner(key), window.owner == owner else { return false }
        switch key {
        case .notificationCenter: return window.layer > 0 && displays.contains { MacKeyPolicy.Windows.near($0, window.frame) }
        case .controlCenter: return window.frame.height >= 300
        default: return true
        }
    }

    /// What became of a press.
    enum End: Equatable, Sendable {
        /// It came, or it was there and still is (Force Quit's window comes forward then).
        case opened(Window)
        /// It was there and went: these keys are the Mac's own, which close what they opened.
        case closed(Window)
        /// macOS said on its own screen that it cannot: Ask Siri's "unavailable", which SystemUIServer shows.
        case refused(Window)
        case nothing
    }

    /// What the windows say now; nil while there is nothing to say yet. `over`: the last look.
    static func end(_ key: MacKey, before: [Window], now: [Window], displays: [CGRect], over: Bool) -> End? {
        let was = before.filter { shows(key, $0, displays: displays) }, isThere = now.filter { shows(key, $0, displays: displays) }
        if let new = isThere.first(where: { one in !was.contains { $0.id == one.id } }) { return .opened(new) }
        if let gone = was.first(where: { one in !isThere.contains { $0.id == one.id } }) { return .closed(gone) }
        if key == .askSiri, let said = now.first(where: { one in one.owner == notices && !before.contains { $0.id == one.id } }) { return .refused(said) }
        // Its shortcut never closes it, so there is nothing to wait for.
        if let there = isThere.first, over || key == .forceQuit { return .opened(there) }
        return over ? .nothing : nil
    }
    static let notices = "SystemUIServer"

    /// Whether `window` shows on `display`, among all of them: most of it is there, or it covers it.
    static func on(_ display: CGRect, _ window: CGRect, displays: [CGRect]) -> Bool {
        if let home = MacKeyPolicy.Windows.home(of: window, in: displays), displays[home] == display { return true }
        let shared = display.intersection(window)
        return !shared.isNull && shared.width * shared.height >= 0.9 * display.width * display.height
    }

    /// Where it is, for the device.
    enum Place: Equatable, Sendable {
        /// The Desktop streams, and it is on the display that shows.
        case inPicture
        /// It opened on another display, and the picture went there.
        case followed
        /// It is on another display.
        case elsewhere
        /// One window streams, and nothing else of the Mac's screen.
        case oneWindow
    }

    /// What the device hears: done and, where it does not see it, where it is; or why not.
    static func answer(_ key: MacKey, _ end: End, _ place: Place) -> Result<String?, No> {
        let name = said(key)
        switch end {
        case .opened:
            switch place {
            case .inPicture: return .success(nil)
            case .followed: return .success("\(name) opened on another display, so that’s the one you’re looking at now.")
            case .elsewhere: return .success("\(name) is open on another display. The Desktop button gets you there.")
            case .oneWindow: return .success("\(name) is open on your Mac. Pick the Desktop to see it.")
            }
        case .closed: return .success(place == .inPicture ? nil : "\(name) is closed now.")
        case .refused: return .failure(No(.failed, "Your Mac says Siri isn’t available right now. It might still be getting ready, so try again in a few minutes."))
        case .nothing: return .failure(key == .gameOverlay ? No(.nothing) : No(.failed))
        }
    }
    /// As a sentence begins with it.
    static func said(_ key: MacKey) -> String { key == .forceQuit ? "The Force Quit window" : key == .askSiri ? "Siri" : MacKeyPolicy.name(key) }

    // MARK: Force Quit

    /// Whether an item of the Apple menu is "Force Quit…", by the shortcut beside it, so in every language: ⌥⌘esc and nothing more.
    /// The one with Shift as well quits the app in front at once, and is never this one. `modifiers` as Accessibility has them
    /// (AXMenuItemCmdModifiers): ⌘ unless it says 8, Shift 1, Option 2, Control 4.
    static func isForceQuit(_ item: RawMenuItem) -> Bool { isEscape(item) && item.modifiers == 2 && item.enabled != false }
    static func isEscape(_ item: RawMenuItem) -> Bool { item.virtualKey == 53 || item.glyph == 27 || item.char == "\u{1b}" }

    // MARK: The log

    /// One line for each press: what was pressed and what was seen.
    static func line(_ key: MacKey, pressed: String, _ look: MacPanelWatch.Seen, watched: String, _ place: Place, device: String) -> String {
        let how: String
        switch look.end {
        case .opened(let w): how = "opened, \(described(w))"
        case .closed(let w): how = "closed, \(described(w))"
        case .refused(let w): how = "macOS said no, \(described(w))"
        case .nothing:
            how = "nothing of \(owner(key) ?? "macOS") seen; new meanwhile: " + (look.came.isEmpty ? "nothing of macOS's" : look.came.map(described).joined(separator: ", "))
        }
        let at: String
        switch place {
        case .inPicture: at = "in the picture"
        case .followed: at = "the picture went there"
        case .elsewhere: at = "not in the picture"
        case .oneWindow: at = "one window streams"
        }
        return "Key from \(device): \(MacKeyPolicy.name(key)), pressed \(pressed); \(how), after \(String(format: "%.1f", look.after)) s; \(watched), \(at)."
    }
    static func described(_ w: Window) -> String {
        "\(w.owner) window \(w.id) level \(w.layer) at \(Int(w.frame.minX)),\(Int(w.frame.minY)) \(Int(w.frame.width))×\(Int(w.frame.height))"
    }
}

/// The looks around one press.
struct MacPanelWatch: Sendable {
    /// The windows on screen now and every display's frame.
    var look: @Sendable () async -> (windows: [MacPanel.Window], displays: [CGRect])
    var pause: @Sendable (Double) async -> Void = { try? await Task.sleep(for: .seconds($0)) }

    /// Control Center's window came 0.2 s after its shortcut and went 0.4 s after the next, Notification Center's the same
    /// (2026-12-27); a busy Mac takes longer.
    static let every = 0.1
    static let looks = 25

    struct Seen: Equatable, Sendable {
        var end: MacPanel.End
        /// Seconds of looking.
        var after: Double
        /// The windows of macOS's own that came meanwhile, for the log; a few.
        var came: [MacPanel.Window] = []
    }

    func run(_ key: MacKey, press: () async -> MacKeyPolicy.No?) async -> Result<Seen, MacKeyPolicy.No> {
        let before = await look().windows
        if let no = await press() { return .failure(no) }
        for n in 1... {
            await pause(Self.every)
            let now = await look()
            guard let end = MacPanel.end(key, before: before, now: now.windows, displays: now.displays, over: n >= Self.looks) else { continue }
            let came = now.windows.filter { one in !one.owner.isEmpty && !before.contains { $0.id == one.id } }
            return .success(Seen(end: end, after: Double(n) * Self.every, came: Array(came.prefix(4))))
        }
        return .failure(MacKeyPolicy.No(.failed))
    }
}
