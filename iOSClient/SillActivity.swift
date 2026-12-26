import ActivityKit
import AppIntents
import Foundation

// Sill's own Live Activity, in both targets: the app starts, changes and ends it (LiveActivityKeeper), the extension draws it
// (SillLiveActivity), and its button runs inside Sill.

struct SillActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var face: LiveFace
    }
}

/// What the card's button does, on the main thread. The app sets `stopMicrophone`; in the extension there is none and nothing
/// runs.
enum LiveActivityDoor {
    static var stopMicrophone: (() -> Void)?
}

/// Stop Microphone on the card: iOS runs it in Sill, without opening it; on a locked device only once the person has unlocked.
struct StopMicrophoneIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop Microphone"
    /// The card's own: no action of its own in Shortcuts or Spotlight.
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        LiveActivityDoor.stopMicrophone?()
        return .result()
    }
}
