import Foundation

/// Unlocking a locked Mac with a device's Face ID or Touch ID (kind 51; docs/unlock-biometric-plan.md): the
/// device sends the Mac's password, kept in its own Keychain, and the Mac types it into its own lock screen
/// itself, only if at that instant its own fresh reading says this session's screen is locked. The device's
/// view of the lock is the Mac's last window list, which comes 2 s after an unlock (the host's settle), so a
/// device that typed by itself (kind 8) could land the field's clearing, the password and Return in whatever
/// app was in front of a Mac unlocked at the Mac meanwhile. The Mac decides at the moment it types instead.
///
/// Device → host: `UnlockRequest`, only to a host whose window list says `unlockTyping` 1 or more (a host whose own
/// switch, Let devices unlock this Mac, is off leaves it out), only on a session the Mac says is paired, and only over
/// TLS pinned to the saved Mac's key (UnlockPolicy.mayType). Host → device: `UnlockAnswer`, the same `token`, once per
/// request. The Mac types it as real keys of its own layout (UnlockKeys), never as text, so capitals and symbols
/// arrive as the person typed them (#257). Neither end ever logs the password. Pure but for Codable; checked with
/// both ends' rules (Tests/checks/unlock-typing).
public enum UnlockTyping {
    /// `WindowList.unlockTyping`: 1, this host types a device's kind 51 at its own lock screen; 2, it also follows each
    /// typing with what its own fresh witnesses then say (`UnlockAnswer.follow`), so a device says "still locked" only
    /// when the Mac knows it is. A device of 1 reads 2 as 1 or more and keeps its own timer.
    public static let generation = 2
    /// The least `unlockTyping` whose host sends the follow.
    public static let followsGeneration = 2

    /// How long after a typing the Mac's own witnesses must still say locked, with nothing unlocking, before it says
    /// still locked: its settle (2 s) and macOS's own check of the password.
    public static let stillLockedAfter: Double = 5
    /// How long the Mac follows a typing at all, and how often it looks meanwhile.
    public static let followFor: Double = 30
    public static let followEvery: Double = 0.25

    /// What the Mac says of a typing `elapsed` seconds ago (`UnlockAnswer.follow`), from what it knows at that moment:
    /// `unlocking` as soon as any of its witnesses says unlocked (`screenLockedNow` false, `unlocking`, the settled
    /// reading no longer locked); `stillLocked` only once `stillLockedAfter` has passed with every witness still saying
    /// locked; nil, nothing yet (macOS may be checking the password). Past `followFor`, nil: it says no more.
    public static func follow(elapsed: Double, screenLockedNow: Bool, locked: Bool, unlocking: Bool) -> Follow? {
        guard elapsed >= 0, elapsed < followFor else { return nil }
        if unlocking || !screenLockedNow || !locked { return .unlocking }
        return elapsed >= stillLockedAfter ? .stillLocked : nil
    }

    /// `UnlockAnswer.follow`: what became of a typing, as the Mac's own witnesses say it.
    public enum Follow: String, Codable, Equatable, Sendable {
        /// The Mac's witnesses say unlocked: the lock screen goes in a moment (the settle).
        case unlocking
        /// Still locked `stillLockedAfter` after the typing, nothing unlocking: the password may be wrong.
        case stillLocked
    }

    /// The longest password the host types (characters). macOS takes far longer ones; one this size is a typo.
    public static let maxLength = 256

    /// The least time between two typings for one device (by its key, so a reconnect does not reset it): macOS
    /// counts wrong passwords, and a device sends one try per tap.
    public static let spacing: Double = 2

    /// The most a request's payload may be, in bytes: `maxLength` characters with room to spare. A longer one is no
    /// password, and nothing is worked out for it, not even an answer.
    public static let maxPayload = 8192

    /// What becomes of a request by the Mac's switch, the pairing and the password alone (`decide`'s first answers), nil when
    /// the rest must be asked. The host asks this first, so a request that can never be typed costs it no look at its keyboard
    /// or its lock screen, whoever sends it and however often.
    public static func refusedFirst(allowed: Bool, paired: Bool, password: String) -> Result? {
        guard allowed else { return .off }
        guard paired else { return .notPaired }
        guard isValid(password) else { return .invalid }
        return nil
    }

    /// How often a refusal for one reason is said in the log for one device's connection: once in this many seconds, so a
    /// device that asks without end fills no log. Every request is answered all the same.
    public static let refusalLineSpacing: Double = 10
    public static func saysRefusal(lastSaidAt: Double?, now: Double) -> Bool {
        lastSaidAt.map { now < $0 || now - $0 >= refusalLineSpacing } ?? true
    }

