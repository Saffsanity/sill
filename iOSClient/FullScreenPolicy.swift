import CoreGraphics
import Foundation

/// Full screen (docs/full-screen-plan.md): Sill's whole interface on the device hidden, so the Mac's picture
/// gets the screen, with nothing of Sill's left on it. Noah's design after trying the first build on his iPad
/// mini and iPhone 15 Pro (2026-11-12): Settings › Full Screen is the one way in ("remove the side swipe to
/// start full screen and just have it be invoked from the button in settings"); a swipe in from the left edge
/// brings the interface back, and so does a shake while Shake to Show Controls is on ("a toggle in settings to
/// enable/disable shake to revert"); and the ways back that need no hand at the edge (VoiceOver's action and
/// escape gesture, the pointer held at the edge, the interface coming back by itself whenever it is needed).
/// While the interface shows nothing of full screen listens to a touch.
///
/// The rules here, pure (Foundation and CoreGraphics only, with DuoPosture.swift's split and PhonePortraitLayout.swift
/// for the preview's cut; Tests/checks/full-screen): `ChromeLevel`, how much
/// shows; `EdgeSwipe`, which touch at the left edge is a swipe in and when it is let go; `EdgeReveal`, how far
/// the interface has come and whether it finishes or springs back; `RevealCut`, the preview's cut over the
/// picture's place in each layout; `EdgeDwell`, the pointer at the left edge; `FullScreenPolicy`, when it is offered, when the
/// interface comes back by itself, the shake, the hint, the Settings rows' place, where the picture goes, and
/// every word. The glue is RevealEdgePan.swift (the swipe in's recognizer on the window) and FullScreen.swift;
/// StreamScreen and PortraitStreamScreen draw it.

// MARK: - How much of the interface shows

/// How much of Sill's interface shows. One level: everything, or nothing but the picture (Noah, 2026-11-12).
/// His earlier idea (issue #279) has two upright: first the trackpad goes (the picture grows into its room,
/// #280), then the rest. That level would go between these two, its own raw value 1, and the two functions
/// below are the only places that step: a hide from `.shown` upright would give it, a hide from it `.hidden`;
/// the swipe in from `.hidden` gives it back, and from it `.shown`. Each layout draws the levels it knows
/// (StreamScreen's `chromeHidden`).
enum ChromeLevel: Int, Comparable, CaseIterable {
    /// Every control, as before.
    case shown = 0
    /// Nothing of Sill's: the picture alone, in `FullScreenPolicy.room`.
    case hidden = 2

    static func < (a: ChromeLevel, b: ChromeLevel) -> Bool { a.rawValue < b.rawValue }

    /// The level Settings › Full Screen leads to from this one.
    var afterHide: ChromeLevel { .hidden }

    /// The level the swipe in from the left edge (or a shake, an action, the pointer) leads to from this one.
    var afterReveal: ChromeLevel { .shown }
}

// MARK: - The show: a swipe in from the left edge

/// The swipe in's start (RevealEdgePan): which touch at the left edge of Sill's window is a swipe in, judged
/// as early as it can be, fed one touch's samples from its landing (x from the window's left edge, y down, t in
/// seconds). Sill's own rule, not the system's edge recognizer: on the window, UIScreenEdgePanGestureRecognizer
/// read the device's upright left edge as "left" whichever way it was held, and failed every swipe from the
/// interface's left edge on its side (Noah's iPad mini and iPhone 15 Pro, 2026-11-12); in the window's own
/// space this is the interface's left edge in every orientation.
///
/// One finger, alone, that lands within `band` of the left edge (or within the window's left safe-area inset,
/// where that is wider: an iPhone on its side keeps 59 pt clear of the picture there, and a thumb coming over
/// the bezel is first seen anywhere in it), and once it has moved `judgeAfter` sets off to the right, no
/// steeper than 45°. Anything else is let go and goes on to the Mac whole: a touch further in at its landing,
/// a second finger, a drag left, up or down, a finger still or not yet judged `decideWithin` after it landed.
/// The cost: a drag to the right that starts inside the band while the interface is hidden brings it in and
/// never reaches the Mac (the system's recognizer took only fingers that came over the bezel).
///
/// The numbers (docs/full-screen-plan.md, "The numbers"): `band` 24 pt, where Noah's swipes in were first seen
/// (0 to 9 pt upright, up to 21 pt at speed on the iPad on its side); `judgeAfter` 8 pt, before a pan's own
/// 10 pt, so a drag that is let go is not even late; `decideWithin` 0.3 s, before a long press's 0.45 s.
struct EdgeSwipe: Equatable {
    static let band: Double = 24
    static let judgeAfter: Double = 8
    static let decideWithin: Double = 0.3

