"""Mutants of FramePace.swift and FrameCushion.swift (iOSClient): each changes it in one place and must make the check (main.swift) fail.
A mutant that does not compile counts as not caught. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "frame-pace")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "iOSClient/FramePace.swift")
orig = open(SRC).read()
SRC2 = os.path.join(ROOT, "iOSClient/FrameCushion.swift")
orig2 = open(SRC2).read()
MUTANTS = [
    # What Sill asks the screen for, and for how long
    ("A1 no slower rate, always the fastest", "return step.map(Ask.only) ?? full\n", "_ = step; return full\n"),
    ("A2 a screen of 60 asked", "screen > unasked ? Ask(minimum", "screen >= unasked ? Ask(minimum"),
    ("A4 a least past what the screen has", "Ask(minimum: min(least, screen),", "Ask(minimum: least,"),
    ("A5 60 the least", "    static let least = 80\n", "    static let least = 60\n"),
    ("A6 what is not known asks", "guard let stream, stream > 0, let full = full(screen: screen) else { return nil }", "let stream = stream ?? 120\n        guard stream > 0, let full = full(screen: screen) else { return nil }"),
    ("A20 the nearest rate, whether it fits or not", "$0 < screen && $0 % stream == 0 }", "$0 < screen && $0 >= stream }"),
    ("A21 a rate the screen cannot show", " && (screen == 120 || screen % $0 == 0)", ""),
    ("A24 no 80", "40, 48, 60, 80, 120]", "40, 48, 60, 120]"),
    ("A25 an 80 on an iPad", "padSteps = [24, 30, 40, 60, 120]", "padSteps = [24, 30, 40, 60, 80, 120]"),
    ("A26 a range where it is the stream's own rate", "Ask(minimum: step, maximum: step", "Ask(minimum: step, maximum: 120"),
    ("A27 a stream of 10 held at 10", "first { $0 >= slowest && $0 < screen", "first { $0 < screen"),
    ("A28 a film held at 10", "static let slowest = 24", "static let slowest = 10"),
    ("A8 five seconds after the last frame", "    static let linger = 0.5\n", "    static let linger = 5.0\n"),
    ("A9 let go at once", "    static let linger = 0.5\n", "    static let linger = 0.05\n"),
    ("A14 four frames however far apart", "span(FramePace.burst) <= FramePace.burstTime", "span(FramePace.burst) < .infinity"),
    ("A17 ten a second is motion", "    static let burstTime = 0.15\n", "    static let burstTime = 0.35\n"),
    ("A18 a film of 30 is none", "    static let burstTime = 0.15\n", "    static let burstTime = 0.09\n"),
    ("A19 three frames are enough", "    static let burst = 4\n", "    static let burst = 2\n"),
    ("A11 a coast always in 60 steps", "return unasked % ask.preferred == 0 ? unasked : screen", "return unasked"),
    ("A12 a coast in 120 steps with nothing asked", "phone: phone) else { return unasked }", "phone: phone) else { return 120 }"),
    ("A29 a coast at a film's 30", "return unasked % ask.preferred == 0 ? unasked : screen", "return ask.preferred"),
    # The screen after the pictures that arrive (2026-12-27)
    ("F1 a touch at the picture's rate", "            if hand { return full }\n", ""),
    ("F2 a touch that only starts the stream's rate", "            if hand { return full }\n", "            if hand { return top }\n"),
    ("F3 the hand forgotten between two strokes", "static let handLinger = 1.0", "static let handLinger = 0.3"),
    ("F4 the full rate never let go", "            if hand, now - handAt >= Self.handLinger { hand = false }\n", ""),
    ("F5 the time of the first touch alone", "            handAt = max(handAt, t)\n", "            if !hand { handAt = t }\n"),
    ("F6 a touch a frame later", "            return !hand\n", "            return false\n"),
    ("F7 never down for a film", "$0 >= FramePace.slowest && $0 < most && rate", "$0 >= FramePace.slowest && $0 < 0 && rate"),
    ("F8 down at once", "static let hold = 1.0", "static let hold = 0.1"),
    ("F9 down only after five seconds", "static let hold = 1.0", "static let hold = 5.0"),
    ("F10 a film of 25 at 30", "rate >= Double($0) * 0.95 && ", ""),
    ("F11 a film of 25 at 24", "rate <= Double($0) * 1.02", "rate <= Double($0) * 1.08"),
    ("F11b a film that loses a frame now and then not known for one", "rate >= Double($0) * 0.95 &&", "rate >= Double($0) * 0.99 &&"),
    ("F12 clumps taken for a film", "rate <= Double($0) * 1.02", "rate <= Double($0) * 1.5"),
    ("F13 up only when the picture stood still", "return span(9) < 8 / Double(step) * 0.85", "return false"),
    ("F14 up a second late", "return span(9) < 8 / Double(step) * 0.85", "return span(9) < 8 / Double(step) * 0.5"),
    ("F15 up for the Mac's own unevenness", "return span(9) < 8 / Double(step) * 0.85", "return span(9) < 8 / Double(step) * 0.97"),
    ("F18 a spinner's clumps again and again", "                            if o.1 == 0 { clumps = true }\n", ""),
    ("F19 a clump never forgotten", "            if let last = times.last, t - last >= 1 { clumps = false }\n", ""),
    ("F20 a trickle holds the screen", "guard last.count > Self.few, let first", "guard last.count > 2, let first"),
    ("F21 at rest it never rests", "                if now - (times.last ?? -.infinity) >= FramePace.linger {\n", "                if now < -1 {\n"),
    ("F22 asked at rest with nobody watching", "guard watched, let lowest = steps.first else { return nil }", "guard let lowest = steps.first else { return nil }"),
    ("F23 watched, iOS held at the lowest", "Ask(minimum: lowest, maximum: full.maximum,", "Ask(minimum: lowest, maximum: lowest,"),
    ("F24 watched, always 10", "preferred: steps.first { $0 >= count } ?? lowest)", "preferred: lowest)"),
    ("F25 another stream at the old one's step", "            if step != nil { step = most }\n", ""),
    ("F26 the frame test's ask followed", "steps = top == nil || !follows ? [] :", "steps = top == nil ? [] :"),
    ("F27 the fastest of the second forgotten", "($0.since, max($0.step, does))", "($0.since, min($0.step, does))"),
    ("F28 a step that did again does not start the second anew", "                    if does == step {\n                        other = nil\n", "                    if does == step {\n"),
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
    ("T1 the wait before its time forgotten", " + given.ahead / Double(given.timed)) * 1000", ") * 1000"),
    ("T2 iOS's lateness forgotten", "((late - before) / Double(f - d) + ", "("),
    ("T3 over the dropped too", "((late - before) / Double(f - d)", "((late - before) / Double(f)"),
    ("T4 a frame with no time overlooked", ", given.untimed == 0 else", " else"),
    ("T5 the seconds before still in it", "defer { layerTotal = (frames, dropped, late, t); given = (0, 0, 0) }", "defer { layerTotal = (frames, dropped, late, t) }"),
    ("T6 lost at the second's end", "            next.given = given\n", ""),
    ("T8 iOS's total from 0 again taken", "late >= before, ", ""),
    ("T9 never said", "                s.toShownMean = layerTook\n", ""),
    ("T10 not on the line", " + (toShownMean.map { \" in \\($0) ms on average\" } ?? \"\")", ""),
    ("T11 a time before it came", "given.ahead += max(0, ahead)", "given.ahead += ahead"),
    ("C10 the renderer's word forgotten", "            self.own = own\n", ""),
    ("C11 counts not a second's", "            func perSecond(_ n: Int) -> Int { elapsed > 0 ? Int((Double(n) / elapsed).rounded()) : n }\n",
     "            func perSecond(_ n: Int) -> Int { n }\n"),
    ("C12 what was asked before kept", "            self.asked = asked\n", "            if let asked { self.asked = asked }\n"),
    ("C12b never said that it was", "                s.asked = asked\n", ""),
    ("C12c raised never said", "                s.raised = raised\n", ""),
    ("C12d raised once, raised for good", "            self.raised = raised\n", "            self.raised = self.raised || raised\n"),
    ("C13 0 overtaken though nothing was counted", "            if !intervals.isEmpty {\n                s.even = even\n                s.overtaken = overtaken + (cushioned ? even.unseen : 0)\n",
     "            s.overtaken = overtaken\n            if !intervals.isEmpty {\n                s.even = even\n"),
    ("C14 a waiting frame lost at the second's end", "            if !intervals.isEmpty { next.waiting = waiting }\n", ""),
    ("C15 frames kept with the clock standing still", "            if !intervals.isEmpty { next.waiting = waiting }\n", "            next.waiting = waiting\n"),
    ("C16 the counts run on", "            self = next\n", ""),
    ("C17 decoded never said", "                s.decoded = perSecond(decoded)\n", ""),
    ("C18 the renderer's drops never said", "                s.dropped = lost\n", ""),
    ("C19 the cushion's own count of the overtaken left out", "overtaken + (cushioned ? even.unseen : 0)", "overtaken"),
    ("C20 counted twice without the cushion", "overtaken + (cushioned ? even.unseen : 0)", "overtaken + even.unseen"),
    ("C21 the run forgotten at the second's end", "            next.evenness = evenness\n", ""),
    ("C22 evenness said with no refreshes", "            if !intervals.isEmpty {\n                s.even = even\n", "            s.even = even\n            if !intervals.isEmpty {\n"),
    ("C23 the line never says what the Mac skipped", "(even.macs > 0 ? ", "(even.macs > 1000 ? "),
    # iOS's running totals
    ("L1 the totals themselves", "            layerGrew = (Int((Double(f - d) / (t - last.at)).rounded()), d)\n", "            layerGrew = (frames - dropped, dropped)\n"),
    ("L2 the dropped counted as shown", "            layerGrew = (Int((Double(f - d) / (t - last.at)).rounded()), d)\n", "            layerGrew = (Int((Double(f) / (t - last.at)).rounded()), d)\n"),
    ("L3 not by the time between readings", "            layerGrew = (Int((Double(f - d) / (t - last.at)).rounded()), d)\n", "            layerGrew = (f - d, d)\n"),
    ("L4 a layer that starts again believed", "            guard f >= 0, d >= 0, d <= f else { return }\n", "            guard d <= f || f < 0 else { return }\n"),
    ("L5 more dropped than came believed", "            guard f >= 0, d >= 0, d <= f else { return }\n", "            guard f >= 0, d >= 0 else { return }\n"),
    ("L6 a pause between readings averaged", ", t > last.at, t - last.at < 1.5 else { return }\n", ", t > last.at else { return }\n"),
    ("L7 an old second told again", "            layerGrew = nil\n            layerTook = nil\n", "            layerTook = nil\n"),
    ("L8 the totals forgotten each second", "            next.layerTotal = layerTotal\n", ""),
    ("L9 the last reading never kept", "            defer { layerTotal = (frames, dropped, late, t); given = (0, 0, 0) }\n", "            if layerTotal == nil { layerTotal = (frames, dropped, late, t); layerGrew = nil; return }\n"),
    ("L10 silence keeps the last totals", "        mutating func layerSilent() { layerTotal = nil; layerGrew = nil }\n", "        mutating func layerSilent() { layerGrew = nil }\n"),
    # Refreshes, the rate, the line
    ("F1 every frame a refresh of its own", "        return Set(times.map { Int(((tick - $0) / interval).rounded(.down)) }).count\n", "        return times.count\n"),
    ("F2 refreshes shifted by half", "Int(((tick - $0) / interval).rounded(.down))", "Int(((tick - $0) / interval).rounded())"),
    ("F3 the fastest refresh's rate", "        return Int((1 / sorted[sorted.count / 2]).rounded())\n", "        return Int((1 / sorted[0]).rounded())\n"),
    ("F4 a tick of no length in the rate", "        let sorted = intervals.filter { $0 > 0 }.sorted()\n", "        let sorted = intervals.sorted()\n"),
    ("F5 the line never says what was asked", "(asked.map { \" (asked for \\($0))\" } ?? \"\")", "\"\""),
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
# FrameCushion.swift: the refreshes, how evenly they were filled, the cushion.
MUTANTS += [
    ("I1 121 shown on a screen of 120", "min(layer.shown, FramePace.rate(intervals).map { max($0, quicker) } ?? .max)", "layer.shown"),
    ("I3 the count cut to the slower rate in the second of a change", ".map { max($0, quicker) } ?? .max", " ?? .max"),
    ("I4 the slower of the two", "quicker = max(quicker, asked, before)", "quicker = min(asked, before)"),
    ("I2 Even Motion's lead not in the line", "            if let lead { parts.append(\"Even Motion \\(lead) ms\") }\n", ""),
]
CUSHION = [
    ("G1 the refresh before", ".rounded(.up) * interval", ".rounded(.down) * interval"),
    ("G2 a frame on a refresh waits for the next", "(t - tick - 1e-6)", "(t - tick + 1e-6)"),
    ("E1 the refresh a frame is on counted as a repeat", "second.repeats += max(0, steps - each)", "second.repeats += steps"),
    ("E2 every repeat the Mac's", "second.macs += min(max(0, steps - each), max(0, Int((apart / interval).rounded()) - each))", "second.macs += max(0, steps - each)"),
    ("E3 more blamed on the Mac than was repeated", "second.macs += min(max(0, steps - each), max(0, Int((apart / interval).rounded()) - each))", "second.macs += max(0, Int((apart / interval).rounded()) - each)"),
    ("E4 none the Mac's", "            second.macs += min(max(0, steps - each), max(0, Int((apart / interval).rounded()) - each))\n", ""),
    ("E5 a frame never shown not counted", "guard steps > 0 else { second.unseen += 1; return }", "guard steps > 0 else { return }"),
    ("E6 a still picture repeats", "guard apart >= 0, apart <= Self.still else { last = (refresh, stamp); made = []; return }", "guard apart >= 0 else { last = (refresh, stamp); made = []; return }"),
    ("E7 a clock set back believed", "guard apart >= 0, apart <= Self.still else", "guard apart <= Self.still else"),
    ("E8 a film of 60 repeats", "            guard runs else { return }\n", ""),
    ("E9 half the stream's rate is its rate", "< period * 1.5\n", "< period * 2.5\n"),
    ("E18 a refresh each, whatever the stream", "each = Self.share(period / interval)", "each = 1"),
    ("E20 90 on 120 a repeat every third frame", "Int((apart + 0.2).rounded())", "Int(apart.rounded())"),
    ("E21 a hitch no repeat, 75 on 80", "Int((apart + 0.2).rounded())", "Int(apart.rounded(.up))"),
    ("E19 the stream's rate ignored", "let period = max(interval, period ?? interval)", "let period = max(interval, 0 * (period ?? 0))"),
    ("E10 counted from the first frames", "made.count == Self.run && made.sorted()[Self.run / 2]", "!made.isEmpty && made.sorted()[made.count / 2]"),
    ("E11 the run begins again after a still picture as if it never stopped", "last = (refresh, stamp); made = []; return }", "last = (refresh, stamp); return }"),
    ("E12 the shortest, not the longest", "max(second.longest ?? 0,", "min(second.longest ?? 1e9,"),
    ("E13 the held never counted", "            if held { second.held += 1 }\n", ""),
    ("E14 the second never starts again", "            defer { second = Even() }\n", ""),
    ("E15 a stall taken for a still picture", "static let still = 0.25", "static let still = 0.05"),
    ("E16 a frame with no stamp counted", ", refresh.isFinite, stamp.isFinite else { return }", " else { return }"),
    ("E17 the times between frames never forgotten", "            if made.count > Self.run { made.removeFirst() }\n", ""),
    ("K1 a frame waits two refreshes", "min(next, own + grid.interval)", "next"),
    ("K2 none ever held", "refresh = max(own, min(next, own + grid.interval))", "refresh = own"),
    ("K3 every frame held", "refresh = max(own, min(next, own + grid.interval))", "refresh = own + grid.interval"),
    ("K6 for the same refresh as the last", "let wanted = place + step", "let wanted = place"),
    ("K7 the first after a still picture waits for its time", "own - $0 < step + half } ?? false", "own - $0 < step + half } ?? true"),
    ("K8 a frame after a gap timed", "own - $0 < step + half", "own - $0 < step * 1e9"),
    ("K9 a time before the last one's", "lastAt = max(even ? refresh - FramePace.slot(grid.interval) : arrived, lastAt + 1e-5)", "lastAt = even ? refresh - FramePace.slot(grid.interval) : arrived"),
    ("K10 on the refresh before", "even ? refresh - FramePace.slot(grid.interval) : arrived", "even ? refresh - 1.5 * grid.interval : arrived"),
    ("K11 the held one not said", "once: !even, held: refresh > own + half)", "once: !even)"),
    ("K12 decoding takes no time", "refresh(from: arrived + lead)", "refresh(from: arrived)"),
    ("K13 the lead asked for ignored", "refresh(from: arrived + lead)", "refresh(from: arrived + FramePace.ready)"),
    ("K14 one that goes at once waits for its refresh", "even ? refresh - FramePace.slot(grid.interval) : arrived", "refresh - FramePace.slot(grid.interval)"),
    ("K15 the stream's rate ignored", "(period ?? grid.interval) / grid.interval)", "grid.interval / grid.interval)"),
    ("K16 75 taken for 60: whole refreshes always", "abs(apart - apart.rounded()) < 0.02", "abs(apart - apart.rounded()) < 0.6"),
    ("K17 the parts of a refresh never kept", "place = whole || refresh != next ? refresh : wanted", "place = refresh"),
    ("K18 a whole rate drifts with the ticks", "place = whole || refresh != next ? refresh : wanted", "place = refresh != next ? refresh : wanted"),
    ("K19 the refresh after the wanted one", "wanted - 0.4 * grid.interval", "wanted"),
    ("K20 a change of the rate puts two on one refresh", "wanted - 0.4 * grid.interval", "wanted - 0.5 * grid.interval"),
    ("K21 half a refresh of 60 before it", "min(interval, 1.0 / 120) / 2", "interval / 2"),
    ("K22 on a faster screen as on 120", "min(interval, 1.0 / 120) / 2", "1.0 / 240"),
    ("K23 a stream faster than the screen skips none", "let apart = max(1, ", "let apart = max(0, "),
    ("K24 the place of a frame after a gap forgotten", "                place = own\n", ""),
    # How long before its refresh
    ("D1 no half refresh over the decoding", ".rounded(.up))) + 1 }", ".rounded(.up))) }"),
    ("D2 rounded down", "- 1e-6).rounded(.up)", "- 1e-6).rounded(.down)"),
    ("D3 a refresh over the decoding", ".rounded(.up))) + 1 }", ".rounded(.up))) + 2 }"),
    ("D4 one refresh before anything is measured", "static let unmeasured = 4", "static let unmeasured = 2"),
    ("D5 no most", "Double(min(Self.most, steps + extra)) * half", "Double(steps + extra) * half"),
    ("D6 four refreshes the most", "static let most = 6", "static let most = 8"),
    ("D7 whatever the screen, half its refresh", "            let half = FramePace.slot(interval)\n            let steps", "            let half = interval / 2\n            let steps"),
    ("D8 slower only after three", "guard let now = decode, time < now else { decode = time;", "guard let now = decode else { decode = time;"),
    ("D9 quicker at once", "static let calm = 3", "static let calm = 1"),
    ("D10 a little quicker counts", "static let room = 0.001", "static let room = 0.0"),
    ("D11 three in all, not running", "guard time < now - Self.room else { quicker = []; return }", "guard time < now - Self.room else { return }"),
    ("D12 the quickest of the three", "decode = quicker.max()", "decode = quicker.min()"),
    ("D13 no time a reading", "            guard time > 0, time.isFinite else { return }\n", ""),
    ("D14 what was lost never counted", "lost += max(0, n - shared - sharedBefore)", "lost += 0"),
    ("D15 a burst blamed on the lead", "n - shared - sharedBefore", "n - sharedBefore"),
    ("D16 the burst of the second before blamed", "n - shared - sharedBefore", "n - shared"),
    ("D17 one lost now and then raises it", "if lost >= Self.short { extra = min(Self.raises, extra + 1) } else if seconds < Self.window { return }",
     "if lost >= Self.short { extra = min(Self.raises, extra + 1) } else { return }"),
    ("D18 raised without end", "min(Self.raises, extra + 1)", "extra + 1"),
    ("D19 a dozen lost, not six", "static let short = 6", "static let short = 12"),
    ("D20 another size keeps the time", "sameSize ? Self(decode) : Self()", "Self(decode)"),
    ("D21 the warmth changes nothing", "{ self = sameSize ? Self(decode) : Self() }", "{ if !sameSize { self = Self() } }"),
    ("D22 the decoder's start counted", "static let starting = 4", "static let starting = 0"),
    ("D23 the middle, not the quicker quarter", "sorted[sorted.count / 4]", "sorted[sorted.count / 2]"),
    # The switch
    ("W1 off unless turned on", "static let defaultOn = true", "static let defaultOn = false"),
    ("W2 on a screen of 60 too", "screen > FramePace.unasked }", "screen >= FramePace.unasked }"),
    ("W3 what was chosen ignored", "defaults.object(forKey: key) == nil ? defaultOn : defaults.bool(forKey: key)", "defaultOn"),
    ("W4 other words", 'Avoids stutter. Recommended on.")\n    /// The same', 'Recommended on.")\n    /// The same'),
    ("W5 VoiceOver told less", "\"Better paced frame times. Slightly more delay. Avoids stutter. Recommended on.\"", "\"Better paced frame times. Recommended on.\""),
]
only = sys.argv[1:]
caught = ran = 0
for source, name, old, new in [(orig, *m) for m in MUTANTS] + [(orig2, *m) for m in CUSHION]:
    if only and name.split()[0] not in only: continue
    ran += 1
    n = source.count(old)
    if n != 1:
        print(f"PATTERN FOUND {n} TIMES  {name}"); continue
    src = os.path.join(OUT, "Mutant.swift")
    open(src, "w").write(source.replace(old, new))
    other = SRC2 if source is orig else SRC
    exe = os.path.join(OUT, "mutant")
    built = subprocess.run(["swiftc", "-O" if source is orig2 else "-Onone", src, other, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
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
