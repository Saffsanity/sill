import Foundation

/// When the Virtual Desktop exists (docs/virtual-desktop-plan.md §6 and §10 as revised 2026-11-18, phase 2b): a clock and
/// what the coordinator sees in, make, keep or remove out. Noah, 2026-11-11 and 11-12: off by default, "only while a
/// device shows it, plus 30 s", windows left on it moved to the main display and back (DesktopWindowLedger); and
/// 2026-11-29: "a choice in Settings of 5 or 30 seconds, with 5 as the default" (HostConfig.virtualDesktopWait, the
/// grace; Sill.app's is 30 since 2026-12-26). Noah, 2026-12-24, revised the first of these: it stays for as long as a device that showed it is connected ("Otherwise,
/// you just get random stuff warping to your desktop 30 seconds later"), and the rule of 2026-11-11 is a switch, off by default
/// (HostConfig.virtualDesktopOnlyWhileShown; `stays` is its opposite).
/// Sill's display for the Desktop is one display in two roles (plan §1, SillDisplays' `.desktop`):
/// - **headless**: a Mac with no working screen gets it by itself (PR #200, phase 2a): made and released by
///   `HeadlessDesktopPolicy.Watch` alone (its settle, its 2 s, the screens' sleep), never by this; kept between
///   connections while no real screen works. A display that exists while no real screen works is in this role.
/// - **virtualDesktop**: the person's Virtual Desktop (HostConfig.virtualDesktop), the last of the Desktop's stops,
///   made here when a device shows its stop and kept by the rules below.
///
/// The rules (each look's answer, `look`):
/// - **Made** when a device shows its stop (a step onto it, a device switching it on, the Desktop coming back to it within
///   the session span: the coordinator's `shown`), with the switch on, Sill able to make it (`available`: the private API,
///   the AppKit loop, Screen Recording, not a synthetic host but under its TEST ONLY hook), a real screen working (with
///   none, the headless role is the one), unlocked, on the console, and the guard for #380 clear. Never a second one:
///   only when none exists.
/// - **Stays while its devices are connected** (`stays`, the default; `held`, the coordinator's `Holders`): a device that has shown
///   it holds it for as long as it is connected, whatever it shows now, its app in the background too. Wherever a rule below says
///   shown it is then shown or held (`keeps`): its grace counts from the last such device's disconnect, a real screen's return
///   leaves it, and as the main display it gives that place back. But it is made for a device that shows it alone, and held
///   only, where macOS does not take the main place back, it goes: nobody would see this Mac's menu bar. With `stays` off
///   nothing is held, and every answer is the one before 2026-12-24.
/// - **Kept** while a device shows it, and its grace (`graceSeconds`: Settings' 5 or 30 s, HostConfig.virtualDesktopWait)
///   after the last one stops; kept while locked, past its grace, until the unlock, and then its grace from the unlock (a
///   switch changed meanwhile waits for the unlock too). A grace changed meanwhile counts from the same last show.
/// - **Removed** its grace after; when switched off (the Desktop first to the main display, the coordinator's); at once off
///   console (it would join the other user's displays); at Quit and when macOS removes it (the coordinator's, not
///   asked here). Its windows move first (DesktopWindowLedger).
/// - **Another display has its number** (`shares`: DisplayNumbers, #357; a monitor that came later, once the displays are
///   quiet): every stream of either then shows the same one's picture, so it goes, shown or not, but for a locked Mac
///   (until the unlock). A device that shows it has it made again at the spacing's end, with a number of its own.
/// - **macOS reads no mode of it** since another of Sill's displays had its number for a moment (`unread`: DisplayNumbers, once
///   the displays are quiet): it goes and is made again, by the same rules as for a number.
/// - **HDR turned on or off** (`remakes`), not while locked. It changes in place (`inPlace`; VirtualDesktopColor), whether a
///   device shows it or not: the same display, its windows where they are, one change for the spacing. Nothing is made, so the guard for #380 has no say.
///   Where that cannot be (a size that lands at 1x first, or macOS refused it once in this run) it is made anew: while a device shows it, another takes its place (`swap`; Noah, 2026-12-25, of "the main screen shows for about 3 seconds"): the
///   new one is made beside it, just like it but for HDR (SillDisplays.makeInPlace), its windows go over once, the Desktop starts on it, and only then
///   does the old one go. The Desktop never shows another display meanwhile: the devices keep the last picture. A new one that
///   is no use goes, and the old one stays as it was (`swapEnd`). Shown by none, it goes, and the next make has it right;
///   only held for a device that shows something else, it waits until one shows it again (`waitsForHDR`).
///   A Mac with no screen (the headless role) has it the same way, while a device is there: never removed, for it is the only display.
/// - **A real screen is the main display beside it** (open decision 7 (a), "never main beside a real screen"; the
///   2026-11-12 build 1411 night's shape, #357's suspect). macOS decides which display is the main one, and brings Sill's
///   up as it at times (MainDisplay says when and why). While a device shows it, it is never removed for that: Sill gives
///   the main place back to the Mac's own screen (`handBack`), at once at its make (`handsBackAtMake`), else once it has
///   been the main one `mainAfter` (2 s, as Watch's hysteresis); at most `handBacksMax` (3) times in one display's life,
///   and never again after a time macOS did not take, so nothing is fought over; then it stays as it is while it is
///   shown. Until 0.7.0 it was removed, shown or not, and the device that showed it had it made again: #576 and #535, a
///   make and a removal every 3 s for as long as the device stayed. No device showing it, it goes once a real screen has
///   worked `mainAfter`, locked or not, as the headless release does.
/// - **The roles change hands without a second display**: the last real screen goes while it exists, and it is the
///   headless one (macOS makes it main); a real screen comes back while a device shows it with the switch on, and it is
///   the Virtual Desktop again, at once when macOS made that screen the main display, else once Sill gave the main place
///   back, or could not (`staysInstead`: the headless release, due by then, asks); otherwise the headless release (Watch's).
/// - **Spacing** (a device must not churn the Mac's displays; #333's monitors switch off at a display change): at most
///   one make or removal every `spacing` (3 s) and `perMinute` (10) in a minute, counting every change of the Desktop's
///   display, the headless role's too. A make or removal due sooner waits (`spaced`), and the newest request wins: the
///   answer is the look's, so a request that a later look no longer makes is dropped. Off console's removal never waits.
///   With the 5 s grace a device that steps away and back after it finds the Desktop's display made again, at the
///   spacing's end at the soonest (its windows back with it, DesktopWindowLedger).
///
/// Times are seconds on one clock (the coordinator's); nothing here reads a clock or a display. Pure; checked by
/// Tests/checks/virtual-desktop (5,000 random sessions against the plan's invariants).
struct VirtualDesktopLife: Equatable {
    /// The least time between two changes of the Desktop's display (a make or a removal), and how many a minute.
    static let spacing: Double = 3
    static let perMinute = 10
    static let minute: Double = 60
    /// How long a real screen has worked before Sill's display, still the main display, goes (or, shown, gives the main
    /// place back): the headless role's hysteresis (HeadlessDesktopPolicy.Watch.hysteresis), so both roles leave a real
    /// screen's return alike.
    static let mainAfter: Double = 2
    /// How many times Sill gives the main place back in one display's life: the make, a follow in place and a monitor that
    /// comes can each have macOS arrange the displays anew; more, and something else wants it the main one (the person in
    /// System Settings, another app), which Sill does not fight.
    static let handBacksMax = 3

