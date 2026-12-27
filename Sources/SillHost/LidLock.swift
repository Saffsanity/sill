import CoreGraphics
import Foundation

/// A MacBook's closed lid while Sill's display is there (Noah's try of PR #533, 2026-12-15, a MacBook with no monitor,
/// on power, an iPad; his Lock Screen setting "immediately"). Pure: compiled and checked by Tests/checks/lid-lock.
///
/// Noah, 2026-12-15: "No switch. Closing the Mac lid should lock the mac even if Sill is connected. We need the lock
/// screen to show correctly on Sill when the lid is closed." Without Sill a closed lid with no monitor sleeps the Mac,
/// and macOS asks for the password at the wake as its Lock Screen setting says. Sill's display counts as a monitor, so
/// with it macOS neither sleeps nor locks (proven once, 21:51:15 to 21:51:32 of his try: the Virtual Desktop shown, the
/// lid closed, nothing locked). Three rules here, each Sill doing what macOS would have done had Sill's display not been
/// there, and nothing where it would have done nothing:
/// - **The lock** (`Watch`): the lid closes (the lid's own sensor, IOPMrootDomain's AppleClamshellState, as #533 reads it,
///   so a display that only sleeps is no closing) and no real screen works (a monitor, Sidecar, another app's display;
///   the closed lid's own screen counts only while macOS may not sleep at all, `pmset disablesleep 1`, as #533's
///   `HeadlessDesktopPolicy.countsAsScreen`): Sill locks the Mac once, through the privacy lock's locker (ScreenLocker:
///   Sill.app alone locks, anything else says it would), after the delay the Lock Screen setting asks for (`Password`:
///   `immediately` is `settle`, one second, so a lock macOS makes by itself is seen first). Once a closing: a lock by
///   anyone during it (macOS's, Sill's, the privacy lock's) spends it, so the person's unlock from a device that follows
///   is never locked again until the lid has opened and closed once more. With a real screen working nothing happens,
///   and the closing is looked at again if it goes (a monitor unplugged with the lid still closed). A launch that finds
///   the lid closed already is no closing (the person who launched Sill is using the Mac so). A Mac whose setting never
///   asks for a password is not locked (macOS would not have asked); one Sill cannot read is locked at once.
/// - **The main display** (`arrangement`): while no real screen works, a closed lid's own screen can stay online and
///   the main display (his try: "2 online, 2 active" after the unlock, Sill's display to its left), and macOS draws the
///   lock screen's password field on the main display, so it never showed on Sill's. Sill makes its Desktop display the
///   main one, by the public display configuration for this app only (`CGConfigureDisplayOrigin`, `.forAppOnly`: macOS
///   puts it back when Sill quits or crashes), shifting every display alike so the arrangement keeps its shape, and puts
///   the old origins back as soon as a real screen works or Sill's display goes. Untried: no agent may change this Mac's
///   displays; the log lines say which display was main before and after.
/// - **The words** (`typesBlind`): a list for a device while the screen is locked and the Desktop is Sill's own display
///   with no real screen says `lockOnSills`, and a paired device says the password can be typed though the field may not
///   show (LockedMac.blindLine).
enum LidLock {
    // MARK: The Lock Screen setting

    /// What the person's Lock Screen setting asks ("Require password after screen saver begins or display is turned
    /// off"), as `sysadminctl -screenLock status` says it (on stderr, no privilege needed): never; after `seconds` (0:
    /// immediately); or not known (no answer, words not known), which locks at once, so a closed lid is never left
    /// unlocked for a reading that failed.
    enum Password: Equatable { case never, after(Double), unknown }

    /// `sysadminctl -screenLock status`'s words: "screenLock delay is immediate", "screenLock delay is 300 seconds",
    /// "screenLock is off" (macOS 27.2.1 says the first on Noah's Mac, measured 2026-12-15).
    static func password(sysadminctl text: String) -> Password {
        for line in text.split(whereSeparator: \.isNewline) {
            let l = line.lowercased()
            if l.contains("screenlock is off") { return .never }
            guard let r = l.range(of: "screenlock delay is ") else { continue }
            let rest = l[r.upperBound...].trimmingCharacters(in: .whitespaces)
            if rest.hasPrefix("immediate") { return .after(0) }
            let number = rest.prefix { $0.isNumber }
            if let n = Double(number), n >= 0 { return .after(n) }
        }
        return .unknown
    }

