"""CursorShapeWatcher mutants: each must compile and make cursor-shape/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "Sources/SillHost/CursorShapeWatcher.swift"
POLL = "        guard running, !reading else { return }\n"
READ = "        queue.async { [weak self, read, lastHash, generation] in"
DONE = "                self.reading = false\n"
STALE = "guard self.running, self.generation == generation, let shape else { return }"
STOP = "        generation &+= 1\n        lastHash = nil\n"
M = [
    ("reads wait behind a slow one", F, POLL, "        guard running else { return }\n"),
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
sys.exit(0 if module.mutate("cursor-shape", M, sys.argv[1]) else 1)
