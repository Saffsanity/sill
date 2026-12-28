// UnlockPolicy (iOSClient/UnlockPolicy.swift) on its own (docs/unlock-biometric-plan.md):
//   - The offer: only this session's own locked screen, only a session the Mac says is paired (nil from a host from
//     before it counts as not), only the saved Mac itself by its key (`verified`), only a Mac that types the password
//     itself (`hostTypes`: kind 51 with its switch on), only with a password kept, only with Face ID or Touch ID
//     ready (locked out: it says so); none while an answer is awaited; after a typing, nothing for `retryAfter`, then
//     "still locked"; every combination against an oracle.
//   - verified is not this file's: MacTrust.proven, the one rule for everything of this device's own (mac-trust).
//   - The Mac's answer: its own token only, typed waits, any other result back to idle with its note; no answer in
//     `answerWait`, back to idle.
//   - mayType: asked again after the check: locked, paired, verified and a Mac that types it.
//   - biometryChanged: a face or finger added or removed since the password was kept; unknown is not a change.
//   - The Keychain's service: a new name, the old one's items deleted (they allowed the passcode).
//   - What may be kept, which kept passwords go, and every word: never the passcode.
//   swiftc -O iOSClient/UnlockPolicy.swift Tests/checks/unlock-policy/main.swift -o .build/checks/unlock-policy/check && .build/checks/unlock-policy/check
import Foundation

typealias U = UnlockPolicy
var checks = 0
var failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}

// Constants.
check(U.maxLength == 256, "max length")
check(U.retryAfter == 5, "retry after 5 s")
check(U.answerWait == 4, "an answer awaited 4 s")

// The offer, over every combination against an oracle.
let phases: [U.Phase] = [.idle, .waiting(token: 3, at: 100), .typed(at: 100), .macStillLocked, .macUnlocking(at: 100)]
let nows: [TimeInterval] = [100, 102, 104.999, 105, 105.001, 133.999, 134, 500]
let availabilities: [U.Availability] = [.ready(.faceID), .ready(.touchID), .none, .notEnrolled(.faceID), .lockedOut(.touchID), .noPasscode]
var offers = 0
for locked in [false, true] { for paired in [nil, false, true] as [Bool?] { for verified in [false, true] { for hostTypes in [false, true] {
    for saved in [false, true] { for availability in availabilities { for phase in phases { for now in nows { for follows in [false, true] {
        offers += 1
        let got = U.offer(screenLocked: locked, sessionPaired: paired, verified: verified, hostTypes: hostTypes, saved: saved,
                          availability: availability, phase: phase, now: now, follows: follows)
        var want: U.Offer?
        if locked, paired == true, verified, hostTypes, saved {
            switch availability {
            case .ready:
                switch phase {
                case .idle: want = .unlock
                case .waiting: want = nil
                case .typed(let at): want = now - at >= (follows ? 34 : 5) ? .stillLocked : nil
                case .macStillLocked: want = .stillLocked
                case .macUnlocking(let at): want = now - at >= 34 ? .stillLocked : nil
                }
            case .lockedOut: want = .lockedOut
            default: want = nil
            }
        }
        check(got == want, "offer locked \(locked) paired \(String(describing: paired)) verified \(verified) host \(hostTypes) saved \(saved) \(availability) \(phase) now \(now) follows \(follows): \(String(describing: got)) wanted \(String(describing: want))")
        let ready: Bool = { if case .ready = availability { return true }; return false }()
        if got == .unlock { check(locked && paired == true && verified && hostTypes && saved && ready, "offered with something not saying so") }
    }}}}}
}}}}
check(offers == 2 * 3 * 2 * 2 * 2 * availabilities.count * phases.count * nows.count * 2, "every combination")
func o(_ phase: U.Phase = .idle, now: TimeInterval = 0, paired: Bool? = true, verified: Bool = true, host: Bool = true,
       availability: U.Availability = .ready(.faceID)) -> U.Offer? {
    U.offer(screenLocked: true, sessionPaired: paired, verified: verified, hostTypes: host, saved: true, availability: availability, phase: phase, now: now)
}
// A Mac that follows a typing (unlockTyping 2): "still locked" is its word, never this device's clock.
func of(_ phase: U.Phase, now: TimeInterval) -> U.Offer? {
    U.offer(screenLocked: true, sessionPaired: true, verified: true, hostTypes: true, saved: true, availability: .ready(.faceID),
            phase: phase, now: now, follows: true)
}
check(of(.typed(at: 100), now: 105) == nil && of(.typed(at: 100), now: 133.9) == nil, "with a Mac that follows: nothing at 5 s, macOS may be slow")
check(of(.typed(at: 100), now: 134) == .stillLocked, "…its word lost: still locked after 34 s anyway")
check(of(.macStillLocked, now: 101) == .stillLocked && o(.macStillLocked, now: 101) == .stillLocked, "the Mac said still locked: said at once")
check(of(.macUnlocking(at: 100), now: 133.9) == nil && of(.macUnlocking(at: 100), now: 134) == .stillLocked,
      "the Mac said unlocking: nothing while the lock screen goes; still there 34 s later, still locked")
