import Foundation

/// Unlocking a locked Mac with this device's Face ID or Touch ID (docs/unlock-biometric-plan.md): the
/// Mac's password is kept once in this device's Keychain, and a small chip over the stream sends it after the
/// person passes the check, as kind 51 (StreamProtocol's UnlockTyping): the Mac types it at its own lock screen
/// only if its own witnesses say, at that moment, that the screen is locked, and answers what became of it.
/// Only to a Mac that says it does (`WindowList.unlockTyping`): typing it from here as kind 8 could land it,
/// with Return, in the app in front of a Mac unlocked at the Mac meanwhile. Pure, so
/// `Tests/checks/unlock-policy` can check every rule and word.
enum UnlockPolicy {
    /// The longest password kept (characters). macOS takes far longer ones; a field this size is a typo.
    static let maxLength = 256

    /// How long after typing a Mac still locked is asked about again: a wrong password, or a field that
    /// did not take the keys, shows the chip again with "Try again" rather than typing at once.
    static let retryAfter: TimeInterval = 5

    /// How long a request waits for the Mac's answer before the chip says it didn't answer.
    static let answerWait: TimeInterval = 4

    /// What this device has done at the lock screen. Uptime stamps, which a sleep does not skip.
    enum Phase: Equatable {
        case idle
        /// The password sent, its answer awaited.
        case waiting(token: Int, at: TimeInterval)
        /// The Mac typed it.
        case typed(at: TimeInterval)
    }

    enum Offer: Equatable {
        case unlock
        case tryAgain
    }

    /// Whether the chip shows, and with which words. Only this session's own locked screen (the Mac
    /// streams its lock screen; off console nothing typed reaches it), only a session the Mac says is
    /// paired (`sessionPaired`: it takes keys at a locked screen from no other, and a host from before it
    /// says nothing), only a Mac that types the password itself (`hostTypes`: `WindowList.unlockTyping` 1 or
    /// more), only with a password kept for this Mac. Not while an answer is awaited; after a typing, not
    /// again for `retryAfter`.
    static func offer(screenLocked: Bool, sessionPaired: Bool?, hostTypes: Bool, saved: Bool, phase: Phase,
                      now: TimeInterval) -> Offer? {
        guard screenLocked, sessionPaired == true, hostTypes, saved else { return nil }
        switch phase {
        case .idle: return .unlock
        case .waiting: return nil
        case .typed(let at): return now - at >= retryAfter ? .tryAgain : nil
        }
    }

    /// Whether this session's Mac types the password itself (`WindowList.unlockTyping`, UnlockTyping's
    /// generation 1): nil and 0 from a Mac before it, which is sent nothing.
    static func hostTypes(_ unlockTyping: Int?) -> Bool { (unlockTyping ?? 0) >= 1 }

    /// The phase once the Mac answered `token` with `result` (UnlockTyping.Result's raw value): typed, the
    /// chip waits `retryAfter`; anything else, back to idle with its note. An answer to another request (an
    /// older one, or none awaited) changes nothing.
    static func phase(after phase: Phase, answer token: Int, result: String, now: TimeInterval) -> Phase {
        guard case .waiting(let awaited, _) = phase, awaited == token else { return phase }
        return result == "typed" ? .typed(at: now) : .idle
    }

    /// The phase when the wait ends: still waiting after `answerWait`, back to idle (the note: no answer).
    static func phase(timedOut phase: Phase, now: TimeInterval) -> Phase {
        guard case .waiting(_, let at) = phase, now - at >= answerWait else { return phase }
        return .idle
    }

    /// Whether the password may be typed now, asked again once the check has passed (it can take a while,
    /// and the Mac may have unlocked meanwhile: the keys would land in whatever has the focus).
    static func mayType(screenLocked: Bool, sessionPaired: Bool?) -> Bool {
        screenLocked && sessionPaired == true
    }

    /// The phase after the Mac's screen reads unlocked (or off console): a new lock starts afresh (an answer
    /// still awaited then is dropped).
    static func phaseAfterUnlock(_ phase: Phase, screenLocked: Bool) -> Phase {
        screenLocked ? phase : .idle
    }

