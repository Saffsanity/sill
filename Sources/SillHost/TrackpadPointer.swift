import CoreGraphics
import Foundation
import StreamProtocol

/// Where the input of a device that is only the Mac's trackpad lands (`TrackpadOnly`, issue #551): at the
/// Mac's own pointer, on whichever display it is on. The device shows no picture, so it says how far the
/// pointer moves (`InputEvent.nudge`) and never where it is; every position it sends is replaced by the place.
///
/// Reading the Mac's pointer alone loses movement: an event posted a moment ago may not show in it yet, and a
/// pointer held to a pixel drops the part of a slow stroke smaller than one. So the place is remembered, and
/// the pointer read is used when something else moved it: a mouse, or a device that shows the picture.
///
/// Pure: Foundation and CoreGraphics (Tests/checks/trackpad-pointer). The coordinator reads the displays, the
/// pointer and the clock.
struct TrackpadPointer {
    /// One of the Mac's displays, in global points (top-left origin), and its pixels per point.
    struct Display: Equatable {
        var frame: CGRect
        var scale: CGFloat?
    }

    /// An event as it goes to the injector: placed by fractions of `rect`, a display's frame.
    struct Landing: Equatable {
        var event: InputEvent
        var rect: CGRect
        var scale: CGFloat?
    }

    /// How long the remembered place stands whatever the pointer reads: events on their way to the window server.
    /// Kept short (was 0.25 s): after a pause the Mac's pointer may have been moved by its own trackpad or mouse,
    /// and holding the old place made the next stroke start from there (a jump, or a click in the wrong window).
    static let settle: TimeInterval = 0.06
    /// How near the pointer read is to the remembered place while nothing else moved it: the place keeps the
    /// part of a pixel a post drops, less than a point each way.
    static let near: CGFloat = 1.5
    /// The most one message moves the pointer, in widths of the main display: a stroke's is a few hundredths.
    static let longest: Double = 2
    /// How far inside a display's far edges the place stays: on it, past the last pixel's start, so that a slow
    /// stroke still adds up to a step onto the display beside it.
    static let inside: CGFloat = 0.001

    private var last: (point: CGPoint, at: TimeInterval)?

    /// `event` where it lands, or nil with no display to land on. `pointer` is the Mac's pointer as it reads now.
    /// `mainWidth`: the main display's width in points, which a movement's fractions are of on every display. It is the
    /// width the device is told (`HostSettingsState.pointerDisplayWidth`) and reckons its speed in, so a stroke moves the
    /// pointer as many points on a wide display beside it as on the main one.
    mutating func land(_ event: InputEvent, pointer: CGPoint, displays: [Display], mainWidth: CGFloat, at now: TimeInterval) -> Landing? {
        let displays = displays.filter { !$0.frame.isEmpty }
        guard !displays.isEmpty else { return nil }
        var point = resting(pointer: pointer, at: now)
        var display = Self.display(of: point, in: displays)
        point = Self.held(point, to: display.frame)
        if case .nudge(let dx, let dy) = event {
            (point, display) = Self.moved(point, on: display, by: Self.step(dx, dy, width: mainWidth > 0 ? mainWidth : display.frame.width), in: displays)
            last = (point, now)
        }
        let x = Double((point.x - display.frame.minX) / display.frame.width)
        let y = Double((point.y - display.frame.minY) / display.frame.height)
        return Landing(event: Self.placed(event, x: x, y: y), rect: display.frame, scale: display.scale)
    }

    /// Where the pointer is, for the next event: the remembered place while the last move is fresh or the pointer
    /// still reads there, else the pointer read.
    private func resting(pointer: CGPoint, at now: TimeInterval) -> CGPoint {
        guard let last else { return pointer }
        if now >= last.at, now - last.at < Self.settle { return last.point }
        return hypot(pointer.x - last.point.x, pointer.y - last.point.y) < Self.near ? last.point : pointer
    }

    /// A message's movement in points; nothing for a number that is none.
    private static func step(_ dx: Double, _ dy: Double, width: CGFloat) -> CGVector {
        guard dx.isFinite, dy.isFinite else { return .zero }
        return CGVector(dx: CGFloat(max(-longest, min(longest, dx))) * width, dy: CGFloat(max(-longest, min(longest, dy))) * width)
    }

    /// `point` moved by `step`, as the Mac's pointer moves: onto a display beside this one where the two touch,
    /// and along an edge with nothing past it.
    private static func moved(_ point: CGPoint, on display: Display, by step: CGVector, in displays: [Display]) -> (CGPoint, Display) {
        let to = CGPoint(x: point.x + step.dx, y: point.y + step.dy)
        let across = CGPoint(x: to.x, y: point.y), along = CGPoint(x: point.x, y: to.y)
        // A corner past every display: the way it goes most first.
        let tries = [to] + (abs(step.dx) >= abs(step.dy) ? [across, along] : [along, across])
        for p in tries {
            if let d = displays.first(where: { $0.frame.contains(p) }) { return (held(to, to: d.frame), d) }
        }
        return (held(to, to: display.frame), display)
    }

    /// The display `point` is on, else the nearest: a display just unplugged leaves the pointer on none.
    private static func display(of point: CGPoint, in displays: [Display]) -> Display {
        displays.first { $0.frame.contains(point) } ?? displays.min {
            distance(point, $0.frame) < distance(point, $1.frame)
        }!
    }

    private static func distance(_ p: CGPoint, _ r: CGRect) -> CGFloat {
        let h = held(p, to: r)
        return hypot(p.x - h.x, p.y - h.y)
    }

    private static func held(_ p: CGPoint, to r: CGRect) -> CGPoint {
        CGPoint(x: max(r.minX, min(p.x, r.maxX - inside)), y: max(r.minY, min(p.y, r.maxY - inside)))
    }

    /// `event` at a place: a movement as the pointer's move there, every other with the place for its own.
    private static func placed(_ event: InputEvent, x: Double, y: Double) -> InputEvent {
        switch event {
        case .nudge: return .pointer(.move, x: x, y: y)
        case .pointer(let action, _, _): return .pointer(action, x: x, y: y)
        case .scroll(_, _, let dx, let dy): return .scroll(x: x, y: y, dx: dx, dy: dy)
        case .scrollGesture(let phase, _, _): return .scrollGesture(phase, x: x, y: y)
        case .magnify(let phase, _, _, let amount): return .magnify(phase, x: x, y: y, amount: amount)
        case .rotate(let phase, _, _, let degrees): return .rotate(phase, x: x, y: y, degrees: degrees)
        case .key, .text, .inputSource, .specialKey: return event
        }
    }
}