check(U.followWait == 34, "the follow waited 34 s (the Mac follows 30, an answer 4)")
check(U.hostFollows(2) && U.hostFollows(3) && !U.hostFollows(1) && !U.hostFollows(nil), "a Mac of 2 or later follows; 1 and none do not")
check(U.phase(after: .typed(at: 100), macSays: .stillLocked, now: 106) == .macStillLocked, "the Mac's still locked")
check(U.phase(after: .typed(at: 100), macSays: .unlocking, now: 103) == .macUnlocking(at: 103), "the Mac's unlocking")
for other in [U.Phase.idle, .waiting(token: 1, at: 1), .macStillLocked, .macUnlocking(at: 1)] {
    check(U.phase(after: other, macSays: .stillLocked, now: 9) == other, "a follow with no typing before it changes nothing: \(other)")
}
check(U.phaseAfterUnlock(.macStillLocked, screenLocked: false) == .idle && U.phaseAfterUnlock(.macUnlocking(at: 1), screenLocked: false) == .idle,
      "unlocked forgets what the Mac said")
// The button's place: neither the lock screen's clock, its password field nor the key row.
func band(_ top: CGFloat, _ height: CGFloat, _ picture: CGRect) -> Bool {
    top >= picture.minY + picture.height * U.clockShare - 0.5 && top + height <= picture.minY + picture.height * U.fieldShare + 0.5
}
let ipad = CGRect(x: 0, y: 0, width: 1000, height: 625), ipadPane = CGSize(width: 1000, height: 625)
for clear in [16.0, 76, 96] as [CGFloat] { for height in [62.0, 120] as [CGFloat] {
    let top = U.buttonTop(pane: ipadPane, picture: ipad, clear: clear, height: height)
    check(band(top, height, ipad) && top >= clear, "an iPad's picture filling the pane: between the clock and the field (\(clear), \(height)): \(top)")
}}
let phonePicture = CGRect(x: 0, y: 93, width: 374, height: 234), phonePane = CGSize(width: 374, height: 420)
check(U.buttonTop(pane: phonePane, picture: phonePicture, clear: 16, height: 62) == 16, "room above the picture: there, over nothing")
let phoneTop = U.buttonTop(pane: phonePane, picture: phonePicture, clear: 76, height: 62)
check(band(phoneTop, 62, phonePicture), "no room above it under the line: between the clock and the field: \(phoneTop)")
let tall = U.buttonTop(pane: phonePane, picture: phonePicture, clear: 76, height: 120)
check(abs((tall + 60) - (phonePicture.minY + phonePicture.height / 2)) < 0.5 && tall >= 76, "a taller card than the band: centred on it, under the line: \(tall)")
check(U.buttonTop(pane: CGSize(width: 300, height: 200), picture: CGRect(x: 0, y: 0, width: 300, height: 190), clear: 96, height: 150) == 96,
      "never above the line, even short of room")
check(U.buttonTop(pane: CGSize(width: 300, height: 200), picture: CGRect(x: 0, y: 100, width: 300, height: 100), clear: 16, height: 100) == 92,
      "never past the pane's foot")
check(U.buttonTop(pane: phonePane, picture: .zero, clear: 76, height: 62) == 76, "no picture yet: under the line")
check(U.clockShare <= 0.35 && U.clockShare >= 0.3 && U.fieldShare >= 0.62 && U.fieldShare <= 0.7, "the lock screen's bands")
check(o(.typed(at: 100), now: 104.9) == nil, "nothing within 5 s of a typing")
check(o(.typed(at: 100), now: 105) == .stillLocked, "still locked at exactly 5 s")
check(o(paired: nil) == nil, "a host from before says nothing: no button")
check(o(host: false) == nil, "a Mac that doesn't type it itself (no kind 51, or its switch off): no button, never typed from here")
check(o(verified: false) == nil, "a session not verified to be the saved Mac by its key: no button, the password never sent")
check(o(availability: .noPasscode) == nil && o(availability: .none) == nil && o(availability: .notEnrolled(.faceID)) == nil,
      "no Face ID or Touch ID ready: no button")
