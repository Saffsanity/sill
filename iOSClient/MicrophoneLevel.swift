import Accelerate
import Foundation

/// How loud this device's microphone is, for Stats for Nerds' meter (docs/stats-plan.md, "The microphone"; Noah,
/// 2026-12-22: "would love to add a microphone visualization as well if that feature is enabled"). A capture buffer (about
/// 100 ms) becomes five levels of 20 ms each, 0 (as quiet as a still room) to 1 (as loud as speech gets), even in decibels as
/// the ear hears it. Only numbers for a drawing: no sample is kept, stored, copied or sent.
///
/// Pure: Foundation and Accelerate, checked with Stats for Nerds (Tests/checks/stats-for-nerds). MicrophoneMeter.swift runs
/// it, only while the meter is on screen, and draws it.
enum MicrophoneLevel {
    /// Levels a capture buffer gives.
    static let slices = 5
    /// The meter's ends, in decibels below full scale: a still room through iOS's voice processing, and loud speech close by.
    static let floor: Float = -60
    static let ceiling: Float = -10

    /// 0 to 1 for the root mean square of some samples (full scale 1).
    static func level(rms: Float) -> Float {
        guard rms.isFinite, rms > 0 else { return 0 }
        let decibels = 20 * log10(rms)
        return min(1, max(0, (decibels - floor) / (ceiling - floor)))
    }

    /// A buffer's levels, oldest first: `count` equal parts of it (the last takes what is left over). None for no samples;
    /// one a sample for a buffer shorter than that.
    static func levels(_ samples: [Float], count: Int = slices) -> [Float] {
        guard !samples.isEmpty, count > 0 else { return [] }
        let parts = min(count, samples.count), size = samples.count / parts
        return samples.withUnsafeBufferPointer { all in
            (0..<parts).map { i in
                let from = i * size, length = i == parts - 1 ? all.count - from : size
                var rms: Float = 0
                vDSP_rmsqv(all.baseAddress! + from, 1, &rms, vDSP_Length(length))
                return level(rms: rms)
            }
        }
    }

    /// The last `count` levels with a buffer's added, nothing heard before them.
    static func history(_ old: [Float], adding new: [Float], count: Int) -> [Float] {
        let all = (old + new).suffix(count)
        return Array(repeating: 0, count: max(0, count - all.count)) + all
    }

    /// The loudest lately: it stands for `hold` seconds, then falls `fall` of the meter a second, never under the level now.
    struct Peak: Equatable {
        static let hold = 1.0
        static let fall: Float = 0.8
        private(set) var value: Float = 0
        private var held = 0.0
        init() {}

        /// `level` came, `seconds` after the last.
        mutating func hear(_ level: Float, after seconds: Double) {
            if level >= value { value = level; held = 0; return }
            held += seconds
            if held > Self.hold { value = max(level, value - Self.fall * Float(min(seconds, held - Self.hold))) }
        }
    }

    /// Packets a second over the last seconds counted (each its packets and how long it was): a buffer brings ten at once, so
    /// one second alone reads 90 or 110. Nil before any time has passed.
    static func rate(_ seconds: [(packets: Int, length: Double)]) -> Int? {
        let time = seconds.reduce(0) { $0 + $1.length }
        guard time > 0 else { return nil }
        return Int((Double(seconds.reduce(0) { $0 + $1.packets }) / time).rounded())
    }
}
