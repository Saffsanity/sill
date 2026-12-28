import Foundation
import os
import StreamProtocol

/// A locked Mac (docs/locked-mac-plan.md; Noah's finding of 2026-10-31, and his rule: "When the user is
/// locked, it should only show the lock screen, no virtual desktop, no desktop, no apps, nothing other
/// than the login screen."). What SessionLock's witnesses say of this Mac's console, how they make one
/// reading, and what each reading lets the devices see and do.
///
/// - Three readings (`Reading`): unlocked; this session's screen locked (on the console, the lock screen
///   up); off console (another user's session, the login window, or nobody on the console). An unknown
///   counts as locked: a witness not read yet, one that cannot be read, a read that does not answer
///   within its bound, a lock notification with no unlock yet (`reading`).
/// - The witnesses (`Witnesses`), any one saying locked wins: the console's user (SCDynamicStore), the
///   screen's lock state (notify(3)'s `com.apple.sessionagent.screenIsLocked`), the session dictionary
///   (CGSessionCopyCurrentDictionary, a bounded confirmation read off the main actor), and Sill.app's
///   notifications, which set a reading themselves (`noteNames`). TEST ONLY: a test host's file or
///   variable.
/// - The effective reading (`Reader`): a lock, and a change between the two locked readings, at once;
///   an unlock only once every witness has said unlocked for `settle` seconds and a session read made
///   since confirmed it, so this Mac's own lock a second after every return to the console never lets
///   the windows out for that second. The first reading with every witness read is taken as it is.
/// - What each reading allows (`allowed`): unlocked, everything; screen locked, a placeholder in place of
///   the picture (the display only with `lockScreenStreams`) and input from paired sessions alone (the
///   owner types the password); off console, nothing: no capture, no input, no display activity.
/// - The server's gate (`LockGate`, `withheld`): from the moment a witness says locked, no picture of the
///   Mac but the placeholder, no thumbnail, icon, app list, sound, clipboard, pointer or cursor shape
///   leaves this Mac, whatever the main actor is doing.
/// - A device's requests (`decide`), judged by the more restrictive of the reading at their arrival and
///   now (`restrictive`), so nothing sent while locked acts after the unlock.
/// - The stream (`Restore`): what streamed at the lock comes back after the unlock.
///
/// Unlocked, nothing is changed: the list is the one given, every request is taken, nothing is withheld.
///
/// The off-console view (docs/off-console-plan.md, issue #316): with the Mac's own switch, Show this account
/// while another user is on the screen (`HostConfig.offConsoleView`), a Mac off console whose console's user
/// says so (`consoleTaken`: never a notification or the session dictionary) shows the devices this session's
/// own desktop and windows, to look at (`offConsoleView`, `offConsoleViewAllowed`), and nothing they send acts
/// on it. The switch off, or any other reading, everything here is as before.
/// Pure (Foundation, os and StreamProtocol's types), checked with swiftc (Tests/checks/lock-policy).
enum LockPolicy {
    // MARK: The readings

    /// What this Mac's console is, in the order of what each keeps from the devices.
    enum Reading: Int, CaseIterable, Comparable, Sendable {
        /// This user's session is on the console and its screen is unlocked.
        case unlocked = 0
        /// This user's session is on the console with its lock screen up.
        case screenLocked = 1
        /// Another user's session, the login window, or no session at all is on the console.
        case offConsole = 2

        static func < (a: Reading, b: Reading) -> Bool { a.rawValue < b.rawValue }
        var locked: Bool { self != .unlocked }
    }

    /// The more restrictive of two readings: a device's request is judged by the reading at its
    /// arrival and the reading now, so nothing sent while the Mac read locked acts after an unlock, and
    /// nothing that arrived unlocked acts after a lock.
    static func restrictive(_ a: Reading, _ b: Reading) -> Reading { max(a, b) }

    // MARK: The witnesses

    /// The console's user (`SCDynamicStoreCopyConsoleUser`, State:/Users/ConsoleUser): this process's
    /// user, another one (loginwindow, uid 0, during a fast user switch), nobody, or no answer.
    enum Console: Equatable, Sendable { case notRead, thisUser, otherUser, nobody, unreadable }

    /// `name` and `uid` as SCDynamicStoreCopyConsoleUser gives them (nil name: nobody), `readable`
    /// false when the dynamic store could not be asked at all. The top-level console user, never the
    /// per-session SessionInfo's kCGSSessionOnConsoleKey, which a fast user switch left at 1 for this
    /// session for a minute (the review, 2026-10-31).
    static func console(name: String?, uid: UInt32, ownUID: UInt32, readable: Bool) -> Console {
        guard readable else { return .unreadable }
        guard let name, !name.isEmpty else { return .nobody }
        // loginwindow is on the console between users (uid 0); any other uid is another user's session.
        return name != "loginwindow" && uid == ownUID ? .thisUser : .otherUser
    }

    /// The screen's lock state (notify(3)): loginwindow sets `screenStateName`'s state to 1 at a lock and
    /// to 0 at the unlock and when this session moves off the console (seen 2026-10-31). It posts that name only at a
    /// lock; an unlock it posts as `screenUnlockedName`, the state just set back (its own log, 2026-12-21). A host that
    /// heard the first name alone learned of an unlock through Sill.app's main thread or the once-a-second poll only: on
    /// 2026-12-21 the main thread hung, and Sill never said the Mac was unlocked.
    enum Screen: Equatable, Sendable { case notRead, locked, unlocked, unreadable }
    static let screenStateName = "com.apple.sessionagent.screenIsLocked"
    static let screenUnlockedName = "com.apple.sessionagent.screenIsUnlocked"

    /// The names SessionLock registers for the screen's state read under `state` (a test's own name has a second one of
    /// its own): each only makes it look; what it finds is the state's.
    static func screenNames(state: String) -> [String] {
        [state, state == screenStateName ? screenUnlockedName : state + ".unlocked"]
    }

    /// notify_register_dispatch's and notify_get_state's answers (0 is NOTIFY_STATUS_OK) and the state.
    static func screen(registered: UInt32, got: UInt32, state: UInt64) -> Screen {
        guard registered == 0, got == 0 else { return .unreadable }
        return state == 0 ? .unlocked : .locked
    }

