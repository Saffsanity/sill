"""Mutants of TextFieldKeyboard.swift (iOSClient): each changes it in one place and must make the check (main.swift) fail.
usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))
OUT = os.path.join(ROOT, ".build", "checks", "text-field-keyboard")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "iOSClient/TextFieldKeyboard.swift")
orig = open(SRC, encoding="utf-8").read()
ALLOWS = "var allows: Bool { switchOn && !hardwareKeyboard && !open && !fullScreen && !ownKeyboard }"
MUTANTS = [
    # Up.
    ("U1 the switch ignored", ALLOWS, ALLOWS.replace("switchOn && ", "")),
    ("U2 with a hardware keyboard", ALLOWS, ALLOWS.replace("!hardwareKeyboard && ", "")),
    ("U3 with something open", ALLOWS, ALLOWS.replace("!open && ", "")),
    ("U4 in Full Screen", ALLOWS, ALLOWS.replace("!fullScreen && ", "")),
    ("U5 beside Sill's own keyboard", ALLOWS, ALLOWS.replace(" && !ownKeyboard", "")),
    ("U6 for any field the cursor comes to", "        guard now, tap else { return nil }\n", "        guard now else { return nil }\n"),
    ("U7 for a tap with no field", "        guard now, tap else { return nil }\n", "        guard tap else { return nil }\n"),
    ("U8 the Mac's late answer raises it again", "        return clicked && !up && s.allows ? .raise : nil\n", "        return !up && s.allows ? .raise : nil\n"),
    ("U9 raised though it is up", "        return clicked && !up && s.allows ? .raise : nil\n", "        return clicked && s.allows ? .raise : nil\n"),
    ("U10 a click never counts", "    mutating func click() { clicked = true }", "    mutating func click() {}"),
    ("U11 the state not kept", "        inField = now\n        if now { leavesAt = nil }", "        if now { leavesAt = nil }"),
    # Away.
    ("A1 the person's own goes too", "else if left, up, ours { leavesAt", "else if left, up { leavesAt"),
    ("A2 the wait begun again at every word", "        let left = inField && !now\n", "        let left = !now\n"),
    ("A3 it goes though the cursor is back", "        if now { leavesAt = nil } else if", "        if now {} else if"),
    ("A4 at once", "leavesAt = time + Self.wait }", "leavesAt = time }"),
    ("A5 it goes with the switch off", "        return up && ours && !inField && s.switchOn ? .lower : nil", "        return up && ours && !inField ? .lower : nil"),
    ("A6 a clock that never stops", "        leavesAt = nil\n        return up && ours", "        return up && ours"),
    ("A7 early", "        guard let at = leavesAt, time >= at - 0.001 else { return nil }", "        guard leavesAt != nil else { return nil }"),
    ("A8 a wait too long", "    static let wait = 0.4", "    static let wait = 1.4"),
    # Whose it is.
    ("W1 every keyboard is the rule's", "            ours = cause == .rule || (cause == .aside && asideOurs)\n", "            ours = true\n"),
    ("W2 brought back as the person's", "            ours = cause == .rule || (cause == .aside && asideOurs)\n", "            ours = cause == .rule\n"),
    ("W3 what was put aside is forgotten", "            asideOurs = cause == .aside && ours\n", "            asideOurs = false\n"),
    ("W4 put away by hand counts as put aside", "            asideOurs = cause == .aside && ours\n", "            asideOurs = ours\n"),
    ("W6 the hand forgotten", "            if cause == .person { clicked = false }\n", ""),
    ("W7 the rule's own lowering counts as the hand", "            if cause == .person { clicked = false }\n", "            clicked = false\n"),
    ("W8 a wait left over from the keyboard before", "        up = now\n        leavesAt = nil\n", "        up = now\n"),
    ("W9 it comes back though the cursor left", "    var comesBack: Bool { !asideOurs || inField || forSpotlight }", "    var comesBack: Bool { true }"),
    ("W10 the person's own does not come back", "    var comesBack: Bool { !asideOurs || inField || forSpotlight }", "    var comesBack: Bool { inField }"),
    # Spotlight.
    ("S1 Spotlight raises none", "        forSpotlight = true\n        return .raise\n", "        forSpotlight = true\n        return nil\n"),
    ("S2 with a hardware keyboard", "        guard s.allows else { return nil }\n        forSpotlight = true\n", "        forSpotlight = true\n"),
    ("S3 closing it takes the person's keyboard", "        if up { return ours && forSpotlight ? .lower : nil }", "        if up { return .lower }"),
    ("S4 closing it takes a tapped field's keyboard", "        guard now, tap else { return nil }\n        forSpotlight = false\n", "        guard now, tap else { return nil }\n"),
    ("S5 closing it leaves it up", "        if up { return ours && forSpotlight ? .lower : nil }", "        if up { return nil }"),
    # The field in view.
    ("V1 the picture moves for every field", "        return max(0, min(pane.minY + tapped + clearance - keyboard.minY, pane.maxY - keyboard.minY)).rounded(.up)", "        return max(0, pane.maxY - keyboard.minY).rounded(.up)"),
    ("V2 it moves down for a high one", "        return max(0, min(pane.minY + tapped + clearance - keyboard.minY, pane.maxY - keyboard.minY)).rounded(.up)", "        return min(pane.minY + tapped + clearance - keyboard.minY, pane.maxY - keyboard.minY).rounded(.up)"),
    ("V3 past the picture's foot", "min(pane.minY + tapped + clearance - keyboard.minY, pane.maxY - keyboard.minY)", "(pane.minY + tapped + clearance - keyboard.minY)"),
    ("V4 the pane's own place forgotten", "min(pane.minY + tapped + clearance - keyboard.minY,", "min(tapped + clearance - keyboard.minY,"),
    ("V5 the field under the keyboard's edge", "    static let clearance: Double = 36", "    static let clearance: Double = 0"),
    ("V6 a keyboard that covers all of it", "              keyboard.minY > pane.minY, keyboard.minY < pane.maxY else { return 0 }", "              keyboard.minY < pane.maxY else { return 0 }"),
    ("V7 a keyboard afloat", "let keyboard, keyboard.width * 2 > pane.width, keyboard.maxY", "let keyboard, keyboard.maxY"),
    ("V8 a keyboard that ends over the foot", "keyboard.width * 2 > pane.width, keyboard.maxY >= pane.maxY,\n", "keyboard.width * 2 > pane.width,\n"),
    ("V9 only one as wide as the pane", "keyboard.width * 2 > pane.width", "keyboard.width >= pane.width"),
    # Whose a touch is while the picture is up.
    ("T1 the rows over the bar are the picture's", "    static func takesTouch(at y: Double, lifted: Double) -> Bool { y >= lifted }", "    static func takesTouch(at y: Double, lifted: Double) -> Bool { true }"),
    ("T2 the pane's first row refused", "    static func takesTouch(at y: Double, lifted: Double) -> Bool { y >= lifted }", "    static func takesTouch(at y: Double, lifted: Double) -> Bool { y > lifted }"),
    ("T3 one move for the whole app", "        private(set) var points: Double = 0\n", "        private static var shared: Double = 0\n        private(set) var points: Double { get { Self.shared } set { Self.shared = newValue } }\n"),
    ("T4 the pane's move not asked", "func takesTouch(at y: Double) -> Bool { TextFieldLift.takesTouch(at: y, lifted: points) }", "func takesTouch(at y: Double) -> Bool { TextFieldLift.takesTouch(at: y, lifted: 0) }"),
    ("T5 moved down", "        func up(by points: Double) { self.points = max(0, points) }", "        func up(by points: Double) { self.points = points }"),
    ("T6 up and never back", "        func up(by points: Double) { self.points = max(0, points) }", "        func up(by points: Double) { self.points = max(self.points, points) }"),
    # What the Mac is told.
    ("M1 an older Mac told", "        guard hostSays else { return (nil, false) }\n", ""),
    ("M2 told again and again", "        guard switchOn == stopped else { return (nil, stopped) }\n", ""),
    ("M3 the wrong way round", "        return (switchOn ? .on : .stop, !switchOn)", "        return (switchOn ? .stop : .on, !switchOn)"),
    # The switches and the words.
    ("K1 on by default", "    static let defaultOn = false", "    static let defaultOn = true"),
    ("K4 nothing stored read as on", "        default: return defaultOn", "        default: return true"),
    ("K5 the key renamed (a stored choice lost)", "\"Sill.textFieldKeyboard\"", "\"Sill.fieldKeyboard\""),
    ("K3 a launch argument's \"0\" is on", "        case let text as String: return NSString(string: text).boolValue\n", ""),
]
exe = os.path.join(OUT, "mutant")
caught = 0
for name, old, new in MUTANTS:
    n = orig.count(old)
    if n != 1:
        print(f"{name}: NOT APPLIED (pattern found {n} times)"); continue
    path = os.path.join(OUT, "TextFieldKeyboard.swift")
    open(path, "w", encoding="utf-8").write(orig.replace(old, new))
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", "-O", path, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    r = subprocess.run([exe, os.path.join(ROOT, "iOSClient")], capture_output=True, text=True, timeout=600)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
