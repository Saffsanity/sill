import Foundation

/// When the Mac's sound is not even captured (docs/audio-plan.md, "Nobody hears it: the capture stops"): Send Audio is on and
/// devices that play the sound are connected, but none hears it now, each of them muted or away (kind 65, DeviceTakes). It
/// went on being captured, some 50 buffers a second, and thrown away.
///
/// - A device hears the sound while it plays it and takes it (`heard`). With none that plays it there is nothing to rest:
///   that stop is the coordinator's own, at once (`audioKey`).
/// - Nobody hears it for `grace` seconds: the capture stops (`rests`). A quick mute and unmute costs nothing.
/// - One hears it again: the capture starts again at once, as any other start does (`AudioPipeline.follow`: a start that
///   fails is tried again by `AudioSourceRule`), never while the picture is being started (`StreamCoordinator.audioIdleLook`).
///
/// Pure (Tests/checks/audio-idle). Times are the host clock's seconds, which stand still while the Mac sleeps.
struct AudioIdle: Equatable {
    /// Nobody hears it for this long, then no capture.
    static let grace: TimeInterval = 5

    /// When the last device that heard it stopped; nil while one does.
    private var unheardSince: TimeInterval?

    /// `hearing` of the `playing` connected devices that play the sound take it now. With none that plays it, not unheard.
    static func heard(playing: Int, hearing: Int) -> Bool { playing == 0 || hearing > 0 }

    /// A device hears it now, or none does. Said twice, the first counts.
    mutating func heard(_ on: Bool, at now: TimeInterval) {
        if on { unheardSince = nil } else if unheardSince == nil { unheardSince = now }
    }

    /// Nothing is captured now.
    func rests(at now: TimeInterval) -> Bool { unheardSince.map { now - $0 >= Self.grace } ?? false }

    /// How long until the capture rests: nil while a device hears the sound, and once it rests.
    func restsIn(at now: TimeInterval) -> TimeInterval? {
        guard let unheardSince, !rests(at: now) else { return nil }
        return Self.grace - max(0, now - unheardSince)
    }
}