    /// The band for a window whose left safe-area inset is `leftInset`; none for a finger that landed on a control which
    /// stands at the edge (`onControl`: the touch controller's, EdgeBandControl): that finger is the control's, so the
    /// controls keep one place in and out of Full Screen, and a press on the D-pad never brings the interface in.
    static func reach(leftInset: Double, onControl: Bool = false) -> Double { onControl ? 0 : max(band, leftInset) }

    /// Why a touch is not a swipe in, for the console and the check.
    enum Reason: String, Equatable {
        /// It landed further in than the band.
        case outsideBand = "landed further in than the band"
        /// Another finger came down, or was down already.
        case secondTouch = "a second finger"
        /// It set off to the left, or straight up or down.
        case notRightward = "did not set off to the right"
        /// To the right, but steeper than 45°.
        case steep = "set off steeper than 45°"
        /// Not judged `decideWithin` after it landed (a still finger, a press).
        case tooLong = "had not set off by 0.3 s"
        /// It lifted before it was judged (a tap at the edge).
        case lifted = "lifted before it set off"
        /// The system took the touch.
        case cancelled = "cancelled"
    }

    enum Verdict: Equatable {
        case undecided
        case swipe
        case notASwipe(Reason)

        var decided: Bool { self != .undecided }
    }

    private(set) var landing: (x: Double, y: Double, t: Double)?
    private(set) var last: (x: Double, y: Double, t: Double)?
    private(set) var verdict: Verdict = .undecided

    init() {}

    static func == (a: EdgeSwipe, b: EdgeSwipe) -> Bool {
        a.verdict == b.verdict && a.landing?.x == b.landing?.x && a.landing?.y == b.landing?.y && a.landing?.t == b.landing?.t
    }

    /// One finger landed `x` from the left edge, with nothing else down (`alone`), in a window whose band is
    /// `band` (`EdgeSwipe.reach(leftInset:)`).
    mutating func began(x: Double, y: Double, t: Double, band: Double, alone: Bool = true) -> Verdict {
        guard verdict == .undecided, landing == nil else { return verdict }
        landing = (x, y, t)
        last = (x, y, t)
        if !alone { verdict = .notASwipe(.secondTouch) } else if x > band { verdict = .notASwipe(.outsideBand) }
        return verdict
    }

    /// It moved (each coalesced sample, in order): judged once it is `judgeAfter` from its landing on either
    /// axis.
    mutating func moved(x: Double, y: Double, t: Double) -> Verdict {
        guard verdict == .undecided, let landing else { return verdict }
        last = (x, y, t)
        if t - landing.t > Self.decideWithin { verdict = .notASwipe(.tooLong); return verdict }
        let dx = x - landing.x, dy = y - landing.y
        guard max(abs(dx), abs(dy)) >= Self.judgeAfter else { return verdict }
        if dx <= 0 { verdict = .notASwipe(.notRightward) } else if abs(dy) > dx { verdict = .notASwipe(.steep) } else { verdict = .swipe }
        return verdict
    }

    /// It lifted before it was judged.
    mutating func ended(x: Double, y: Double, t: Double) -> Verdict {
        guard verdict == .undecided, landing != nil else { return verdict }
        last = (x, y, t)
        verdict = .notASwipe(.lifted)
        return verdict
    }

    /// Another finger came down.
    mutating func another() -> Verdict {
        if verdict == .undecided { verdict = .notASwipe(.secondTouch) }
        return verdict
    }

    /// The system took the touch.
    mutating func cancelled() -> Verdict {
        if verdict == .undecided { verdict = .notASwipe(.cancelled) }
        return verdict
    }

    /// The clock, with no new sample: a finger not judged `decideWithin` after it landed is let go.
    mutating func tick(t: Double) -> Verdict {
        if verdict == .undecided, let landing, t - landing.t > Self.decideWithin { verdict = .notASwipe(.tooLong) }
        return verdict
    }

    /// The console's numbers: where it landed, where it was last seen, how long after (Debug builds, `reveal:`
    /// lines).
    var numbers: String {
        guard let landing, let last else { return "no samples" }
        return String(format: "landed %.1f pt from the left edge (y %.0f), last seen %.1f pt right and %.1f pt %@ of it, %.0f ms",
                      landing.x, landing.y, last.x - landing.x, abs(last.y - landing.y), last.y >= landing.y ? "below" : "above",
                      (last.t - landing.t) * 1000)
    }
}