    /// The log's line when the reading changes (at launch, and at a closing that finds it changed).
    static func passwordLine(_ p: Password) -> String {
        switch p {
        case .never: return "Lid: this Mac's Lock Screen setting never asks for the password, so a closed lid is not locked by Sill."
        case .after(let s) where s <= 0: return "Lid: this Mac's Lock Screen setting asks for the password immediately; a closed lid with no real screen is locked at once."
        case .after(let s): return "Lid: this Mac's Lock Screen setting asks for the password after \(Int(s)) s; a closed lid with no real screen is locked then."
        case .unknown: return "Lid: this Mac's Lock Screen setting could not be read; a closed lid with no real screen is locked at once."
        }
    }

    // MARK: The lock

    /// The lock's least wait after the lid closed: a lock macOS makes by itself (its clamshell sleep, a closed lid with
    /// nothing else) is seen in it, so Sill never locks a second time.
    static let settle: Double = 1

    /// This Mac's console as SessionLock's gate reads it, for the rule (PrivacyPolicy.Mac's cases): unlocked; this
    /// session's screen locked; another user or the login window on the console; no reading established yet.
    enum Mac: Equatable { case unlocked, locked, offConsole, unknown }

    enum Decision: Equatable {
        /// Nothing now.
        case none
        /// Look again at `until` (the Lock Screen setting's delay, or the settle).
        case wait(until: Double)
        /// Lock this Mac now; the log's line says why.
        case lock(String)
    }

    /// The lid's closings as Sill has looked at them, and the rule. Times are seconds on one clock (the coordinator's);
    /// nothing here reads a clock, a display or the lid.
    struct Watch: Equatable {
        /// The lid at the last look; nil before the first.
        private(set) var lidClosed: Bool?
        /// When the closing under way began (nil: the lid is open, or the closing was there at launch).
        private(set) var closedAt: Double?
        /// The closing under way has had its lock (Sill's, or one by anyone while it lasted), or was there at launch:
        /// nothing locks again until the lid opens and closes once more.
        private(set) var spent = false

        init() {}

        /// A look at `now`: the lid, the real screens that work as #533 counts them (`realScreens`: a monitor, Sidecar,
        /// another app's display; the closed lid's own screen only while macOS may not sleep), the console, and the
        /// Lock Screen setting.
        mutating func look(lidClosed closed: Bool, realScreens: Int, mac: Mac, password: Password, at now: Double) -> Decision {
            defer { lidClosed = closed }
            guard closed else {
                closedAt = nil          // no closing under way; the next one starts afresh
                return .none
            }
            guard let was = lidClosed else {
                spent = true            // closed at launch: no closing of Sill's to lock for
                return .none
            }
            if !was {
                closedAt = now          // a new closing
                spent = false
            }
            guard !spent, let closedAt else { return .none }
            switch mac {
            case .locked:
                spent = true            // locked during the closing, by anyone: the unlock that follows stands
                return .none
            case .offConsole, .unknown:
                return .none
            case .unlocked:
                break
            }
            guard realScreens == 0 else { return .none }     // macOS's own behaviour: a real screen works
            let delay: Double
            switch password {
            case .never: return .none                           // macOS would not have asked
            case .after(let s): delay = max(s, 0)
            case .unknown: delay = 0
            }
            let due = closedAt + max(delay, LidLock.settle)
            guard now >= due else { return .wait(until: due) }
            spent = true
            return .lock(LidLock.lockLine(password: password))
        }
    }

