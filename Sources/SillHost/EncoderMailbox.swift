import Foundation
import CoreMedia

/// HEVCEncoder's frames on their way into VideoToolbox, kept apart from VideoToolbox itself: the
/// one frame inside it, the one-slot mailbox behind it (a newer frame replaces a waiting one), the
/// watchdog's clock, and what the next frame to go in carries (a timestamp later than the last
/// one's, a requested keyframe). No locking and no dispatching: HEVCEncoder keeps it under its
/// lock, makes the VideoToolbox calls and queues the hand-overs on its serial `encodeQueue`.
///
/// One frame inside at a time on the software encoder, and on the hardware encoder at ordinary rates: the next goes
/// in when the last came back. A hardware session at a high rate has a second place (`limit` 2, 2026-12-22;
/// EncoderSecondPlace says which sessions and why): a frame that finds one inside goes in beside it, so the encoder
/// sees the capture's rhythm, not its own. VideoToolbox serves the two one after the other. In the hardware's slow
/// state two at once gained little for a whole turn of waiting (2026-09-25, "The 33 fps plateau"): that state is
/// cured by a new session (EncoderSlowState), with one place or two.
///
/// Foundation and CoreMedia only, so it is checked on its own with swiftc against a stand-in for
/// VideoToolbox that returns frames after programmable delays, in virtual time
/// (`Tests/checks/encoder-mailbox`, which CI runs).
struct EncoderMailbox<Frame> {
    /// The frame let in and not yet back.
    struct Inside: Equatable {
        let id: Int
        /// When its watchdog clock started: when it was let in, and again when `submit` handed it
        /// to VideoToolbox.
        var since: CFTimeInterval
        /// `submit` has handed it to VideoToolbox. Until then it is on `encodeQueue`, and once the
        /// session is dead it never goes in.
        var handed: Bool
        /// VideoToolbox answered it with an error (`failed`).
        var failed = false
    }
    /// The frames let in and not yet back, oldest first: none while the place is free, never more than `limit`. A
    /// dead session never clears them.
    private(set) var insides: [Inside] = []
    /// The frame inside longest; nil while the place is free.
    var inside: Inside? { insides.first }
    /// The frame `id`, while it is inside.
    func inside(_ id: Int) -> Inside? { insides.first { $0.id == id } }
    /// Frames VideoToolbox may hold at once: one, or two for a session with the second place.
    let limit: Int

    init(limit: Int = 1) { self.limit = min(2, max(1, limit)) }
    /// The newest frame that found the place taken.
    private(set) var waiting: Frame?
    /// The watchdog gave up on this session, or its owner did: nothing goes in or out any more.
    private(set) var dead = false
    /// The last timestamp handed to VideoToolbox. Timestamps never go backwards (frame reordering
    /// is off): see `handOver`.
    private(set) var lastPTS: CMTime = .invalid
    /// The next frame to go in becomes a keyframe.
    var keyframeRequested = false
    /// Frames VideoToolbox answered with an error, one after another, and when the first of them came back: none
    /// encoded since, and none dropped for the rate cap, which is a session at work.
    private(set) var failures = 0
    private(set) var failingSince: CFTimeInterval?
    /// The last id given out: 1 for the first frame let in, 2 for the next, and so on.
    private var lastID = 0

    enum Admission: Equatable {
        /// Let in as frame `id`: hand it to VideoToolbox (`handOver`, then the encode call).
        case goesIn(id: Int)
        /// The place is taken: it waits in the mailbox. `replaced`: it pushed out an older waiting
        /// frame, which is dropped (the newer frame wins).
        case waits(replaced: Bool)
        /// The session is dead: dropped.
        case dropped
    }

    /// A new frame, from the capture or a keyframe's re-encode.
    mutating func admit(_ frame: Frame, now: CFTimeInterval) -> Admission {
        guard !dead else { return .dropped }
        if insides.count < limit { return .goesIn(id: letIn(now: now)) }
        let replaced = waiting != nil
        waiting = frame
        return .waits(replaced: replaced)
    }

    private mutating func letIn(now: CFTimeInterval) -> Int {
        lastID += 1
        insides.append(Inside(id: lastID, since: now, handed: false))
        return lastID
    }

    struct HandOver: Equatable {
        let pts: CMTime
        let keyframe: Bool
        /// The frame's own timestamp was not later than the last one handed over.
        let ptsFixed: Bool
    }