    /// What the coordinator sees at a look.
    struct Seen: Equatable {
        /// The Virtual Desktop's switch (HostConfig.virtualDesktop: Settings › Displays, the menu, a paired device).
        var switchOn = false
        /// A device streams the Desktop on the Virtual Desktop's stop, or asks for it there now: a step onto it, the
        /// switch turned on from a device (which shows it at once, open decision 12), the Desktop coming back to its
        /// stop within the session span.
        var shown = false
        /// A device that has shown it is still connected, whatever it shows now (`Holders`).
        var held = false
        /// This session's screen is locked (this user on the console).
        var locked = false
        /// Another user has the screen (or the off-console view streams).
        var offConsole = false
        /// Sill can make it: the private API, the AppKit loop, Screen Recording, not a synthetic host (but under its TEST
        /// ONLY hook, where it is only said to be made).
        var available = true
        /// The guard for #380 holds (DisplayMakeGuard): Sill makes no display by itself until Try Again.
        var guardHolds = false
        /// Sill's Desktop display exists (SillDisplays' `.desktop`, in either role).
        var exists = false
        /// It is the main display (CGMainDisplayID).
        var isMain = false
        /// The real screens that work, as HeadlessDesktopPolicy.realDisplays counts them (macOS's stand-in and Sill's
        /// own are none; an asleep monitor counts). None: Sill's display is the headless one.
        var realScreens = 1
        /// Another display has its number (DisplayNumbers.sharing), and this Mac's displays have been quiet since.
        var shares = false
        /// macOS reads no mode of it since another display had its number (SillDisplays.unread), and the displays are quiet.
        var unread = false
        /// HDR was turned on or off, and it is the other way (HDRPolicy.remakes).
        var remakes = false
        /// It can change that in place (VirtualDesktopColor), and has not failed to in this run.
        var inPlace = false
        /// A device is connected and the screens are awake: a Mac with no screen may have another display in the place of its only one.
        var watched = false
    }

