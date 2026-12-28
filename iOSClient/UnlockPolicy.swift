import Foundation
import CoreGraphics

/// Unlocking a locked Mac with this device's Face ID or Touch ID (docs/unlock-biometric-plan.md; #506 by mrandika,
/// built on by branch unlock-biometric-080): the Mac's password is kept once in this device's Keychain behind biometry
/// alone (`.biometryCurrentSet`: never the passcode; Noah, 2026-12-15, "no passcode fallback allowed"), and a button
/// over the stream sends it after the person taps it and passes the check, as kind 51 (StreamProtocol's
/// UnlockTyping): the Mac types it at its own lock screen only if its own witnesses say, at that moment, that the
/// screen is locked, and answers what became of it. Only to a Mac that says it does (`WindowList.unlockTyping`, left
/// out unless its own switch, Let devices unlock this Mac, is on), only on a session the Mac says is paired, and only
/// to the Mac this device paired with and keeps the password for, by the key its own connection showed (`verified`:
/// MacTrust.proven, the one rule for everything of this device's own). Pure, so `Tests/checks/unlock-policy` can check
/// every rule and word.
enum UnlockPolicy {
    /// The longest password kept (characters). macOS takes far longer ones; a field this size is a typo.
    static let maxLength = 256

    /// How long after a typing a Mac still locked is said to be still locked: the Mac's own settle (2 s) and the link.
    static let retryAfter: TimeInterval = 5

    /// How long a request waits for the Mac's answer before the button says it didn't answer.
    static let answerWait: TimeInterval = 4

    /// With a Mac that says what became of a typing (`hostFollows`): how long the button waits for its word before it
    /// says still locked anyway (the Mac follows a typing 30 s; its word lost), and after it said unlocking while the
    /// lock screen stays.
    static let followWait: TimeInterval = 34

    /// The Keychain's service for the passwords (one item per saved Mac, its Mac ID the account). A new name for the
    /// biometry-only items: those an earlier build of #506 kept under `oldServices` allowed the passcode
    /// (`.userPresence`), and are deleted, never read.
    static let service = "me.saffer.sill.unlock.biometry"
    static let oldServices = ["me.saffer.sill.unlock"]

    /// What this device has done at the lock screen. Uptime stamps, which a sleep does not skip.
    enum Phase: Equatable {
        case idle
        /// The password sent, its answer awaited.
        case waiting(token: Int, at: TimeInterval)
        /// The Mac typed it.
        case typed(at: TimeInterval)
        /// The Mac said, after the typing, that its own witnesses still read locked `retryAfter` later (a Mac whose list
        /// says `unlockTyping` 2: `hostFollows`).
        case macStillLocked
        /// The Mac said its witnesses read unlocked after the typing: the lock screen goes in a moment.
        case macUnlocking(at: TimeInterval)
    }

    /// What the Mac said of a typing (StreamProtocol's UnlockTyping.Follow).
    enum MacSays: Equatable {
        case unlocking, stillLocked
    }

    /// What the button over the stream offers.
    enum Offer: Equatable {
        /// "Unlock with Face ID": a tap, then the check, then the Mac types.
        case unlock
        /// The Mac typed it and is still locked `retryAfter` later: the password may be wrong. Enter it again, or try
        /// once more; nothing is ever tried again by itself.
        case stillLocked
        /// Face ID or Touch ID is locked after too many tries: nothing to tap; the person types at the Mac.
        case lockedOut
    }

    /// An answer that is dear to ask for, asked once and kept until it may have changed (`lookAgain`): the views read
    /// `availability` at every redraw, and each reading made a new LAContext and asked the system, on the main thread.
    struct Kept<Value> {
        private var value: Value?
        init() {}
        mutating func get(_ ask: () -> Value) -> Value {
            if let value { return value }
            let now = ask()
            value = now
            return now
        }
        mutating func lookAgain() { value = nil }
    }

    /// Whether this device can keep a password at all (LocalAuthentication's answer, `UnlockPasswordStore`).
    enum Availability: Equatable {
        case ready(Method)
        /// No Face ID, Touch ID or Optic ID on this device.
        case none
        /// The sensor is there but nothing is set up.
        case notEnrolled(Method)
        /// Too many failed tries: the device's passcode turns it back on, in the system's own place.
        case lockedOut(Method)
        /// No passcode on this device: the Keychain keeps nothing behind biometry then.
        case noPasscode

