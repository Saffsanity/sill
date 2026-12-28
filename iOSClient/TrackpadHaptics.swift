@preconcurrency import CoreHaptics
import UIKit

/// Force Touch–style Taptic Engine renderer backed by `TrackpadHapticPolicy`.
///
/// Uses Core Haptics (`CHHapticEngine`) for crisp, unmistakable transients (plus a subtle click-up
/// micro-pulse on Medium/Firm clicks and a double-tick on right-click) so tactile feedback feels
/// sharp even on larger chassis like iPhone Duo. Falls back seamlessly to `UIImpactFeedbackGenerator`
/// if the Core Haptics engine is unavailable or interrupted, and is a silent no-op on hardware
/// without a Taptic Engine.
///
/// One for the app (`shared`): a view's own would be made again with every update of the view, its engine with it.
@MainActor
final class TrackpadHaptics {
    static let shared = TrackpadHaptics()

    /// Whether this device's hardware supports haptic playback.
    static let hardwareSupported = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    private let defaults = UserDefaults.standard
    private var engine: CHHapticEngine?
    private var engineRunning = false
    private var engineStart: Task<Void, Never>?
    private var interruption = 0
    /// Each feedback's player, made as it first plays on the running engine: a click then only starts it.
    private var players: [TrackpadHapticPolicy.Feedback: CHHapticPatternPlayer] = [:]

    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)

    private init() {}

    private var isEnabled: Bool {
        TrackpadHapticPolicy.enabled(stored: defaults.object(forKey: TrackpadHapticPolicy.enabledKey))
    }

    private var currentStrength: TrackpadHapticPolicy.Strength {
        TrackpadHapticPolicy.Strength.stored(defaults.string(forKey: TrackpadHapticPolicy.strengthKey))
    }

    /// Spins up the Taptic Engine ahead of a touch stroke (typically called on `touchesBegan`).
    func prepare() {
        guard Self.hardwareSupported, isEnabled else { return }
        ensureEngine()
        heavy.prepare()
        rigid.prepare()
    }

    /// Plays the configured haptic feedback for `event`, or does nothing when disabled or unsupported.
    func play(_ event: TrackpadHapticPolicy.Event) {
        guard Self.hardwareSupported else { return }
        guard let feedback = TrackpadHapticPolicy.feedback(
            for: event,
            enabled: isEnabled,
            strength: currentStrength
        ) else {
            return
        }
        fire(feedback)
    }

    /// Plays a local `.leftClick` preview at `strength` without sending any input to the Mac.
    func preview(strength: TrackpadHapticPolicy.Strength) {
        guard Self.hardwareSupported else { return }
        guard let feedback = TrackpadHapticPolicy.feedback(
            for: .leftClick,
            enabled: true,
            strength: strength
        ) else {
            return
        }
        fire(feedback)
    }

    private func ensureEngine() {
        guard Self.hardwareSupported, !engineRunning, engineStart == nil else { return }
        // The pad calls prepare at touch-down. Creating or synchronously starting the engine there
        // can hold up the first motion packets even over USB.
        engineStart = Task { [weak self] in
            guard let self else { return }
            defer { self.engineStart = nil }
            if self.engine == nil {
                let created = await Task.detached(priority: .userInitiated) { try? CHHapticEngine() }.value
                guard let created else { return }
                self.install(created)
            }
            guard let engine = self.engine else { return }
            let interruption = self.interruption
            do {
                try await engine.start()
                self.engineRunning = self.interruption == interruption
            } catch {
                self.engineRunning = false
            }
        }
    }

    private func install(_ created: CHHapticEngine) {
        created.playsHapticsOnly = true
        // Idle, it stops by itself rather than run for as long as the app does; the next touch starts it again (`prepare`).
        created.isAutoShutdownEnabled = true
        created.stoppedHandler = { [weak self] _ in
            Task { @MainActor in self?.engineInterrupted() }
        }
        created.resetHandler = { [weak self] in
            Task { @MainActor in
                self?.engineInterrupted()
                if self?.isEnabled == true { self?.ensureEngine() }
            }
        }
        engine = created
    }

    private func engineInterrupted() {
        interruption += 1
        engineRunning = false
        players = [:]       // a reset engine's no longer play
    }

    private func fire(_ feedback: TrackpadHapticPolicy.Feedback) {
        ensureEngine()
        if let engine, engineRunning, playCoreHaptics(engine: engine, feedback: feedback) {
            // Layer a crisp UIKit heavy impact on Firm's clicks so maximum strength feels unmistakably solid.
            if feedback.reinforced {
                heavy.impactOccurred(intensity: 1.0)
            }
            return
        }
        fireUIKit(feedback)
    }

    private func playCoreHaptics(engine: CHHapticEngine, feedback: TrackpadHapticPolicy.Feedback) -> Bool {
        do {
            let player = try players[feedback] ?? engine.makePlayer(with: Self.pattern(feedback))
            players[feedback] = player
            try player.start(atTime: CHHapticTimeImmediate)
            return true
        } catch {
            engineRunning = false
            players = [:]
            return false
        }
    }

    private static func pattern(_ feedback: TrackpadHapticPolicy.Feedback) throws -> CHHapticPattern {
        let primaryIntensity = Float(feedback.intensity)
        let primarySharpness = Float(feedback.sharpness)
        var events: [CHHapticEvent] = [
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: primaryIntensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: primarySharpness)
                ],
                relativeTime: 0
            )
        ]
        // Subtle body pulse for Force Touch thump (especially noticeable on larger iPhone Duo chassis).
        events.append(
            CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: min(1.0, primaryIntensity * (feedback.reinforced ? 0.95 : 0.70))),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: max(0.3, primarySharpness * 0.65))
                ],
                relativeTime: 0,
                duration: feedback.reinforced ? 0.022 : 0.014
            )
        )
        if let delay = feedback.secondPulseDelay {
            events.append(
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: min(1.0, primaryIntensity * 0.85)),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: min(1.0, primarySharpness * 0.95))
                    ],
                    relativeTime: delay
                )
            )
        }
        return try CHHapticPattern(events: events, parameters: [])
    }

    private func fireUIKit(_ feedback: TrackpadHapticPolicy.Feedback) {
        let intensity = CGFloat(feedback.intensity)
        switch feedback.style {
        case .heavy:
            heavy.impactOccurred(intensity: intensity)
        case .rigid:
            rigid.impactOccurred(intensity: intensity)
        }
    }
}
