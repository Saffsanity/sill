import Foundation

// The keys of a device's key row that the Mac does itself (kind 67; Noah, 2026-12-27: "It can literally be anything that
// the Mac can do"; docs/steps/2026-12-27-key-row-mac-keys.md). One shape for all of them: the Mac's window list names
// what it does now (`WindowList.macKeys`), a device asks for one of those by its name, and the Mac answers that device. So
// a later key is one more name, and needs no kind and no field of its own. A key that is only a combination (⌘Z) is no
// name here: the device sends its keys as kind 8, which every Mac takes.
//
// Pure: Foundation only.

/// What the Mac does itself, by the name it has on the wire. A name is never renamed, nor used again for something else.
public enum MacKey: String, CaseIterable, Sendable {
    /// Runs one of the person's own shortcuts (`MacKeyAsk.with`: its identifier). Looked at: their list.
    case shortcut
    /// The next of the Mac's speakers, headphones and displays. Looked at: the one that plays now.
    case soundOutput
    /// The Mac's microphones, muted for every app at once, and back. A toggle.
    case muteMic
    /// The app used before the one in front.
    case switchApp
    /// The window, on the half of its display it names, over all of it, or on the next display.
    case leftHalf, rightHalf, fill, nextDisplay
    /// Opens a folder of the Mac's, or a web address (`MacKeyAsk.with`; MacPlace). An app is kind 7, as ever.
    case open
    /// Keeps the Mac awake until it is turned off, or Sill quits. A toggle.
    case stayAwake
    /// Ejects every external disk.
    case ejectDisks
    /// macOS's own color picker; the color's code is copied on the Mac.
    case pickColor
    /// The Mac sleeps, a second after its answer.
    case sleep
    /// Stage Manager, by the shortcut the person set for it in System Settings.
    case stageManager
    /// A new Quick Note, Notification Center and Control Center, by the Mac's own shortcuts for them, which need the fn key
    /// that no device can send.
    case quickNote, notificationCenter, controlCenter
    /// Force Quit's window, Game Overlay and Siri's look at a part of the screen, each "done" only once the Mac shows it.
    case forceQuit, gameOverlay, askSiri
    /// The whole Mac between light and dark.
    case darkMode

    /// Whether the key has an on and an off, which `MacKeyAnswer.on` says.
    public var isToggle: Bool { self == .muteMic || self == .stayAwake }

    /// Whether a session's Mac does it now, by its window list. A Mac from before the keys says none; a locked one says none.
    public func offered(by said: [String]?) -> Bool { said?.contains(rawValue) == true }
}

/// Device → host: a key pressed, or a look at one. Only a key the Mac's last window list names.
public struct MacKeyAsk: Codable, Hashable, Sendable {
    /// `MacKey`'s name. One the host does not know is answered with `MacKeyAnswer.Why.unknown`.
    public var key: String
    /// The device's number for this ask, which comes back in the answer.
    public var n: Int
    /// True: nothing is done; the answer says how the key stands (`on`, `say`) or what it can be given (`items`).
    public var look: Bool?
    /// What it is done with: a shortcut's identifier, a folder, a web address.
    public var with: String?
    /// For a toggle: on or off, said and not flipped, so that two devices' presses do not undo each other. Left out: flipped.
    public var on: Bool?

    public init(key: String, n: Int, look: Bool? = nil, with: String? = nil, on: Bool? = nil) {
        self.key = key; self.n = n; self.look = look; self.with = with; self.on = on
    }

    /// The longest an ask may be, and the longest `with`.
    public static let maxPayload = 8192
    public static let maxWith = 2048

    /// An ask as a host may act on it; nil for what is none.
    public static func read(_ payload: Data) -> MacKeyAsk? {
        guard payload.count <= maxPayload, let ask = Wire.decode(MacKeyAsk.self, from: payload), !ask.key.isEmpty, ask.key.utf8.count <= 64,
              (ask.with?.utf8.count ?? 0) <= maxWith else { return nil }
        return ask
    }
}

/// Host → device: the answer to an ask, to that device alone; or, without `n`, a toggle that this device looked at or
/// pressed on this connection and that something else changed since.
public struct MacKeyAnswer: Codable, Hashable, Sendable {
    public var key: String
    public var n: Int?
    /// Whether the press was done. Left out by a look and by a change that was not asked for.
    public var done: Bool?
    /// A toggle, as it is now.
    public var on: Bool?
    /// Why it was not done: one of `Why`'s words. A device that does not know one shows `say`.
    public var why: String?
    /// A few words for the person: the speaker that plays now, the color's code, or what is in the way.
    public var say: String?
    /// What the key can be given: the shortcuts.
    public var items: [Item]?
    /// True when there were more than `maxItems`.
    public var more: Bool?

