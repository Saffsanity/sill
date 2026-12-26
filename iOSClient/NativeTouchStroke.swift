import Foundation
import StreamProtocol

/// Native Touch on the device (TouchMode.native; kind 57, NativeTouch.swift): the fingers of one stroke on the picture as
/// they go to the Mac. Every message says all the fingers there are, so a newer one replaces an older. A finger that lands
/// outside the picture is none until it has left, and one that slides off it is held to its edge.
///
/// A stroke is fingers or Direct Touch's from its first finger to its last: `begins` is asked once, as the first lands, so a
/// Mac whose touchscreen comes or goes under a finger never gets half of each.
///
/// Pure, a value, on the main thread (InputOverlayView); checked by Tests/checks/native-touch.
struct NativeTouchStroke {
    typealias Finger = TouchFrame.Finger
    typealias Place = (x: Double, y: Double)

    /// Whether Native Touch acts now: chosen, and the Mac's touchscreen is there (`WindowList.nativeTouch` 2).
    static func begins(mode: TouchMode, mac: Int?) -> Bool { mode == .native && mac == NativeTouch.ready }

    /// Why a touch that lands now is not one of Native Touch, for a Debug build's line (`line`), or nil where it is.
    static func whyNot(mode: TouchMode, mac: Int?) -> String? {
        if begins(mode: mode, mac: mac) { return nil }
        guard mode == .native else { return "Touch Mode is \(mode.title)" }
        switch mac {
        case nil: return "this Mac has no Native Touch"
        case NativeTouch.can: return "the Mac's touchscreen is not there yet"
        default: return "the Mac says not now"
        }
    }

    /// A Debug build's one line about a touch, once its last finger has left: as what it went, where its first finger landed
    /// (nil off the picture), whether every finger was cancelled by iOS, how long it lasted, the keyboard, and how far the
    /// picture is moved up. "picture:" is a beginning the keyboard trap's record takes (KeyboardTrapRules.Console).
    static func line(whyNot: String?, at place: Place?, cancelled: Bool, seconds: Double, keyboard: Bool, top: Double) -> String {
        let where_ = place.map { String(format: "at %.2f,%.2f", $0.x, $0.y) } ?? "off the picture"
        return "picture: a touch " + (whyNot.map { "not native (\($0))" } ?? "native") + " \(where_), "
            + (cancelled ? "CANCELLED by iOS" : "lifted") + String(format: " after %.0f ms", seconds * 1000)
            + "; keyboard \(keyboard ? "up" : "down"), picture's top at " + String(format: "%.0f", top)
    }

    /// Whether this device asks the Mac for the touchscreen (`TouchFrame.on`): chosen, connected, in front, and a Mac that
    /// says it has native touch at all.
    static func asks(mode: TouchMode, mac: Int?, connected: Bool, inFront: Bool) -> Bool {
        mode == .native && mac != nil && connected && inFront
    }

    /// The fingers down, by the surface's own number for each touch.
    private var down: [Int: Finger] = [:]
    /// The number the last finger to land was given. The next takes the one after it, so a finger that lands as another
    /// leaves is never taken for the same one.
    private var last = 0

    var isEmpty: Bool { down.isEmpty }
    /// Every finger that is down, in the order of their numbers.
    var fingers: [Finger] { down.values.sorted { $0.id < $1.id } }

    /// A finger landed at `place` of the frame, nil outside the picture. What goes to the Mac, nil for nothing.
    mutating func landed(_ touch: Int, at place: Place?) -> [Finger]? {
        // Ten at most: with ten down every number is taken, and the search below finds none.
        guard let place, down[touch] == nil else { return nil }
        let taken = Set(down.values.map(\.id))
        guard let id = (1...NativeTouch.fingers).map({ (last + $0 - 1) % NativeTouch.fingers + 1 }).first(where: { !taken.contains($0) }) else { return nil }
        last = id
        down[touch] = Finger(id: id, x: place.x, y: place.y)
        return fingers
    }

    /// Fingers moved, each to a place held to the picture.
    mutating func moved(_ places: [Int: Place]) -> [Finger]? {
        var changed = false
        for (touch, p) in places {
            guard let was = down[touch] else { continue }
            let now = Finger(id: was.id, x: p.x, y: p.y)
            if now != was { down[touch] = now; changed = true }
        }
        return changed ? fingers : nil
    }

    /// A finger left: lifted, or taken back by iOS.
    mutating func left(_ touch: Int, cancelled: Bool) -> [Finger]? {
        guard var gone = down.removeValue(forKey: touch) else { return nil }
        gone.end = cancelled ? Finger.cancel : Finger.up
        return (down.values + [gone]).sorted { $0.id < $1.id }
    }
}

/// What the stream's input view needs of the client for Native Touch (`StreamClient.nativeTouchLink`).
struct NativeTouchLink {
    /// Whether a stroke that begins now goes as fingers.
    var begins: () -> Bool = { false }
    /// Why it does not, for a Debug build's line (NativeTouchStroke.whyNot).
    var whyNot: () -> String? = { nil }
    /// The fingers, to the Mac; `latest`: only the newest matters (a move, or the same ones again).
    var send: (_ fingers: [TouchFrame.Finger], _ latest: Bool) -> Void = { _, _ in }
}