    /// A password worth typing: not empty, `maxLength` characters at most, no control character (a Return or
    /// a Tab in it would end or leave the field before the end; the Return is sent by itself).
    public static func isValid(_ password: String) -> Bool {
        guard !password.isEmpty, password.count <= maxLength else { return false }
        return !password.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F }
    }

    /// The Mac's words: its switch in Settings › Devices, beside Lock this Mac when the last device leaves, and its
    /// footnote either way.
    public enum Words {
        public static let toggle = String(localized: "Let devices unlock this Mac")
        public static let footnoteOff = String(localized: "A paired iPhone or iPad that keeps this Mac’s password can type it on the lock screen after Face ID or Touch ID, once this is on.")
        public static let footnoteOn = String(localized: "A paired iPhone or iPad that keeps this Mac’s password types it on the lock screen after Face ID or Touch ID. The password stays on that device; this Mac never keeps it.")
    }

    /// What became of a request (`UnlockAnswer.result`). A device reads a value it does not know as refused.
    public enum Result: String, Codable, Equatable, Sendable, CaseIterable {
        /// Typed at this session's own lock screen.
        case typed
        /// This Mac's screen is not locked now (or is unlocking): nothing typed. The race this kind closes.
        case unlocked
        /// Another user, the login window or nobody is on this Mac's console: nothing typed reaches it there.
        case offConsole
        /// The session is not paired: a locked Mac takes keys from no other.
        case notPaired
        /// The password is empty, too long, or has a control character in it.
        case invalid
        /// Within `spacing` of this device's last typing.
        case tooSoon
        /// The Mac's own switch, Let devices unlock this Mac (Settings › Devices), is off: nothing typed. A host whose
        /// switch is off leaves `unlockTyping` out of its lists too, so a device only meets this in a race with the switch.
        case off
        /// A character of the password is typed by no key of the Mac's keyboard layout (with Shift, Option or both at
        /// most): nothing typed, rather than a wrong try that macOS counts. Known only to the Mac, which has the layout.
        case untypable
        /// Caps Lock is on at the Mac: its lock screen would type every letter capital, so nothing is typed.
        case capsLock
    }

    /// The host's decision, at the moment it would type. `allowed`: the Mac's switch, Let devices unlock this Mac;
    /// `screenLockedNow`: its own witnesses read fresh, now (this user on the console and the screen locked), not the
    /// settled reading the devices see; `locked` and `offConsole`: the settled reading; `unlocking`: every witness says
    /// unlocked while the settled reading is still a locked one. Every one must say locked: an unlock seen by any
    /// witness types nothing. `typable`: every character has a key on the Mac's layout (UnlockKeys); `capsLock`: Caps
    /// Lock is on at the Mac. A refusal types nothing at all, so a wrong try is never half typed.
    public static func decide(allowed: Bool, screenLockedNow: Bool, locked: Bool, offConsole: Bool, unlocking: Bool,
                              paired: Bool, password: String, lastTypedAt: Double?, now: Double,
                              typable: Bool, capsLock: Bool) -> Result {
        if let first = refusedFirst(allowed: allowed, paired: paired, password: password) { return first }
        if offConsole { return .offConsole }
        guard locked, screenLockedNow, !unlocking else { return .unlocked }
        if let last = lastTypedAt, now >= last, now - last < spacing { return .tooSoon }
        guard typable else { return .untypable }
        guard !capsLock else { return .capsLock }
        return .typed
    }
}

/// Kind 51, device → host: type `password` at the Mac's lock screen. `token` comes back in the answer.
public struct UnlockRequest: Codable, Equatable, Sendable {
    public var password: String
    public var token: Int
    public init(password: String, token: Int) { self.password = password; self.token = token }
}

/// Kind 51, host → device: what became of the request with `token` (an `UnlockTyping.Result`'s raw value).
public struct UnlockAnswer: Codable, Equatable, Sendable {
    public var token: Int
    public var result: String
    /// A second answer to a typed request, from a host whose list says `unlockTyping` 2 or more: `result` "typed" again,
    /// and what the Mac's own witnesses said after it (UnlockTyping.Follow's raw value). A device before it reads it
    /// as the same answer again, which changes nothing.
    public var follow: String?
    public init(token: Int, result: UnlockTyping.Result, follow: UnlockTyping.Follow? = nil) {
        self.token = token; self.result = result.rawValue; self.follow = follow?.rawValue
    }

    /// The follow, or nil for none or one this build does not know.
    public var knownFollow: UnlockTyping.Follow? { follow.flatMap(UnlockTyping.Follow.init(rawValue:)) }

    /// The result, or nil for one this build does not know (refused, to a device).
    public var known: UnlockTyping.Result? { UnlockTyping.Result(rawValue: result) }
}
