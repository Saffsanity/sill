import CoreGraphics
import Foundation

// The pointer on the device (docs/pointer-visibility-plan.md §7). Noah, 2026-09-25: "When the Mac is
// controlling the mouse pointer, it should show the real mouse pointer on the desktop on Sill. When
// Sill is controlling the Mac, continue to hide the real pointer and only render the client side one
// in portrait mode when the trackpad is used." So the one sprite shows the Mac's pointer while the Mac
// (its own mouse or trackpad, or an app warping it) or another device moved it last, and this device's
// own only on the portrait trackpad. The Mac tells where its pointer is with kind 26 (MacPointer),
// sent to every device but the one moving it.
//
// Pure: Foundation and CoreGraphics only, so it is checked on its own with swiftc
// (Tests/checks/pointer-presence). Four parts:
// • PointerPresence (main): what the sprite shows, the trackpad's linger (Q1's flip), and the rules a
//   report from the Mac is judged by.
// • PointerFeedState (the network queue): who moved the pointer last as this device knows it, where
//   the Mac's pointer is, the anchor, what this device sent in the last 3 s, and a hand-over's
//   carry-over; PointerFeed keeps it under a lock for main to read.
// • PadCursor (the portrait pad): where a stroke, and a move after the Mac moved the pointer,
//   carry on from.
// • TouchMode (#178): Direct Touch or Trackpad on the picture, who takes what lands on the picture in
//   Trackpad mode, and the Settings panel's words.

/// What the device's one pointer sprite shows (§7.2):
///
///     Who moved the pointer last             Layout      The sprite
///     the Mac, or another device             any         the Mac's pointer while it is over the stream
///     this device, the on-screen trackpad    portrait    this device's own, until another input takes over (Q1)
///     this device, the on-screen trackpad    landscape   hidden
///     this device, the picture as a          any         this device's own, as the on-screen trackpad's in
///       trackpad (TouchMode.trackpad), or the            portrait (`portrait` is true then: TouchMode.showsPointer)
///       touch controller's trackpad
///     this device, a finger on the stream,   any         hidden
///       typing, a hardware key, the iPad's
///       own trackpad or mouse
///     the iPad's own trackpad or mouse,      any         this device's own, in place of iPadOS's pointer
///       with Use the Mac's Pointer on (#424)
///     this device, the Pencil                any         hidden (Q2)
///     this device, the Pencil hovering        any         this device's own while the Mac's cursor is an
///       as a pen (kind 29)                                app's own (a drawing app's brush outline);
///                                                         hidden over a standard cursor (Q2)
///
/// The last row is Hunter's (2026-10-14, docs/pencil-pressure-plan.md Q1): a Pencil hovering as a pen
/// shows a drawing app's brush preview under it, and still no arrow, I-beam or hand anywhere else, as
/// Q2 wants (the Mac says which, kind 50: `cursorIsAppOwn`). It hides as the tip lands (`.pencil`
/// again: a stroke draws nothing under the tip) until the next hover.
///
/// Nothing shows while nothing streams. The shape is kind 14's in every row. A value; main thread.
struct PointerPresence: Equatable {
    /// Who moved the pointer last: this device, or the Mac or another device.
    enum Control: Equatable { case here, elsewhere }
    /// What drew this device's own pointer.
    /// `mouse`: a mouse or trackpad connected to the iPad, with Use the Mac's Pointer on (MousePointer).
    enum Origin: Equatable { case trackpad, pencil, penHover, mouse, none }

    /// A new session: the Mac has the pointer until this device's first input (Q6).
    var control: Control = .elsewhere
    /// The Mac's position from the last fresh report that was over the stream (a fraction of the
    /// frame), and whether the last fresh report was.
    var mac: CGPoint?
    var macInside = false
    /// This device's own pointer (written only by StreamClient.setOwnPointer), and what drew it.
    var own: CGPoint?
    var origin: Origin = .none
    /// The laptop layout: inner or outer portrait.
    var portrait = false
    /// Something streams (`client.active != .none`).
    var streaming = false
    /// Q2: the Pencil draws no pointer, hovering or touching (the request, by its letter). True draws
    /// it again, in any layout (the harness's `-SillPencilPointer 1`).
    var pencilShowsPointer = PointerPresence.pencilShowsPointerByDefault
    /// The Mac's current cursor is an app's own, not one of macOS's standard ones (kind 50 said
    /// `standard: false` for the kind 14 that made it the shape). False when nothing said so (a Mac
    /// from before kind 50): a hovering Pencil then shows nothing, as Q2 has it.
    var cursorIsAppOwn = false
    /// Q1: the trackpad's pointer stays until another input takes over: in the laptop layout it is the
    /// only way to aim a tap. A number of seconds hides it that long after the last finger lifts.
    var trackpadLinger = PointerPresence.trackpadLingerByDefault
    /// Fingers on the portrait pad, and when the last of them lifted (nil while one is down): only the
    /// linger reads them.
    private(set) var fingersOnTrackpad = 0
    private(set) var trackpadLiftedAt: Double?

