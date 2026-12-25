// TEST ONLY (Tests/touchprobe/README.md): the script the probe's virtual device plays, and where its points land.
// Pure: Foundation and CoreGraphics' geometry only, so `run.sh selftest` checks it.
//
// Every point is a fraction of the probe's target window (0,0 its top left, 1,1 its bottom right), turned into a
// fraction of the display the device is meant to belong to (`displayFraction`), which is what a touchscreen's or a
// pen's absolute X and Y say. A touch display maps 0...32767 onto its whole display; which display macOS picks for a
// virtual one is exactly what the probe is there to find out, so the report compares where each step was aimed with
// where its events landed.
import CoreGraphics
import Foundation

enum ProbeStep: String, CaseIterable {
    case tap, drag, pinch, corners, cancel

    /// What a person would call it, for the report.
    var words: String {
        switch self {
        case .tap: return "one tap"
        case .drag: return "one drag (touch, hold 0.4 s, move, lift)"
        case .pinch: return "a two-finger pinch"
        case .corners: return "five taps, near each corner and in the middle"
        case .cancel: return "one touch taken back (it should not count as a tap)"
        }
    }
}

struct ScriptFrame {
    /// Seconds from the step's start.
    var t: Double
    /// In window fractions, top-left origin. Lifting contacts come once with `touching` false; an empty list after
    /// them says nothing is there.
    var contacts: [Contact]
}

enum ProbeScript {
    /// Reports go out every 8 ms while a contact is down, as a 120 Hz touchscreen's do.
    static let interval = 0.008
    /// Quiet time after each step before the next, so that a system's timers (a hold, a double tap) end inside
    /// the step they belong to.
    static let gap = 1.5

    /// Where the step aims, in window fractions (for the report's "aimed at").
    static func aim(_ step: ProbeStep) -> (x: Double, y: Double) {
        switch step {
        case .tap: return (0.3, 0.5)
        case .drag: return (0.3, 0.35)
        case .pinch: return (0.5, 0.65)
        case .corners: return (0.5, 0.5)
        case .cancel: return (0.6, 0.5)
        }
    }

    /// The corners step's five aims, in window fractions, and how far apart its taps begin. Where each lands says how
    /// macOS lays the touchscreen over the display: a virtual display made larger than the size it runs at may take
    /// touches for the whole of what it was made with (reported by another project, 2026-12).
    static let cornerAims: [(x: Double, y: Double)] = [(0.1, 0.1), (0.9, 0.1), (0.5, 0.5), (0.1, 0.9), (0.9, 0.9)]
    static let cornerEvery = 0.5

    /// The frames of a step for a device that takes `maxContacts` at once. A pen (one contact) skips the pinch:
    /// nil.
    static func frames(_ step: ProbeStep, maxContacts: Int) -> [ScriptFrame]? {
        var out: [ScriptFrame] = []
        var t = 0.0
        func hold(_ cs: [Contact], for seconds: Double) {
            let n = max(1, Int((seconds / interval).rounded()))
            for _ in 0..<n { out.append(ScriptFrame(t: t, contacts: cs)); t += interval }
        }
        func move(_ from: [Contact], _ to: [Contact], over seconds: Double) {
            let n = max(1, Int((seconds / interval).rounded()))
            for k in 1...n {
                let f = Double(k) / Double(n)
                let cs = zip(from, to).map { a, b in
                    Contact(id: a.id, touching: true, x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f, pressure: a.pressure)
                }
                out.append(ScriptFrame(t: t, contacts: cs)); t += interval
            }
        }
        func lift(_ cs: [Contact]) {
            out.append(ScriptFrame(t: t, contacts: cs.map { var c = $0; c.touching = false; return c })); t += interval
            out.append(ScriptFrame(t: t, contacts: []))
        }
        switch step {
        case .tap:
            let a = aim(.tap)
            let c = [Contact(id: 1, touching: true, x: a.x, y: a.y, pressure: 0.5)]
            hold(c, for: 0.08)
            lift(c)
        case .drag:
            let a = aim(.drag)
            let start = [Contact(id: 2, touching: true, x: a.x, y: a.y, pressure: 0.5)]
            let end = [Contact(id: 2, touching: true, x: 0.7, y: a.y, pressure: 0.5)]
            hold(start, for: 0.4)
            move(start, end, over: 0.6)
            hold(end, for: 0.1)
            lift(end)
        case .corners:
            for (k, a) in cornerAims.enumerated() {
                t = Double(k) * cornerEvery
                let c = [Contact(id: 5 + k, touching: true, x: a.x, y: a.y, pressure: 0.5)]
                hold(c, for: 0.08)
                lift(c)
            }
        case .cancel:
            let a = aim(.cancel)
            var c = Contact(id: 12, touching: true, x: a.x, y: a.y, pressure: 0.5)
            hold([c], for: 0.15)
            c.cancelled = true
            out.append(ScriptFrame(t: t, contacts: [c])); t += interval
            c.cancelled = false
            lift([c])
        case .pinch:
            guard maxContacts >= 2 else { return nil }
            let start = [Contact(id: 3, touching: true, x: 0.35, y: 0.65), Contact(id: 4, touching: true, x: 0.65, y: 0.65)]
            let end = [Contact(id: 3, touching: true, x: 0.45, y: 0.65), Contact(id: 4, touching: true, x: 0.55, y: 0.65)]
            hold(start, for: 0.1)
            move(start, end, over: 0.5)
            hold(end, for: 0.05)
            lift(end)
        }
        return out
    }

    /// A window fraction as a fraction of a display. Both rects in the same global space (Quartz's: points, the main
    /// display's top left at 0,0, y down), as CGDisplayBounds gives a display's.
    static func displayFraction(x: Double, y: Double, window: CGRect, display: CGRect) -> (x: Double, y: Double) {
        guard display.width > 0, display.height > 0 else { return (x, y) }
        let gx = window.minX + x * window.width
        let gy = window.minY + y * window.height
        return ((gx - display.minX) / display.width, (gy - display.minY) / display.height)
    }

    /// A window fraction as a global Quartz point.
    static func globalPoint(x: Double, y: Double, window: CGRect) -> CGPoint {
        CGPoint(x: window.minX + x * window.width, y: window.minY + y * window.height)
    }
}