    enum Role: Equatable { case headless, virtualDesktop }

    /// Why it goes.
    enum Why: Equatable {
        /// No device has shown it, nor held it, for `grace` (from the unlock, after a lock).
        case grace
        /// Its switch was turned off.
        case switchedOff
        /// This session is off the console.
        case offConsole
        /// It was the main display, a real screen has worked `mainAfter`, and no device shows it (or one only holds it, and
        /// the main place could not be given back).
        case main
        /// Another display has its number.
        case shares
        /// macOS reads no mode of it, since another display had its number for a moment.
        case unread
        /// It is made anew for HDR, or without it.
        case hdr
    }

    enum Change: Equatable {
        case make
        case remove(Why)
        /// Another takes its place, while a device shows it.
        case swap(Why)
        /// It changes as it is.
        case inPlace(Why)
    }

    /// One look's answer.
    enum Decision: Equatable {
        /// No display, and none to make now (with no real screen, the headless role's Watch decides).
        case idle
        /// It exists in the headless role: HeadlessDesktopPolicy.Watch makes and releases it, nothing here.
        case headless
        /// It exists and stays; look again `until` then (the grace's end, a real screen's 2 s), or nil: until something
        /// changes (shown, locked).
        case keep(until: Double?)
        /// Make it now (SillDisplays' `.desktop`, at VirtualDesktopSize's size), then `made(.virtualDesktop, at:)`.
        case make
        /// A device shows it, and it is the main display beside a real screen: give the main place back to the Mac's own
        /// screen now (MainDisplay.plan), then `handedBack(took:)`, and look again. It stays.
        case handBack
        /// Remove it now, its windows first (DesktopWindowLedger), then `removed(at:)`.
        case remove(Why)
        /// Make another beside it now, and let that one take its place: `made(.virtualDesktop, at:)` as it is made, `swapped(at:)` as
        /// the other of the two goes.
        case swap(Why)
        /// Change it as it is now (VirtualDesktopColor), then `changedInPlace(at:)`.
        case inPlace(Why)
        /// A make or a removal is due, but waits for the spacing until then; look again then.
        case spaced(Change, until: Double)
    }

