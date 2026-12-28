"""CreaseStrip.swift's mutants: each must compile and make crease-strip/main.swift fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "iOSClient/CreaseStrip.swift"
H = "iOSClient/HardwareKeyboardPolicy.swift"
M = [
    ("off unless turned on", F, "static let defaultOn = true", "static let defaultOn = false"),
    ("the switch under another key", F, '"Sill.creaseStrip"', '"Sill.crease"'),
    ("there without the switch", F, "{ switchOn && keyboard.shows }", "{ keyboard.shows }"),
    ("there without the keyboard", F, "{ switchOn && keyboard.shows }", "{ switchOn }"),
    # Where
    ("lower, from the trackpad", F, "static let foot: CGFloat = 33.5", "static let foot: CGFloat = 40"),
    ("shorter", F, "static let height: CGFloat = 58", "static let height: CGFloat = 30"),
    ("taller, from the picture", F, "static let toPicture: CGFloat = 4", "static let toPicture: CGFloat = -10"),
    ("over a picture that ends lower", F, "max(pictureFoot + CreaseStrip.toPicture, line", "max(line"),
    ("as tall as whatever is free", F, "line + CreaseStrip.foot - CreaseStrip.height, foot", "foot"),
    ("the trial's place forgotten", F, "let foot = line + CreaseStrip.foot + trial.shift", "let foot = line + CreaseStrip.foot"),
    ("the trial's height forgotten", F, "foot - (trial.height ?? .infinity))", "foot - .infinity)"),
    ("the icons' own trial forgotten", F, "low = max(0, min(trial.low,", "low = max(0, min(0,"),
    ("the icons off a short strip", F, "low = max(0, min(trial.low, (strip.height - CreaseStrip.mark) / 2 - 1))", "low = trial.low"),
    ("the keys at the old foot", F, "keysTop = foot + CreaseStrip.toKeys", "keysTop = line + CreaseStrip.foot + CreaseStrip.toKeys"),
    ("a miss over the strip reaches the picture's side", F, "let top = min(pictureFoot, strip.minY)", "let top = strip.minY"),
    ("over the picture", F, "let top = min(pictureFoot, strip.minY)", "let top = min(pictureFoot, strip.minY) - 6"),
    ("a miss under the strip reaches the keys", F, "height: strip.maxY + CreaseStrip.toKeys / 2 - top)", "height: strip.maxY - top)"),
    ("over the keys' own room", F, "height: strip.maxY + CreaseStrip.toKeys / 2 - top)", "height: strip.maxY + CreaseStrip.toKeys - top)"),
    ("nothing at the screen's sides", F, "touch = CGRect(x: 0, y: top, width: width,", "touch = CGRect(x: sides, y: top, width: strip.width,"),
    # The trial
    ("up is down", F, "shift = max(-n, Self.shifts.lowerBound)", "shift = max(n, Self.shifts.lowerBound)"),
    ("down as far as asked", F, "shift = min(n, Self.shifts.upperBound)", "shift = n"),
    ("as tall as asked", F, "min(max(n, Self.heights.lowerBound), Self.heights.upperBound)", "max(n, Self.heights.lowerBound)"),
    ("as short as asked", F, "min(max(n, Self.heights.lowerBound), Self.heights.upperBound)", "min(n, Self.heights.upperBound)"),
    ("the icons as low as asked", F, "low = min(n, Self.lows.upperBound)", "low = n"),
    ("a trial that is no number", F, "n.isFinite, n >= 0", "n >= 0"),
    ("a trial's minus sign", F, "n.isFinite, n >= 0", "n.isFinite"),
    # What
    ("Menus without menus", F, "(menus ? [.menus] : [])", "[.menus]"),
    ("Aa though the bar has none", F, "(textSize ? [.textSize] : [])", "[.textSize]"),
    ("no Stop", F, "recording ? [.stop] : []", "[]"),
    ("Flip beside Camera", F, "toggles.filter { $0 != .flip }.map(Item.toggle)", "toggles.map(Item.toggle)"),
    ("the icons 40 wide", F, "static let slots: ClosedRange<CGFloat> = 44...56", "static let slots: ClosedRange<CGFloat> = 40...40"),
    ("the icons as wide with everything on it", F, "min(max(each.rounded(.down), CreaseStrip.slots.lowerBound), CreaseStrip.slots.upperBound)", "CreaseStrip.slots.upperBound"),
    ("the icons as narrow with little on it", F, "min(max(each.rounded(.down), CreaseStrip.slots.lowerBound), CreaseStrip.slots.upperBound)", "CreaseStrip.slots.lowerBound"),
    ("nothing of a fourth window", F, "static let seen: CGFloat = 3.5", "static let seen: CGFloat = 3"),
    ("the lit ground off the strip", F, "static let mark: CGFloat = 36", "static let mark: CGFloat = 60"),
    ("no room between the groups", F, "static let gap: CGFloat = 12", "static let gap: CGFloat = 0"),
    ("the windows up to the icons", F, "windows = first...max(first, x - CreaseStrip.gap)", "windows = first...max(first, x)"),
    ("the last window under the fade", F, "return more > 0 ? more + CreaseStrip.fade : 0", "return max(0, more)"),
    ("Apps not to the screen's edge", F, "($0 == 0 ? -side : $0)", "$0"),
    ("Settings not to the screen's edge", F, ">= width ? side : 0", ">= width ? 0 : 0"),
    ("a miss is the nearest window's", F, "return (0..<count).contains(index) ? .window(index) : .nothing", "return count > 0 ? .window(min(max(index, 0), count - 1)) : .nothing"),
    ("a gap is the window's beside it", F, "x < windows.upperBound else { return .nothing }", "x < windows.upperBound + CreaseStrip.gap else { return .nothing }"),
    ("the windows' slide forgotten", F, "(x - windows.lowerBound + slid)", "(x - windows.lowerBound)"),
    # A hold
    ("a slide past the last", F, "min(max(index + Int((dx / slot).rounded()), 0), max(count - 1, 0))", "max(index + Int((dx / slot).rounded()), 0)"),
    ("a slide before the first", F, "min(max(index + Int((dx / slot).rounded()), 0), max(count - 1, 0))", "min(index + Int((dx / slot).rounded()), max(count - 1, 0))"),
    ("the card on the fold", F, "y: pictureFoot - 5 - card.height", "y: pictureFoot + 15 - card.height"),
    ("the card off the screen", F, "min(max(x - card.width / 2, 14), max(14, width - 14 - card.width))", "max(x - card.width / 2, 14)"),
    # Aa's ruler
    ("the ruler always under the finger", F, "max(start + before * Self.wish, min(finger, end - after * Self.wish))", "max(start, finger)"),
    ("no room for what is under it", F, "max(start + before * Self.wish, min(finger,", "max(start, min(finger,"),
    ("the ruler over Settings", F, "let end = (layout.x(.settings) ?? layout.width) - CreaseStrip.gap - Self.label", "let end = layout.width"),
    ("the ruler over Apps", F, "let start = layout.windows.lowerBound + Self.label", "let start = -CGFloat(200)"),
    ("a finger off the screen before the last", F, "right = each(layout.width + side - Self.edge - finger, after, step)", "right = step"),
    ("the knob the other way", F, "from + Double(dx / (dx < 0 ? left : right)) * 0.25", "from - Double(dx / (dx < 0 ? left : right)) * 0.25"),
    ("the knob from 1×", F, "CGFloat((value - from) / 0.25) * step }", "CGFloat((value - 1) / 0.25) * step }"),
    # iOS's keyboard, and the words
    ("Apps brings iOS's keyboard over the keys", H, "switchOn && !ownKeyboard || attached", "switchOn || attached"),
    ("the switch renamed", F, 'static let title = String(localized: "Controls in the Crease")', 'static let title = "Crease Strip"'),
    ("the line cut", F, "right in the crease, so you don’t have to put the keyboard away to get to them.", "right in the crease."),
    ("Mic called Microphone", F, "case .toggle(let toggle): return PhoneKeyRow.Copy.word(toggle)", 'case .toggle: return "Microphone"'),
]
sys.exit(0 if module.mutate("crease-strip", M, sys.argv[1]) else 1)
