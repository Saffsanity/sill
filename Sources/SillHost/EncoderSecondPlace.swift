import Foundation

/// When a hardware session lets a second frame inside VideoToolbox beside the one being encoded (EncoderMailbox has
/// what it is for and the measurements). Pure: Foundation only.
enum EncoderSecondPlace {
    /// UserDefaults: "off" keeps every session at one frame inside, as every build before 2026-12-22.
    static let key = "Sill.encoderSecondPlace"

    /// From this stream rate on a session may use the second place. Below it the frame interval is longer than a
    /// frame takes even at the speed the hardware paces itself down to (16 ms at 57 a second, 2026-09-25), nothing
    /// drops, and a second frame inside could only wait.
    static let fromFPS = 90

    /// How many frames a new session may hold: two for a hardware session at a high rate unless switched off.
    static func limit(fps: Int, software: Bool, stored: String?) -> Int {
        (!software && fps >= fromFPS && stored != "off") ? 2 : 1
    }

    /// The frames looked back over, and how many of them it takes to judge.
    static let window = 24
    static let minJudged = 8

    /// A frame's own turn may take this many frame intervals at the median and the second place may be open. Fast, a
    /// frame takes under one interval (8.2 of 8.3 ms at 3024×1898, 120 a second); paced down with one inside, 1.27
    /// (10.6 ms), which the second place cures; in the slow state 3.5 (29 ms), where a second frame inside waits a
    /// whole turn for nothing and the session is replaced instead (EncoderSlowState).
    static let openUpTo = 1.5

    /// Open, the place pays while a frame's own turn stays within this many intervals: the hardware keeps up with the
    /// capture, and a frame that goes in beside another waits a moment, not a turn. Over it the hardware is simply
    /// too slow for this size at this rate (it serves one frame at a time), every frame waits behind another, and
    /// the place only adds a turn of latency: it closes and rests.
    static let paysUpTo = 1.15

    /// An open place closes for not paying only once it has not paid for this long without a break: the hardware
    /// takes a moment to find its speed, and a blip is not a state (a stream's fourth second has one: a judge that
    /// closed on 24 frames fell back to 80 to 90 a second there, 2026-12-22).
    static let trial: CFTimeInterval = 2

    /// How long a place that did not pay stays closed: this the first time, twice as long each time after, up to
    /// `longestRest`; back to this once it has paid for `paidFor` seconds.
    static let firstRest: CFTimeInterval = 20
    static let longestRest: CFTimeInterval = 320
    static let paidFor: CFTimeInterval = 10

    /// Whether a session's second place is open, from each frame's own turn as it comes back. A new session starts
    /// open: it starts fast.
    struct Judge: Equatable {
        private(set) var open = true
        private var turns: [CFTimeInterval] = []
        /// Since when an open place has not paid without a break.
        private var unpaidSince: CFTimeInterval?
        /// Closed for not paying: not before this.
        private var restUntil: CFTimeInterval = 0
        private var rest: CFTimeInterval = EncoderSecondPlace.firstRest
        /// Since when an open place has paid without a break.
        private var paidSince: CFTimeInterval?

        /// TEST ONLY (`rested`): a judge that starts closed and may open from then on, to time the hardware's
        /// recovery when the place opens under a session already paced down.
        init(closedUntil rested: CFTimeInterval? = nil) {
            if let rested { open = false; restUntil = rested }
        }

        private func median() -> CFTimeInterval { let sorted = turns.sorted(); return sorted[sorted.count / 2] }

        /// A frame came back after `turn` seconds of its own inside the encoder. Returns whether the place is open now.
        mutating func returned(turn: CFTimeInterval, now: CFTimeInterval, fps: Int) -> Bool {
            turns.append(turn)
            if turns.count > EncoderSecondPlace.window { turns.removeFirst(turns.count - EncoderSecondPlace.window) }
            guard fps > 0, turns.count >= EncoderSecondPlace.minJudged else { return open }
            let intervals = median() * Double(fps)
            if open {
                if intervals > EncoderSecondPlace.openUpTo {
                    // The slow state, or a stall: one at a time until frames are fast again. No rest: nothing was tried.
                    open = false; paidSince = nil; unpaidSince = nil; turns.removeAll()
                } else if intervals > EncoderSecondPlace.paysUpTo {
                    paidSince = nil
                    if unpaidSince == nil { unpaidSince = now }
                    if let unpaidSince, now - unpaidSince >= EncoderSecondPlace.trial {
                        open = false; self.unpaidSince = nil; turns.removeAll()
                        restUntil = now + rest
                        rest = min(rest * 2, EncoderSecondPlace.longestRest)
                    }
                } else {
                    unpaidSince = nil
                    if paidSince == nil { paidSince = now }
                    if let paidSince, now - paidSince >= EncoderSecondPlace.paidFor { rest = EncoderSecondPlace.firstRest }
                }
            } else if now >= restUntil, intervals <= EncoderSecondPlace.openUpTo {
                open = true; paidSince = nil; unpaidSince = nil; turns.removeAll()
            }
            return open
        }
    }
}