    /// The log's line for Sill's lock: why it locked.
    static func lockLine(password: Password) -> String {
        let asks: String
        switch password {
        case .after(let s) where s <= 0: asks = "its Lock Screen setting asks for the password immediately"
        case .after(let s): asks = "its Lock Screen setting asks for the password after \(Int(s)) s"
        case .never, .unknown: asks = "its Lock Screen setting could not be read"
        }
        return "Lid: closed with no real screen working, so macOS would have slept and locked this Mac; Sill's display keeps it awake, so Sill locks it (\(asks)). It stays unlocked after the next unlock until the lid opens and closes again."
    }

    /// The lock asked for could not be made (no SACLockScreenImmediate): the displays sleep instead, which locks a Mac
    /// whose setting asks for the password at once after display sleep.
    static func unavailableLine(_ why: String) -> String {
        "Lid: could not lock this Mac (\(why)); putting its displays to sleep instead."
    }

    // MARK: The main display

    /// What to do with the arrangement now.
    enum Arrange: Equatable {
        case leave
        /// Make `sills` the main display (it is not; `was` is).
        case makeMain(sills: UInt32, was: UInt32)
        /// Put back the origins recorded before Sill made its display the main one.
        case restore
    }

    /// `sills`: Sill's Desktop display while it is online (nil otherwise); `main`: CGMainDisplayID; `realScreens`: as
    /// `Watch.look`'s; `madeMain`: Sill made its display main and has not put the arrangement back; `tried`: the display
    /// Sill last tried to make main (once a display: a refusal is not tried again in a loop).
    static func arrangement(sills: UInt32?, main: UInt32, realScreens: Int, madeMain: Bool, tried: UInt32?) -> Arrange {
        if madeMain {
            return realScreens > 0 || sills == nil ? .restore : .leave
        }
        guard realScreens == 0, let sills, sills != 0, main != sills, tried != sills else { return .leave }
        return .makeMain(sills: sills, was: main)
    }

    /// Every display's origin shifted alike so `to`'s is (0, 0), the main display's place: the arrangement keeps its
    /// shape. Nil when `to` is not among them.
    static func shifted(_ origins: [UInt32: CGPoint], to id: UInt32) -> [UInt32: CGPoint]? {
        guard let o = origins[id] else { return nil }
        return origins.mapValues { CGPoint(x: $0.x - o.x, y: $0.y - o.y) }
    }

    /// The recorded origins of the displays still online, to put back.
    static func restored(_ recorded: [UInt32: CGPoint], online: [UInt32]) -> [UInt32: CGPoint] {
        recorded.filter { online.contains($0.key) }
    }

    static func madeMainLine(sills: UInt32, was: UInt32, ok: Bool, code: Int32) -> String {
        ok ? "Lid: no real screen works; made Sill's display (id \(sills)) the main display, where the lock screen's password field goes (it was display \(was)); this app only, put back when a real screen works or Sill quits."
           : "Lid: no real screen works; could not make Sill's display (id \(sills)) the main display (CoreGraphics error \(code)); display \(was) stays the main one, and the lock screen's password field may not show on Sill's display."
    }

    static func restoredLine(main: UInt32, ok: Bool, code: Int32) -> String {
        ok ? "Lid: put the display arrangement back; the main display is display \(main) again."
           : "Lid: could not put the display arrangement back (CoreGraphics error \(code)); macOS puts it back when Sill quits."
    }

    // MARK: The picture through a closing (Noah's third try of 2026-12-15, 23:01:47)