    static let pencilShowsPointerByDefault = false
    static let trackpadLingerByDefault: Double? = nil

    /// Where the sprite's tip goes, a fraction of the frame, or nil to hide it.
    func sprite(now: Double) -> CGPoint? {
        guard streaming else { return nil }
        switch control {
        case .elsewhere:
            return macInside ? mac : nil
        case .here:
            switch origin {
            case .trackpad:
                guard portrait else { return nil }
                if let ends = lingerEnds, now > ends { return nil }
                return own
            case .pencil:
                return pencilShowsPointer ? own : nil
            case .penHover:
                return cursorIsAppOwn ? own : nil
            case .mouse:
                return own
            case .none:
                return nil
            }
        }
    }

    /// When the linger hides the trackpad's pointer, for the one timer that re-renders then; nil
    /// while there is nothing to hide (no linger, a finger down, or the sprite not the pad's).
    var lingerEnds: Double? {
        guard let linger = trackpadLinger, streaming, control == .here, origin == .trackpad, portrait,
              let lifted = trackpadLiftedAt else { return nil }
        return lifted + linger
    }

    /// This device's own pointer and what drew it: the pad's cursor, the Pencil's position, or nil (a
    /// finger on the stream, typing, a key, the iPad's own pointer).
    mutating func setOwn(_ p: CGPoint?, from origin: Origin) {
        own = p
        self.origin = origin
    }

    /// How many fingers are on the portrait pad: the last one lifting starts the linger.
    mutating func fingers(_ n: Int, now: Double) {
        let wasDown = fingersOnTrackpad > 0
        fingersOnTrackpad = max(0, n)
        if fingersOnTrackpad > 0 {
            trackpadLiftedAt = nil
        } else if wasDown {
            trackpadLiftedAt = now
        }
    }

    /// Who has the pointer and where the Mac's is, as the network queue's feed has them.
    mutating func follow(_ feed: PointerFeedState) {
        control = feed.control
        mac = feed.mac
        macInside = feed.macInside
    }

    /// A key from the portrait key row hands the pointer to this device, as every input does, and
    /// keeps what the sprite shows (§7.5: the key row never hides the arrow, as a key on a Mac never
    /// hides its pointer). While the Mac, or another device, has the pointer, this is what this
    /// device's own pointer becomes: the arrow where the Mac's shows (the trackpad's, the laptop
    /// layout's only pointer), or none while the Mac's is off the stream. Nil while this device has
    /// the pointer already: its own stays as it is. Without it the key would bring back the pad's
    /// cursor from before the Mac took over, where the pointer no longer is.
    func ownForKeyRow() -> (own: CGPoint?, origin: Origin)? {
        guard control == .elsewhere else { return nil }
        guard macInside, let mac else { return (nil, .none) }
        return (mac, .trackpad)
    }

    /// A new frame size (another source, an Aa resize) changes what a fraction means (§7.3): this
    /// device's own pointer, only while it shows under this device's control, starts again in the
    /// middle, and the Mac's pointer is moved there too, so the two agree (as before this plan). The
    /// Mac's arrow needs nothing: the host's next report is in the new geometry. Nor does a hovering
    /// Pencil's: its next hover says where it is, and a move to the middle would pull the Mac's
    /// pointer away from under it. Nor a mouse's, for the same reason.
    func recentresOnNewFrame(now: Double) -> Bool {
        guard origin != .mouse else { return false }
        return control == .here && own != nil && origin != .penHover && sprite(now: now) != nil
    }

    /// §3.3: a report (kind 26) counts only if the Mac had read every input this device sent on the
    /// connection (`seen` at least what SessionLink counted; nil counts as 0) and no coalesced move is
    /// still waiting to go out. Otherwise the Mac built it before it read this device's latest input.
    static func isFresh(seen: Int?, sentOnSession: Int, movePending: Bool) -> Bool {
        !movePending && (seen ?? 0) >= sentOnSession
    }

    /// How close, on each axis, a report must come to a position of this device's own to be it (§7.3).
    static let restatementTolerance = 0.002

