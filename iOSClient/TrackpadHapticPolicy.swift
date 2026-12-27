import Foundation

/// Pure policy for Sill's trackpad and keyboard haptic feedback.
///
/// Maps each discrete tactile event (clicks, drags, gestures, keys, and modifier locks) to a
/// generator style and scaled intensity, honoring the user's on/off toggle and strength preference.
/// Kept Foundation-only so macOS standalone checks can compile and verify it directly.
enum TrackpadHapticPolicy {
    /// UserDefaults key for whether trackpad haptics are enabled (`Bool`, default `true`).
    static let enabledKey = "Sill.trackpadHaptics"

    /// UserDefaults key for the haptic strength (`String`, default `"medium"`).
    static let strengthKey = "Sill.trackpadHapticStrength"

    /// Default value when `enabledKey` has not been written yet.
    static let defaultEnabled = true

    /// Default raw value when `strengthKey` has not been written yet.
    static let defaultStrengthRaw = Strength.medium.rawValue

    /// Valid intensity range accepted by UIKit impact generators.
    static let intensityRange: ClosedRange<Double> = 0.1...1.0

    /// User-selectable haptic strength levels.
    enum Strength: String, CaseIterable, Equatable, Sendable {
        case light
        case medium
        case firm

        var label: String {
            switch self {
            case .light: return "Light"
            case .medium: return "Medium"
            case .firm: return "Firm"
            }
        }

        var scale: Double {
            switch self {
            case .light: return 0.70
            case .medium: return 1.0
            case .firm: return 1.25
            }
        }

        /// Parses a stored raw value, defaulting to `.medium` when missing or unrecognized.
        static func stored(_ raw: String?) -> Strength {
            guard let raw, let value = Strength(rawValue: raw) else { return .medium }
            return value
        }
    }

    /// Discrete trackpad and input events that produce tactile feedback.
    enum Event: Equatable, CaseIterable, Sendable {
        case leftClick
        case rightClick
        case dragEngage
        case dragRelease
        case gestureCommit
        case keyTap
        case modifierLock
    }

    /// Abstract UIKit feedback generator style.
    enum GeneratorStyle: Equatable, Sendable {
        case heavy
        case rigid
        case medium
        case light
        case soft
        case selection
    }

    /// Resolved tactile feedback to play on a supported device.
    struct Feedback: Equatable, Sendable {
        let style: GeneratorStyle
        let intensity: Double
        /// Core Haptics sharpness (0…1); higher feels crisper like a Force Touch click.
        let sharpness: Double
        /// Optional second micro-pulse delay (seconds) for Force Touch / right-click distinction.
        let secondPulseDelay: Double?

        init(style: GeneratorStyle, intensity: Double, sharpness: Double = 0.85, secondPulseDelay: Double? = nil) {
            self.style = style
            self.intensity = TrackpadHapticPolicy.clamp(intensity)
            self.sharpness = min(1.0, max(0.0, sharpness))
            self.secondPulseDelay = secondPulseDelay
        }
    }

    /// Settings UI copy in Sill's concise voice.
    enum Copy {
        static let sectionTitle = "Haptics"
        static let toggleTitle = "Trackpad Haptics"
        static let strengthTitle = "Strength"
        static let footnote = "Subtle taps for clicks, drags, gestures, and keys. Quiet while moving or scrolling."
    }

    /// Interprets a stored `UserDefaults` object for `enabledKey` (`nil` defaults to `true`).
    static func enabled(stored: Any?) -> Bool {
        if let flag = stored as? Bool { return flag }
        return defaultEnabled
    }

    /// Clamps an intensity value into `intensityRange` (`0.1...1.0`).
    static func clamp(_ intensity: Double) -> Double {
        min(intensityRange.upperBound, max(intensityRange.lowerBound, intensity))
    }

    /// Resolves the tactile feedback for an event under the current preference state.
    /// Returns `nil` when haptics are disabled.
    static func feedback(for event: Event, enabled: Bool, strength: Strength) -> Feedback? {
        guard enabled else { return nil }
        let style: GeneratorStyle
        let base: Double
        let sharpness: Double
        var secondPulse: Double? = nil
        switch event {
        case .leftClick:
            style = .heavy; base = 1.0; sharpness = 1.0
            if strength != .light { secondPulse = 0.018 }
        case .rightClick:
            style = .rigid; base = 0.95; sharpness = 0.85
            secondPulse = 0.032
        case .dragEngage:
            style = .heavy; base = 1.0; sharpness = 1.0
            secondPulse = 0.016
        case .dragRelease:
            style = .rigid; base = 0.85; sharpness = 0.70
        case .gestureCommit:
            style = .heavy; base = 0.95; sharpness = 0.90
        case .keyTap:
            style = .rigid; base = 0.80; sharpness = 0.90
        case .modifierLock:
            style = .heavy; base = 1.0; sharpness = 0.95
            secondPulse = 0.020
        }
        return Feedback(style: style, intensity: base * strength.scale, sharpness: sharpness, secondPulseDelay: secondPulse)
    }
}
