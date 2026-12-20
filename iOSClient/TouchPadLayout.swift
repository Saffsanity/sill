import Foundation
import CoreGraphics
import StreamProtocol

/// The touch controller (docs/game-controller-plan.md §10): sticks, a D-pad, the face buttons, the shoulders and
/// triggers, View and Menu drawn over the picture, for playing on the Mac without a controller. Pure: where each control
/// goes in an area (`controls`), which control a touch lands on and what each touch makes of the controller's state
/// (`Tracker`). TouchPadView draws it and hands each change to GamepadLink, the path a real controller's reports take.
/// Checked with Tests/checks/gamepad.
///
/// Two styles while Noah picks (2026-12-20: nothing about its look is final until he does):
/// - **Standard**: every control at a controller's own size and place, the left stick and the D-pad on the left, the
///   face buttons and the right stick on the right, the shoulders and triggers in the top corners.
/// - **Compact**: smaller and fainter, the left stick wherever the left thumb lands in the lower left (it comes back to
///   its place when let go), the shoulders and triggers as smaller tabs.
/// An area too narrow for the left stick, the right stick and the face buttons side by side (an iPhone held upright)
/// stacks each side's two controls in a column (`narrow`).
enum TouchPadLayout {
    enum Style: String, CaseIterable, Equatable {
        case standard, compact
        var title: String { self == .standard ? "Standard" : "Compact" }
        /// The stored choice (GamepadPolicy.touchLayoutKey), Standard unless it names another.
        static func stored(_ raw: String?) -> Style { Style(rawValue: raw ?? "") ?? .standard }
    }

    enum Kind: Equatable {
        case stick(right: Bool)
        case dpad
        case button(PadButtons)
        case trigger(right: Bool)
    }

    /// One control: where it is drawn (`frame`; round ones a circle in it) and where a touch takes it (`hit`, never under
    /// 44 points a side). A floating stick (`floating`) is drawn at rest at `frame` and takes a touch anywhere in `hit`,
    /// centring itself under the thumb.
    struct Control: Equatable {
        var kind: Kind
        var frame: CGRect
        var hit: CGRect
        var label: String
        var round = true
        var floating = false
        var center: CGPoint { CGPoint(x: frame.midX, y: frame.midY) }
        var radius: CGFloat { min(frame.width, frame.height) / 2 }
    }

    /// The safe area inside the overlay's area.
    struct Insets: Equatable {
        var top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0
    }

    static let margin: CGFloat = 16
    static let minHit: CGFloat = 44
    /// A stick reads nothing within this share of its radius, and the D-pad within `dpadDead` of its.
    static let stickDead: CGFloat = 0.06
    static let dpadDead: CGFloat = 0.25
    /// A touch on a stick let go within this time and share of its radius is a click of the stick (L3, R3).
    static let clickTime = 0.2
    static let clickTravel: CGFloat = 0.12