    public struct Item: Codable, Hashable, Sendable, Identifiable {
        /// What a later ask gives back in `with`.
        public var id: String
        public var name: String
        public init(id: String, name: String) { self.id = id; self.name = name }
    }

    /// Why a press was not done. The words never change; a later host may add one.
    public enum Why: String, CaseIterable, Sendable {
        /// This Mac does no such key, or not now.
        case unknown
        /// Not from a device that is paired with this Mac.
        case notPaired
        /// The Mac is locked, or another user is on its screen.
        case locked
        /// Devices Can Run Your Shortcuts is off.
        case off
        /// Too many at once, or the same thing is still under way.
        case busy
        /// Sill has no Accessibility.
        case noAccess
        /// `with` is missing, or is not something this key takes.
        case notThat
        /// What it names is not there (a shortcut deleted, a folder moved).
        case gone
        /// There is nothing to do it to: no window, no other app, no second display, no disk.
        case nothing
        /// The window is in full screen, or fills Sill's own display.
        case stays
        /// The Mac's screen is dark.
        case dark
        /// A shortcut has to be set in System Settings first.
        case noKeys
        /// The person said no on the Mac: the color picker closed without a color.
        case cancelled
        /// macOS or the app did not do it.
        case failed
        /// Not done yet: the Mac may be asking its person something. It may still be done.
        case waiting
    }

    public init(key: String, n: Int? = nil, done: Bool? = nil, on: Bool? = nil, why: Why? = nil, say: String? = nil,
                items: [Item]? = nil, more: Bool? = nil) {
        self.key = key; self.n = n; self.done = done; self.on = on; self.why = why?.rawValue; self.say = say
        self.items = items; self.more = more
    }

    /// The most items in one answer, how long a name and `say` may be, and the longest an answer may be.
    public static let maxItems = 500
    public static let maxName = 80
    public static let maxSay = 200
    public static let maxPayload = 262_144

    /// An answer as a device may show it: names and words on one line and cut, items without an identifier or a name left
    /// out. Nil for what is no answer.
    public static func read(_ payload: Data) -> MacKeyAnswer? {
        guard payload.count <= maxPayload, var answer = Wire.decode(MacKeyAnswer.self, from: payload), !answer.key.isEmpty else { return nil }
        answer.say = answer.say.map { SafeText.label($0, limit: maxSay) }.flatMap { $0.isEmpty ? nil : $0 }
        answer.items = answer.items.map { Self.clean($0).items }
        return answer
    }

    /// Items as they go and as they are shown, and whether some were left out for their number.
    public static func clean(_ items: [Item]) -> (items: [Item], more: Bool) {
        let named = items.compactMap { item -> Item? in
            let name = SafeText.label(item.name, limit: maxName)
            return item.id.isEmpty || item.id.utf8.count > MacKeyAsk.maxWith || name.isEmpty ? nil : Item(id: item.id, name: name)
        }
        return (Array(named.prefix(maxItems)), named.count > maxItems)
    }
}

/// Where the Open key goes: a folder of the Mac's or a web address. The device reads what the person typed with it as they
/// type it, and the Mac reads it again: nothing else is ever opened, so no file, no app and no other app's link.
public enum MacPlace: Hashable, Sendable {
    /// Absolute, or beginning with ~ (the Mac's own person's home).
    case folder(String)
    case web(URL)

    public static func read(_ text: String?) -> MacPlace? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty, text.utf8.count <= MacKeyAsk.maxWith,
              !text.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) else { return nil }
        if text == "~" || text.hasPrefix("~/") || text.hasPrefix("/") { return .folder(text) }
        guard !text.contains(" ") else { return nil }
        let full: String
        if let colon = text.range(of: "://") {
            guard ["http", "https"].contains(text[..<colon.lowerBound].lowercased()) else { return nil }
            full = text
        } else {
            full = "https://" + text
        }
        // A name with a dot, or this Mac itself: "mailto:someone@example.com" and a stray word are no address.
        guard let parts = URLComponents(string: full), let host = parts.host, host.contains(".") || host == "localhost",
              !host.hasPrefix("."), !host.hasSuffix("."), parts.user == nil, parts.password == nil, let url = parts.url else { return nil }
        return .web(url)
    }
}