/// The rest of the swipe in, once it has begun: the interface follows the finger, its progress the finger's
/// travel across the screen, and at the lift it finishes or springs back by distance and speed, as a
/// navigation's swipe back does. The travel is the pan's translation, which counts from where the pan began
/// (10 pt and more past the landing: 13 to 65 pt on Noah's devices), the feel he tried and kept.
enum EdgeReveal {
    /// The interface comes all the way by itself past a third of the screen's width (with the lift's speed
    /// carrying it on for `coast`)...
    static let share: Double = 1.0 / 3
    static let coast: Double = 0.15
    /// ...and never further than this: a third of an iPad's width, or of an iPhone's on its side, is further
    /// than a thumb at the edge reaches (Noah's devices, 2026-11-12: the first build's swipe in came in on the
    /// iPhone upright, 131 pt, and nowhere else: 284 pt on its side, 248 and 378 pt on the iPad mini).
    static let pull: Double = 80
    /// ...or at a flick in: this fast to the right, once it has moved `flickTravel`.
    static let flickSpeed: Double = 300
    static let flickTravel: Double = 12
    /// Moving back toward the edge at the lift this fast springs back, however far it came.
    static let backSpeed: Double = 200

    /// How far the interface has come in, 0…1: the finger's travel over the screen's width.
    static func progress(translation: Double, width: Double) -> Double {
        guard width > 0 else { return 0 }
        return min(max(translation / width, 0), 1)
    }

    /// How far the finger comes before the interface finishes by itself: a third of the width, `pull` at most.
    static func distance(width: Double) -> Double { min(share * width, pull) }

    /// At the lift: whether the interface comes the rest of the way in (true) or springs back out.
    static func finishes(translation: Double, velocity: Double, width: Double) -> Bool {
        guard width > 0 else { return false }
        if velocity <= -backSpeed { return false }
        if velocity >= flickSpeed, translation >= flickTravel { return true }
        return translation + coast * max(velocity, 0) >= distance(width: width)
    }
}

/// Sill's controls pushed away (issue #279): the way into full screen that starts where the controls are. A handle on the
/// edge between them and the picture; swiped, the controls go with the finger off the edge of the screen they sit by (the
/// bar on its side up, the controls under an upright picture down), the picture growing into the room they leave; tapped,
/// they go by themselves. The swipe may start on the handle or on the row beside it, never on the picture, the key row or
/// the trackpad: every touch there is the Mac's, which is why the flick from the picture's edge that hid them at first
/// caught 6 strokes of 38 (docs/full-screen-plan.md, "Noah's device test"). The mirror of the swipe in: nothing is laid
/// out anew, and the Mac hears of no new room, until the controls have gone.
enum PushAway {
    /// Where the controls go.
    enum Way: Equatable { case up, down }

    /// The handle's pill, a sheet's grabber.
    static let pill = CGSize(width: 44, height: 5)
    /// How wide the handle takes a tap.
    static let tapWidth: CGFloat = 120
    /// From the picture's pane down to a phone's row 1, the handle's room there (PhonePortraitLayout: 8 + 10 + 6).
    static let phoneGap: CGFloat = 24

    /// How far a finger that went (`x`, `y`) has pushed the controls: only their way, never back past where they stand.
    static func travel(y: Double, way: Way) -> Double { max(0, way == .up ? -y : y) }

    /// Whether a finger setting off at this speed pushes the controls: their way, and steeper than 45°, so the thumbnails
    /// still scroll and Aa's ruler still turns.
    static func begins(vx: Double, vy: Double, way: Way) -> Bool {
        let along = way == .up ? -vy : vy
        return along > abs(vx)
    }

    /// The controls go by themselves past this share of their room...
    static let share: Double = 0.4
    /// ...and never further than the swipe in needs.
    static func distance(room: Double) -> Double { min(share * room, EdgeReveal.pull) }

    /// At the lift: whether the controls go the rest of the way (true) or come back. A flick counts as the swipe in's does:
    /// a finger on the bar on its side has 40 pt of glass above it.
    static func finishes(travel: Double, speed: Double, room: Double) -> Bool {
        guard room > 0 else { return false }
        if speed <= -EdgeReveal.backSpeed { return false }
        if speed >= EdgeReveal.flickSpeed, travel >= EdgeReveal.flickTravel { return true }
        return travel + EdgeReveal.coast * max(speed, 0) >= distance(room: room)
    }