    /// §7.3, the carry-over: a report over the stream within `restatementTolerance` of the anchor, or
    /// of a position this device sent lately, is this device's own doing reported back.
    static func isRestatement(x: Double, y: Double, inside: Bool, anchor: CGPoint?, recent: [CGPoint]) -> Bool {
        guard inside else { return false }
        let near = { (p: CGPoint) in
            abs(Double(p.x) - x) <= restatementTolerance && abs(Double(p.y) - y) <= restatementTolerance
        }
        return anchor.map(near) == true || recent.contains(where: near)
    }
}

/// The network queue's half of the pointer (§7.3). Who moved it last, as this device knows it: its
/// own input (every kind 8 it sends, coalesced moves included) makes it `.here`; a fresh report from
/// the Mac (kind 26) makes it `.elsewhere`, with where the Mac's pointer is. The anchor, where a
/// trackpad stroke carries on from, is the newer of this device's last pointer event and the Mac's
/// last position over the stream. `reseeds` counts the reports after which the pad carries on from
/// the anchor (PadCursor): each that took the pointer from this device, and each that moved the
/// anchor while the Mac, or another device, had it. It only grows.
///
/// A hand-over (the session moving to a new connection: from AWDL to the network, to the cable and
/// back) is a new device to the Mac, which reports the pointer to it at once, having read nothing on
/// it (`seen` 0): fresh by the count, and it would show the Mac's arrow where this device left the
/// pointer, in landscape too, at every move. So when this device had the pointer as the new
/// connection took the session, and until its first input there (or news), a report within
/// `PointerPresence.restatementTolerance` of the anchor or of a position it sent in the last 3 s is
/// its own doing reported back, and changes nothing (the carry-over).
///
/// A value; PointerFeed keeps it under a lock.
struct PointerFeedState: Equatable {
    /// What this device sent, as the feed needs it: a pointer event's position (the anchor, and the
    /// last 3 s), a scroll's location (the last 3 s), or anything else (a key, typed text).
    enum Sent: Equatable { case pointer(CGPoint), scroll(CGPoint), other }
    /// What became of a report.
    enum Report: Equatable {
        /// Built before the Mac read this device's latest input: dropped.
        case stale
        /// During a carry-over, this device's own position reported back: dropped.
        case restatement
        /// The Mac's, or another device's, news: the pointer is elsewhere. `tookOver` when it was this
        /// device's; `changed` when anything the sprite follows changed.
        case news(tookOver: Bool, changed: Bool)
    }
    struct Recent: Equatable {
        let at: Double
        let point: CGPoint
    }

    private(set) var control: PointerPresence.Control = .elsewhere
    private(set) var mac: CGPoint?
    private(set) var macInside = false
    private(set) var anchor: CGPoint?
    private(set) var reseeds = 0
    private(set) var carrying = false
    private(set) var recent: [Recent] = []

    /// How long a position this device sent counts as its own, and how many are kept at most (moves
    /// go out at 125 a second at most, scroll steps about as often).
    static let recentFor = 3.0
    static let recentLimit = 1_024

    /// Every input this device sends (in StreamClient.sendInput's block on the network queue,
    /// coalesced moves included). True when the pointer came here with it: main needs telling then.
    mutating func sent(_ input: Sent, now: Double) -> Bool {
        let came = control != .here
        control = .here
        carrying = false
        switch input {
        case .pointer(let p):
            anchor = p
            remember(p, now: now)
        case .scroll(let p):
            remember(p, now: now)
        case .other:
            break
        }
        return came
    }

    /// A report (kind 26): `position` is where the Mac's pointer is over the stream (MacPointer's
    /// `position`), nil when it is off it; `seen` is the report's, `sentOnSession` what SessionLink
    /// counted, `movePending` whether a coalesced move still waits to go out. Judged by freshness,
    /// then by the carry-over; news takes the pointer. News that takes the pointer from this
    /// device, or moves the anchor, is a re-seed for the pad: a finger that landed while the Mac
    /// had the pointer, and rests while the Mac's mouse moves it on, carries on from where it went
    /// (the review, 2026-09-27). The Mac never reports to the device moving the pointer, and a
    /// report built before it read this device's input is stale, so news always means someone else
    /// moved it.
    mutating func report(at position: CGPoint?, seen: Int?, sentOnSession: Int, movePending: Bool, now: Double) -> Report {
        guard PointerPresence.isFresh(seen: seen, sentOnSession: sentOnSession, movePending: movePending) else { return .stale }
        if carrying, let p = position,
           PointerPresence.isRestatement(x: Double(p.x), y: Double(p.y), inside: true, anchor: anchor, recent: recentPoints(now: now)) {
            return .restatement
        }
        carrying = false
        let tookOver = control == .here
        let before = (control, mac, macInside)
        let anchorBefore = anchor
        control = .elsewhere
        macInside = position != nil
        if let position {
            mac = position
            anchor = position
        }
        if tookOver || anchor != anchorBefore { reseeds += 1 }
        return .news(tookOver: tookOver, changed: before != (control, mac, macInside))
    }

