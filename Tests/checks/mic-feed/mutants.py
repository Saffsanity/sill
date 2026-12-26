"""Mutants of MicrophoneFeedPolicy and MicrophoneWatch (Sources/SillHost): each must compile and make mic-feed/main.swift
fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "Sources/SillHost/MicrophoneFeedPolicy.swift"
W = "Sources/SillHost/MicrophoneWatch.swift"
M = [
    # The fault of 2026-12-22: the engine's word on its own move taken for a feed that is gone.
    ("every change is a feed that is gone", F, "        guard feedThere else {", "        guard false else {"),
    ("an engine that runs started again", F, "        guard !engineRuns else { return .keep }\n", ""),
    ("a stopped engine left", F, "        return stops.count > Self.most ? rest() : .restart", "        return stops.count > Self.most ? rest() : .keep"),
    ("a gone feed kept", F, "        guard feedThere else {\n            self = MicrophoneFeedPolicy()\n            return .gone\n        }\n", "        _ = feedThere\n"),
    ("what was before a gone feed kept", F, "            self = MicrophoneFeedPolicy()\n            return .gone", "            return .gone"),
    ("started again for good", F, "stops.count > Self.most ? rest() : .restart", ".restart"),
    ("a rest at the first stop", F, "stops.count > Self.most ? rest() : .restart", "rest()"),
    ("five times", F, "    static let most = 4", "    static let most = 5"),
    ("stops never forgotten", F, "        stops.removeAll { now - $0 >= Self.window }\n", ""),
    ("the same rest each time", F, "        defer { rested += 1; stops = [] }", "        defer { stops = [] }"),
    ("the stops kept over a rest", F, "        defer { rested += 1; stops = [] }", "        defer { rested += 1 }"),
    ("the longest rest for good", F, "        if now - lastStop >= 60 { rested = 0 }\n", ""),
    ("the last stop not kept", F, "        lastStop = now\n", ""),
    ("standing still started again for good", F, "        return now - lastStood < 60 ? rest() : .restart", "        return .restart"),
    ("standing still never forgotten", F, "        defer { lastStood = now }\n", "        defer { lastStood = 1e9 }\n"),
    # An output that did not start (2026-12-25).
    ("never tried again", F, "        func due(at now: Double) -> Bool { next.map { now >= $0 } ?? false }", "        func due(at now: Double) -> Bool { false }"),
    ("tried again with nothing failed", F, "{ next.map { now >= $0 } ?? false }", "{ next.map { now >= $0 } ?? true }"),
    ("tried every second", F, "            tries += 1\n", ""),
    ("given up after a minute", F, "now + Self.waits[min(tries, Self.waits.count - 1)]", "tries < Self.waits.count ? now + Self.waits[tries] : .infinity"),
    ("the tries never over", F, "        mutating func over() { self = StartAgain() }", "        mutating func over() { next = nil }"),
    # The log's line.
    ("the sound said each second", W, "        soundSaid = true\n", ""),
    ("the sound said at its first second", W, "    static let soundAfter = 2", "    static let soundAfter = 1"),
    ("no sound said each second", W, "            nothingSaid = true\n", ""),
    ("a sound that stopped said again", W, "!nothingSaid, !soundSaid else", "!nothingSaid else"),
    ("no sound said at once", W, "    static let nothingAfter = 3", "    static let nothingAfter = 1"),
    ("no recording said as no sound", W, "return (s.recording ? ", "return (true ? "),
    ("a feed that stands still not said", W, "        guard s.moved else {", "        guard true else {"),
    ("a feed that stands still left", W, "Sill starts it again.\", true)", "Sill starts it again.\", false)"),
    ("two seconds are a standstill", W, "    static let stillAfter = 3", "    static let stillAfter = 2"),
    ("seconds apart added up", W, "        still = 0\n        sound += 1\n", "        sound += 1\n"),
    ("one use's line for all", W, "            self = MicrophoneWatch()\n            return (nil, false)\n", "            return (nil, false)\n"),
    ("one device's line for all", W, "        if s.device != device {\n            self = MicrophoneWatch()\n", "        if s.device != device {\n"),
]
sys.exit(0 if module.mutate("mic-feed", M, sys.argv[1]) else 1)
