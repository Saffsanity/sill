import CoreGraphics
import Foundation
import StreamProtocol

/// A keyboard of Sill's own over the trackpad, in the iPhone Duo's laptop pose and on an iPad held upright (issue #403: "displays both the full on-screen
/// keyboard and a trackpad simultaneously on the bottom half of the screen"; Noah, 2026-12-21, of the mockups: "A as an
/// optional mode with a switch in settings"). iOS's keyboard is 396 points tall there and 455 lie under the fold, so no
/// trackpad fits beside it. This one is a Mac's: every key of a laptop, 40 points tall and wide, in 224 points, with 192 of
/// trackpad under it.
///
/// - **Where.** Only with the switch on (`switchKey`, off unless turned on), on the inner display half folded and held upright
///   (open flat too with Use When Open Flat, LaptopFlat), or on an iPad upright, as large as that display or larger
///   (LaptopScreen), the controls showing (`Situation.shows`). It stands in the window bar's
///   and the key row's place. Its Keyboard key puts it away, and the bar and the key row are back; their Keyboard cap brings it
///   back. Every fold into the pose starts with it.
/// - **iOS's keyboard stays one hold away.** A finger held on the Keyboard key brings it up (emoji, dictation, other
///   languages), over the key row as without the mode; put away, Sill's is back. **Nothing else brings it there**
///   (`Situation.takesPlace`; Noah, 2026-12-27: it came up over this one as he tapped a text field on the Mac): not Keyboard
///   for Text Fields nor Keyboard When Apps Opens, not what Settings, Menus, the tour or Full Screen put aside, and one that
///   is up as the Duo is folded goes (`clears`). Neither switch changes: out of the pose, or with this one off, they act again.
/// - **Its keys are keys** (LaptopKeys): each goes to the Mac as the key it is, down from the touch to the release, so the
///   Mac's own layout, input source, shortcuts and key repeat do the rest, as with a keyboard plugged into it.
/// - **On a larger screen the keys grow** with its width, as tall as wide up to `largestKey`, and the trackpad gets the rest, never
///   less than the Duo's (`keyHeight(width:room:)`).
/// - **What stands on the caps** is a US keyboard, and while the Mac says its layout is another (`KeyLegends`, its window list's), that one.
///
/// This file: when it shows, which keys it has and where, what stands on them, and the words. Pure (Foundation, CoreGraphics
/// and StreamProtocol), checked in Tests/checks/laptop-keyboard; LaptopKeyboardView.swift draws it.
enum LaptopKeyboard {
    /// Laptop Keyboard (Settings › Keyboard and Dictation › Keys, on an iPhone Duo and an iPad: LaptopScreen.offered), this device's own, never sent.
    static let switchKey = "Sill.laptopKeyboard"
    static let defaultOn = false

    /// What the stream screen has when it asks.
    struct Situation: Equatable {
        var switchOn = false
        /// The laptop pose: the fold across the screen and in the way, or taken so open flat (LaptopFlat), or a screen without
        /// one that is large enough (LaptopScreen.place).
        var folded = false
        /// Full Screen, where the hinge does not count.
        var controlsHidden = false
        /// iOS's keyboard is up, the person's own.
        var systemKeyboard = false
        /// A hardware keyboard is attached: its keys go to the Mac already.
        var hardwareKeyboard = false
        /// The touch controller stands in the trackpad's place.
        var controller = false
        /// The tour points at the bar and the key row.
        var tour = false
        /// The person put it away since the last fold.
        var away = false

        /// Whether the keyboard of this place is Sill's, shown or put away: iOS's comes up at the person's own asking alone.
        /// In Full Screen and the tour too, so that nothing of iOS's comes back over it as they end.
        var takesPlace: Bool { switchOn && folded && !hardwareKeyboard && !controller }
        /// Whether a keyboard of iOS's that is up as this begins goes. Not in Full Screen, where Sill's does not show.
        var clears: Bool { takesPlace && !controlsHidden }
        /// Whether the mode has this screen, with no keyboard of iOS's over it.
        private var offered: Bool { clears && !systemKeyboard && !tour }
        /// Whether Sill's keyboard shows.
        var shows: Bool { offered && !away }
        /// Whether the key row's Keyboard cap brings Sill's keyboard back, in place of iOS's; with iOS's up it puts that away.
        var bringsBack: Bool { offered && away }
    }

    // MARK: The keys

