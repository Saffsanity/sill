import Foundation
import CoreGraphics

// The first-run tour of the stream screen (docs/first-run-walkthrough-plan.md): the rules, pure.
// What each layout's tour teaches and where it points, when it shows by itself, what it remembers,
// where it goes after a rotation, where its card sits, and every word it says. Foundation and
// CoreGraphics only, so it compiles with swiftc beside the pure files whose words it borrows (the switches'
// titles: TouchHold, PhoneKeyRow, PhoneKeyboardLift, FullScreenPolicy; Tests/checks/tour). TourOverlay.swift
// draws it, StreamScreen feeds it.
//
// Two parts since tour version 3 (0.7; Noah, 2026-11-29: "please update the tutorial to account for the
// new features. Since it seems sort of bloated, maybe you can freshen it up? Want it to be sleeker."):
// the basics, a card for each part of the screen, for a device's first picture; and What's New, one card
// of what this release adds, once on a device that used an earlier Sill. A release replaces What's New
// (`whatsNewRelease`, `whatsNewRows`, a higher `version`); the basics change only with the controls.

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
    /// The laptop card's subtitle is its own only when it starts a run.
    var firstOfRun: Bool { at == steps.first }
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
    /// What VoiceOver reads for the row: its words, but the key row's caps by their full names and the
    /// arrow keys as words.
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
    /// The Mac's Virtual Desktop setting (Settings, the Mac's part; `StreamSettings.virtualDesktop`): nil
    /// for a Mac without it (a Sill for Mac before 0.7, or settings not here yet), else the switch.
    var virtualDesktop: Bool? = nil
    /// Full Screen can hide the controls here: Sill's window covers the screen (FullScreenPolicy.offered).
    var fullScreen = true
    /// This iPhone's Arrow Keys (PhoneKeyRow, off unless turned on): nil where it is not offered (an iPad).
    var arrowKeys: Bool? = nil
    /// This iPhone's Hide Thumbnails While Typing (PhoneKeyboardLift, off unless turned on): nil where it is
    /// not offered (an iPad).
    var hideThumbnails: Bool? = nil
}

struct TourCopy: Equatable {
    var title: String
    var subtitle: String?
    var rows: [TourRow]
    /// Where the lit part is, as VoiceOver's hint on the title.
    var hint: String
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

    /// The tour's version: 3 since 0.7, the basics and What's New (version 2, 0.6, marked its new rows
    /// "New:" and showed the whole tour once more). Raise it when a release brings a new What's New: a
    /// device that used an earlier Sill sees that card once, and its basics stay as they were.
    static let version = 3
    /// The oldest version whose memory of the basics still holds: an older one (0.5 and 0.5.1 stored
    /// none) shows the basics once more. Raise it only when the basics change enough to show again.
    static let basicsSince = 2

    /// What is saved, as this version reads it (TourStore, at the stream screen), and whether to write
    /// it back with this version:
    /// - this version's memory, or a later build's (back on this one after a downgrade): kept as it is,
    ///   nothing written, its version never lowered;
    /// - from `basicsSince` on (0.6's): the basics as they were (seen, skipped), What's New owed;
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

    // MARK: The words (§7)

    static let skipTitle = NSLocalizedString("Skip", comment: "")
    static let nextTitle = NSLocalizedString("Next", comment: "")
    static let doneTitle = NSLocalizedString("Done", comment: "")
    static let skipHint = NSLocalizedString("Ends the tour. Take the Tour in Settings shows it again.", comment: "")
    /// What's New's own button where Skip would be (its card is always a run's last): Done, then Settings.
    static let openSettingsTitle = NSLocalizedString("Open Settings", comment: "")
    static let openSettingsHint = NSLocalizedString("Closes this and opens Settings.", comment: "")
    /// Settings' tour group, this device's part, before the version: Take the Tour, then What's New.
    static let takeTourTitle = NSLocalizedString("Take the Tour", comment: "")
    static func takeTourHint(device: String) -> String { String(format: NSLocalizedString("Shows how to use Sill on this %1$@.", comment: ""), String(describing: device)) }
    static let whatsNewTitle = NSLocalizedString("What’s New", comment: "")
    static let whatsNewHint = String(format: NSLocalizedString("Shows what Sill %1$@ adds.", comment: ""), String(describing: whatsNewRelease))
    /// Under the group, for both rows.
    static func takeTourFootnote(device: String) -> String {
        String(format: NSLocalizedString("A short tour of Sill’s controls on this %1$@, and what’s new in Sill %2$@.", comment: ""), String(describing: device), String(describing: whatsNewRelease))
    }

