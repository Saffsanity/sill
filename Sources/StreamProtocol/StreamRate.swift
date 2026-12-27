import Foundation

/// The stream's rate and its bits: what a Mac makes of the rates its devices ask for and of its own Frame Rate, and what
/// a rate costs in data. The Mac's pipeline runs by both (StreamCoordinator), and a device words what High Frame Rate
/// Away costs from the same rule (StreamFrameRate), so the numbers a person reads are the encoder's own.
///
/// Pure: Foundation only, checked in Tests/checks/away-rate.
public enum StreamRate {
    /// No stream is asked for less, whatever a device's viewport says.
    public static let least = 24
    /// What a device that has not said its rate counts as.
    public static let unsaid = 60

    /// The rate a Mac streams at: the fastest its devices ask for (`asked`, each one's viewport), and never more than the
    /// Mac's Frame Rate (`limit`), whoever asks and however it reaches the Mac.
    public static func stream(asked: some Collection<Int>, limit: Int) -> Int {
        min(limit, max(least, asked.max() ?? unsaid))
    }

    /// Bits a second the encoder aims for, and is held to in every second, at `fps`: a quality's bits are per 60 fps, and
    /// a faster stream gets proportionally more, so that each frame keeps its share. At 120 fps exactly twice as many.
    public static func bitrate(per60: Int, fps: Int) -> Int { per60 * fps / 60 }
}

/// The same rules by a second name, for the Mac's own module, where `StreamRate` is its ruling of what holds a stream's rate
/// (Sources/SillHost/StreamRate.swift). The two became neighbours on the 0.7.1 fixes test tree.
public typealias StreamBits = StreamRate