    /// The role of the display that exists (nil: none).
    private(set) var role: Role?
    /// When it was last made.
    private(set) var madeAt: Double?
    /// When a device last showed it, or held it (`keeps`): the look that found it so, or the first look after that found it no
    /// longer so (a step away, a window picked, the last device gone: the coordinator looks at each).
    private(set) var lastShown: Double?
    private(set) var wasShown = false
    /// The last look that found the screen unlocked after locked.
    private(set) var unlockedAt: Double?
    private(set) var wasLocked = false
    /// When real screens last went from none to some (the first look with some counts as their start); nil while none.
    private(set) var realSince: Double?
    private var lastReal: Int?
    /// When it was found the main display beside a real screen (the first such look); nil while it is not.
    private(set) var mainSince: Double?
    /// How many times Sill gave the main place back in this display's life, and whether macOS did not take one.
    private(set) var handBacks = 0
    private(set) var handBackRefused = false
    /// The times of the last changes of the Desktop's display, the newest last, at most `perMinute`.
    private(set) var changes: [Double] = []
    /// How long it stays once no device shows it: Settings' choice (HostConfig.virtualDesktopWait, 5 or 30 s), which the
    /// coordinator sets again when it changes (the next look takes it), or a test host's (SILL_TEST_VD_GRACE, `testHook`),
    /// so a live gate runs the grace in seconds.
    var graceSeconds: Double
    /// It stays while a device that has shown it is connected (Noah, 2026-12-24): false with Settings' Remove it when no device
    /// shows it (HostConfig.virtualDesktopOnlyWhileShown), which the coordinator sets again when it changes.
    var stays: Bool

    init(grace: Double, stays: Bool = true) { graceSeconds = grace; self.stays = stays }

    /// A look at `now`: what the coordinator sees, and what to do. Call it at each display change, show, step, switch,
    /// lock and unlock, and again at a `keep`'s or a `spaced`'s time.
    mutating func look(_ s: Seen, at now: Double) -> Decision {
        let kept = keeps(s)
        if kept || wasShown { lastShown = now }
        wasShown = kept
        if wasLocked, !s.locked { unlockedAt = now }
        wasLocked = s.locked
        if s.realScreens > 0 {
            if (lastReal ?? 0) == 0 { realSince = now }
        } else {
            realSince = nil
        }
        lastReal = s.realScreens
        if s.exists, s.isMain, s.realScreens > 0 {
            if mainSince == nil { mainSince = now }
        } else {
            mainSince = nil
        }

        if !s.exists {
            role = nil
        } else if s.realScreens == 0 || role == nil {
            // No real screen: the headless display, whatever it was made as. One Sill was not told it made: Watch's too,
            // never removed here.
            role = .headless
        } else if role == .headless, shownBesideAScreen(s), !s.isMain || !mayHandBack {
            // A real screen back while a device shows it with the switch on, and macOS left it an extra display (or Sill
            // could not make it one: `staysInstead`): it stays as the Virtual Desktop (plan §1); otherwise the headless
            // release, Watch's.
            role = .virtualDesktop
        }

        guard s.exists else {
            guard s.realScreens > 0, s.shown, s.switchOn, s.available, !s.locked, !s.offConsole, !s.guardHolds else { return .idle }
            return spaced(.make, now: now)
        }
        guard role == .virtualDesktop else {
            // In place nothing is made, so the guard for #380 has no say.
            guard s.remakes, s.watched, s.realScreens == 0, !s.locked, !s.offConsole, s.inPlace || !s.guardHolds else { return .headless }
            return spaced(s.inPlace ? .inPlace(.hdr) : .swap(.hdr), now: now)
        }
        if s.offConsole { return .remove(.offConsole) }
        if s.isMain, !s.shown, !(kept && s.switchOn && mayHandBack) {
            let due = (realSince ?? now) + Self.mainAfter
            return now >= due ? spaced(.remove(.main), now: now) : .keep(until: due)
        }
        if s.isMain, s.switchOn, mayHandBack {
            let due = max(realSince ?? now, mainSince ?? now) + Self.mainAfter
            return now >= due ? .handBack : .keep(until: due)
        }
        if s.locked { return .keep(until: nil) }
        if !s.switchOn { return spaced(.remove(.switchedOff), now: now) }
        // In place its windows stay on it, so it waits for no device to show it (`waitsForHDR`).
        if s.remakes, s.inPlace, s.available { return spaced(.inPlace(.hdr), now: now) }
        if s.remakes, !waitsForHDR(s) { return spaced(s.shown && s.available && !s.guardHolds ? .swap(.hdr) : .remove(.hdr), now: now) }
        if s.unread { return spaced(.remove(.unread), now: now) }
        if s.shares { return spaced(.remove(.shares), now: now) }
        if kept { return .keep(until: nil) }
        let end = max(lastShown ?? madeAt ?? now, unlockedAt ?? -Double.infinity) + graceSeconds
        return now >= end ? spaced(.remove(.grace), now: now) : .keep(until: end)
    }