    /// The session moved to a new connection (a hand-over). True when this device had the pointer:
    /// its control carries over until its first input there.
    mutating func handedOver() -> Bool {
        carrying = control == .here
        return carrying
    }

    /// The session ended (tearDown): the Mac has the pointer, nowhere yet, with no anchor and
    /// nothing sent. `reseeds` stays: a pad that saw an older count never takes a new session's for
    /// its own.
    mutating func reset() {
        control = .elsewhere
        mac = nil
        macInside = false
        anchor = nil
        carrying = false
        recent = []
    }

    /// The positions this device sent in the last `recentFor` seconds.
    func recentPoints(now: Double) -> [CGPoint] {
        recent.filter { now - $0.at <= Self.recentFor }.map(\.point)
    }

    private mutating func remember(_ p: CGPoint, now: Double) {
        recent.removeAll { now - $0.at > Self.recentFor }
        if recent.count >= Self.recentLimit { recent.removeFirst(recent.count - Self.recentLimit + 1) }
        recent.append(Recent(at: now, point: p))
    }
}

/// PointerFeedState under a lock: written on the network queue (StreamClient's sendInput block, its
/// kind 26 handler and a move's hand-over), read by main (the presence, the anchor, the pad's
/// re-seeds).
final class PointerFeed {
    private let lock = NSLock()
    private var state = PointerFeedState()

    var current: PointerFeedState {
        lock.lock(); defer { lock.unlock() }
        return state
    }

    func sent(_ input: PointerFeedState.Sent, now: Double) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return state.sent(input, now: now)
    }

    func report(at position: CGPoint?, seen: Int?, sentOnSession: Int, movePending: Bool, now: Double) -> PointerFeedState.Report {
        lock.lock(); defer { lock.unlock() }
        return state.report(at: position, seen: seen, sentOnSession: sentOnSession, movePending: movePending, now: now)
    }

    func handedOver() -> Bool {
        lock.lock(); defer { lock.unlock() }
        return state.handedOver()
    }

    func reset() {
        lock.lock(); defer { lock.unlock() }
        state.reset()
    }
}

/// The portrait pad's virtual cursor (TrackpadView), a fraction of the frame clamped to 0…1, and
/// the feed's `reseeds` it last saw (§7.3, §7.5). A stroke's first finger, and the pad joining a
/// window, carry on from the anchor (`adopt`). A move, a click, a scroll or a drag first catches up
/// (`catchUp`): when the Mac or another device took the pointer, or moved it on, since the pad last
/// looked, it carries on from the anchor too, so a finger resting on the pad while the Mac's mouse
/// moved the pointer carries on from the Mac's pointer instead of pulling it back to where the
/// finger stopped or landed. The pad's moves are absolute, so its first after either lands at the
/// anchor plus the finger's travel: a still Mac pointer does not jump.
struct PadCursor: Equatable {
    private(set) var cursor = CGPoint(x: 0.5, y: 0.5)
    private(set) var reseedsSeen = 0

    /// A stroke's first finger, or the pad joining a window: from the anchor when there is one.
    mutating func adopt(anchor: CGPoint?, reseeds: Int) {
        if let anchor { cursor = Self.clamped(anchor) }
        reseedsSeen = reseeds
    }

    /// Before a move, a click, a scroll or a drag reads the cursor: from the anchor when the
    /// pointer was taken, or moved on by the Mac or another device, since the pad last looked.
    mutating func catchUp(anchor: CGPoint?, reseeds: Int) {
        guard reseeds != reseedsSeen else { return }
        adopt(anchor: anchor, reseeds: reseeds)
    }

    /// A finger's travel, as fractions of the frame; the cursor stops at the edges.
    mutating func move(dx: Double, dy: Double) {
        cursor = Self.clamped(CGPoint(x: Double(cursor.x) + dx, y: Double(cursor.y) + dy))
    }

    static func clamped(_ p: CGPoint) -> CGPoint {
        CGPoint(x: min(max(p.x, 0), 1), y: min(max(p.y, 0), 1))
    }
}

