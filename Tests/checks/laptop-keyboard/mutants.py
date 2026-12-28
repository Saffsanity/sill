"""LaptopKeyboard.swift's and KeyLegends.swift's mutants: each must compile and make laptop-keyboard/main.swift fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "iOSClient/LaptopKeyboard.swift"
L = "Sources/StreamProtocol/KeyLegends.swift"
H = "iOSClient/HardwareKeyboardPolicy.swift"
T = "iOSClient/TextFieldKeyboard.swift"
PLACE = "{ switchOn && folded && !hardwareKeyboard && !controller }"
OFFERED = "{ clears && !systemKeyboard && !tour }"
M = [
    ("on unless turned off", F, "static let defaultOn = false", "static let defaultOn = true"),
    ("the switch under another key", F, 'static let switchKey = "Sill.laptopKeyboard"', 'static let switchKey = "Sill.laptopMode"'),
    # When it shows
    ("without the switch", F, PLACE, PLACE.replace("switchOn && ", "")),
    ("open flat", F, PLACE, PLACE.replace("folded && ", "")),
    ("in Full Screen", F, "{ takesPlace && !controlsHidden }", "{ takesPlace }"),
    ("under iOS's keyboard", F, OFFERED, OFFERED.replace("!systemKeyboard && ", "")),
    ("with a hardware keyboard", F, PLACE, PLACE.replace("!hardwareKeyboard && ", "")),
    ("over the touch controller", F, PLACE, PLACE.replace(" && !controller", "")),
    ("over what the tour points at", F, OFFERED, OFFERED.replace(" && !tour", "")),
    ("put away and there", F, "var shows: Bool { offered && !away }", "var shows: Bool { offered }"),
    ("the Keyboard cap always Sill's", F, "var bringsBack: Bool { offered && away }", "var bringsBack: Bool { offered }"),
    # iOS's keyboard keeps away
    ("a text field's keyboard over it", T, " && !ownKeyboard }", " }"),
    ("iOS's keyboard stays through a fold", H, "        hold = .automatic\n        return [wantsAutomatic ? .makeAutomatic : .letGo]", "        return []"),
    ("iOS gives it back after a fold", H, "        ownWanted = false\n        lastHeld = .automatic\n", "        ownWanted = false\n"),
    ("the text fields' line gone", F, "folded like a laptop, Laptop Keyboard takes its place.", "folded like a laptop, Laptop Keyboard is used."),
    ("the Apps list's line gone", F, "folded like a laptop, it always waits for that tap.", "folded like a laptop, it waits."),
    # The board
    ("a narrower delete", F, "add(.key(0x2A), 1.5)", "add(.key(0x2A), 1.25)"),
    ("caps and return the same as tab", F, "add(.capsLock, 1.75)", "add(.capsLock, 1.5)"),
    ("left and right shift the same key", F, "add(.modifier(0xE5), 2.25)", "add(.modifier(0xE1), 2.25)"),
    ("the arrows in another order", F, "add(.key(0x50)); add(.key(0x51)); add(.key(0x52));", "add(.key(0x50)); add(.key(0x52)); add(.key(0x51));"),
    ("the letters one off", F, "0x04 + UInt16(letter) - 0x61", "0x05 + UInt16(letter) - 0x61"),
    ("the ` beside the 1", F, "add(.modifier(0xE1), 1.25); add(.key(0x35));", "add(.key(0x35)); add(.modifier(0xE1), 1.25);"),
    ("keys 38 pt tall", F, "static let keyHeight: CGFloat = 40", "static let keyHeight: CGFloat = 38"),
    ("rows 5 pt apart", F, "static let rowGap: CGFloat = 6", "static let rowGap: CGFloat = 5"),
    ("keys 4 pt apart", F, "static let gap: CGFloat = 5", "static let gap: CGFloat = 4"),
    ("a gap after the last key", F, "max(0, width + LaptopKeyboard.gap) / LaptopKeyboard.units", "max(0, width) / LaptopKeyboard.units"),
    ("every row carries on from the last", F, "if key.row != row { row = key.row; x = 0 }", "if key.row != row { row = key.row }"),
    ("every key a letter's width", F, "width: max(0, key.units * unit - LaptopKeyboard.gap)", "width: max(0, unit - LaptopKeyboard.gap)"),
    # Larger keys on a larger screen
    ("the Duo's keys on every screen", F, "return max(keyHeight, min(square, largestKey, holds))", "return keyHeight"),
    ("keys smaller than the Duo's", F, "return max(keyHeight, min(square, largestKey, holds))", "return min(square, largestKey, holds)"),
    ("no largest key", F, "min(square, largestKey, holds)", "min(square, holds)"),
    ("taller than wide", F, "min(square, largestKey, holds)", "min(largestKey, holds)"),
    ("the trackpad gets what is left", F, "min(square, largestKey, holds)", "min(square, largestKey)"),
    ("the largest key 60", F, "static let largestKey: CGFloat = 56", "static let largestKey: CGFloat = 60"),
    ("a smaller trackpad", F, "static let leastPad: CGFloat = 192", "static let leastPad: CGFloat = 150"),
    ("the gaps between rows forgotten", F, "(room - leastPad - CGFloat(rows - 1) * rowGap)", "(room - leastPad)"),
    ("the gap between keys forgotten", F, "((width + gap) / units - gap).rounded()", "((width + gap) / units).rounded()"),
    ("parts of a point", F, "/ CGFloat(rows)).rounded(.down)", "/ CGFloat(rows))"),
    ("rows of the Duo's height apart", F, "y: CGFloat(row) * (keyHeight + LaptopKeyboard.rowGap)", "y: CGFloat(row) * (LaptopKeyboard.keyHeight + LaptopKeyboard.rowGap)"),
    ("caps of the Duo's height", F, "- LaptopKeyboard.gap), height: keyHeight))", "- LaptopKeyboard.gap), height: LaptopKeyboard.keyHeight))"),
    ("fingers by the Duo's rows", F, "/ (keyHeight + LaptopKeyboard.rowGap)), 0)", "/ (LaptopKeyboard.keyHeight + LaptopKeyboard.rowGap)), 0)"),
    ("the board of the Duo's height", F, "{ LaptopKeyboard.height(keys: keyHeight) }", "{ LaptopKeyboard.height }"),
    ("an iPad that folds", F, "With your iPad held upright, the lower", "With your iPad folded, the lower"),
    ("the iPhone's keyboard on an iPad", F, "Show the iPad’s keyboard", "Show the iPhone’s keyboard"),
    ("the text fields' line on an iPad gone", F, "When your iPad is held upright, Laptop Keyboard takes its place.", "When your iPad is held upright, it is used."),
    ("the Apps list's line on an iPad gone", F, "your iPad held upright, it always waits", "your iPad held upright, it waits"),
    # A finger's key
    ("nothing above the board", F, "min(max(Int((point.y + LaptopKeyboard.rowGap / 2) / (keyHeight + LaptopKeyboard.rowGap)), 0), LaptopKeyboard.rows - 1)", "min(max(Int((point.y + LaptopKeyboard.rowGap / 2) / (keyHeight + LaptopKeyboard.rowGap)), 1), LaptopKeyboard.rows - 1)"),
    ("the gap between rows the lower row's", F, "Int((point.y + LaptopKeyboard.rowGap / 2)", "Int((point.y + LaptopKeyboard.rowGap)"),
    ("the gap between keys the right one's", F, "point.x < frames[$0.id].maxX + LaptopKeyboard.gap / 2", "point.x < frames[$0.id].maxX"),
    ("past the last key the first", F, "?? inRow[inRow.count - 1]", "?? inRow[0]"),
    ("a finger held to its cap", F, "static let slide: CGFloat = 14", "static let slide: CGFloat = 2"),
    ("a finger let slide anywhere", F, "frames[key.id].insetBy(dx: -Self.slide, dy: -Self.slide).contains(point)", "frames[key.id].insetBy(dx: -Self.slide, dy: -400).contains(point)"),
    # fn
    ("F1 on the 2", F, "FunctionKey(rawValue: Int(usage - 0x1E) + 1)", "FunctionKey(rawValue: Int(usage - 0x1E))"),
    ("no F12", F, "        case 0x2E: return .f12\n", ""),
    ("home and end the wrong way round", F, "        case 0x50: return 0x4A\n        case 0x4F: return 0x4D\n", "        case 0x50: return 0x4D\n        case 0x4F: return 0x4A\n"),
    ("page up and down the wrong way round", F, "        case 0x52: return 0x4B\n        case 0x51: return 0x4E\n", "        case 0x52: return 0x4E\n        case 0x51: return 0x4B\n"),
    ("no forward delete", F, "        case 0x2A: return 0x4C\n", ""),
    ("only the numbers lit by fn", F, "return function(usage) != nil || fnUsage(usage) != nil", "return function(usage) != nil"),
    # The caps
    ("the caps always the US ones", F, "{ mac?.pair(usage) ?? KeyLegends.us[usage] }", "{ KeyLegends.us[usage] }"),
    ("no caps where the Mac says nothing", F, "{ mac?.pair(usage) ?? KeyLegends.us[usage] }", "{ mac.map { $0.pair(usage) } ?? KeyLegends.us[usage] }"),
    ("Caps Lock on every cap", F, "look.shift || (look.capitals && look.legends.isLetter(usage))", "look.shift || look.capitals"),
    ("Caps Lock on no cap", F, "look.shift || (look.capitals && look.legends.isLetter(usage))", "look.shift"),
    ("a number's two signs the wrong way round", F, ".two(upper: pair.shifted, lower: pair.bare,", ".two(upper: pair.bare, lower: pair.shifted,"),
    ("a number under shift as bare", F, "shifted: look.shift)", "shifted: false)"),
    ("fn shows nothing on the arrows", F, '                case 0x50: return .name("home")\n', ""),
    ("fn shows no icons", F, "if let function = function(usage) { return .function(function) }", ""),
    # The words
    ("VoiceOver reads a number bare under shift", F, "return shifted ? upper : lower", "return lower"),
    ("VoiceOver reads the arrows as without fn", F, "look.fn ? $0.1 : $0.0", "$0.0"),
    ("VoiceOver names one function key's half", F, "return f.label(tap: tap)", "return f.action"),
    ("option called control", F, '                case .control: return String(localized: "Control")\n                case .option: return String(localized: "Option")\n', '                case .control: return String(localized: "Control")\n                case .option: return String(localized: "Control")\n'),
    ("the switch renamed", F, 'static let title = String(localized: "Laptop Keyboard")', 'static let title = String(localized: "Sill Keyboard")'),
    ("the line without iOS's keyboard", F, " Touch and hold its keyboard key for the iPhone’s own: emoji, dictation and other languages.\"", "\""),
    # The trackpad's reach
    ("the trackpad as quick down as it is flat", F, "return width * video.height / video.width", "return 192"),
    ("no picture, no reach", F, "else { return width / 1.6 }", "else { return width }"),
    # The Mac's layout
    ("a US layout said too", L, "return same ? nil : legends", "return legends"),
    ("another layout never said", L, "return same ? nil : legends", "return nil"),
    ("only what shift types compared", L, "legends.bare[$0.offset] == us[$0.element]?.bare && ", ""),
    ("only what no shift types compared", L, " && legends.shifted[$0.offset] == us[$0.element]?.shifted", ""),
    ("a layout that cannot be read said", L, "guard unread <= 6 else { return nil }", ""),
    ("one unread key and it is no layout", L, "guard unread <= 6 else { return nil }", "guard unread == 0 else { return nil }"),
    ("a whole word on a cap", L, "text.count <= longest,", "text.count <= 40,"),
    ("a control character on a cap", L, "$0.value > 0x20 && ", ""),
    ("a space on a cap", L, "$0.value > 0x20 &&", "$0.value >= 0x20 &&"),
    ("a late control character on a cap", L, " && !(0x80...0xA0).contains($0.value)", ""),
    ("a Mac's short word trusted", L, "bare.indices.contains(i), shifted.indices.contains(i),", "bare.indices.contains(i), shifted.count >= 0,"),
    ("a Mac's long word trusted", L, "let one = Self.legend(bare[i]) else { return nil }", "let one = Optional(bare[i]) else { return nil }"),
    ("no sign of its own with shift", L, "Self.legend(shifted[i]) ?? one", 'Self.legend(shifted[i]) ?? ""'),
    ("two US signs changed", L, "!@#$%^&*()_+", "!@#$%^&*()+_"),
]
sys.exit(0 if module.mutate("laptop-keyboard", M, sys.argv[1]) else 1)
