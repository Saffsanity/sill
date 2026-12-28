import Foundation
import CoreGraphics

// The first-run tour of the stream screen (docs/first-run-walkthrough-plan.md): the rules, pure.
// What each layout's tour teaches and where it points, when it shows by itself, what it remembers,
// where it goes after a rotation, where its card sits, and every word it says. Foundation and
// CoreGraphics only, so it compiles with swiftc beside the pure files whose words it borrows (the switches'
// titles: TouchHold, FullScreenPolicy; Tests/checks/tour). TourOverlay.swift
// draws it, StreamScreen feeds it.
//
// Two parts since tour version 3 (0.7; Noah, 2026-11-29: "please update the tutorial to account for the
// new features. Since it seems sort of bloated, maybe you can freshen it up? Want it to be sleeker."):
// the basics, a card for each part of the screen, for a device's first picture; and What's New, one card
// of what this release adds, once on a device that used an earlier Sill. A release replaces What's New
// (`whatsNewRows`, a higher `version`; it says no version number, Noah, 2026-12-28); the basics change only with
// the controls. The tour of Settings is a third, over Settings itself: SettingsTourPolicy.

// MARK: - Steps, layouts and targets

/// One card of the tour: what it teaches. `allCases` is the tour's order, where things are: the
/// picture first, then the bar from left to right, then Settings at its end, then down the laptop
/// half; What's New, which is no part of the screen, last. The basics are `TourPolicy.steps`; What's
/// New is owed apart from them (`TourPolicy.owed`), saved as "whatsNew" in `Sill.tourSeen` once
/// passed, and cleared from it when a release brings a new one (`TourPolicy.upgraded`). Tour version
/// 2's "sharing" (the clipboard's and the sound's card, 0.6) is gone: a saved name this build does not
/// know is ignored.
enum TourTopic: String, CaseIterable, Comparable {
    case touch, bar, settings, laptop, whatsNew

    static func < (a: TourTopic, b: TourTopic) -> Bool { a.rank < b.rank }
    private var rank: Int { TourTopic.allCases.firstIndex(of: self) ?? 0 }
}

/// The layouts the tour knows: the bar over the picture (the Duo's inner and outer displays on
/// their side, phones and iPads held sideways); the laptop layout's halves held upright (the Duo's
/// inner display, an iPad, an iPad window narrower than 600 pt), the window bar and the keys under
/// the picture's half; and a phone held upright (`PhonePortraitLayout`: the picture in a 16:10 pane
/// at the top, then row 1 with Apps, Aa, Keyboard, Desktop and Settings, the thumbnails, six keys
/// and the trackpad; the Duo's outer display upright too). A phone with Larger Picture in effect (the
/// switch on while a window streams: no thumbnails, a taller picture) is still `.phone` to the rule,
/// so switching it, or a switch between the Desktop and a window that brings it or takes it away, is
/// no turn; only its bar card's targets and words differ (`thumbnails`).
enum TourLayout: String, Hashable {
    case landscape, portrait, phone

    /// Held upright: the halves or a phone's rows, both with the keys and the trackpad.
    var upright: Bool { self != .landscape }
}

/// What a step lights: each reported by its view as a frame in the stream screen's space. `apps` is
/// a phone's row 1 Apps button, lit only where the thumbnails are hidden (Larger Picture); `menus`
/// the Menus button, which reports itself wherever it is drawn (MacMenuButton), so only while the
/// Mac sent menus and the bar has room for it; `desktop` the Desktop button, in every bar (tour
/// version 3, which names Aa and the Keyboard button no more: they sit inside the bar card's one lit
/// span, between the windows and Desktop, with no target of their own).
enum TourTarget: String, CaseIterable, Hashable {
    case stream, apps, strip, menus, desktop, settings, keys, trackpad
}

/// What this device remembers (UserDefaults `Sill.tourSeen`, `Sill.tourSkipped`): the steps passed
/// with Next or Done, and whether Skip was ever tapped. Beside them `Sill.tourVersion`, the tour's
/// version they are of: a memory of an older one is cleared once (`TourPolicy.upgraded`).
struct TourMemory: Equatable {
    var seen: Set<TourTopic> = []
    var skipped = false

    init(seen: Set<TourTopic> = [], skipped: Bool = false) {
        self.seen = seen
        self.skipped = skipped
    }

    /// From the saved topic names: a name this build does not know is ignored.
    init(names: [String], skipped: Bool) {
        self.init(seen: Set(names.compactMap(TourTopic.init(rawValue:))), skipped: skipped)
    }

    /// This memory and what is stored, which another window of Sill may have added to since this one read it: a step passed
    /// or a Skip there stays. A memory only grows, but for a new version's one clearing (`TourPolicy.upgraded`), done before.
    func joining(_ stored: TourMemory) -> TourMemory {
        TourMemory(seen: seen.union(stored.seen), skipped: skipped || stored.skipped)
    }

    /// What is saved: the topics seen, in the tour's order.
    var names: [String] { TourTopic.allCases.filter { seen.contains($0) }.map(\.rawValue) }
}

// MARK: - When it shows by itself

/// What the rule looks at, at one moment of a session. Times are `ProcessInfo.systemUptime`.
struct TourMoment: Equatable {
    var now: Double
    /// This session's first picture: the Mac's first window list, a frame size and a source.
    var pictureAt: Double?
    /// When the layout on screen (portrait or landscape) began.
    var layoutAt: Double
    /// This session's picture has had its decision.
    var decided: Bool
    /// The last touch anywhere on the screen, or input sent to the Mac.
    var lastActivityAt: Double?
    /// Touches on the screen now.
    var touchesDown: Int
    /// Something open (the Apps list, the Settings panel, a thumbnail's lights, the Aa ruler, the
    /// software keyboard, the pairing overlay or a link's confirmation), or the app not active.
    var busy: Bool
    /// This session has had its decision in this layout.
    var offered: Bool
    var voiceOver: Bool
    /// Release: always; Debug: only with `-SillTourState`.
    var enabled: Bool
}

enum TourReason: String, Equatable {
    /// Nothing to show here: all of it seen, skipped, already decided, or the tour off.
    case nothingOwed
    /// Something was touched or sent since the picture, or since the turn.
    case used
    /// A touch still down, or something open, at the decision.
    case busy
}

enum TourDecision: Equatable {
    /// Show these steps now.
    case show([TourTopic])
    /// Ask again at this time (nil: at the next change).
    case wait(until: Double?)
    /// Not in this session and layout. The caller marks the layout offered and the picture decided
    /// on any pass or show that comes once there is a picture.
    case pass(TourReason)
}

/// What the automatic tour decided in a session. It outlives the session's stream screen
/// (StreamClient keeps it), so the automatic reconnect's session can go on with it
/// (`TourPolicy.nextSession`).
struct TourSession: Equatable {
    /// The picture's decision was made.
    var decided = false
    /// The layouts that had their decision.
    var offered: Set<TourLayout> = []
    /// A run is on screen, or put aside under the pairing overlay.
    var running = false
}

// MARK: - A run of the tour

