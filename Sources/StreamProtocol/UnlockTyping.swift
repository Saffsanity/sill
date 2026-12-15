import Foundation

/// Unlocking a locked Mac with a device's Face ID or Touch ID (kind 51; docs/unlock-biometric-plan.md): the
/// device sends the Mac's password, kept in its own Keychain, and the Mac types it into its own lock screen
/// itself, only if at that instant its own fresh reading says this session's screen is locked. The device's
/// view of the lock is the Mac's last window list, which comes 2 s after an unlock (the host's settle), so a
/// device that typed by itself (kind 8) could land the field's clearing, the password and Return in whatever
/// app was in front of a Mac unlocked at the Mac meanwhile. The Mac decides at the moment it types instead.
///
/// Device → host: `UnlockRequest`, only to a host whose window list says `unlockTyping` 1 or more, and only
/// on a session the Mac says is paired. Host → device: `UnlockAnswer`, the same `token`, once per request.
/// Kind 51 travels only inside a session (TLS at both of Sill.app's doors). Neither end ever logs the
/// password. Pure but for Codable; checked with both ends' rules (Tests/checks/unlock-typing).
public enum UnlockTyping {
    /// `WindowList.unlockTyping`: 1, this host types a device's kind 51 at its own lock screen.
    public static let generation = 1

    /// The longest password the host types (characters). macOS takes far longer ones; one this size is a typo.
    public static let maxLength = 256

    /// The least time between two typings for one connection: macOS counts wrong passwords, and a device sends
    /// one try per tap.
    public static let spacing: Double = 2

    /// A password worth typing: not empty, `maxLength` characters at most, no control character (a Return or
    /// a Tab in it would end or leave the field before the end; the Return is sent by itself).
    public static func isValid(_ password: String) -> Bool {
        guard !password.isEmpty, password.count <= maxLength else { return false }
        return !password.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F }
    }

    /// HID usages (keyboard page): A, Backspace (the Delete key), Return, and ⌘'s own key (left GUI).
    public static let aUsage: UInt16 = 4
    public static let deleteUsage: UInt16 = 42
    public static let returnUsage: UInt16 = 40
    public static let commandUsage: UInt16 = 0xE3
    /// ⌘ in `InputEvent.key`'s modifiers (UIKeyModifierFlags.command, CGEventFlags' bit).
    public static let commandFlag: UInt64 = 1 << 20

    /// What the host types, in order: the field cleared first (⌘A as a keyboard sends it, ⌘'s own key around
    /// A, then Delete, so a wrong try's leftovers or a half-typed password never join this one), the password
    /// as text, then Return down and up. Nothing for a password that is not valid.
    public static func events(for password: String) -> [InputEvent] {
        guard isValid(password) else { return [] }
        return [.key(hidUsage: commandUsage, down: true, modifiers: commandFlag),
                .key(hidUsage: aUsage, down: true, modifiers: commandFlag),
                .key(hidUsage: aUsage, down: false, modifiers: commandFlag),
                .key(hidUsage: commandUsage, down: false, modifiers: 0),
                .key(hidUsage: deleteUsage, down: true, modifiers: 0),
                .key(hidUsage: deleteUsage, down: false, modifiers: 0),
                .text(password),
                .key(hidUsage: returnUsage, down: true, modifiers: 0),
                .key(hidUsage: returnUsage, down: false, modifiers: 0)]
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
        /// Within `spacing` of this connection's last typing.
        case tooSoon
    }

    /// The host's decision, at the moment it would type. `screenLockedNow`: its own witnesses read fresh, now
    /// (this user on the console and the screen locked), not the settled reading the devices see; `locked` and
    /// `offConsole`: the settled reading; `unlocking`: every witness says unlocked while the settled reading is
    /// still a locked one. Every one must say locked: an unlock seen by any witness types nothing.
    public static func decide(screenLockedNow: Bool, locked: Bool, offConsole: Bool, unlocking: Bool,
                              paired: Bool, password: String, lastTypedAt: Double?, now: Double) -> Result {
        guard paired else { return .notPaired }
        guard isValid(password) else { return .invalid }
        if offConsole { return .offConsole }
        guard locked, screenLockedNow, !unlocking else { return .unlocked }
        if let last = lastTypedAt, now >= last, now - last < spacing { return .tooSoon }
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
    public init(token: Int, result: UnlockTyping.Result) { self.token = token; self.result = result.rawValue }

    /// The result, or nil for one this build does not know (refused, to a device).
    public var known: UnlockTyping.Result? { UnlockTyping.Result(rawValue: result) }
}
