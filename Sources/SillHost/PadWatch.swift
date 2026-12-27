import Foundation
import StreamProtocol

/// What games read of each player's controller, said in Sill's log as it changes, to find out why a button does the wrong
/// thing in a game: `defaults write me.saffer.sill.mac SillControllerLog -bool true`, off unless set (`key`), and never
/// while this Mac is locked (PadHub). Pure: PadHub hands it each report it makes and prints the lines. Checked with
/// Tests/checks/gamepad-host.
///
/// "Controllers: player 1: LB down (button 7)", "Controllers: player 1: LB up after 1.24 s (button 7)", "Controllers:
/// player 1: D-pad up right (hat 2)", "Controllers: player 1: LT down", "Controllers: player 1: LT up after 0.31 s, as far
/// as 1.00", and the sticks and triggers, at most `every` a player and once more as they come to rest: "Controllers:
/// player 1: left stick 0.42 −0.10 · right stick 0.00 0.00 · LT 0.00 RT 1.00". Every button is named as an Xbox controller's,
/// which is what macOS and a game call it, with its place on the report (PadIdentity.place); one that controller does not
/// have (a paddle, a touchpad) says so.
package struct PadWatch {
    package static let key = "SillControllerLog"
    package static let every = 0.25
    /// A trigger is down from a twentieth of its way: a worn one at rest says nothing.
    package static let triggerDown = 0.05

    private struct Pull { var at: Double; var most: Double }
    private struct Seen {
        var state: PadState; var downAt: [UInt32: Double] = [:]; var hatAt = 0.0; var axesAt = -Double.infinity; var axes: String
        var pulls: [String: Pull] = [:]
    }
    private var seen: [Int: Seen] = [:]

    package init() {}

    /// The lines for player `number`'s controller, an `identity`, reading `state` at `now`.
    package mutating func lines(_ number: Int, _ state: PadState, as identity: PadIdentity, now: Double) -> [String] {
        var s = seen[number] ?? Seen(state: .neutral(slot: state.slot), axes: Self.axes(.neutral(slot: state.slot)))
        let who = "Controllers: player \(number): "
        var out: [String] = []
        for (button, name) in Self.names where state.held.contains(button) != s.state.held.contains(button) {
            let place = identity.place(button) ?? "not on this controller"
            if state.held.contains(button) {
                s.downAt[button.rawValue] = now
                out.append(who + "\(name) down (\(place))")
            } else {
                out.append(who + "\(name) up after \(Self.seconds(now - (s.downAt[button.rawValue] ?? now))) (\(place))")
            }
        }
        for (name, value) in [("LT", Double(state.lt) / 65535), ("RT", Double(state.rt) / 65535)] {
            let pull = s.pulls[name]
            if value >= Self.triggerDown {
                if pull == nil { out.append(who + "\(name) down") }
                s.pulls[name] = Pull(at: pull?.at ?? now, most: max(pull?.most ?? 0, value))
            } else if let pull {
                out.append(who + "\(name) up after \(Self.seconds(now - pull.at)), as far as \(Self.share(pull.most))")
                s.pulls[name] = nil
            }
        }
        let was = PadReports.hat(s.state.held), hat = PadReports.hat(state.held)
        if hat != was {
            out.append(who + (hat == 8 ? "D-pad let go after \(Self.seconds(now - s.hatAt))" : "D-pad \(Self.ways[Int(hat)]) (hat \(identity.hat(state.held)))"))
            // Held from the first direction: a thumb that slides from one to the next has not let go.
            if was == 8 { s.hatAt = now }
        }
        let axes = Self.axes(state)
        let rest = !PadState(slot: 0, lx: state.lx, ly: state.ly, rx: state.rx, ry: state.ry, lt: state.lt, rt: state.rt).holdsAnything
        if axes != s.axes, rest || now - s.axesAt >= Self.every {
            s.axes = axes
            s.axesAt = now
            out.append(who + axes)
        }
        s.state = state
        seen[number] = s
        return out
    }

    /// Player `number`'s controller is gone.
    package mutating func forget(_ number: Int) { seen[number] = nil }

    static let ways = ["up", "up right", "right", "down right", "down", "down left", "left", "up left"]

    static let names: [(PadButtons, String)] = [
        (.south, "A"), (.east, "B"), (.west, "X"), (.north, "Y"), (.leftShoulder, "LB"), (.rightShoulder, "RB"),
        (.view, "View (Back)"), (.menu, "Menu (Start)"), (.home, "Home (Xbox)"), (.leftStick, "L3"), (.rightStick, "R3"),
        (.share, "Share"), (.paddle1, "P1"), (.paddle2, "P2"), (.paddle3, "P3"), (.paddle4, "P4"), (.touchpad, "Touchpad"), (.mute, "Mute"),
    ]

    private static func seconds(_ s: Double) -> String { String(format: "%.2f s", max(0, s)) }

    /// Rounded before it is said, so that −0.004 is 0.00.
    private static func share(_ v: Double) -> String {
        let r = (v * 100).rounded() / 100
        return (r < 0 ? "−" : "") + String(format: "%.2f", abs(r))
    }

    private static func axes(_ s: PadState) -> String {
        func stick(_ v: Int16) -> String { share(Double(v) / 32767) }
        func trigger(_ v: UInt16) -> String { share(Double(v) / 65535) }
        return "left stick \(stick(s.lx)) \(stick(s.ly)) · right stick \(stick(s.rx)) \(stick(s.ry)) · LT \(trigger(s.lt)) RT \(trigger(s.rt))"
    }
}