    /// CGSessionCopyCurrentDictionary, read with a bound (`sessionBound`) off the main actor.
    enum Session: Equatable, Sendable { case notRead, unlocked, screenLocked, offConsole, noDictionary, unanswered }

    /// The dictionary's reading: none (no GUI session for this process) counts as locked; on the console
    /// only with `kCGSSessionOnConsoleKey` 1; locked with `CGSSessionScreenIsLocked` anything but false.
    static func session(_ d: [String: Any]?) -> Session {
        guard let d else { return .noDictionary }
        guard let onConsole = d["kCGSSessionOnConsoleKey"] as? NSNumber, onConsole.boolValue else { return .offConsole }
        if let locked = d["CGSSessionScreenIsLocked"] {
            guard let n = locked as? NSNumber, !n.boolValue else { return .screenLocked }
        }
        return .unlocked
    }

    /// A notification Sill.app hears (`noteNames`), or the TEST ONLY hook's stand-in for one.
    enum Note: Equatable, Sendable { case screenLocked, screenUnlocked, offConsole, onConsole }

    /// The distributed notifications loginwindow posts (registered with `.deliverImmediately`, so none
    /// waits while Sill.app is not active) and NSWorkspace's session notifications, by name.
    static let distributedNames = ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked",
                                   "com.apple.sessionDidMoveOffConsole", "com.apple.sessionDidMoveOnConsole"]
    static let workspaceNames = ["NSWorkspaceSessionDidResignActiveNotification", "NSWorkspaceSessionDidBecomeActiveNotification"]
    static let noteNames: [String: Note] = [
        "com.apple.screenIsLocked": .screenLocked,
        "com.apple.screenIsUnlocked": .screenUnlocked,
        "com.apple.sessionDidMoveOffConsole": .offConsole,
        "com.apple.sessionDidMoveOnConsole": .onConsole,
        "NSWorkspaceSessionDidResignActiveNotification": .offConsole,
        "NSWorkspaceSessionDidBecomeActiveNotification": .onConsole,
    ]

    /// Every witness SessionLock has, as last read.
    struct Witnesses: Equatable, Sendable {
        var console: Console = .notRead
        var screen: Screen = .notRead
        var session: Session = .notRead
        /// `.screenLocked` while a lock notification has had no unlock (nor an unlock seen by `screen`).
        var screenNote: Note?
        /// `.offConsole` while a switch away has had no switch back (nor a return seen by `console`).
        var consoleNote: Note?
        /// TEST ONLY: what a test host's SILL_TEST_LOCKED or SILL_TEST_LOCKED_FILE says, nil for nothing.
        var test: Reading?

        init() {}
    }

    /// Whether this session's lock screen is up now, by its witnesses read at this very moment (UnlockTyping,
    /// kind 51: the Mac types a device's password only then). Unlike `reading`, which counts anything unknown as
    /// locked, nothing unknown counts here: this user on the console and the screen's own state saying locked,
    /// and a TEST ONLY reading (when set) saying the screen is locked. `screenWitnessed` false (a test host whose
    /// own screen is not consulted) leaves the screen to the test reading alone, which must then be set.
    static func lockScreenUpNow(console: Console, screen: Screen, test: Reading?, screenWitnessed: Bool) -> Bool {
        guard console == .thisUser else { return false }
        if screenWitnessed, screen != .locked { return false }
        if let test { return test == .screenLocked }
        return screenWitnessed
    }

    /// The witnesses' reading: off console when any console witness says so or the console's user is
    /// unknown; else locked when any screen witness says so or one is unknown; else unlocked. A test
    /// host's file or variable adds its reading, the more restrictive one winning.
    static func reading(_ w: Witnesses) -> Reading {
        var r = w.test ?? .unlocked
        if w.console != .thisUser { r = max(r, .offConsole) }
        if w.consoleNote == .offConsole { r = max(r, .offConsole) }
        switch w.session {
        case .unlocked: break
        case .offConsole: r = max(r, .offConsole)
        case .notRead, .screenLocked, .noDictionary, .unanswered: r = max(r, .screenLocked)
        }
        if w.screen != .unlocked { r = max(r, .screenLocked) }
        if w.screenNote == .screenLocked { r = max(r, .screenLocked) }
        return r
    }

    /// Whether a session read could change the reading now: every other witness says unlocked, so the
    /// dictionary is what confirms it.
    static func wantsSessionRead(_ w: Witnesses) -> Bool {
        var others = w
        others.session = .unlocked
        return reading(others) == .unlocked
    }

    /// Whether SessionLock reads the session dictionary at a look (one read at a time): before it was
    /// ever read, whatever the others say, so a host that starts while the Mac reads locked has its first
    /// reading at once (and the settle for its unlock); after that only to confirm an unlock.
    static func readsSession(_ w: Witnesses) -> Bool {
        w.session == .notRead || wantsSessionRead(w)
    }

    // MARK: The off-console view (docs/off-console-plan.md)

    /// Whether another user's session, the login window or nobody holds the console, by the console's own
    /// witness (SCDynamicStore's State:/Users/ConsoleUser, watched and read at each look) or a test host's
    /// file. Never by a notification (any process can post one: a spurious one must never show this session in
    /// place of its lock screen) nor by the session dictionary (read at start and to confirm an unlock: a stale
    /// "off console" could outlast the return to the console). An unread or unreadable witness: no.
    static func consoleTaken(_ w: Witnesses) -> Bool {
        w.console == .otherUser || w.console == .nobody || w.test == .offConsole
    }

    /// Whether the devices get the off-console view now: the Mac's switch on, the gate's reading established
    /// and off console, and the console's own witness saying another session holds it (`consoleTaken`).
    static func offConsoleView(reading r: Reading, established: Bool, consoleTaken: Bool, switchOn: Bool) -> Bool {
        switchOn && established && r == .offConsole && consoleTaken
    }

    // MARK: The effective reading

    /// A change of the effective reading. `from` nil: the first reading with every witness read.
    struct Change: Equatable, Sendable {
        let from: Reading?
        let to: Reading
    }

    /// SessionLock's: the witnesses, and the reading the gate and the coordinator go by.
    struct Reader: Equatable, Sendable {
        private(set) var witnesses = Witnesses()
        /// Nil until the first look with every witness read: counts as off console (`gate`).
        private(set) var effective: Reading?
        /// Every witness has said unlocked since then, while `effective` is a locked reading.
        private(set) var unlockedSince: Double?
        /// When the newest session read that answered was started.
        private(set) var sessionReadAt: Double?

        /// How long every witness must say unlocked, with a session read made meanwhile confirming it,
        /// before a locked Mac counts as unlocked: this Mac locks itself 1 to 1.6 s after each return
        /// to the console (loginwindow, 2026-10-28, 29 and 31).
        static let settle: Double = 2

        init() {}

        /// What the gate reads: unknown counts as off console.
        var gate: Reading { effective ?? .offConsole }
        var established: Bool { effective != nil }
        /// When a look would end the settle (SessionLock looks then, after a session read).
        var settleEndsAt: Double? { unlockedSince.map { $0 + Self.settle } }
        /// Every witness says unlocked (the session dictionary included) while the effective reading is still a locked
        /// one: the raw unlock, before the settle. For the darkening alone (run 9 of PR #400: an unlock at the Mac lights
        /// its screens then, not 2 s later); the gate and everything the devices see keep the settle.
        var unlocking: Bool { unlockedSince != nil }

        /// The console's user as just read. Back to this user after another or nobody: the switch back
        /// is seen, so a switch-away notification whose switch-back was lost no longer counts.
        mutating func console(_ c: Console) {
            if c == .thisUser, witnesses.console == .otherUser || witnesses.console == .nobody { witnesses.consoleNote = nil }
            witnesses.console = c
        }

        /// The screen's lock state as just read. Unlocked after locked: the unlock is seen, so a lock
        /// notification whose unlock was lost no longer counts.
        mutating func screen(_ s: Screen) {
            if s == .unlocked, witnesses.screen == .locked { witnesses.screenNote = nil }
            witnesses.screen = s
        }

        /// A session read's answer, or `.unanswered` when its bound passed first; `startedAt`: when it
        /// was started (a read's own time, which the settle's confirmation needs).
        mutating func session(_ s: Session, startedAt: Double) {
            witnesses.session = s
            if s != .unanswered, s != .notRead { sessionReadAt = max(sessionReadAt ?? startedAt, startedAt) }
        }

        /// A notification: a lock or a switch away holds the reading locked from the look that follows (in
        /// SessionLock's handler, under the same lock, so the gate has it before any other work); an unlock
        /// or a switch back only takes that back, and never unlocks by itself.
        mutating func note(_ n: Note) {
            switch n {
            case .screenLocked: witnesses.screenNote = .screenLocked
            case .screenUnlocked: witnesses.screenNote = nil
            case .offConsole: witnesses.consoleNote = .offConsole
            case .onConsole: witnesses.consoleNote = nil
            }
        }

        mutating func test(_ r: Reading?) { witnesses.test = r }

        /// The witnesses as they are at `now`: the effective reading's change, if any. A lock, and a
        /// change between the locked readings, at once; an unlock once the settle is over and a session
        /// read started since it began answered.
        mutating func look(at now: Double) -> Change? {
            let raw = LockPolicy.reading(witnesses)
            guard let current = effective else {
                let ready = witnesses.console != .notRead && witnesses.screen != .notRead && witnesses.session != .notRead
                guard ready else { return nil }
                effective = raw
                unlockedSince = nil
                return Change(from: nil, to: raw)
            }
            guard raw == .unlocked else {
                unlockedSince = nil
                guard raw != current else { return nil }
                effective = raw
                return Change(from: current, to: raw)
            }
            guard current != .unlocked else { unlockedSince = nil; return nil }
            let since = unlockedSince ?? now
            unlockedSince = since
            guard now - since >= Self.settle, let read = sessionReadAt, read >= since else { return nil }
            unlockedSince = nil
            effective = .unlocked
            return Change(from: current, to: .unlocked)
        }
    }

    // MARK: When SessionLock reads

    /// How often the witnesses are read while a device is connected (the event-driven ones change it at
    /// once; this catches the session dictionary and the TEST ONLY file).
    static let pollInterval: Double = 1
    static func polls(devices: Int) -> Bool { devices > 0 }
    /// How long a session read may take before it counts as unanswered (locked): the review measured
    /// a median of 0.21 ms, a p99 of 4 ms and a maximum of 12 ms.
    static let sessionBound: Double = 0.5

    // MARK: What each reading allows

    /// Whether the Desktop's display streams while this session's screen is locked, so a device sees the
    /// lock screen itself, instead of the placeholder. On since 2026-10-31 (Noah: "show the real lock
    /// screen's picture"); what a capture of a locked display holds is his test's to show
    /// (docs/locked-mac-plan.md, open question 1). Off console the placeholder streams whatever this says:
    /// from this session a capture shows this session's own desktop, never the login window.
    static let lockScreenStreams = true

    /// Who types at the Mac.
    enum Input: Equatable, Sendable {
        case everyone
        /// Only a paired session: the owner types the password at the lock screen.
        case paired
        case nobody
    }

    struct Allowed: Equatable, Sendable {
        /// The Desktop's display (or the test pattern) streams; else the placeholder, a black frame.
        var display: Bool
        /// Windows: listed, picked, captured, staged, sized, their thumbnails, buttons and menus.
        var windows: Bool
        var appsAndIcons: Bool
        var launches: Bool
        var sound: Bool
        var clipboard: Bool
        /// The Mac's pointer (kind 26) and its cursor shape (kind 14), and reading either.
        var pointer: Bool
        var gestures: Bool
        /// Sill's virtual display for a picked window (the stage) may be made. One exception, written down here and in
        /// docs/locked-mac-plan.md's table: Sill's own display for the Desktop of a Mac with no working screen (PR #200,
        /// #298) is made at a locked screen too, since the lock screen streams there and takes the password; it carries
        /// the lock screen through a display filter, never a window, and is never made off console
        /// (`makesDesktopDisplay`).
        var virtualDisplay: Bool
        var input: Input
        /// A device's session connecting declares user activity (it wakes the display).
        var wakeOnConnect: Bool
        /// A person's activity a device sends, once taken, declares it.
        var wakeOnActivity: Bool
        /// The off-console view (docs/off-console-plan.md): what shows is only to look at.
        var viewOnly = false
        /// What acts on a window through Accessibility: raised and made key at a pick, sized by Aa, its
        /// buttons pressed (kind 15), its app's menus read and chosen. Never in the off-console view.
        var actsOnWindows: Bool { windows && !viewOnly }
    }

    /// Whether Sill's own display for the Desktop of a Mac with no working screen (PR #200, #61, #298) may be made at
    /// this reading: unlocked, and at a locked screen too, the one display Sill makes while locked (the lock screen
    /// streams, and the password is typed there: "Expected: the Mac unlocks and stays unlocked", #298), carrying the lock
    /// screen through a display filter, never a window. Never off console, the off-console view included: it would join
    /// the displays of the user on the screen (db9cea5). `Allowed.virtualDisplay`, the stage's, stays false while locked.
    static func makesDesktopDisplay(_ r: Reading) -> Bool { r != .offConsole }

    /// `offConsoleView`: the off-console view applies (the gate's `offConsoleView`); it changes only what off
    /// console allows.
    static func allowed(_ r: Reading, offConsoleView view: Bool = false) -> Allowed {
        switch r {
        case .unlocked:
            return Allowed(display: true, windows: true, appsAndIcons: true, launches: true, sound: true, clipboard: true,
                           pointer: true, gestures: true, virtualDisplay: true, input: .everyone,
                           wakeOnConnect: true, wakeOnActivity: true)
        case .screenLocked:
            return Allowed(display: lockScreenStreams, windows: false, appsAndIcons: false, launches: false, sound: false,
                           clipboard: false, pointer: false, gestures: false, virtualDisplay: false, input: .paired,
                           wakeOnConnect: lockScreenStreams, wakeOnActivity: true)
        case .offConsole:
            if view { return offConsoleViewAllowed }
            return Allowed(display: false, windows: false, appsAndIcons: false, launches: false, sound: false, clipboard: false,
                           pointer: false, gestures: false, virtualDisplay: false, input: .nobody,
                           wakeOnConnect: false, wakeOnActivity: false)
        }
    }

    /// The off-console view: this session's own desktop and windows, their thumbnails, the icons and the
    /// installed apps, to look at; nothing that acts (no input, launch, window's button, menu, gesture, raise or
    /// size), and nothing that is the console's or reaches it: no sound (the whole Mac's, the other user's
    /// too), no clipboard, no pointer or cursor shape (the console's), no virtual display (it would join the
    /// other user's displays), no display activity (it would light their screen).
    static let offConsoleViewAllowed = Allowed(display: true, windows: true, appsAndIcons: true, launches: false, sound: false,
                                               clipboard: false, pointer: false, gestures: false, virtualDisplay: false, input: .nobody,
                                               wakeOnConnect: false, wakeOnActivity: false, viewOnly: true)

    /// Whether a session's input lands (whole, downs too) at `r`. `paired`: its key is on the trust
    /// list now (the coordinator's `sessionPaired`).
    static func takesInput(_ r: Reading, paired: Bool) -> Bool {
        switch allowed(r).input {
        case .everyone: return true
        case .paired: return paired
        case .nobody: return false
        }
    }

    // MARK: The server's gate

    /// What a frame (kinds 0 and 1) shows: the placeholder, the Desktop's display (or the test
    /// pattern), or a window.
    enum Picture: Equatable, Sendable { case placeholder, display, window }

    /// What the server drops at `r`: every picture of the Mac but the placeholder (the display too,
    /// unless it streams at a locked screen), its thumbnails, icons and installed apps, its sound, its
    /// clipboard, its pointer and cursor shape, files (kinds 34 and 49; a refusal or a cancel of kind 49
    /// still goes, `passesLocked`), and the camera's demands (kind 46: a device's camera is refused at any
    /// lock, docs/camera-plan.md §6.3). The window list, settings, the Mac's identity, the menus' answers
    /// (none has items while locked), pongs and ticks go as ever.
    static func withheld(_ kind: StreamMessageKind, picture: Picture?, reading r: Reading, offConsoleView view: Bool = false) -> Bool {
        // The off-console view: its pictures, thumbnails, icons and apps go; nothing of the console's.
        if view, r == .offConsole { return viewWithholds(kind) }
        guard r.locked else { return false }
        switch kind {
        case .frame, .parameterSets:
            switch picture ?? .window {
            case .placeholder: return false
            case .display: return !allowed(r).display
            case .window: return true
            }
        case .thumbnail, .appIcon, .appList, .audio, .clipboard, .cursorShape, .cursorKind, .macPointer, .textFocus, .fileChunk, .fileTransfer:
            return true
        case .camera:
            return true
        case .appDates:      // what runs here and when: as the app list
            return true
        default:
            return false
        }
    }

    /// The one kind 49 the gate lets go while it withholds files (docs/files-plan.md §11): a refusal or a
    /// cancel, which says only that a device's own transfer stopped, so the device hears why at once instead
    /// of after its 30 s without progress. Never an offer, an acknowledgement or a result.
    static func passesLocked(_ t: FileTransfer) -> Bool {
        switch t.knownOp {
        case .cancel?: return true
        case .answer?: return t.accept != true
        // The Sill Folder's refusal of a listing (its reason alone, no step): says only that no round runs.
        case .syncPlan?: return t.steps == nil && t.reason != nil
        default: return false
        }
    }

    /// The off-console view's gate (`offConsoleViewAllowed`): the sound, the clipboard, the pointer and the
    /// cursor shape, files (a refusal or a cancel still goes, `passesLocked`), and the camera's demands;
    /// every picture (a window's, the display's, the placeholder's) and the catalog go.
    static func viewWithholds(_ kind: StreamMessageKind) -> Bool {
        switch kind {
        case .audio, .clipboard, .cursorShape, .cursorKind, .macPointer, .textFocus, .fileChunk, .fileTransfer: return true
        case .camera: return true
        case .appDates: return true      // the console's user's, not this session's
        default: return false
        }
    }

    // MARK: A device's requests

    /// What a device asks, as the lock weighs it.
    enum Request: Equatable {
        /// Kind 6: a window, the Desktop or nothing.
        case pick(StreamSource)
        /// Kind 47: the Desktop on the Mac's next display. Refused as a window pick is: it would show
        /// another of the Mac's screens and move its pointer.
        case nextDisplay
        /// Kind 7.
        case launch
        /// Kind 15: a window's traffic lights.
        case windowCommand
        /// Kind 27 without an id: the menus' subscription.
        case menuSubscription
        /// Kind 27 with an id, and kind 25: a menu's items, a choice.
        case menuRequest
        /// Kind 28.
        case gesture
        /// Kind 32 with text or an image: a device's Paste (`clipboardRequest`).
        case clipboardSet
        /// Kind 32 with neither: a subscription, or a stop.
        case clipboardSubscription
        /// Kinds 34 and 49 from a device: a file's part or a transfer's message (docs/files-plan.md §11).
        /// `cancels`: a cancel, which only stops what runs, and is taken whatever the reading.
        case files(cancels: Bool)
        /// Kind 8. `letsGo`: it is the up of a key or a button this device holds down on the Mac.
        case input(letsGo: Bool)
        /// Kind 48 from a device: its microphone's offer, format, packets or end (MicrophoneReceiver, on its own
        /// queue, never through the main actor; docs/microphone-plan.md §3.3). Refused at any lock, a paired
        /// device's too: Sill Microphone is every app's on this Mac, and off console another user's.
        case microphone
        /// Kind 46 from a device: its camera's offer, pause, format or frame (CameraReceiver, on its own queue,
        /// never through the main actor; docs/camera-plan.md §6.3). Refused at any lock, a paired device's
        /// too: nothing a device sends acts on a locked Mac but the password typed at its lock screen.
        case camera
        /// Kind 67 from a device: a key of its row that the Mac does itself (MacKeyHub). Refused at any lock, a paired
        /// device's too: each acts on what the lock hides.
        case macKey
        /// Anything else: settings (17), the viewport (9), a keyframe (44), Pair This iPad… (21, whose
        /// ask answers "locked" by itself), pings, stats, the hello.
        case other
    }

    /// What the lock refuses, one line each a minute at most.
    enum Refusal: String, CaseIterable, Equatable {
        case pick, launch, windowCommand, menus, gesture, clipboard, input, files, microphone, camera, macKey
    }

    enum Decision: Equatable {
        case take
        /// Only the up it is, where the pointer is: a key or a button already down on the Mac.
        case letGo
        case refuse(Refusal)
    }

    /// `paired`: the session's key is on the Mac's trust list now. Locked, a pick of the Desktop (the
    /// placeholder, which a device asks for by itself) or of nothing is taken; input from whom the
    /// reading lets type; the subscriptions and the rest; nothing else.
    static func decide(_ request: Request, reading r: Reading, paired: Bool, offConsoleView view: Bool = false) -> Decision {
        // The off-console view: a pick is taken (a window to look at, as a restart: nothing raised); the rest
        // as off console.
        if view, r == .offConsole, case .pick = request { return .take }
        guard r.locked else { return .take }
        switch request {
        case .pick(.window): return .refuse(.pick)
        case .pick: return .take
        case .nextDisplay: return .refuse(.pick)
        case .launch: return .refuse(.launch)
        case .windowCommand: return .refuse(.windowCommand)
        case .menuRequest: return .refuse(.menus)
        case .gesture: return .refuse(.gesture)
        case .clipboardSet: return .refuse(.clipboard)
        case .files(let cancels): return cancels ? .take : .refuse(.files)
        case .input(let letsGo): return takesInput(r, paired: paired) ? .take : (letsGo ? .letGo : .refuse(.input))
        case .microphone: return .refuse(.microphone)
        case .camera: return .refuse(.camera)
        case .macKey: return .refuse(.macKey)
        case .menuSubscription, .clipboardSubscription, .other: return .take
        }
    }

    /// A device's kind 32 (decoded once; nil: it did not decode), as the lock weighs it: one that sets the
    /// Mac's clipboard, text that is not empty or an image, is a set, refused while the Mac reads locked at
    /// its arrival or now; a stop (which wins over anything with it), a subscription and what does not
    /// decode are taken (HostClipboard then subscribes, stops or ignores). Found in review (#300's D2): an
    /// image has no text, so it counted as a subscription, and one sent while the Mac read locked landed on
    /// its clipboard after the unlock.
    static func clipboardRequest(_ clip: Clipboard?) -> Request {
        guard let clip, clip.stop != true else { return .clipboardSubscription }
        let sets = (clip.text.map { !$0.isEmpty } ?? false) || clip.image != nil
        return sets ? .clipboardSet : .clipboardSubscription
    }

    /// A request judged at the reading it arrived at and at the reading now, the off-console view as it is
    /// now, the stricter answer winning (`stricter`): nothing sent while the Mac read locked acts after an
    /// unlock, and a pick sent at a locked screen is refused even if the view applies when it is handled. With
    /// the view off it is `decide` at `restrictive(arrived, now)`.
    static func decide(_ request: Request, arrived: Reading, now: Reading, paired: Bool, offConsoleView view: Bool = false) -> Decision {
        stricter(decide(request, reading: arrived, paired: paired, offConsoleView: view),
                 decide(request, reading: now, paired: paired, offConsoleView: view))
    }

    /// The stricter of two decisions: a refusal, then letting go of what is held, then taking it.
    static func stricter(_ a: Decision, _ b: Decision) -> Decision {
        if case .refuse = a { return a }
        if case .refuse = b { return b }
        return a == .letGo || b == .letGo ? .letGo : .take
    }

    // MARK: What the devices are shown

    /// The window list a device is sent: locked, no windows, no `clipboard` (a device sends no kind 32
    /// then, and offers no Paste), no `files` (it offers no file), no `gamepads` (it sends no controller), no
    /// `nativeTouch` off console (at this Mac's lock screen it stays: a paired device's fingers land there, Noah 2026-12-25), no
    /// `microphone` (a device sends no kind 48, and stops recording), no `camera` (a device sends no kind 46, and its
    /// camera stops), no `appDates` and no `macKeys` (it asks for none), no `desktopDisplays`, `desktopDisplay`, `desktopDisplayNames`, `desktopVirtual` or `desktopReturns` (one
    /// stop, the main display: no kind 47, and nothing of the Mac's screens), `locked` true and, off
    /// console, `offConsole` true; unlocked, `list` as it is, both left out, so the bytes are what they
    /// were before this change.
    /// `offConsoleView`: the off-console view, for a device whose hello said it shows it
    /// (`Hello.offConsoleView`): the windows stay and `offConsoleView` says so; the displays stay out (one
    /// stop: this session's main display). Any other device is sent the list without windows, as before.
    /// `lockSeen` (LockPolicy.lockSeen): false at a locked reading that only means macOS did not answer, or in the settle
    /// after an unlock: no `unlockTyping`, so a device shows no Unlock button over a Mac nothing says is locked.
    static func list(_ list: WindowList, reading r: Reading, offConsoleView view: Bool = false, lockSeen: Bool = true) -> WindowList {
        guard r.locked else { return list }
        var l = list
        l.windows = []
        if r == .screenLocked, !lockSeen { l.unlockTyping = nil }
        l.inputSource = nil
        l.capsLockSwitches = nil
        l.specialKeys = nil
        l.keyLegends = nil
        l.combinations = nil
        l.clipboard = nil
        l.microphone = nil
        l.camera = nil
        l.desktopDisplays = nil
        l.desktopDisplay = nil
        l.desktopDisplayNames = nil
        l.desktopVirtual = nil
        l.desktopReturns = nil
        l.files = nil
        l.sync = nil
        l.gamepads = nil
        if r == .offConsole { l.nativeTouch = nil }
        l.appDates = nil
        l.macKeys = nil
        l.locked = true
        l.offConsole = r == .offConsole ? true : nil
        // One in the Dock would have to come out to be seen, and nothing of a device acts on the Mac then.
        if view, r == .offConsole { l.windows = list.windows.filter { $0.minimized != true }; l.offConsoleView = true }
        return l
    }

    /// The placeholder's size in pixels: the display's own size in points (its shape, so a paired
    /// device's taps land where they would on it), even, at least 64 on a side; 1280×800 without a
    /// display (a test host's).
    static func placeholderSize(display: (width: Int, height: Int)?) -> (width: Int, height: Int) {
        guard let d = display, d.width > 0, d.height > 0 else { return (1280, 800) }
        return (max(64, d.width & ~1), max(64, d.height & ~1))
    }

    // MARK: The stream

    /// What streams, as `reconciles` weighs it.
    enum Streams: Equatable, Sendable { case nothing, placeholder, display, window }

    /// Whether the coordinator acts at `r` although the reading it last acted on is `r` too: its changes
    /// coalesce (a lock and an unlock, or an unlock and a lock, both before it ran), and a select that
    /// finished in between started what `r` does not allow (a window or the display while locked; the
    /// placeholder while unlocked), or a locked list went out meanwhile.
    static func reconciles(_ r: Reading, streams: Streams, lockedListSent: Bool, offConsoleView view: Bool = false) -> Bool {
        // The off-console view: a window or the display fits it; the placeholder does not.
        if view, r == .offConsole { return streams == .placeholder }
        if r.locked {
            switch streams {
            case .window: return true
            case .display: return !allowed(r).display
            case .nothing, .placeholder: return false
            }
        }
        return streams == .placeholder || lockedListSent
    }

    /// An unlock: the sound is asked for only once the picture has been (`StreamCoordinator.afterUnlock`), as everywhere
    /// else. Asked the other way round, a sound start that hangs in macOS holds the picture's behind it (issue #706).
    static func pictureFirst(_ now: Reading, was: Reading?) -> Bool {
        !now.locked && was?.locked == true
    }

    /// What `select` does with the source it was asked for.
    enum Select: Equatable {
        /// What was asked (the Desktop streams the placeholder while locked).
        case proceed
        /// The Desktop instead: a window asked for while locked.
        case desktop
        /// Nothing: the Desktop streams already.
        case stay
    }

    /// The coordinator's: the window to pick again after the unlock.
    struct Restore: Equatable {
        /// The window that streamed when the lock began, or that a select while locked would have
        /// streamed (a restart, a launched app's first window, a switch under way).
        private(set) var comesBack: UInt32?

        init() {}

        /// The lock began with `active` streaming: a window is what comes back.
        mutating func lockBegan(active: StreamSource) {
            if case .window(let id) = active { comesBack = id }
        }

        /// `select` was asked for `source` while `active` streams, at `r`. `pick`: a pick (a device's,
        /// the command line's, a launched app's first window), not a restart. Locked, a window becomes the
        /// Desktop and is what comes back; unlocked, a pick forgets what would have come back.
        /// `offConsoleView`: the off-console view, where windows stream and a pick is a pick, as unlocked.
        mutating func select(_ source: StreamSource, active: StreamSource, pick: Bool, reading r: Reading,
                             offConsoleView view: Bool = false) -> Select {
            guard r.locked, !(view && r == .offConsole) else {
                if pick { comesBack = nil }
                return .proceed
            }
            guard case .window(let id) = source else { return .proceed }
            comesBack = id
            return active == .desktop ? .stay : .desktop
        }

        /// After the unlock, the catalog looked at again: what to stream instead of the placeholder,
        /// once. The remembered window if it is still listed, else the Desktop; nil when the placeholder
        /// no longer streams (something was picked since), no device is connected, or the Mac reads
        /// locked again (then what comes back is kept for the next unlock).
        mutating func afterUnlock(listed: [UInt32], active: StreamSource, placeholder: Bool, devices: Int, reading r: Reading) -> StreamSource? {
            guard !r.locked else { return nil }
            defer { comesBack = nil }
            // The Desktop streaming is the lock's own (a device's pick since would have cleared `comesBack`
            // or changed `active`): the remembered window back if it is still listed; else the display in
            // place of the placeholder, and nothing where the lock screen streamed (the display goes on).
            guard devices > 0, active == .desktop else { return nil }
            if let id = comesBack, listed.contains(id) { return .window(id) }
            return placeholder ? .desktop : nil
        }

        /// The last device left: nothing comes back for the next one.
        mutating func devicesLeft() { comesBack = nil }
    }

    // MARK: The TEST ONLY hooks

    /// SILL_TEST_LOCKED_FILE's contents on a test host: "1" says this session's screen is locked, "2"
    /// that it is off console (white space around either); anything else, or no file, says nothing.
    static func fileReading(_ contents: String?) -> Reading? {
        switch contents?.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "1": return .screenLocked
        case "2": return .offConsole
        default: return nil
        }
    }

    /// The same file holding "3", under SILL_TEST_LOCK_IGNORE_MAC: the session dictionary reads as unanswered, every other
    /// witness unlocked (macOS too busy to say; `onlyUnanswered`).
    static func fileUnanswered(_ contents: String?) -> Bool {
        contents?.trimmingCharacters(in: .whitespacesAndNewlines) == "3"
    }

    /// SILL_TEST_LOCK_NOTIFY: a notify(3) name of the test's own for the screen's lock state, read in
    /// place of `screenStateName` so a test sets it (notify_set_state, notify_post); only a name under
    /// this prefix, never one another process listens to.
    static let testNotifyPrefix = "me.saffer.sill.test."
    static func testNotifyName(_ raw: String?) -> String? {
        guard let raw, raw.hasPrefix(testNotifyPrefix), raw.count > testNotifyPrefix.count, raw.count <= 128 else { return nil }
        return raw
    }

    /// SILL_TEST_LOCK_NOTE: "<s> <name>[; <s> <name>]", each name delivered to SessionLock's handler s
    /// seconds after it starts, as that notification would be (nothing is posted). A name is one of
    /// `noteNames`' or its short form ("screenIsLocked", "sessionDidResignActive"). Nil when any part
    /// does not parse.
    static func testNotes(_ raw: String?) -> [(at: Double, name: String)]? {
        guard let raw else { return nil }
        var out: [(Double, String)] = []
        for part in raw.split(separator: ";") {
            let words = part.split(separator: " ", omittingEmptySubsequences: true)
            guard words.count == 2, let at = Double(words[0]), at >= 0, at.isFinite, let name = noteName(String(words[1])) else { return nil }
            out.append((at, name))
        }
        return out.isEmpty ? nil : out
    }

    /// A notification's full name from its own or its short form.
    static func noteName(_ s: String) -> String? { noteNames[s] != nil ? s : shortNoteNames[s] }
    static let shortNoteNames: [String: String] = [
        "screenIsLocked": "com.apple.screenIsLocked", "screenIsUnlocked": "com.apple.screenIsUnlocked",
        "sessionDidMoveOffConsole": "com.apple.sessionDidMoveOffConsole", "sessionDidMoveOnConsole": "com.apple.sessionDidMoveOnConsole",
        "sessionDidResignActive": "NSWorkspaceSessionDidResignActiveNotification",
        "sessionDidBecomeActive": "NSWorkspaceSessionDidBecomeActiveNotification",
    ]

    // MARK: The lines

    /// Whether a screen lock's reading comes from no witness that says so: the session dictionary, a round trip to macOS's
    /// window server, did not answer within `sessionBound`, and every other witness says unlocked. A window server busy
    /// with a change of the displays does that (issue #380: twice, 1.1 and 1.3 s after Sill removed a display).
    static func onlyUnanswered(_ w: Witnesses) -> Bool { w.session == .unanswered && wantsSessionRead(w) }

    /// Whether the witnesses, as last read, say this session's screen is locked: not merely that macOS did not answer
    /// (`onlyUnanswered`), and not once every one of them says unlocked again (the settle). Only then does the list let a
    /// device offer to unlock this Mac (`list`'s `lockSeen`). It takes nothing back: a lock that is only an unanswered
    /// read withholds and refuses everything any lock does.
    static func lockSeen(_ w: Witnesses) -> Bool { reading(w) == .screenLocked && !onlyUnanswered(w) }

    /// The line for a change of the effective reading; none for the first reading when it is unlocked
    /// (a host that starts on an unlocked Mac says nothing new). `unanswered`: `onlyUnanswered` at that change.
    static func line(_ c: Change, offConsoleView view: Bool = false, unanswered: Bool = false) -> String? {
        if view, c.to == .offConsole { return offConsoleViewLine }
        switch c.to {
        case .unlocked:
            return c.from == nil ? nil : unlockedLine
        case .screenLocked where unanswered:
            return "Locked: macOS did not say within \(sessionBound) s whether this Mac's screen is locked, and Sill counts it as locked until it does; nothing else says it is. Devices see none of it until then, and only a paired device types at it."
        case .screenLocked:
            return "Locked: this Mac's screen is locked; devices see none of it until it is unlocked, and only a paired device types at it."
        case .offConsole:
            return "Locked: another user, or the login window, is on this Mac's screen; devices see none of this session, and nothing they send is posted, until it is back."
        }
    }

    static let unlockedLine = "Unlocked: this Mac's screen is unlocked; devices see its windows again."

    /// Off console with the off-console view: at the change, and when the view starts while off console.
    static let offConsoleViewLine = "Locked: another user, or the login window, is on this Mac's screen; devices see this session's own desktop and windows instead, but nothing they send reaches it until it is back."

    /// At start with the switch on (one line; none with it off, so the output is what it was).
    static let offConsoleViewStartLine = "Off-console view: while another user, or the login window, is on this Mac's screen, devices see this session's own desktop and windows, to look at."

    /// The off-console view started (`view`) or ended while the Mac stayed off console: the switch turned on or
    /// off, or the console's witness came to say, or no longer says, that another session holds it.
    static func viewChangedLine(_ view: Bool) -> String {
        view ? offConsoleViewLine : (line(Change(from: .screenLocked, to: .offConsole)) ?? "")
    }

    /// The displays as a lock or an unlock finds them, the line after it (#298: a Mac with no active display
    /// turns its password away, and one whose display changes may lock again).
    static func displaysLine(online: Int, active: Int, asleep: Int, sills: Int, standIn: Int) -> String {
        "Displays: \(online) online, \(active) active, \(asleep) asleep, \(sills) Sill's, \(standIn) macOS's stand-in."
    }

    /// The menus' note for a fetch or a choice refused while locked.
    static let menuNote = "The Mac is locked."

    /// One kind's refusals of the last minute (RefusalSummary: the first at once).
    static func refusedLine(_ kind: Refusal, count: Int) -> String {
        let n = max(1, count)
        let what: String
        switch kind {
        case .pick: what = n == 1 ? "a window pick" : "\(n) window picks"
        case .launch: what = n == 1 ? "an app launch" : "\(n) app launches"
        case .windowCommand: what = n == 1 ? "a window's button" : "\(n) presses of windows' buttons"
        case .menus: what = n == 1 ? "a menu request" : "\(n) menu requests"
        case .gesture: what = n == 1 ? "a gesture" : "\(n) gestures"
        case .macKey: what = n == 1 ? "a key this Mac does itself" : "\(n) keys this Mac does itself"
        case .clipboard:
            return "Locked: dropped " + (n == 1 ? "a device's clipboard text or image" : "\(n) clipboard texts or images from devices")
                + "; the clipboard waits for this Mac to be unlocked."
        case .input:
            return "Locked: dropped " + (n == 1 ? "an input event" : "\(n) input events")
                + "; only a paired device types at a locked Mac, and no device at one switched to another user."
        case .files:
            return "Locked: refused " + (n == 1 ? "a device's file transfer" : "\(n) file transfers from devices")
                + "; files wait for this Mac to be unlocked."
        case .microphone:
            return "Locked: dropped " + (n == 1 ? "a device's microphone message" : "\(n) microphone messages from devices")
                + "; Sill Microphone waits for this Mac to be unlocked."
        case .camera:
            return "Locked: dropped " + (n == 1 ? "a device's camera message" : "\(n) camera messages from devices")
                + "; Sill Camera waits for this Mac to be unlocked."
        }
        return "Locked: refused \(what); devices see none of this Mac until it is unlocked."
    }

    /// TEST ONLY (SILL_TEST_LOCK_LOG): one reading with its witnesses.
    static func testLogLine(_ w: Witnesses, raw: Reading, gate: Reading, established: Bool, cause: String) -> String {
        func name(_ r: Reading) -> String { r == .unlocked ? "unlocked" : r == .screenLocked ? "screen locked" : "off console" }
        let notes = [w.screenNote.map { _ in "screen locked" }, w.consoleNote.map { _ in "off console" }].compactMap { $0 }
        return "Test lock: \(cause): reads \(name(raw)), gate \(established ? name(gate) : "unknown (off console)")"
            + " (console \(w.console), screen \(w.screen), session \(w.session), notes \(notes.isEmpty ? "none" : notes.joined(separator: " and "))"
            + (w.test.map { ", test hook \(name($0))" } ?? "") + ")"
    }
}