    /// Something keeps it: a device shows it, or, while it `stays`, one that has shown it is connected.
    private func keeps(_ s: Seen) -> Bool { s.shown || (stays && s.held) }

    /// To be made anew for HDR, but only kept for a device that shows something else: not until a device shows it again, as for
    /// a new size (`Refit`), or its windows would come to the Mac's screen for nobody. One that can change in place does at once.
    func waitsForHDR(_ s: Seen) -> Bool { s.remakes && !s.shown && keeps(s) && !(s.inPlace && s.available) }

    // MARK: The main place (MainDisplay)

    /// Whether Sill gives the main place back once more in this display's life.
    private var mayHandBack: Bool { !handBackRefused && handBacks < Self.handBacksMax }

    /// A device shows (or holds) Sill's display as the Virtual Desktop beside a real screen: the switch on, unlocked, on the
    /// console.
    private func shownBesideAScreen(_ s: Seen) -> Bool {
        s.exists && s.realScreens > 0 && s.switchOn && keeps(s) && !s.locked && !s.offConsole
    }

    /// Right after its make: whether macOS brought it up as the main display beside a real screen, so the main place goes
    /// back at once, before the Desktop's capture is built on it and the windows come back to it. macOS arranges a new
    /// display in the step that brings it online, so there is nothing to wait for.
    func handsBackAtMake(_ s: Seen) -> Bool { s.isMain && s.realScreens > 0 && mayHandBack }

    /// The headless release is due (Watch's: a real screen has worked 2 s), but a device shows this display as its Virtual
    /// Desktop, and only the main place is in the way: Sill gives that back (`handedBack`) and it stays, whether macOS
    /// took it or not (`look`'s role), in place of a removal and a make for the device that shows it.
    func staysInstead(_ s: Seen) -> Bool { role == .headless && shownBesideAScreen(s) && s.isMain && mayHandBack }

    /// The coordinator gave the main place back; `took`: a real screen is the main display now. One that macOS did not take
    /// is the last in this display's life.
    mutating func handedBack(took: Bool) {
        handBacks += 1
        if !took { handBackRefused = true }
        mainSince = nil
    }

    /// The coordinator made the Desktop's display in `role` at `now` (the Virtual Desktop on a `.make`, or the headless
    /// one by Watch).
    mutating func made(_ role: Role, at now: Double) {
        self.role = role
        madeAt = now
        handBacks = 0               // another display: what was counted of the last one's main place is over
        mainSince = nil             // …and since when it was the main one: a swap (HDR) has no look with none between the two
        handBackRefused = false
        record(now)
    }

    /// The Desktop's display went at `now`: removed by Sill (any reason, either role, Quit) or by macOS.
    mutating func removed(at now: Double) {
        role = nil
        record(now)
    }

    /// One of the two displays of a swap went at `now`, the other staying: a change like any, so a swap counts as two in the minute.
    mutating func swapped(at now: Double) { record(now) }

    /// It changed in place at `now`: a change like any, for the spacing; the display, and what is counted of its life, go on.
    mutating func changedInPlace(at now: Double) { record(now) }

    /// What becomes of a swap once the new display is up, or is not.
    enum SwapEnd: Equatable {
        /// The windows go over, the Desktop starts on the new one, and the old one goes.
        case turnOver
        /// The new one goes, and the old one stays, `why` for the line; nil: nothing is wrong with it, this Mac was locked meanwhile, and
        /// it is asked again after the unlock.
        case back(why: String?)
    }

    /// `like`: the size the one there has, which the new one was made at; `came`: what it came up at, nil when it did not;
    /// `shares`: what is wrong with its number (DisplayNumbers), nil with one of its own; `listed`: ScreenCaptureKit lists it, so it can be streamed.
    static func swapEnd(like: VirtualDesktopSize.Size, came: VirtualDesktopSize.Size?, shares: String?, listed: Bool, locked: Bool) -> SwapEnd {
        if locked { return .back(why: nil) }
        guard let came else { return .back(why: "the new display never came up") }
        if let shares { return .back(why: shares) }
        if came != like {
            return .back(why: "the new display came up at \(came.widthPt)×\(came.heightPt) @\(came.scale)×, not \(like.widthPt)×\(like.heightPt) @\(like.scale)×")
        }
        return listed ? .turnOver : .back(why: "macOS does not offer the new display to stream")
    }