/// How a finger on the picture reaches the Mac (issue #178; the Settings panel's This ‹device›, Touch Mode): Direct
/// Touch, where the pointer goes where the finger touches (the picture's own input view, the default, as before the
/// option), or Trackpad, the whole picture as the Mac's trackpad: the portrait trackpad's own surface
/// (TrackpadView) laid over it, its pointer carried on from wherever it is (PadCursor) and this device's own arrow
/// shown in every layout. This device's own, stored under `Sill.touchMode` (`-Sill.touchMode trackpad` for one run),
/// never sent: nothing goes to the Mac that the on-screen trackpad does not already send.
///
/// Native Touch (2026-12-25; NativeTouchStroke): the fingers go to the Mac as fingers, for a touchscreen it makes, and its
/// apps decide what they do. A third choice, only with a Mac that says it has it (`WindowList.nativeTouch`: its own switch
/// is on and its macOS has it). A device that never chose stays in Direct Touch. While it is chosen and the Mac cannot at
/// that moment, or with any other Mac, a finger is Direct Touch's.
///
/// The cases stand in the order Settings lists them: Direct Touch, the default, first (Noah, 2026-12-26: "It should be the
/// first option at the top."), then Native Touch, then Trackpad.
enum TouchMode: String, CaseIterable, Equatable, Sendable {
    case direct
    case native
    case trackpad

    static let defaultsKey = "Sill.touchMode"

    /// The segmented control's words.
    var title: String {
        switch self {
        case .native: String(localized: "Native Touch")
        case .direct: String(localized: "Direct Touch")
        case .trackpad: String(localized: "Trackpad")
        }
    }

    /// The badge after "Touch Mode" while this is the one chosen, in the first-time setup's words (Noah, 2026-12-27: "just add the
    /// experimental badge next to Touch Mode. Likewise, when Direct is selected have a green badge similar to the experimental badge
    /// that says Recommended."); nil for Trackpad.
    var badge: String? {
        switch self {
        case .direct: Self.recommended
        case .native: Self.experimental
        case .trackpad: nil
        }
    }
    static let recommended = String(localized: "Recommended")
    static let experimental = String(localized: "Experimental")

    /// What a tap on the badge opens (Noah, 2026-12-27: "a tap on experimental or recommended should explain why"): its title, and its
    /// paragraphs with a Mac called `mac`. Experimental's say what the notes under the card say, in the same sentences.
    func why(mac: String) -> (title: String, lines: [String])? {
        switch self {
        case .direct: (Self.whyRecommended, [Self.easiest])
        case .native: (Self.whyExperimental, [Self.nativeNote(mac: mac), Self.stillNew, Self.whenTouchesStop])
        case .trackpad: nil
        }
    }
    static let whyRecommended = String(localized: "Why Recommended?")
    static let whyExperimental = String(localized: "Why Experimental?")
    /// Direct Touch's tap is a click where the finger is (InputOverlay), with every Mac Sill streams and every app.
    static let easiest = String(localized: "It’s the easiest one to start with: just tap what you want to click. Your Mac sees an ordinary mouse click, so it works in every app.")
    static let stillNew = String(localized: "It’s still pretty new, and some apps don’t act on touches. For those, just choose Direct Touch.")
    /// VoiceOver's, of the badge.
    static let whyHint = String(localized: "Says why.")
    static let whyClose = String(localized: "Close")

    /// What the Mac says of native touch (`WindowList.nativeTouch`) that makes it a choice: anything at all.
    static func offersNative(_ mac: Int?) -> Bool { mac != nil }

    /// The segments Settings shows with a Mac that says `mac`.
    static func choices(mac: Int?) -> [TouchMode] { offersNative(mac) ? allCases : [.direct, .trackpad] }

    /// What `Sill.touchMode` holds, with a Mac that says `mac` of native touch: "trackpad" is Trackpad; "native" is Native Touch
    /// with a Mac that has it; anything else, and "native" with any other Mac, is Direct Touch. Nothing chosen is
    /// Direct Touch, also with a Mac that has it (Noah, 2026-12-26: "anyone who's been using the app should default to whatever
    /// they were already using. For new users, it should default to" Direct Touch).
    static func stored(_ raw: String?, mac: Int? = nil) -> TouchMode {
        guard let raw, !raw.isEmpty else { return .direct }
        let mode = TouchMode(rawValue: raw) ?? .direct
        return mode == .native && !offersNative(mac) ? .direct : mode
    }

    /// Whether the sprite may show this device's own trackpad pointer (`PointerPresence.portrait`, through
    /// StreamClient.setPointerLayout): in the laptop layouts, whose on-screen trackpad it is (`isPortrait`, false
    /// while full screen hides that trackpad), and in every layout while the picture itself is a trackpad, full
    /// screen included; and wherever the touch controller has its trackpad (`controllerTrackpad`, GamepadPolicy), which
    /// stands over the picture on its side and stays in full screen.
    static func showsPointer(isPortrait: Bool, mode: TouchMode, controllerTrackpad: Bool = false) -> Bool {
        isPortrait || mode == .trackpad || controllerTrackpad
    }

    // MARK: Who takes what lands on the picture in Trackpad mode