    /// How far they have gone, 0…1, of the `room` they take.
    static func progress(travel: Double, room: Double) -> Double { room > 0 ? min(max(travel / room, 0), 1) : 0 }

    /// How long the controls take to go the rest of the way, `progress` of it behind them.
    static func landSeconds(progress: Double) -> Double { 0.14 + 0.14 * (1 - min(max(progress, 0), 1)) }

    /// What takes the picture `progress` of the way from its pane (`from`) to full screen's room (`to`): a scale round its
    /// middle and a move, so that at 1 a picture of `video`'s shape is where full screen draws it, to the point.
    static func picture(from: CGRect, to: CGRect, video: CGSize, progress: Double) -> (scale: CGFloat, move: CGSize) {
        guard progress > 0, from.width > 0, from.height > 0, to.width > 0, to.height > 0 else { return (1, .zero) }
        let shape = video.width > 0 && video.height > 0 ? video : from.size
        func fit(_ r: CGRect) -> CGFloat { min(r.width / shape.width, r.height / shape.height) }
        let p = CGFloat(min(progress, 1))
        return (1 + (fit(to) / fit(from) - 1) * p, CGSize(width: (to.midX - from.midX) * p, height: (to.midY - from.midY) * p))
    }
}

/// The swipe in's preview (StreamScreen's `revealPreview`) is the shown interface coming in with the finger over
/// the hidden picture. Until the controls land it draws them with the background they sit on and nothing of the
/// picture's place: no pane, rim, margin or room's black over the hidden picture (Noah,
/// 2026-11-12, on the try builds: "a bezel for the virtual display that shows above the controls as you swipe
/// in", "the bottom of it has a small black bar below it", "Ideally, no bezel gets rendered above or below the
/// controls until they are fully summoned", and on an iPhone upright "just a touch of black above the UI buttons
/// on iPhone in portrait to make it look uniform"). Each layout gives its place from its own geometry, never from
/// the picture: a pane at the video's shape is narrower or shorter than its room (an iPhone upright with Larger
/// Picture and a tall window showed the room's black beside it, 2026-11-12). The layouts draw nothing in the place
/// and their black only at `shown`, by construction: no mask over a drawn pane, which a measurement a frame late
/// let flash (Noah, on an iPhone on its side: "something quickly renders below the UI … very jarring").
/// - Landscape: everything under the top bar, which carries its own background (`Palette.bar`), so the cut ends
///   at its bottom edge, and the pane, its margin and the black round it all go.
/// - The halves (an iPad upright, the Duo's inner display upright, the laptop pose): everything over the
///   controls' block (`DuoPosture.PortraitSplit.controls`): the picture's half with the pane's margin, and the
///   laptop pose's fold. The block's own top margin, the black above the window bar, stays, as once they land.
/// - A phone upright and the Duo's cover upright (`PhonePortraitLayout`): everything over the bottom of the
///   picture's room (`picture`, Larger Picture's room too, whatever the video). The gap above row 1 stays black,
///   24 pt to the buttons, the shown layout's own.
enum RevealCut {
    /// Where the picture's place is in a layout: everything under a line (a bar's bottom edge), or over one
    /// (where the black the controls sit on begins).
    enum Place: Equatable {
        case under(CGFloat)
        case over(CGFloat)
    }

    /// Landscape: under the top bar, `barHeight` tall (StreamScreen's `BarMetrics.height`, the fold cleared).
    static func landscape(barHeight: CGFloat) -> Place { .under(barHeight) }
    /// The halves: over the controls' block.
    static func halves(_ split: DuoPosture.PortraitSplit) -> Place { .over(split.controls) }
    /// A phone upright: over the bottom of the picture's room.
    static func phone(_ layout: PhonePortraitLayout) -> Place { .over(layout.picture.maxY) }

    /// The cut in a preview of `size`: the place across the whole width, from its line to the far edge.
    static func cut(_ place: Place, in size: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0 else { return .zero }
        switch place {
        case .under(let line):
            let top = min(max(line, 0), size.height)
            return CGRect(x: 0, y: top, width: size.width, height: size.height - top)
        case .over(let line):
            let bottom = min(max(line, 0), size.height)
            return CGRect(x: 0, y: 0, width: size.width, height: bottom)
        }
    }

    /// What the preview draws: the rest of it, the controls with the background they sit on (the upright layouts
    /// draw their black exactly here; landscape's bar carries its own).
    static func shown(_ place: Place, in size: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0 else { return .zero }
        let cut = cut(place, in: size)
        switch place {
        case .under: return CGRect(x: 0, y: 0, width: size.width, height: cut.minY)
        case .over: return CGRect(x: 0, y: cut.maxY, width: size.width, height: size.height - cut.maxY)
        }
    }
}

