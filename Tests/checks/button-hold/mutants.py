"""Mutants of ButtonHold.swift (Sources/SillHost): each changes it in one place, is compiled with the check by
build.sh and must make the check fail.
usage: mutants.py WORKTREE"""
import os, subprocess, sys, tempfile
WT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(WT, "Sources/SillHost/ButtonHold.swift")
orig = open(SRC).read()
MUTANTS = [
    # The number.
    ("M1 no hold at all", "package static let minimum = 0.05", "package static let minimum = 0.0"),
    ("M2 a 30 ms hold", "package static let minimum = 0.05", "package static let minimum = 0.03"),
    ("M3 a 100 ms hold", "package static let minimum = 0.05", "package static let minimum = 0.1"),
    # The up.
    ("U1 the up never waits", "                if let at = downAt[button], now < at + ButtonHoldTiming.minimum { return out }\n", ""),
    ("U2 an up exactly at 50 ms still waits", "now < at + ButtonHoldTiming.minimum { return out }", "now <= at + ButtonHoldTiming.minimum { return out }"),
    ("U4 the left's up held by the right's down", "if let at = downAt[button], now < at", "if let at = downAt.values.max(), now < at"),
    # The down.
    ("D1 a down not timed", "            case .down(let button):\n                downAt[button] = now\n            case .other:\n                break\n            }\n            out.append",
     "            case .down:\n                break\n            case .other:\n                break\n            }\n            out.append"),
    ("D2 a down timed from its arrival, not its going out", "    package mutating func take(_ item: Item, _ kind: Kind, now: Double) -> [Item] {\n        waiting.append((item, kind))",
     "    package mutating func take(_ item: Item, _ kind: Kind, now: Double) -> [Item] {\n        if case .down(let b) = kind, !waiting.isEmpty { downAt[b] = now }\n        waiting.append((item, kind))"),
    ("D3 a down waits a frame", "    package mutating func take(_ item: Item, _ kind: Kind, now: Double) -> [Item] {\n        waiting.append((item, kind))\n        return due(now: now)",
     "    package mutating func take(_ item: Item, _ kind: Kind, now: Double) -> [Item] {\n        waiting.append((item, kind))\n        if case .down = kind { return [] }\n        return due(now: now)"),
    ("D4 a move or a key overtakes the up that waits", "        waiting.append((item, kind))\n        return due(now: now)", "        if kind == .other { return [item] }\n        waiting.append((item, kind))\n        return due(now: now)"),
    # When it is due.
    ("N1 never due", "        guard case .up(let button)? = waiting.first?.kind else { return nil }", "        guard case .down(let button)? = waiting.first?.kind else { return nil }"),
    ("N2 due at the down, not 50 ms after", "return downAt[button].map { $0 + ButtonHoldTiming.minimum } ?? -Double.infinity", "return downAt[button].map { $0 } ?? -Double.infinity"),
    # The flush.
    ("F1 the flush leaves them waiting too", "        waiting.removeAll()\n        return out", "        return out"),
    ("F2 a flushed down not timed", "            case .down(let button): downAt[button] = now\n            case .other: break\n            }\n            out.append(item)",
     "            case .down: break\n            case .other: break\n            }\n            out.append(item)"),
    ("F3 a flushed up leaves its down timed", "            case .up(let button): downAt[button] = nil\n            case .down(let button): downAt[button] = now",
     "            case .up: break\n            case .down(let button): downAt[button] = now"),
    ("F4 the flush posts only the first", "            out.append(item)\n        }\n        waiting.removeAll()", "            if out.isEmpty { out.append(item) }\n        }\n        waiting.removeAll()"),
    # What kind 8 is to the rule.
    ("K1 a left down taken for an up", "case .leftDown: return .down(.left)", "case .leftDown: return .up(.left)"),
    ("K2 a left up taken for nothing", "case .leftUp: return .up(.left)", "case .leftUp: return .other"),
    ("K3 a right down taken for a left", "case .rightDown: return .down(.right)", "case .rightDown: return .down(.left)"),
    ("K4 a right up taken for nothing", "case .rightUp: return .up(.right)", "case .rightUp: return .other"),
    ("K5 a move taken for an up", "case .move: return .other", "case .move: return .up(.left)"),
    ("K6 a key taken for a down", "guard case .pointer(let action, _, _) = event else { return .other }", "guard case .pointer(let action, _, _) = event else { return .down(.left) }"),
    # PointerDelta.
    ("P1 truncated, not rounded", "        let r = v.rounded()\n", "        let r = v.rounded(.towardZero)\n"),
    ("P2 the travel the wrong way", "return (whole(to.x) - whole(from.x), whole(to.y) - whole(from.y))", "return (whole(from.x) - whole(to.x), whole(from.y) - whole(to.y))"),
    ("P3 x and y crossed", "return (whole(to.x) - whole(from.x), whole(to.y) - whole(from.y))", "return (whole(to.y) - whole(from.y), whole(to.x) - whole(from.x))"),
    ("P4 the difference rounded, not the positions", "return (whole(to.x) - whole(from.x), whole(to.y) - whole(from.y))", "return (whole(to.x - from.x), whole(to.y - from.y))"),
    ("P5 not a number not guarded", "        guard from.x.isFinite, from.y.isFinite, to.x.isFinite, to.y.isFinite else { return (0, 0) }\n", ""),
    ("P6 no ceiling", "return r >= 1e9 ? 1_000_000_000 : r <= -1e9 ? -1_000_000_000 : Int64(r)", "return r <= -1e9 ? -1_000_000_000 : Int64(r)"),
]
caught = 0
out = os.path.join(WT, ".build", "checks", "button-hold"); os.makedirs(out, exist_ok=True)
for name, old, new in MUTANTS:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        src = os.path.join(t, "ButtonHold.swift"); open(src, "w").write(orig.replace(old, new, 1))
        exe = os.path.join(t, "mutant")
        subprocess.run([os.path.join(HERE, "build.sh"), WT, exe, src], capture_output=True, text=True)
        if not os.path.exists(exe):
            print(f"{name}: did not compile"); continue
        try:
            r = subprocess.run([exe], capture_output=True, text=True, timeout=600)
        except subprocess.TimeoutExpired:
            caught += 1; print(f"{name}: caught (timed out)"); continue
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        if r.returncode != 0:
            caught += 1
            print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
        else:
            print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