    /// What a key does.
    enum Code: Hashable {
        /// A key of the Mac's, by its USB HID usage.
        case key(UInt16)
        /// Shift, control, option or command, by its own key's usage (left or right).
        case modifier(UInt16)
        case capsLock
        /// Turns the number row into F1 to F12, delete and the arrows into forward delete, home, end, page up and page down.
        case fn
        /// A tap puts the keyboard away, a hold brings iOS's.
        case keyboard
    }

    struct Key: Hashable, Identifiable {
        /// Its place on the board, row by row.
        let id: Int
        let row: Int
        let code: Code
        /// Its width: 1 is a letter's.
        let units: CGFloat
    }

    /// The board of the approved mockup: five rows, each `units` wide.
    static let units: CGFloat = 14.5
    static let keys: [Key] = {
        var keys: [Key] = [], row = 0
        func add(_ code: Code, _ units: CGFloat = 1) { keys.append(Key(id: keys.count, row: row, code: code, units: units)) }
        func run(_ usages: ClosedRange<UInt16>) { for usage in usages { add(.key(usage)) } }
        func letters(_ all: String) { for letter in all.utf8 { add(.key(0x04 + UInt16(letter) - 0x61)) } }
        // esc, 1 to 0, - =, delete
        add(.key(0x29)); run(0x1E...0x27); run(0x2D...0x2E); add(.key(0x2A), 1.5)
        row = 1         // tab, q to p, [ ] \
        add(.key(0x2B), 1.5); letters("qwertyuiop"); run(0x2F...0x31)
        row = 2         // caps, a to l, ; ', return
        add(.capsLock, 1.75); letters("asdfghjkl"); run(0x33...0x34); add(.key(0x28), 1.75)
        row = 3         // shift, `, z to m, , . /, shift
        add(.modifier(0xE1), 1.25); add(.key(0x35)); letters("zxcvbnm"); run(0x36...0x38); add(.modifier(0xE5), 2.25)
        row = 4         // fn, ctrl, opt, cmd, space, cmd, the arrows, the Keyboard key
        add(.fn); add(.modifier(0xE0)); add(.modifier(0xE2)); add(.modifier(0xE3), 1.25); add(.key(0x2C), 4); add(.modifier(0xE7), 1.25)
        add(.key(0x50)); add(.key(0x51)); add(.key(0x52)); add(.key(0x4F)); add(.keyboard)
        return keys
    }()

    /// F1 to F12 on the number row while fn is on: 1 to 0, - and =.
    static func function(_ usage: UInt16) -> FunctionKey? {
        switch usage {
        case 0x1E...0x27: return FunctionKey(rawValue: Int(usage - 0x1E) + 1)
        case 0x2D: return .f11
        case 0x2E: return .f12
        default: return nil
        }
    }

    /// The other keys fn makes others of, as an Apple keyboard does (its FnKeyboardUsageMap): ← home, → end, ↑ page up, ↓
    /// page down, delete forward delete.
    static func fnUsage(_ usage: UInt16) -> UInt16? {
        switch usage {
        case 0x50: return 0x4A
        case 0x4F: return 0x4D
        case 0x52: return 0x4B
        case 0x51: return 0x4E
        case 0x2A: return 0x4C
        default: return nil
        }
    }

    /// The modifier an own key of one is (KeyModifiers.flag), never nil for the board's.
    static func flag(_ usage: UInt16) -> KeyModifiers { KeyModifiers.flag(forKey: usage) ?? [] }

    // MARK: Where they are

    /// Under the fold's lower edge, a key's height, between rows and between keys, a cap's corner, under the board to the
    /// trackpad: the mockup's.
    static let top: CGFloat = 7
    static let keyHeight: CGFloat = 40
    static let rowGap: CGFloat = 6
    static let gap: CGFloat = 5
    static let radius: CGFloat = 9
    static let rows = 5
    /// The tallest a key gets: a 13-inch iPad's are wider still, and its trackpad has the room.
    static let largestKey: CGFloat = 56
    /// The trackpad under the board on the Duo, and the least of any larger screen.
    static let leastPad: CGFloat = 192

    /// How tall a board is, the Duo's and one with keys of `key`.
    static var height: CGFloat { height(keys: keyHeight) }
    static func height(keys key: CGFloat) -> CGFloat { CGFloat(rows) * key + CGFloat(rows - 1) * rowGap }

