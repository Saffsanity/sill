// TEST ONLY (Tests/touchprobe/README.md): what the probe saw, sorted by script step, and its words. Pure
// (Foundation only), so `run.sh selftest` checks the sorting and the verdicts with made-up events.
import Foundation

/// One thing that reached the probe. `t` is seconds of system uptime (NSEvent.timestamp's clock).
struct ProbeEvent {
    enum Source: String { case recognizer, view, window, local, global }
    var t: Double
    var source: Source
    /// "touch.began", "mouse.down", "scroll", "magnify", "tablet.point", "gesture.pan.began" …
    var kind: String
    /// NSEvent.EventType's raw value, -1 for a recognizer's state change.
    var type: Int
    /// NSEvent's subtype for mouse events (0 mouse, 1 tablet point, 2 tablet proximity, 3 touch), else -1.
    var subtype: Int = -1
    /// "direct", "indirect" for touches, else "".
    var touchType: String = ""
    /// Global Quartz point (top-left origin), when known.
    var x: Double = .nan
    var y: Double = .nan
    var displayID: UInt32 = 0
    /// The process that posted it (CGEvent's source PID), 0 when unknown.
    var senderPID: Int = 0
    var detail: String = ""

    var line: String {
        let place = x.isNaN ? "" : String(format: " at %.1f,%.1f display %u", x, y, displayID)
        let sub = subtype >= 0 ? " subtype \(subtype)" : ""
        let tt = touchType.isEmpty ? "" : " \(touchType)"
        let pid = senderPID != 0 ? " pid \(senderPID)" : ""
        return String(format: "%.4f", t) + " \(source.rawValue) \(kind)\(tt) (type \(type))\(sub)\(place)\(pid)\(detail.isEmpty ? "" : " " + detail)"
    }
}

/// One step as played: when, and where it aimed (global Quartz point and display).
struct PlayedStep {
    var step: ProbeStep
    var start: Double
    var end: Double
    var aimX: Double
    var aimY: Double
    var played: Bool
    var pointerBefore: (x: Double, y: Double)
    var pointerAfter: (x: Double, y: Double)
}

struct StepSummary {
    var step: ProbeStep
    var played: Bool
    var directTouches = 0
    var indirectTouches = 0
    var mouse = 0
    var mouseFromTouch = 0
    var mouseDowns = 0
    var rightDowns = 0
    var drags = 0
    var scrolls = 0
    var magnify = 0
    var rotate = 0
    var otherGestures = 0
    var tablet = 0
    var outsideWindows = 0
    var recognizers: [String] = []
    var displays: [UInt32] = []
    /// The nearest landing to the aim, in points; nil with nothing placed.
    var nearestMiss: Double?
    var pointerMoved = 0.0
    var senderPIDs: [Int] = []

    /// One verdict, the strongest thing that arrived.
    var verdict: Verdict {
        if !played { return .notPlayed }
        if directTouches > 0 { return .realTouches }
        if mouseFromTouch > 0 { return .mouseFromTouch }
        if tablet > 0 { return .tablet }
        if mouse > 0 || scrolls > 0 || magnify > 0 || rotate > 0 || otherGestures > 0 { return .mouse }
        if indirectTouches > 0 { return .indirectOnly }
        if outsideWindows > 0 { return .elsewhere }
        return .nothing
    }
}

enum Verdict: String {
    case realTouches = "REAL TOUCHES"
    case mouseFromTouch = "MOUSE FROM TOUCH"
    case tablet = "PEN (TABLET) EVENTS"
    case mouse = "MOUSE OR TRACKPAD EVENTS"
    case indirectOnly = "TRACKPAD TOUCHES ONLY"
    case elsewhere = "OUTSIDE THE PROBE"
    case nothing = "NOTHING"
    case notPlayed = "NOT PLAYED"

    var words: String {
        switch self {
        case .realTouches: return "the window's gesture recognizers got direct touches (NSTouch .direct): macOS took the device as a touch screen"
        case .mouseFromTouch: return "mouse events marked as coming from a touch (subtype touch), no direct touches: macOS's mouse emulation of a touch"
        case .tablet: return "pen (tablet) events: macOS took it as a pen tablet"
        case .mouse: return "plain mouse, scroll or trackpad gesture events, no touches: macOS took it as a pointing device"
        case .indirectOnly: return "indirect (trackpad) touches only"
        case .elsewhere: return "events arrived, but only outside the probe's windows"
        case .nothing: return "nothing reached the probe"
        case .notPlayed: return "not played (a pen has one tip, so no pinch)"
        }
    }
}

enum ProbeReport {
    /// Events after a step's last report that still belong to it (a click's up, a scroll's momentum).
    static let tail = 0.9