        var method: Method? {
            switch self {
            case .ready(let m), .notEnrolled(let m), .lockedOut(let m): return m
            case .none, .noPasscode: return nil
            }
        }
    }

    /// What the button shows, if anything. Only this session's own locked screen (the Mac streams its lock screen;
    /// off console nothing typed reaches it), only a session the Mac says is paired (`sessionPaired`; nil from a host
    /// from before it counts as not), only the saved Mac itself by its key (`verified`, MacTrust.proven), only a Mac that types
    /// the password itself (`hostTypes`), only with a password kept. Not while an answer is awaited; after a typing,
    /// nothing until `retryAfter`, then `stillLocked`. A locked-out Face ID says so instead of offering.
    static func offer(screenLocked: Bool, sessionPaired: Bool?, verified: Bool, hostTypes: Bool, saved: Bool,
                      availability: Availability, phase: Phase, now: TimeInterval, follows: Bool = false) -> Offer? {
        guard screenLocked, sessionPaired == true, verified, hostTypes, saved else { return nil }
        switch availability {
        case .ready: break
        case .lockedOut: return .lockedOut
        case .none, .notEnrolled, .noPasscode: return nil
        }
        switch phase {
        case .idle: return .unlock
        case .waiting: return nil
        case .typed(let at):
            // A Mac that follows a typing says when it is still locked; macOS may only be slow to check the password.
            if follows { return now - at >= followWait ? .stillLocked : nil }
            return now - at >= retryAfter ? .stillLocked : nil
        case .macStillLocked: return .stillLocked
        case .macUnlocking(let at): return now - at >= followWait ? .stillLocked : nil
        }
    }

    /// Whether this session's Mac follows a typing with what its own witnesses say (`WindowList.unlockTyping` 2 or more,
    /// UnlockTyping.followsGeneration): then "still locked" is the Mac's word, not this device's clock.
    static func hostFollows(_ unlockTyping: Int?) -> Bool { (unlockTyping ?? 0) >= 2 }

    /// The phase once the Mac said what became of the typing: only after one (an earlier phase, or an answer awaited,
    /// changes nothing).
    static func phase(after phase: Phase, macSays: MacSays, now: TimeInterval) -> Phase {
        guard case .typed = phase else { return phase }
        return macSays == .stillLocked ? .macStillLocked : .macUnlocking(at: now)
    }

    /// The lock screen's clock and date are in the picture's top `clockShare`; its account, password field and their words
    /// from `fieldShare` down (macOS's lock screen, centred, at any size: it scales with the display).
    static let clockShare: CGFloat = 0.34
    static let fieldShare: CGFloat = 0.66

    /// Where the Unlock button's top goes in the stream's pane (`pane`, its top-left the origin), the picture drawn at
    /// `picture` there (PictureFit.rect; `.zero` while unknown), never above `clear` (the pane's top margin, or below the
    /// link's line), `height` the button's own. Above the picture when the letterbox holds it, else in the middle of the
    /// band between the lock screen's clock and its password field (`clockShare`, `fieldShare`), and never past the
    /// pane's foot (the key row is under it). So it covers neither the clock, the field nor the keys in any layout.
    static func buttonTop(pane: CGSize, picture: CGRect, clear: CGFloat, height: CGFloat) -> CGFloat {
        let gap: CGFloat = 8
        guard picture.width > 0, picture.height > 0, height > 0 else { return clear }
        if clear + height + gap <= picture.minY { return clear }
        let lo = picture.minY + picture.height * clockShare, hi = picture.minY + picture.height * fieldShare
        let middle = (lo + hi - height) / 2
        return max(clear, min(middle, pane.height - gap - height))
    }

    /// Whether this session's Mac types the password itself (`WindowList.unlockTyping`, UnlockTyping's generation
    /// 1): nil and 0 from a Mac before it or with its switch off, which is sent nothing.
    static func hostTypes(_ unlockTyping: Int?) -> Bool { (unlockTyping ?? 0) >= 1 }