// MARK: - The pointer pushed against the left edge

/// A trackpad's or mouse's pointer on an iPad, held against the left edge while the interface is hidden: it
/// comes back after `dwell` with the pointer at most `edge` from the edge, as iPadOS's own edges reveal what
/// they hold. iPadOS reports no push past the edge (the pointer stops there), so it is a dwell: the pointer
/// came to the edge and stayed. A Pencil's hover never counts.
struct EdgeDwell: Equatable {
    static let edge: Double = 1
    static let dwell: Double = 0.5

    /// Since when the pointer has been at the edge, nil while it is not.
    private(set) var since: Double?
    /// It fired this stay at the edge: the next needs the pointer to leave first.
    private(set) var fired = false

    /// The pointer is at `x` (from the screen's left edge) at `t`. True when the interface should come now
    /// (its `dwell` has run; the glue also asks `check` when no event comes, since a still pointer sends none).
    mutating func hover(x: Double, t: Double, pencil: Bool) -> Bool {
        guard !pencil, x <= Self.edge else {
            since = nil
            fired = false
            return false
        }
        if since == nil { since = t }
        return check(t: t)
    }

    /// The pointer left the picture, or the hover ended.
    mutating func ended() {
        since = nil
        fired = false
    }

    /// Whether the dwell has run by `t`; true once per stay.
    mutating func check(t: Double) -> Bool {
        guard let since, !fired, t - since >= Self.dwell else { return false }
        fired = true
        return true
    }
}

// MARK: - A session's start

/// When the session's connection became ready (`connectedAt`), and when the session did (`beganAt`): a move to another
/// connection (the cable, Wi-Fi, from Direct to the network, home from away) is the same session. What a session does
/// once goes by `beganAt` (Start in Full Screen, the tour's delayed work); what a connection starts afresh by
/// `connectedAt` (Settings' two seconds for the Mac's first settings).
struct SessionClock: Equatable {
    private(set) var connectedAt: Date?
    private(set) var beganAt: Date?

    init() {}

    /// A session began, its first connection ready.
    mutating func began(at now: Date) { connectedAt = now; beganAt = now }
    /// Another connection carries it.
    mutating func moved(at now: Date) { connectedAt = now }
    /// It ended.
    mutating func ended() { self = SessionClock() }
}

// MARK: - When, where, and the words

enum FullScreenPolicy {
    /// What the stream screen has when it asks.
    struct Situation: Equatable {
        /// Sill's window covers the screen (`offered`).
        var coversScreen = true
        /// A session streams a source (a window or the Desktop), its picture come.
        var streaming = true
        /// Something open over the stream: the Settings panel, the Apps drawer, the Menus pull-down, a
        /// thumbnail's lights, the Aa ruler.
        var somethingOpen = false
        /// The first-run tour on screen (or put aside under the pairing overlay).
        var tour = false
        /// Pair This iPad…'s overlay, or an outside link waiting to be confirmed.
        var pairing = false
        /// The link's line over the stream ("The link can’t keep up…", docs/remote-bundle-plan.md §6.7).
        var linkLine = false
        /// The locked Mac's cover: locked, another user's, unlocking (LockedMac.Shade).
        var lockCover = false
        /// The off-console view: another user's screen shown anyway, with its line (docs/off-console-plan.md).
        var offConsoleView = false
    }

    /// Why the interface comes back by itself.
    enum ShowReason: String, Equatable, CaseIterable {
        /// The tour points at the controls.
        case tour = "the tour"
        /// A pairing's code or an outside link's confirmation.
        case pairing = "a pairing"
        /// The link's line asks for a lower quality, in Settings.
        case linkLine = "the link's line"
        /// The Mac is locked or another user's: no picture, only its cover, and what to do is in the controls.
        case locked = "the Mac's cover"
        /// The off-console view's line says what the picture is.
        case offConsoleView = "the off-console view"
        /// Nothing streams: a window closed, nothing picked; what to stream is in the controls.
        case nothingStreams = "nothing streams"
        /// Sill's window no longer covers the screen (Split View, Stage Manager, Slide Over): its left edge is
        /// not the screen's, and iPadOS's windowing and the other app share it.
        case window = "the window no longer fills the screen"
    }

