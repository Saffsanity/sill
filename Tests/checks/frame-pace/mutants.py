"""Mutants of FramePace.swift (iOSClient): each changes it in one place and must make the check (main.swift) fail.
A mutant that does not compile counts as not caught. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "frame-pace")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "iOSClient/FramePace.swift")
orig = open(SRC).read()
MUTANTS = [
    # What Sill asks the screen for, and for how long
    ("A1 a stream of 60 asks too", "guard let stream, stream > unasked, screen > unasked else { return nil }\n        return Ask(",
     "guard let stream, stream >= unasked, screen > unasked else { return nil }\n        return Ask("),
    ("A2 a screen of 60 asked", "guard let stream, stream > unasked, screen > unasked else { return nil }\n        return Ask(",
     "guard let stream, stream > unasked, screen >= unasked else { return nil }\n        return Ask("),
    ("A3 the stream's rate, not the screen's", "maximum: screen, preferred: screen)", "maximum: min(stream, screen), preferred: min(stream, screen))"),
    ("A4 a least past what the screen has", "Ask(minimum: min(least, screen),", "Ask(minimum: least,"),
    ("A5 60 the least", "    static let least = 80\n", "    static let least = 60\n"),
    ("A6 what is not known asks", "guard let stream, stream > unasked, screen > unasked else { return nil }\n        return Ask(",
     "let stream = stream ?? 120\n        guard stream > unasked, screen > unasked else { return nil }\n        return Ask("),
    ("A7 the screen never rests", "            return now - last < FramePace.linger\n", "            return now >= last\n"),
    ("A8 five seconds after the last frame", "    static let linger = 0.5\n", "    static let linger = 5.0\n"),
    ("A9 let go at once", "    static let linger = 0.5\n", "    static let linger = 0.05\n"),
    ("A10 it moves before any frame", "            guard let last else { return false }\n", "            guard let last else { return true }\n"),
    ("A13 any frame is motion (a caret)", "            if frames.count == FramePace.burst, t - frames[0] <= FramePace.burstTime { last = t }\n", "            last = t\n"),
    ("A14 four frames however far apart", "frames.count == FramePace.burst, t - frames[0] <= FramePace.burstTime", "frames.count == FramePace.burst"),
    ("A15 the first frames never forgotten", "            if frames.count > FramePace.burst { frames.removeFirst() }\n", ""),
    ("A16 the person's hand does not count", "        mutating func input(at t: Double) { last = t }\n", "        mutating func input(at t: Double) {}\n"),
    ("A17 ten a second is motion", "    static let burstTime = 0.15\n", "    static let burstTime = 0.35\n"),
    ("A18 a film of 30 is none", "    static let burstTime = 0.15\n", "    static let burstTime = 0.09\n"),
    ("A19 three frames are enough", "    static let burst = 4\n", "    static let burst = 3\n"),
    ("A11 a coast always in 60 steps", "ask?.preferred ?? unasked }", "unasked }"),
    ("A12 a coast in 120 steps on a stream of 60", "ask?.preferred ?? unasked }", "ask?.preferred ?? 120 }"),
    # The person's hand
    ("M1 a move a little early waits", "        static let early = 0.004\n", "        static let early = 0.0\n"),
    ("M2 twice as many a second", "        static let every = 0.008\n", "        static let every = 0.004\n"),
    ("M3 no more than 100 a second", "        static let every = 0.008\n", "        static let every = 0.010\n"),
    ("M4 a debt without end", "min(max(now, due), now + Self.early) + Self.every", "max(now, due) + Self.every"),
    ("M5 the turn counted from when it went", "min(max(now, due), now + Self.early) + Self.every", "now + Self.every"),
    ("M6 credit from a rest", "min(max(now, due), now + Self.early) + Self.every", "(due.isFinite ? due : now) + Self.every"),
    # Spread
    ("S1 no samples read as 0", "            guard !samples.isEmpty else { return nil }\n", "            guard !samples.isEmpty else { typical = 0; worst = 0; return }\n"),
    ("S2 the mean, not the middle", "typical = Self.tenth(sorted.count % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2)",
     "typical = Self.tenth(samples.reduce(0, +) / Double(samples.count) + Double(mid) * 0)"),
    ("S3 the first sample the worst", "worst = Self.tenth(sorted[sorted.count - 1])", "worst = Self.tenth(samples[0])"),
    ("S4 whole milliseconds", "    static func tenth(_ ms: Double) -> Double { (ms * 10).rounded() / 10 }", "    static func tenth(_ ms: Double) -> Double { ms.rounded() }"),
    ("S5 an even count's upper middle", "(sorted[mid - 1] + sorted[mid]) / 2)", "sorted[mid])"),
    # The counts
    ("C1 a frame waits with no clock", "            if clocked { waiting.append(t) } else { waiting.removeAll() }\n", "            waiting.append(t)\n"),
    ("C2 frames since the tick counted with it", "            let due = waiting.filter { $0 <= tick }\n", "            let due = waiting\n"),
    ("C3 a frame counted at every tick", "            waiting.removeAll { $0 <= tick }\n", ""),
    ("C4 every frame of a tick one picture", "            overtaken += due.count - FramePace.refreshes(due, before: tick, interval: interval)\n",
     "            overtaken += due.count - 1\n"),
    ("C5 a tick of no length counted", "            guard interval > 0 else { return }\n            intervals.append(interval)\n", "            intervals.append(interval)\n"),
    ("C6 never shown counted as shown", "            guard at > 0 else { lost += 1; return }\n", ""),
    ("C7 a replaced frame not dropped", "        mutating func replaced() { lost += 1 }\n", "        mutating func replaced() {}\n"),
    ("C8 decoding from 0", "            decodeMs.append((t - arrived) * 1000)\n", "            decodeMs.append(t * 1000)\n"),
    ("C9 seconds, not milliseconds", "            shownMs.append((at - arrived) * 1000)\n", "            shownMs.append(at - arrived)\n"),
    ("C10 the renderer's word forgotten", "            self.own = own\n", ""),
    ("C11 counts not a second's", "            func perSecond(_ n: Int) -> Int { elapsed > 0 ? Int((Double(n) / elapsed).rounded()) : n }\n",
     "            func perSecond(_ n: Int) -> Int { n }\n"),
    ("C12 asked though it was not", "            if asked { self.asked = true }\n", "            self.asked = true\n"),
    ("C12b never said that it was", "                s.asked = asked\n", ""),
    ("C13 0 overtaken though nothing was counted", "            if !intervals.isEmpty {\n                s.overtaken = overtaken\n",
     "            s.overtaken = overtaken\n            if !intervals.isEmpty {\n"),
    ("C14 a waiting frame lost at the second's end", "            if !intervals.isEmpty { next.waiting = waiting }\n", ""),
    ("C15 frames kept with the clock standing still", "            if !intervals.isEmpty { next.waiting = waiting }\n", "            next.waiting = waiting\n"),
    ("C16 the counts run on", "            self = next\n", ""),
    ("C17 decoded never said", "                s.decoded = perSecond(decoded)\n", ""),
    ("C18 the renderer's drops never said", "                s.dropped = lost\n", ""),
    # iOS's running totals
    ("L1 the totals themselves", "            layerGrew = (Int((Double(f - d) / (t - last.at)).rounded()), d)\n", "            layerGrew = (frames - dropped, dropped)\n"),
    ("L2 the dropped counted as shown", "            layerGrew = (Int((Double(f - d) / (t - last.at)).rounded()), d)\n", "            layerGrew = (Int((Double(f) / (t - last.at)).rounded()), d)\n"),
    ("L3 not by the time between readings", "            layerGrew = (Int((Double(f - d) / (t - last.at)).rounded()), d)\n", "            layerGrew = (f - d, d)\n"),
    ("L4 a layer that starts again believed", "            guard f >= 0, d >= 0, d <= f else { return }\n", "            guard d <= f || f < 0 else { return }\n"),
    ("L5 more dropped than came believed", "            guard f >= 0, d >= 0, d <= f else { return }\n", "            guard f >= 0, d >= 0 else { return }\n"),
    ("L6 a pause between readings averaged", ", t > last.at, t - last.at < 1.5 else { return }\n", ", t > last.at else { return }\n"),
    ("L7 an old second told again", "            layerGrew = nil\n            // Two", "            // Two"),
    ("L8 the totals forgotten each second", "            next.layerTotal = layerTotal\n", ""),
    ("L9 the last reading never kept", "            defer { layerTotal = (frames, dropped, t) }\n", "            if layerTotal == nil { layerTotal = (frames, dropped, t); layerGrew = nil; return }\n"),
    ("L10 silence keeps the last totals", "        mutating func layerSilent() { layerTotal = nil; layerGrew = nil }\n", "        mutating func layerSilent() { layerGrew = nil }\n"),
    # Refreshes, the rate, the line
    ("F1 every frame a refresh of its own", "        return Set(times.map { Int(((tick - $0) / interval).rounded(.down)) }).count\n", "        return times.count\n"),
    ("F2 refreshes shifted by half", "Int(((tick - $0) / interval).rounded(.down))", "Int(((tick - $0) / interval).rounded())"),
    ("F3 the fastest refresh's rate", "        return Int((1 / sorted[sorted.count / 2]).rounded())\n", "        return Int((1 / sorted[0]).rounded())\n"),
    ("F4 a tick of no length in the rate", "        let sorted = intervals.filter { $0 > 0 }.sorted()\n", "        let sorted = intervals.sorted()\n"),
    ("F5 the line never says what was asked", "(asked ? \" (asked)\" : \"\")", "\"\""),
    ("F6 the line names the wrong renderer", "(own ? \"Sill's renderer\" : \"iOS's layer\")", "(own ? \"iOS's layer\" : \"Sill's renderer\")"),
    # Why the Mac streams at fewer
    ("R1 explained though as fast as the screen", "stream > 0, stream < screen else { return nil }", "stream > 0, stream <= screen else { return nil }"),
    ("R2 the setting last", "        if let limit, limit <= stream { return .setting }\n        guard stream == unasked else { return .display }\n        if lowPower { return .lowPower }\n",
     "        guard stream == unasked else { return .display }\n        if lowPower { return .lowPower }\n        if let limit, limit <= stream { return .setting }\n"),
    ("R3 a setting above the rate blamed", "        if let limit, limit <= stream { return .setting }\n", "        if let limit, limit < screen { return .setting }\n"),
    ("R4 a cap of 60 blamed for 75", "        guard stream == unasked else { return .display }\n", ""),
    ("R5 away before Low Power Mode", "        if lowPower { return .lowPower }\n        if away { return .away }\n", "        if away { return .away }\n        if lowPower { return .lowPower }\n"),
    ("R6 the software encoder never named", "        return softwareEncoder ? .softwareEncoder : .display\n", "        return .display\n"),
    ("R7 nothing streams explained", "guard let stream, stream > 0, stream < screen else { return nil }", "guard let stream, stream < screen else { return nil }"),
]
MUTANTS += [
    ("R8 the Mac's word on its setting ignored", "        case \"limit\": return .setting\n", ""),
    ("R9 the Mac's word on its display ignored", "        case \"display\": return .display\n", ""),
    ("R10 the Mac's word on its encoder ignored", "        case \"software\": return .softwareEncoder\n", ""),
    ("R11 a later word taken for the display's", "        default: break\n        }\n        if let limit", "        case nil: break\n        default: return .display\n        }\n        if let limit"),
]
only = sys.argv[1:]
caught = ran = 0
for name, old, new in MUTANTS:
    if only and name.split()[0] not in only: continue
    ran += 1
    n = orig.count(old)
    if n != 1:
        print(f"PATTERN FOUND {n} TIMES  {name}"); continue
    src = os.path.join(OUT, "Mutant.swift")
    open(src, "w").write(orig.replace(old, new))
    exe = os.path.join(OUT, "mutant")
    built = subprocess.run(["swiftc", "-Onone", src, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if built.returncode != 0:
        print(f"DOES NOT COMPILE  {name}: {built.stderr.strip().splitlines()[:2]}"); continue
    try:
        r = subprocess.run([exe], capture_output=True, text=True, timeout=120)
        failed = r.returncode != 0
        first = next((l for l in r.stdout.splitlines() if l.startswith("FAIL")), r.stderr.strip().splitlines()[-1] if r.stderr.strip() else "")
    except subprocess.TimeoutExpired:
        failed, first = True, "timed out"
    caught += failed
    print(f"{'caught' if failed else 'NOT CAUGHT'}  {name}  {first[:120]}")
print(f"{caught} of {ran} mutants caught")
sys.exit(0 if caught == ran else 1)
