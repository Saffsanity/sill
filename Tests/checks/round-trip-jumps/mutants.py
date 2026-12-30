"""Mutants of RoundTripJumps.swift: each must compile and make round-trip-jumps/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "Sources/SillHost/RoundTripJumps.swift"
M = [
    ("J1 a jump from 59 ms", F, "static let jump = 60", "static let jump = 59"),
    ("J2 a jump from 61 ms", F, "static let jump = 60", "static let jump = 61"),
    ("J3 slow links too", F, ", usual <= Self.usual else", " else"),
    ("J4 begun with 11", F, "static let begins = 12", "static let begins = 11"),
    ("J5 begun with 13", F, "static let begins = 12", "static let begins = 13"),
    ("J6 ended as soon as it would not begin", F, "ends = 3", "ends = 11"),
    ("J7 ended with none left alone", F, "ends = 3", "ends = 0"),
    ("J8 ended before a full minute", F, "guard last.count == Self.windows, jumps <= Self.ends else", "guard jumps <= Self.ends else"),
    ("J9 every window kept", F, "        if last.count > Self.windows { last.removeFirst() }\n", ""),
    ("J10 said again at every window", F, "        if let g = going {\n            guard last.count", "        if let g = going, jumps <= Self.ends {\n            guard last.count"),
    ("J11 each report a window of its own", F, "now - window.at >= Self.window - 0.5 else", "now - window.at >= 0.5 else"),
    ("J12 the window's first report alone", F, "($0.at, $0.medians + [median], max($0.worst, worst))", "($0.at, $0.medians + [median], $0.worst)"),
    ("J13 what came before a pause counted", F, "        if now - heard > Self.silence { last = []; open = nil }\n", ""),
    ("J14 any wait a pause", F, "static let silence = 10.0", "static let silence = 4.0"),
    ("J15 seconds without a pong counted", F, "guard median >= 0, let worst, worst >= 0 else", "guard let worst else"),
    ("J16 it goes on for good", F, "            going = nil\n", ""),
    ("J17 its time from the line, not from its first window", F, "going = (at - Double(last.count - 1) * Self.window,", "going = (at,"),
    ("J18 its jumps not counted on", F, "g.jumps + (worst >= Self.jump ? 1 : 0)", "g.jumps"),
    ("J19 leaving not said", F, "return going.map { .left(", "return Optional<(since: Double, jumps: Int, windows: Int)>.none.map { .left("),
    ("J20 said twice as it leaves", F, "        defer { self = RoundTripJumps() }\n", ""),
    ("J21 the last window's worst, not the worst", F, "worst: last.map(\\.worst).max() ?? worst", "worst: last.map(\\.worst).min() ?? worst"),
    ("J22 it goes on by a device that says nothing", F, "going != nil && now - heard <= Self.silence", "going != nil"),
    ("J23 it goes on before it began", F, "going != nil && now - heard <= Self.silence", "now - heard <= Self.silence"),
    ("W5 AWDL's state not said", F, "(air?.peersOn.map { $0 ? \", on\" : \", off\" } ?? \"\")", "\"\""),
    ("W6 its end the other way round", F, "return on ? \" Peer-to-peer Wi-Fi is on.\"", "return !on ? \" Peer-to-peer Wi-Fi is on.\""),
    ("W7 the channel left out", F, "(radio.air.map { $0.words + \" \" } ?? \"\")", "\"\""),
    ("W1 the packets since the Mac started", F, "\\(now - then) packets", "\\(now) packets"),
    ("W2 a counter that began again", F, "let then, now >= then else", "let then else"),
    ("W3 up and down changed round", F, "peerUp ? \"up\" : \"down\"", "peerUp ? \"down\" : \"up\""),
    ("W4 another Sill not said", F, "$0 ? \"running\" : \"no\"", "$0 ? \"no\" : \"no\""),
]
sys.exit(0 if module.mutate("round-trip-jumps", M, sys.argv[1]) else 1)
