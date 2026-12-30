import Foundation

/// When the Mac's sound is tried again on a device after its engine would not start (AudioOutput): soon while a route
/// settles, a headset just come or gone, then every `later` seconds for whatever lasts, a call that holds the sound, say.
/// Until 2026-12-30 one failed start was the end of the sound until Sill was left and opened again. The microphone's numbers
/// (DeviceMicrophone.Restarts and `Hold.lookEvery`).
///
/// Each wait only lifts the block; the sound's next packet makes the start. So a Mac that sends nothing, a muted device and
/// Sill in the background are never woken again for it: one moment, and no start.
public struct SoundTries: Equatable, Sendable {
    public static let settle = 0.1
    /// This many tries follow a failure at 0.1, 0.2, 0.4, 0.8 and 1.6 s; every later one comes `later` seconds on.
    public static let soon = 5
    public static let later = 15.0
    public private(set) var failures = 0

    public init() {}

    /// The engine did not start: how long to wait before it may be tried again.
    public mutating func failed() -> Double {
        failures += 1
        return failures <= Self.soon ? Self.settle * pow(2, Double(failures - 1)) : Self.later
    }

    /// It runs, or something says the sound may be free (Sill in front again, an interruption's end, Mute off, a new
    /// session): the next failure is a first one.
    public mutating func afresh() { failures = 0 }

    /// Whether this failure is worth a line: the first ones and then none, so a long call is not said every 15 s.
    public var says: Bool { failures <= Self.soon + 1 }
}