/// The tour on screen: its steps, the one showing, and those this run has passed.
struct TourRun: Equatable {
    var steps: [TourTopic]
    var at: TourTopic
    var passed: Set<TourTopic> = []
    /// Take the Tour (every step of the layout), not the automatic tour (the steps owed).
    var replay: Bool

    var index: Int { steps.firstIndex(of: at) ?? 0 }
    var count: Int { steps.count }
    var isLast: Bool { at == steps.last }
    var isFirst: Bool { at == steps.first }
    /// The laptop card's subtitle is its own only when it starts a run.
    var firstOfRun: Bool { isFirst }
}

// MARK: - Where the card goes

struct TourTail: Equatable {
    enum Edge: String, Equatable { case up, down }
    var edge: Edge
    /// The tip's x, in the screen's space.
    var x: CGFloat
}

struct TourPlacement: Equatable {
    var card: CGRect
    var tail: TourTail?
    /// The card covers its step's lit part (a room too small beside it): the dim then has no cutout
    /// and no ring, since what is left of them would peek out beside the card as slivers.
    var coversTargets = false
}

// MARK: - The words

/// A stretch of a row's words; `strong` is a control's name (as its screen writes it), set semibold.
struct TourSpan: Equatable {
    var text: String
    var strong = false
}

struct TourRow: Equatable {
    /// An SF Symbol (iOS 17.0 or older), decorative: VoiceOver never reads it.
    var symbol: String
    var spans: [TourSpan]
    /// What VoiceOver reads for the row: its words, but the key row's caps by their full names.
    var spoken: String
    var text: String { spans.map(\.text).joined() }
}

/// What some of the words depend on, on this Mac and this device as they are now (StreamScreen
/// builds it at each render): a row about something this Mac or this device lacks is left out or
/// worded for that, never said wrong.
struct TourFeatures: Equatable {
    /// The Menus button is on screen (its target reported: the Mac sent menus, and the bar holds it).
    var menus: Bool
    /// This device's Hold, Then Drag is on (TouchHold, PR #292): a hold on the picture right-clicks at its
    /// lift, or drags once it moves; off, a hold right-clicks at once. On unless set, as the switch itself
    /// (`TouchHold.defaultOn`; Noah, 2026-11-20); StreamScreen always passes the switch.
    var holdThenDrag = true
    /// The Desktop button's stops, the Mac's screens and the Virtual Desktop (`WindowList.desktopDisplays`,
    /// DesktopDisplays): 1 for one screen, or a Mac that says nothing of them; from 2 a tap on Desktop
    /// while it streams steps to the next.
    var desktopStops = 1
    /// The last stop is the Virtual Desktop (`WindowList.desktopVirtual`); only with two stops or more.
    var virtualDesktopStop = false
    /// …and this device's button counts from it (Start on the Virtual Desktop, off unless turned on; a Mac that takes it).
    var virtualDesktopFirst = false
    /// Full Screen can hide the controls here: Sill's window covers the screen (FullScreenPolicy.offered).
    var fullScreen = true
    /// Pinch is Zoom on ‹Mac›, and the Mac takes the pinch (PinchRouting, PR #261): two fingers pinch what is under
    /// them on the Mac, not the picture. Zoom Picture unless chosen.
    var pinchOnMac = false
    /// …and Rotate on ‹Mac› is on: they turn it too.
    var rotateOnMac = false
    /// This device's Touch Mode (TouchMode, #178): true for Trackpad, the whole picture a trackpad over direct touch,
    /// whose own card the picture's step then shows; nil where it is not offered (the iPad app on a Mac). Direct
    /// Touch unless chosen.
    var trackpadMode: Bool? = false
    /// Native Touch acts here (TouchMode.native chosen, and the Mac can): the fingers are touches on the Mac, so the picture's step
    /// has a card of its own.
    var nativeTouch = false
    /// What this Mac takes of this device or gives it, each as Settings offers it: the camera (CameraPolicy.row), the microphone
    /// (MicrophonePolicy), files from the Mac (FilePolicy.deviceGets) and game controllers (`WindowList.gamepads`).
    var mac = TourMac()
    /// This device is an iPhone Duo; closed, its bar card has no room for the widgets' line.
    var duo = false
    var closedDuo = false
    /// Sill's widgets can stand on this device's Home Screen (not on a Mac that runs the iPad app), and its button in Control Center
    /// (iOS 18 and later).
    var widgets = true
    var controlCenter = true
    /// The key row on screen, as it reports itself (KeyRow): more than one page of keys, and Mic and Camera among them.
    var keyRow = TourKeyRow()
    /// This Duo's Laptop Keyboard: nil where it is not offered.
    var laptopKeyboard: TourLaptop? = nil
}

/// What the Mac of this session takes and gives (TourFeatures, SettingsTourFacts).
struct TourMac: Equatable {
    var camera = false
    var microphone = false
    var getFiles = false
    var games = false
    /// It does keys of the row by itself, its shortcuts among them (kind 67, MacKeyLink).
    var runsKeys = false
    /// It runs a Sill from before all of these, which it says itself (a version, and nothing of the camera).
    var older = false
}

/// What the key row on screen has.
struct TourKeyRow: Equatable {
    var pages = false
    var mic = false
    var camera = false
    /// Laptop Keyboard stands in its place, but for a card that has it step aside (`clearsLaptopKeyboard`).
    var laptop = false
}

/// Laptop Keyboard as the keys' card finds it: off; on, but not in the key row's place now (put away, or the pose it needs is not
/// there); or standing there, with the trackpad under it, which the card then is about.
enum TourLaptop: Equatable { case off, on, shows }

struct TourCopy: Equatable {
    var title: String
    var subtitle: String?
    var rows: [TourRow]
    /// Where the lit part is, as VoiceOver's hint on the title.
    var hint: String
    /// After the title: what the card is about is still being tried (TouchMode.badge).
    var badge: String? = nil
}

// MARK: - The rules

enum TourPolicy {
    /// A second after the picture, or after a turn, with nothing happening in it.
    static let beat = 1.0

    /// The basics of a layout, in order: three sideways (the picture, the bar, Settings), four upright
    /// (and the keys with the trackpad). Under VoiceOver the picture's step goes: VoiceOver takes its
    /// gestures for itself, and the picture is no accessibility element. What's New is no basic.
    static func steps(_ layout: TourLayout, voiceOver: Bool) -> [TourTopic] {
        let all: [TourTopic] = layout == .landscape ? [.touch, .bar, .settings] : [.touch, .bar, .settings, .laptop]
        return voiceOver ? all.filter { $0 != .touch } : all
    }

    /// The steps only this layout has: all a turn offers. Upright: the keys and the trackpad;
    /// sideways: none.
    static func only(_ layout: TourLayout) -> [TourTopic] {
        layout.upright ? [.laptop] : []
    }

