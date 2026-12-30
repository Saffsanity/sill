"""Mutants of Sources/SillHost/AutoBitrate.swift and AutoBitrates.swift: each changes one rule or number, is compiled with the check by build.sh and must make it fail.
usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
ROOT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
RULE, MANY = "AutoBitrate.swift", "AutoBitrates.swift"
MUTANTS = [
    ("AB1 a least of 1 Mbit/s", "static let least = 750_000", "static let least = 1_000_000"),
    ("AB2 the device's clock believed", "return ageMs == 0 ? rttMs : min(ageMs, rttMs)", "return ageMs == 0 ? rttMs : ageMs"),
    ("AB3 a clock that is behind believed", "return ageMs == 0 ? rttMs : min(ageMs, rttMs)", "return min(ageMs, rttMs)"),
    ("AB4 no picture is no age", "guard ageMs >= 0 else { return nil }", "guard ageMs >= 0 else { return max(0, rttMs) }"),
    ("AB5 the keyframes left out of what fits", "let b = Double(keyframe) * 8 / 4 / bits.squareRoot()", "let b = 0 * Double(keyframe) / bits.squareRoot()"),
    ("AB6 down at the first bad second", "static let down = (bad: 2, of: 3)", "static let down = (bad: 1, of: 3)"),
    ("AB7 2 of 4", "static let down = (bad: 2, of: 3)", "static let down = (bad: 2, of: 4)"),
    ("AB8 2 of 2", "static let down = (bad: 2, of: 3)", "static let down = (bad: 2, of: 2)"),
    ("AB9 late from 150 ms", "static let lateBy = 200, bestMost = 150", "static let lateBy = 150, bestMost = 150"),
    ("AB10 slow from its start is never late", "bestMost = 150", "bestMost = 1500"),
    ("AB11 the best second for good", "bestOver = 60", "bestOver = 600"),
    ("AB12 all of what was carried", "static let fill = 0.8", "static let fill = 1.0"),
    ("AB13 blind, by a fifth", "blind = 0.7", "blind = 0.8"),
    ("AB14 a step of a tenth", "atLeast = 0.8", "atLeast = 0.9"),
    ("AB15 gone from 1.4 times", "static let gone = 1.5", "static let gone = 1.4"),
    ("AB16 gone is slow", "if let read, read > Self.gone * asked { recent = []; dragged = 0; return nil }", ""),
    ("AB17 the keyframes not asked for", "let asked = Double(ran) + Double(load.keyframe) * 8 / 4", "let asked = Double(ran)"),
    ("AB18 1 second to settle", "static let settles = 2", "static let settles = 1"),
    ("AB19 3 more seconds to settle", "settlesMore = 6", "settlesMore = 3"),
    ("AB20 what waits is not waited for", "late || s.link.waiting >= LinkJudge.measureWaiting { unsettled", "late { unsettled"),
    ("AB21 lateness is not waited for", "late || s.link.waiting >= LinkJudge.measureWaiting { unsettled", "s.link.waiting >= LinkJudge.measureWaiting { unsettled"),
    ("AB22 up by a third", "static let up = 1.2", "static let up = 1.33"),
    ("AB23 up every 3 seconds", "calm = 4", "calm = 3"),
    ("AB24 a try after 10", "firstWait = 15", "firstWait = 10"),
    ("AB25 a wait of 8 minutes", "mostWait = 240", "mostWait = 480"),
    ("AB26 all it carried is no try", "nearCarried = 0.9", "nearCarried = 1.0"),
    ("AB27 what failed is no try", "nearFailed = 0.85", "nearFailed = 1.0"),
    ("AB28 a try held after 5", "static let triedFor = 8", "static let triedFor = 5"),
    ("AB29 a still page goes up", "static let used = 0.4", "static let used = 0.1"),
    ("AB30 only full bits go up", "static let used = 0.4", "static let used = 0.6"),
    ("AB31 5 seconds held", "static let mostPause = 3.0", "static let mostPause = 5.0"),
    ("AB32 a hold of a moment", "leastPause = 0.1", "leastPause = 0.0"),
    ("AB33 a try holds nothing", "if near { before = bits }", ""),
    ("AB34 not in motion counts", "guard offered > 0, 3 * offered >= load.fps, s.crossed", "guard offered > 0, s.crossed"),
    ("AB35 gone counts", ", s.crossed, s.link.heard else", ", s.link.heard else"),
    ("AB77 a silent device counts", ", s.crossed, s.link.heard else", ", s.crossed else"),
    ("AB36 lateness is not bad", "let bad = late || LinkJudge.isShort(s.link)", "let bad = LinkJudge.isShort(s.link)"),
    ("AB37 pictures kept back are not", "let bad = late || LinkJudge.isShort(s.link)", "let bad = late"),
    ("AB38 up while another device holds it lower", ", ran >= bits {", " {"),
    ("AB39 down from what it asked, not what ran", "let ran = min(bits, load.running)", "let ran = bits"),
    ("AB40 what failed is forgotten under it", "if Double(bits) >= failed { failed = .infinity }", "failed = .infinity"),
    ("AB41 what failed is never forgotten", "if Double(bits) >= failed { failed = .infinity }", ""),
    ("AB42 what was carried is never forgotten", "if Double(bits) >= carried { carried = .infinity }", ""),
    ("AB43 a failed try keeps the wait", "wait = min(Self.mostWait, wait * 2)", ""),
    ("AB44 a failed try goes to what fits", "if let was = before {", "if let was = before, was < 0 {"),
    ("AB45 over the Quality", "let next = min(top, Int((Double(bits) * Self.up).rounded()))", "let next = Int((Double(bits) * Self.up).rounded())"),
    ("AB46 under the least", "min(top, max(Self.least, Int(min(fit", "min(top, max(0, Int(min(fit"),
    ("AB47 what was bad before a step counts after it", "        bits = new\n        recent = []; good = 0; dragged = 0", "        bits = new\n        good = 0; dragged = 0"),
    ("AB48 good seconds before a step count after it", "        bits = new\n        recent = []; good = 0; dragged = 0", "        bits = new\n        recent = []; dragged = 0"),
    ("AB49 a restart's seconds count", "mutating func restarted() { unsettled = Self.settles; longer = 0 }", "mutating func restarted() {}"),
    ("AB50 a restart waits as a step does", "mutating func restarted() { unsettled = Self.settles; longer = 0 }", "mutating func restarted() { unsettled = Self.settles }"),
    ("AB51 another frame rate starts at the top", "bits = holds ? min(bits, new) : new", "bits = new"),
    ("AB52 another frame rate stays at the old top", "bits = holds ? min(bits, new) : new", "bits = min(bits, new)"),
    ("AB53 nothing goes first at the least", "return pause > 0 ? Move(from: bits, to: bits, why: .least, pause: pause) : nil", "return nil"),
    ("AB68 late at the least says nothing of more", "        failed = Double(ran)\n        guard bits > Self.least else {", "        guard bits > Self.least else {"),
    ("AB69 what failed forgotten without a try", "if before != nil, good >= Self.triedFor {", "if good >= Self.triedFor {"),
    ("AB70 a held try keeps the wait", "            wait = Self.firstWait\n", ""),
    ("AB71 dragging from 40 ms", "dragsBy = 80", "dragsBy = 40"),
    ("AB72 dragging from 160 ms", "dragsBy = 80", "dragsBy = 160"),
    ("AB73 dragging after 3", "dragsFor = 5", "dragsFor = 3"),
    ("AB74 at the Quality too", "(holds && dragged >= Self.dragsFor)", "(dragged >= Self.dragsFor)"),
    ("AB75 up while it drags", "if bad || dragged > 0 {", "if bad {"),
    ("AB76 what dragged before a step counts after it", "recent = []; good = 0; dragged = 0\n        if case", "recent = []; good = 0\n        if case"),
    ("AB54 a step says no hold", "        move.pause = pause\n", ""),
    ("AB55 every second a reading of five", "static let over = 5.0, needed = 0.05", "static let over = 9.0, needed = 0.05"),
    ("AB56 a wait of a moment read", "needed = 0.05", "needed = 0.01"),
    ("AB57 a wait that goes on not counted", "if let o = open, now - o.at > Self.whole {", "if let o = open, now - o.at > 100 {"),
    ("AB58 it is counted twice", "            open = (now, reached)\n        }\n        spells.removeAll", "        }\n        spells.removeAll"),
    ("AB59 nothing crossed counts as slow", "now - $0.ended > Self.over || $0.gone", "now - $0.ended > Self.over"),
    ("AB60 what came is never asked", "if read ?? asked >= asked, let came", "if read ?? asked < 0, let came"),
    ("AB66 what came is always asked", "if read ?? asked >= asked, let came", "if let came"),
    ("AB67 more came than is asked, by that", ", came < asked { read = came }", " { read = came }"),
    ("AB61 pictures in time count too", "let late = (usualMs ?? 0) > AutoBitrate.lateBy && !sizes.isEmpty", "let late = !sizes.isEmpty"),
    ("AB62 the last report alone", "static let reports = 3", "static let reports = 1"),
    ("AB63 the size of every picture there was", "pictures = 120", "pictures = 1200"),
    ("AB64 the least of the last reports", "came.compactMap { $0 }.max().map(kbps)", "came.compactMap { $0 }.min().map(kbps)"),
    ("AB65 a wait begins again with each message", "guard waiting <= 0 else { return }", "guard waiting <= 0 else { open = (now, reached); return }"),
]
DEVICES = [
    ("AD1 one that nobody looks at decides", "looks(id) ? rule?.bits : nil", "rule?.bits"),
    ("AD2 the last one decides", ".reduce(top) { min($0, $1) }", ".reduce(top) { $1 }"),
    ("AD3 the seconds of one that nobody looks at", "guard let known = rules[id], looks(id) else", "guard let known = rules[id] else"),
    ("AD4 another Quality is the same", "$0.bitrate != new.bitrate || $0", "$0"),
    ("AD5 another Resolution is the same", "$0.bitrate != new.bitrate || $0.captureScale != new.captureScale", "$0.bitrate != new.bitrate"),
    ("AD6 another frame rate is another Quality", "$0.bitrate != new.bitrate || $0.captureScale != new.captureScale", "$0 != new"),
    ("AD7 a start's seconds count", "; rules[id]??.restarted()", ""),
    ("AD8 over what another frame rate asks for", "rules[id]??.follow(top: top); ", ""),
    ("AD9 held back beside another device", "{ move?.pause = 0 }", "{}"),
    ("AD10 alone, nothing is held back", "$0 != id && looks($0)", "looks($0)"),
    ("AD11 a device that left stays", "mutating func left(_ id: ID) { rules[id] = nil }", "mutating func left(_ id: ID) { rules[id] = .some(nil) }"),
    ("AD12 nothing streaming forgets", "guard let new else { return }", "guard let new else { quality = nil; return }"),
    ("AD13 on for everyone", "(app && stored) ||", "app ||"),
    ("AD14 the test's variable anywhere", "(testHost && environment[variable] == \"1\")", "environment[variable] == \"1\""),
    ("AD15 on for every test host", "(testHost && environment[variable] == \"1\")", "testHost"),
    ("AD16 the hidden setting for any host", "(app && stored)", "stored"),
]


def main():
    caught = 0
    for file, name, old, new in [(RULE, *m) for m in MUTANTS] + [(MANY, *m) for m in DEVICES]:
        src = open(os.path.join(ROOT, "Sources/SillHost", file), encoding="utf-8").read()
        if src.count(old) != 1:
            print(f"BAD PATTERN {name}: found {src.count(old)} times"); continue
        with tempfile.TemporaryDirectory() as t:
            m = os.path.join(t, file); out = os.path.join(t, "check")
            open(m, "w", encoding="utf-8").write(src.replace(old, new))
            subprocess.run([os.path.join(HERE, "build.sh"), ROOT, out, t], capture_output=True)
            if not os.path.exists(out):
                print(f"did not compile {name}"); continue
            try: r = subprocess.run([out], capture_output=True, text=True, timeout=120)
            except subprocess.TimeoutExpired: r = None
            fails = ["(it never ended)"] if r is None else [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
            ok = r is None or r.returncode != 0
            caught += ok
            print(f"{'caught' if ok else 'MISSED'} {name}" + (f": {fails[0][:110]}" if ok and fails else ""), flush=True)
    print(f"{caught} of {len(MUTANTS) + len(DEVICES)} mutants caught")
    sys.exit(0 if caught == len(MUTANTS) + len(DEVICES) else 1)


if __name__ == "__main__":
    main()