/// The reading the server, the doors and the coordinator go by, set the moment SessionLock's witnesses
/// change it (LockPolicy.Reader) and read on any queue: the network queue drops what `withholds` says
/// from that moment, whatever the main actor is doing. A gate made unestablished reads off console
/// until its first reading (SessionLock's); the server's own default never locks (its harnesses).
///
/// The off-console view (docs/off-console-plan.md) is the gate's too: beside the reading it keeps the Mac's
/// switch (the coordinator's target, `setOffConsoleView`) and the console's own witness (SessionLock's every
/// look, `setConsoleTaken`), so the server sends by the view from the moment either changes.
final class LockGate: @unchecked Sendable {
    private struct State {
        var reading: LockPolicy.Reading
        var established: Bool
        /// Show this account while another user is on the screen (`HostConfig.offConsoleView`).
        var switchOn = false
        /// LockPolicy.consoleTaken, as SessionLock last read it.
        var consoleTaken = false
        /// The reader's `unlocking` as SessionLock last read it (run 9 of PR #400: the darkening's raw unlock).
        var unlocking = false
        /// LockPolicy.lockSeen, as SessionLock last read it.
        var lockSeen = true
        var view: Bool { LockPolicy.offConsoleView(reading: reading, established: established, consoleTaken: consoleTaken, switchOn: switchOn) }
    }
    private let state: OSAllocatedUnfairLock<State>

