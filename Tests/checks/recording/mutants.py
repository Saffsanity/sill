"""Mutants of the device's rules for recording the stream (#284): RecordingPolicy.swift, RecordingClock.swift (with its
RecordingTimeline) and RecordedSound.swift, in iOSClient. Each changes one of them in one place, is compiled with the
check as one module (../module.py) and must make the check fail. The check stops before its random recordings when a
case above them already failed (SILL_CHECK_STOP_EARLY), so most mutants take a compile.
Then the order of a recording's end (#776, WIRING): the files the check reads as text, each mutant read from a copy of
iOSClient (SILL_CHECK_ROOT) by the check compiled once, and caught only by a case that names #776.
usage: mutants.py ROOT [N | wiring]     every mutant, the rules' last N alone, or the order's alone"""
import os, subprocess, sys, tempfile
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

os.environ["SILL_CHECK_STOP_EARLY"] = "1"
R = "iOSClient/RecordingPolicy.swift"
C = "iOSClient/RecordingClock.swift"
S = "iOSClient/RecordedSound.swift"
M = [
    # Rule 1: offered.
    ("the count from 4", R, "    static let countFrom = 3\n", "    static let countFrom = 4\n"),
    ("the start's floor 1 GB", R, "static let startFloor: Int64 = 1_500_000_000", "static let startFloor: Int64 = 1_000_000_000"),
    ("Start's floor not reached at it", R, "return free >= startFloor", "return free > startFloor"),
    ("space unknown refuses", R, "        guard let free = freeBytes else { return true }", "        guard let free = freeBytes else { return false }"),
    ("Cancel reads Stop", R, "        case .counting: return .cancel", "        case .counting: return .stop"),
    ("Start without a session", R, "            guard connected else { return .startDimmed(.notConnected) }\n", ""),
    ("Start before the picture", R, "            guard streaming, pictureCame else", "            guard streaming else"),
    ("Send Audio still above", R, "turn on Send Audio under Sound, Camera and Microphone.", "turn on Send Audio above."),
    ("Record Sound on without Send Audio's word", R, "return sendAudio == true ? .shown : .dimmed", "return sendAudio != false ? .shown : .dimmed"),
    ("sound with either", R, "        switchOn && sendAudio == true", "        switchOn || sendAudio == true"),
    # Rule 2: the count and the asks.
    ("a fourth step to the count", R, "guard elapsed >= 0, elapsed < countFrom else", "guard elapsed >= 0, elapsed <= countFrom else"),
    ("the Mac's spacing 2 s", R, "    static let hostSpacing: TimeInterval = 1\n", "    static let hostSpacing: TimeInterval = 2\n"),
    ("the spacing's edge held", R, "now >= last, now < last + hostSpacing { return .at(", "now >= last, now <= last + hostSpacing { return .at("),
    ("a clock gone back holds the ask", R, "if let last = lastAsk, now >= last, now < last + hostSpacing", "if let last = lastAsk, now < last + hostSpacing"),
    ("the recovery never awaited", R, "        if let due = recoveryDueUntil, now < due { return .awaitRecovery }\n", ""),
    ("the recovery awaited at its end", R, "if let due = recoveryDueUntil, now < due {", "if let due = recoveryDueUntil, now <= due {"),
    ("two asks while Starting…", R, "    static let startAsks = 3\n", "    static let startAsks = 2\n"),
    ("a fourth ask", R, "        if asks < startAsks {", "        if asks <= startAsks {"),
    ("give up after 20 s", R, "    static let startGiveUp: TimeInterval = 10\n", "    static let startGiveUp: TimeInterval = 20\n"),
    ("give up a moment late", R, "        guard now < end else { return .giveUp }", "        guard now <= end else { return .giveUp }"),
    ("an ask due at the give-up made", R, "            if due < end { return .askAt(due) }", "            if due <= end { return .askAt(due) }"),
    ("an overdue ask scheduled in the past", R, "let due = max((lastAsk ?? now) + wait, now)", "let due = (lastAsk ?? now) + wait"),
    # Rule 3: where the movie starts.
    ("the pre-roll ignored", R, "        if keyframeSinceAsk { return .atLight(.sinceAsk) }\n", ""),
    ("the last keyframe with a frame since", R, "if lastKeyframeKept, framesSinceKeyframe == 0 {", "if lastKeyframeKept, framesSinceKeyframe <= 1 {"),
    ("the pre-roll's limit 16 MB", R, "    static let prerollLimit = 32 << 20\n", "    static let prerollLimit = 16 << 20\n"),
    ("the pending bound 16 MB", R, "    static let pendingLimit = 32 << 20\n", "    static let pendingLimit = 16 << 20\n"),
    ("the pre-roll keeps old chains", R, "                // Only the newest keyframe's chain is of use: the light's picture is decoded from it.\n                frames = []\n", ""),
    ("the pre-roll's limit never reached", R, "            guard bytes + size <= limit else {", "            guard bytes + size < limit else {"),
    ("new sets keep the pre-roll", R, "        mutating func newSource() {\n            frames = []\n            bytes = 0\n            waiting = true\n",
     "        mutating func newSource() {\n"),
    # Rule 5: the chain.
    ("a frame delivered twice is written", R, "            if recentStamps.contains(stamp) { return .duplicate }\n", ""),
    ("every loss asks", R, "            defer { whole = false }\n            return whole", "            defer { whole = false }\n            return true"),
    ("one stamp remembered", R, "        static let stampsKept = 8\n", "        static let stampsKept = 1\n"),
    # Rule 6: parts and names.
    ("the same sets end a part", R, "        return current != incoming", "        return true"),
    ("parts named from 1", R, "        var n = max(part, 1)", "        var n = 1"),
    ("12-hour single digits", R, 'at \\(two(c.hour)).', 'at \\(c.hour ?? 0).'),
    ("fragments every 8 s", R, "    static let fragmentInterval: TimeInterval = 4\n", "    static let fragmentInterval: TimeInterval = 8\n"),
    # Rule 8: what ends it.
    ("Picture in Picture goes on", R, "case .appToBackground, .sceneToBackground, .pictureInPicture: return .leftScreen",
     "case .appToBackground, .sceneToBackground: return .leftScreen\n        case .pictureInPicture: return nil"),
    ("a new size ends it", R, "case .move, .macLocked, .otherUser, .newSize,", "case .newSize: return .stop\n        case .move, .macLocked, .otherUser,"),
    # Rule 9: space.
    ("the stop's floor 500 MB", R, "    static let stopFloor: Int64 = 1_000_000_000\n", "    static let stopFloor: Int64 = 500_000_000\n"),
    ("the warning's floor 2 GB", R, "    static let warnFloor: Int64 = 3_000_000_000\n", "    static let warnFloor: Int64 = 2_000_000_000\n"),
    ("the warning at 3 minutes", R, "    static let warnMinutes = 5.0\n", "    static let warnMinutes = 3.0\n"),
    ("a stop at the floor itself", R, "        guard freeBytes >= stopFloor else { return .stop }", "        guard freeBytes > stopFloor else { return .stop }"),
    ("low only when both", R, "guard freeBytes < warnFloor || minutes < warnMinutes else", "guard freeBytes < warnFloor && minutes < warnMinutes else"),
    ("0 minutes left", R, "min(max(shown, 1), mostMinutes)", "min(shown, mostMinutes)"),
    ("minutes rounded up", R, "Int(minutes.rounded(.down))", "Int(minutes.rounded())"),
    ("the rate's window 10 s back included", R, "samples.filter { $0.time > now - rateWindow", "samples.filter { $0.time >= now - rateWindow"),
    # Rule 10: the light.
    ("no container share", R, "        return frames + sound + Int64(Double(frames) * containerShare)", "        return frames + sound"),
    ("an hour as 60:00", R, "return s >= 3600 ?", "return s > 3600 ?"),
    ("1000 MB", R, "        if mb < 1000 { return \"\\(mb) MB\" }", "        if mb <= 1000 { return \"\\(mb) MB\" }"),
    ("every note says one movie", R, 'return movies == 1 ? String(localized: "Saved to \\(folder).")', 'return movies >= 1 ? String(localized: "Saved to \\(folder).")'),
    # Rule 11: the Mac is told.
    ("false sent", R, "    static func recordingField(_ reports: Bool) -> Bool? { reports ? true : nil }",
     "    static func recordingField(_ reports: Bool) -> Bool? { reports }"),
    ("the finish not reported", R, "        case .starting, .recording, .finishing: return true", "        case .starting, .recording: return true\n        case .finishing: return false"),
    ("0.5.1 takes asks", R, "            if a != b { return a > b }\n        }\n        return false", "            if a != b { return a > b }\n        }\n        return true"),
    # Rule 4: the clock.
    ("the floor over 5 s", C, "    static let floorWindow = 10\n", "    static let floorWindow = 5\n"),
    ("a step after two", C, "    static let stepFrames = 3\n", "    static let stepFrames = 2\n"),
    ("a step past 2 s", C, "    static let stepLimit: Double = 1\n", "    static let stepLimit: Double = 2\n"),
    ("no step forward", C, "if above >= Self.stepFrames || floor - d > Self.stepLimit, let last {", "if above >= Self.stepFrames, let last {"),
    ("no step back", C, "if above >= Self.stepFrames || floor - d > Self.stepLimit, let last {", "if floor - d > Self.stepLimit, let last {"),
    ("a step goes on from the last at once", C, "correction = last.mac + max(0, arrival - last.arrival) - stamp", "correction = last.mac - stamp"),
    ("the floor kept across a step", C, "                buckets = []\n                self.floor = nil\n", ""),
    ("pictures before the last written", C, "        if let written = lastWritten, t < written + Self.tick { t = written + Self.tick }\n", ""),
    ("the light without the floor", C, "        let at = arrival - floor + correction\n", "        let at = arrival + correction\n"),
    ("a keyframe's anchor without the correction", C, "        anchor = stamp + correction\n    }", "        anchor = stamp\n    }"),
    ("the stop before the last picture", C, "        return max(at, written + Self.tick)", "        return at"),
    ("the stop without the correction", C, "            mac = arrival - floor + correction\n", "            mac = arrival - floor\n"),
    ("the sound without the correction", C, "        return stamp + correction - anchor\n", "        return stamp - anchor\n"),
    # The timeline.
    ("no ask after a picture not written", C, "        chain.lost() ? [.askKeyframe] : []", "        chain.lost() ? [] : []"),
    ("a later part's 0:00 at the first's", C, "            actions += openPart(at: t)\n", "            actions += openPart(at: 0)\n"),
    ("the sound left behind the picture", C, "            let writes = sound!.follow(picture: t - partStart)\n", "            let writes: [RecordedSound.Write] = []\n"),
    ("a delta sets the movie's 0:00", C, "            guard isKeyframe, sets != nil else {\n                clock.seed(", "            guard sets != nil else {\n                clock.seed("),
    # Not a mutant: `chain.restart()` at a part's close is unobservable, since only a keyframe opens a part (take's
    # guard), so a delta between parts is dropped either way.
    ("the last keyframe at its stamp's time", C, "            actions.append(.picture(id: k.id, at: 0))", "            actions.append(.picture(id: k.id, at: clock.place(clock.seed(stamp: k.stamp, arrival: k.arrival), arrival: k.arrival)))"),
    # Rule 7: the sound.
    ("the drift limit 40 ms", S, "    static let driftLimit = 0.020\n", "    static let driftLimit = 0.040\n"),
    ("the sound's lag 1 s", S, "    static let soundLag = 0.5\n", "    static let soundLag = 1.0\n"),
    ("fades of 10 ms", S, "    static let fadeFrames = 240\n", "    static let fadeFrames = 480\n"),
    ("duplicates played", S, "        guard !seen.contains(key) else { return (.skip, []) }\n", ""),
    ("16 packets remembered", S, "    static let dedupeCount = 256\n", "    static let dedupeCount = 16\n"),
    ("the priming played", S, "            from = min(max(format.primingFrames, 0), fpp)\n", "            from = 0\n"),
    ("a segment placed without its priming", S, "            position = RecordingClock.frames(time) + Int64(from)\n", "            position = RecordingClock.frames(time)\n"),
    ("every next seq follows", S, "               abs(Double(position - last.end)) <= Self.driftLimit * Double(Self.rate) {", "               true {"),
    ("a join played", S, "        guard start || follows else {", "        guard start || follows || true else {"),
    ("no fade in after a trim", S, "            count -= overlap\n            fadeIn = true\n", "            count -= overlap\n"),
    ("the tail never faded before a jump", S, "            writes.append(.tail(fadeOut: byStamp || position != end))", "            writes.append(.tail(fadeOut: false))"),
    ("the tail never faded before silence", S, "            writes.append(.tail(fadeOut: true))\n            held = 0\n        }\n        writes.append(.silence(",
     "            writes.append(.tail(fadeOut: false))\n            held = 0\n        }\n        writes.append(.silence("),
    ("no silence to the stop", S, "        var writes = fill(to: RecordingClock.frames(time))\n", "        var writes: [Write] = []\n"),
    # The sound's decoder.
    ("a repeated format makes a new decoder", S, "        if let newest, newest.epoch == epoch, newest.framesPerPacket == framesPerPacket { return false }\n", ""),
    ("an epoch's packet size not looked at", S, "newest.epoch == epoch, newest.framesPerPacket == framesPerPacket {", "newest.epoch == epoch {"),
    ("the first epoch's decoder kept", S, "        newest = (epoch, framesPerPacket, decoder)\n", "        if newest == nil { newest = (epoch, framesPerPacket, decoder) }\n"),
    ("a format that makes no decoder lets go of the last", S, "        guard let decoder = make() else { return false }\n", "        guard let decoder = make() else { newest = nil; return false }\n"),
    ("another epoch's packets decoded", S, "        newest?.epoch == epoch ? newest?.decoder : nil\n", "        newest?.decoder\n"),
    ("every decoder kept to the recording's end (#643)", S,
     ["    private(set) var newest: (epoch: Int, framesPerPacket: Int, decoder: Decoder)?\n", "        newest = (epoch, framesPerPacket, decoder)\n"],
     ["    private(set) var newest: (epoch: Int, framesPerPacket: Int, decoder: Decoder)?\n    private var all: [Decoder] = []\n",
      "        newest = (epoch, framesPerPacket, decoder)\n        all.append(decoder)\n"]),
]
RC = "iOSClient/StreamClient+Recording.swift"
SR = "iOSClient/StreamRecorder.swift"
SC = "iOSClient/StreamClient.swift"
STOP = "            rec.stop(arrival: at, done: completed)\n"
CLEARS = "            if recordingTap === rec { recordingTap = nil }\n"
WIRING = [
    ("the stop straight to the recorder (#776)", RC, CLEARS + STOP + "        }\n", CLEARS + "        }\n        rec.stop(arrival: at, done: completed)\n"),
    ("the stop ahead of the taps' close", RC, "            rec.closeTaps()\n" + CLEARS + STOP, STOP + "            rec.closeTaps()\n" + CLEARS),
    ("the stop in a line of its own", RC, CLEARS + STOP, CLEARS + "        }\n        DispatchQueue.main.async {\n" + STOP),
    ("the taps never closed", RC, "            rec.closeTaps()\n", ""),
    ("the end's time read when its turn comes", RC, STOP, STOP.replace("arrival: at,", "arrival: CACurrentMediaTime(),")),
    ("the light on the main thread", RC, "        queue.async { [self] in\n            let start = recordingLight(rec)\n", "        do {\n            let start = recordingLight(rec)\n"),
    ("the network queue takes work at once", SC, 'DispatchQueue(label: "sill.net", qos: .userInteractive)\n', 'DispatchQueue(label: "sill.net", qos: .userInteractive, attributes: .concurrent)\n'),
    ("the recorder's queue takes work at once", SR, 'DispatchQueue(label: "sill.recorder", qos: .userInitiated)\n', 'DispatchQueue(label: "sill.recorder", qos: .userInitiated, attributes: .concurrent)\n'),
    ("the recorder's stop out of its turn", SR, "        queue.async { [self] in\n            timer?.cancel(); timer = nil\n", "        DispatchQueue.main.async { [self] in\n            timer?.cancel(); timer = nil\n"),
]