    /// Whether Settings says to turn the switch on at the Mac: it does not take a password, and is not at its lock screen
    /// (a Mac that reads locked only because macOS did not answer it says nothing of its switch: LockPolicy.lockSeen).
    static func saysTurnOn(unlockTyping: Int?, screenLocked: Bool) -> Bool { !hostTypes(unlockTyping) && !screenLocked }

    /// Whether the password may be sent now, asked again once the check has passed (it can take a while, and the Mac
    /// may have unlocked or the session moved meanwhile).
    static func mayType(screenLocked: Bool, sessionPaired: Bool?, verified: Bool, hostTypes: Bool) -> Bool {
        screenLocked && sessionPaired == true && verified && hostTypes
    }

    /// The phase once the Mac answered `token` with `result` (UnlockTyping.Result's raw value): typed, the button waits
    /// `retryAfter`; anything else, back to idle with its note. An answer to another request (an older one, or none
    /// awaited) changes nothing.
    static func phase(after phase: Phase, answer token: Int, result: String, now: TimeInterval) -> Phase {
        guard case .waiting(let awaited, _) = phase, awaited == token else { return phase }
        return result == "typed" ? .typed(at: now) : .idle
    }

    /// The phase when the wait ends: still waiting after `answerWait`, back to idle (the note: no answer).
    static func phase(timedOut phase: Phase, now: TimeInterval) -> Phase {
        guard case .waiting(_, let at) = phase, now - at >= answerWait else { return phase }
        return .idle
    }

    /// The phase after the Mac's screen reads unlocked (or off console): a new lock starts afresh (an answer still
    /// awaited then is dropped).
    static func phaseAfterUnlock(_ phase: Phase, screenLocked: Bool) -> Phase {
        screenLocked ? phase : .idle
    }

    /// The passwords to remove: those kept for a Mac this device no longer saves (Forget, a record a re-pairing or a
    /// newer key retired). A password is only ever kept for a saved Mac.
    static func orphans(kept: Set<String>, saved: Set<String>) -> Set<String> {
        kept.subtracting(saved)
    }

    /// Whether the faces or fingerprints changed since the password was kept (the biometry's state then and now):
    /// `.biometryCurrentSet` makes the item unreadable then, so it is deleted and asked for again. Unknown either way
    /// (an item from before the state was kept, or a state the system won't give): not changed, and the Keychain's own
    /// answer decides.
    static func biometryChanged(kept: Data?, now: Data?) -> Bool {
        guard let kept, let now, !kept.isEmpty, !now.isEmpty else { return false }
        return kept != now
    }

