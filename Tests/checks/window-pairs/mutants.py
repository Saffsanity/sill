"""Mutants of WindowPairs.swift (Sources/SillHost) and of its use (StreamCoordinator.swift, WindowSizer.swift, which the check
reads as text): each changes one file in one place and must make the check (main.swift) fail. The file it changes in place is
put back after. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "window-pairs")
os.makedirs(OUT, exist_ok=True)
RULE = "Sources/SillHost/WindowPairs.swift"
COORD = "Sources/SillHost/StreamCoordinator.swift"
SIZER = "Sources/SillHost/WindowSizer.swift"
WITH = ["Sources/SillHost/VirtualDesktopApps.swift", "Sources/SillHost/DesktopWindowLedger.swift", "Sources/SillHost/WindowRestore.swift",
        "Sources/StreamProtocol/VirtualDesktopWords.swift"]
MUTANTS = [
    (RULE, "P1 a window taken stays for the others (as before)", "out[i] = free.remove(at: best.at)", "out[i] = free[best.at]"),
    (RULE, "P2 the titles not read", "            guard !sameTitle || windows[w].title", "            guard sameTitle || windows[w].title"),
    (RULE, "P3 no turn by the title", "        for i in titled { choose(i, sameTitle: true) }\n", ""),
    (RULE, "P4 a shade before the real one", "        for i in titled { choose(i, sameTitle: false) }\n", ""),
    (RULE, "P5 the title alone", "        for i in listed.indices { choose(i, sameTitle: false) }\n", ""),
    (RULE, "P6 the last of its frame", "off < best!.off", "off <= best!.off"),
    (RULE, "P7 the first within reach, not the nearest", "best == nil || off < best!.off", "best == nil"),
    (RULE, "P8 any frame", "        return off <= tolerance ? off : nil\n", "        return off\n"),
    (RULE, "P9 the size not looked at", ", abs(a.width - b.width), abs(a.height - b.height))", ")"),
    (RULE, "P10 a tighter reach", "tolerance: CGFloat = 4", "tolerance: CGFloat = 2"),
    (COORD, "P11 the titles not given", "WindowPairs.Seen(frame: rect, title: (info[kCGWindowName as String] as? String) ?? \"\")", "WindowPairs.Seen(frame: rect, title: \"\")"),
    (COORD, "P12 the second look takes the first one's", "windowsOn(bounds, besides: full) ?? []", "windowsOn(bounds) ?? []"),
    (COORD, "P13 its element still there to take", ".filter { a in !known.contains { CFEqual($0.w.element, a.element) } }", ""),
    (SIZER, "P14 one in the Dock among them", "minimized as? Bool == true { return nil }", "minimized as? Bool == true { }"),
]
caught = 0
for path, name, old, new in MUTANTS:
    full = os.path.join(ROOT, path)
    orig = open(full).read()
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    rule = full
    try:
        if path == RULE:
            rule = os.path.join(OUT, "WindowPairs.swift")
            open(rule, "w").write(orig.replace(old, new, 1))
        else:
            rule = os.path.join(ROOT, RULE)
            open(full, "w").write(orig.replace(old, new, 1))
        c = subprocess.run(["swiftc", "-O", "-package-name", "sill", rule, *[os.path.join(ROOT, p) for p in WITH], os.path.join(SP, "main.swift"), "-o", exe],
                           capture_output=True, text=True)
        if c.returncode != 0:
            print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
        try:
            r = subprocess.run([exe], capture_output=True, text=True, timeout=60, cwd=ROOT)
            code, failed = r.returncode, [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        except subprocess.TimeoutExpired:
            code, failed = -9, ["(never ended)"]
    finally:
        if path != RULE: open(full, "w").write(orig)
    if code != 0:
        caught += 1
        print(f"{name}: caught ({failed[0][:150] if failed else 'exit ' + str(code)})")
    else:
        print(f"{name}: NOT CAUGHT")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
