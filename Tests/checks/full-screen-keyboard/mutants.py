"""FullScreenKeyboard.swift's mutants, and EdgeSwipe's words: each must compile and make full-screen-keyboard/main.swift fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "iOSClient/FullScreenKeyboard.swift"
P = "iOSClient/FullScreenPolicy.swift"
FOLD = "if let fold = screen.fold, bottom - FullScreenKeyboard.capHeight < fold.maxY, bottom > fold.minY {"
CLEAR = "let clear = screen.hole.map { $0.maxY <= top || $0.minY >= bottom } ?? false"
SCALE = "let s = min(over.width / shape.width, over.height / shape.height, shown.width > 0 ? shown.width / shape.width : .infinity)"
M = [
    ("off unless turned on", F, "static let defaultOn = true", "static let defaultOn = false"),
    ("the switch under another key", F, 'static let switchKey = "Sill.fullScreenKeyboard"', 'static let switchKey = "Sill.fullScreenKeys"'),
    # The band and the corners
    ("a band as wide as the left edge's", F, "static let band: Double = 16", "static let band: Double = 24"),
    ("the housing's side left out", F, "{ max(band, free) }", "{ band }"),
    ("only the housing's side", F, "{ max(band, free) }", "{ free > 0 ? free : band }"),
    ("no corners left to iOS", F, "static let corner: Double = 44", "static let corner: Double = 0"),
    ("the top corner taken", F, "y >= corner && y <= min(height - corner, rowTop ?? .infinity)", "y <= min(height - corner, rowTop ?? .infinity)"),
    ("the bottom corner taken", F, "y >= corner && y <= min(height - corner, rowTop ?? .infinity)", "y >= corner && y <= min(height, rowTop ?? .infinity)"),
    ("a slide of the key row taken", F, "y >= corner && y <= min(height - corner, rowTop ?? .infinity)", "y >= corner && y <= height - corner"),
    # When it does its work
    ("only at the lift", F, "travel >= pull || (lifted", "(lifted && travel >= pull) || (lifted"),
    ("at 80 pt, as the controls", F, "static let pull: Double = 40", "static let pull: Double = 80"),
    ("no flick", F, "travel >= pull || (lifted && speed >= flickSpeed && travel >= flickTravel)", "travel >= pull"),
    ("a quick finger before its lift", F, "(lifted && speed >= flickSpeed", "(speed >= flickSpeed"),
    ("a flick of any length", F, "speed >= flickSpeed && travel >= flickTravel)", "speed >= flickSpeed)"),
    ("any lift", F, "(lifted && speed >= flickSpeed && travel >= flickTravel)", "(lifted && travel >= flickTravel)"),
    # The row
    ("caps 51 pt tall", F, "static let capHeight: CGFloat = 44", "static let capHeight: CGFloat = 51"),
    ("the gaps the same both ways", F, "upright ? 8 : 6", "8"),
    ("the row's clearance the same both ways", F, "upright ? 10 : 4", "4"),
    ("a wider margin", F, "static let side: CGFloat = 14", "static let side: CGFloat = 20"),
    ("the row on the crease", F, FOLD, "if let fold = screen.fold, bottom < fold.minY {"),
    ("the row over the fold though it fits under", F, FOLD, "if let fold = screen.fold {"),
    ("the row at the screen's foot, under the keyboard", F, "(screen.glass.map { min($0, screen.size.height) } ?? screen.size.height - screen.bottom)", "(screen.size.height - screen.bottom)"),
    ("a row with no keyboard on the home indicator", F, "?? screen.size.height - screen.bottom)", "?? screen.size.height)"),
    ("the row under the camera kept to the safe area", F, CLEAR, "let clear = false"),
    ("the row beside the camera across it", F, CLEAR, "let clear = screen.hole != nil"),
    ("the row over the camera kept to the safe area", F, CLEAR, "let clear = screen.hole.map { $0.maxY <= top } ?? false"),
    ("the row under the housing", F, "let left = clear ? FullScreenKeyboard.side : max(FullScreenKeyboard.side, screen.left)", "let left = FullScreenKeyboard.side"),
    ("the housing's side mixed up", F, "let right = clear ? FullScreenKeyboard.side : max(FullScreenKeyboard.side, screen.right)", "let right = clear ? FullScreenKeyboard.side : max(FullScreenKeyboard.side, screen.left)"),
    ("the arrows always", F, "let withArrows = cap(11) >= FullScreenKeyboard.leastCap", "let withArrows = cap(11) >= 0"),
    ("never the arrows", F, "let withArrows = cap(11) >= FullScreenKeyboard.leastCap", "let withArrows = cap(11) >= 4_000"),
    ("caps down to 36 pt for the arrows", F, "static let leastCap: CGFloat = 44", "static let leastCap: CGFloat = 36"),
    ("the Keyboard key first", F, "key = CGRect(x: whole.maxX - one,", "key = CGRect(x: whole.minX,"),
    ("the caps under the Keyboard key", F, "width: max(0, whole.width - one - gap)", "width: whole.width"),
    ("the row's share for one cap too many", F, "let one = cap(withArrows ? 11 : 7)", "let one = cap(withArrows ? 12 : 8)"),
    # The black
    ("the black from the row itself", F, "static let above: CGFloat = 6", "static let above: CGFloat = 0"),
    ("the black under the row alone", F, "height: max(0, screen.size.height - groundTop))", "height: FullScreenKeyboard.capHeight)"),
    ("the black as wide as the row", F, "ground = CGRect(x: 0, y: groundTop, width: screen.size.width,", "ground = CGRect(x: row.minX, y: groundTop, width: row.width,"),
    # The picture
    ("the picture moved on its side too", F, "picture = upright ? Self.lifted", "picture = true ? Self.lifted"),
    ("the picture never moved", F, "picture = upright ? Self.lifted", "picture = false ? Self.lifted"),
    ("the picture against the row", F, "static let underPicture: CGFloat = 16", "static let underPicture: CGFloat = 0"),
    ("a picture clear of the row moved", F, "guard shown.maxY > foot + 0.5 else { return nil }", ""),
    ("the picture stretched", F, "let size = CGSize(width: shape.width * s, height: shape.height * s)", "let size = CGSize(width: shape.width * s, height: over.height)"),
    ("the picture grown", F, SCALE, "let s = min(over.width / shape.width, over.height / shape.height)"),
    ("a tall picture cut off", F, SCALE, "let s = min(over.width / shape.width, shown.width > 0 ? shown.width / shape.width : .infinity)"),
    ("the smaller of the rooms", F, "guard size.width * size.height > (best.map { $0.width * $0.height } ?? 0) + 0.01 else { continue }", "guard best == nil || size.width * size.height < best!.width * best!.height else { continue }"),
    ("the picture at the top of the room", F, "let y = max(over.minY, min(shown.minY, over.maxY - size.height).rounded(.down))", "let y = over.minY"),
    ("the picture at the room's leading edge", F, "let x = min(max(shown.midX - size.width / 2, over.minX), over.maxX - size.width)", "let x = over.minX"),
    ("the picture over the camera's room", F, "let x = min(max(shown.midX - size.width / 2, over.minX), over.maxX - size.width)", "let x = shown.midX - size.width / 2 + 60"),
    # The words
    ("the switch renamed", F, 'static let title = "Swipe to Show Keyboard"', 'static let title = "Keyboard in Full Screen"'),
    ("the line without the way back", F, " The same swipe puts it away.\"", "\""),
    ("the card at the wrong edge", F, 'static let hintLine = "Swipe in from the right edge."', 'static let hintLine = "Swipe in from the left edge."'),
    ("the action the wrong way round", F, "shown ? hide : show", "shown ? show : hide"),
    ("the console always at the left edge", P, "landing.x, edge, landing.y,", "landing.x, \"left\", landing.y,"),
]
sys.exit(0 if module.mutate("full-screen-keyboard", M, sys.argv[1]) else 1)