    /// What each step lights. The bar card: the windows (the strip; a phone with Larger Picture in effect,
    /// whose thumbnails are hidden, its row 1 Apps button instead), the Menus button where it is drawn (after
    /// the strip; a phone's at the end of row 2, under Settings, or with Larger Picture in row 1 after Apps;
    /// while it is not, the rest), and Desktop, as one span that takes in Aa and Keyboard between them.
    /// `thumbnails`: false for a phone with Larger Picture in effect (a window streaming with the switch on:
    /// PhonePortraitLayout.largerPicture(switchOn:streaming:)); with the Desktop streaming the switch changes
    /// nothing, and the thumbnails show. Settings and What's New light the Settings button: What's New is
    /// mostly its switches.
    static func targets(_ topic: TourTopic, _ layout: TourLayout, thumbnails: Bool = true) -> [TourTarget] {
        switch topic {
        case .touch: return [.stream]
        case .bar where layout == .phone && !thumbnails: return [.apps, .menus, .desktop]
        case .bar: return [.strip, .menus, .desktop]
        case .settings, .whatsNew: return [.settings]
        case .laptop: return [.keys, .trackpad]
        }
    }

    /// The steps this device is owed in a layout: the basics not yet seen (none once skipped), then What's
    /// New until it has been passed, even after a Skip of the basics: it is how a device learns of a switch
    /// that came off (Noah's reason for the tour), and it shows once.
    static func owed(_ layout: TourLayout, voiceOver: Bool, _ m: TourMemory) -> [TourTopic] {
        let basics = m.skipped ? [] : steps(layout, voiceOver: voiceOver).filter { !m.seen.contains($0) }
        return basics + (m.seen.contains(.whatsNew) ? [] : [.whatsNew])
    }

    /// The automatic tour's one decision per session and layout (§4): at the picture, or at the
    /// first turn after it, a beat later and only if nothing has happened since.
    static func automatic(_ m: TourMoment, _ layout: TourLayout, _ memory: TourMemory) -> TourDecision {
        guard m.enabled else { return .pass(.nothingOwed) }
        guard !m.offered else { return .pass(.nothingOwed) }
        guard let picture = m.pictureAt else { return .wait(until: nil) }
        // Before the picture's decision every step owed in this layout, from the picture or from
        // a rotation during the beat, which starts it again. After it, a turn: only the steps this
        // layout has alone, from the turn, or from the picture of a session that went on with an
        // earlier one's decision (the automatic reconnect's: `nextSession`) in a layout that one
        // never decided in.
        let owedHere = owed(layout, voiceOver: m.voiceOver, memory)
        let list = m.decided ? owedHere.filter { only(layout).contains($0) } : owedHere
        let opens = max(picture, m.layoutAt)
        if list.isEmpty { return .pass(.nothingOwed) }
        if let activity = m.lastActivityAt, activity >= opens { return .pass(.used) }
        if m.now < opens + beat { return .wait(until: opens + beat) }
        if m.touchesDown > 0 { return .pass(.busy) }
        if m.busy { return .pass(.busy) }
        return .show(list)
    }

    // MARK: Memory

    /// The tour's version: 4 since 0.8, a new What's New; 3 was 0.7's, the basics and What's New (version 2, 0.6, marked its new
    /// rows "New:" and showed the whole tour once more). Raise it when a release brings a new What's New: a
    /// device that used an earlier Sill sees that card once, and its basics stay as they were.
    static let version = 4
    /// The oldest version whose memory of the basics still holds: an older one (0.5 and 0.5.1 stored
    /// none) shows the basics once more. Raise it only when the basics change enough to show again.
    static let basicsSince = 2

    /// What is saved, as this version reads it (TourStore, at the stream screen), and whether to write
    /// it back with this version:
    /// - this version's memory, or a later build's (back on this one after a downgrade): kept as it is,
    ///   nothing written, its version never lowered;
    /// - from `basicsSince` on (0.6's, 0.7's): the basics as they were (seen, skipped), What's New owed;
    /// - older, or with no version at all: the basics once more (nothing seen, not skipped); What's New
    ///   owed too on a device that had used Sill (something seen or skipped), and passed on a fresh
    ///   install, whose basics name what it needs.
    /// Idempotent: SwiftUI makes a TourStore at every StreamScreen init, and each reads what the first wrote.
    static func upgraded(_ saved: TourMemory, savedVersion: Int?) -> (memory: TourMemory, write: Bool) {
        if let v = savedVersion, v >= version { return (saved, false) }   // this version's, or a later build's
        if let v = savedVersion, v >= basicsSince {
            var kept = saved
            kept.seen.remove(.whatsNew)
            return (kept, true)
        }
        let used = !saved.seen.isEmpty || saved.skipped
        return (TourMemory(seen: used ? [] : [.whatsNew]), true)
    }

    /// Next or Done passed a step.
    static func passed(_ t: TourTopic, _ m: TourMemory) -> TourMemory {
        var memory = m
        memory.seen.insert(t)
        return memory
    }

    /// Skip: no automatic tour of the basics again on this device. Take the Tour still shows it.
    static func skipped(_ m: TourMemory) -> TourMemory {
        var memory = m
        memory.skipped = true
        return memory
    }

    /// Skip on a card (Esc and VoiceOver's escape gesture are Skip too): in the automatic tour it
    /// turns the basics off for good on this device (`skipped`), and passes What's New when this run
    /// held it (it would come back alone next time); in Take the Tour it only closes the run, since the
    /// person asked for that one, and what the automatic tour still owes (the upright card, What's
    /// New) stays owed.
    static func skip(_ run: TourRun, _ m: TourMemory) -> TourMemory {
        if run.replay { return m }
        let off = skipped(m)
        return run.steps.contains(.whatsNew) ? passed(.whatsNew, off) : off
    }

    // MARK: Sessions

    /// A new session's start. The automatic reconnect's session (a Wi-Fi drop, the Mac waking, an
    /// eviction after a trip to another app, Sill.app relaunched) goes on with the last session's
    /// decisions, so someone who started at once is not walked through the tour when the picture
    /// comes back; unless the last one ended before its picture's decision, or in the middle of a
    /// run, which then comes back with a beat of its own. A session the person starts (a row's
    /// tap, pairing, a link, a launch) decides afresh.
    static func nextSession(after last: TourSession, reconnected: Bool) -> TourSession {
        guard reconnected, last.decided, !last.running else { return TourSession() }
        return TourSession(decided: true, offered: last.offered, running: false)
    }

    // MARK: Runs

    /// The automatic tour: the steps owed, from the first.
    static func run(owed list: [TourTopic]) -> TourRun? {
        guard let first = list.first else { return nil }
        return TourRun(steps: list, at: first, replay: false)
    }

    /// Take the Tour: the basics of the layout on screen (under VoiceOver, less what it leaves out),
    /// from `start` when the layout has it, else from the first. `start` What's New: its own run.
    static func replay(_ layout: TourLayout, voiceOver: Bool, from start: TourTopic? = nil) -> TourRun? {
        if start == .whatsNew { return whatsNewRun }
        let list = steps(layout, voiceOver: voiceOver)
        guard let first = list.first else { return nil }
        let at = start.flatMap { list.contains($0) ? $0 : nil } ?? first
        return TourRun(steps: list, at: at, replay: true)
    }

    /// Settings › What's New: that card alone, in every layout.
    static let whatsNewRun = TourRun(steps: [.whatsNew], at: .whatsNew, replay: true)