    /// The release What's New is about: its card's title and the Settings row's words. A release that
    /// brings a new What's New changes it, `whatsNewRows` and `version` together.
    static let whatsNewRelease = "0.7"

    /// The title as VoiceOver reads it: its place in the run, when the run has more than one card.
    static func spokenTitle(_ copy: TourCopy, index: Int, count: Int) -> String {
        count > 1 ? String(format: NSLocalizedString("%1$@, step %2$@ of %3$@", comment: ""), String(describing: copy.title), String(describing: index + 1), String(describing: count)) : copy.title
    }

    /// A step's card. ‹Mac› is the Mac's name ("your Mac" when there is none yet); ‹device› is
    /// "iPad" or "iPhone". Under VoiceOver the rows that name a gesture say VoiceOver's way instead,
    /// or go (the trackpad's, and the picture's hold, then drag: the trackpad and the picture are no
    /// accessibility elements, and VoiceOver has no drag or hold of its own). `keysOnItsSide`: the
    /// iPhone Duo open (its inner display), which shows the keys and the trackpad with the device
    /// turned on its side, so its words say so where an iPhone's say upright. `thumbnails`: false for
    /// a phone with Larger Picture in effect (a window streaming with the switch on), whose bar card
    /// is about Apps where the thumbnails were. `features`: what this Mac and this device have now;
    /// a row about what they lack is left out or worded for that.
    ///
    /// Tour version 3 (0.7; Noah, 2026-11-29: "Want it to be sleeker"): one idea a card, at most four rows
    /// on a basic and six on What's New, each in the words of the screen it is about (a control's name as
    /// its button or row writes it). Gone from the basics, to their own rows' footnotes in Settings and the
    /// support page: the three-finger swipes, Virtual Display and Aa, Keyboard and a hardware keyboard, the
    /// clipboard, Send Audio and Mute, Reverse Scrolling, Hold to Show Window Controls, Larger Picture.
    static func copy(_ t: TourTopic, _ layout: TourLayout, mac: String, device: String,
                     voiceOver: Bool, firstOfRun: Bool, keysOnItsSide: Bool = false, thumbnails: Bool = true,
                     features: TourFeatures) -> TourCopy {
        let mac = mac.isEmpty ? NSLocalizedString("your Mac", comment: "") : mac
        let iPad = device == "iPad"
        // The Settings button's place, which Settings and What's New light.
        let settingsHint = layout == .phone ? NSLocalizedString("The last button in the row under the picture.", comment: "") : NSLocalizedString("The last button in the bar.", comment: "")
        switch t {
        case .touch:
            // The hold's row follows this device's Hold, Then Drag (TouchHold, PR #292): on, the default since
            // Noah's 2026-11-20, the drag after the scroll; off, the drag's row is the scroll's alone.
            var rows = [row("hand.tap", [strong(NSLocalizedString("Tap", comment: "")), plain(NSLocalizedString(" to click, ", comment: "")), strong(NSLocalizedString("touch and hold", comment: "")), plain(NSLocalizedString(" to right-click.", comment: ""))]),
                        features.holdThenDrag
                            ? row("hand.draw", [strong(NSLocalizedString("Drag", comment: "")), plain(NSLocalizedString(" to scroll, or ", comment: "")), strong(NSLocalizedString("hold, then drag", comment: "")), plain(NSLocalizedString(" to move a window or select text.", comment: ""))])
                            : row("hand.draw", [strong(NSLocalizedString("Drag", comment: "")), plain(NSLocalizedString(" to scroll.", comment: ""))]),
                        // Pinch to zoom (StreamZoom, PR #196): this device's alone, 1× to 5× about the pinch.
                        row("plus.magnifyingglass", [strong(NSLocalizedString("Pinch", comment: "")), plain(NSLocalizedString(" to zoom in, up to 5×.", comment: ""))])]
            if iPad { rows.append(row("applepencil", [strong("Apple Pencil"), plain(NSLocalizedString(" works as a mouse.", comment: ""))])) }
            let hint: String
            switch layout {
            case .landscape: hint = String(format: NSLocalizedString("The picture of %1$@ fills the screen below the bar.", comment: ""), String(describing: mac))
            case .portrait: hint = String(format: NSLocalizedString("The picture of %1$@ fills the top half of the screen.", comment: ""), String(describing: mac))
            case .phone: hint = String(format: NSLocalizedString("The picture of %1$@ is at the top of the screen.", comment: ""), String(describing: mac))
            }
            return TourCopy(title: NSLocalizedString("Tap, Hold, Drag and Pinch", comment: ""), subtitle: String(format: NSLocalizedString("What you do here happens on %1$@.", comment: ""), String(describing: mac)), rows: rows, hint: hint)
        case .bar:
            var rows: [TourRow]
            // A phone with Larger Picture has no thumbnails: windows come from Apps, which shows an
            // open app's next window when it is chosen again (AppDrawer).
            if layout == .phone && !thumbnails {
                rows = [voiceOver
                    ? row("magnifyingglass", [strong(NSLocalizedString("Apps", comment: "")), plain(String(format: NSLocalizedString(" lists the apps on %1$@. Choose an open one again for its next window.", comment: ""), String(describing: mac)))])
                    : row("magnifyingglass", [strong(NSLocalizedString("Apps", comment: "")), plain(String(format: NSLocalizedString(" lists the apps on %1$@: tap an open one again for its next window.", comment: ""), String(describing: mac)))])]
            } else if voiceOver {
                rows = [row("hand.point.up.left", [strong(NSLocalizedString("Each window", comment: "")), plain(NSLocalizedString(" has actions: close, minimize, full screen, and move left or right. Swipe up or down to hear them.", comment: ""))])]
            } else {
                rows = [row("hand.point.up.left", [strong(NSLocalizedString("Touch and hold", comment: "")), plain(NSLocalizedString(" a window to close, minimize or move it.", comment: ""))])]
            }
            // The Menus button (MacMenuButton): only while it is on screen.
            if features.menus {
                rows.append(row("filemenu.and.selection", [strong(NSLocalizedString("Menus", comment: "")), plain(NSLocalizedString(" has the menu bar of the app you’re using.", comment: ""))]))
            }
            // The Desktop button (DesktopDisplays, PR #355): with two stops or more, a tap while the Desktop
            // streams steps to the next, the Mac's main screen first and the Virtual Desktop last (#408).
            let again = voiceOver ? NSLocalizedString("choose it again", comment: "") : NSLocalizedString("tap it again", comment: "")
            if features.desktopStops < 2 {
                rows.append(row("desktopcomputer", [strong(NSLocalizedString("Desktop", comment: "")), plain(String(format: NSLocalizedString(" shows %1$@’s whole screen.", comment: ""), String(describing: mac)))]))
            } else if features.virtualDesktopStop {
                rows.append(row("desktopcomputer", [strong(NSLocalizedString("Desktop", comment: "")), plain(String(format: NSLocalizedString(" shows %1$@’s screens, the Virtual Desktop last: %2$@ for the next.", comment: ""), String(describing: mac), String(describing: again)))]))
            } else {
                rows.append(row("desktopcomputer", [strong(NSLocalizedString("Desktop", comment: "")), plain(String(format: NSLocalizedString(" shows %1$@’s screens: %2$@ for the next one.", comment: ""), String(describing: mac), String(describing: again)))]))
            }
            let hint: String
            switch layout {
            case .landscape: hint = NSLocalizedString("In the bar at the top, from the windows to Desktop.", comment: "")
            case .portrait: hint = NSLocalizedString("In the bar below the picture, from the windows to Desktop.", comment: "")
            case .phone where !thumbnails: hint = features.menus ? NSLocalizedString("Under the picture, in the row of buttons: Apps, Menus and Desktop.", comment: "")
                                                                 : NSLocalizedString("Under the picture, in the row of buttons: Apps and Desktop.", comment: "")
            case .phone: hint = features.menus ? NSLocalizedString("Under the picture: Desktop in the first row, the windows and Menus in the second.", comment: "")
                                               : NSLocalizedString("Under the picture: Desktop in the first row, the windows in the second.", comment: "")
            }
            return TourCopy(title: NSLocalizedString("Windows and Desktop", comment: ""), subtitle: nil, rows: rows, hint: hint)
        case .settings:
            // Settings is a whole-screen pane (#393): the Mac's part, then this device's. Full Screen (#360) and its
            // way back, while it can hide the controls here; where Disconnect is; the tour's own rows.
            var rows: [TourRow] = []
            // Its row's and its hint's own words (FullScreenPolicy.Copy), VoiceOver's way back for VoiceOver.
            if features.fullScreen {
                let back = voiceOver ? String(format: NSLocalizedString("The %1$@ action, or the escape gesture, brings them back.", comment: ""), String(describing: FullScreenPolicy.Copy.action)) : FullScreenPolicy.Copy.hintLine
                rows.append(row("arrow.up.left.and.arrow.down.right", [strong(FullScreenPolicy.Copy.rowTitle), plain(NSLocalizedString(" hides Sill’s controls. ", comment: "") + back)]))
            }
            rows.append(row("xmark.circle", [strong(NSLocalizedString("Disconnect", comment: "")), plain(NSLocalizedString(" is at the bottom of Settings.", comment: ""))]))
            rows.append(row("questionmark.circle", [strong(takeTourTitle), plain(NSLocalizedString(" and ", comment: "")), strong(whatsNewTitle), plain(NSLocalizedString(" are there too.", comment: ""))]))
            if layout == .landscape {
                let turn = keysOnItsSide ? String(format: NSLocalizedString("Turn your %1$@ on its side", comment: ""), String(describing: device)) : String(format: NSLocalizedString("Hold your %1$@ upright", comment: ""), String(describing: device))
                rows.append(row(iPad ? "ipad" : "iphone", [strong(turn), plain(NSLocalizedString(" for a trackpad and keys.", comment: ""))]))
            }
            return TourCopy(title: NSLocalizedString("Settings", comment: ""), subtitle: String(format: NSLocalizedString("%1$@’s settings, then this %2$@’s.", comment: ""), String(describing: mac), String(describing: device)), rows: rows, hint: settingsHint)
        case .laptop:
            var rows: [TourRow]
            if voiceOver {
                rows = [row("command", [strong("cmd, opt, ctrl and shift"), plain(NSLocalizedString(" stay on for the next key: cmd, then C, copies.", comment: ""))],
                            spoken: NSLocalizedString("Command, Option, Control and Shift stay on for the next key: Command, then C, copies.", comment: ""))]
            } else {
                rows = [row("command", [strong("cmd, opt, ctrl and shift"), plain(NSLocalizedString(" stay on for the next key or click: tap cmd, then C, to copy.", comment: ""))],
                            spoken: NSLocalizedString("Command, Option, Control and Shift stay on for the next key or click: tap Command, then C, to copy.", comment: "")),
                        row("cursorarrow.click.2", [strong(NSLocalizedString("Tap with two fingers", comment: "")), plain(NSLocalizedString(" on the trackpad to right-click.", comment: ""))]),
                        row("hand.draw", [strong(NSLocalizedString("Touch and hold", comment: "")), plain(NSLocalizedString(" the trackpad, ", comment: "")), strong(NSLocalizedString("then drag", comment: "")), plain(NSLocalizedString(", to move a window or select text.", comment: ""))])]
            }
            // An iPhone's key row (PhoneKeyRow): Arrow Keys, where the card lights it.
            if layout == .phone, let on = features.arrowKeys {
                rows.append(arrowKeysRow(on: on, voiceOver: voiceOver, in: NSLocalizedString("this row", comment: "")))
            }
            let subtitle = keysOnItsSide ? NSLocalizedString("On its side, Sill adds keys and a trackpad.", comment: "") : NSLocalizedString("Upright, Sill adds keys and a trackpad.", comment: "")
            let hint: String
            switch layout {
            case .landscape, .portrait: hint = NSLocalizedString("Below the bar: the row of keys, then the trackpad.", comment: "")
            case .phone: hint = thumbnails ? NSLocalizedString("Under the windows: the row of keys, then the trackpad.", comment: "") : NSLocalizedString("Under the buttons: the row of keys, then the trackpad.", comment: "")
            }
            return TourCopy(title: NSLocalizedString("Keys and Trackpad", comment: ""), subtitle: firstOfRun ? subtitle : nil, rows: rows, hint: hint)
        case .whatsNew:
            return TourCopy(title: String(format: NSLocalizedString("What’s New in Sill %1$@", comment: ""), String(describing: whatsNewRelease)), subtitle: nil,
                            rows: whatsNewRows(mac: mac, device: device, voiceOver: voiceOver, features: features), hint: settingsHint)
        }
    }