check(o(availability: .lockedOut(.faceID)) == .lockedOut && o(.waiting(token: 1, at: 0), availability: .lockedOut(.faceID)) == .lockedOut,
      "locked out: it says so, whatever the phase")

// Whether the Mac types it itself.
check(!U.hostTypes(nil) && !U.hostTypes(0) && !U.hostTypes(-1), "nil, 0 and nonsense: no")
check(U.hostTypes(1) && U.hostTypes(2), "1 and any later generation: yes")
for generation in [nil, 0, 1, 2] as [Int?] { for locked in [false, true] {
    check(U.saysTurnOn(unlockTyping: generation, screenLocked: locked) == ((generation ?? 0) < 1 && !locked),
          "Settings asks for the Mac's switch: \(String(describing: generation)) locked \(locked)")
} }

// The Mac's answer.
let w: U.Phase = .waiting(token: 3, at: 100)
check(U.phase(after: w, answer: 3, result: "typed", now: 101) == .typed(at: 101), "typed: the wait before Try again starts")
for refused in ["unlocked", "offConsole", "notPaired", "invalid", "tooSoon", "someday", ""] {
    check(U.phase(after: w, answer: 3, result: refused, now: 101) == .idle, "\(refused): back to idle")
}
check(U.phase(after: w, answer: 2, result: "typed", now: 101) == w, "another request's answer changes nothing")
check(U.phase(after: .idle, answer: 3, result: "typed", now: 101) == .idle, "an answer with none awaited changes nothing")
check(U.phase(after: .typed(at: 50), answer: 3, result: "unlocked", now: 101) == .typed(at: 50), "a late answer after a typing changes nothing")
check(U.phase(timedOut: w, now: 103.9) == w, "still waiting within 4 s")
check(U.phase(timedOut: w, now: 104) == .idle, "no answer in 4 s: idle")
check(U.phase(timedOut: .typed(at: 1), now: 500) == .typed(at: 1), "a timeout after the answer changes nothing")
check(U.phaseAfterUnlock(w, screenLocked: false) == .idle, "an unlock drops an answer awaited")

// mayType.
for locked in [false, true] { for paired in [nil, false, true] as [Bool?] { for verified in [false, true] { for host in [false, true] {
    check(U.mayType(screenLocked: locked, sessionPaired: paired, verified: verified, hostTypes: host) == (locked && paired == true && verified && host),
          "mayType \(locked) \(String(describing: paired)) \(verified) \(host)")
}}}}

// biometryChanged: unknown either way is not a change.
let s1 = Data([1, 2, 3]), s2 = Data([1, 2, 4])
check(U.biometryChanged(kept: s1, now: s2) && U.biometryChanged(kept: s2, now: s1), "another set of faces or fingers: changed")
check(!U.biometryChanged(kept: s1, now: s1), "the same: not changed")
check(!U.biometryChanged(kept: nil, now: s1) && !U.biometryChanged(kept: s1, now: nil) && !U.biometryChanged(kept: nil, now: nil),
      "unknown: not changed (the Keychain's own answer decides)")
check(!U.biometryChanged(kept: Data(), now: s1) && !U.biometryChanged(kept: s1, now: Data()), "an empty state is unknown")

// The Keychain's service: a new one; the old one's items are deleted, never read.
check(U.service == "me.saffer.sill.unlock.biometry", "the service")
check(U.oldServices == ["me.saffer.sill.unlock"] && !U.oldServices.contains(U.service), "the passcode-allowing items' service, never this one")

// The phase after the screen's reading.
check(U.phaseAfterUnlock(.typed(at: 5), screenLocked: false) == .idle, "unlocked forgets the typing")
check(U.phaseAfterUnlock(.typed(at: 5), screenLocked: true) == .typed(at: 5), "locked keeps it")
check(U.phaseAfterUnlock(.idle, screenLocked: true) == .idle, "idle stays idle")