    /// What reaches the trackpad over the picture, as UIKit tells it apart: a touch by its kind (`UITouch.TouchType`:
    /// a finger; the Apple Pencil; a click of a trackpad or mouse connected to an iPad, iPadOS's pointer), or an event
    /// that carries no touch (`UIEvent.EventType`: the pointer or the Pencil hovering, a trackpad's or a wheel's
    /// scroll, a trackpad's pinch or rotation).
    enum Arrival: CaseIterable, Equatable, Sendable { case finger, pencil, pointerClick, hover, scroll, transform }
    /// Who takes it: the trackpad, or the picture's own input view under it, which takes it as in Direct Touch.
    enum Taker: Equatable, Sendable { case trackpad, picture }

    /// Only a finger is the trackpad's (the review's decision 4, 2026-11-18: the Apple Pencil and a connected
    /// trackpad or mouse stay absolute). The Pencil clicks and drags where it touches, and iPadOS's pointer clicks,
    /// drags, hovers and scrolls where it is, on the picture as in Direct Touch; the surface over it hands their
    /// touches on and lets their events through. A trackpad's pinch and rotation go through as well: the picture
    /// does nothing with them yet, and a pinch for the Mac (#261) will find them there.
    static func taker(_ arrival: Arrival) -> Taker {
        arrival == .finger ? .trackpad : .picture
    }

    /// Under the Settings panel's Touch Mode, for ‹Mac› (its name, or "the Mac") and this ‹device› ("iPad" or
    /// "iPhone"): what each mode does (the review's words, 2026-11-18); that a pinch zooms nothing in Trackpad mode,
    /// while the trackpad lies over the picture; and on an iPad, that the Pencil and a connected trackpad keep
    /// clicking where they point (`taker`).
    /// With a Mac that has native touch (`native`), its sentences second, in the order of the choices.
    static func footnote(mac: String, device: String, native: Bool = false) -> String {
        String(localized: "Direct Touch: tap what you want to click.") + sentenceGap
            + (native ? nativeNote(mac: mac) + sentenceGap : "")
            + String(localized: "Trackpad: the whole picture works as \(mac)’s trackpad. Drag to move the pointer, tap to click, tap with two fingers to right-click, touch and hold then drag to drag, and drag two fingers to scroll.")
            + sentenceGap + String(localized: "In Trackpad mode, a pinch doesn’t zoom the picture.")
            + (device == "iPad" ? sentenceGap + String(localized: "The Apple Pencil and a connected trackpad still click where they point.") : "")
    }

    /// Native Touch's part of it, which its badge says too (`why`).
    static func nativeNote(mac: String) -> String {
        String(localized: "Native Touch: apps on \(mac) feel your fingers as touches and decide what they do. A pinch goes to the app and doesn’t zoom the picture.")
    }

    /// Under the footnote, with a Mac that has native touch: the way out of the drag macOS can begin by itself after a tap at a
    /// window's top, which takes every touch away until a mouse button goes down outside that app
    /// (docs/steps/2026-12-27-touch-experimental.md). Trackpad's tap is that button; a streamed window's picture has no menu bar in
    /// it, so the sentence says where one is. There in every mode: it must not go the moment Trackpad is chosen.
    static let whenTouchesStop = String(localized: "If your touches ever stop working, just switch Touch Mode to Trackpad, click once in your Mac’s menu bar (tap Desktop to see it), and then switch back.")

    /// Whether Settings offers Touch Mode: on an iPhone and an iPad, never on a Mac running the iPad app, which has no
    /// touch screen: its mouse's and trackpad's clicks are iPadOS's pointer there, which the pad over the picture hands
    /// on to the picture in Trackpad mode too (`taker`), so the mode would change nothing but the arrow drawn.
    static func offered(isiOSAppOnMac: Bool) -> Bool { !isiOSAppOnMac }

    // MARK: The rows that are Direct Touch's

    /// Whether Hold, Then Drag (TouchHold, #292) and Follow the Pointer (StreamZoom.FollowPointer, #327) act in `mode`,
    /// and so whether Settings shows their switches enabled: in Direct Touch alone. In Trackpad mode the pad over the
    /// picture takes every finger (`taker`), with a trackpad's own touch and hold, then drag, so the picture's hold
    /// never runs; and no pinch reaches the picture, whose zoom the change of mode gave back whole, so the pointer
    /// has no zoomed picture to move or to slow down for. Each switch keeps its value, and acts again in Direct Touch.
    static func directTouchRowsAct(_ mode: TouchMode) -> Bool { mode == .direct }

