import Foundation
import CoreMedia

/// HEVCEncoder's frames on their way into VideoToolbox, kept apart from VideoToolbox itself: the
/// one frame inside it, the one-slot mailbox behind it (a newer frame replaces a waiting one), the
/// watchdog's clock, and what the next frame to go in carries (a timestamp later than the last
/// one's, a requested keyframe). No locking and no dispatching: HEVCEncoder keeps it under its
/// lock, makes the VideoToolbox calls and queues the hand-overs on its serial `encodeQueue`.
///
/// One frame inside at a time on the software encoder, and on the hardware encoder at ordinary rates: the next goes
/// in when the last came back. Two at once was measured against the hardware's slow state on 2026-09-25 and dropped
/// (CLAUDE.md, "The 33 fps plateau": the second waited a whole 29 ms turn inside for 8 more frames a second).
///
/// A second place (`limit` 2, 2026-12-22, docs/steps/2026-12-22-encoder-ready-rate.md): at 120 a second the hardware,
/// served one frame at a time, settles at about 10.6 ms a frame where 8.3 are there, because it paces itself to the
/// rate it sees and one inside shows it only its own; frames drop, it sees fewer, and it stays there (94 of 120 at
/// 3024×1898; half the capture when the frames' own timestamps are irregular). With a second frame let in at the
/// capture's cadence it sees the true rate and keeps its fast speed (8.2 ms: 120 of 120, measured through Sill's whole
/// pipeline). VideoToolbox still serves them one after the other, so the second place is open only while that pays:
/// `secondOpen`, which HEVCEncoder sets from the time frames take (EncoderSecondPlace), never in the slow state.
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
    }
    /// The frames let in and not yet back, oldest first: none while the place is free, never more than `limit`. A
    /// dead session never clears them.
    private(set) var insides: [Inside] = []
    /// The frame inside longest; nil while the place is free.
    var inside: Inside? { insides.first }
    /// The frame `id`, while it is inside.
    func inside(_ id: Int) -> Inside? { insides.first { $0.id == id } }
    /// Frames VideoToolbox may hold at once: one, or two for a session that may use the second place.
    let limit: Int
    /// The second place is open: a frame that finds one inside goes in beside it. HEVCEncoder's to set, and only
    /// ever true while `limit` is 2; closed, the mailbox is the one-inside mailbox to the letter.
    var secondOpen = false
    /// How many may be inside now.
    private var places: Int { secondOpen ? limit : 1 }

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
        if insides.count < places { return .goesIn(id: letIn(now: now)) }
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

    /// VideoToolbox let go of frame `id`: its output came, or the encode call refused it. A frame still inside behind
    /// it is served only from now on (VideoToolbox takes them one after the other), so its clock starts again: the
    /// watchdog times a frame's own turn, and so does whoever reads how long frames take.
    mutating func returned(_ id: Int, now: CFTimeInterval) -> Return {
        guard !dead else { return .late }
        guard let i = insides.firstIndex(where: { $0.id == id }) else { return .duplicate }
        insides.remove(at: i)
        for j in insides.indices where insides[j].handed { insides[j].since = now }
        guard insides.count < places, let frame = waiting else { return .freed }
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
