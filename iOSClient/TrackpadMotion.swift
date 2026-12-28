import CoreGraphics
import Foundation

// How a finger's motion on the trackpad becomes the pointer's: where a stroke starts to move it, Trackpad Only's Mac
// Tracking Speed, and how soon after a tap a stroke is a drag. Pure, checked in Tests/checks/pointer-presence with
// `TrackpadSpeed` (PointerPresence.swift), which multiplies it all.

/// Tap-drag's gap (Trackpad Only; `TrackpadStroke`): how soon after a tap a finger must land for its stroke to drag.
/// Shorter is stricter (fewer accidental drags); 0.3 s by default, adjustable in Settings.
enum TrackpadTapDrag {
    static let defaultsKey = "Sill.trackpadTapDragGap"
    static let range: ClosedRange<Double> = 0.15...0.9
    static let standard: Double = 0.3

    /// The stored gap, clamped to the slider's range; `standard` when unset or not a number.
    static func gap(_ raw: Any?) -> Double {
        guard let raw = raw as? NSNumber else { return standard }
        let value = raw.doubleValue
        guard value.isFinite else { return standard }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    static var current: Double { gap(UserDefaults.standard.object(forKey: defaultsKey)) }

    static func label(_ gap: Double) -> String { "\(Int((gap * 1000).rounded())) ms" }
}

/// What a stroke sends as it clears the tap's dead zone, the first points of travel, held back so a tap clicks without
/// moving the pointer first.
enum TrackpadStrokeStart: Equatable {
    /// Still within the dead zone: nothing yet.
    case waiting
    /// The pointer moves by all the travel since the finger landed.
    case moves(CGPoint)
    /// The pointer stays, and follows from here.
    case anchors

    /// How far a finger travels from where it landed before the pointer follows. Small enough to feel instant, big enough
    /// that a clean tap does not nudge the pointer.
    static let slop: CGFloat = 2

    /// `travel` since the finger landed. With a picture the pointer makes it up at once. Without one (Trackpad Only) it is
    /// dropped: a fast finger's first sample is 8 to 10 pt on, and all of it in one frame looked like the pointer jumping.
    static func after(_ travel: CGPoint, pictureless: Bool) -> TrackpadStrokeStart {
        guard hypot(travel.x, travel.y) > slop else { return .waiting }
        return pictureless ? .anchors : .moves(travel)
    }
}

/// Mac Tracking Speed (Trackpad Only, option): pointer acceleration in the shape of a Mac trackpad's. The curve is
/// Apple's parametric one (`HIDAccelCurves` of the AppleMultitouchTrackpad personality, evaluated as
/// IOHIDParametricAcceleration does; constants as the omarchy-macbookpro-m1-trackpad project verified them), its row for
/// tracking speed 1.0 (`com.apple.trackpad.scaling` = 1): `96 * f(v)` Mac points a second for a finger moving `v` inches a
/// second. It is fed a finger slower than the real one (`velocityScale`), so 1.0× is slower than the Mac's own trackpad.
struct TrackpadMacTracking {
    static let defaultsKey = "Sill.trackpadMacTracking"
    /// Display width in points when an older host does not report its own (13.6-inch MacBook Air's 1470).
    static let fallbackWidth: CGFloat = 1470
    /// Phone touch points per physical inch (Duo's 7.6-inch, 669x835-pt canvas is about 141 pt/in).
    static let pointsPerInch: CGFloat = 141
    /// The share of the finger's speed the curve is given, tuned by feel on the Duo, where the whole of it ran away in fast
    /// strokes. A slow finger then moves the pointer about 0.4 Mac points for each of its own, a fast one 2 and more.
    static let velocityScale: CGFloat = 0.65