    /// What's New in Sill 0.7 (#408, #395, #414, #410, #418, #402), in this order: what this device does, then
    /// what the Mac does by itself. Each row names its feature as Settings writes it (the switches' own titles;
    /// the Virtual Desktop's is StreamProtocol's `VirtualDesktopWords.name`, which the check holds this to), and
    /// where its switch is when it is off. At most six; a release replaces them all. Two more are on their way,
    /// each with a place: the Apps list's apps opened on the Virtual Desktop (a switch in the Mac's part) joins
    /// the Virtual Desktop's row, and the app icon (this device's part, above the version) comes before the
    /// Mac's row.
    static func whatsNewRows(mac: String, device: String, voiceOver: Bool, features f: TourFeatures) -> [TourRow] {
        var rows: [TourRow] = []
        // The Virtual Desktop (#408): this device as another screen for the Mac, the Desktop button's last stop.
        switch f.virtualDesktop {
        case true?:
            rows.append(voiceOver
                ? row("rectangle.dashed", [strong(NSLocalizedString("Virtual Desktop", comment: "")), plain(String(format: NSLocalizedString(" makes this %1$@ another screen for %2$@: ", comment: ""), String(describing: device), String(describing: mac))), strong(NSLocalizedString("Desktop", comment: "")), plain(NSLocalizedString(" reaches it.", comment: ""))])
                : row("rectangle.dashed", [strong(NSLocalizedString("Virtual Desktop", comment: "")), plain(String(format: NSLocalizedString(" makes this %1$@ another screen for %2$@. Tap ", comment: ""), String(describing: device), String(describing: mac))), strong(NSLocalizedString("Desktop", comment: "")), plain(NSLocalizedString(" to reach it.", comment: ""))]))
        case false?:
            rows.append(row("rectangle.dashed", [strong(NSLocalizedString("Virtual Desktop", comment: "")), plain(String(format: NSLocalizedString(", in Settings, makes this %1$@ another screen for %2$@.", comment: ""), String(describing: device), String(describing: mac)))]))
        case nil:
            rows.append(row("rectangle.dashed", [strong(NSLocalizedString("Virtual Desktop", comment: "")), plain(String(format: NSLocalizedString(": update Sill on %1$@ to make this %2$@ another screen for it.", comment: ""), String(describing: mac), String(describing: device)))]))
        }
        // Hold, Then Drag (#414), on by default: a touch on the picture, which VoiceOver has no way to make.
        if !voiceOver {
            rows.append(f.holdThenDrag
                ? row("hand.draw", [strong(TouchHold.title), plain(NSLocalizedString(": hold the picture a moment, then drag a window or select text.", comment: ""))])
                : row("hand.draw", [strong(TouchHold.title), plain(NSLocalizedString(", in Settings: hold the picture a moment, then drag a window or select text.", comment: ""))]))
        }
        // An iPhone's two (#410, #418), both off by default.
        if let on = f.arrowKeys { rows.append(arrowKeysRow(on: on, voiceOver: voiceOver, in: NSLocalizedString("the key row", comment: ""))) }
        if let on = f.hideThumbnails {
            rows.append(on
                ? row("rectangle.compress.vertical", [strong(PhoneKeyboardLift.Copy.title), plain(NSLocalizedString(" is on: the thumbnails step aside while you type.", comment: ""))])
                : row("rectangle.compress.vertical", [strong(PhoneKeyboardLift.Copy.title), plain(NSLocalizedString(", in Settings, puts the thumbnails away while you type.", comment: ""))]))
        }
        // Here, the app icon's row once the app-icons branch (#390) lands: this device's, so before the Mac's.
        // What Sill for Mac does by itself (#395, #402): a Mac with no screen, and the lock when the last device
        // leaves (Sill for Mac's Settings › Devices). A Mac with the Virtual Desktop's setting has both.
        rows.append(f.virtualDesktop != nil
            ? row("macmini", [strong(String(format: NSLocalizedString("Sill on %1$@", comment: ""), String(describing: mac))), plain(NSLocalizedString(" now works with no screen attached, and can lock it when the last device leaves.", comment: ""))])
            : row("macmini", [strong(String(format: NSLocalizedString("Update Sill on %1$@", comment: ""), String(describing: mac))), plain(NSLocalizedString(" so it works with no screen attached, and can lock when the last device leaves.", comment: ""))]))
        return rows
    }

