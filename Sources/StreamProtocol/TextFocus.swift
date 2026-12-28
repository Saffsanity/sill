import Foundation

// Text focus (kind 64, both ways; issues #310 and #470; docs/COMPATIBILITY.md): the Mac says whether the cursor stands in a
// text field, so a device's keyboard can come up by itself. The number, the hello's `textFocus` and the host's message are
// pull request #500's (jeremiahAI). Nothing of a field ever crosses the wire: not its text, its name, where it is or its app.
// A device that asks (`TextFocusAsk.places`) is also told the kind of place, one word of four (`TextPlace`), and whether
// nothing is written there yet, so its own keyboard corrects where that helps and nowhere else.
//
// Pure: Foundation only, so it is checked on its own with swiftc.

/// Kind 64, host → device: whether the streamed app's focused element accepts text.
/// Only to a device whose Hello.textFocus is at least 1. No text or element identity crosses the wire.
/// `{"editable":true,"secure":false}`: the state, at each change and once to a device that joins.
/// `{"editable":true,"secure":false,"tap":true}`: the same after this device's own click in the field.
/// `{"editable":true,"secure":false,"place":"text","empty":true}`: to a connection that asked for `places`, any of them.
public struct TextFocus: Codable, Sendable, Equatable {
    public static let generation = 1
    /// What the window list of a host that also says the kind of place (`place`) says as its `textFocus`.
    public static let placesGeneration = 2
    public let editable: Bool
    public let secure: Bool
    /// True only to the device whose own click put the cursor in the field, or was made in the one that has it (the
    /// host's TextFocusTracker): said at every such click, though the state may be what it was. A device brings its
    /// keyboard up on it alone, so a field an app moves the cursor to by itself brings up none. Left out otherwise.
    public let tap: Bool?
    /// The kind of place, a `TextPlace` word, only to a connection that asked (`TextFocusAsk.places`). A word a device does
    /// not know is a place it corrects nothing in. Never in a password field: `secure` says enough.
    public let place: String?
    /// True while nothing is written in the field yet, beside `place` "text" alone; left out otherwise.
    public let empty: Bool?

    public init(editable: Bool, secure: Bool = false, tap: Bool = false, place: String? = nil, empty: Bool = false) {
        self.editable = editable
        self.secure = editable && secure
        self.tap = editable && tap ? true : nil
        self.place = editable && !secure ? place : nil
        self.empty = self.place == TextPlace.text && empty ? true : nil
    }

    /// The state alone, as every device is told it.
    public var state: TextFocus { TextFocus(editable: editable, secure: secure, place: place, empty: empty == true) }
    /// The state as the device that clicked is told it.
    public var tapped: TextFocus { TextFocus(editable: editable, secure: secure, tap: true, place: place, empty: empty == true) }
    /// What a connection that did not ask for the kind of place is sent.
    public var withoutPlace: TextFocus { TextFocus(editable: editable, secure: secure, tap: tap == true) }

    private enum CodingKeys: String, CodingKey { case editable, secure, tap, place, empty }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(editable: try c.decode(Bool.self, forKey: .editable),
                  secure: try c.decodeIfPresent(Bool.self, forKey: .secure) ?? false,
                  tap: try c.decodeIfPresent(Bool.self, forKey: .tap) ?? false,
                  place: try c.decodeIfPresent(String.self, forKey: .place),
                  empty: try c.decodeIfPresent(Bool.self, forKey: .empty) ?? false)
    }

    /// A host whose window list said `textFocus` (nil from every host before it) says where taps land and reads a
    /// device's kind 64.
    public static func hostSays(_ listTextFocus: Int?) -> Bool { (listTextFocus ?? 0) >= generation }
    /// A host whose window list said 2 or more also says the kind of place to a connection that asks.
    public static func hostSaysPlaces(_ listTextFocus: Int?) -> Bool { (listTextFocus ?? 0) >= placesGeneration }
}

/// The words of `TextFocus.place`. Strings on the wire, never renamed; a later one may come.
public enum TextPlace {
    /// Ordinary writing, where the Mac can read what stands before the cursor, so a correction can be checked there
    /// (DictatedBreak's checked correction).
    public static let text = "text"
    /// A search box, an address bar or a box with a list of its own.
    public static let search = "search"
    /// A terminal or a code editor.
    public static let code = "code"
    /// A place the Mac cannot read into.
    public static let closed = "closed"
}

/// Kind 64, device → host, only to a host whose window list says `textFocus` 1 or more: the device's own Keyboard for Text
/// Fields went off, `{"stop":true}`, or on again, `{}`. A connection whose hello said `textFocus` starts on; while every
/// one of them is off, the host looks at no field.
/// `{"places":true}`, only to a host whose list says 2 or more: go on, and say the kind of place too. Each ask says all of
/// it anew, so one without `places` ends it.
public struct TextFocusAsk: Codable, Sendable, Equatable {
    public var stop: Bool?
    public var places: Bool?
    public init(stop: Bool? = nil, places: Bool? = nil) {
        self.stop = stop == true ? true : nil
        self.places = places == true ? true : nil
    }

    /// The most an ask may weigh: a host drops one larger whole.
    public static let maxPayload = 4096

    /// An ask, decoded: true for on, false for off; nil for a payload that is not one, which a host ignores.
    public static func wants(_ payload: Data) -> Bool? {
        guard payload.count <= maxPayload, let ask = try? JSONDecoder().decode(TextFocusAsk.self, from: payload) else { return nil }
        return ask.stop != true
    }

    /// Whether an ask wants the kind of place: never one that stops, or one a host ignores.
    public static func wantsPlaces(_ payload: Data) -> Bool {
        guard wants(payload) == true, let ask = try? JSONDecoder().decode(TextFocusAsk.self, from: payload) else { return false }
        return ask.places == true
    }
}