    /// Full screen is offered only while Sill's window covers the screen (within half a point): a window that
    /// does not reach the screen's edges shares its left edge with iPadOS's windowing (the window's own
    /// handles, Stage Manager's strip) and with the other app, where a swipe in would be a guess. The Settings
    /// row says so and is dimmed (open question 3).
    static func offered(window: CGRect, screen: CGRect) -> Bool {
        guard window.width > 0, window.height > 0 else { return false }
        return abs(window.minX - screen.minX) <= 0.5 && abs(window.minY - screen.minY) <= 0.5
            && abs(window.maxX - screen.maxX) <= 0.5 && abs(window.maxY - screen.maxY) <= 0.5
    }

    /// How long Sill's window may be smaller than the screen while the controls are hidden before that brings them back.
    /// iPadOS's windows make a full-size window smaller for a second or two as a finger lands by its edge or its corner
    /// handle: three times on Noah's iPad mini on 2026-11-12 (939×610, 968×591 and 918×610 for 1 to 2 s), and each time the
    /// controls had come back for good (issue #472's iPad has such a window).
    static let windowBears: Double = 2.5

    /// Whether Sill's window counts as covering the screen, `smallerFor` seconds after it stopped to (nil: it does). While
    /// the controls show a smaller one counts at once: Settings' row says so.
    static func covers(smallerFor: Double?, hidden: Bool) -> Bool {
        guard let smallerFor else { return true }
        return hidden && smallerFor < windowBears
    }

    /// Why the interface must come back now, if it must (the first reason in `ShowReason`'s order), or nil.
    /// While hidden the stream screen asks at every change; a reason that holds also keeps a hide from
    /// starting (`hideAllowed`).
    static func mustShow(_ s: Situation) -> ShowReason? {
        if s.tour { return .tour }
        if s.pairing { return .pairing }
        if s.linkLine { return .linkLine }
        if s.lockCover { return .locked }
        if s.offConsoleView { return .offConsoleView }
        if !s.streaming { return .nothingStreams }
        if !s.coversScreen { return .window }
        return nil
    }

    /// Whether the interface may hide now (Settings › Full Screen): nothing that would bring it straight back,
    /// and nothing open over the stream (the row closes the panel first).
    static func hideAllowed(_ s: Situation) -> Bool {
        mustShow(s) == nil && !s.somethingOpen
    }

    // MARK: The shake

    /// Shake to Show Controls (Settings › This iPad), a Bool on this device, on unless turned off.
    static let shakeKey = "Sill.shakeToShowControls"

    /// Whether a shake brings the interface back: while it is hidden and the switch is on. Off, a shake does
    /// nothing of Sill's.
    static func shakeShows(_ level: ChromeLevel, switchOn: Bool) -> Bool { level != .shown && switchOn }

    /// Whether iOS's Shake to Undo is off for the app: only while the interface is hidden and a shake is
    /// Sill's, so the shake never brings an Undo alert; otherwise it stays as it is.
    static func shakeToUndoOff(_ level: ChromeLevel, switchOn: Bool) -> Bool { shakeShows(level, switchOn: switchOn) }

    // MARK: Start in Full Screen

    /// Start in Full Screen (#416; Settings, under Full Screen), a Bool on this device, off unless turned on.
    static let startKey = "Sill.startInFullScreen"

    /// Start in Full Screen as one stream screen keeps it: with the switch on, the controls hide by themselves once, at a
    /// session's start, and never again in it, so controls the person brought back stay until the next session (the
    /// automatic reconnect's is one: its screen starts with everything shown).
    ///
    /// - A session, not its connection (`SessionClock`): a move to another (the cable plugged in or pulled, Wi-Fi, home)
    ///   goes on with the same one. Until 2026-12-21 every move hid the controls again, with the keyboard, mid-sentence.
    /// - Once the picture is there and the tour has decided (`tourDecided`), so a tour or a What's New this session owes
    ///   comes first: the tour points at the controls, and never came by itself with them hidden at every start. Then as
    ///   soon as a hide may start (`hideAllowed`: nothing open, nothing that would bring the controls straight back).
    /// - Turned on during a session, it is for the next: the row says "each time you connect". Another of Sill's windows
    ///   hears of the switch in the middle of its own session too.
    /// - A start held up by what is no part of one, the link's line or a window that does not fill the screen, lasts only
    ///   until the person uses the session (`used`): the controls never go from under a hand because a line cleared.
    struct Start: Equatable {
        /// What one look goes by.
        struct Look: Equatable {
            var switchOn: Bool
            /// The session on screen (`SessionClock.beganAt`), nil between sessions.
            var session: Date?
            var tourDecided: Bool
            /// The person has typed, clicked or picked something since the picture came.
            var used: Bool
            var situation: Situation
        }
        /// The session looked at last, whether its start is over, and whether something no start waits for held it up.
        private(set) var session: Date?
        private(set) var over = true
        private(set) var heldUp = false