    /// After Hold, Then Drag's footnote, in Trackpad mode (`directTouchRowsAct`).
    static let holdThenDragInTrackpadMode = String(localized: "In Trackpad mode, touch and hold, then drag, always drags, as on a trackpad.")
    /// After Follow the Pointer's footnote, in Trackpad mode.
    static let followPointerInTrackpadMode = String(localized: "In Trackpad mode, a pinch doesn’t zoom the picture, so it has nothing to follow.")

    /// After Hold, Then Drag's and Follow the Pointer's footnotes, in the mode they do not act in; nil in Direct Touch.
    static func holdThenDragNote(_ mode: TouchMode, mac: String) -> String? {
        switch mode {
        case .native: String(localized: "In Native Touch, \(mac) decides what a touch does.")
        case .direct: nil
        case .trackpad: holdThenDragInTrackpadMode
        }
    }
    static func followPointerNote(_ mode: TouchMode) -> String? {
        switch mode {
        case .native: String(localized: "In Native Touch, a pinch doesn’t zoom the picture, so it has nothing to follow.")
        case .direct: nil
        case .trackpad: followPointerInTrackpadMode
        }
    }
}

/// Use the Mac's Pointer (issue #424): with a mouse or trackpad connected to the iPad, the sprite stands in for iPadOS's
/// pointer over the picture, in the Mac's shape (InputOverlayView, `Origin.mouse`). This iPad's own switch, off unless turned
/// on, never sent.
enum MousePointer {
    static let key = "Sill.macPointerForMouse"
    static let defaultOn = false
    static let title = String(localized: "Use the Mac’s Pointer")
    static func footnote(mac: String, device: String) -> String {
        String(localized: "With a mouse or trackpad connected to this \(device), the pointer over the picture looks as it does on \(mac), like a text cursor or a drawing tool.")
    }
    /// An iPhone's mouse is AssistiveTouch's, a finger to every app; on a Mac the pointer is the Mac's own.
    static func offered(iPad: Bool, onAMac: Bool) -> Bool { iPad && !onAMac }
    /// Whether the sprite stands in for iPadOS's pointer, which is hidden then: only where the sprite can be seen. Nothing
    /// draws it while nothing streams, and a locked Mac's cover (LockedMacShade) lies over it.
    static func standsIn(on: Bool, overPicture: Bool, streaming: Bool, covered: Bool) -> Bool {
        on && overPicture && streaming && !covered
    }
}

/// Between two sentences joined into one footnote: a space in English, none in Japanese or Chinese (the same key as
/// HostSettingsPanel's).
private var sentenceGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}

/// Trackpad Speed (issues #86 and #428; PR #172 by addhumal, built on here): how far the Mac's pointer moves for a
/// stroke on Sill's trackpad, the pane below the picture and the whole picture in Trackpad mode (TouchMode), both
/// `TrackpadSurface`. This device's own, stored under `Sill.trackpadSpeed` (`-Sill.trackpadSpeed 1.3` for one run),
/// read at each move, so a stroke under way feels the slider at once, never sent: the Mac sees the pointer's positions as
/// before.
///
/// A slider since 2026-12-22 (Noah: "I just wish it was a slider with numbers shown instead."): a multiple of 1.0×, which
/// is exactly the movement before the setting (1.25 frames for a stroke across the pad's width), from 0.5× to 1.8× in
/// tenths, the reach of the five steps it replaces. 1.0× stands in the slider's middle: the half below it runs from 0.5×,
/// the half above to 1.8×, each evenly (`position`), and a finger near the middle takes it (`detent`).
///
/// Each speed scales a stroke the same across and down, so a picture taller than wide (#538's span, the pad's
/// `verticalSpan`) and Follow the Pointer's zoom (`StreamZoom.FollowPointer.padStep`, applied after) keep their own rules.
/// Linear, as before: no acceleration. Two-finger scrolling is not changed. A trackpad connected to an iPad points with the
/// iPad's own pointer, at its own Tracking Speed, never through this.
struct TrackpadSpeed: Equatable, Sendable {
    /// The multiple in tenths: 5 (0.5×) to 18 (1.8×).
    let tenths: Int

    static let defaultsKey = "Sill.trackpadSpeed"
    static let range: ClosedRange<Int> = 5...18
    /// The default, and what a device that never chose or holds a stray value moves at: the movement before the setting.
    static let standard = TrackpadSpeed(tenths: 10)

    init(tenths: Int) { self.tenths = min(max(tenths, Self.range.lowerBound), Self.range.upperBound) }

    // MARK: Stored

    /// The five steps' words, as builds of 0.7.1's tests before 2026-12-22 stored them, and their places on the slider
    /// (Slow was ¾×: 0.8×, the nearest tenth above).
    static let steps = ["slowest": 5, "slow": 8, "normal": 10, "fast": 14, "fastest": 18]