// What may be kept.
check(!U.isValid(""), "empty")
check(U.isValid("a"), "one character")
check(U.isValid(String(repeating: "x", count: 256)), "256 characters")
check(!U.isValid(String(repeating: "x", count: 257)), "257 characters")
check(U.isValid(String(repeating: "é", count: 256)), "256 two-byte characters (counted as characters)")
check(U.isValid(String(repeating: "👩‍👩‍👧", count: 256)), "256 emoji clusters")
check(!U.isValid(String(repeating: "👩‍👩‍👧", count: 257)), "257 emoji clusters")
check(U.isValid("pass word"), "a space")
check(U.isValid("päss wörd ✓ 密码"), "unicode")
check(!U.isValid("abc\n"), "newline")
check(!U.isValid("abc\r"), "carriage return")
check(!U.isValid("a\tb"), "tab")
check(!U.isValid("a\u{7F}b"), "delete")
check(!U.isValid("\u{0}"), "nul")
check(U.isValid("\u{20}x"), "0x20 is allowed")

// The methods and the words: never the passcode.
check(U.Method.faceID.name == "Face ID" && U.Method.touchID.name == "Touch ID" && U.Method.opticID.name == "Optic ID", "the methods")
check(U.Availability.ready(.touchID).method == .touchID && U.Availability.lockedOut(.faceID).method == .faceID
      && U.Availability.none.method == nil && U.Availability.noPasscode.method == nil, "each availability's method")
check(U.Copy.mac("") == "the Mac" && U.Copy.mac("Studio") == "Studio", "the Mac's name")
check(U.Copy.refusal("offConsole", mac: "") == "Another user is on the Mac’s screen. Nothing was typed."
      && U.Copy.refusal("untypable", mac: "Studio") == "Studio’s keyboard has no key for a character of this password. Nothing was typed; type it on the Mac."
      && U.Copy.lockedOut(mac: "Studio", method: .touchID) == "Touch ID is locked. Type the password on Studio’s screen.", "what is the Mac's, in a whole sentence")
check(U.Copy.rowTitle(mac: "Studio", method: .faceID) == "Unlock Studio with Face ID", "the switch's title")
check(U.Copy.changePassword == "Change Password…", "Change Password…")
let foot = U.Copy.footnote(mac: "Studio", method: .faceID, device: "iPhone")
check(foot == "Keeps Studio’s password on this iPhone, readable only with Face ID, never with the passcode. When Studio is locked, tap Unlock and it types the password on its lock screen. Anyone who can pass Face ID on this iPhone can unlock Studio.",
      "the footnote names where, what reads it and the risk: \(foot)")
check(U.Copy.turnOnMac(mac: "Studio").contains("Let devices unlock this Mac"), "the Mac's switch named by its own words")
check(U.Copy.unavailable(.ready(.faceID), device: "iPad") == nil, "ready: no reason")
let reasons = [U.Availability.none, .notEnrolled(.faceID), .lockedOut(.faceID), .noPasscode].compactMap { U.Copy.unavailable($0, device: "iPad") }
check(reasons.count == 4 && Set(reasons).count == 4, "each reason its own words")
check(U.Copy.unavailable(.none, device: "iPad") == "This iPad has no Face ID or Touch ID, so it can’t keep a Mac’s password.", "no biometry")
check(U.Copy.unavailable(.notEnrolled(.touchID), device: "iPad") == "Set up Touch ID in the Settings app to unlock a Mac from this iPad.", "not set up")
check(U.Copy.alertTitle(mac: "Studio") == "Studio’s Password", "the dialog's title")
check(U.Copy.alertMessage(mac: "Studio", method: .faceID, device: "iPhone") == "Kept on this iPhone only, behind Face ID, and never shown again. Studio types it on its lock screen when you tap Unlock.",
      "the dialog's words")