    /// Next or Done: the step showing is passed; the next step, or nil when that was the last.
    static func next(_ run: TourRun) -> TourRun? {
        var moved = run
        moved.passed.insert(run.at)
        guard let i = run.steps.firstIndex(of: run.at), i + 1 < run.steps.count else { return nil }
        moved.at = run.steps[i + 1]
        return moved
    }

    /// Back: the card before, nil on the first. What was passed stays passed.
    static func back(_ run: TourRun) -> TourRun? {
        guard let i = run.steps.firstIndex(of: run.at), i > 0 else { return nil }
        var moved = run
        moved.at = run.steps[i - 1]
        return moved
    }

    /// Whether Sill's own keyboard steps aside for the card (LaptopKeyboard.Situation.tour): the bar's and Settings' cards point at
    /// the window bar, which it stands in the place of; the keys' card is about that keyboard where it is on.
    static func clearsLaptopKeyboard(_ run: TourRun?) -> Bool { run.map { $0.at != .laptop } ?? false }

    /// A layout change mid-run (a rotation, a resize, the Duo folded): the run as the new layout
    /// has it, or nil when that layout has nothing left of it (the tour ends, nothing more saved).
    /// Its steps are the new layout's basics (Take the Tour: all of them; the automatic tour: those
    /// owed, and those this run passed, so the count goes on where it was), then What's New when the
    /// run holds it; Settings › What's New stays that card alone. The step on screen stays when the new
    /// layout has it; otherwise the next step after it that this run has not passed.
    static func carry(_ run: TourRun, to layout: TourLayout, voiceOver: Bool, memory: TourMemory) -> TourRun? {
        let basics = run.steps == [.whatsNew] ? [] : steps(layout, voiceOver: voiceOver)
        let all = basics + (run.steps.contains(.whatsNew) ? [.whatsNew] : [])
        let list = run.replay ? all : all.filter { !memory.seen.contains($0) || run.passed.contains($0) }
        var carried = run
        carried.steps = list
        if list.contains(run.at) { return carried }
        guard let next = list.first(where: { $0 > run.at && !run.passed.contains($0) }) else { return nil }
        carried.at = next
        return carried
    }

    // MARK: Where the card goes

    /// From the screen's edges; the bottom one sits above the home indicator.
    static let margin: CGFloat = 16
    /// Between a card and the targets it sits beside.
    static let gap: CGFloat = 12
    static let tailSize = CGSize(width: 16, height: 7)
    /// The tail's tip keeps this far from the card's corners, so its base stays on the straight edge.
    static let tailCorner: CGFloat = 28
    /// Upright, a tail points down only at targets that begin this close below the card.
    static let tailReach: CGFloat = 48
    /// The cutout is this much larger than its targets all round.
    static let cutoutOutset: CGFloat = 4
    /// The least room beside its targets a card takes: its footer and a line or two of words at the
    /// largest text size. Only a smaller room (a tiny window) makes a card cover its targets.
    static let minimumRoom: CGFloat = 200

    /// The card's width: 360 pt; 480 on a screen held sideways that is under 520 pt tall (a phone,
    /// the Duo's outer display), where height is what runs out; 560 at accessibility text sizes;
    /// never more than the screen less its margins, nor, across the book pose's fold, than the page
    /// its `targets` are on (DuoPosture.pageWidth), so the card stays beside them.
    static func width(screen: CGSize, layout: TourLayout, accessibilityText: Bool, fold: FoldInfo = .inferred,
                      targets: CGRect? = nil) -> CGFloat {
        let short = layout == .landscape && screen.height < 520
        let preferred: CGFloat = accessibilityText ? 560 : (short ? 480 : 360)
        let page = DuoPosture.pageWidth(screenWidth: screen.width, margin: margin, fold: fold, for: targets) ?? .infinity
        return max(0, min(preferred, page, screen.width - 2 * margin))
    }

    /// The crease of the Duo half-folded upright, its laptop pose: on iOS 27.1 the top of the fold's
    /// real band; before it `ConnectLayout.topHalf`'s rule (taller than wide, 600 to 740 pt wide,
    /// under 1100 pt tall), where it is the portrait layout's own split (DuoPosture.crease). Nothing
    /// of the tour crosses it.
    static func crease(_ screen: CGSize, _ fold: FoldInfo = .inferred) -> CGFloat? {
        guard let band = DuoPosture.crease(screen, fold) else { return nil }
        if case .inferred = fold { return band.top.rounded() }
        return band.top
    }

    /// The lit part: the step's targets as one rectangle, `cutoutOutset` larger all round and
    /// clipped to the screen.
    static func cutout(_ targets: [CGRect], screen: CGSize) -> CGRect? {
        let found = targets.filter { !$0.isNull && !$0.isEmpty }
        guard let first = found.first else { return nil }
        let union = found.dropFirst().reduce(first) { $0.union($1) }
        let lit = union.insetBy(dx: -cutoutOutset, dy: -cutoutOutset).intersection(CGRect(origin: .zero, size: screen))
        return lit.isNull || lit.isEmpty ? nil : lit
    }

    /// The cutout's corner radius: the picture's 12 plus the outset; the bar's buttons (Settings for
    /// What's New too) and the laptop half's caps and pad, 20.
    static func radius(_ topic: TourTopic) -> CGFloat {
        topic == .touch ? 16 : 20
    }

