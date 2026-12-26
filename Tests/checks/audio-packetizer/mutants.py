"""H3 (docs/audio-plan.md): each mutant changes Sources/SillAudio/AudioPacketizer.swift or
Sources/SillHost/AudioSourceRule.swift in one place or Sources/SillHost/AudioQuiet.swift (whichever holds its pattern, which must be
found exactly once in all together), is compiled with the check (main.swift) and must fail it.
usage: mutants.py WORKTREE"""
import os, subprocess, sys, tempfile
WT = sys.argv[1]
HERE = os.path.dirname(os.path.abspath(__file__))
FILES = {
    "AudioPacketizer.swift": "Sources/SillAudio/AudioPacketizer.swift",
    "AudioSourceRule.swift": "Sources/SillHost/AudioSourceRule.swift",
    "AudioQuiet.swift": "Sources/SillHost/AudioQuiet.swift",
}
MUTANTS = [
    # The packet size and the stamps
    ("512 for any multiple of 256", "frames > 0 && frames % 512 == 0 ? 512 : 480", "frames > 0 && frames % 256 == 0 ? 512 : 480"),
    ("the priming's sign", "hostTime: time(ofFrame: index * framesPerPacket - priming)", "hostTime: time(ofFrame: index * framesPerPacket + priming)"),
    ("no priming", "hostTime: time(ofFrame: index * framesPerPacket - priming)", "hostTime: time(ofFrame: index * framesPerPacket)"),
    ("every stamp from the first anchor", "for a in anchors.dropFirst() where a.frame <= frame { anchor = a }", ""),
    ("anchors pruned a block early", "while anchors.count >= 2, anchors[1].frame <= next {", "while anchors.count >= 2, anchors[1].frame <= next + framesPerPacket {"),
    # Continuity
    ("the tolerance half a chunk", "let tolerance = 0.25 * Double(frames) / sampleRate", "let tolerance = 0.5 * Double(frames) / sampleRate"),
    ("the tolerance a fifth of a chunk", "let tolerance = 0.25 * Double(frames) / sampleRate", "let tolerance = 0.2 * Double(frames) / sampleRate"),
    ("an early chunk is jitter", "if let expected, abs(chunk.hostTime - expected) <= tolerance {", "if let expected, chunk.hostTime - expected <= tolerance {"),
    ("the next chunk expected from the last expectation", "expected = chunk.hostTime + Double(frames) / sampleRate", "expected = (expected ?? chunk.hostTime) + Double(frames) / sampleRate"),
    # Gaps
    ("a gap that starts no segment", "            fifo.removeAll(keepingCapacity: true)\n            anchors.removeAll(keepingCapacity: true)\n            segmentFrames = 0\n            blocksMade = 0\n", ""),
    ("the tail kept across a gap", "            fifo.removeAll(keepingCapacity: true)\n            anchors.removeAll", "            anchors.removeAll"),
    ("zeros filled into a gap", "            fifo.removeAll(keepingCapacity: true)\n", "            fifo.append(contentsOf: [Float](repeating: 0, count: framesPerPacket * channels))\n"),
    ("a gap not counted", "            if expected != nil { gaps += 1 }\n", ""),
    ("the segment's first block not marked", "segmentStart: index == 0,", "segmentStart: false,"),
    ("another format taken", "chunk.channels == channels && chunk.sampleRate == sampleRate", "chunk.channels == channels"),
    # AudioSourceRule
    ("an ended stream never restarted", "case .ended: return now - lastStartAt >= retryInterval ? .start : .keep", "case .ended: return .keep"),
    ("an ended stream restarted at once", "case .ended: return now - lastStartAt >= retryInterval ? .start : .keep", "case .ended: return .start"),
    ("a running one restarted", "case .starting, .running: return .keep", "case .starting, .running: return .start"),
    ("the retry at 5 s", "static let retryInterval: TimeInterval = 10", "static let retryInterval: TimeInterval = 5"),
    ("an app told apart by its name", "case (.app(let p, let d1, _), .app(let q, let d2, _)): return p == q && d1 == d2", "case (.app(let p, let d1, let n), .app(let q, let d2, let m)): return p == q && d1 == d2 && n == m"),
    ("an app's display ignored (#365)", "case (.app(let p, let d1, _), .app(let q, let d2, _)): return p == q && d1 == d2", "case (.app(let p, _, _), .app(let q, _, _)): return p == q"),
    ("an ended source kept when none is wanted", "if wanted == .none { return current == .none && phase == .idle ? .keep : .stop }", "if wanted == .none { return current == .none || phase == .ended ? .keep : .stop }"),
    ("retryIn never schedules a retry (#365)", "guard phase == .ended, wanted != .none else { return nil }", "return nil"),
    ("retryIn schedules when none is wanted", "guard phase == .ended, wanted != .none else { return nil }", "guard phase == .ended else { return nil }"),
    ("retryIn schedules while running", "guard phase == .ended, wanted != .none else { return nil }", "guard wanted != .none else { return nil }"),
    ("retryIn waits the full interval after a long run", "return max(0, wait - max(0, now - lastStartAt))", "return wait"),
    ("retryIn lets a start stamped after now lengthen the wait", "return max(0, wait - max(0, now - lastStartAt))", "return max(0, wait - (now - lastStartAt))"),
    ("retryIn never backs off (#365)", "let wait = min(retryCap, retryInterval * Double(1 << doublings))", "let wait = retryInterval"),
    ("retryIn backs off without a cap (#365)", "let wait = min(retryCap, retryInterval * Double(1 << doublings))", "let wait = retryInterval * Double(1 << doublings)"),
    ("retryIn doubles from the first failure (#365)", "let doublings = min(max(failures, 1), 8) - 1", "let doublings = min(max(failures, 1), 8)"),
    ("retryIn takes no failure as none to wait for (#365)", "let doublings = min(max(failures, 1), 8) - 1", "let doublings = min(failures, 8) - 1"),
    ("the cap at 320 s (#365)", "static let retryCap: TimeInterval = 160", "static let retryCap: TimeInterval = 320"),
    ("an end at exactly 10 s counted as a failure (#365)", "if let ranFor, ranFor >= retryInterval { return 1 }", "if let ranFor, ranFor > retryInterval { return 1 }"),
    ("a long run not the first of a new run (#365)", "if let ranFor, ranFor >= retryInterval { return 1 }", "if let ranFor, ranFor >= retryInterval { return previous + 1 }"),
    ("a failure not counted (#365)", "return max(previous, 0) + 1", "return max(previous, 0)"),
    ("a count below 0 kept (#365)", "return max(previous, 0) + 1", "return previous + 1"),
    # A sound start that macOS never answered (#706)
    ("left off, and a source asked for all the same (#706)", "        if leftOff { return .leaveOff }\n", ""),
    ("left off for the source that hung alone (#706)", "if leftOff { return .leaveOff }", "if leftOff, wanted == current { return .leaveOff }"),
    ("left off for a while (#706)", "if leftOff { return .leaveOff }", "if leftOff, now - lastStartAt < retryCap { return .leaveOff }"),
    ("left off even where none is wanted (#706)", "        if wanted == .none { return current == .none && phase == .idle ? .keep : .stop }\n        if leftOff { return .leaveOff }\n",
     "        if leftOff { return .leaveOff }\n        if wanted == .none { return current == .none && phase == .idle ? .keep : .stop }\n"),
    ("the ladder goes on after a start with no answer (#706)", "        if leftOff { return nil }\n", ""),
    ("a start with no answer counts as any other (#706)", "if !answered { leftOff = true }", "if false { leftOff = true }"),
    ("a refused start leaves the sound off too (#706)", "if !answered { leftOff = true }", "leftOff = true"),
    ("a later failure lifts it (#706)", "if !answered { leftOff = true }", "leftOff = !answered"),
    ("no connection lifts it (#706)", "guard count > devices, leftOff else { return false }\n        leftOff = false\n", "guard count > devices, leftOff else { return false }\n"),
    ("a device that leaves lifts it (#706)", "guard count > devices, leftOff else { return false }", "guard count != devices, leftOff else { return false }"),
    ("any word of the devices lifts it (#706)", "guard count > devices, leftOff else { return false }", "guard leftOff else { return false }"),
    ("only the first device lifts it (#706)", "guard count > devices, leftOff else { return false }", "guard devices == 0, count > 0, leftOff else { return false }"),
    ("the count of devices never kept (#706)", "        defer { devices = count }\n", ""),
    ("said to be lifted when it was not left off (#706)", "guard count > devices, leftOff else { return false }", "guard count > devices else { return false }"),
    ("a late answer never lifts it (#706)", "guard leftOff, behind <= Self.busy else { return false }", "guard leftOff, behind < 0 else { return false }"),
    ("an answer after a hang lifts it (#706)", "guard leftOff, behind <= Self.busy else { return false }", "guard leftOff else { return false }"),
    ("a late answer said to lift what was not left off (#706)", "guard leftOff, behind <= Self.busy else { return false }", "guard behind <= Self.busy else { return false }"),
    ("a minute late is a busy Mac's (#706)", "static let busy: TimeInterval = 10", "static let busy: TimeInterval = 60"),
    ("a late answer lifts nothing though it says so (#706)", "guard leftOff, behind <= Self.busy else { return false }\n        leftOff = false\n", "guard leftOff, behind <= Self.busy else { return false }\n"),
    ("Send Audio turned on again lifts nothing (#706)", "        defer { leftOff = false }\n        return leftOff\n", "        return leftOff\n"),
    ("Send Audio turned on always said to lift it (#706)", "        defer { leftOff = false }\n        return leftOff\n", "        leftOff = false\n        return true\n"),
    # PCMLayout
    ("big endian taken", "guard formatID == linearPCM, channels >= 1, flags & flagIsBigEndian == 0 else { return nil }", "guard formatID == linearPCM, channels >= 1 else { return nil }"),
    ("the interleaved flag read backwards", "interleaved: flags & flagIsNonInterleaved == 0)", "interleaved: flags & flagIsNonInterleaved != 0)"),
    ("16-bit scaled by 32,767", "Int16.self)) / 32_768", "Int16.self)) / 32_767"),
    ("mono not doubled", "let right = channels >= 2 ? 1 : 0", "let right = 0"),
    # The tally
    ("silence not counted", "        if isSilent { silent += 1 }\n", ""),
    ("the tally's tolerance a whole buffer", "if off <= 0.25 * Double(frames) / sampleRate { worstJitter", "if off <= 1.5 * Double(frames) / sampleRate { worstJitter"),
    # The silence that is not sent (AudioQuiet)
    ("almost silent is silent", "samples.allSatisfy { $0 == 0 }", "samples.allSatisfy { abs($0) < 1e-6 }"),
    ("a rest after a second", "static let after = 10.0", "static let after = 1.0"),
    ("a rest an older device gets", "        guard allowed else { return end() }\n", ""),
    ("silence never rests", "        resting = true\n", ""),
    ("the first sound not told apart", "        resting = false\n        return .wake\n", "        resting = false\n        return .send\n"),
    ("the first sound lost", "        resting = false\n        return .wake\n", "        resting = false\n        return .rest\n"),
    ("a sound does not start the count again", "            silentSince = nil\n            return end()\n", "            return end()\n"),
    ("a new source takes the last one's count", "mutating func sourceChanged() { silentSince = nil }", "mutating func sourceChanged() {}"),
    ("a new source ends a rest", "mutating func sourceChanged() { silentSince = nil }", "mutating func sourceChanged() { silentSince = nil; resting = false }"),
    ("a rest counted as a gap", "public mutating func rest() { expected = nil }", "public mutating func rest() {}"),
    ("half a packet of silence before the sound", "count: framesPerPacket * channels), channels: channels, sampleRate: sampleRate,\n", "count: framesPerPacket / 2 * channels), channels: channels, sampleRate: sampleRate,\n"),
    ("the silence at the sound's own time", "hostTime: chunk.hostTime - Double(framesPerPacket) / sampleRate))", "hostTime: chunk.hostTime))"),
]
texts = {f: open(os.path.join(WT, rel)).read() for f, rel in FILES.items()}
caught = 0
for name, old, new in MUTANTS:
    found = sum(text.count(old) for text in texts.values())
    if found != 1:
        print(f"{name}: NOT APPLIED (pattern found {found} times)"); continue
    file = next(f for f, text in texts.items() if old in text)
    with tempfile.TemporaryDirectory() as t:
        paths = []
        for f, text in texts.items():
            path = os.path.join(t, f)
            open(path, "w").write(text.replace(old, new, 1) if f == file else text)
            paths.append(path)
        exe = os.path.join(t, "check")
        c = subprocess.run(["swiftc", "-O", *paths, os.path.join(HERE, "main.swift"), "-o", exe], capture_output=True, text=True)
        if c.returncode != 0:
            print(f"{name}: did not compile\n{c.stderr[:400]}"); continue
        r = subprocess.run([exe], capture_output=True, text=True, timeout=300)
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        if r.returncode != 0:
            caught += 1
            print(f"{name}: caught ({failed[0][:100] if failed else f'exit status {r.returncode}'})")
        else:
            print(f"{name}: NOT CAUGHT")
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
