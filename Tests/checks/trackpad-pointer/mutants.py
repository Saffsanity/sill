"""Mutants of TrackpadPointer.swift: each changes it in one place and must make the check (main.swift) fail.
usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
WT = sys.argv[1]
src = open(os.path.join(WT, "Sources/SillHost/TrackpadPointer.swift")).read()
MUTANTS = [
    ("the way down by less than the width", "CGFloat(max(-longest, min(longest, dy))) * width", "CGFloat(max(-longest, min(longest, dy))) * width * 0.6"),
    ("by the width of the display it is on", "width: mainWidth > 0 ? mainWidth : display.frame.width)", "width: display.frame.width)"),
    ("no width of its own to fall back on", "width: mainWidth > 0 ? mainWidth : display.frame.width)", "width: mainWidth)"),
    ("the place forgotten at once", "now - last.at < Self.settle", "now - last.at < 0"),
    ("the place kept for good", "now - last.at < Self.settle", "now - last.at < 1e9"),
    ("a clock set back keeps the place", "now >= last.at, ", ""),
    ("the pointer's whole pixels taken", "< Self.near ? last.point : pointer", "< Self.near ? pointer : pointer"),
    ("the Mac's own mouse ignored", "< Self.near ? last.point : pointer", "< Self.near ? last.point : last.point"),
    ("no way onto another display", "if let d = displays.first(where: { $0.frame.contains(p) }) {", "if let d = displays.first(where: { $0.frame.contains(p) }), d == display {"),
    ("a corner: across first always", "abs(step.dx) >= abs(step.dy) ? [across, along] : [along, across]", "true ? [across, along] : [along, across]"),
    ("a corner: along first always", "abs(step.dx) >= abs(step.dy) ? [across, along] : [along, across]", "false ? [across, along] : [along, across]"),
    ("onto the far edge itself", "static let inside: CGFloat = 0.001", "static let inside: CGFloat = 0"),
    ("held a whole point in", "static let inside: CGFloat = 0.001", "static let inside: CGFloat = 1"),
    ("a number that is none moves", "guard dx.isFinite, dy.isFinite else { return .zero }", ""),
    ("no limit to a message", "static let longest: Double = 2", "static let longest: Double = 9"),
    ("the farthest display for a lost pointer", "distance(point, $0.frame) < distance(point, $1.frame)", "distance(point, $0.frame) > distance(point, $1.frame)"),
    ("a press at the device's place", "case .pointer(let action, _, _): return .pointer(action, x: x, y: y)", "case .pointer: return event"),
    ("a scroll at the device's place", "return .scroll(x: x, y: y, dx: dx, dy: dy)", "_ = (dx, dy); return event"),
    ("a movement as a press", "case .nudge: return .pointer(.move, x: x, y: y)", "case .nudge: return .pointer(.leftDown, x: x, y: y)"),
    ("the first display's scale", "rect: display.frame, scale: display.scale)", "rect: display.frame, scale: displays[0].scale)"),
    ("a display with no size taken", "let displays = displays.filter { !$0.frame.isEmpty }", "let displays = displays"),
]
caught = 0
for name, old, new in MUTANTS:
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        exe, mf = os.path.join(t, "c"), os.path.join(t, "TrackpadPointer.swift")
        open(mf, "w").write(src.replace(old, new, 1))
        subprocess.run([os.path.join(HERE, "build.sh"), WT, exe, mf], capture_output=True, text=True)
        if not os.path.exists(exe): print(f"{name}: did not compile"); continue
        r = subprocess.run([exe], capture_output=True, text=True, timeout=300)
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        if r.returncode != 0:
            caught += 1
            print(f"{name}: caught ({failed[0][:110] if failed else f'exit status {r.returncode}'})")
        else:
            print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