    /// Where the card goes, in the screen's space (§6.3). `card` is its width and the height its
    /// words want there; `targets` the union of what its step lights (nil before they are
    /// measured: centred in the picture); `stream` the picture's panel; `room`, with Larger Picture
    /// on a phone, the room the picture's frame sits at the top of, which counts as the picture's
    /// half (so a card can stand in the black under a short picture, its tail at row 1).
    ///
    /// - The picture's step: centred in the picture. Too tall for the picture, it grows toward the
    ///   top margin, then, upright without a crease, toward the bottom margin.
    /// - Sideways, a bar step: 12 pt below its targets, centred on them, with a tail up; too tall
    ///   for the room down to the bottom margin, as tall as that room, its words scrolling.
    /// - Upright: in the picture's half, so it never covers the laptop half it is about and never
    ///   crosses the crease; a lower step's bottom 12 pt above the picture's bottom, with a tail
    ///   down only when its targets begin within 48 pt and no crease lies between. Too tall for
    ///   that: it grows toward the top margin, then down to 12 pt above its targets (with a crease,
    ///   the picture's half), the same tail rule, its words scrolling past that.
    /// - A phone held upright has a short picture over its controls, whose rows sit in the middle
    ///   of the screen: a card too tall for the picture's pane stands 12 pt above its targets,
    ///   growing toward the top margin (from the top margin down, it would half cover a row), and
    ///   one that does not fit above them goes 12 pt under them when it fits there, or when the
    ///   room there is the larger (and holds a card), with a tail up, as sideways. The laptop
    ///   card's targets reach the bottom, so it stays above them.
    /// - A card never covers its own step's targets, so the lit control stays in view at every text
    ///   size; only a room beside them smaller than `minimumRoom` makes it grow over them (toward
    ///   the top sideways, toward the bottom margin upright), with no tail, `coversTargets`.
    /// - Past the whole screen less its margins (with a crease, the upper half), a card is as tall
    ///   as the room, and its words scroll.
    /// - The book pose (the Duo half-folded sideways, `info` its fold): a card that would cross the
    ///   fold goes onto the page its middle is on, or the other when only that one holds it.
    static func place(card: CGSize, targets: CGRect?, isStream: Bool, screen: CGSize, layout: TourLayout,
                      stream: CGRect, room: CGRect? = nil, bottomInset: CGFloat, fold info: FoldInfo = .inferred) -> TourPlacement {
        let w = card.width
        let h = max(0, card.height)
        let top = margin
        let bottom = max(top, screen.height - margin - max(0, bottomInset))
        let fold = crease(screen, info)
        // Upright, how low a card goes while it stays in the picture's half: the picture's, or with
        // Larger Picture its room's, which a short picture leaves black below it.
        let half = room ?? stream
        let pictureBottom = min(bottom, max(top, min(half.maxY - gap, fold.map { $0 - margin } ?? .infinity)))

        func x(centredOn mid: CGFloat) -> CGFloat {
            DuoPosture.offTheFold(x: clamped(mid), width: w, screenWidth: screen.width, margin: margin, fold: info)
        }
        func clamped(_ mid: CGFloat) -> CGFloat {
            let lo = margin, hi = screen.width - margin - w
            return hi < lo ? (screen.width - w) / 2 : min(max(mid - w / 2, lo), hi)
        }
        func tip(_ card: CGRect, _ mid: CGFloat) -> CGFloat {
            card.width < 2 * tailCorner ? card.midX : min(max(mid, card.minX + tailCorner), card.maxX - tailCorner)
        }

        guard !isStream, let t = targets, !t.isNull, !t.isEmpty else {
            // The picture's step (or targets not measured yet): centred in the picture, then
            // toward the top; upright on a screen without a crease, also toward the bottom.
            let lowest = layout == .landscape ? bottom : pictureBottom
            let cardX = x(centredOn: stream.midX)
            if lowest - h >= top {
                let y = min(max(stream.midY - h / 2, top), lowest - h)
                return TourPlacement(card: CGRect(x: cardX, y: y, width: w, height: h), tail: nil)
            }
            let reach = layout.upright && fold == nil ? bottom : lowest
            return TourPlacement(card: CGRect(x: cardX, y: top, width: w, height: min(h, reach - top)), tail: nil)
        }

        let cardX = x(centredOn: t.midX)
        let lit = t.insetBy(dx: -cutoutOutset, dy: -cutoutOutset)
        if layout == .landscape {
            // Below the bar's targets, as tall as its words or as the room down to the bottom
            // margin; only a room too small for a card makes it grow toward the top, over them.
            let below = t.maxY + gap
            let room = bottom - below
            if h <= room || room >= minimumRoom {
                let rect = CGRect(x: cardX, y: below, width: w, height: min(h, room))
                return TourPlacement(card: rect, tail: TourTail(edge: .up, x: tip(rect, t.midX)))
            }
            let y = max(top, bottom - h)
            let rect = CGRect(x: cardX, y: y, width: w, height: min(h, bottom - y))
            return TourPlacement(card: rect, tail: nil, coversTargets: rect.intersects(lit))
        }

        // Upright: a tail down only at targets that begin within 48 pt, with no crease between.
        func tailDown(_ rect: CGRect) -> TourTail? {
            let reaches = t.minY >= rect.maxY && t.minY - rect.maxY <= tailReach
            let noFold = fold.map { !(rect.maxY <= $0 && $0 <= t.minY) } ?? true
            return reaches && noFold ? TourTail(edge: .down, x: tip(rect, t.midX)) : nil
        }
        // Its bottom 12 pt above the picture's bottom while it fits in the picture's half.
        if pictureBottom - h >= top {
            let rect = CGRect(x: cardX, y: pictureBottom - h, width: w, height: h)
            return TourPlacement(card: rect, tail: tailDown(rect))
        }
        // Too tall: from the top margin down to 12 pt above its targets (with a crease, the
        // picture's half); on a phone under its targets when it fits there, or when that room is
        // the larger; only a room too small for a card makes it grow toward the bottom margin, over
        // them.
        let above = fold == nil ? min(bottom, max(top, t.minY - gap)) : pictureBottom
        if layout == .phone && h > above - top {
            let under = t.maxY + gap
            let room = bottom - under
            if h <= room || (room > above - top && room >= minimumRoom) {
                let rect = CGRect(x: cardX, y: under, width: w, height: min(h, room))
                return TourPlacement(card: rect, tail: TourTail(edge: .up, x: tip(rect, t.midX)))
            }
        }
        if fold != nil || h <= above - top || above - top >= minimumRoom {
            // A phone's card stands on its targets; the halves' grows from the top margin, over the
            // picture, which is the most room there is.
            let y = layout == .phone ? max(top, above - h) : top
            let rect = CGRect(x: cardX, y: y, width: w, height: min(h, above - top))
            return TourPlacement(card: rect, tail: tailDown(rect))
        }
        let rect = CGRect(x: cardX, y: top, width: w, height: min(h, bottom - top))
        return TourPlacement(card: rect, tail: nil, coversTargets: rect.intersects(lit))
    }

    /// The card's shadow: how far it is blurred, and how far down it falls.
    static let shadowRadius: CGFloat = 30
    static let shadowDrop: CGFloat = 24

    /// Whether a card at `card` would throw its shadow on what its step lights: it stands over its targets and the
    /// shadow falls as far as their lit part. Such a card has no shadow (TourCard), or the buttons it points at would
    /// look switched off. The picture's card lies in its lit part, and one under the bar throws it away from there.
    static func shades(card: CGRect, targets: CGRect?, isStream: Bool) -> Bool {
        guard !isStream, let t = targets, !t.isNull, !t.isEmpty, t.minY >= card.maxY else { return false }
        return t.minY - cutoutOutset < card.maxY + shadowDrop + shadowRadius
    }

    // MARK: The words (§7)

    static var skipTitle: String { String(localized: "Skip") }
    static var nextTitle: String { String(localized: "Next") }
    static var doneTitle: String { String(localized: "Done") }
    /// The arrow beside Next, for VoiceOver: the first-time setup's word for it.
    static var backTitle: String { String(localized: "Back (to the page before)", defaultValue: "Back", comment: "The first-time setup's button to the page before; \"Back\" alone is the back camera") }
    static var skipHint: String { String(localized: "Ends the tour. Take the Tour in Settings shows it again.") }
    /// What's New's own button where Skip would be (its card is always a run's last): Done, then Settings.
    static var openSettingsTitle: String { String(localized: "Open Settings") }
    static var openSettingsHint: String { String(localized: "Closes this and opens Settings.") }
    /// Settings' tour group, this device's part, before the version: Take the Tour, then What's New.
    static var takeTourTitle: String { String(localized: "Take the Tour") }
    static func takeTourHint(device: String) -> String { String(localized: "Shows how to use Sill on this \(device).") }
    static var whatsNewTitle: String { String(localized: "What’s New") }
    /// The tour of Settings (SettingsTourPolicy), between the two.
    static var settingsTourTitle: String { String(localized: "Settings Tour") }
    static var whatsNewHint: String { String(localized: "Shows what’s new in Sill.") }
    /// Under the group's rows, on a Mac that runs the iPad app, which has no first questions (SetupCopy.settingsFootnote elsewhere).
    static func takeTourFootnote(device: String) -> String {
        String(localized: "Short tours of Sill’s controls and Settings on this \(device), and what’s new.")
    }

