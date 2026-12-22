"""Mutants of UnlockPolicy.swift (iOSClient): each changes it in one place and must make the check (main.swift)
fail. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "unlock-policy")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "iOSClient/UnlockPolicy.swift")
orig = open(SRC).read()
MUTANTS = [
    ("U91 asked at every redraw", '            let now = ask()\n            value = now\n            return now', '            return ask()'),
    ("U92 never asked again", '        mutating func lookAgain() { value = nil }', '        mutating func lookAgain() {}'),
    ("U80 still locked at 5 s with a Mac that follows", 'if follows { return now - at >= followWait ? .stillLocked : nil }', 'if follows { return now - at >= retryAfter ? .stillLocked : nil }'),
    ("U81 the Mac's still locked not said", 'case .macStillLocked: return .stillLocked', 'case .macStillLocked: return nil'),
    ("U82 unlocking said as still locked", 'case .macUnlocking(let at): return now - at >= followWait ? .stillLocked : nil', 'case .macUnlocking: return .stillLocked'),
    ("U83 a Mac of 1 read as following", '{ (unlockTyping ?? 0) >= 2 }', '{ (unlockTyping ?? 0) >= 1 }'),
    ("U84 a follow taken with no typing", 'guard case .typed = phase else { return phase }\n        return macSays', 'return macSays'),
    ("U85 the Mac's words swapped", 'return macSays == .stillLocked ? .macStillLocked : .macUnlocking(at: now)', 'return macSays == .unlocking ? .macStillLocked : .macUnlocking(at: now)'),
    ("U86 the button over the clock (the letterbox's room ignored)", '        if clear + height + gap <= picture.minY { return clear }\n', ''),
    ("U87 the button at the top of the picture", '        let middle = (lo + hi - height) / 2', '        let middle = picture.minY + gap'),
    ("U88 the button over the field", '        let middle = (lo + hi - height) / 2', '        let middle = hi'),
    ("U89 the button above the line", '        return max(clear, min(middle, pane.height - gap - height))', '        return min(middle, pane.height - gap - height)'),
    ("U90 the button past the pane's foot", '        return max(clear, min(middle, pane.height - gap - height))', '        return max(clear, middle)'),
    ("U50 offered on a Mac that doesn't type it", 'guard screenLocked, sessionPaired == true, verified, hostTypes, saved else { return nil }', 'guard screenLocked, sessionPaired == true, verified, saved else { return nil }'),
    ('U51 offered while an answer is awaited', 'case .waiting: return nil', 'case .waiting: return .unlock'),
    ('U52 generation 0 types', '(unlockTyping ?? 0) >= 1', '(unlockTyping ?? 0) >= 0'),
    ("U53 any token's answer taken", 'guard case .waiting(let awaited, _) = phase, awaited == token else { return phase }', 'guard case .waiting = phase else { return phase }'),
    ('U54 a refusal taken as typed', 'return result == "typed" ? .typed(at: now) : .idle', 'return .typed(at: now)'),
    ('U55 typed taken as refused', 'return result == "typed" ? .typed(at: now) : .idle', 'return .idle'),
    ('U56 no answer waited for', 'guard case .waiting(_, let at) = phase, now - at >= answerWait else { return phase }', 'guard case .waiting = phase else { return phase }'),
    ('U57 the wait 3 s', 'static let answerWait: TimeInterval = 4', 'static let answerWait: TimeInterval = 3'),
    ('U58 offered to a session not verified (a look-alike gets the password)', 'guard screenLocked, sessionPaired == true, verified, hostTypes, saved else { return nil }', 'guard screenLocked, sessionPaired == true, hostTypes, saved else { return nil }'),
    ('U59 verified on a plain connection', '!plain && macInfoSaved && sameMac', 'macInfoSaved && sameMac'),
    ("U60 verified by the Mac's word alone", '!plain && macInfoSaved && sameMac', '!plain && sameMac'),
    ('U61 verified for another saved Mac', '!plain && macInfoSaved && sameMac', '!plain && macInfoSaved'),
    ('U62 mayType without verified', 'screenLocked && sessionPaired == true && verified && hostTypes', 'screenLocked && sessionPaired == true && hostTypes'),
    ("U63 mayType for a Mac that doesn't type it", 'screenLocked && sessionPaired == true && verified && hostTypes', 'screenLocked && sessionPaired == true && verified'),
    ('U64 offered without Face ID set up', 'case .none, .notEnrolled, .noPasscode: return nil', 'case .none, .notEnrolled, .noPasscode: break'),
    ('U65 a lockout offers the button', 'case .lockedOut: return .lockedOut', 'case .lockedOut: break'),
    ('U66 a biometry change unseen', 'return kept != now', 'return false'),
    ('U67 unknown taken as changed', 'guard let kept, let now, !kept.isEmpty, !now.isEmpty else { return false }', 'guard let kept, let now else { return true }'),
    ('U68 the old service kept', 'static let oldServices = ["me.saffer.sill.unlock"]', 'static let oldServices: [String] = []'),
    ('U69 the new items under the old service', 'static let service = "me.saffer.sill.unlock.biometry"', 'static let service = "me.saffer.sill.unlock"'),
    ("W7 the race's note lost", 'case "unlocked": return "\\(m) was already unlocked. Nothing was typed."', ''),
    ('W8 an unknown answer read as typed', 'default: return "\\(m) didn’t type it."', 'default: return nil'),
    ('W9 the untypable note lost', 'case "untypable": return', 'case "untypable!": return'),
    ("W10 Caps Lock's note lost", 'case "capsLock": return', 'case "capsLock!": return'),
    ("W11 the switch's note lost", 'case "off": return', 'case "off!": return'),
    ("U40 a saved Mac's password removed", 'kept.subtracting(saved)', 'kept'),
    ('U41 no password ever removed', 'kept.subtracting(saved)', 'Set<String>()'),
    ('U1 max length 255', 'static let maxLength = 256', 'static let maxLength = 255'),
    ('U2 max length 257', 'static let maxLength = 256', 'static let maxLength = 257'),
    ('U3 still locked after 3 s', 'static let retryAfter: TimeInterval = 5', 'static let retryAfter: TimeInterval = 3'),
    ('U4 still locked after 10 s', 'static let retryAfter: TimeInterval = 5', 'static let retryAfter: TimeInterval = 10'),
    ("U5 offered off this session's own locked screen", 'guard screenLocked, sessionPaired == true, verified, hostTypes, saved else { return nil }', 'guard sessionPaired == true, verified, hostTypes, saved else { return nil }'),
    ('U6 offered to an unpaired session', 'guard screenLocked, sessionPaired == true, verified, hostTypes, saved else { return nil }', 'guard screenLocked, sessionPaired != false, verified, hostTypes, saved else { return nil }'),
    ('U7 offered with no password kept', 'guard screenLocked, sessionPaired == true, verified, hostTypes, saved else { return nil }', 'guard screenLocked, sessionPaired == true, verified, hostTypes else { return nil }'),
    ('U8 still locked strictly after the wait', 'now - at >= retryAfter ? .stillLocked : nil', 'now - at > retryAfter ? .stillLocked : nil'),
    ('U9 never said after typing', 'now - at >= retryAfter ? .stillLocked : nil', 'nil'),
    ('U10 the wait forgotten', 'now - at >= retryAfter ? .stillLocked : nil', '.stillLocked'),
    ('U10b typed again by itself', 'now - at >= retryAfter ? .stillLocked : nil', 'now - at >= retryAfter ? .unlock : nil'),
    ('U13 the typing kept after an unlock', 'screenLocked ? phase : .idle', 'phase'),
    ('U14 the typing forgotten while locked', 'screenLocked ? phase : .idle', '.idle'),
    ('U15 empty password valid', 'guard !password.isEmpty, password.count <= maxLength else { return false }', 'guard password.count <= maxLength else { return false }'),
    ('U16 length in bytes', 'password.count <= maxLength', 'password.utf8.count <= maxLength'),
    ('U17 no length limit', 'guard !password.isEmpty, password.count <= maxLength else { return false }', 'guard !password.isEmpty else { return false }'),
    ('U18 control characters allowed', '$0.value < 0x20 || $0.value == 0x7F', '$0.value > 0x10FFFF'),
    ('U19 delete allowed', '$0.value < 0x20 || $0.value == 0x7F', '$0.value < 0x20'),
    ('U20 a space refused', '$0.value < 0x20 || $0.value == 0x7F', '$0.value <= 0x20 || $0.value == 0x7F'),
    ("W1 Touch ID's name", 'case .touchID: return "Touch ID"', 'case .touchID: return "Face ID"'),
    ('W2 the footnote without the risk', ' Anyone who can pass \\(method.name) on this \\(device) can unlock \\(Copy.mac(mac)).', ''),
    ('W3 the footnote without never the passcode', ', never with the passcode', ''),
    ('W4 no name falls to empty', 'name.isEmpty ? "the Mac" : name', 'name'),
    ('W5 the still-locked title', '"\\(Copy.mac(mac)) is still locked"', '"Still locked"'),
    ("W6 the switch's title in title case", '"Unlock \\(Copy.mac(mac)) with \\(method.name)"', '"Unlock \\(Copy.mac(mac)) With \\(method.name)"'),
    ('W12 the passcode offered after a lockout', '"\\(method.name) is locked. Type the password on \\(macs(mac)) screen."', '"\\(method.name) is locked. Use your passcode instead."'),
]
caught = 0
for name, old, new in MUTANTS:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    src = os.path.join(OUT, "UnlockPolicy.swift")
    open(src, "w").write(orig.replace(old, new, 1))
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", "-O", src, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    r = subprocess.run([exe], capture_output=True, text=True, timeout=600)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