def wiring(root):
    """How many of WIRING the check catches; the repository is never changed."""
    caught = 0
    with tempfile.TemporaryDirectory() as t:
        exe, copy = os.path.join(t, "check"), os.path.join(t, "root", "iOSClient")
        ok, log = module.build("recording", root, exe)
        if not ok:
            print(f"the check does not compile: {log[:800]}")
            return 0
        os.makedirs(copy)
        for f in os.listdir(os.path.join(root, "iOSClient")):
            os.symlink(os.path.abspath(os.path.join(root, "iOSClient", f)), os.path.join(copy, f))
        for name, rel, old, new in WIRING:
            text, at = open(os.path.join(root, rel)).read(), os.path.join(t, "root", rel)
            if text.count(old) != 1:
                print(f"NOT APPLIED {name}: pattern found {text.count(old)} times", flush=True)
                continue
            os.remove(at)
            open(at, "w").write(text.replace(old, new))
            r = subprocess.run([exe], capture_output=True, text=True, timeout=module.LIMIT, cwd=root,
                               env=dict(os.environ, SILL_CHECK_ROOT=os.path.join(t, "root")))
            os.remove(at)
            os.symlink(os.path.abspath(os.path.join(root, rel)), at)
            failed = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
            hit = r.returncode != 0 and any("#776" in l for l in failed)
            caught += hit
            print(f"{'caught' if hit else 'MISSED'} {name}: {len(failed)} failing{', e.g. ' + failed[0][:110] if failed else ''}", flush=True)
    return caught


only = sys.argv[2] if len(sys.argv) > 2 else ""
if only == "wiring": M = []
elif only: M, WIRING = M[-int(only):], []      # the last N alone
rules = len(M) if not M or module.mutate("recording", M, sys.argv[1]) else 0
order = wiring(sys.argv[1]) if WIRING else 0
print(f"{rules + order} of {len(M) + len(WIRING)} mutants caught")
sys.exit(0 if rules + order == len(M) + len(WIRING) else 1)