    init(_ reading: LockPolicy.Reading = .unlocked, established: Bool = true) {
        state = OSAllocatedUnfairLock(initialState: State(reading: reading, established: established))
    }

    var reading: LockPolicy.Reading { state.withLock { $0.reading } }
    /// The console's own witness, as SessionLock last read it (`setConsoleTaken`): another session holds it.
    var consoleTaken: Bool { state.withLock { $0.consoleTaken } }
    var established: Bool { state.withLock { $0.established } }
    var locked: Bool { reading.locked }
    /// The off-console view applies now (LockPolicy.offConsoleView).
    var offConsoleView: Bool { state.withLock { $0.view } }
    /// Every witness says unlocked while the reading is still a locked one (LockPolicy.Reader.unlocking): the darkening's
    /// raw unlock (run 9 of PR #400). Nothing the devices see reads it.
    var unlocking: Bool { state.withLock { $0.unlocking } }
    /// A witness says the screen is locked (LockPolicy.lockSeen): for the list's Unlock alone. What is withheld and refused
    /// goes by `reading`.
    var lockSeen: Bool { state.withLock { $0.lockSeen } }
    /// What the devices may see and do now: the reading, with the off-console view (LockPolicy.allowed).
    var allowed: LockPolicy.Allowed { state.withLock { LockPolicy.allowed($0.reading, offConsoleView: $0.view) } }

