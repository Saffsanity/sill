import Foundation

// Text focus (kind 64, both ways; issues #310 and #470; docs/COMPATIBILITY.md): the Mac says whether the cursor stands in a
// text field, so a device's keyboard can come up by itself. The number, the hello's `textFocus` and the host's message are
// pull request #500's (jeremiahAI). Nothing of a field ever crosses the wire: not its text, its name, its place or its app.
//
// Pure: Foundation only, so it is checked on its own with swiftc.

/// Kind 64, host → device: whether the streamed app's focused element accepts text.
/// Only to a device whose Hello.textFocus is at least 1. No text or element identity crosses the wire.
/// `{"editable":true,"secure":false}`: the state, at each change and once to a device that joins.
/// `{"editable":true,"secure":false,"tap":true}`: the same after this device's own click in the field.
public struct TextFocus: Codable, Sendable, Equatable {
    public static let generation = 1
    public let editable: Bool
    public let secure: Bool
    /// True only to the device whose own click put the cursor in the field, or was made in the one that has it (the
    /// host's TextFocusTracker): said at every such click, though the state may be what it was. A device brings its
    /// keyboard up on it alone, so a field an app moves the cursor to by itself brings up none. Left out otherwise.
    public let tap: Bool?

    public init(editable: Bool, secure: Bool = false, tap: Bool = false) {
        self.editable = editable
        self.secure = editable && secure
        self.tap = editable && tap ? true : nil
    }

    /// The state alone, as every device is told it.
    public var state: TextFocus { TextFocus(editable: editable, secure: secure) }
    /// The state as the device that clicked is told it.
    public var tapped: TextFocus { TextFocus(editable: editable, secure: secure, tap: true) }

    private enum CodingKeys: String, CodingKey { case editable, secure, tap }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(editable: try c.decode(Bool.self, forKey: .editable),
                  secure: try c.decodeIfPresent(Bool.self, forKey: .secure) ?? false,
                  tap: try c.decodeIfPresent(Bool.self, forKey: .tap) ?? false)
    }

    /// A host whose window list said `textFocus` (nil from every host before it) says where taps land and reads a
    /// device's kind 64.
    public static func hostSays(_ listTextFocus: Int?) -> Bool { (listTextFocus ?? 0) >= generation }
}

/// Kind 64, device → host, only to a host whose window list says `textFocus` 1 or more: the device's own Keyboard for Text
/// Fields went off, `{"stop":true}`, or on again, `{}`. A connection whose hello said `textFocus` starts on; while every
/// one of them is off, the host looks at no field.
public struct TextFocusAsk: Codable, Sendable, Equatable {
    public var stop: Bool?
    public init(stop: Bool? = nil) { self.stop = stop == true ? true : nil }

    /// The most an ask may weigh: a host drops one larger whole.
    public static let maxPayload = 4096

    /// An ask, decoded: true for on, false for off; nil for a payload that is not one, which a host ignores.
    public static func wants(_ payload: Data) -> Bool? {
        guard payload.count <= maxPayload, let ask = try? JSONDecoder().decode(TextFocusAsk.self, from: payload) else { return nil }
        return ask.stop != true
    }
}