    /// The earliest time the next make or removal may be: `spacing` after the last change, and a minute after the
    /// `perMinute`-th last.
    var nextAllowed: Double {
        var t = -Double.infinity
        if let last = changes.last { t = last + Self.spacing }
        if changes.count >= Self.perMinute { t = max(t, changes[changes.count - Self.perMinute] + Self.minute) }
        return t
    }

    /// How long a device that starts on the Virtual Desktop waits for the spacing before its make, with nothing streaming
    /// (DesktopDisplays.startsOnVirtual; it would see the main display meanwhile): what is left of `spacing`, never more;
    /// 0 when a make may be now, and when a minute's changes are full, whose wait is too long to show nothing.
    func startWait(at now: Double) -> Double {
        let left = nextAllowed - now
        return left > 0 && left <= Self.spacing ? left : 0
    }

    private func spaced(_ c: Change, now: Double) -> Decision {
        let next = nextAllowed
        guard now >= next else { return .spaced(c, until: next) }
        switch c {
        case .make: return .make
        case .remove(let why): return .remove(why)
        case .swap(let why): return .swap(why)
        case .inPlace(let why): return .inPlace(why)
        }
    }

    private mutating func record(_ t: Double) {
        changes.append(t)
        if changes.count > Self.perMinute { changes.removeFirst(changes.count - Self.perMinute) }
    }

    // MARK: The lines (Sill.log; each names no window)

    /// Why it went, in the removal's line; `grace`: the grace it had (Settings' 5 or 30 s, a test host's its own); `stays`:
    /// it counted from the last of its devices' disconnect.
    static func words(_ why: Why, grace: Double, stays: Bool = false) -> String {
        switch why {
        case .grace: return stays ? "the devices that showed it have been gone for \(Int(grace)) s" : "no device has shown it for \(Int(grace)) s"
        case .switchedOff: return "turned off"
        case .offConsole: return "this session is off the console"
        case .main: return "no device shows it, and it was the main display beside a real screen"
        case .shares: return "another display came with its number, and a stream of either may show the other"
        case .unread: return "macOS reads no size of it any more, since another display had its number for a moment"
        case .hdr: return "HDR was turned on or off, and it is made anew for that"
        }
    }

    /// "Virtual Desktop: no device has shown it for 5 s; moved 3 windows to Built-in Retina Display and removed it.":
    /// `moved` of `of` windows on it went to `to` (the main display's name) first; `grace`: the grace it had.
    static func removedLine(_ why: Why, moved: Int, of: Int, to: String, grace: Double, stays: Bool = false) -> String {
        let windows: String
        if of == 0 {
            windows = ""
        } else if moved == of {
            windows = "moved \(of) window\(of == 1 ? "" : "s") to \(to) and "
        } else {
            windows = "moved \(moved) of \(of) windows to \(to) (the rest go where macOS puts them) and "
        }
        return "Virtual Desktop: \(words(why, grace: grace, stays: stays)); \(windows)removed it."
    }

    /// A swap done, one line: "Virtual Desktop: Color changed, so an HDR display took its place (id 184, then 185) in 840 ms; 2
    /// windows went over. The devices kept the last picture meanwhile.": `ids` nil, a test host's, none made; `held`: a device
    /// was shown it, whose picture stood still from the start of `ms` to the new display's first.
    static func swappedLine(hdr: Bool, ids: (old: UInt32, new: UInt32)?, ms: Int, moved: Int, of: Int, held: Bool, headless: Bool = false) -> String {
        let windows = of == 0 ? "" : moved == of ? "; \(of) window\(of == 1 ? "" : "s") went over"
            : "; \(moved) of \(of) windows went over (the rest go where macOS puts them)"
        return (headless ? "Headless display" : "Virtual Desktop") + ": Color changed, so an \(hdr ? "HDR" : "SDR") display took its place"
            + (ids.map { " (id \($0.old), then \($0.new))" } ?? "") + " in \(ms) ms" + windows + "."
            + (held ? " The devices kept the last picture meanwhile." : "") + (ids == nil ? " (TEST ONLY: none was made.)" : "")
    }

