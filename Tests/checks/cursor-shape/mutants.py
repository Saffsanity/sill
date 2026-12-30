"""CursorShapeWatcher mutants. M: each must compile and make cursor-shape/main.swift fail. SCAN: each must make scan.py fail.
usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "Sources/SillHost/CursorShapeWatcher.swift"
POLL = '        guard !reading else { return Stats.shared.bump("cursor.waits") }\n'
READ = "        queue.async { [weak self, read, lastHash, generation] in"
DONE = "                self.reading = false\n"
STALE = "guard self.running, self.generation == generation, let shape else { return }"
STOP = "        generation &+= 1\n        lastHash = nil\n"
M = [
    ("reads wait behind a slow one", F, POLL, ""),
    ("the read back on the main queue", F, READ, "        DispatchQueue.main.async { [weak self, read, lastHash, generation] in"),
    ("a stopped stream's shape goes out in the next one", F, STALE, "guard self.running, let shape else { return }"),
    ("a stop keeps the generation", F, STOP, "        lastHash = nil\n"),
    ("a stop keeps the last shape's hash", F, STOP, "        generation &+= 1\n"),
    ("no read after the first", F, DONE, ""),
    ("no read after one whose shape is thrown away", F, DONE, "                if self.running, self.generation == generation { self.reading = false }\n"),
    ("no read after one that finds the same shape", F, DONE, "                if shape != nil { self.reading = false }\n"),
    ("the shape's hash not kept", F, "        lastHash = shape.hash   // only once", "        // only once"),
    ("the shape not kept for a device that joins", F, "        current = shape.blob\n", ""),
    ("the kind not kept for a device that joins", F, "        currentIsStandard = shape.standard\n", ""),
    ("the kind sent the wrong way round", F, "onChange?(shape.blob, shape.standard)", "onChange?(shape.blob, !shape.standard)"),
    ("the shape goes out before it is kept", F, "        current = shape.blob\n        currentIsStandard = shape.standard\n        onChange?(shape.blob, shape.standard)\n",
     "        onChange?(shape.blob, shape.standard)\n        current = shape.blob\n        currentIsStandard = shape.standard\n"),
]
PACE = """        if let any = Self.anyInput,
           !pace.reads(events: CGEventSource.counterForEventType(.combinedSessionState, eventType: any),
                       at: ProcessInfo.processInfo.systemUptime) { return }
"""
W, T = "Sources/SillHost/TextFocusWatcher.swift", "Sources/SillHost/TextFocusReader.swift"
SCAN = [
    ("the text cursor asked for by the watcher, on the main queue", W, "        let ask = TextFocusReader.Ask(", "        _ = click != nil && CursorShapeWatcher.showsTextCursor()\n        let ask = TextFocusReader.Ask("),
    ("the text cursor asked for before the reader's queue is sure", T, "        dispatchPrecondition(condition: .onQueue(queue))\n        // The text cursor", "        // The text cursor"),
    ("the text cursor the main actor's again", F, "    nonisolated static func showsTextCursor()", "    static func showsTextCursor()"),
    ("the pointer asked for a third time", F, "        reading = true\n", "        reading = true\n        _ = NSCursor.currentSystem\n"),
    ("the pace takes a skipped look for a read", F, [POLL, PACE], ["", PACE + POLL]),
    ("the timer never rests", F, "if rests != resting { look(resting: rests) }", "_ = rests"),
    ("a use waits for the resting timer", F, "        if resting { look(resting: false, from: .now()) }\n", ""),
    ("the Mac's own mouse waits for it", "Sources/SillHost/StreamCoordinator.swift", "Task { @MainActor in self?.cursorShapes.used() }", "Task { @MainActor in _ = self }"),
    ("a skipped look not counted", F, 'return Stats.shared.bump("cursor.waits") }', "return }"),
]
root = sys.argv[1]
caught = 0
with tempfile.TemporaryDirectory() as t:
    for name, rel, old, new in SCAN:
        text = open(os.path.join(root, rel), encoding="utf-8").read()
        pairs = list(zip(old, new)) if isinstance(old, list) else [(old, new)]
        if any(text.count(o) != 1 for o, _ in pairs):
            print(f"NOT APPLIED {name}: pattern found {[text.count(o) for o, _ in pairs]} times", flush=True); continue
        for o, n in pairs: text = text.replace(o, n)
        copy = os.path.join(t, os.path.basename(rel))
        with open(copy, "w", encoding="utf-8") as f: f.write(text)
        r = subprocess.run([sys.executable, "-I", os.path.join(os.path.dirname(os.path.abspath(__file__)), "scan.py"), root, f"{rel}={copy}"], capture_output=True, text=True)
        fails = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        hit = r.returncode == 1 and bool(fails); caught += hit
        print(f"{'caught' if hit else 'MISSED'} {name}{': ' + fails[0][5:110] if fails else ' ' + r.stderr[-200:]}", flush=True)
every = module.mutate("cursor-shape", M, root)
print(f"mutants caught: {caught + len(M) if every else caught} of {len(SCAN) + len(M)}")
sys.exit(0 if every and caught == len(SCAN) else 1)