    /// Every control of `style` in an area of `size`, clear of `insets` and of `fold` (the Duo's fold down the middle in
    /// the book pose, in the area's space): View and Menu then sit either side of it.
    static func controls(_ style: Style, size: CGSize, insets: Insets = Insets(), fold: CGRect? = nil) -> [Control] {
        let left = insets.left + margin, right = size.width - insets.right - margin
        let top = insets.top + margin, bottom = size.height - insets.bottom - margin
        let w = max(0, right - left), h = max(0, bottom - top)
        let short = min(w, h)
        let compact = style == .compact
        func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat { max(lo, min(hi, v)) }
        let stick = compact ? clamp(short * 0.12, 40, 58) : clamp(short * 0.15, 46, 72)
        let face = compact ? clamp(short * 0.052, 20, 25) : clamp(short * 0.062, 22, 30)
        let pad = compact ? clamp(short * 0.095, 34, 46) : clamp(short * 0.115, 40, 58)
        let spread = face * 2.05
        // Narrow when the wide arrangement does not fit across: the left stick, a gap, the right stick and the face
        // buttons side by side.
        let narrow = w < (2 * stick + 6) + 40 + (2 * stick + 22) + 2 * (spread + face) + 4
        var out: [Control] = []

        func circle(_ kind: Kind, _ c: CGPoint, _ r: CGFloat, _ label: String) -> Control {
            let frame = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
            return Control(kind: kind, frame: frame, hit: grown(frame, to: minHit, by: 4), label: label)
        }
        // The left side: the stick at the bottom, the D-pad above it (inward of it when wide).
        let leftStick = CGPoint(x: left + stick + 6, y: bottom - stick - 6)
        let dpadAt = narrow || compact
            ? CGPoint(x: left + pad + 4, y: leftStick.y - stick - 16 - pad)
            : CGPoint(x: leftStick.x + stick * 0.55 + 6, y: leftStick.y - stick - 18 - pad)
        // The right side: the face buttons in the corner, the right stick inward and lower (above them when narrow).
        let faceAt = CGPoint(x: right - spread - face - 4, y: bottom - spread - face - (narrow ? stick * 2 + 22 : 4))
        let rightStick = narrow
            ? CGPoint(x: right - stick - 6, y: bottom - stick - 6)
            : CGPoint(x: faceAt.x - spread - face - 22 - stick, y: bottom - stick - 6)

        var leftStickControl = circle(.stick(right: false), leftStick, stick, "L")
        if compact {
            // Anywhere in the lower left that no other control takes: the left 45 %, the lower 65 %.
            leftStickControl.floating = true
            leftStickControl.hit = CGRect(x: 0, y: size.height * 0.35, width: size.width * 0.45, height: size.height * 0.65)
        }
        out.append(leftStickControl)
        out.append(circle(.dpad, dpadAt, pad, "D-pad"))
        out.append(circle(.stick(right: true), rightStick, stick, "R"))
        let faces: [(PadButtons, CGFloat, CGFloat, String)] = [(.south, 0, 1, "A"), (.east, 1, 0, "B"), (.west, -1, 0, "X"), (.north, 0, -1, "Y")]
        for (b, dx, dy, label) in faces {
            out.append(circle(.button(b), CGPoint(x: faceAt.x + dx * spread, y: faceAt.y + dy * spread), face, label))
        }
        // Shoulders and triggers: the top corners, the trigger above the shoulder, or side by side (the trigger at the
        // edge) where the area is too short for that over the D-pad and the stick.
        let tab = compact ? CGSize(width: face * 2.6, height: face * 1.5) : CGSize(width: face * 2.9, height: face * 1.45)
        let stacked = h >= 2 * tab.height + 10 + 12 + 2 * pad + 18 + 2 * stick + 6
        for rightSide in [false, true] {
            for (i, kind) in [Kind.trigger(right: rightSide), .button(rightSide ? .rightShoulder : .leftShoulder)].enumerated() {
                let along = stacked ? 0 : CGFloat(i) * (tab.width + 8)
                let x = rightSide ? right - tab.width - along : left + along
                let y = top + (stacked ? CGFloat(i) * (tab.height + 10) : 0)
                let frame = CGRect(x: x, y: y, width: tab.width, height: tab.height)
                let label = i == 0 ? (rightSide ? "RT" : "LT") : (rightSide ? "RB" : "LB")
                out.append(Control(kind: kind, frame: frame, hit: grown(frame, to: minHit, by: 4), label: label, round: false))
            }
        }
        // View and Menu: small, at the top either side of the middle (clear of the Duo's fold in the book pose, 40 points
        // wide), or either side of a fold the caller names.
        let small: CGFloat = compact ? 15 : 17
        let mid = size.width / 2
        let viewX = fold.map { $0.minX - small - 8 } ?? mid - small - 24
        let menuX = fold.map { $0.maxX + small + 8 } ?? mid + small + 24
        out.append(circle(.button(.view), CGPoint(x: viewX, y: top + small + 4), small, "View"))
        out.append(circle(.button(.menu), CGPoint(x: menuX, y: top + small + 4), small, "Menu"))
        return out
    }

    /// `r` grown to at least `side` a side, and by `by` all round.
    static func grown(_ r: CGRect, to side: CGFloat, by: CGFloat) -> CGRect {
        let dx = max(0, (side - r.width) / 2) + by, dy = max(0, (side - r.height) / 2) + by
        return r.insetBy(dx: -dx, dy: -dy)
    }

