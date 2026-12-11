// UnlockPolicy (iOSClient/UnlockPolicy.swift) on its own (docs/unlock-biometric-plan.md):
//   - The offer: only this session's own locked screen, only a session the Mac says is paired (nil from a
//     host from before it counts as not), only a Mac that types the password itself (`hostTypes`: kind 51,
//     the race closed on the Mac), only with a password kept; none while an answer is awaited; after a
//     typing, not again for `retryAfter`, then "try again"; every combination against an oracle.
//   - The Mac's answer: its own token only, typed waits, any other result back to idle with its note; no
//     answer in `answerWait`, back to idle.
//   - mayType: asked again after the check, true only for a locked screen and a paired session.
//   - phaseAfterUnlock: an unlocked screen forgets the typing, a locked one keeps it.
//   - What may be kept: not empty, at most 256 characters (counted as characters, not bytes), no control
//     character (what the Mac types is StreamProtocol's UnlockTyping, checked in unlock-typing).
//   - Which kept passwords go: only those of Macs no longer saved.
//   - Every word, and the method names.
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
let phases: [U.Phase] = [.idle, .waiting(token: 3, at: 100), .typed(at: 100)]
let nows: [TimeInterval] = [100, 102, 104.999, 105, 105.001, 500]
for locked in [false, true] {
    for paired in [nil, false, true] as [Bool?] {
        for hostTypes in [false, true] {
            for saved in [false, true] {
                for phase in phases {
                    for now in nows {
                        let got = U.offer(screenLocked: locked, sessionPaired: paired, hostTypes: hostTypes, saved: saved, phase: phase, now: now)
                        var want: U.Offer?
                        if locked, paired == true, hostTypes, saved {
                            switch phase {
                            case .idle: want = .unlock
                            case .waiting: want = nil
                            case .typed(let at): want = now - at >= 5 ? .tryAgain : nil
                            }
                        }
                        check(got == want, "offer locked \(locked) paired \(String(describing: paired)) host \(hostTypes) saved \(saved) \(phase) now \(now): \(String(describing: got)) wanted \(String(describing: want))")
                    }
                }
            }
        }
    }
}
check(U.offer(screenLocked: true, sessionPaired: true, hostTypes: true, saved: true, phase: .typed(at: 100), now: 104.9) == nil, "not again within 5 s")
check(U.offer(screenLocked: true, sessionPaired: true, hostTypes: true, saved: true, phase: .typed(at: 100), now: 105) == .tryAgain, "again at exactly 5 s")
check(U.offer(screenLocked: true, sessionPaired: nil, hostTypes: true, saved: true, phase: .idle, now: 0) == nil, "a host from before says nothing: no chip")
check(U.offer(screenLocked: true, sessionPaired: true, hostTypes: false, saved: true, phase: .idle, now: 0) == nil,
      "a Mac that doesn't type it itself (no kind 51): no chip, never typed from here")

// Whether the Mac types it itself.
check(!U.hostTypes(nil) && !U.hostTypes(0) && !U.hostTypes(-1), "nil, 0 and nonsense: no")
check(U.hostTypes(1) && U.hostTypes(2), "1 and any later generation: yes")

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
for locked in [false, true] {
    for paired in [nil, false, true] as [Bool?] {
        check(U.mayType(screenLocked: locked, sessionPaired: paired) == (locked && paired == true), "mayType \(locked) \(String(describing: paired))")
    }
}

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

// The methods and the words.
check(U.Method.faceID.name == "Face ID", "Face ID")
check(U.Method.touchID.name == "Touch ID", "Touch ID")
check(U.Method.opticID.name == "Optic ID", "Optic ID")
check(U.Method.passcode.name == "your passcode", "passcode")
check(U.Copy.mac("") == "the Mac" && U.Copy.mac("Studio") == "Studio", "the Mac's name")
check(U.Copy.rowTitle(mac: "Studio", method: .faceID) == "Unlock Studio with Face ID", "row title")
check(U.Copy.rowTitle(mac: "", method: .passcode) == "Unlock the Mac with your passcode", "row title, no name, passcode")
check(U.Copy.chipTitle(offer: .unlock, method: .touchID) == "Unlock with Touch ID", "chip title")
check(U.Copy.chipTitle(offer: .tryAgain, method: .touchID) == "Still locked", "chip title again")
check(U.Copy.chipSubtitle(offer: .unlock, mac: "Studio") == "Types Studio’s password.", "chip subtitle")
check(U.Copy.chipSubtitle(offer: .tryAgain, mac: "Studio") == "Try again?", "chip subtitle again")
check(U.Copy.chipButton == "Unlock" && U.Copy.chipButtonAgain == "Try Again", "buttons")
check(U.Copy.reason(mac: "Studio") == "Unlock Studio", "reason")
check(U.Copy.spoken(offer: .unlock, mac: "Studio", method: .faceID) == "Studio is locked. Unlock it with Face ID.", "spoken")
check(U.Copy.spoken(offer: .tryAgain, mac: "", method: .faceID) == "the Mac is still locked. Try again with Face ID.", "spoken again")
let foot = U.Copy.footnote(mac: "Studio", method: .faceID, hostTypes: true)
check(foot.contains("Keychain") && foot.contains("Face ID") && foot.contains("Anyone who can pass Face ID here can unlock Studio."), "footnote names the risk: \(foot)")
check(foot.contains("Studio types it only on its own lock screen"), "footnote says the Mac types it: \(foot)")
check(!foot.contains("Update Sill"), "no update line for a Mac that types it")
let oldFoot = U.Copy.footnote(mac: "Studio", method: .faceID, hostTypes: false)
check(oldFoot.hasPrefix(foot) && oldFoot.hasSuffix("Update Sill on Studio to unlock it from here."), "an older Mac: the update line: \(oldFoot)")
// The answers' notes.
check(U.Copy.refusal("typed", mac: "Studio") == nil, "typed: no note")
let notes = ["unlocked", "offConsole", "notPaired", "invalid", "tooSoon"].map { U.Copy.refusal($0, mac: "Studio") }
check(notes.allSatisfy { $0 != nil } && Set(notes.compactMap { $0 }).count == notes.count, "each refusal its own note")
check(U.Copy.refusal("unlocked", mac: "Studio") == "Studio was already unlocked. Nothing was typed.", "the race's note")
check(U.Copy.refusal("someday", mac: "") == "the Mac didn’t type it.", "an answer this build does not know: refused")
check(U.Copy.refusal("invalid", mac: "Studio") == U.Copy.notValid, "invalid: the password's note")
check(U.Copy.noAnswer(mac: "Studio") == "Studio didn’t answer. Try again.", "no answer")
check(U.Copy.alertTitle(mac: "Studio") == "Studio’s Password", "alert title")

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

print("unlock-policy: \(checks) checks, \(failures) failures")
exit(failures == 0 ? 0 : 1)
