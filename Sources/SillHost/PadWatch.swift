import Foundation
import StreamProtocol

/// What games read of each player's controller, said in Sill's log as it changes, to find out why a button does the wrong
/// thing in a game: `defaults write me.saffer.sill.mac SillControllerLog -bool true`, off unless set (`key`), and never
/// while this Mac is locked (PadHub). Pure: PadHub hands it each report it makes and prints the lines. Checked with
/// Tests/checks/gamepad-host.
///
/// "Controllers: player 1: LB down (button 10)", "Controllers: player 1: LB up after 1.24 s (button 10)", "Controllers:
/// player 1: D-pad up right (hat 1)", and the sticks and triggers, at most `every` a player and once more as they come to
/// rest: "Controllers: player 1: left stick 0.42 −0.10 · right stick 0.00 0.00 · LT 0.00 RT 1.00". The button's number is
/// its place on the report (PadReports.buttonOrder), which is what a reader without a map for the controller goes by.
package struct PadWatch {
    package static let key = "SillControllerLog"
    package static let every = 0.25

    private struct Seen { var state: PadState; var downAt: [UInt32: Double] = [:]; var hatAt = 0.0; var axesAt = -Double.infinity; var axes: String }
    private var seen: [Int: Seen] = [:]

    package init() {}

    /// The lines for player `number`'s controller reading `state` at `now`.
    package mutating func lines(_ number: Int, _ state: PadState, now: Double) -> [String] {
        var s = seen[number] ?? Seen(state: .neutral(slot: state.slot), axes: Self.axes(.neutral(slot: state.slot)))
        let who = "Controllers: player \(number): "
        var out: [String] = []
        for (i, button) in PadReports.buttonOrder.enumerated() {
            guard let button, state.held.contains(button) != s.state.held.contains(button) else { continue }
            let name = Self.name(button)
            if state.held.contains(button) {
                s.downAt[button.rawValue] = now
                out.append(who + "\(name) down (button \(i + 1))")
            } else {
                out.append(who + "\(name) up after \(Self.seconds(now - (s.downAt[button.rawValue] ?? now))) (button \(i + 1))")
            }
        }
        let was = PadReports.hat(s.state.held), hat = PadReports.hat(state.held)
        if hat != was {
            out.append(who + (hat == 8 ? "D-pad let go after \(Self.seconds(now - s.hatAt))" : "D-pad \(Self.ways[Int(hat)]) (hat \(hat))"))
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

    static func name(_ b: PadButtons) -> String {
        let names: [(PadButtons, String)] = [(.south, "A"), (.east, "B"), (.west, "X"), (.north, "Y"), (.view, "View"), (.home, "Home"),
                                             (.menu, "Menu"), (.leftStick, "L3"), (.rightStick, "R3"), (.leftShoulder, "LB"),
                                             (.rightShoulder, "RB"), (.share, "Share"), (.paddle1, "P1"), (.paddle2, "P2"),
                                             (.paddle3, "P3"), (.paddle4, "P4"), (.touchpad, "Touchpad"), (.mute, "Mute")]
        return names.first { $0.0 == b }?.1 ?? "?"
    }

    private static func seconds(_ s: Double) -> String { String(format: "%.2f s", max(0, s)) }

    private static func axes(_ s: PadState) -> String {
        // Rounded before it is said, so that −0.004 is 0.00.
        func share(_ v: Double) -> String {
            let r = (v * 100).rounded() / 100
            return (r < 0 ? "−" : "") + String(format: "%.2f", abs(r))
        }
        func stick(_ v: Int16) -> String { share(Double(v) / 32767) }
        func trigger(_ v: UInt16) -> String { share(Double(v) / 65535) }
        return "left stick \(stick(s.lx)) \(stick(s.ly)) · right stick \(stick(s.rx)) \(stick(s.ry)) · LT \(trigger(s.lt)) RT \(trigger(s.rt))"
    }
}