    static func summarize(_ played: PlayedStep, events: [ProbeEvent]) -> StepSummary {
        var s = StepSummary(step: played.step, played: played.played)
        let mine = events.filter { $0.t >= played.start - 0.02 && $0.t <= played.end + tail }
        var displays = Set<UInt32>(), recognizers = Set<String>(), pids = Set<Int>()
        for e in mine {
            if e.kind.hasPrefix("pointer.") { continue }    // entered and exited: where the pointer is, not input
            if !e.x.isNaN {
                let d = hypot(e.x - played.aimX, e.y - played.aimY)
                s.nearestMiss = min(s.nearestMiss ?? d, d)
                if e.displayID != 0 { displays.insert(e.displayID) }
            }
            if e.senderPID != 0 { pids.insert(e.senderPID) }
            // The local monitor and the window see the same events the view does: counted once, from the view or a
            // recognizer; the monitor's own count matters only for what the view never got (a direct touch, type 37).
            // What went to another app instead is counted apart, never as the probe's own.
            if e.source == .global { s.outsideWindows += 1; continue }
            let counted = e.source == .view || e.source == .recognizer || (e.source == .local && e.type == 37)
            guard counted else { continue }
            if e.kind.hasPrefix("touch.") || e.type == 37 {
                if e.touchType == "indirect" { s.indirectTouches += 1 } else { s.directTouches += 1 }
            } else if e.kind.hasPrefix("gesture.") {
                if e.kind.hasSuffix(".began") || e.kind.hasSuffix(".ended") { recognizers.insert(String(e.kind.dropFirst(8))) }
            } else if e.kind.hasPrefix("mouse.") || e.kind.hasPrefix("right.") || e.kind.hasPrefix("other.") {
                if e.subtype == 1 || e.subtype == 2 { s.tablet += 1; continue }
                s.mouse += 1
                if e.subtype == 3 { s.mouseFromTouch += 1 }
                if e.kind == "mouse.down" { s.mouseDowns += 1 }
                if e.kind == "right.down" { s.rightDowns += 1 }
                if e.kind.hasSuffix(".dragged") { s.drags += 1 }
            } else if e.kind.hasPrefix("tablet.") {
                s.tablet += 1
            } else if e.kind == "scroll" {
                s.scrolls += 1
            } else if e.kind == "magnify" {
                s.magnify += 1
            } else if e.kind == "rotate" {
                s.rotate += 1
            } else {
                s.otherGestures += 1
            }
        }
        s.displays = displays.sorted()
        s.recognizers = recognizers.sorted()
        s.senderPIDs = pids.sorted()
        s.pointerMoved = hypot(played.pointerAfter.x - played.pointerBefore.x, played.pointerAfter.y - played.pointerBefore.y)
        return s
    }

    static func stepLine(_ s: StepSummary) -> String {
        guard s.played else { return "  \(s.step.words): \(Verdict.notPlayed.rawValue)" }
        var parts: [String] = []
        if s.directTouches > 0 { parts.append("\(s.directTouches) direct touch updates") }
        if s.indirectTouches > 0 { parts.append("\(s.indirectTouches) indirect touch updates") }
        if s.mouse > 0 {
            parts.append("\(s.mouse) mouse events (\(s.mouseDowns) left down, \(s.rightDowns) right down, \(s.drags) drags; \(s.mouseFromTouch) marked touch)")
        }
        if s.scrolls > 0 { parts.append("\(s.scrolls) scrolls") }
        if s.magnify + s.rotate > 0 { parts.append("\(s.magnify) magnify, \(s.rotate) rotate") }
        if s.otherGestures > 0 { parts.append("\(s.otherGestures) other gesture events") }
        if s.tablet > 0 { parts.append("\(s.tablet) tablet events") }
        if s.outsideWindows > 0 { parts.append("\(s.outsideWindows) outside the probe") }
        if !s.recognizers.isEmpty { parts.append("recognizers: " + s.recognizers.joined(separator: ", ")) }
        if !s.displays.isEmpty { parts.append("on display " + s.displays.map { String($0) }.joined(separator: ", ")) }
        if let m = s.nearestMiss { parts.append(String(format: "nearest %.0f pt from the aim", m)) }
        parts.append(String(format: "pointer moved %.0f pt", s.pointerMoved))
        return "  \(s.step.words): \(s.verdict.rawValue). " + parts.joined(separator: "; ")
    }

    /// What one trial's steps mean together, for a person.
    static func trialVerdict(_ steps: [StepSummary]) -> Verdict {
        let order: [Verdict] = [.realTouches, .mouseFromTouch, .tablet, .mouse, .indirectOnly, .elsewhere, .nothing]
        let seen = Set(steps.filter(\.played).map(\.verdict))
        return order.first { seen.contains($0) } ?? .nothing
    }

    /// What the whole run means for Sill (docs/native-touch-plan.md's route B), from each touchscreen trial's verdict
    /// and whether its events stayed on the display it was meant for.
    static func meaning(touchscreenTrials: [(display: String, created: Bool, verdict: Verdict, onTarget: Bool)]) -> [String] {
        if touchscreenTrials.isEmpty { return ["No touchscreen trial ran."] }
        if touchscreenTrials.allSatisfy({ !$0.created }) {
            return ["macOS made no virtual device at all: the signature lacks the HID Virtual Device entitlement or its profile (README, \"Signing\"). Fix that and run again; nothing about touch is known yet."]
        }
        var out: [String] = []
        let real = touchscreenTrials.filter { $0.verdict == .realTouches }
        if real.isEmpty {
            let emulated = touchscreenTrials.contains { $0.verdict == .mouseFromTouch || $0.verdict == .mouse }
            out.append(emulated
                ? "Route B gives nothing route E doesn't: macOS turned the virtual touchscreen into pointer events, which Sill already posts. Build Touch Screen mode on route E."
                : "Route B is closed on this macOS: a virtual touchscreen reached no app. Build Touch Screen mode on route E.")
        } else {
            for t in real {
                out.append(t.onTarget
                    ? "Route B works on \(t.display): real touches landed where they were aimed."
                    : "Real touches arrived for \(t.display), but not where they were aimed: macOS maps the device to another display (see the trial).")
            }
            let missed = touchscreenTrials.filter { $0.created && $0.verdict != .realTouches }
            for t in missed { out.append("No real touches on \(t.display) (\(t.verdict.rawValue)).") }
        }
        return out
    }
}
