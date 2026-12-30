"""StreamFrameRate and StreamRate mutants (High Frame Rate Away, #561): each must compile and make away-rate/main.swift
fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
D = "iOSClient/StreamFrameRate.swift"
R = "iOSClient/RemoteRoute.swift"
P = "Sources/StreamProtocol/StreamRate.swift"
WANTED = "        return min(screenMaximum, own ?? 120, lowPowerMode || cappedAway ? 60 : 120)\n"
CAPPED = "        let cappedAway = route?.capsFrameRateByDefault == true && !highFrameRateAway\n"
REASON = "        guard route?.capsFrameRateByDefault == true, highFrameRateAway, wanted > 60, let running, running > 60 else { return nil }\n"
SCREEN = "        if !lowPowerMode || reading > 60 { return (reading, reading) }\n"
M = [
    # What a device asks for.
    ("A1 the switch does nothing", D, CAPPED, "        let cappedAway = route?.capsFrameRateByDefault == true\n"),
    ("A2 no cap away", D, CAPPED, "        let cappedAway = false\n"),
    ("A3 capped at home", D, CAPPED, "        let cappedAway = !highFrameRateAway\n"),
    ("A4 the switch upside down", D, CAPPED, "        let cappedAway = route?.capsFrameRateByDefault == true && highFrameRateAway\n"),
    ("A5 Low Power Mode does not count", D, WANTED, "        return min(screenMaximum, own ?? 120, cappedAway ? 60 : 120)\n"),
    ("A6 Low Power Mode gives way to the switch", D, WANTED, "        return min(screenMaximum, own ?? 120, (lowPowerMode && !highFrameRateAway) || cappedAway ? 60 : 120)\n"),
    ("A7 the screen does not count", D, WANTED, "        return min(own ?? 120, lowPowerMode || cappedAway ? 60 : 120)\n"),
    ("A8 no ceiling of 120", D, WANTED, "        return min(screenMaximum, own ?? 240, lowPowerMode || cappedAway ? 60 : 240)\n"),
    ("A9 on by default", D, "static let highFrameRateAwayDefault = false", "static let highFrameRateAwayDefault = true"),
    ("A10 another stored name", D, 'static let highFrameRateAwayKey = "Sill.highFrameRateAway"', 'static let highFrameRateAwayKey = "SillHighFrameRateAway"'),
    ("A11 by address capped too", R, "var capsFrameRateByDefault: Bool { self != .address }", "var capsFrameRateByDefault: Bool { true }"),
    ("A12 the internet not capped", R, "var capsFrameRateByDefault: Bool { self != .address }", "var capsFrameRateByDefault: Bool { self != .address && self != .internet }"),
    # This device's own Frame Rate.
    ("O1 its own does not count", D, WANTED, "        return min(screenMaximum, lowPowerMode || cappedAway ? 60 : 120)\n"),
    ("O2 its own over Low Power Mode", D, WANTED, "        return min(screenMaximum, own ?? (lowPowerMode || cappedAway ? 60 : 120))\n"),
    ("O3 the Mac's lowered for every device", D, "(fps, fps > limit ? fps : nil)", "(fps, fps != limit ? fps : nil)"),
    ("O4 the Mac's never raised", D, "(fps, fps > limit ? fps : nil)", "(fps, nil)"),
    ("O5 the row over the Mac's", D, "min(own ?? limit, limit, screen ?? limit)", "min(own ?? limit, screen ?? 240)"),
    ("O6 80 asked of an older Mac", D, "        return nearest(SettingsChoices.today(stored))\n", "        return SettingsChoices.today(stored)\n"),
    ("O7 a test build's 90 left at 90", D, "nearest(SettingsChoices.today(stored))", "nearest(stored)"),
    ("O8 an iPad at an iPhone's 80", D, "return limit.flatMap { SettingsChoices.maxFPS.contains($0) && offered?.contains($0) == false ? nearest($0) : nil }", "return nil"),
    ("O9 every rate of the Mac's its own", D, "SettingsChoices.maxFPS.contains($0) && offered?.contains($0) == false ? nearest($0) : nil", "nearest($0)"),
    ("O10 an iPad mini's row at 120", D, "min(own ?? limit, limit, screen ?? limit)", "min(own ?? limit, limit)"),
    ("O11 a rate over its own", D, "offered?.filter { $0 <= fps }.max()", "offered?.max()"),
    ("O8 nothing stored taken for a rate", D, "guard let stored, stored > 0 else", "guard let stored else"),
    ("O12 Automatic asked of an older Mac", D, "chosen && hostTakes == true ? true : nil", "chosen ? true : nil"),
    ("O13 Automatic asked unchosen", D, "chosen && hostTakes == true ? true : nil", "hostTakes == true ? true : nil"),
    ("O9 another stored name", D, 'static let ownKey = "Sill.frameRate"', 'static let ownKey = "SillFrameRate"'),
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