    /// What `Sill.trackpadSpeed` holds: a number as text ("1.3"), kept in the range and to a tenth; one of the five steps'
    /// words; anything else, nothing included, 1.0×. (A build with the five steps reads a number as Normal, its own rule for
    /// a word it does not know; no public build ever had the steps.)
    static func stored(_ raw: String?) -> TrackpadSpeed {
        guard let raw else { return standard }
        if let step = steps[raw] { return TrackpadSpeed(tenths: step) }
        guard let number = Double(raw), number.isFinite else { return standard }
        let kept = min(max(number, Double(range.lowerBound) / 10), Double(range.upperBound) / 10)
        return TrackpadSpeed(tenths: Int((kept * 10).rounded(.toNearestOrAwayFromZero)))
    }

    /// The text stored: "0.5", "1.0", "1.8".
    var raw: String { "\(tenths / 10).\(tenths % 10)" }

    // MARK: The slider

    /// Within this of the slider's middle (its whole length is 1), a finger takes 1.0×.
    static let detent = 0.04

    /// Where this speed stands on the slider, 0 to 1: 1.0× in the middle.
    var position: Double {
        let low = Double(Self.range.lowerBound), high = Double(Self.range.upperBound), middle = Double(Self.standard.tenths)
        let t = Double(tenths)
        return t <= middle ? 0.5 * (t - low) / (middle - low) : 0.5 + 0.5 * (t - middle) / (high - middle)
    }

    /// The speed at a place on the slider: the nearest tenth, 1.0× for anything within `detent` of the middle.
    init(position: Double) {
        guard position.isFinite else { self = .standard; return }
        let p = min(max(position, 0), 1)
        guard abs(p - 0.5) > Self.detent else { self = .standard; return }
        let low = Double(Self.range.lowerBound), high = Double(Self.range.upperBound), middle = Double(Self.standard.tenths)
        let t = p < 0.5 ? low + p / 0.5 * (middle - low) : middle + (p - 0.5) / 0.5 * (high - middle)
        self.init(tenths: Int(t.rounded()))
    }

    /// A tenth faster or slower, no further than the ends: VoiceOver's swipe up and down.
    func stepped(up: Bool) -> TrackpadSpeed { TrackpadSpeed(tenths: tenths + (up ? 1 : -1)) }

    /// Whether a change on the slider is felt: it came to 1.0×, or went over it.
    static func felt(from old: TrackpadSpeed, to new: TrackpadSpeed) -> Bool {
        let a = old.tenths - standard.tenths, b = new.tenths - standard.tenths
        return a != 0 && (b == 0 || (a < 0) != (b < 0))
    }

    // MARK: The pointer

    /// Frames of pointer travel for one stroke across the pad's width (and down its span): 1.0×'s 1.25 is the constant the
    /// pad had before the setting.
    var travel: CGFloat { 1.25 * CGFloat(tenths) / 10 }

    /// One move of a finger on the pad, `dx` across a pad `width` wide and `dy` down its span `ySpan` (its height, or
    /// the layout's span for the picture's shape), as fractions of the frame the pointer moves: the pointer's whole
    /// rule before Follow the Pointer's zoom. Nothing for a pad with no size.
    func step(dx: CGFloat, dy: CGFloat, width: CGFloat, ySpan: CGFloat) -> CGPoint {
        guard width > 0, ySpan > 0 else { return .zero }
        return CGPoint(x: dx / width * travel, y: dy / ySpan * travel)
    }

    /// The number a person sees, "1.3×", and what VoiceOver says for it.
    var label: String { raw + "×" }
    var spoken: String { raw + " times" }

    static let reset = String(localized: "Reset")

    /// The row's title in Settings › This ‹device›.
    static let rowTitle = String(localized: "Trackpad Speed")

    /// Under the row, for this ‹device› ("iPad" or "iPhone"): what it changes; on an iPhone and an iPad, that the
    /// picture in Trackpad mode moves at it too (`TouchMode.offered`: never on a Mac running the iPad app, which says
    /// "iPad" too and has no Touch Mode); and on an iPad, that a connected trackpad keeps the iPad's own speed.
    static func footnote(device: String, isiOSAppOnMac: Bool) -> String {
        (TouchMode.offered(isiOSAppOnMac: isiOSAppOnMac)
            ? String(localized: "How far the pointer moves when you drag on the trackpad, and on the picture in Trackpad mode.")
            : String(localized: "How far the pointer moves when you drag on the trackpad."))
            + (device == "iPad" && !isiOSAppOnMac ? sentenceGap + String(localized: "A trackpad connected to this iPad moves at the iPad’s own speed.") : "")
    }
}