    /// The control a touch at `p` lands on: of the fixed ones whose `hit` holds it, the one whose centre is nearest; else
    /// a floating stick whose zone holds it; else none (the touch goes on to the picture).
    static func control(at p: CGPoint, in controls: [Control]) -> Int? {
        let fixed = controls.indices.filter { !controls[$0].floating && controls[$0].hit.contains(p) }
        if let best = fixed.min(by: { distance(controls[$0].center, p) < distance(controls[$1].center, p) }) { return best }
        return controls.indices.first { controls[$0].floating && controls[$0].hit.contains(p) }
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    /// A stick's axes for a thumb `offset` from its centre, `radius` its reach: nothing within `stickDead`, full past the
    /// rim, y up.
    static func stick(offset: CGVector, radius: CGFloat) -> (x: Int16, y: Int16) {
        guard radius > 0 else { return (0, 0) }
        let len = hypot(offset.dx, offset.dy) / radius
        guard len > stickDead else { return (0, 0) }
        let scale = min(1, (len - stickDead) / (1 - stickDead)) / len
        return (PadState.axis(Double(offset.dx / radius * scale)), PadState.axis(Double(-offset.dy / radius * scale)))
    }

    /// The D-pad's directions for a thumb `offset` from its centre: eight ways of 45° each, none within `dpadDead`.
    static func dpad(offset: CGVector, radius: CGFloat) -> PadButtons {
        guard radius > 0, hypot(offset.dx, offset.dy) > radius * dpadDead else { return [] }
        let angle = atan2(-offset.dy, offset.dx)          // 0 right, counter-clockwise, y up
        let sector = Int(((angle / (.pi / 4)).rounded() + 8).truncatingRemainder(dividingBy: 8))
        let ways: [PadButtons] = [.right, [.right, .up], .up, [.up, .left], .left, [.left, .down], .down, [.down, .right]]
        return ways[sector]
    }

    /// The fingers on the touch controller and what they hold. Each touch keeps the control it landed on until it lifts;
    /// a finger on a face button may slide to another (the one under it is held), the others hold while they stay within
    /// reach (their hit grown by 24 points).
    struct Tracker: Equatable {
        struct Touch: Equatable {
            var control: Int
            /// Where a stick reads from: its centre, or for a floating stick where the thumb landed.
            var origin: CGPoint
            var point: CGPoint
            var began: Double
        }
        private(set) var touches: [Int: Touch] = [:]

        init() {}

        /// A finger landed at `p`: true when a control took it (else it is the picture's).
        mutating func began(_ id: Int, at p: CGPoint, time: Double, controls: [Control]) -> Bool {
            guard let i = TouchPadLayout.control(at: p, in: controls) else { return false }
            let c = controls[i]
            var origin = c.center
            if c.floating {
                // The stick centres under the thumb, kept a radius inside its zone.
                let r = c.radius
                origin = CGPoint(x: min(max(p.x, c.hit.minX + r), c.hit.maxX - r), y: min(max(p.y, c.hit.minY + r), c.hit.maxY - r))
            }
            touches[id] = Touch(control: i, origin: origin, point: p, began: time)
            return true
        }

        mutating func moved(_ id: Int, to p: CGPoint) {
            touches[id]?.point = p
        }

        /// A finger lifted (or was cancelled): what it clicked as it went (a quick tap on a stick: L3 or R3), to be
        /// read as a press and a release.
        mutating func ended(_ id: Int, time: Double, controls: [Control]) -> PadButtons {
            guard let t = touches.removeValue(forKey: id), controls.indices.contains(t.control) else { return [] }
            let c = controls[t.control]
            guard case .stick(let right) = c.kind, time - t.began <= TouchPadLayout.clickTime,
                  TouchPadLayout.distance(t.point, c.floating ? t.origin : c.center) <= c.radius * TouchPadLayout.clickTravel
            else { return [] }
            return right ? .rightStick : .leftStick
        }

        mutating func cancelAll() { touches = [:] }

        /// Where each stick's knob is drawn now, by control: its centre plus the thumb's offset, held to its rim.
        func knobs(_ controls: [Control]) -> [Int: CGPoint] {
            var out: [Int: CGPoint] = [:]
            for t in touches.values where controls.indices.contains(t.control) {
                let c = controls[t.control]
                guard case .stick = c.kind else { continue }
                var dx = t.point.x - t.origin.x, dy = t.point.y - t.origin.y
                let len = hypot(dx, dy)
                if len > c.radius { dx *= c.radius / len; dy *= c.radius / len }
                let base = c.floating ? t.origin : c.center
                out[t.control] = CGPoint(x: base.x + dx, y: base.y + dy)
            }
            return out
        }

        /// The controls held now, by index (to light them).
        func held(_ controls: [Control]) -> Set<Int> {
            var out: Set<Int> = []
            for t in touches.values { if let i = holding(t, controls) { out.insert(i) } }
            return out
        }

        /// The controller's state the fingers make, as `slot`.
        func state(slot: UInt8, controls: [Control]) -> PadState {
            var s = PadState(slot: slot)
            for t in touches.values {
                guard let i = holding(t, controls) else { continue }
                let c = controls[i]
                let offset = CGVector(dx: t.point.x - t.origin.x, dy: t.point.y - t.origin.y)
                switch c.kind {
                case .stick(let right):
                    let v = TouchPadLayout.stick(offset: offset, radius: c.radius)
                    if right { s.rx = v.x; s.ry = v.y } else { s.lx = v.x; s.ly = v.y }
                case .dpad:
                    s.held.formUnion(TouchPadLayout.dpad(offset: offset, radius: c.radius))
                case .button(let b):
                    s.held.insert(b)
                case .trigger(let right):
                    if right { s.rt = UInt16.max } else { s.lt = UInt16.max }
                }
            }
            return s
        }

        /// The control a touch holds now: a stick or the D-pad always; a face button the face button under the finger
        /// (none between them); anything else itself while the finger stays within reach.
        private func holding(_ t: Touch, _ controls: [Control]) -> Int? {
            guard controls.indices.contains(t.control) else { return nil }
            let c = controls[t.control]
            switch c.kind {
            case .stick, .dpad: return t.control
            case .button(let b) where PadButtons.face.contains(b):
                return controls.indices.first { i in
                    if case .button(let o) = controls[i].kind, PadButtons.face.contains(o) { return controls[i].hit.contains(t.point) }
                    return false
                }
            default:
                return c.hit.insetBy(dx: -24, dy: -24).contains(t.point) ? t.control : nil
            }
        }
    }
}

extension PadButtons {
    /// The four face buttons, which a finger may slide between on the touch controller.
    static let face: PadButtons = [.south, .east, .west, .north]
}
