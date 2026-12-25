"""Mutants of SystemDots.swift (iOSClient): each must compile and make system-dots/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "iOSClient/SystemDots.swift"
M = [
    # Each case in which the bar must stand still, and the cover's.
    ("the bar parts for the back camera", F, "-> Bool { cameraRuns && front }", "-> Bool { cameraRuns }"),
    ("the bar parts for Front chosen, nothing running", F, "-> Bool { cameraRuns && front }", "-> Bool { front }"),
    ("the bar parts for the microphone", F, "        pill && barShows &&", "        barShows &&"),
    ("the bar parts upright", F, "(pose == .flatLandscape || pose == .book)", "(pose == .flatLandscape || pose == .book || pose == .flatPortrait)"),
    ("the bar parts in the laptop pose", F, "(pose == .flatLandscape || pose == .book)", "(pose == .flatLandscape || pose == .book || pose == .laptop)"),
    ("the bar parts on the cover sideways", F, "(pose == .flatLandscape || pose == .book)", "(pose == .flatLandscape || pose == .book || pose == .closedSide)"),
    ("the bar parts on every device", F, " && (pose == .flatLandscape || pose == .book)", ""),
    ("the bar parts in Full Screen", F, "pill && barShows &&", "pill &&"),
    ("no parting in the book pose", F, "(pose == .flatLandscape || pose == .book)", "(pose == .flatLandscape)"),
    ("no parting open flat", F, "(pose == .flatLandscape || pose == .book)", "(pose == .book)"),
    ("the inner display's picture makes way", F, "-> Bool { dot && hinge == .closed }", "-> Bool { dot }"),
    ("the cover's picture smaller for good", F, "-> Bool { dot && hinge == .closed }", "-> Bool { hinge == .closed }"),
    ("the disc for a camera alone", F, "-> Bool { microphoneRuns || cameraRuns }", "-> Bool { cameraRuns }"),
    ("the disc for the microphone alone", F, "-> Bool { microphoneRuns || cameraRuns }", "-> Bool { microphoneRuns }"),
    ("way made no longer than Sill's camera runs", F, "static let lingers: Double = 2", "static let lingers: Double = 0"),
    # The camera iOS reports.
    ("the largest region the camera", F, "            .min { $0.width", "            .max { $0.width"),
    ("the status bar's box the camera", F, "$0.minY > 0 && $0.maxX < size.width", "$0.maxX <= size.width"),
    ("a region at the leading edge the camera", F, "$0.minX > 0 && $0.minY > 0", "$0.minY > 0"),
    ("a region at the foot the camera", F, " && $0.maxY < size.height", ""),
    # The bar parted.
    ("4 pt from the pill", F, "let clear = min(gap, last - camera.maxX)", "let clear = min(Self.leastClear, last - camera.maxX)"),
    ("the bar's end the gap after the pill", F, "let start = camera.maxX + clear", "let start = last"),
    ("Desktop nearer to the pill than Spotlight", F, "let start = camera.maxX + clear", "let start = camera.maxX + leastClear"),
    ("the room left said to be none", F, "endGap: last - start)", "endGap: 0)"),
    ("the room left counted twice", F, "endGap: last - start)", "endGap: last - start + padding)"),
    ("against the pill at the closest", F, "static let leastClear: CGFloat = 4", "static let leastClear: CGFloat = 0"),
    ("the bar parted wherever the camera is", F, "camera.minY < height, ", ""),
    ("a wider pill as close as any", F, "let clear = min(gap, last - camera.maxX)", "let clear = gap"),
    ("no room for two buttons after the pill", F, "        guard clear >= leastClear else { return nil }\n", ""),
    ("the button before the pill against it", F, "var edge = camera.minX - clear, past", "var edge = camera.minX, past"),
    ("a button on the fold", F, "if let fold, past == nil, edge - buttonWidth < fold.maxX", "if let fold, past == nil, edge < fold.maxX"),
    ("the button beside the pill on the fold", F, "                guard i > 1 else { return nil }\n", ""),
    ("Desktop on the fold", F, "        if let fold, start < fold.maxX, start + group > fold.minX { return nil }\n", ""),
    ("no gap before the fold", F, "                edge = fold.minX - gap\n", "                edge = fold.minX\n"),
    ("the fold's gap at the button after", F, "past = i - 1", "past = i"),
    ("the fold's gap with the bar's own", F, "foldGap = edge - (fold.minX - gap)", "foldGap = edge - fold.minX + 2 * gap"),
    ("no whole thumbnail left", F, ">= thumbWidth + 16 else", ">= 0 else"),
    ("a gap too many at the pill", F, "start - (camera.minX - clear) - gap, pastFold", "start - (camera.minX - clear), pastFold"),
    # The console's line.
    ("the line without Full Screen", F, '\\(barShows ? "" : ", Full Screen")', ''),
]
sys.exit(0 if module.mutate("system-dots", M, sys.argv[1]) else 1)