check(U.Copy.button(method: .touchID) == "Unlock with Touch ID", "the button")
check(U.Copy.stillLockedTitle(mac: "Studio") == "Studio is still locked" && U.Copy.stillLockedNote == "The password may be wrong.", "still locked")
check(U.Copy.enterAgain == "Enter Password" && U.Copy.tryAgain == "Try Again", "still locked's two buttons")
check(U.Copy.lockedOut(mac: "Studio", method: .faceID) == "Face ID is locked. Type the password on Studio’s screen.", "locked out: by hand")
check(U.Copy.reason(mac: "Studio") == "Unlock Studio", "the system sheet's reason")
check(U.Copy.spoken(offer: .unlock, mac: "Studio", method: .faceID) == "Studio is locked. Unlock it with Face ID.", "spoken")
check(U.Copy.spoken(offer: .stillLocked, mac: "", method: .faceID) == "the Mac is still locked. The password may be wrong.", "spoken, still locked")
check(U.Copy.changed(method: .faceID) == "Face ID changed on this device, so the kept password was deleted. Add it again in Settings.", "changed")
// The answers' notes.
check(U.Copy.refusal("typed", mac: "Studio") == nil, "typed: no note")
let results = ["unlocked", "offConsole", "notPaired", "invalid", "tooSoon", "off", "untypable", "capsLock"]
let notes = results.map { U.Copy.refusal($0, mac: "Studio") }
check(notes.allSatisfy { $0 != nil } && Set(notes.compactMap { $0 }).count == notes.count, "each refusal its own note")
check(U.Copy.refusal("unlocked", mac: "Studio") == "Studio was already unlocked. Nothing was typed.", "the race's note")
check(U.Copy.refusal("untypable", mac: "Studio") == "Studio’s keyboard has no key for a character of this password. Nothing was typed; type it on the Mac.", "untypable")
check(U.Copy.refusal("capsLock", mac: "Studio") == "Caps Lock is on at Studio. Nothing was typed.", "Caps Lock")
check(U.Copy.refusal("off", mac: "Studio") == "Let devices unlock this Mac is off on Studio. Nothing was typed.", "the switch off")
check(U.Copy.refusal("someday", mac: "") == "the Mac didn’t type it.", "an answer this build does not know: refused")
check(U.Copy.refusal("invalid", mac: "Studio") == U.Copy.notValid, "invalid: the password's note")
check(U.Copy.noAnswer(mac: "Studio") == "Studio didn’t answer. Try again.", "no answer")
// Never the passcode, never a straight apostrophe, in any word.
var words = [foot, U.Copy.turnOnMac(mac: "M"), U.Copy.alertMessage(mac: "M", method: .touchID, device: "iPad"), U.Copy.button(method: .faceID),
             U.Copy.stillLockedTitle(mac: "M"), U.Copy.stillLockedNote, U.Copy.lockedOut(mac: "M", method: .faceID), U.Copy.changed(method: .touchID),
             U.Copy.gone, U.Copy.couldNotRead, U.Copy.notValid, U.Copy.couldNotSave, U.Copy.noAnswer(mac: "M")] + reasons + notes.compactMap { $0 }
words += [U.Copy.rowTitle(mac: "M", method: .opticID), U.Copy.spoken(offer: .lockedOut, mac: "M", method: .faceID)]
for w in words { check(!w.contains("'"), "a straight apostrophe: \(w)") }
for w in words where w != foot && !reasons.contains(w) { check(!w.lowercased().contains("passcode"), "the passcode offered: \(w)") }

// Which kept passwords go when the saved Macs change (Forget, a retired record): only those of Macs no longer saved.
check(U.orphans(kept: ["A", "B", "C"], saved: ["A", "C", "D"]) == ["B"], "a Forgotten Mac's password goes, the others stay")
check(U.orphans(kept: ["A"], saved: ["A"]).isEmpty, "a saved Mac's password stays")
check(U.orphans(kept: [], saved: ["A"]).isEmpty, "nothing kept, nothing to remove")
check(U.orphans(kept: ["A", "B"], saved: []) == ["A", "B"], "no Mac saved: every password goes")
for _ in 0..<2_000 {
    let ids = (0..<8).map { "M\($0)" }
    let kept = Set(ids.filter { _ in Bool.random() }), saved = Set(ids.filter { _ in Bool.random() })
    let gone = U.orphans(kept: kept, saved: saved)
    check(gone.isSubset(of: kept) && gone.isDisjoint(with: saved) && kept.subtracting(gone).isSubset(of: saved),
          "orphans: only kept passwords, never a saved Mac's, and every unsaved one: \(kept) \(saved)")
}

// Whether Face ID is there, asked of the system once and kept (review-071-ios-input, 18): the views read it at every redraw.
do {
    var asked = 0, kept = U.Kept<U.Availability>(), system = U.Availability.ready(.faceID)
    func read() -> U.Availability { kept.get { asked += 1; return system } }
    for _ in 0..<1_000 { _ = read() }
    check(asked == 1 && read() == .ready(.faceID), "a thousand redraws: asked once (\(asked))")
    system = .lockedOut(.faceID)
    check(read() == .ready(.faceID), "kept until told to look")
    kept.lookAgain()
    check(read() == .lockedOut(.faceID) && read() == .lockedOut(.faceID) && asked == 2, "after a check, or Sill back in front: asked again, once (\(asked))")
}

print("unlock-policy: \(checks) checks, \(failures) failures")
exit(failures == 0 ? 0 : 1)
