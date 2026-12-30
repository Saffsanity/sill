"""Mutants of SourceChange.swift (Sources/SillHost), and of where StreamCoordinator.swift stops for want of a device: each changes it in one place and must make the check (main.swift)
fail. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "source-change")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "Sources/SillHost/SourceChange.swift")
orig = open(SRC).read()
COORD = open(os.path.join(ROOT, "Sources/SillHost/StreamCoordinator.swift")).read()      # read by the check, not compiled
MUTANTS = [
    ("N1 a window's title left out", 'return title.isEmpty ? "\\"\\(a)\\"" : "\\"\\(a) — \\(title)\\""', 'return "\\"\\(a)\\""'),
    ("N2 a window without an app named by nothing", 'let a = app.isEmpty ? "a window" : app', "let a = app"),
    ("N3 the Desktop as \"Desktop\"", 'static let desktop = "the Desktop"', 'static let desktop = "Desktop"'),
    ("L1 the line without why", '"Source: \\(from) → \\(to): \\(words(why))."', '"Source: \\(from) → \\(to)."'),
    ("L2 from and to the other way round", '"Source: \\(from) → \\(to): \\(words(why))."', '"Source: \\(to) → \\(from): \\(words(why))."'),
    ("W1 a device's own request read as its pick", "fromNothing ? \"\\(device) asked for it", "false ? \"\\(device) asked for it"),
    ("W2 a pick without its device", ': "\\(device) picked it"', ': "a device picked it"'),
    ("W3 left the list said as closed", 'case .leftList: "the window left the Mac\'s window list, though it is still open"', 'case .leftList: "the window closed"'),
    ("W4 could not start without what", 'case .couldNotStart(let target): "\\(target) could not start"', 'case .couldNotStart: "it could not start"'),
    ("W6 an app brought forward without the app that did it", '"\\(app) brought it forward after', '"an app brought it forward after'),
    ("W5 the caller left out", 'case .other(let caller): "the host\'s own reason (\\(caller))"', 'case .other: "the host\'s own reason"'),
    ("G1 closed and left the list swapped", "stillOpen ? .leftList : .windowClosed", "stillOpen ? .windowClosed : .leftList"),
    ("G2 every gone window closed", "stillOpen ? .leftList : .windowClosed", ".windowClosed"),
    ("Y1 a path's own reason ignored", "if let set { return set }", ""),
    ("Y2 a failed start logged with the caller's reason", "return now == selecting.target ? selecting.why : .couldNotStart(target: name(selecting.target))", "return selecting.why"),
    ("Y3 a failed start not named", ".couldNotStart(target: name(selecting.target))", ".couldNotStart(target: \"\")"),
    ("Y4 outside a switch said as a failed start", 'guard let selecting else { return .other(caller: "outside a switch") }', 'guard let selecting else { return .couldNotStart(target: "") }'),
    ("B1 the Desktop started again too", "window && nothingStreams && devices > 0", "nothingStreams && devices > 0"),
    ("B2 over what streams already", "window && nothingStreams && devices > 0", "window && devices > 0"),
    ("B3 for nobody", "window && nothingStreams && devices > 0", "window && nothingStreams"),
    ("B4 never", "window && nothingStreams && devices > 0", "false"),
    ("B5 its words another's", 'case .deviceBack: "a device connected as it was being stopped"', 'case .deviceBack: "the last device left"'),
    ("C1 the coordinator does not look again", "        await select(was, why: .deviceBack)\n", ""),
    ("C2 a switch's end stops for whoever is there", "        guard catalog.clientCount == 0 else { return }\n        let was = active\n", "        let was = active\n"),
    ("C3 a device that left again counts", "guard active == .none, catalog.clientCount > 0 else { return }      // something", "guard active == .none else { return }      // something"),
    ("C4 the last device's leaving as it was", "                    await self.stopForNobody()\n                }", "                    if self.active != .none { await self.select(.none, why: .lastDeviceLeft) }\n                }"),
]
caught = 0
for name, old, new in MUTANTS:
    text, whole = (COORD, "coordinator") if name[0] == "C" else (orig, "words")
    if text.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {text.count(old)} times)"); continue
    src = os.path.join(OUT, "SourceChange.swift")
    open(src, "w").write(orig.replace(old, new, 1) if whole == "words" else orig)
    coord = os.path.join(OUT, "StreamCoordinator.swift")
    open(coord, "w").write(COORD.replace(old, new, 1) if whole == "coordinator" else COORD)
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", "-O", src, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    r = subprocess.run([exe, coord], capture_output=True, text=True, timeout=120)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