    /// `submit`, on the serial `encodeQueue`, is about to hand frame `id` to VideoToolbox: its
    /// clock starts again, its timestamp is made later than the last one handed over (a keyframe's
    /// re-encode is stamped just after the last frame that went in, and a frame let in before it
    /// may go in first), and a requested keyframe goes with it. Nil when the session died after
    /// the frame was let in.
    mutating func handOver(_ id: Int, pts requested: CMTime, now: CFTimeInterval) -> HandOver? {
        guard !dead else { return nil }
        if let i = insides.firstIndex(where: { $0.id == id }) { insides[i] = Inside(id: id, since: now, handed: true) }
        var pts = requested
        var fixed = false
        if lastPTS.isValid, CMTimeCompare(pts, lastPTS) <= 0 {
            pts = CMTimeAdd(lastPTS, CMTime(value: 1, timescale: 1000))
            fixed = true
        }
        lastPTS = pts
        let keyframe = keyframeRequested
        keyframeRequested = false
        return HandOver(pts: pts, keyframe: keyframe, ptsFixed: fixed)
    }

    enum Return {
        /// The session is dead: its late output must never be forwarded (its devices have moved on
        /// to a new session, with a new size and new parameter sets).
        case late
        /// A second notice for a frame already back (an error status and a handler call for the
        /// same frame): nothing is freed twice.
        case duplicate
        /// The place is free.
        case freed
        /// The waiting frame takes the place as frame `id`: hand it to VideoToolbox.
        case next(Frame, id: Int)
    }

    /// Frame `id` is coming back (`returned`, next) with an error: neither encoded nor merely dropped, which has none.
    mutating func failed(_ id: Int) { if let i = insides.firstIndex(where: { $0.id == id }) { insides[i].failed = true } }

    /// VideoToolbox let go of frame `id`: its output came, or the encode call refused it. A frame still inside behind
    /// it is served only from now on (VideoToolbox takes them one after the other), so its clock starts again: the
    /// watchdog times a frame's own turn, and so does whoever reads how long frames take.
    mutating func returned(_ id: Int, now: CFTimeInterval) -> Return {
        guard !dead else { return .late }
        guard let i = insides.firstIndex(where: { $0.id == id }) else { return .duplicate }
        let failed = insides.remove(at: i).failed
        failures = failed ? failures + 1 : 0
        failingSince = failed ? failingSince ?? now : nil
        for j in insides.indices where insides[j].handed { insides[j].since = now }
        guard insides.count < limit, let frame = waiting else { return .freed }
        waiting = nil
        return .next(frame, id: letIn(now: now))
    }

    /// A frame is on its way to VideoToolbox: let in and not handed over yet (on `encodeQueue`), or
    /// waiting in the mailbox. The next hand-over then carries a requested keyframe, with no
    /// re-encode needed (HEVCEncoder.keyframeCheck).
    var frameOnItsWay: Bool { waiting != nil || insides.contains { !$0.handed } }

    /// The watchdog: true, once, when the frame inside has been there more than `after` seconds
    /// by its clock without coming back. The session is dead from then on.
    mutating func giveUpIfHung(now: CFTimeInterval, after: CFTimeInterval) -> Bool {
        guard !dead, let inside, now - inside.since > after else { return false }
        giveUp()
        return true
    }

    /// The watchdog's other half: true, once, when the session has answered with errors alone for more than `after`
    /// seconds, three frames at least. Each comes back at once, so none is ever inside long enough for
    /// `giveUpIfHung`: until 2026-12-30 a session that had become invalid kept the last picture on the devices
    /// for good.
    mutating func giveUpIfFailing(now: CFTimeInterval, after: CFTimeInterval) -> Bool {
        guard !dead, failures >= 3, let failingSince, now - failingSince > after else { return false }
        giveUp()
        return true
    }

    /// The last frame came back with an error, nothing is inside and nothing waits: on a still window nothing
    /// would ask the session again, and what that frame showed would be missing.
    var wantsAnotherTry: Bool { !dead && failures > 0 && insides.isEmpty && waiting == nil }

    /// Nothing more goes in, and the waiting frame is dropped. True when a frame is still inside
    /// VideoToolbox (handed over and not back); a frame still on `encodeQueue` never goes in now.
    @discardableResult
    mutating func giveUp() -> Bool {
        dead = true; waiting = nil
        return insides.contains { $0.handed }
    }

    enum Teardown: Equatable {
        /// Nothing to wait for: invalidate the session.
        case idle
        /// A live session with a frame let in: let VideoToolbox finish it first.
        case drain
        /// Given up on with a frame inside VideoToolbox: never wait for it (a stuck encoder never
        /// lets go). Its clock started at `since`, when it was handed over.
        case stalled(since: CFTimeInterval)
    }

    /// What the session's teardown does (HEVCEncoder's deinit).
    var teardown: Teardown {
        guard !insides.isEmpty else { return .idle }
        guard dead else { return .drain }
        // The one handed over longest ago is the one a stuck encoder holds; frames not handed over never go in.
        return insides.first { $0.handed }.map { .stalled(since: $0.since) } ?? .idle
    }
}