    /// A password worth keeping: not empty, `maxLength` characters at most, no control character (a Return or a Tab
    /// typed into it would end or leave the field before the end; the Return is sent by itself).
    static func isValid(_ password: String) -> Bool {
        guard !password.isEmpty, password.count <= maxLength else { return false }
        return !password.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F }
    }

    /// The check this device has, for the words. Never the passcode.
    enum Method: Equatable {
        case faceID, touchID, opticID

        var name: String {
            switch self {
            case .faceID: return "Face ID"
            case .touchID: return "Touch ID"
            case .opticID: return "Optic ID"
            }
        }
    }

    /// Every word the feature shows. `device` is "iPhone" or "iPad".
    enum Copy {
        static func mac(_ name: String) -> String { name.isEmpty ? String(localized: "the Mac") : name }
        /// "‹Mac›’s", or "the Mac’s".
        static func macs(_ name: String) -> String { "\(mac(name))’s" }

        // Settings › This iPhone: the switch, one for each Mac, off until a password is kept.
        static func rowTitle(mac: String, method: Method) -> String { String(localized: "Unlock \(Copy.mac(mac)) with \(method.name)") }
        static let changePassword = String(localized: "Change Password…")
        static func footnote(mac: String, method: Method, device: String) -> String {
            String(localized: "Keeps \(macs(mac)) password on this \(device), readable only with \(method.name), never with the passcode. When \(Copy.mac(mac)) is locked, tap Unlock and it types the password on its lock screen. Anyone who can pass \(method.name) on this \(device) can unlock \(Copy.mac(mac)).")
        }
        /// Under the switch when the Mac doesn't take it (an older Sill, or its switch off).
        static func turnOnMac(mac: String) -> String {
            String(localized: "To unlock \(Copy.mac(mac)) from here, turn on Let devices unlock this Mac in Sill’s Settings on \(Copy.mac(mac)), under Devices. Update Sill there if it isn’t listed.")
        }
        /// Why the switch is off and can't be turned on.
        static func unavailable(_ availability: Availability, device: String) -> String? {
            switch availability {
            case .ready: return nil
            case .none: return String(localized: "This \(device) has no Face ID or Touch ID, so it can’t keep a Mac’s password.")
            case .notEnrolled(let m): return String(localized: "Set up \(m.name) in the Settings app to unlock a Mac from this \(device).")
            case .lockedOut(let m): return String(localized: "\(m.name) is locked after too many tries. Unlock this \(device) with its passcode, then try again.")
            case .noPasscode: return String(localized: "Set a passcode on this \(device) to keep a Mac’s password behind Face ID or Touch ID.")
            }
        }

        // The one-time dialog: a masked field, shown when the switch is turned on and by Change Password… only.
        static func alertTitle(mac: String) -> String { String(localized: "\(Copy.mac(mac))’s Password") }
        static func alertMessage(mac: String, method: Method, device: String) -> String {
            String(localized: "Kept on this \(device) only, behind \(method.name), and never shown again. \(Copy.mac(mac)) types it on its lock screen when you tap Unlock.")
        }
        static let fieldTitle = String(localized: "Password")
        static let save = String(localized: "Save")
        static let cancel = String(localized: "Cancel")
        static let notValid = String(localized: "That password can’t be kept: it is empty, too long, or has a line break in it.")
        static let couldNotSave = String(localized: "This device couldn’t keep the password (the Keychain didn’t take it).")

        // The button over the stream.
        static func button(method: Method) -> String { String(localized: "Unlock with \(method.name)") }
        static func stillLockedTitle(mac: String) -> String { String(localized: "\(Copy.mac(mac)) is still locked") }
        static let stillLockedNote = String(localized: "The password may be wrong.")
        static let enterAgain = String(localized: "Enter Password")
        static let tryAgain = String(localized: "Try Again")
        static func lockedOut(mac: String, method: Method) -> String {
            String(localized: "\(method.name) is locked. Type the password on \(macs(mac)) screen.")
        }
        /// The system sheet's reason line.
        static func reason(mac: String) -> String { String(localized: "Unlock \(Copy.mac(mac))") }
        static func spoken(offer: Offer, mac: String, method: Method) -> String {
            switch offer {
            case .unlock: return String(localized: "\(Copy.mac(mac)) is locked. Unlock it with \(method.name).")
            case .stillLocked: return String(localized: "\(Copy.mac(mac)) is still locked. The password may be wrong.")
            case .lockedOut: return lockedOut(mac: mac, method: method)
            }
        }

        /// The note for the Mac's answer (UnlockTyping.Result's raw value): nil when it typed; a value this build does
        /// not know reads as refused.
        static func refusal(_ result: String, mac: String) -> String? {
            let m = Copy.mac(mac)
            switch result {
            case "typed": return nil
            case "unlocked": return String(localized: "\(m) was already unlocked. Nothing was typed.")
            case "offConsole": return String(localized: "Another user is on \(macs(mac)) screen. Nothing was typed.")
            case "notPaired": return String(localized: "\(m) takes this only from a paired device.")
            case "invalid": return notValid
            case "tooSoon": return String(localized: "Wait a moment, then try again.")
            case "off": return String(localized: "Let devices unlock this Mac is off on \(m). Nothing was typed.")
            case "untypable": return String(localized: "\(macs(mac)) keyboard has no key for a character of this password. Nothing was typed; type it on the Mac.")
            case "capsLock": return String(localized: "Caps Lock is on at \(m). Nothing was typed.")
            default: return String(localized: "\(m) didn’t type it.")
            }
        }
        static func noAnswer(mac: String) -> String { String(localized: "\(Copy.mac(mac)) didn’t answer. Try again.") }
        static func changed(method: Method) -> String {
            String(localized: "\(method.name) changed on this device, so the kept password was deleted. Add it again in Settings.")
        }
        static let gone = String(localized: "The kept password is gone. Add it again in Settings.")
        static let couldNotRead = String(localized: "This device couldn’t read the kept password. Add it again in Settings.")
    }
}