    /// The passwords to remove: those kept for a Mac this device no longer saves (Forget, a record a
    /// re-pairing or a newer key retired). A password is only ever kept for a saved Mac.
    static func orphans(kept: Set<String>, saved: Set<String>) -> Set<String> {
        kept.subtracting(saved)
    }

    /// A password worth keeping: not empty, `maxLength` characters at most, no control character (a Return
    /// or a Tab typed into it would end or leave the field before the end; the Return is sent by itself).
    static func isValid(_ password: String) -> Bool {
        guard !password.isEmpty, password.count <= maxLength else { return false }
        return !password.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F }
    }

    /// The check this device offers, for the words.
    enum Method: Equatable {
        case faceID, touchID, opticID, passcode

        var name: String {
            switch self {
            case .faceID: return "Face ID"
            case .touchID: return "Touch ID"
            case .opticID: return "Optic ID"
            case .passcode: return "your passcode"
            }
        }
    }

    /// Every word the feature shows.
    enum Copy {
        static func mac(_ name: String) -> String { name.isEmpty ? "the Mac" : name }

        static func rowTitle(mac: String, method: Method) -> String {
            "Unlock \(Copy.mac(mac)) with \(method.name)"
        }
        static let rowOn = "On"
        static let rowOff = "Off"

        static func chipTitle(offer: Offer, method: Method) -> String {
            offer == .tryAgain ? "Still locked" : "Unlock with \(method.name)"
        }
        static func chipSubtitle(offer: Offer, mac: String) -> String {
            offer == .tryAgain ? "Try again?" : "Types \(Copy.mac(mac))’s password."
        }
        static let chipButton = "Unlock"
        static let chipButtonAgain = "Try Again"
        static let dismiss = "Dismiss"

        /// The system prompt's reason line.
        static func reason(mac: String) -> String { "Unlock \(Copy.mac(mac))" }

        static func spoken(offer: Offer, mac: String, method: Method) -> String {
            switch offer {
            case .unlock: return "\(Copy.mac(mac)) is locked. Unlock it with \(method.name)."
            case .tryAgain: return "\(Copy.mac(mac)) is still locked. Try again with \(method.name)."
            }
        }

        static func footnote(mac: String, method: Method, hostTypes: Bool) -> String {
            let m = Copy.mac(mac)
            let text = "Keeps \(m)’s password in this device’s Keychain, protected by \(method.name), and sends it to \(m) when you tap Unlock; \(m) types it only on its own lock screen. Anyone who can pass \(method.name) here can unlock \(m)."
            return hostTypes ? text : text + " " + updateMac(mac: mac)
        }

        static let fieldTitle = "Mac Password"
        static func alertTitle(mac: String) -> String { "\(Copy.mac(mac))’s Password" }
        static let alertMessage = "It is kept in this device’s Keychain and typed on the lock screen after you pass the check."
        static let save = "Save"
        static let cancel = "Cancel"
        static let remove = "Remove"

        static let notValid = "That password can’t be kept: it is empty, too long, or has a line break in it."
        static let couldNotSave = "This device couldn’t keep the password (the Keychain didn’t take it)."
        static let canceled = "Not unlocked."

        /// The note for the Mac's answer (UnlockTyping.Result's raw value): nil when it typed; a value this
        /// build does not know reads as refused.
        static func refusal(_ result: String, mac: String) -> String? {
            let m = Copy.mac(mac)
            switch result {
            case "typed": return nil
            case "unlocked": return "\(m) was already unlocked. Nothing was typed."
            case "offConsole": return "Another user is on \(m)’s screen. Nothing was typed."
            case "notPaired": return "\(m) takes this only from a paired device."
            case "invalid": return notValid
            case "tooSoon": return "Wait a moment, then try again."
            default: return "\(m) didn’t type it."
            }
        }
        static func noAnswer(mac: String) -> String { "\(Copy.mac(mac)) didn’t answer. Try again." }
        static func updateMac(mac: String) -> String { "Update Sill on \(Copy.mac(mac)) to unlock it from here." }
        static let gone = "The kept password is gone. Add it again in Settings."
    }
}
