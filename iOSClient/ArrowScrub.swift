import Foundation
import CoreGraphics
import StreamProtocol

/// An arrow goes down as the finger lands, just as in HeldCap. The Mac repeats it until the finger
/// lifts or slides far enough to take over. The slide keeps the modifiers the arrow went down with,
/// even though that down spent the latch. The software keyboard's space bar starts with the slide
/// alone, so only a slide that moves the cursor uses a latch.
struct ArrowScrub {
    /// Settings › This iPad (This iPhone) › Keys. This device's own, on unless turned off.
    static let switchKey = "Sill.arrowScrub"
    static let defaultOn = true

    /// Read the panel's Bool and a launch argument's "0" or "1" as @AppStorage does.
    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: switchKey) == nil ? defaultOn : defaults.bool(forKey: switchKey)
    }

    enum Copy {
        static let title = String(localized: "Slide to Move the Cursor")
        static let footnote = String(localized: "Slide across the arrow keys in the full key row, or hold the space bar and slide to move the Mac’s text cursor.")
    }

    static let leftUsage: UInt16  = 0x50
    static let rightUsage: UInt16 = 0x4F
    static let downUsage: UInt16  = 0x51
    static let upUsage: UInt16    = 0x52

    /// Finger travel (points) that switches a press on an arrow cap into continuous cursor scrubbing.
    static let dragThreshold: CGFloat = 8.0
    /// Minimum time delta (seconds) for speed calculation (one 120 Hz ProMotion frame).
    static let minSampleInterval: Double = 1.0 / 120.0
    /// Horizontal points per character step at slow, medium and fast finger speeds.
    static let slowStepX: CGFloat = 8.0
    static let mediumStepX: CGFloat = 5.0
    static let fastStepX: CGFloat = 2.8
    /// Vertical points per line step.
    static let stepY: CGFloat = 16.0
    /// Speed thresholds (points/second) for horizontal acceleration.
    static let mediumSpeed: CGFloat = 240.0
    static let fastSpeed: CGFloat = 520.0
    /// Cross-axis dominance ratio above which the minor axis delta and remainder are dampened.
    static let axisLockRatio: CGFloat = 1.3
    static let minorAxisDecay: CGFloat = 0.25
    /// Maximum total arrow presses emitted from a single update across both axes combined.
    static let maxStepsPerUpdate = 8

    struct StepResult: Equatable {
        var events: [InputEvent] = []
        var ticks: Int = 0
        var spendsLatch: Bool = false
    }

    private enum Phase: Equatable {
        case idle
        case holding(UInt16)
        case scrubbing(floating: Bool)
    }

    private var phase: Phase = .idle
    private var capturedLatched: KeyModifiers = []
    private var last = CGPoint.zero
    private var lastAt = 0.0
    private var accumX: CGFloat = 0
    private var accumY: CGFloat = 0
    private var stepped = false

    var isActive: Bool { phase != .idle }
    var isScrubbing: Bool {
        if case .scrubbing = phase { return true }
        return false
    }

    /// A second finger's cap lets the first one up before its own key goes down.
    mutating func begin(cap: UInt16, at point: CGPoint, time: Double, latched: KeyModifiers) -> StepResult {
        var result = cancel()
        phase = .holding(cap)
        capturedLatched = latched
        last = point
        lastAt = time
        result.events += KeyChord.down(cap, with: latched)
        result.spendsLatch = result.spendsLatch || !latched.isEmpty
        return result
    }

    /// The space bar's floating cursor has no key to press or threshold to cross.
    mutating func beginFloating(at point: CGPoint, time: Double, latched: KeyModifiers) -> StepResult {
        let result = cancel()
        phase = .scrubbing(floating: true)
        capturedLatched = latched
        last = point
        lastAt = time
        return result
    }

    mutating func move(to point: CGPoint, time: Double) -> StepResult {
        guard isActive else { return StepResult() }
        var ddx = point.x - last.x
        var ddy = point.y - last.y
        let travel = hypot(ddx, ddy)
        var events: [InputEvent] = []
        if case .holding(let cap) = phase {
            guard travel >= Self.dragThreshold else { return StepResult() }
            events = KeyChord.up(cap, with: capturedLatched)
            phase = .scrubbing(floating: false)
            // Measure speed over the whole sample, but count only travel beyond the threshold.
            // A finger just reaching it lets the key up. A flick keeps the rest of that same move.
            let beyond = (travel - Self.dragThreshold) / travel
            ddx *= beyond
            ddy *= beyond
        }
        let dt = max(time - lastAt, Self.minSampleInterval)
        let speed = travel / CGFloat(dt)
        last = point
        lastAt = time

        if abs(ddx) > abs(ddy) * Self.axisLockRatio {
            accumX += ddx
            accumY = (accumY + ddy) * Self.minorAxisDecay
        } else if abs(ddy) > abs(ddx) * Self.axisLockRatio {
            accumY += ddy
            accumX = (accumX + ddx) * Self.minorAxisDecay
        } else {
            accumX += ddx
            accumY += ddy
        }

        let unitX: CGFloat
        if speed >= Self.fastSpeed {
            unitX = Self.fastStepX
        } else if speed >= Self.mediumSpeed {
            unitX = Self.mediumStepX
        } else {
            unitX = Self.slowStepX
        }

        var rawX = Int((accumX / unitX).rounded(.towardZero))
        var rawY = Int((accumY / Self.stepY).rounded(.towardZero))

        if rawX != 0 { accumX -= CGFloat(rawX) * unitX }
        if rawY != 0 { accumY -= CGFloat(rawY) * Self.stepY }

        if abs(rawY) > abs(rawX) {
            rawY = min(max(rawY, -Self.maxStepsPerUpdate), Self.maxStepsPerUpdate)
            let rem = Self.maxStepsPerUpdate - abs(rawY)
            rawX = min(max(rawX, -rem), rem)
        } else {
            rawX = min(max(rawX, -Self.maxStepsPerUpdate), Self.maxStepsPerUpdate)
            let rem = Self.maxStepsPerUpdate - abs(rawX)
            rawY = min(max(rawY, -rem), rem)
        }

        if rawX != 0 {
            let usage = rawX > 0 ? Self.rightUsage : Self.leftUsage
            for _ in 0..<abs(rawX) {
                events += KeyChord.press(usage, with: capturedLatched)
            }
        }
        if rawY != 0 {
            let usage = rawY > 0 ? Self.downUsage : Self.upUsage
            for _ in 0..<abs(rawY) {
                events += KeyChord.press(usage, with: capturedLatched)
            }
        }
        let ticks = abs(rawX) + abs(rawY)
        if ticks > 0 { stepped = true }
        return StepResult(events: events, ticks: ticks)
    }

    /// UIKit can deliver the last part of a slide with the lift.
    mutating func end(at point: CGPoint? = nil, time: Double) -> StepResult {
        var result = point.map { move(to: $0, time: time) } ?? StepResult()
        if case .holding(let cap) = phase {
            result.events += KeyChord.up(cap, with: capturedLatched)
        }
        result.spendsLatch = phase == .scrubbing(floating: true) && stepped && !capturedLatched.isEmpty
        self = ArrowScrub()
        return result
    }

    /// An interruption ends the touch where it was, releasing any held chord.
    mutating func cancel() -> StepResult { end(time: lastAt) }
}