    /// A closing with no real screen left, as Sill's looks see it, for the rule that makes Sill's display at once.
    ///
    /// Noah's third try (a MacBook on power, no monitor, an iPad; the plain Desktop shown, the lid closed at 23:01:47):
    /// "failed completely frozen". macOS's log (pmset) shows why the race was there: with no display left, macOS sleeps a
    /// closed lid ("Clamshell Sleep") about two seconds after the closing and again as each wake's grace of ten seconds
    /// ends, however often a tap wakes it (23:01:49, 23:01:59, 23:02:10); only a display of Sill's stops that (the
    /// Virtual Desktop shown at 22:57:28: no sleep at all). Sill made none: the Desktop's capture lost the closed screen
    /// 0.1 s before macOS locked, its restart found the Mac locked and ended, the closed screen still read "active" so no
    /// display sleep was seen and the tap at 23:01:49.97 was no wake to Sill, and the two looks that came (23:02:00.025,
    /// 23:02:10.169) each found the screens asleep as macOS slept again. At 22:58:52 the same race was won by luck.
    /// So a closing seen with no real screen working (a monitor, Sidecar, another app's display; the closed lid's own
    /// screen is none, as #533 counts) makes Sill's display at once: no settle, no hysteresis after a wake, no wait for a
    /// display sleep to end (the dark is the lid's), from the closing until the lid opens. A launch that finds the lid
    /// closed is no closing (the rules before stand: at most three seconds, inside the wake's ten), nor is a closing with a
    /// monitor working (a fast user switch's second without monitors stays waited out, Noah's test of 2026-11-12).
    struct Closing: Equatable {
        /// The lid at the last look; nil before the first.
        private(set) var lidClosed: Bool?
        /// A closing seen with no real screen working, until the lid opens.
        private(set) var noScreen = false

        init() {}

        /// A look: the lid, and the real screens as #533 counts them. True when this look is a new closing.
        @discardableResult
        mutating func saw(lidClosed closed: Bool, realScreens: Int) -> Bool {
            defer { lidClosed = closed }
            guard closed else {
                noScreen = false            // opened: the next closing starts afresh
                return false
            }
            guard let was = lidClosed, !was else { return false }   // closed at launch, or no change
            noScreen = realScreens == 0
            return true
        }

        /// Sill's display is made at once: a closing with no real screen, and none working now.
        func atOnce(realScreens: Int) -> Bool { noScreen && realScreens == 0 }
    }

    /// Whether Sill makes its display now, at the closing or at any wake after it (`atOnce`: `Closing.atOnce`), and holds
    /// this Mac awake for it (`awakeCap`): a device connected that shows something (the Desktop, a window, the lock's
    /// placeholder, or a capture the host is starting again), no display of Sill's for the Desktop yet and none being
    /// made, and the rules that let Sill make one at all (`gate`: HeadlessDesktopPolicy.needsVirtualDesktop with no real
    /// screen: the switch, Screen Recording, this session on the console). No device: nothing is made or held, and the
    /// Mac sleeps as macOS says.
    static func keepsPicture(atOnce: Bool, devices: Int, showing: Bool, sills: Bool, gate: Bool) -> Bool {
        atOnce && devices > 0 && showing && !sills && gate
    }

    /// The longest Sill holds this Mac awake for its display (`kIOPMAssertNetworkClientActive`, released as soon as the
    /// display is up or the lid opens). Apple's documentation (IOPMLib.h): `PreventUserIdleSystemSleep` "may still sleep
    /// for lid close"; `PreventSystemSleep`, the kind WindowServer's ten-second grace holds (macOS's log shows Clamshell
    /// Sleep coming the moment that grace ends), is "deprecated ... not supported"; `NetworkClientActive`, for "remote
    /// clients connected and active", "keeps the system awake in dark or full wake, as long as the system is on AC
    /// power", and says nothing of a lid. So it may not hold against Clamshell Sleep: the display made at once is what
    /// is sure, and this is a hedge, untried.
    static let awakeCap: Double = 10

    /// Why `keepsPicture` was asked.
    enum Moment: Equatable { case closing, wake, tap }

    static func keepsPictureLine(_ m: Moment) -> String {
        let when: String
        switch m {
        case .closing: when = "the lid closed"
        case .wake: when = "this Mac woke with its lid closed"
        case .tap: when = "a device woke this Mac with its lid closed"
        }
        return "Lid: \(when) and no real screen works while a device is shown this Mac; making Sill's display now, holding this Mac awake for it (at most \(Int(awakeCap)) s)."
    }

    // MARK: The words on a device

    /// Whether a list for a device says `lockOnSills`: this session's screen locked (not off console), the Desktop on
    /// Sill's own display, and no real screen working, where the password field may be on a closed lid's screen.
    static func typesBlind(screenLocked: Bool, desktopOnSills: Bool, realScreens: Int) -> Bool {
        screenLocked && desktopOnSills && realScreens == 0
    }
}