    /// A swap whose new display was no use (`why`): it stays as it was until Color is chosen again. `changed`: it had changed in place already, and
    /// only the apps that were open were not told (VirtualDesktopColor).
    static func swapFailedLine(hdr: Bool, why: String, changed: Bool = false) -> String {
        if changed { return "Virtual Desktop: another \(hdr ? "HDR" : "SDR") display could not take its place (\(why)); it stays, and apps that were open may show HDR wrong until they are opened again." }
        return "Virtual Desktop: could not be made anew for \(hdr ? "HDR" : "SDR") (\(why)); it stays as it was, sent in SDR, until Color is chosen again."
    }

    /// The grace (`grace` seconds) ended while the Mac is locked: once a lock.
    static func lockedLine(grace: Double) -> String {
        "Virtual Desktop: kept while this Mac is locked; it goes \(Int(grace)) s after the unlock unless a device shows it."
    }

    /// The make's line: "Virtual Desktop 1089×800 pt @2× at 60 Hz id 7: made in 412 ms for iPad mini (its picture: 728×535
    /// pt).": the mode it came up at (`came`, its points and scale as CoreGraphics reads them, and its rate), the one asked
    /// for too when it differs, its ID, how long the make took, and the device it is for (`device`: nil for none known,
    /// VirtualDesktopSize.fallback) with the space its picture has (`space`, rule A: its panel, in its points; nil for a size
    /// the person chose) and, for an iPhone, its pixels and whether the desktop is pixel for pixel (`pixels`,
    /// VirtualDesktopSize.pixelWords: "(its picture: 393×793 pt, 1179×2379 px; pixel for pixel)"). `id` nil: a test host's,
    /// said and never made (SILL_TEST_VIRTUAL_DESKTOP).
    static func madeLine(came: VirtualDesktopSize.Size, asked: VirtualDesktopSize.Size, hz: Int, id: UInt32?, ms: Int,
                         device: String?, space: CGSize? = nil, pixels: String? = nil) -> String {
        let mode = "\(came.widthPt)×\(came.heightPt) pt @\(came.scale)× at \(hz) Hz"
        let askedWords = came == asked ? "" : " (asked \(asked.widthPt)×\(asked.heightPt) @\(asked.scale)×)"
        let f = VirtualDesktopSize.fallback
        // Whole points (a host takes no side outside 1…16384, ViewportBounds; a side that is no number prints none).
        let picture = space.flatMap { s -> String? in
            guard s.width.isFinite, s.height.isFinite, abs(s.width) < 1e6, abs(s.height) < 1e6 else { return nil }
            return " (its picture: \(Int(s.width.rounded()))×\(Int(s.height.rounded())) pt" + (pixels.map { ", \($0)" } ?? "") + ")"
        } ?? ""
        let whose = device.map { "for \($0)\(picture)" } ?? "at \(f.widthPt)×\(f.heightPt): no device's screen known yet"
        guard let id else { return "Virtual Desktop \(mode)\(askedWords): said, never made (TEST ONLY, \(testVariable)), \(whose)." }
        return "Virtual Desktop \(mode)\(askedWords) id \(id): made in \(ms) ms \(whose)."
    }

    // MARK: Who holds it, and a new size that waits (Noah, 2026-12-24)

    /// The devices that hold it while it `stays`: those connected while it was shown, and no other. Sill streams one picture, so
    /// it was every such device's; one that connects later, while something else shows, never holds it. A device with a key is
    /// known by it, so one that drops and comes back within the grace, on another connection, holds it still.
    struct Holders: Equatable {
        enum Device: Hashable { case key(Data), session(ObjectIdentifier) }
        private(set) var showed: Set<Device> = []

