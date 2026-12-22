#!/usr/bin/env python3
# Each mutant changes Sources/SillHost/EncoderMailbox.swift in one place (in a copy under
# .build/checks/encoder-mailbox/, never the file itself); the mailbox check (main.swift here) must
# fail on every one. Encoder-free: a mutant binary that links VideoToolbox is refused, not run.
# usage: Tests/checks/encoder-mailbox/mutants.py [path to EncoderMailbox.swift]
#        (or Tests/checks/encoder-mailbox/run.sh --mutants)
import subprocess, sys, os
here = os.path.dirname(os.path.abspath(__file__))
root = os.path.abspath(os.path.join(here, '..', '..', '..'))
src_path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, 'Sources', 'SillHost', 'EncoderMailbox.swift')
out = os.path.join(root, '.build', 'checks', 'encoder-mailbox')
src = open(src_path).read()
second_path = os.path.join(root, 'Sources', 'SillHost', 'EncoderSecondPlace.swift')
second = open(second_path).read()
mutants = [
    ("every frame let in (no mailbox: a second frame inside)",
     "if insides.count < places { return .goesIn(id: letIn(now: now)) }", "return .goesIn(id: letIn(now: now))"),
    ("the waiting frame goes in without the place (a decrement on the pending path)",
     "return .next(frame, id: letIn(now: now))", "lastID += 1; return .next(frame, id: lastID)"),
    ("the place not freed (a frame back stays inside)",
     "        insides.remove(at: i)\n", ""),
    ("no duplicate guard (a second notice frees again)",
     "guard let i = insides.firstIndex(where: { $0.id == id }) else { return .duplicate }", "guard let i = insides.firstIndex(where: { $0.id == id }) else { return .freed }"),
    ("late output forwarded after the watchdog",
     "guard !dead else { return .late }", ""),
    ("the older waiting frame kept (the newer one dropped)",
     "        waiting = frame\n", "        if waiting == nil { waiting = frame }\n"),
    ("the waiting frame never taken on a return",
     "guard insides.count < places, let frame = waiting else { return .freed }", "guard insides.count < places, let frame = waiting, false else { return .freed }"),
    ("a dead session drained at teardown",
     "guard dead else { return .drain }", "return .drain"),
    ("a frame that never went in reported stalled at teardown",
     "return insides.first { $0.handed }.map { .stalled(since: $0.since) } ?? .idle", "return insides.first.map { .stalled(since: $0.since) } ?? .idle"),
    ("a dead session with the frame inside torn down idle",
     "return insides.first { $0.handed }.map { .stalled(since: $0.since) } ?? .idle", "return .idle"),
    ("a live session with a frame on encodeQueue not drained",
     "guard dead else { return .drain }", "guard dead else { return inside?.handed == true ? .drain : .idle }"),
    ("timestamps not made monotonic",
     "if lastPTS.isValid, CMTimeCompare(pts, lastPTS) <= 0 {", "if false {"),
    ("equal timestamps let through",
     "CMTimeCompare(pts, lastPTS) <= 0", "CMTimeCompare(pts, lastPTS) < 0"),
    ("keyframe request never cleared",
     "        let keyframe = keyframeRequested\n        keyframeRequested = false\n", "        let keyframe = keyframeRequested\n"),
    ("hand-over after death",
     "guard !dead else { return nil }", ""),
    ("admission after death",
     "guard !dead else { return .dropped }", ""),
    ("watchdog at twice hangAfter",
     "now - inside.since > after", "now - inside.since > after * 2"),
    ("the watchdog fires again on a dead session",
     "guard !dead, let inside, now - inside.since > after", "guard let inside, now - inside.since > after"),
    ("giveUp keeps the waiting frame",
     "dead = true; waiting = nil", "dead = true"),
    ("giveUp true for a frame still on encodeQueue",
     "return insides.contains { $0.handed }", "return !insides.isEmpty"),
    ("giveUp false with the frame inside",
     "return insides.contains { $0.handed }", "return false"),
    ("clock not restarted at the hand-over",
     "insides[i] = Inside(id: id, since: now, handed: true)", "insides[i].handed = true"),
    ("the hand-over never recorded",
     "insides[i] = Inside(id: id, since: now, handed: true)", "insides[i].since = now"),
    ("a frame let in counted as handed over at once",
     "insides.append(Inside(id: lastID, since: now, handed: false))", "insides.append(Inside(id: lastID, since: now, handed: true))"),
    ("a frame waiting in the mailbox not counted as on its way",
     "var frameOnItsWay: Bool { waiting != nil || insides.contains { !$0.handed } }", "var frameOnItsWay: Bool { insides.contains { !$0.handed } }"),
    ("a frame on encodeQueue not counted as on its way",
     "var frameOnItsWay: Bool { waiting != nil || insides.contains { !$0.handed } }", "var frameOnItsWay: Bool { waiting != nil }"),
    ("a frame always taken to be on its way (a request never looked at again)",
     "var frameOnItsWay: Bool { waiting != nil || insides.contains { !$0.handed } }", "var frameOnItsWay: Bool { true }"),
    ("the second place always open (a session of two never back to one)",
     "private var places: Int { secondOpen ? limit : 1 }", "private var places: Int { limit }"),
    ("the second place never open",
     "private var places: Int { secondOpen ? limit : 1 }", "private var places: Int { 1 }"),
    ("three frames inside",
     "self.limit = min(2, max(1, limit))", "self.limit = max(1, limit)"),
    ("a limit of none",
     "self.limit = min(2, max(1, limit))", "self.limit = min(2, limit)"),
    ("the clock of the frame behind not started again on a return",
     "        for j in insides.indices where insides[j].handed { insides[j].since = now }\n", ""),
    ("the clock of a frame not handed over started again on a return",
     "for j in insides.indices where insides[j].handed { insides[j].since = now }", "for j in insides.indices { insides[j].since = now }"),
    ("the waiting frame let in beside one inside though the second place closed",
     "guard insides.count < places, let frame = waiting else { return .freed }", "guard let frame = waiting else { return .freed }"),
    ("the newest frame inside taken for the oldest",
     "var inside: Inside? { insides.first }", "var inside: Inside? { insides.last }"),
    ("the second place for a session under 90 a second",
     "(!software && fps >= fromFPS && stored != \"off\") ? 2 : 1", "(!software && stored != \"off\") ? 2 : 1"),
    ("the second place for a software session",
     "(!software && fps >= fromFPS && stored != \"off\") ? 2 : 1", "(fps >= fromFPS && stored != \"off\") ? 2 : 1"),
    ("the second place not switched off",
     "(!software && fps >= fromFPS && stored != \"off\") ? 2 : 1", "(!software && fps >= fromFPS) ? 2 : 1"),
    ("the second place from 91 a second",
     "(!software && fps >= fromFPS && stored != \"off\") ? 2 : 1", "(!software && fps > fromFPS && stored != \"off\") ? 2 : 1"),
    ("judged from the first frame",
     "guard fps > 0, turns.count >= EncoderSecondPlace.minJudged else { return open }", "guard fps > 0, turns.count >= 1 else { return open }"),
    ("judged with no rate",
     "guard fps > 0, turns.count >= EncoderSecondPlace.minJudged else { return open }", "guard turns.count >= EncoderSecondPlace.minJudged else { return open }"),
    ("every frame judged, not the last 24",
     "            if turns.count > EncoderSecondPlace.window { turns.removeFirst(turns.count - EncoderSecondPlace.window) }\n", ""),
    ("the fastest frame judged, not the median",
     "let sorted = turns.sorted(); return sorted[sorted.count / 2]", "let sorted = turns.sorted(); return sorted[0]"),
    ("open up to two intervals",
     "static let openUpTo = 1.5", "static let openUpTo = 2.0"),
    ("the slow state never closes it",
     "if intervals > EncoderSecondPlace.openUpTo {", "if false {"),
    ("pays up to 1.4 intervals (a place that only adds a turn stays open)",
     "static let paysUpTo = 1.15", "static let paysUpTo = 1.4"),
    ("pays only under one interval",
     "static let paysUpTo = 1.15", "static let paysUpTo = 0.9"),
    ("closed on the first frames that do not pay",
     "if let unpaidSince, now - unpaidSince >= EncoderSecondPlace.trial {", "if unpaidSince != nil {"),
    ("never closed for not paying",
     "if let unpaidSince, now - unpaidSince >= EncoderSecondPlace.trial {", "if false {"),
    ("a break does not start the two seconds again",
     "                    unpaidSince = nil\n                    if paidSince == nil { paidSince = now }", "                    if paidSince == nil { paidSince = now }"),
    ("no rest after a place that did not pay",
     "                        restUntil = now + rest\n", ""),
    ("the rest never grows",
     "rest = min(rest * 2, EncoderSecondPlace.longestRest)", "rest = EncoderSecondPlace.firstRest"),
    ("the rest grows without end",
     "rest = min(rest * 2, EncoderSecondPlace.longestRest)", "rest = rest * 2"),
    ("the rest never goes back",
     "if let paidSince, now - paidSince >= EncoderSecondPlace.paidFor { rest = EncoderSecondPlace.firstRest }", ""),
    ("the rest goes back at once",
     "if let paidSince, now - paidSince >= EncoderSecondPlace.paidFor { rest = EncoderSecondPlace.firstRest }", "rest = EncoderSecondPlace.firstRest"),
    ("opened inside its rest",
     "} else if now >= restUntil, intervals <= EncoderSecondPlace.openUpTo {", "} else if intervals <= EncoderSecondPlace.openUpTo {"),
    ("opened in the slow state",
     "} else if now >= restUntil, intervals <= EncoderSecondPlace.openUpTo {", "} else if now >= restUntil {"),
    ("never opened again",
     "} else if now >= restUntil, intervals <= EncoderSecondPlace.openUpTo {", "} else if false {"),
    ("a judge made closed is open",
     "if let rested { open = false; restUntil = rested }", "if let rested { restUntil = rested }"),
    ("a judge made closed opens at once",
     "if let rested { open = false; restUntil = rested }", "if rested != nil { open = false }"),
]
os.makedirs(out, exist_ok=True)
caught = 0
for i, (name, old, new) in enumerate(mutants, 1):
    target, other = (src, second) if src.count(old) >= 1 else (second, src)
    names = ('EncoderMailbox.swift', 'EncoderSecondPlace.swift') if target is src else ('EncoderSecondPlace.swift', 'EncoderMailbox.swift')
    n = target.count(old)
    if n != 1:
        print(f"M{i:02d} {name}: the text to change occurs {n} times; not applied"); continue
    d = os.path.join(out, f'm{i:02d}'); os.makedirs(d, exist_ok=True)
    open(os.path.join(d, names[0]), 'w').write(target.replace(old, new))
    open(os.path.join(d, names[1]), 'w').write(other)
    c = subprocess.run(['swiftc', '-O', os.path.join(d, 'EncoderMailbox.swift'), os.path.join(d, 'EncoderSecondPlace.swift'), os.path.join(here, 'main.swift'), '-o', os.path.join(d, 'check')],
                       capture_output=True, text=True)
    if c.returncode != 0:
        print(f"M{i:02d} {name}: does not compile: {c.stderr.strip().splitlines()[0] if c.stderr else ''}"); continue
    if 'VideoToolbox' in subprocess.run(['otool', '-L', os.path.join(d, 'check')], capture_output=True, text=True).stdout:
        print(f"M{i:02d} {name}: REFUSED: the binary links VideoToolbox"); continue
    try:
        r = subprocess.run([os.path.join(d, 'check')], capture_output=True, text=True, timeout=120)
        stdout = r.stdout; code = r.returncode
    except subprocess.TimeoutExpired:
        stdout = 'timed out'; code = 124
    fails = [l.strip() for l in stdout.splitlines() if 'FAIL [' in l]
    if code != 0:
        caught += 1
        print(f"M{i:02d} CAUGHT   {name}: {len(fails)} failures, first: {fails[0][:150] if fails else stdout.splitlines()[-1]}")
    else:
        print(f"M{i:02d} SURVIVED {name}")
print(f"{caught} of {len(mutants)} mutants caught")
sys.exit(0 if caught == len(mutants) else 1)