        init() {}

        /// One look, at every change of what it goes by: true when the controls are to hide now. The start is over once they
        /// did (`hid`), and not before: the screen may refuse, since what it knows can be newer than the look (the tour
        /// comes up in the same moment as it decides, and only the next look sees it).
        mutating func look(_ l: Look) -> Bool {
            if l.session != session { session = l.session; over = false; heldUp = false }
            guard l.session != nil, l.switchOn else { over = true; return false }
            guard !over, l.tourDecided else { return false }
            switch FullScreenPolicy.mustShow(l.situation) {
            case .linkLine?, .window?: heldUp = true
            default: break
            }
            if heldUp, l.used { over = true; return false }
            return FullScreenPolicy.hideAllowed(l.situation)
        }

        /// The controls hid.
        mutating func hid() { over = true }
    }

    // MARK: The Settings rows

    /// Where Settings shows Full Screen and Shake to Show Controls: right after Frame Rate and its words while
    /// the Mac's settings show (Noah, 2026-11-12: "move the fullscreen and shake toggle up to be after the
    /// frame rate setting"), in This iPad's group while they do not (loading, or a Mac without them).
    enum RowsPlace: Equatable { case afterFrameRate, thisDevice }

    static func rowsPlace(macSettingsShown: Bool) -> RowsPlace { macSettingsShown ? .afterFrameRate : .thisDevice }

    // MARK: The hint

    /// The hint as the interface hides ("Swipe in from the left edge…"): the first `hintTimes` times on this
    /// device (`Sill.fullScreenHints`, a count), and every time with DEBUG `-SillFullScreenHint 1`. VoiceOver
    /// hears it every time, as an announcement.
    static let hintTimes = 3
    static let hintSeconds: Double = 2.5

    static func showsHint(shownBefore: Int, forced: Bool) -> Bool {
        forced || shownBefore < hintTimes
    }

    // MARK: The room

    /// The safe area's insets, CoreGraphics' way (top, left, bottom, right in points).
    struct Insets: Equatable {
        var top: CGFloat = 0
        var left: CGFloat = 0
        var bottom: CGFloat = 0
        var right: CGFloat = 0
    }

    /// Where the hidden interface's picture may go. `clearOfHousing` is the default (open question 5, with
    /// photos of the three for Noah).
    enum Room: String, Equatable, CaseIterable {
        /// The whole screen: under the Dynamic Island or the notch and the rounded corners.
        case screen
        /// The screen less the safe area's top, left and right (the Dynamic Island or the notch upright, the
        /// sensor housing's side sideways, the iPhone Duo cover's camera strip), down to the bottom edge
        /// under the home indicator, which fades (`persistentSystemOverlays(.hidden)`). On an iPad with the
        /// status bar hidden that is the whole screen.
        case clearOfHousing = "housing"
        /// The whole safe area: also clear of the home indicator.
        case safeArea = "safe"
    }

    /// The picture's room while hidden, in a space the size of the screen (`size`) whose safe area is
    /// `insets`. `topIsStatusBar`: the top inset is the status bar's alone (an iPad: no sensor housing at its
    /// top), which full screen hides, so it is never counted, even in the moment before the status bar has
    /// gone. `foldTop`: on the iPhone Duo's inner display upright in the laptop pose, where the fold's band
    /// begins; the picture stays above it, the deck below lies flat (nil anywhere else).
    static func room(size: CGSize, insets: Insets, choice: Room, topIsStatusBar: Bool = false, foldTop: CGFloat? = nil) -> CGRect {
        var top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0
        switch choice {
        case .screen: break
        case .clearOfHousing:
            top = insets.top; left = insets.left; right = insets.right
        case .safeArea:
            top = insets.top; left = insets.left; right = insets.right; bottom = insets.bottom
        }
        if topIsStatusBar { top = 0 }
        var rect = CGRect(x: left, y: top, width: max(0, size.width - left - right), height: max(0, size.height - top - bottom))
        if let foldTop, foldTop > rect.minY, foldTop < rect.maxY {
            rect.size.height = foldTop - rect.minY
        }
        return rect
    }

