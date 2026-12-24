"""Mutants of TerminalPairing.swift (issue #180): each changes it in one place (which launch is the command, the wrong
passwords' door, the order of Sill's checks, the code's end, the window the terminal's leaving closes, the words, the
QR code's half blocks), is compiled with the check by build.sh and must make it fail. usage: mutants.py WORKTREE"""
import os, subprocess, sys, tempfile
WT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
F = os.path.join(WT, "Sources/SillMenuBar/TerminalPairing.swift")
MUTANTS = [
    ("the program's own name counts as the flag", "let args = arguments.dropFirst()", "let args = arguments[...]"),
    ("--help starts the app", "if args.contains(\"--help\") || args.contains(\"-h\") { return .help }", ""),
    ("--no-qr ignored", "return .pair(qr: !args.contains(qrOffFlag))", "return .pair(qr: true)"),
    ("three wrong passwords never shut the door", "if wrong >= TerminalPairing.maxWrongPasswords {", "if wrong > 99 {"),
    ("the door shuts after two", "if wrong >= TerminalPairing.maxWrongPasswords {", "if wrong >= TerminalPairing.maxWrongPasswords - 1 {"),
    ("the shut door never opens", "guard let until = shutUntil, now < until else { return nil }", "guard let until = shutUntil else { return nil }"),
    ("a right password keeps the count", "        mutating func rightPassword() {\n            wrong = 0\n", "        mutating func rightPassword() {\n"),
    ("shut for 1 minute", "static let shutFor: Double = 600", "static let shutFor: Double = 60"),
    ("another program is let in", "guard sameUser, isSill else { return .notSill }", "guard sameUser else { return .notSill }"),
    ("another user is let in", "guard sameUser, isSill else { return .notSill }", "guard isSill else { return .notSill }"),
    ("the switch ignored", "guard switchOn else { return .off }", ""),
    ("a shut door takes passwords", "if shutFor != nil { return .shut }", ""),
    ("two terminals at once", "if busy { return .busy }", ""),
    ("no identity still takes a password", "guard identityOK else { return .unavailable }", ""),
    ("the switch checked after the shut door",
     "guard switchOn else { return .off }\n        if shutFor != nil { return .shut }",
     "if shutFor != nil { return .shut }\n        guard switchOn else { return .off }"),
    ("a closed window keeps the terminal waiting", "case .closed: (.cancelled, nil)", "case .closed: nil"),
    ("paired loses the device's name", "case .paired(let name): (.paired, name)", "case .paired: (.paired, nil)"),
    ("the terminal's leaving closes any window", "!windowWasOpen && !ended", "!ended"),
    ("the terminal's leaving never closes the window", "!windowWasOpen && !ended", "false"),
    ("the code ungrouped", "return \"\\(String(c[0..<4])) \\(String(c[4..<8])) \\(String(c[8..<12]))\"", "return code"),
    ("one wrong try left says 1 more tries", "case 1: \"That password isn't right. One more try, then wait 10 minutes.\"", "case -1: \"\""),
    ("the offer forgets Control-C", "Press Control-C to stop; the code then stops working.", "Press Control-C to stop."),
    ("the log shows the pid's tries wrongly", "(\\(left) tr\\(left == 1 ? \"y\" : \"ies\") left)", "(\\(left) tries left)"),
    ("upper and lower halves swapped", "case (true, false): line += \"▀\"\n                case (false, true): line += \"▄\"",
     "case (true, false): line += \"▄\"\n                case (false, true): line += \"▀\""),
    ("no quiet zone", "let size = n + 2 * quiet", "let size = n"),
    ("a ragged matrix drawn", "guard n > 0, modules.allSatisfy({ $0.count == n }) else { return [] }", "guard n > 0 else { return [] }"),
]
caught = 0
for name, old, new in MUTANTS:
    src = open(F).read()
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        mf = os.path.join(t, "TerminalPairing.swift"); open(mf, "w").write(src.replace(old, new, 1))
        exe = os.path.join(t, "c")
        subprocess.run([os.path.join(HERE, "build.sh"), WT, exe, mf], capture_output=True, text=True)
        if not os.path.exists(exe):
            print(f"{name}: did not compile (caught)"); caught += 1; continue
        try:
            r = subprocess.run([exe], capture_output=True, text=True, timeout=120)
            code = r.returncode; out = r.stdout
        except subprocess.TimeoutExpired:
            code = -1; out = "FAIL: timed out"
        if code != 0:
            caught += 1
            failed = [l for l in out.splitlines() if l.startswith("FAIL")]
            print(f"{name}: caught ({failed[0][:90] if failed else f'exit {code}'})")
        else:
            print(f"{name}: NOT CAUGHT")
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