    /// The picture's card in Trackpad mode (TouchMode.trackpad).
    static let trackpadCardTitle = String(localized: "The Picture Is a Trackpad")
    /// Native Touch's (TourFeatures.nativeTouch).
    static let nativeCardTitle = String(localized: "The Picture Is a Touchscreen")

    /// The title as VoiceOver reads it: its place in the run, when the run has more than one card.
    static func spokenTitle(_ copy: TourCopy, index: Int, count: Int) -> String {
        let title = copy.badge.map { "\(copy.title), \($0)" } ?? copy.title
        return count > 1 ? String(localized: "\(title), step \(index + 1) of \(count)") : title
    }

    /// A step's card. ‹Mac› is the Mac's name ("your Mac" when there is none yet); ‹device› is
    /// "iPad" or "iPhone". Under VoiceOver the rows that name a gesture say VoiceOver's way instead,
    /// or go (the trackpad's, and the picture's hold, then drag: the trackpad and the picture are no
    /// accessibility elements, and VoiceOver has no drag or hold of its own). `keysOnItsSide`: the
    /// iPhone Duo open (its inner display), which shows the keys and the trackpad with the device
    /// turned on its side, so its words say so where an iPhone's say upright. `thumbnails`: false for
    /// a phone with Larger Picture in effect (a window streaming with the switch on), whose bar card
    /// is about Apps where the thumbnails were. `features`: what this Mac and this device have now;
    /// a row about what they lack is left out or worded for that. `deviceSymbol`: this device's own (DeviceSymbol).
    ///
    /// Tour version 4 (0.8; Noah, 2026-12-28, of the mockup next/tour-080) put the widgets, the key row, Mic and Camera and Laptop
    /// Keyboard on the basics where they are, for a line each. Tour version 3 (0.7; Noah, 2026-11-29: "Want it to be sleeker"): one idea a card, at most four rows
    /// on a basic and five on What's New, each in the words of the screen it is about (a control's name as
    /// its button or row writes it). Gone from the basics, to their own rows' footnotes in Settings and the
    /// support page: the three-finger swipes, Virtual Display and Aa, Keyboard and a hardware keyboard, the
    /// clipboard, Send Audio and Mute, Reverse Scrolling, Hold to Show Window Controls, Larger Picture.
    static func copy(_ t: TourTopic, _ layout: TourLayout, mac: String, device: String,
                     voiceOver: Bool, firstOfRun: Bool, keysOnItsSide: Bool = false, thumbnails: Bool = true,
                     deviceSymbol: String? = nil, features: TourFeatures) -> TourCopy {
        let mac = named(mac)
        let iPad = device == "iPad"
        // The Settings button's place, which Settings and What's New light.
        let settingsHint = layout == .phone ? String(localized: "The last button in the row under the picture.") : String(localized: "The last button in the bar.")
        switch t {
        case .touch where features.trackpadMode == true:
            // Trackpad mode (TouchMode, #178; set A's card for the old tour, 7a9417cb, in this tour's four rows): the
            // whole picture is a trackpad, so its card says what the trackpad does there, and the pinch, which zooms
            // nothing while the trackpad lies over the picture, has no row. Each tap shares a row with its drag. On an
            // iPad the Apple Pencil still clicks and drags where it touches (TouchMode.taker: only a finger is the
            // trackpad's). The subtitle and the hint are direct touch's: the same picture.
            var direct = features
            direct.trackpadMode = false
            let touch = copy(.touch, layout, mac: mac, device: device, voiceOver: voiceOver, firstOfRun: firstOfRun,
                             keysOnItsSide: keysOnItsSide, thumbnails: thumbnails, features: direct)
            var rows = [row("hand.point.up.left", [strong("Drag"), plain(" to move the pointer, "), strong("tap"), plain(" to click where it is.")]),
                        row("hand.tap", [strong("Tap with two fingers"), plain(" to right-click, "), strong("drag with two fingers"), plain(" to scroll.")]),
                        row("hand.draw", [strong("Touch and hold"), plain(", "), strong("then drag"), plain(", to move a window or select text.")])]
            if iPad { rows.append(row("applepencil", [strong("Apple Pencil"), plain(" still clicks and drags where it touches.")])) }
            return TourCopy(title: trackpadCardTitle, subtitle: touch.subtitle, rows: rows, hint: touch.hint)
        case .touch where features.nativeTouch:
            // Native Touch (TouchMode.native; the setup of 2026-12-26 offers it before any tour): the apps on the Mac get the fingers
            // and decide what they do, so the card promises no click, scroll or right-click; a pinch is the app's and zooms no picture;
            // and the way out for an app that doesn't act on touches. The Pencil is the mouse it always is.
            var direct = features
            direct.nativeTouch = false
            let touch = copy(.touch, layout, mac: mac, device: device, voiceOver: voiceOver, firstOfRun: firstOfRun,
                             keysOnItsSide: keysOnItsSide, thumbnails: thumbnails, features: direct)
            var rows = [row("hand.tap", [strong("Tap"), plain(" and "), strong("drag"), plain(" as on a touchscreen: the app decides what they do.")]),
                        row("plus.magnifyingglass", [strong("Pinch"), plain(" goes to the app and doesn’t zoom the picture.")]),
                        row("gearshape", [plain("Some apps don’t act on touches. For those, choose "), strong(verbatim: TouchMode.direct.title), plain(" in Settings.")])]
            if iPad { rows.append(row("applepencil", [strong("Apple Pencil"), plain(" works as a mouse.")])) }
            return TourCopy(title: nativeCardTitle, subtitle: touch.subtitle, rows: rows, hint: touch.hint, badge: TouchMode.native.badge)
        case .touch:
            // The hold's row follows this device's Hold, Then Drag (TouchHold, PR #292): on, the default since
            // Noah's 2026-11-20, the drag after the scroll; off, the drag's row is the scroll's alone.
            var rows = [row("hand.tap", [strong("Tap"), plain(" to click, "), strong("touch and hold"), plain(" to right-click.")]),
                        features.holdThenDrag
                            ? row("hand.draw", [strong("Drag"), plain(" to scroll, or "), strong("hold, then drag"), plain(" to move a window or select text.")])
                            : row("hand.draw", [strong("Drag"), plain(" to scroll.")]),
                        // Pinch to zoom (StreamZoom, PR #196): this device's alone, 1× to 5× about the pinch. Under
                        // Pinch's Zoom on ‹Mac› (PinchRouting, PR #261) the pinch is the Mac's instead, and with
                        // Rotate on ‹Mac› a turn too.
                        features.pinchOnMac
                            ? row("plus.magnifyingglass", features.rotateOnMac
                                ? [strong("Pinch"), plain(" or "), strong("turn two fingers"), plain(" to zoom or rotate what’s under them on \(mac), as its trackpad would.")]
                                : [strong("Pinch"), plain(" to zoom what’s under your fingers on \(mac), as its trackpad would.")])
                            : row("plus.magnifyingglass", [strong("Pinch"), plain(" to zoom in, up to 5×.")])]
            if iPad { rows.append(row("applepencil", [strong("Apple Pencil"), plain(" works as a mouse.")])) }
            let hint: String
            switch layout {
            case .landscape: hint = String(localized: "The picture of \(mac) fills the screen below the bar.")
            case .portrait: hint = String(localized: "The picture of \(mac) fills the top half of the screen.")
            case .phone: hint = String(localized: "The picture of \(mac) is at the top of the screen.")
            }
            return TourCopy(title: String(localized: "Tap, Hold, Drag and Pinch"), subtitle: String(localized: "What you do here happens on \(mac)."), rows: rows, hint: hint)
        case .bar:
            var rows: [TourRow]
            // A phone with Larger Picture has no thumbnails: windows come from Apps, which shows an
            // open app's next window when it is chosen again (AppDrawer).
            if layout == .phone && !thumbnails {
                rows = [voiceOver
                    ? row("magnifyingglass", [strong("Apps"), plain(" lists the apps on \(mac). Choose an open one again for its next window.")])
                    : row("magnifyingglass", [strong("Apps"), plain(" lists the apps on \(mac): tap an open one again for its next window.")])]
            } else if voiceOver {
                rows = [row("hand.point.up.left", [strong("Each window"), plain(" has actions: close, minimize, full screen, and move left or right. Swipe up or down to hear them.")])]
            } else {
                rows = [row("hand.point.up.left", [strong("Touch and hold"), plain(" a window to close, minimize or move it.")])]
            }
            // The Menus button (MacMenuButton): only while it is on screen.
            if features.menus {
                rows.append(row("filemenu.and.selection", [strong("Menus"), plain(" has the app’s own menu bar.")]))
            }
            // The Desktop button (DesktopDisplays, PR #355): with two stops or more, a tap while the Desktop
            // streams steps to the next, the Mac's main screen first and the Virtual Desktop last (#408), or first
            // with Start on the Virtual Desktop on.
            if features.desktopStops < 2 {
                rows.append(row("desktopcomputer", [strong("Desktop"), plain(" shows \(mac)’s whole screen.")]))
            } else if features.virtualDesktopStop {
                rows.append(row("desktopcomputer", [strong("Desktop"), features.virtualDesktopFirst
                    ? (voiceOver ? plain(" shows \(mac)’s screens, the Virtual Desktop first: choose it again for the next.")
                                 : plain(" shows \(mac)’s screens, the Virtual Desktop first: tap it again for the next."))
                    : (voiceOver ? plain(" shows \(mac)’s screens, the Virtual Desktop last: choose it again for the next.")
                                 : plain(" shows \(mac)’s screens, the Virtual Desktop last: tap it again for the next."))]))
            } else {
                rows.append(row("desktopcomputer", [strong("Desktop"), voiceOver
                    ? plain(" shows \(mac)’s screens: choose it again for the next one.")
                    : plain(" shows \(mac)’s screens: tap it again for the next one.")]))
            }
            // Sill's widgets (0.8), where the card has room for a fourth row.
            if features.widgets && !features.closedDuo {
                rows.append(marked("square.grid.2x2", String(localized: "**A Sill widget** on your Home Screen opens an app or the Desktop in one tap.")))
            }
            let hint: String
            switch layout {
            case .landscape: hint = String(localized: "In the bar at the top, from the windows to Desktop.")
            case .portrait: hint = String(localized: "In the bar below the picture, from the windows to Desktop.")
            case .phone where !thumbnails: hint = features.menus ? String(localized: "Under the picture, in the row of buttons: Apps, Menus and Desktop.")
                                                                 : String(localized: "Under the picture, in the row of buttons: Apps and Desktop.")
            case .phone: hint = features.menus ? String(localized: "Under the picture: Desktop in the first row, the windows and Menus in the second.")
                                               : String(localized: "Under the picture: Desktop in the first row, the windows in the second.")
            }
            return TourCopy(title: String(localized: "Windows and Desktop"), subtitle: nil, rows: rows, hint: hint)
        case .settings:
            // Settings is a whole-screen pane (#393): what is changed most, then its menus (2026-12-21). Full Screen
            // (#360) and its way back, while it can hide the controls here; where Disconnect is; the tour's own rows.
            var rows: [TourRow] = []
            // Its row's and its hint's own words (FullScreenPolicy.Copy), VoiceOver's way back for VoiceOver.
            if features.fullScreen {
                let back = voiceOver ? String(localized: "The \(FullScreenPolicy.Copy.action) action, or the escape gesture, brings them back.") : FullScreenPolicy.Copy.hintLine
                rows.append(row("arrow.up.left.and.arrow.down.right", [strong(verbatim: FullScreenPolicy.Copy.rowTitle), plain(" hides Sill’s controls. \(back)")]))
            }
            rows.append(row("xmark.circle", [strong("Disconnect"), plain(" is at the bottom of Settings.")]))
            rows.append(row("questionmark.circle", [strong(verbatim: takeTourTitle), plain(", "), strong(verbatim: settingsTourTitle), plain(" and "),
                                                    strong(verbatim: whatsNewTitle), plain(" are in About and Help.")]))
            if layout == .landscape {
                let turn: String.LocalizationValue = keysOnItsSide ? "Turn your \(device) on its side" : "Hold your \(device) upright"
                rows.append(row(deviceSymbol ?? (iPad ? "ipad" : "iphone"), [strong(turn), plain(" for a trackpad and keys.")]))
            }
            return TourCopy(title: String(localized: "Settings"), subtitle: String(localized: "Everyday settings, then menus."), rows: rows, hint: settingsHint)
        case .laptop:
            var rows: [TourRow]
            if features.laptopKeyboard == .shows {
                // Sill's own keyboard stands here, with the trackpad under it: the card is about those. No key row, so nothing of it.
                rows = laptopRows(voiceOver: voiceOver)
            } else {
                rows = voiceOver
                    ? [row("command", [strong("cmd, opt, ctrl and shift"), plain(" stay on for the next key: cmd, then C, copies.")],
                           spoken: "Command, Option, Control and Shift stay on for the next key: Command, then C, copies.")]
                    : [row("command", [strong("cmd, opt, ctrl and shift"), plain(" stay on for the next key or click: tap cmd, then C, to copy.")],
                           spoken: "Command, Option, Control and Shift stay on for the next key or click: tap Command, then C, to copy."),
                       trackpadRow]
                // The row itself: more of it than shows, or the place to change it.
                rows.append(features.keyRow.pages && !voiceOver
                    ? marked("keyboard", String(localized: "**Swipe the keys** for more, and pick your own in Settings, under **Key Row**."))
                    : marked("keyboard", String(localized: "**Key Row**, in Settings, lets you pick your own keys and put them in order.")))
                if keysOnItsSide, features.laptopKeyboard == .off {
                    rows.append(marked("laptopcomputer", String(localized: "**Laptop Keyboard**, in Settings, puts a whole Mac keyboard down here.")))
                } else if let share = shareRow(features.keyRow, mac: mac, device: device, voiceOver: voiceOver) {
                    rows.append(share)
                }
            }
            let subtitle = keysOnItsSide ? String(localized: "On its side, Sill adds keys and a trackpad.") : String(localized: "Upright, Sill adds keys and a trackpad.")
            let hint: String
            switch layout {
            case .landscape, .portrait: hint = features.laptopKeyboard == .shows ? String(localized: "Below the picture: the keyboard, then the trackpad.")
                                                                                 : String(localized: "Below the bar: the row of keys, then the trackpad.")
            case .phone: hint = thumbnails ? String(localized: "Under the windows: the row of keys, then the trackpad.") : String(localized: "Under the buttons: the row of keys, then the trackpad.")
            }
            return TourCopy(title: String(localized: "Keys and Trackpad"), subtitle: firstOfRun ? subtitle : nil, rows: rows, hint: hint)
        case .whatsNew:
            return TourCopy(title: String(localized: "What’s New in Sill"), subtitle: nil,
                            rows: whatsNewRows(mac: mac, device: device, voiceOver: voiceOver, features: features), hint: settingsHint)
        }
    }

