"""Mutants of FullScreenWhere.swift and of the two files that go by it (StreamCoordinator.swift, AppWindows.swift, read as
text): each changes one of them in one place, is compiled with the check (main.swift; DesktopBring.swift,
VirtualDesktopApps.swift, DesktopWindowLedger.swift, WindowPairs.swift and WindowRestore.swift too, unmutated) and must make it fail. A mutant
that does not compile is not counted as caught.
usage: mutants.py [W1 B3 …]   (only those, by their first word)"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "full-screen-where")
os.makedirs(OUT, exist_ok=True)
H = os.path.join(ROOT, "Sources/SillHost")
FILES = {"where": os.path.join(H, "FullScreenWhere.swift")}
for f in ("DesktopBring", "VirtualDesktopApps", "DesktopWindowLedger", "WindowPairs", "WindowRestore"): FILES[f] = os.path.join(H, f + ".swift")   # compiled, never mutated
TEXTS = {"coordinator": os.path.join(H, "StreamCoordinator.swift"), "reach": os.path.join(H, "AppWindows.swift")}   # read as text
MUTANTS = [
    # The way
    ("W1 full screen moved", "where", "guard !fullScreen, let frame", "guard let frame"),
    ("W2 always where it is", "where", "return movable ? .toShown : .cannot", "return .whereItIs"),
    ("W3 moved though there", "where", "let frame, !DesktopWindowLedger.isOn(frame, shown, among: screens) else", "let frame, true else"),
    ("W4 one Sill cannot move, out of sight", "where", "return movable ? .toShown : .cannot", "return movable ? .toShown : .whereItIs"),
    ("W5 one Sill cannot move, moved", "where", "return movable ? .toShown : .cannot", "return .toShown"),
    # How
    ("B1 none asked all the same", "where", "        if a.takesFullScreen(w) == false { return .stayed(.noFullScreen) }\n", ""),
    ("B2 mute taken for none", "where", "if a.takesFullScreen(w) == false {", "if a.takesFullScreen(w) != true {"),
    ("B3 filling", "where", "fill: false, keepsHome: false, on: &a", "fill: true, keepsHome: false, on: &a"),
    ("B4 asked though not moved", "where", "        case .refused, .gone: return back(w, to: was, why: .notMoved, on: &a)", "        case .refused, .gone: break"),
    ("B5 not waited for", "where", "guard a.now() - asked < patience else { break }", "guard a.now() - asked < 0 else { break }"),
    ("B6 waited for though refused", "where", "        if answer != .refused {", "        if true {"),
    ("B7 the answer believed", "where", "                if a.isFullScreen(w) { return .shown(from: was) }", "                if answer == .done || a.isFullScreen(w) { return .shown(from: was) }"),
    ("B8 left there, half done", "where", "        if let now = a.frame(w), !WindowRestore.same(now, was) { _ = a.put(w, at: was) }\n", ""),
    ("B9 no answer taken for no", "where", "why: answer == .noAnswer ? .noAnswer : .didNotGo", "why: .didNotGo"),
    ("B10 back said, not judged", "where", "return WindowRestore.same(at.origin, was.origin) ? .stayed(why) : .left(why, at: at)", "return .stayed(why)"),
    ("B11 no answer given up on", "where", "        if answer != .refused {", "        if answer == .done {"),
    ("B12 closed taken for busy", "where", "return .stayed(a.isListed(w) ? .noAnswer : .gone)", "return .stayed(.noAnswer)"),
    ("B13 waits forever long", "where", "static let patience = 3.0", "static let patience = 30.0"),
    # The outcome and the lines
    ("L1 a refusal said done", "where", "        case .stayed, .left: return .refused", "        case .stayed, .left: return .done"),
    ("L2 no answer said refused", "where", "        case .stayed(.noAnswer), .left(.noAnswer, _): return .noAnswer\n", ""),
    ("L3 the wrong line", "where", "        case .left(let why, let at): return leftLine(app: app, why: why, at: at, on: target, device: device)",
     "        case .left(let why, _): return stayedLine(app: app, why: why, on: target, device: device)"),
    # A test host's said apps
    ("T1 no home", "where", "        if case .shown(let from) = came, target.virtual { homes.brought(id, from: from) }\n", ""),
    ("T2 a monitor's home", "where", "if case .shown(let from) = came, target.virtual {", "if case .shown(let from) = came {"),
    ("T3 stays goes", "where", "        if !stays.contains(w) { fullScreen.insert(w) }", "        fullScreen.insert(w)"),
    ("T4 never out", "where", "full ? (mac.leaveFullScreen(id) ? .done : .refused)", "full ? .done"),
    # The host
    ("H1 the button does not ask", "coordinator", "            if cmd.action == .fullScreen, let outcome = await fullScreenOnShown(w, askedBy: device) { return outcome }\n            return", "            return"),
    ("H2 one brought back does not ask", "coordinator", "        if cmd.action == .fullScreen, let outcome = await fullScreenOnShown(w, askedBy: device) { return outcome }\n        let outcome", "        let outcome"),
    ("H3 while a window shows by itself", "coordinator", "guard !synthetic, active == .desktop, lockAllowed.actsOnWindows, catalog.fullScreen[id] == nil", "guard !synthetic, lockAllowed.actsOnWindows, catalog.fullScreen[id] == nil"),
    ("H4 on the main thread", "coordinator", "await AppReach.run(on: AppReach.picks, { AppReach.fullScreen(ask) })", "AppReach.fullScreen(ask)"),
    ("H5 no home on the Mac", "coordinator", "            if target.virtual, virtualDesktopBounds() != nil { desktopHomes.brought(id, from: from) }\n            // Its Space", "            // Its Space"),
    ("H6 one that did not go comes forward", "reach", "if case .shown = came { _ = forward(", "do { _ = forward("),
    ("H7 full screen out of sight", "reach", "        case .cannot: return .stayed(.notMoved)", "        case .cannot: return nil"),
]
if sys.argv[1:]: MUTANTS = [m for m in MUTANTS if m[0].split()[0] in sys.argv[1:]]
caught = 0
for name, key, old, new in MUTANTS:
    src = open(FILES.get(key) or TEXTS[key]).read()
    n = src.count(old)
    if n != 1:
        print(f"{name}: NOT APPLIED (pattern found {n} times)"); continue
    paths = []
    for k, f in FILES.items():
        text = src.replace(old, new) if k == key else open(f).read()
        p = os.path.join(OUT, "mutant-" + os.path.basename(f))
        open(p, "w").write(text)
        paths.append(p)
    texts = []
    for k, f in TEXTS.items():
        p = os.path.join(OUT, "mutant-text-" + os.path.basename(f))
        open(p, "w").write(src.replace(old, new) if k == key else open(f).read())
        texts.append(p)
    b = subprocess.run(["swiftc", "-O", "-package-name", "sill", *paths, os.path.join(SP, "main.swift"), "-o", os.path.join(OUT, "mutant")],
                       capture_output=True, text=True)
    if b.returncode != 0:
        print(f"{name}: DOES NOT COMPILE\n{b.stderr[:600]}"); continue
    r = subprocess.run([os.path.join(OUT, "mutant"), *texts], capture_output=True, text=True, timeout=300)
    failed = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
    ok = r.returncode != 0
    caught += ok
    print(f"{'caught' if ok else 'MISSED'} {name}: {len(failed)} failing, e.g. {[f[:110] for f in failed[:2]]}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
