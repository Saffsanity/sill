"""Mutants of HardwareKeyboardPolicy.swift (iOSClient): each changes it in one place and must make the check
(main.swift) fail. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "hardware-keyboard")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "iOSClient/HardwareKeyboardPolicy.swift")
orig = open(SRC).read()
MUTANTS = [
    ("M1 a keyboard's hold with something open", "var wantsAutomatic: Bool { onScreen && (attached || standing) && takers.isEmpty }",
     "var wantsAutomatic: Bool { onScreen && (attached || standing) }"),
    ("M2 a keyboard's hold with no keyboard", "var wantsAutomatic: Bool { onScreen && (attached || standing) && takers.isEmpty }",
     "var wantsAutomatic: Bool { onScreen && takers.isEmpty }"),
    ("M3 a keyboard's hold with no view in a window", "var wantsAutomatic: Bool { onScreen && (attached || standing) && takers.isEmpty }",
     "var wantsAutomatic: Bool { (attached || standing) && takers.isEmpty }"),
    ("M4 taking it whoever holds it", "private var takeIfWanted: [Action] { hold == .none && wantsAutomatic ? [.take(automatic: true)] : [] }",
     "private var takeIfWanted: [Action] { wantsAutomatic ? [.take(automatic: true)] : [] }"),
    ("M5 a joining view keeps the old one's hold", "        onScreen = true\n        hold = .none\n        lastHeld = .none\n",
     "        onScreen = true\n        lastHeld = .none\n"),
    ("M6 a joining view keeps the old one's last hold", "        onScreen = true\n        hold = .none\n        lastHeld = .none\n",
     "        onScreen = true\n        hold = .none\n"),
    ("M7 a joining view takes nothing", "        lastHeld = .none\n        ownWanted = false\n        return takeIfWanted\n",
     "        lastHeld = .none\n        ownWanted = false\n        return []\n"),
    ("M8 a leaving view still counts as on screen", "        onScreen = false\n        hold = .none\n        ownWanted = false\n    }",
     "        hold = .none\n        ownWanted = false\n    }"),
    ("M9 a repeated attach acts (it fights another responder)", "        guard now != attached else { return [] }\n", ""),
    ("M10 an attach takes nothing", "        if now { return takeIfWanted }", "        if now { return [] }"),
    ("M11 a detach keeps the keyboard's hold", "        if now { return takeIfWanted }\n        return hold == .automatic && !wantsAutomatic ? [.letGo] : []",
     "        if now { return takeIfWanted }\n        return []"),
    ("M12 a detach lets the person's go too", "        if now { return takeIfWanted }\n        return hold == .automatic && !wantsAutomatic ? [.letGo] : []",
     "        if now { return takeIfWanted }\n        return hold != .none && !wantsAutomatic ? [.letGo] : []"),
    ("M13 a taker opening keeps the keyboard's hold", "        if !now.isEmpty { return hold == .automatic ? [.letGo] : [] }",
     "        if !now.isEmpty { return [] }"),
    ("M14 a taker opening lets the person's go too (the drawer and Menus did not)", "        if !now.isEmpty { return hold == .automatic ? [.letGo] : [] }",
     "        if !now.isEmpty { return hold != .none ? [.letGo] : [] }"),
    ("M15 the last taker closing takes nothing", "        return was.isEmpty ? [] : takeIfWanted", "        return []"),
    ("M16 nothing open again takes it on every repeat (it fights)", "        return was.isEmpty ? [] : takeIfWanted", "        return takeIfWanted"),
    ("M17 the button over nothing takes it for the keyboard", "        case .none: return takeOwn\n        case .automatic:\n            hold = .own\n            return [.makeOwn]\n        case .own:\n            guard",
     "        case .none: return onScreen ? [.take(automatic: true)] : []\n        case .automatic:\n            hold = .own\n            return [.makeOwn]\n        case .own:\n            guard"),
    ("M18 the button over nothing with no view asks anyway", "        case .none: return takeOwn\n        case .automatic:\n            hold = .own\n            return [.makeOwn]\n        case .own:\n            guard",
     "        case .none: return [.take(automatic: false)]\n        case .automatic:\n            hold = .own\n            return [.makeOwn]\n        case .own:\n            guard"),
    ("M19 the button over the keyboard's hold lets go", "        case .automatic:\n            hold = .own\n            return [.makeOwn]\n        case .own:\n            guard",
     "        case .automatic:\n            return [.letGo]\n        case .own:\n            guard"),
    ("M20 the button over the keyboard's hold lights nothing", "        case .automatic:\n            hold = .own\n            return [.makeOwn]\n        case .own:\n            guard",
     "        case .automatic:\n            return [.makeOwn]\n        case .own:\n            guard"),
    ("M21 the button over the person's always lets go (keys stop with a keyboard attached)", "            guard wantsAutomatic else { return [.letGo] }\n",
     "            return [.letGo]\n"),
    ("M22 the button over the person's keeps it theirs", "            hold = .automatic\n            return [.makeAutomatic]",
     "            return [.makeAutomatic]"),
    ("M23 a restore over the keyboard's hold keeps it the keyboard's", "        case .automatic:\n            hold = .own\n            return [.makeOwn]\n        case .own: return []",
     "        case .automatic: return []\n        case .own: return []"),
    ("M24 taking it down lets go of nothing", "        guard show else { ownWanted = false; return hold == .none ? [] : [.letGo] }",
     "        guard show else { ownWanted = false; return [] }"),
    ("M25 a restore takes it for the keyboard", "        case .none: return takeOwn\n        case .automatic:\n            hold = .own\n            return [.makeOwn]\n        case .own: return []",
     "        case .none: return onScreen ? [.take(automatic: true)] : []\n        case .automatic:\n            hold = .own\n            return [.makeOwn]\n        case .own: return []"),
    ("M26 given back: the keyboard's whenever it is wanted", "        if lastHeld != .none { return lastHeld }\n        return wantsAutomatic ? .automatic : .own",
     "        if wantsAutomatic { return .automatic }\n        return lastHeld != .none ? lastHeld : .own"),
    ("M27 given back: always the person's", "            hold = unpromptedKind", "            hold = .own"),
    ("M28 a keyboard's hold given back with something open is kept", "            hold = unpromptedKind\n        }\n        return hold == .automatic && !wantsAutomatic ? [.letGo] : []",
     "            hold = unpromptedKind\n        }\n        return []"),
    ("M29 what was asked ignored: always the keyboard's", "            hold = automatic ? .automatic : .own", "            hold = .automatic"),
    ("M30 a resignation forgets what was held", "        if hold != .none { lastHeld = hold }\n", ""),
    ("M31 a resignation keeps the hold", "        if hold != .none { lastHeld = hold }\n        hold = .none\n", "        if hold != .none { lastHeld = hold }\n"),
    # PointerScroll (#130, PR #217)
    ("P1 a pointer scroll goes where the pan's location ran to", "        at = CGPoint(x: location.x - reading.x, y: location.y - reading.y)\n",
     "        at = location\n"),
    ("P2 a pointer scroll's place follows its readings", "        total = CGPoint(x: total.x + reading.x, y: total.y + reading.y)\n",
     "        total = CGPoint(x: total.x + reading.x, y: total.y + reading.y)\n        at = CGPoint(x: at.x + reading.x, y: at.y + reading.y)\n"),
    ("P3 the first reading lost (a lone notch sends nothing)", "        total = reading\n", "        total = .zero\n"),
    ("P4 the readings not added up (each taken as the total so far)", "        total = CGPoint(x: total.x + reading.x, y: total.y + reading.y)\n",
     "        total = reading\n"),
    ("P5 the first reading added to the pointer, not taken off", "        at = CGPoint(x: location.x - reading.x, y: location.y - reading.y)\n",
     "        at = CGPoint(x: location.x - reading.x, y: location.y + reading.y)\n"),
    ("P6 a new scroll keeps the last one's total", "        total = reading\n",
     "        total = CGPoint(x: total.x + reading.x, y: total.y + reading.y)\n"),
    # Running the iPad app on a Mac (ProcessInfo.processInfo.isiOSAppOnMac, #129)
    ("M32 isiOSAppOnMac ignored in isAttached (#129)", "        override ?? (coalesced || isiOSAppOnMac)\n",
     "        override ?? coalesced\n"),
    ("M33 override ignored on a Mac in isAttached (#129)", "        override ?? (coalesced || isiOSAppOnMac)\n",
     "        isiOSAppOnMac || (override ?? coalesced)\n"),
    # Send ⌘ Shortcuts to ‹Mac› (MacKeyCommands, #129's key commands behind a switch)
    ("K1 the switch off unless turned on", "    static let defaultOn = true\n", "    static let defaultOn = false\n"),
    ("K2 the switch ignored", "        override ?? (isiOSAppOnMac && switchOn)\n", "        override ?? isiOSAppOnMac\n"),
    ("K3 the commands on an iPad too", "        override ?? (isiOSAppOnMac && switchOn)\n", "        override ?? switchOn\n"),
    ("K4 the override ignored", "        override ?? (isiOSAppOnMac && switchOn)\n", "        isiOSAppOnMac && switchOn\n"),
    ("K5 the override only on a Mac", "        override ?? (isiOSAppOnMac && switchOn)\n",
     "        isiOSAppOnMac ? (override ?? switchOn) : false\n"),
    ("K6 a launch argument's string read as off", "        case let text as String: return NSString(string: text).boolValue\n",
     "        case let text as String: return text == \"YES\"\n"),
    ("K7 nothing stored read as off", "        default: return defaultOn\n        }\n    }\n\n    /// Whether Settings shows the switch",
     "        default: return false\n        }\n    }\n\n    /// Whether Settings shows the switch"),
    ("K8 the switch shown on every device", "    static func offered(isiOSAppOnMac: Bool) -> Bool { isiOSAppOnMac }\n",
     "    static func offered(isiOSAppOnMac: Bool) -> Bool { true }\n"),
    ("K9 the footnote without ⌘Q's exception", " ⌘Q still quits Sill.", ""),
    ("K10 the switch's key renamed (a stored choice lost)", "    static let key = \"Sill.macKeyCommands\"\n",
     "    static let key = \"Sill.macShortcuts\"\n"),
    # iPadOS's focus and the picture (PictureFocus, #471)
    ("F1 the picture never has the focus (0.7.0's)", "static func takes(holdsKeyboard: Bool) -> Bool { holdsKeyboard }",
     "static func takes(holdsKeyboard: Bool) -> Bool { false }"),
    ("F2 the picture has the focus while something else has the keyboard", "static func takes(holdsKeyboard: Bool) -> Bool { holdsKeyboard }",
     "static func takes(holdsKeyboard: Bool) -> Bool { true }"),
    ("F3 the picture never asks for it", "-> Bool { takes(holdsKeyboard: holdsKeyboard) && !hasIt }", "-> Bool { false }"),
    ("F4 the picture asks again and again", "-> Bool { takes(holdsKeyboard: holdsKeyboard) && !hasIt }", "-> Bool { takes(holdsKeyboard: holdsKeyboard) }"),
    ("F5 the picture asks for what it cannot have", "-> Bool { takes(holdsKeyboard: holdsKeyboard) && !hasIt }", "-> Bool { !hasIt }"),
    # Keyboard When Apps Opens (AppsKeyboard, issue #447)
    ("A1 on by default: the keyboard covers the list (#534)", "    static let key = \"Sill.appsKeyboard\"\n    static let defaultOn = false\n",
     "    static let key = \"Sill.appsKeyboard\"\n    static let defaultOn = true\n"),
    ("A2 the switch ignored", "searches && !up && (switchOn && !ownKeyboard || attached)", "searches && !up && attached"),
    ("A3 a hardware keyboard's keys go nowhere with the switch off", "searches && !up && (switchOn && !ownKeyboard || attached)", "searches && !up && switchOn"),
    ("A4 the person's own keyboard taken from the Mac", "searches && !up && (switchOn && !ownKeyboard || attached)", "searches && (switchOn && !ownKeyboard || attached)"),
    ("A5 a locked Mac's list takes the keyboard", "searches && !up && (switchOn && !ownKeyboard || attached)", "!up && (switchOn && !ownKeyboard || attached)"),
    ("A9 the Apps list's keyboard over Laptop Keyboard", "(switchOn && !ownKeyboard || attached)", "(switchOn || attached)"),
    ("A10 a hardware keyboard's keys go nowhere there", "(switchOn && !ownKeyboard || attached)", "((switchOn || attached) && !ownKeyboard)"),
    ("L1 the person's keyboard stays over Laptop Keyboard", "        hold = .automatic\n        return [wantsAutomatic ? .makeAutomatic : .letGo]", "        return []"),
    ("L2 it lets go of the standing hold too", "        return [wantsAutomatic ? .makeAutomatic : .letGo]", "        return [.letGo]"),
    ("L3 held on to with something open", "        return [wantsAutomatic ? .makeAutomatic : .letGo]", "        return [.makeAutomatic]"),
    ("L4 UIKit gives it back", "        ownWanted = false\n        lastHeld = .automatic\n", "        ownWanted = false\n"),
    ("A6 nothing stored read as on", "NSString(string: $0).boolValue } ?? defaultOn", "NSString(string: $0).boolValue } ?? true"),
    ("A8 a launch argument's string read as the default", "stored as? Bool ?? (stored as? String).map { NSString(string: $0).boolValue } ?? defaultOn", "stored as? Bool ?? defaultOn"),
    ("A7 the switch's key renamed (a stored choice lost)", "    static let key = \"Sill.appsKeyboard\"\n", "    static let key = \"Sill.appsSearch\"\n"),
]
caught = 0
for name, old, new in MUTANTS:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    src = os.path.join(OUT, "HardwareKeyboardPolicy.swift")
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
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:160] if failed else ''})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