    /// The trackpad's two gestures in one row.
    private static var trackpadRow: TourRow {
        marked("cursorarrow.click.2", String(localized: "**Tap with two fingers** to right-click. **Hold, then drag** to move a window or select text."))
    }

    /// The keys' card while Laptop Keyboard stands there (LaptopKeyboard): its modifiers and fn, its Keyboard key, the trackpad under it.
    private static func laptopRows(voiceOver: Bool) -> [TourRow] {
        voiceOver
            ? [marked("laptopcomputer", String(localized: "**Laptop Keyboard** is a whole Mac keyboard, with a trackpad under it.")),
               marked("keyboard", String(localized: "**Hide the keyboard**, its last key, brings the bar and the key row back."))]
            : [marked("command", String(localized: "**Hold cmd** and press C to copy, as on a Mac. **fn** turns the numbers into F1 to F12.")),
               marked("keyboard", String(localized: "**The keyboard key**, at the bottom right, puts these keys away. Hold it for your iPhone’s own keyboard.")),
               trackpadRow]
    }

    /// Mic and Camera, those that are in the row now.
    private static func shareRow(_ row: TourKeyRow, mac: String, device: String, voiceOver: Bool) -> TourRow? {
        switch (row.mic, row.camera) {
        case (true, true):
            return marked("mic", voiceOver ? String(localized: "**Mic** and **Camera** in this row use this \(device)’s on \(mac).")
                                           : String(localized: "Tap **Mic** or **Camera** to use this \(device)’s on \(mac)."))
        case (true, false):
            return marked("mic", voiceOver ? String(localized: "**Mic** in this row uses this \(device)’s microphone on \(mac).")
                                           : String(localized: "Tap **Mic** to use this \(device)’s microphone on \(mac)."))
        case (false, true):
            return marked("video", voiceOver ? String(localized: "**Camera** in this row uses this \(device)’s camera on \(mac).")
                                             : String(localized: "Tap **Camera** to use this \(device)’s camera on \(mac)."))
        case (false, false): return nil
        }
    }