        /// Each look: whether the Virtual Desktop exists and is shown now, and the devices connected. A session without a key
        /// is forgotten as it leaves (a later connection may take its identifier); all are when the display went.
        mutating func look(exists: Bool, shown: Bool, connected: Set<Device>) {
            guard exists else { showed = []; return }
            if shown { showed.formUnion(connected) }
            showed = showed.filter {
                if case .session = $0 { return connected.contains($0) }
                return true
            }
        }

        /// One of them is among the devices connected now.
        func hold(_ connected: Set<Device>) -> Bool { !showed.isDisjoint(with: connected) }
    }

    /// A display that stays through a whole connection would keep a size nobody wants any more (another Resolution chosen, a
    /// size it could not follow in place): it is made again as a device shows it anew, never while one looks at it, nor
    /// while none does, which would move its windows for nobody.
    struct Refit: Equatable {
        private(set) var ready = false
        /// `due`: it should have another size than it was made for. True: make it again now.
        mutating func look(due: Bool, shown: Bool) -> Bool {
            if !due { ready = false } else if !shown { ready = true }
            return shown && ready
        }
    }

    /// The line of a Refit's removal.
    static let refitLine = "Virtual Desktop: it should have another size since it was made; removed it: the next one is made at that size."

    // MARK: TEST ONLY (a --synthetic host: the rules run for real, and nothing is made)

    static let testVariable = "SILL_TEST_VIRTUAL_DESKTOP"
    static let testGraceVariable = "SILL_TEST_VD_GRACE"

    /// TEST ONLY: `SILL_TEST_VIRTUAL_DESKTOP=1` on a test host (`--synthetic`, never Sill.app's own executable:
    /// DoorPolicy.isTestHost) with SILL_TEST_DISPLAYS (`stops`), whose stops are its screens: this host can have the
    /// Virtual Desktop, which it only says it makes (SillDisplays.say, as SILL_TEST_HEADLESS's display), listed as one more
    /// stop after them; and `SILL_TEST_VD_GRACE=<s>` (1 to 120) its grace in place of Settings' (`wait`: the config's, 5 or
    /// 30 s, the CLI's --virtual-desktop-wait). Whether it is on, the grace, and the lines it prints at start (none without
    /// the variables; anywhere else one line says they are ignored).
    static func testHook(environment: [String: String], testHost: Bool, stops: Bool, wait: Double) -> (on: Bool, grace: Double?, lines: [String]) {
        let asked = environment[testVariable].map { !$0.isEmpty && $0 != "0" } ?? false
        let raw = environment[testGraceVariable] ?? ""
        guard asked || !raw.isEmpty else { return (false, nil, []) }
        guard testHost else {
            return (false, nil, ["\(testVariable) and \(testGraceVariable) ignored: only a --synthetic test host takes them, never Sill.app."])
        }
        guard asked, stops else {
            return (false, nil, ["\(testVariable) and \(testGraceVariable) ignored: they need SILL_TEST_DISPLAYS, whose stops are the screens, and \(testVariable)=1."])
        }
        var lines: [String] = []
        var g: Double?
        if !raw.isEmpty {
            if let v = Double(raw), v.isFinite, v >= 1, v <= 120 { g = v } else { lines.append("\(testGraceVariable)=\(raw) ignored: seconds from 1 to 120.") }
        }
        lines.append("Test Virtual Desktop: this host can have it and only says it makes it, never makes one (\(testVariable)); "
                     + "its grace \(Int(g ?? wait)) s.")
        return (true, g, lines)
    }

    /// A make or a removal that waited for the spacing, once done: "Virtual Desktop: waited 2.1 s before making it (3 s
    /// since the last change)."; `perMinute` changes in the last minute say so instead.
    static func waitedLine(_ c: Change, waited: Double, fullMinute: Bool) -> String {
        let what: String
        switch c {
        case .make: what = "making it"
        case .remove: what = "removing it"
        case .swap: what = "making it anew"
        case .inPlace: what = "changing it"
        }
        let why = fullMinute ? "\(perMinute) changes in a minute" : "\(Int(spacing)) s since the last change"
        return "Virtual Desktop: waited \(String(format: "%.1f", waited)) s before \(what) (\(why))."
    }
}
