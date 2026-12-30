"""Mutants of Sources/SillHost/AutoFrameRate.swift and AutoFrameRates.swift: each changes one rule or number, is compiled with the check by build.sh and must make
it fail. usage: mutants.py ROOT LINKS (model.py's links.txt)"""
import os, subprocess, sys, tempfile
ROOT, LINKS = sys.argv[1:3]; HERE = os.path.dirname(os.path.abspath(__file__))
F = os.path.join(ROOT, "Sources/SillHost/AutoFrameRate.swift"); G = os.path.join(ROOT, "Sources/SillHost/AutoFrameRates.swift")
MUTANTS = [
    ("AR1 80 steps to 60", "if top == 80 { return [80, 40] }", "if top == 80 { return [80, 60, 40] }"),
    ("AR2 40 on a 60 Hz screen", "let slow = screens.contains { $0 > 0 && $0 < 80 }", "let slow = screens.contains { $0 > 0 && $0 < 60 }"),
    ("AR3 a screen that says nothing counts as slow", "let slow = screens.contains { $0 > 0 && $0 < 80 }", "let slow = screens.contains { $0 < 80 }"),
    ("AR4 a step under 30", "[60, 40, 30].filter", "[60, 40, 30, 24].filter"),
    ("AR5 down after 5 of 8", "static let down = (bad: 6, of: 8)", "static let down = (bad: 5, of: 8)"),
    ("AR6 6 of 9", "static let down = (bad: 6, of: 8)", "static let down = (bad: 6, of: 9)"),
    ("AR7 down after 7", "static let down = (bad: 6, of: 8)", "static let down = (bad: 7, of: 8)"),
    ("AR8 8 of 20", "slow = (bad: 9, of: 20)", "slow = (bad: 8, of: 20)"),
    ("AR9 9 of 21", "slow = (bad: 9, of: 20)", "slow = (bad: 9, of: 21)"),
    ("AR10 no slow way down", "late >= Self.down.bad || slow >= Self.slow.bad", "late >= Self.down.bad"),
    ("AR11 a try goes back at the first bad second", "tried = (bad: 2, of: 3)", "tried = (bad: 1, of: 3)"),
    ("AR12 a try looks at 2 seconds", "tried = (bad: 2, of: 3)", "tried = (bad: 2, of: 2)"),
    ("AR13 late from 150 ms", "static let lateBy = 200", "static let lateBy = 150"),
    ("AR14 a slow start is never late", "bestMost = 150", "bestMost = 1500"),
    ("AR15 the best second for good", "bestOver = 60", "bestOver = 6000"),
    ("AR16 1 second to settle", "static let settles = 2", "static let settles = 1"),
    ("AR17 room after 10 good seconds", "static let withRoom = 15", "static let withRoom = 10"),
    ("AR18 the first wait 20", "firstWait = 30", "firstWait = 20"),
    ("AR19 a wait up to 8 minutes", "mostWait = 240", "mostWait = 480"),
    ("AR20 no room kept free", "spare = 0.2", "spare = 0.0"),
    ("AR21 a try over after 5 seconds", "static let triedFor = 10", "static let triedFor = 5"),
    ("AR22 a still try for good", "triedMost = 60", "triedMost = 6000"),
    ("AR23 a keyframe that is hardly late read", "worstMs > usualMs + 5", "worstMs > usualMs + 4"),
    ("AR24 the quality at 60 whatever the rate", "Double(bitrate) * Double(rate) / 60 +", "Double(bitrate) +"),
    ("AR25 the keyframes' bytes left out", " + Double(keyframe) * 8 / 4)", ")"),
    ("AR26 another quality changes nothing", "if let old = self.load, old.bitrate != load.bitrate { otherQuality() }", ""),
    ("AR27 a step's first seconds count", "if since <= Self.settles, !trying { return nil }", ""),
    ("AR28 a try's first seconds do not", "if since <= Self.settles, !trying { return nil }", "if since <= Self.settles { return nil }"),
    ("AR29 any second counts as in motion", "if 2 * offered >= rate { inMotion += 1 }", "inMotion += 1"),
    ("AR30 a failed try keeps the wait", "                failedAt = shown ?? 0\n                wait = min(Self.mostWait, wait * 2)\n", "                failedAt = shown ?? 0\n"),
    ("AR31 a wrong reading brings try after try", "failedAt = shown ?? 0", "failedAt = 0"),
    ("AR32 a doubled wait for good", "if rose, since >= Self.mostWait { wait = Self.firstWait; failedAt = 0 }", ""),
    ("AR33 a step down soon after one up keeps the wait", "if let up = sinceUp, up < 60 { wait = min(Self.mostWait, wait * 2) }", ""),
    ("AR34 the next rate, not half", "2 * steps[$0] <= rate", "steps[$0] <= rate"),
    ("AR35 up again before the last step was in motion", "guard at > 0, !trying, !rose || inMotion >= Self.triedFor else", "guard at > 0, !trying else"),
    ("AR36 two steps up at once", "let move = step(to: at - 1, why)", "let move = step(to: max(0, at - 2), why)"),
    ("AR37 up without a wait", "guard good >= Self.withRoom, room || good >= wait else", "guard good >= Self.withRoom else"),
    ("AR38 the keyframes never heard", "guard good >= Self.withRoom, room || good >= wait else", "guard good >= wait else"),
    ("AR39 a restart's seconds count", "mutating func restarted() { unsettled = Self.settles }", "mutating func restarted() {}"),
    ("AR40 another display starts it at the top", "at = at == 0 ? 0 : new.firstIndex { $0 <= was } ?? new.count - 1", "at = 0"),
    ("AR41 the step kept, not the rate", "at = at == 0 ? 0 : new.firstIndex { $0 <= was } ?? new.count - 1", "at = min(at, new.count - 1)"),
    ("AR42 bad where no lower rate would send fewer", "guard at == steps.count - 1 || offered > (steps.last ?? 0) else { return false }", ""),
    ("AR53 the lowest rate is always good", "guard at == steps.count - 1 || offered", "guard offered"),
    ("AR43 pictures kept back are nothing", "if LinkJudge.isShort(s.link) { return true }", ""),
    ("AR44 the fastest keyframe decides alone", "readings.sorted()[readings.count - 2]", "readings.max()!"),
    ("AR45 what was bad before a step counts after it", "        recent = []; since = 0; good = 0; inMotion = 0;", "        since = 0; good = 0; inMotion = 0;"),
    ("AR46 a bad second does not start the good ones again", "good = bad ? 0 : good + 1", "good = bad ? good : good + 1"),
    ("AR47 a restart forgets the bad seconds", "mutating func restarted() { unsettled = Self.settles }", "mutating func restarted() { unsettled = Self.settles; recent = [] }"),
    ("AR48 held at the top too", "at == 0 ? nil : steps[at]", "steps[at]"),
    ("AR51 the device's clock believed", "return ageMs == 0 ? rttMs : min(ageMs, rttMs)", "return ageMs == 0 ? rttMs : ageMs"),
    ("AR52 a clock that is behind believed", "return ageMs == 0 ? rttMs : min(ageMs, rttMs)", "return min(ageMs, rttMs)"),
    ("AR49 another quality goes to the top", "recent = []; good = 0; trying = false; rose = false; wait", "at = 0; recent = []; good = 0; trying = false; rose = false; wait"),
    ("AR50 the steps under 30 of a slower top", "$0 < top && ", "$0 <= top && "),
    # AutoFrameRates: which devices, and when.
    ("AR60 a device that did not ask has a rule", "guard automatic else { entries[id] = nil; return }", ""),
    ("AR61 a rate picked keeps the rule", "guard automatic else { entries[id] = nil; return }", "guard automatic else { return }"),
    ("AR62 a turn starts it again", "if entries[id]?.ask != ask { entries[id]", "do { entries[id]"),
    ("AR63 another top keeps the rule", "if entries[id]?.ask != ask { entries[id]", "if entries[id] == nil { entries[id]"),
    ("AR64 the Mac's own Frame Rate is not heard", "mutating func limitChanged() { for id in entries.keys { entries[id]?.rule = nil } }", "mutating func limitChanged() {}"),
    ("AR65 one that left stays", "mutating func left(_ id: ID) { entries[id] = nil }", "mutating func left(_ id: ID) {}"),
    ("AR66 a step in the middle of a restart", "streams && !changing && !recording && watched", "streams && !recording && watched"),
    ("AR67 a step while a device records", "streams && !changing && !recording && watched", "streams && !changing && watched"),
    ("AR68 a step nobody sees", "streams && !changing && !recording && watched", "streams && !changing && !recording"),
    ("AR69 a step of a still", "streams && !changing && !recording && watched", "!changing && !recording && watched"),
    ("AR70 the seconds after such a moment count", "guard now.counts else { entries[id]?.rule?.restarted(); return nil }", "guard now.counts else { return nil }"),
    ("AR71 another display is not followed", "else { entries[id]?.rule?.follow(steps) }", ""),
    ("AR72 any restart is not heard", "mutating func restarted() { for id in entries.keys { entries[id]?.rule?.restarted() } }", "mutating func restarted() {}"),
    ("AR73 more than it asks", "min(ask, entries[id]?.rule?.held ?? ask)", "entries[id]?.rule?.held ?? ask"),
    ("AR74 held whatever the rule says", "entries.values.contains { $0.rule?.held != nil }", "!entries.isEmpty"),
]
caught = 0
for name, old, new in MUTANTS:
    path, at = (G, 4) if int(name.split()[0][2:]) >= 60 else (F, 3)
    src = open(path).read()
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        mf = os.path.join(t, os.path.basename(path)); open(mf, "w").write(src.replace(old, new, 1))
        exe = os.path.join(t, "c")
        subprocess.run([os.path.join(HERE, "build.sh"), ROOT, exe] + ([mf] if at == 3 else [F, mf]), capture_output=True, text=True)
        if not os.path.exists(exe): print(f"{name}: did not compile"); continue
        try:
            r = subprocess.run([exe, HERE, LINKS], capture_output=True, text=True, timeout=60)
            failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
            bad, why = r.returncode != 0, failed[0][:100] if failed else f"exit status {r.returncode}"
        except subprocess.TimeoutExpired:
            bad, why = True, "never ended"
        caught += bad
        print(f"{name}: caught ({why})" if bad else f"{name}: NOT CAUGHT")
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