    /// A key's height on a board `width` wide with `room` under its top for it and the trackpad: as tall as a letter is wide, to
    /// `largestKey`, and no taller than leaves the trackpad `leastPad`; never under the Duo's `keyHeight`. Whole points.
    static func keyHeight(width: CGFloat, room: CGFloat) -> CGFloat {
        let square = ((width + gap) / units - gap).rounded()
        let holds = ((room - leastPad - CGFloat(rows - 1) * rowGap) / CGFloat(rows)).rounded(.down)
        return max(keyHeight, min(square, largestKey, holds))
    }

    /// The board laid across `width`, its keys `keyHeight` tall.
    struct Board: Equatable {
        let width: CGFloat
        let keyHeight: CGFloat
        /// Each key's cap, by its id.
        let frames: [CGRect]

        var height: CGFloat { LaptopKeyboard.height(keys: keyHeight) }

        init(width: CGFloat, keyHeight: CGFloat = LaptopKeyboard.keyHeight) {
            self.width = width
            self.keyHeight = keyHeight
            let unit = max(0, width + LaptopKeyboard.gap) / LaptopKeyboard.units
            var x: CGFloat = 0, row = 0, frames: [CGRect] = []
            for key in LaptopKeyboard.keys {
                if key.row != row { row = key.row; x = 0 }
                frames.append(CGRect(x: x, y: CGFloat(row) * (keyHeight + LaptopKeyboard.rowGap),
                                     width: max(0, key.units * unit - LaptopKeyboard.gap), height: keyHeight))
                x += key.units * unit
            }
            self.frames = frames
        }

        /// The key a finger at `point` is for: the nearest one, so nothing falls between two, nor just off the board.
        func key(at point: CGPoint) -> Key {
            let row = min(max(Int((point.y + LaptopKeyboard.rowGap / 2) / (keyHeight + LaptopKeyboard.rowGap)), 0), LaptopKeyboard.rows - 1)
            let inRow = LaptopKeyboard.keys.filter { $0.row == row }
            return inRow.first { point.x < frames[$0.id].maxX + LaptopKeyboard.gap / 2 } ?? inRow[inRow.count - 1]
        }

        /// How far off its cap a finger may slide before its key is let go.
        static let slide: CGFloat = 14
        func holds(_ key: Key, at point: CGPoint) -> Bool { frames[key.id].insetBy(dx: -Self.slide, dy: -Self.slide).contains(point) }
    }

    /// What a finger's way down the pad under the board is measured against (`TrackpadSurface.verticalSpan`): the picture's own
    /// shape across the pad's width, as a phone's tall pad has it, so the pointer goes as far down as across. The pad's own
    /// 192 points would make it more than twice as quick down as across.
    static func padSpan(width: CGFloat, video: CGSize) -> CGFloat {
        guard video.width > 0, video.height > 0 else { return width / 1.6 }
        return width * video.height / video.width
    }

    // MARK: What stands on them

    /// What a key types, bare and with shift: a US keyboard's, but where the Mac says that its layout types something else.
    struct Legends: Equatable {
        var mac: KeyLegends?

        func pair(_ usage: UInt16) -> (bare: String, shifted: String)? { mac?.pair(usage) ?? KeyLegends.us[usage] }
        /// Whether Caps Lock makes a capital of what the key types.
        func isLetter(_ usage: UInt16) -> Bool {
            guard let bare = pair(usage)?.bare, bare.count == 1, let c = bare.first else { return false }
            return c.isLetter
        }
    }

    /// A cap's face.
    enum Face: Equatable {
        case letter(String)
        /// Both of a number's: the shifted one over the other; `shifted`: the upper one is what it types now.
        case two(upper: String, lower: String, shifted: Bool)
        case name(String)
        case symbol(String)
        case function(FunctionKey)
        case blank
    }

    /// What the board shows now: shift, capitals and fn change the caps.
    struct Look: Equatable {
        var shift = false
        var capitals = false
        var fn = false
        var legends = Legends()
    }

