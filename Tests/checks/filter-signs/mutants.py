"""Each mutant of FilterSigns.swift, or of FilterLog.swift and its call in Door.swift, must fail the check (main.swift). The
repository is never changed: a mutant of the rule is compiled from a copy, one of the reading or the door is read from a
copy (SILL_CHECK_ROOT). usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
ROOT = sys.argv[1]
HERE = os.path.dirname(os.path.abspath(__file__))
RULE = "Sources/SillHost/FilterSigns.swift"
LOG = "Sources/SillHost/FilterLog.swift"
DOOR = "Sources/SillHost/Door.swift"
MUTANTS = [
    # the rule
    ("R1 a flow that was handled taken for one not asked", RULE, 'case .unasked: return "when sending a new flow message"', 'case .unasked: return "flow"'),
    ("R2 any reply taken for no answer", RULE, 'case .unanswered: return "received invalid reply"', 'case .unanswered: return "re"'),
    ("R3 any word of a key taken for none", RULE, 'case .noKey: return "failed to retrieve client crypto key"', 'case .noKey: return "crypto key"'),
    ("R4 only in macOS's own case", RULE, "        let m = message.lowercased()\n", "        let m = message\n"),
    ("R5 the first line's failure for every line", RULE, "return Sign.allCases.first { m.contains($0.telling) }", "return Sign.allCases.first"),
    ("R6 each failure counted once", RULE, "counts[s, default: 0] += 1", "counts[s] = 1"),
    ("R7 the lines that tell nothing counted", RULE, "if let s = sign(m) { counts[s, default: 0] += 1 }", "counts[sign(m) ?? .unasked, default: 0] += 1"),
    ("R8 once said as 1 times", RULE, 'let times = n == 1 ? "once" : "\\(n) times"', 'let times = "\\(n) times"'),
    ("R9 a count of none said", RULE, "counts[s].flatMap { $0 > 0 ? s.words($0) : nil }", "counts[s].map { s.words($0) }"),
    ("R10 none found said as found", RULE, "        guard !found.isEmpty else {\n", "        guard found.isEmpty else {\n"),
    ("R11 a log not read said as one with nothing in it", RULE, "        guard case .read(let counts) = reading else {\n", "        guard case .read(let counts) = reading, false else {\n"),
    ("R12 the door not named", RULE, 'return "\\(door): macOS’s own log has its network filter failing inside Sill', 'return "macOS’s own log has its network filter failing inside Sill'),
    ("R13 ten minutes whatever was read", RULE, "has no failure of its network filter inside Sill in the last \\(minutes) minutes", "has no failure of its network filter inside Sill in the last 10 minutes"),
    ("R17 every line of the subsystem asked for", RULE, '"subsystem == %@ AND (" + Sign.allCases.map { _ in "composedMessage CONTAINS[c] %@" }.joined(separator: " OR ") + ")"', '"subsystem == %@"'),
    ("R18 one kind of failure asked for", RULE, 'Sign.allCases.map { _ in "composedMessage CONTAINS[c] %@" }.joined(separator: " OR ")', '"composedMessage CONTAINS[c] %@"'),
    ("R19 only in macOS's own case asked for", RULE, "composedMessage CONTAINS[c] %@", "composedMessage CONTAINS %@"),
    ("R14 the failures in the order they were counted", RULE, "let found = Sign.allCases.compactMap { s in counts[s].flatMap { $0 > 0 ? s.words($0) : nil } }",
     "let found = counts.keys.compactMap { s in counts[s].flatMap { $0 > 0 ? s.words($0) : nil } }.sorted().reversed() as [String]"),
    ("R15 what it means left out", RULE, '            + "Each can hold a connection before the firewall is asked about Sill (issue 314)."', '            + ""'),
    ("R16 another subsystem", RULE, 'package static let subsystem = "com.apple.networkextension"', 'package static let subsystem = "com.apple.network"'),
    # the reading
    ("L1 every process's log asked for", LOG, "try OSLogStore(scope: .currentProcessIdentifier)", "try OSLogStore(scope: .system)"),
    ("L2 every subsystem's lines", LOG, ", matching: FilterSigns.lines)", ")"),
    ("L3 from the log's beginning", LOG, "at: store.position(date: since),", "at: nil,"),
    ("L4 an older run's lines counted", LOG, "in entries where entry.date >= since {", "in entries {"),
    ("L5 a flooding log read to its end", LOG, "                    if messages.count >= most { break }\n", ""),
    ("L6 a line of macOS's log printed", LOG, "                    messages.append(entry.composedMessage)\n", "                    messages.append(entry.composedMessage); print(entry.composedMessage)\n"),
    ("L7 a log not read said as empty", LOG, "            } catch {\n                then(.unreadable)", "            } catch {\n                then(.read([:]))"),
    ("L8 read on the caller's queue", LOG, "        queue.async {\n", "        do {\n"),
    # the door
    ("D1 the log never asked", DOOR, "            FilterLog.read(last: StallRun.span) { print(FilterSigns.line(door: door, $0, minutes: Int(StallRun.span / 60))) }\n", ""),
    ("D2 a minute of it for a run of ten", DOOR, "FilterLog.read(last: StallRun.span) {", "FilterLog.read(last: 60) {"),
    ("D3 asked before the run is said", DOOR, "            print(StallRun.sayLine(door: door, count: stallRun.count, from: DoorPolicy.names(stallRun.from), replacing: replacing))\n            // What macOS's own log",
     "            FilterLog.read(last: StallRun.span) { _ in }\n            print(StallRun.sayLine(door: door, count: stallRun.count, from: DoorPolicy.names(stallRun.from), replacing: replacing))\n            // What macOS's own log"),
]
caught = 0
with tempfile.TemporaryDirectory() as t:
    exe = os.path.join(t, "check")
    def build(rule, to):
        return subprocess.run(["swiftc", "-O", "-package-name", "sill", rule, os.path.join(HERE, "main.swift"), "-o", to], capture_output=True, text=True)
    b = build(os.path.join(ROOT, RULE), exe)
    if b.returncode != 0: sys.exit(f"the check does not compile:\n{b.stderr[:800]}")
    for name, path, old, new in MUTANTS:
        text = open(os.path.join(ROOT, path)).read()
        if text.count(old) != 1:
            print(f"MISSED {name}: pattern found {text.count(old)} times"); continue
        copy = os.path.join(t, "root", path)
        os.makedirs(os.path.dirname(copy), exist_ok=True)
        open(copy, "w").write(text.replace(old, new))
        run, env = exe, dict(os.environ, SILL_CHECK_ROOT=os.path.join(t, "root"))
        if path == RULE:
            run = os.path.join(t, "mutant")
            b = build(copy, run)
            if b.returncode != 0:
                print(f"MISSED {name}: DOES NOT COMPILE\n{b.stderr[:600]}"); os.remove(copy); continue
        r = subprocess.run([run], capture_output=True, text=True, timeout=120, cwd=ROOT, env=env)
        os.remove(copy)
        failed = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
        ok = r.returncode != 0
        caught += ok
        print(f"{'caught' if ok else 'MISSED'} {name}: {len(failed)} failing" + (f", e.g. {failed[0][:110]}" if failed else ""))
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