    func set(_ reading: LockPolicy.Reading) { state.withLock { $0.reading = reading; $0.established = true } }

    /// The Mac's switch: whether the view applied before and after.
    @discardableResult
    func setOffConsoleView(_ on: Bool) -> (was: Bool, now: Bool) {
        state.withLock { s in let was = s.view; s.switchOn = on; return (was, s.view) }
    }

    /// The reader's raw unlock, as SessionLock just read it: whether it changed.
    @discardableResult
    func setUnlocking(_ on: Bool) -> Bool {
        state.withLock { s in let changed = s.unlocking != on; s.unlocking = on; return changed }
    }

    /// Whether a witness says locked, as SessionLock just read it: whether it changed.
    @discardableResult
    func setLockSeen(_ seen: Bool) -> Bool {
        state.withLock { s in let changed = s.lockSeen != seen; s.lockSeen = seen; return changed }
    }

    /// The console's own witness (LockPolicy.consoleTaken): whether the view applied before and after.
    @discardableResult
    func setConsoleTaken(_ taken: Bool) -> (was: Bool, now: Bool) {
        state.withLock { s in let was = s.view; s.consoleTaken = taken; return (was, s.view) }
    }

    /// The server's rule (LockPolicy.withheld) at the reading and the view now.
    func withholds(_ kind: StreamMessageKind, picture: LockPolicy.Picture? = nil) -> Bool {
        state.withLock { LockPolicy.withheld(kind, picture: picture, reading: $0.reading, offConsoleView: $0.view) }
    }
}