    /// The room the picture has with the controls hidden (`room`), measured from the stream screen's reader whether they
    /// show now or not: the whole window is the reader plus the safe area it keeps (`readerInsets`, its own: none while
    /// hidden, when it ignores every edge; the top, the sides and no bottom while the controls show), and the fold's top,
    /// in the reader's space, moves down by the top it keeps. The viewport's `room` (phase 2b of
    /// docs/virtual-desktop-plan.md): the controls, the drawer, Settings or the keyboard coming and going never change it,
    /// and a turn, a fold or a resized window does, so the Mac tells a turn from a tap on Full Screen by it (its Virtual
    /// Desktop is sized to the panel, the space the picture has, since 2026-11-24).
    static func hiddenRoom(reader: CGSize, readerInsets: Insets, insets: Insets, choice: Room, topIsStatusBar: Bool = false,
                           foldTop: CGFloat? = nil) -> CGRect {
        let whole = CGSize(width: reader.width + readerInsets.left + readerInsets.right,
                           height: reader.height + readerInsets.top + readerInsets.bottom)
        return room(size: whole, insets: insets, choice: choice, topIsStatusBar: topIsStatusBar,
                    foldTop: foldTop.map { $0 + readerInsets.top })
    }

    // MARK: Words

    enum Copy {
        /// The hint's two lines.
        static var hintTitle: String { String(localized: "Controls hidden") }
        static var hintLine: String { String(localized: "Swipe in from the left edge to bring them back.") }
        /// VoiceOver, every time it hides.
        static var announcement: String { String(localized: "Sill’s controls are hidden. Use the Show Controls action, or the escape gesture, to bring them back.") }
        /// VoiceOver, when they come back.
        static var shownAnnouncement: String { String(localized: "Sill’s controls are back.") }
        /// The hidden picture as one element, for VoiceOver, Switch Control and Voice Control.
        static func pictureLabel(mac: String) -> String { String(localized: "\(mac)’s picture. Sill’s controls are hidden.") }
        static let action = String(localized: "Show Controls")
        /// The hint's card when Settings › Full Screen did not hide the controls after all: never in silence (issue #472).
        static let refusedTitle = String(localized: "The controls stay for now")
        /// Why, and what to do: the reason that would bring them straight back, or (nil) something open over the picture. No
        /// line for the tour and a pairing, which are on screen themselves.
        static func refusedLine(_ reason: ShowReason?, mac: String) -> String? {
            switch reason {
            case .tour?, .pairing?: return nil
            case .linkLine?: return String(localized: "Full Screen works again once the connection keeps up.")
            case .locked?, .offConsoleView?: return String(localized: "Full Screen works once \(mac) is unlocked.")
            case .nothingStreams?: return String(localized: "Pick a window or the Desktop first.")
            case .window?: return notOffered
            case nil: return String(localized: "Close what’s open over the picture first.")
            }
        }
        /// The words under Settings' Full Screen: what it does; while it is gray, why (until 2026-12 a gray row said so for the
        /// window's size alone, issue #472).
        static func rowNote(_ reason: ShowReason?, mac: String) -> String { reason.flatMap { refusedLine($0, mac: mac) } ?? footnote }
        /// The device's lines for the Mac's log (ClientStats.note): why a tap hid nothing, and what brought the controls back
        /// with nobody asking.
        static func refusedNote(_ reason: ShowReason?) -> String {
            "Full Screen: the controls stayed (\(reason?.rawValue ?? "something is open over the picture"))."
        }
        static func cameBackNote(_ why: String) -> String { "Full Screen: the controls came back by themselves (\(why))." }
        /// Voice Control's names for it.
        static var inputLabels: [String] { [String(localized: "Show Controls"), String(localized: "Show Sill")] }
        /// Settings › This iPad › Full Screen.
        static let rowTitle = String(localized: "Full Screen")
        static let rowHint = String(localized: "Hides Sill’s controls.")
        static let footnote = String(localized: "Hides Sill’s controls, so only the picture shows. Swipe in from the left edge to bring them back.")
        /// Settings › Start in Full Screen, and the line under it (#416).
        static let startTitle = String(localized: "Start in Full Screen")
        static let startFootnote = String(localized: "Hides Sill’s controls each time you connect, once the picture comes.")
        /// Settings › This iPad › Shake to Show Controls, and the line under it.
        static var shakeTitle: String { String(localized: "Shake to Show Controls") }
        static func shakeFootnote(device: String) -> String { String(localized: "Shaking your \(device) brings the controls back too.") }
        /// Under the row while Sill's window does not fill the screen.
        static var notOffered: String { String(localized: "Full Screen works while Sill fills the screen.") }
    }
}