    static func face(_ key: Key, _ look: Look) -> Face {
        switch key.code {
        case .capsLock: return .name("caps")
        case .fn: return .name("fn")
        case .keyboard: return .symbol("keyboard")
        case .modifier(let usage):
            switch flag(usage) {
            case .shift: return .name("shift")
            case .control: return .name("ctrl")
            case .option: return .name("opt")
            default: return .name("cmd")
            }
        case .key(let usage):
            if look.fn {
                if let function = function(usage) { return .function(function) }
                switch usage {
                case 0x50: return .name("home")
                case 0x4F: return .name("end")
                case 0x52: return .name("pg up")
                case 0x51: return .name("pg dn")
                case 0x2A: return .symbol("delete.right")
                default: break
                }
            }
            switch usage {
            case 0x29: return .name("esc")
            case 0x2B: return .name("tab")
            case 0x28: return .symbol("return")
            case 0x2A: return .symbol("delete.left")
            case 0x2C: return .blank
            case 0x50: return .symbol("chevron.left")
            case 0x51: return .symbol("chevron.down")
            case 0x52: return .symbol("chevron.up")
            case 0x4F: return .symbol("chevron.right")
            default: break
            }
            guard let pair = look.legends.pair(usage) else { return .blank }
            // A number has both on its cap, as on a Mac; a letter shows the capital it types; the rest the one of the two.
            if function(usage) != nil { return .two(upper: pair.shifted, lower: pair.bare, shifted: look.shift) }
            return .letter(look.shift || (look.capitals && look.legends.isLetter(usage)) ? pair.shifted : pair.bare)
        }
    }

    /// Whether fn changes what `key` does: the rest of the board dims while fn is on.
    static func fnChanges(_ key: Key) -> Bool {
        guard case .key(let usage) = key.code else { return true }
        return function(usage) != nil || fnUsage(usage) != nil
    }

    // MARK: The words

    enum Copy {
        /// Settings › Keyboard and Dictation.
        static let title = String(localized: "Laptop Keyboard")
        static let footnote = String(localized: "With your iPhone folded like a laptop, the lower half is a Mac keyboard and a trackpad together. Touch and hold its keyboard key for the iPhone’s own: emoji, dictation and other languages.")
        /// The same on an iPad, which does not fold: held upright is all it takes.
        static let footnoteIPad = String(localized: "With your iPad held upright, the lower half is a Mac keyboard and a trackpad together. Touch and hold its keyboard key for the iPad’s own: emoji, dictation and other languages.")
        static let textFieldsIPad = String(localized: "When your iPad is held upright, Laptop Keyboard takes its place.")
        static let appsIPad = String(localized: "With Laptop Keyboard on and your iPad held upright, it always waits for that tap.")
        /// Under Keyboard for Text Fields and Keyboard When Apps Opens while Laptop Keyboard is on, after their own lines.
        static let textFields = String(localized: "When your iPhone is folded like a laptop, Laptop Keyboard takes its place.")
        static let apps = String(localized: "With Laptop Keyboard on and your iPhone folded like a laptop, it always waits for that tap.")

        /// VoiceOver's name of a key: what it does now. `tap`: what a tap on a function cap presses (FunctionKey.presses).
        static func label(_ key: Key, _ look: Look, tap: FunctionKey.Press) -> String {
            switch face(key, look) {
            case .letter(let s): return s
            case .two(let upper, let lower, let shifted): return shifted ? upper : lower
            case .function(let f): return f.label(tap: tap)
            case .blank: return String(localized: "Space")
            case .symbol, .name: break
            }
            switch key.code {
            case .capsLock: return String(localized: "Caps Lock")
            case .fn: return String(localized: "Function")
            case .keyboard: return String(localized: "Hide the keyboard")
            case .modifier(let usage):
                switch flag(usage) {
                case .shift: return String(localized: "Shift")
                case .control: return String(localized: "Control")
                case .option: return String(localized: "Option")
                default: return String(localized: "Command")
                }
            case .key(let usage):
                let named: [UInt16: (String, String)] = [0x29: (String(localized: "Escape"), String(localized: "Escape")), 0x2B: (String(localized: "Tab"), String(localized: "Tab")), 0x28: (String(localized: "Return"), String(localized: "Return")),
                                                         0x2A: (String(localized: "Delete (a key)", defaultValue: "Delete", comment: "VoiceOver's name of the key that erases the letter before the cursor"), String(localized: "Forward delete")), 0x50: (String(localized: "Left arrow"), String(localized: "Home (a key)", defaultValue: "Home", comment: "VoiceOver's name of the key that goes to the start of a page")), 0x51: (String(localized: "Down arrow"), String(localized: "Page down")),
                                                         0x52: (String(localized: "Up arrow"), String(localized: "Page up")), 0x4F: (String(localized: "Right arrow"), String(localized: "End (a key)", defaultValue: "End", comment: "VoiceOver's name of the key that goes to the end of a page"))]
                return named[usage].map { look.fn ? $0.1 : $0.0 } ?? ""
            }
        }
        /// The Keyboard key's action for VoiceOver, its hold.
        static let systemKeyboard = String(localized: "Show the iPhone’s keyboard")
        static let systemKeyboardIPad = String(localized: "Show the iPad’s keyboard")
    }
}