    /// The smoothing of the finger's speed: the time in which it goes 63% of the way to a new one. Half the way in one
    /// sample at 120 Hz, and as long at any other rate.
    static let smoothing: TimeInterval = 0.012
    /// A stroke's first move counts at this share of its speed, so a quick first sample does not fling the pointer.
    static let startShare: CGFloat = 0.4
    /// A move's time when the one before it is not known: a sample at 120 Hz.
    static let assumedInterval: TimeInterval = 1.0 / 120
    /// No two samples of a finger are nearer than this, whatever their clocks say (touches come at 240 Hz at most).
    static let shortest: TimeInterval = 1.0 / 240

    // Apple's HIDAccelCurves row for tracking speed 1.0:
    // linear, parabolic, cubic gains, then the two tangent speeds (inches/s).
    private static let linear: CGFloat = 0.92
    private static let parabolic: CGFloat = 1.15
    private static let cubic: CGFloat = 0.18
    private static let tangent1: CGFloat = 7.0
    private static let tangent2: CGFloat = 16.0

    /// Smoothed finger speed, inches per second; nil until the stroke's first move.
    private var velocity: CGFloat?
    /// When the finger was last seen, on the touches' own clock.
    private var lastTime: TimeInterval?

    static var enabled: Bool { UserDefaults.standard.bool(forKey: defaultsKey) }

    /// A new stroke.
    mutating func reset() { velocity = nil; lastTime = nil }

    /// The finger was seen at `time` without moving the pointer (`TrackpadStrokeStart.anchors`): its next move is timed
    /// from here.
    mutating func anchor(at time: TimeInterval) { lastTime = time }

    /// Apple's three-segment curve: polynomial up to tangent1, its tangent line to tangent2, then square root.
    static func curve(_ speed: CGFloat) -> CGFloat {
        let x = max(0, speed)
        guard x > 0 else { return 0 }
        func polynomial(_ t: CGFloat) -> CGFloat {
            linear * t + pow(parabolic * t, 2) + pow(cubic * t, 3)
        }
        let slope = linear + 2 * tangent1 * parabolic * parabolic + 3 * tangent1 * tangent1 * pow(cubic, 3)
        let intercept = polynomial(tangent1) - slope * tangent1
        let y1 = slope * tangent2 + intercept
        let squareSlope = 2 * y1 * slope
        let squareIntercept = y1 * y1 - squareSlope * tangent2
        if x <= tangent1 { return polynomial(x) }
        if x <= tangent2 { return slope * x + intercept }
        return sqrt(squareSlope * x + squareIntercept)
    }

    /// Mac points per second for a finger speed in inches per second (`kCursorScale` 96).
    static func pointerSpeed(_ speed: CGFloat) -> CGFloat {
        96 * curve(speed)
    }

    /// One move as a fraction of the main display's width (the host's nudge unit). `time` is the touch's own, not the
    /// callback's, which a busy main thread delivers late. A long time since the last sample is a slow finger or a hitch,
    /// and the distance over it the finger's real speed in either. `scale` is the Trackpad Speed setting as a multiplier.
    mutating func step(dx: CGFloat, dy: CGFloat, at time: TimeInterval, displayWidth: CGFloat,
                       scale: TrackpadSpeed = .standard) -> CGPoint {
        let distance = hypot(dx, dy)
        guard distance > 0, distance.isFinite, displayWidth > 0 else { return .zero }
        let seconds = max(lastTime.map { time - $0 } ?? Self.assumedInterval, Self.shortest)
        lastTime = time
        let instant = distance / CGFloat(seconds) / Self.pointsPerInch
        let speed: CGFloat
        if let velocity {
            speed = velocity + (instant - velocity) * CGFloat(1 - exp(-seconds / Self.smoothing))
        } else {
            speed = instant * Self.startShare
        }
        velocity = speed
        let points = Self.pointerSpeed(speed * Self.velocityScale) * CGFloat(seconds) * CGFloat(scale.tenths) / 10
        let fraction = points / displayWidth
        return CGPoint(x: dx / distance * fraction, y: dy / distance * fraction)
    }
}