    /// What's New in Sill: five rows at most, a release replaces them all (0.8's: Noah, 2026-12-28, of the mockup next/tour-080). In
    /// this order: your own Key Row; the camera and the microphone; files from the Mac; Laptop Keyboard on an iPhone Duo, elsewhere the
    /// game controllers; the widgets. A row about what this Mac cannot do is left out; one row says to update a Mac whose Sill is from
    /// before them all.
    static func whatsNewRows(mac: String, device: String, voiceOver: Bool, features f: TourFeatures) -> [TourRow] {
        var rows = [marked("keyboard", f.mac.runsKeys
            ? String(localized: "**Key Row**, in Settings: pick your own keys, even ones that run your Mac’s shortcuts.")
            : String(localized: "**Key Row**, in Settings: pick your own keys, put them in order and pin some."))]
        if f.mac.older {
            rows.append(marked("arrow.clockwise", String(localized: "**Update Sill** on \(mac) to share this \(device)’s camera and microphone with it, get files from it and play its games.")))
        } else {
            switch (f.mac.camera, f.mac.microphone) {
            case (true, true): rows.append(marked("video", String(localized: "**Share Camera** and **Share Microphone**, in Settings, for calls on \(mac).")))
            case (true, false): rows.append(marked("video", String(localized: "**Share Camera**, in Settings, for calls on \(mac).")))
            case (false, true): rows.append(marked("mic", String(localized: "**Share Microphone**, in Settings, for calls on \(mac).")))
            case (false, false): break
            }
            if f.mac.getFiles { rows.append(marked("square.and.arrow.down", String(localized: "**Get Files** from \(mac), in Settings."))) }
        }
        if f.duo {
            rows.append(marked("laptopcomputer", String(localized: "**Laptop Keyboard**, in Settings: Mac keys when your iPhone is folded like a laptop.")))
        } else if f.mac.games, !f.mac.older {
            rows.append(marked("gamecontroller", String(localized: "**Game Controller** and **Touch Controller**, in Settings, for your Mac’s games.")))
        }
        if f.widgets {
            rows.append(marked("square.grid.2x2", f.controlCenter ? String(localized: "**Widgets** and a **Control Center** button that open \(mac) in one tap.")
                                                                  : String(localized: "**Widgets** that open \(mac) in one tap.")))
        }
        return rows
    }

    /// A span's words, looked up in this device's language (Localizable.xcstrings); `verbatim:` for words
    /// already looked up (a control's own title).
    private static func strong(_ text: String.LocalizationValue) -> TourSpan { TourSpan(text: String(localized: text), strong: true) }
    private static func strong(verbatim text: String) -> TourSpan { TourSpan(text: text, strong: true) }
    private static func plain(_ text: String.LocalizationValue) -> TourSpan { TourSpan(text: String(localized: text), strong: false) }
    /// A row whose whole sentence is one key, its controls' names between ** (as a translator puts them where the language wants
    /// them), read by VoiceOver without them. A Mac's own name with ** in it is told apart by `named`.
    static func marked(_ symbol: String, _ sentence: String) -> TourRow {
        let spans = sentence.components(separatedBy: "**").enumerated().filter { !$0.element.isEmpty }.map { TourSpan(text: $0.element, strong: $0.offset % 2 == 1) }
        return TourRow(symbol: symbol, spans: spans, spoken: spans.map(\.text).joined())
    }
    /// The Mac's name as `marked` may have it: two asterisks in a row are kept apart by a joiner nobody sees.
    static func named(_ mac: String) -> String {
        mac.isEmpty ? String(localized: "your Mac") : mac.replacingOccurrences(of: "**", with: "*\u{2060}*")
    }

    /// A row, read by VoiceOver as its words unless `spoken` says otherwise.
    private static func row(_ symbol: String, _ spans: [TourSpan], spoken: String.LocalizationValue? = nil) -> TourRow {
        TourRow(symbol: symbol, spans: spans, spoken: spoken.map { String(localized: $0) } ?? spans.map(\.text).joined())
    }
}