    /// Arrow Keys (PhoneKeyRow, #410), on the laptop card (`this row`, the one it lights) and What's New (`the
    /// key row`): off, where it is and what it adds; on, how to reach them. VoiceOver hears the arrows' names.
    private static func arrowKeysRow(on: Bool, voiceOver: Bool, in place: String) -> TourRow {
        let name = PhoneKeyRow.Copy.title
        if on {
            return voiceOver
                ? row("arrowkeys", [strong(name), plain(String(format: NSLocalizedString(" is on: the arrow keys follow shift in %1$@.", comment: ""), String(describing: place)))])
                : row("arrowkeys", [strong(name), plain(String(format: NSLocalizedString(" is on: swipe %1$@ for %2$@.", comment: ""), String(describing: place), String(describing: arrows)))],
                      spoken: String(format: NSLocalizedString("%1$@ is on: swipe %2$@ for the arrow keys.", comment: ""), String(describing: name), String(describing: place)))
        }
        return row("arrowkeys", [strong(name), plain(String(format: NSLocalizedString(", in Settings, adds %1$@ to %2$@.", comment: ""), String(describing: arrows), String(describing: place)))],
                   spoken: String(format: NSLocalizedString("%1$@, in Settings, adds the arrow keys to %2$@.", comment: ""), String(describing: name), String(describing: place)))
    }

    /// The four arrows as one word that never breaks (no-break spaces between them): on Noah's iPhone 15 Pro
    /// the card's line ended after the third and left the last arrow on a line of its own (2026-11-29).
    static let arrows = "←\u{00A0}↓\u{00A0}↑\u{00A0}→"

    private static func strong(_ text: String) -> TourSpan { TourSpan(text: text, strong: true) }
    private static func plain(_ text: String) -> TourSpan { TourSpan(text: text, strong: false) }
    /// A row, read by VoiceOver as its words unless `spoken` says otherwise.
    private static func row(_ symbol: String, _ spans: [TourSpan], spoken: String? = nil) -> TourRow {
        TourRow(symbol: symbol, spans: spans, spoken: spoken ?? spans.map(\.text).joined())
    }
}
