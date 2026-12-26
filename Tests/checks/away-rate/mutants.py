"""StreamFrameRate and StreamRate mutants (High Frame Rate Away, #561): each must compile and make away-rate/main.swift
fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
D = "iOSClient/StreamFrameRate.swift"
R = "iOSClient/RemoteRoute.swift"
P = "Sources/StreamProtocol/StreamRate.swift"
WANTED = "        return min(screenMaximum, lowPowerMode || cappedAway ? 60 : 120)\n"
CAPPED = "        let cappedAway = route?.capsFrameRateByDefault == true && !highFrameRateAway\n"
REASON = "        guard route?.capsFrameRateByDefault == true, highFrameRateAway, wanted > 60, let running, running > 60 else { return nil }\n"
SCREEN = "        if !lowPowerMode || reading > 60 { return (reading, reading) }\n"
M = [
    # What a device asks for.
    ("A1 the switch does nothing", D, CAPPED, "        let cappedAway = route?.capsFrameRateByDefault == true\n"),
    ("A2 no cap away", D, CAPPED, "        let cappedAway = false\n"),
    ("A3 capped at home", D, CAPPED, "        let cappedAway = !highFrameRateAway\n"),
    ("A4 the switch upside down", D, CAPPED, "        let cappedAway = route?.capsFrameRateByDefault == true && highFrameRateAway\n"),
    ("A5 Low Power Mode does not count", D, WANTED, "        return min(screenMaximum, cappedAway ? 60 : 120)\n"),
    ("A6 Low Power Mode gives way to the switch", D, WANTED, "        return min(screenMaximum, (lowPowerMode && !highFrameRateAway) || cappedAway ? 60 : 120)\n"),
    ("A7 the screen does not count", D, WANTED, "        return lowPowerMode || cappedAway ? 60 : 120\n"),
    ("A8 no ceiling of 120", D, WANTED, "        return min(screenMaximum, lowPowerMode || cappedAway ? 60 : 240)\n"),
    ("A9 on by default", D, "static let highFrameRateAwayDefault = false", "static let highFrameRateAwayDefault = true"),
    ("A10 another stored name", D, 'static let highFrameRateAwayKey = "Sill.highFrameRateAway"', 'static let highFrameRateAwayKey = "SillHighFrameRateAway"'),
    ("A11 by address capped too", R, "var capsFrameRateByDefault: Bool { self != .address }", "var capsFrameRateByDefault: Bool { true }"),
    ("A12 the internet not capped", R, "var capsFrameRateByDefault: Bool { self != .address }", "var capsFrameRateByDefault: Bool { self != .address && self != .internet }"),
    # What the Mac makes of it.
    ("B1 the Mac's Frame Rate does not hold it", P, "        min(limit, max(least, asked.max() ?? unsaid))\n", "        max(least, asked.max() ?? unsaid)\n"),
    ("B2 the slowest device decides", P, "asked.max() ?? unsaid", "asked.min() ?? unsaid"),
    ("B3 a device that has not said counts as 120", P, "public static let unsaid = 60", "public static let unsaid = 120"),
    ("B4 no least", P, "        min(limit, max(least, asked.max() ?? unsaid))\n", "        min(limit, asked.max() ?? unsaid)\n"),
    ("B5 the least above the Mac's Frame Rate", P, "        min(limit, max(least, asked.max() ?? unsaid))\n", "        max(least, min(60, asked.max() ?? unsaid))\n"),
    ("B6 the bits do not follow the rate", P, "{ per60 * fps / 60 }", "{ per60 }"),
    ("B7 the bits per 120 fps", P, "{ per60 * fps / 60 }", "{ per60 * fps / 120 }"),
    # What it says of the screen itself.
    ("S1 Low Power Mode's reading believed", D, SCREEN, "        return (reading, reading)\n"),
    ("S2 nothing believed in Low Power Mode", D, SCREEN, "        if !lowPowerMode { return (reading, reading) }\n"),
    ("S3 a 60 read in Low Power Mode believed", D, SCREEN, SCREEN.replace("> 60", ">= 60")),
    ("S4 a guess when nothing was kept", D, "        return (kept, nil)\n", "        return (kept ?? reading, nil)\n"),
    ("S5 a guess kept", D, "        return (kept, nil)\n", "        return (kept, reading)\n"),
    ("S6 one place for every screen", D, "Sill.screenRate.\\(pixelWidth)x\\(pixelHeight)", "Sill.screenRate"),
    # When the switch is why.
    ("C1 whatever the route", D, REASON, REASON.replace("route?.capsFrameRateByDefault == true, ", "")),
    ("C2 with the switch off", D, REASON, REASON.replace("highFrameRateAway, ", "")),
    ("C3 whatever this device asked for", D, REASON, REASON.replace("wanted > 60, ", "")),
    ("C4 at 60 too", D, REASON, REASON.replace("running > 60", "running > 24")),
    ("C5 the rate asked for, not the one that runs", D, "        return running\n", "        return wanted\n"),
    # The words.
    ("D1 the figures the other way round", D, "\\(gigabytesAnHour(bitrate, fps: 120)) GB an hour instead of \\(gigabytesAnHour(bitrate, fps: 60))",
     "\\(gigabytesAnHour(bitrate, fps: 60)) GB an hour instead of \\(gigabytesAnHour(bitrate, fps: 120))"),
    ("D2 gigabits for gigabytes", D, "/ 8 * 3600", "* 3600"),
    ("D3 a minute for an hour", D, "/ 8 * 3600", "/ 8 * 60"),
    ("D4 cut, not rounded", D, "Int((bytes / 1e8).rounded())", "Int(bytes / 1e8)"),
    ("D5 the quality left out", D, ' at \\(quality).")', '.")'),
    ("D6 a quality set by hand called one", D, '?? QualityPreset.name(forBitrate: bitrate)\n', '?? "\\(QualityPreset.name(forBitrate: bitrate)) quality"\n'),
    ("D7 figures for no quality", D, "        if let bitrate, bitrate > 0 {\n", "        if let bitrate {\n"),
    ("D8 the steadiness left out", D, '        return data + sentenceGap + String(localized: "On a slow or unsteady connection, the picture can stutter or lag more than at 60 fps.")\n', '        return data\n'),
    ("D9 the data left out", D, 'var data = String(localized: "Uses up to twice the data, which counts toward a phone plan.")', 'var data = "Smoother."'),
    ("D10 the footnote without what holds it", D, " Your Mac’s Frame Rate and Low Power Mode still hold it.\"", "\""),
]
sys.exit(0 if module.mutate("away-rate", M, sys.argv[1]) else 1)
