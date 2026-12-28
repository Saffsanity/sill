import Foundation
import StreamProtocol

// What this device's hardware keyboard means to the Mac where iPadOS stands in the way (issues #549 and #482).
//
// iPadOS keeps some keys for itself, before any app: ⌘Space and ⌘Tab, ⇧⌘3 and ⇧⌘4, the Globe key's, all on Apple's
// own list of an iPad's shortcuts (support.apple.com/102393). An app is told of none of them, and the SDK has no way to
// ask (iOS 27.1's: `UIKeyCommand.wantsPriorityOverSystemBehavior` goes over the focus and text-editing systems alone;
// GameController sees the keys UIKit is given; pointer lock takes the pointer, no key). And Caps Lock is a switch
// between the iPad's own keyboards, or capitals. So, of this device's own and never sent to the Mac:
//   - `OptionAsCommand`: an ⌥ key that is ⌘ on the Mac. iPadOS keeps nothing with ⌥ alone, so ⌥Space is ⌘Space
//     there, ⌥Tab the Mac's app switcher for as long as ⌥ is held, ⌥⇧4 its screenshot.
//   - `CapsLockUse`: Caps Lock switching the iPad's keyboards with the Mac's input source set to match, or switching
//     the Mac's alone, or held as the Hyper key (⌃⌥⇧⌘), or staying on this device. A key remapped on the Mac with
//     Karabiner-Elements is remapped where the Mac reads a keyboard, which no key from a device passes through, so its
//     Hyper key is made here.
//
// `HardwareKeyMap` turns each press and release into the key the Mac is to have, before ForwardedKeys sends it
// (InputOverlayView.forward). `InputSourceFollow` says when a change of the iPad's keyboard was made with the hardware
// keyboard, so the Mac's input source follows it.
//
// Pure: Foundation, StreamProtocol and KeyChords' KeyModifiers only, checked with swiftc beside the Mac's KeyStrokes
// (Tests/checks/hardware-keys).

/// Use Option as ⌘ (Settings › This iPad › Keys; issue #549): which of the hardware keyboard's ⌥ keys goes to the Mac
/// as ⌘. Off unless chosen: ⌥ makes characters on a Mac, and with one key chosen the other still does. The device's
/// own, never sent; read as each key goes down.
enum OptionAsCommand: String, CaseIterable, Equatable {
    case off, left, right, both

    static let key = "Sill.optionAsCommand"
    static let standard = OptionAsCommand.off

    /// What is stored, a launch argument's word too; `standard` for nothing or anything else.
    static func stored(_ raw: String?) -> OptionAsCommand { raw.flatMap(OptionAsCommand.init(rawValue:)) ?? standard }

    /// The ⌥ keys that are ⌘ on the Mac, by HID usage, each with the ⌘ key on its side.
    var commands: [UInt16: UInt16] {
        switch self {
        case .off: return [:]
        case .left: return [0xE2: 0xE3]
        case .right: return [0xE6: 0xE7]
        case .both: return [0xE2: 0xE3, 0xE6: 0xE7]
        }
    }

    /// The words, in Settings.
    enum Copy {
        static let title = String(localized: "Use Option as ⌘")
        static func choice(_ choice: OptionAsCommand) -> String {
            switch choice {
            case .off: return String(localized: "Off")
            case .left: return String(localized: "Left Option")
            case .right: return String(localized: "Right Option")
            case .both: return String(localized: "Both")
            }
        }
        /// Under the row: why it is there, with what it makes of the shortcuts people miss. `keeper`: "This iPad", or on
        /// a Mac running the iPad app "This Mac", which keeps the same ones.
        static func footnote(_ choice: OptionAsCommand, mac: String, keeper: String) -> String {
            let kept = String(localized: "\(keeper) keeps ⌘Space, ⌘Tab and a few other shortcuts for itself, so they never reach \(mac).")
            switch choice {
            case .off: return kept + sentenceGap + String(localized: "Choose an Option key to press them with instead: ⌥Space is then ⌘Space on \(mac).")
            case .left: return kept + sentenceGap + String(localized: "The left Option key is ⌘ on \(mac): ⌥Space is ⌘Space, ⌥Tab is ⌘Tab. The right one is still Option.")
            case .right: return kept + sentenceGap + String(localized: "The right Option key is ⌘ on \(mac): ⌥Space is ⌘Space, ⌥Tab is ⌘Tab. The left one is still Option.")
            case .both: return kept + sentenceGap + String(localized: "Option is ⌘ on \(mac): ⌥Space is ⌘Space, ⌥Tab is ⌘Tab.")
            }
        }
    }
}

/// Caps Lock (Settings › This iPad › Keys; issues #482 and #549): what the hardware keyboard's Caps Lock does. The
/// device's own, never sent; read as each key goes down.
enum CapsLockUse: String, CaseIterable, Equatable {
    /// iPadOS's, as ever: it switches the iPad's keyboards, which compose what they compose here, and the Mac goes to
    /// the input source that types what comes next as it is meant (`InputSourceFollow`: after ⌃Space's switch too).
    /// With nothing on the iPad to switch between, the Mac's input source, if the Mac's own Caps Lock switches it. Else
    /// capitals.
    case automatic
    /// The Mac's input source, whatever the Mac's own Caps Lock does: the iPad's keyboards are left out of it, and the
    /// Mac composes what is typed, as from a keyboard plugged into it.
    case mac
    /// Held down, ⌃⌥⇧⌘ (Hyper).
    case hyper
    /// This device's alone: nothing of it reaches the Mac but capitals, as before.
    case device

    static let key = "Sill.capsLock"
    static let standard = CapsLockUse.automatic

    static func stored(_ raw: String?) -> CapsLockUse { raw.flatMap(CapsLockUse.init(rawValue:)) ?? standard }

    /// What a key's press goes by: on a Mac running the iPad app Caps Lock is that Mac's, whose keyboard says only
    /// that it went on or off, so Settings offers no choice there and it types capitals as it did.
    static func acting(_ stored: CapsLockUse, isiOSAppOnMac: Bool) -> CapsLockUse { isiOSAppOnMac ? .device : stored }

    /// The Mac follows a switch of the iPad's keyboard made with the hardware keyboard.
    var macFollows: Bool { self == .automatic || self == .hyper }

    /// The words, in Settings.
    enum Copy {
        static let title = String(localized: "Caps Lock")
        static func choice(_ choice: CapsLockUse, device: String) -> String {
            switch choice {
            case .automatic: return String(localized: "Automatic")
            case .mac: return String(localized: "Language on the Mac")
            case .hyper: return String(localized: "Hyper Key")
            case .device: return String(localized: "This \(device) Only")
            }
        }
        /// Under the row, what the choice does. `macSwitches`: the Mac's own Caps Lock switches its input source.
        static func footnote(_ choice: CapsLockUse, mac: String, device: String, macSwitches: Bool) -> String {
            switch choice {
            case .automatic:
                return String(localized: "When Caps Lock or ⌃Space switches this \(device)’s keyboard, \(mac)’s input source changes too, if it has to, so that what you type comes out right.")
                    + sentenceGap + (macSwitches ? String(localized: "With one language here, Caps Lock switches \(mac)’s input source, as on its own keyboard; hold it for capitals.")
                                   : String(localized: "With one language here, it types capitals."))
            case .mac:
                return String(localized: "Caps Lock switches \(mac)’s input source, and \(mac) composes what you type, as with its own keyboard. This \(device)’s keyboards aren’t used. The characters to choose from show only while you stream the Desktop. Hold Caps Lock for capitals.")
            case .hyper:
                return String(localized: "Hold Caps Lock with another key to press it with ⌃⌥⇧⌘ on \(mac), for shortcuts made with a Hyper key. It types no capitals then.")
            case .device:
                return String(localized: "Caps Lock works on this \(device) alone, and \(mac)’s input source stays as it is.")
            }
        }
    }
}

/// The hardware keyboard's keys as the Mac is to have them: which ⌥ keys are ⌘, and what Caps Lock is.
struct HardwareKeyMap {
    /// Caps Lock's HID usage.
    static let capsLock: UInt16 = KeyboardSwitchWait.capsLock
    /// Seconds Caps Lock is held for capitals where it switches the Mac's input source, as a Mac has it ("Press and
    /// hold to enable typing in all uppercase").
    static let hold = 0.5
    /// The Hyper key's four.
    static let hyper: KeyModifiers = [.control, .shift, .option, .command]

    /// What Caps Lock is now (`role`).
    enum Role: Equatable {
        /// iPadOS's: its press goes on to the text system, and its state makes capitals, as before.
        case iPadOS
        /// The Mac's input source: a short press switches it, a hold turns capitals on.
        case mac
        case hyper
    }

    /// What the session's Mac says of its input source (its window list).
    struct Mac: Equatable {
        /// `inputSource` 1 or more: it takes `InputEvent.inputSource`.
        var takesInputSource = false
        /// `capsLockSwitches`: its own Caps Lock switches its input source.
        var capsLockSwitches = false
    }

    /// Caps Lock's role: `macTypes`, the Mac types the characters now (KeyTyping.keys: the keyboard selected on the iPad
    /// is a Latin one), and `deviceSwitches`, iPadOS has keyboards Caps Lock may switch between
    /// (KeyboardSwitchWait.maySwitch), asked only where it decides.
    static func role(_ use: CapsLockUse, mac: Mac, macTypes: Bool, deviceSwitches: @autoclosure () -> Bool) -> Role {
        switch use {
        case .device: return .iPadOS
        case .hyper: return .hyper
        case .mac: return mac.takesInputSource ? .mac : .iPadOS
        case .automatic:
            return mac.takesInputSource && mac.capsLockSwitches && macTypes && !deviceSwitches() ? .mac : .iPadOS
        }
    }

    /// Whether the Mac types everything the hardware keyboard does, whichever keyboard the iPad has selected
    /// (CapsLockUse.mac), and ⌃Space goes to it too. Only on a Mac that takes the switch: with any other there
    /// would be no way to its input source but its own shortcut, and the iPad's keyboards go on composing.
    static func macTypesAll(_ use: CapsLockUse, mac: Mac) -> Bool { use == .mac && mac.takesInputSource }

    /// What a press or a release becomes.
    struct Change: Equatable {
        /// The Mac's input source switches first.
        var switchesMac = false
        /// The Hyper key's four go down (true) or up (false) first.
        var hyper: Bool?
        /// The key itself, by the usage and the flags the Mac is to have; nil when nothing more comes of it: Caps Lock
        /// where it is the Mac's or Hyper, which neither the Mac nor iPadOS's text system gets as a key.
        var key: Key?
        struct Key: Equatable { var usage: UInt16; var modifiers: UInt64 }
    }

    /// The ⌥ keys down on the keyboard, by usage, each as the usage it went to the Mac as.
    private(set) var options: [UInt16: UInt16] = [:]
    /// When Caps Lock went down as the Mac's switch, until it comes up or another key goes down with it.
    private var capsLockAt: Double?
    /// Caps Lock went down as something of the Mac's: its up is no key either.
    private var capsLockTaken = false
    /// Hyper is held.
    private(set) var hyperHeld = false
    /// Capitals turned on by holding Caps Lock where it is the Mac's switch.
    private(set) var capitals = false

    /// A key going down, with UIKit's flags and its press's time. `role` is asked for Caps Lock itself, and for a key
    /// whose flags say caps lock or while `capitals` is on.
    mutating func pressed(_ usage: UInt16, modifiers: UInt64, at time: Double, option: OptionAsCommand, role: () -> Role) -> Change {
        if usage == Self.capsLock { return capsLockPressed(modifiers, at: time, option: option, role: role()) }
        var change = Change()
        // A key goes down before Caps Lock came up: a quick switch and the first letter after it, not a hold.
        if capsLockAt != nil {
            capsLockAt = nil
            change.switchesMac = switchOrLowercase()
        }
        var sent = usage
        if usage == 0xE2 || usage == 0xE6 {
            sent = option.commands[usage] ?? usage
            options[usage] = sent
        }
        change.key = Change.Key(usage: sent, modifiers: flags(modifiers, option: option, role: role))
        return change
    }

    /// A key coming up, or its press cancelled (`cancelled`: no switch comes of it).
    mutating func released(_ usage: UInt16, at time: Double, cancelled: Bool = false) -> Change {
        var change = Change()
        if usage == Self.capsLock {
            guard capsLockTaken else { return Change(key: Change.Key(usage: usage, modifiers: 0)) }
            capsLockTaken = false
            if hyperHeld { hyperHeld = false; change.hyper = false }
            if let went = capsLockAt {
                capsLockAt = nil
                if cancelled { return change }
                if time - went >= Self.hold { capitals = true } else { change.switchesMac = switchOrLowercase() }
            }
            return change
        }
        change.key = Change.Key(usage: options.removeValue(forKey: usage) ?? usage, modifiers: 0)
        return change
    }

    /// The flags a key's down carries to the Mac, of the flags UIKit gives it: ⌘ for an ⌥ that stands in for it, ⌃⌥⇧⌘
    /// while Hyper is held, and caps lock only where it means capitals. A key command's too (Esc's, whose modifiers
    /// UIKit gives).
    func flags(_ modifiers: UInt64, option: OptionAsCommand, role: () -> Role) -> UInt64 {
        var flags = modifiers
        if flags & KeyModifiers.option.rawValue != 0 {
            let commands = options.filter { $0.key != $0.value }
            // Neither ⌥ seen going down (it was held before the stream had the keyboard): ⌘ only if both keys are.
            if options.isEmpty ? option == .both : !commands.isEmpty {
                flags |= KeyModifiers.command.rawValue
                if commands.count == options.count { flags &= ~KeyModifiers.option.rawValue }
            }
        }
        if hyperHeld { flags |= Self.hyper.rawValue }
        if capitals || flags & KeyModifiers.capsLock.rawValue != 0 {
            switch role() {
            case .iPadOS: break
            case .hyper: flags &= ~KeyModifiers.capsLock.rawValue
            case .mac: flags = capitals ? flags | KeyModifiers.capsLock.rawValue : flags & ~KeyModifiers.capsLock.rawValue
            }
        }
        return flags
    }

    /// The stream let go of the keyboard (Settings, the tour, another app): ForwardedKeys has let every key up, and
    /// UIKit sends no release for them.
    mutating func letGo() {
        options = [:]
        capsLockAt = nil
        capsLockTaken = false
        hyperHeld = false
    }

    private mutating func capsLockPressed(_ modifiers: UInt64, at time: Double, option: OptionAsCommand, role: Role) -> Change {
        switch role {
        case .iPadOS:
            return Change(key: Change.Key(usage: Self.capsLock, modifiers: flags(modifiers, option: option, role: { role })))
        case .mac:
            capsLockTaken = true
            // With ⌘, ⌃, ⌥ or ⇧ it is no switch, as on a Mac.
            let held = modifiers & (KeyModifiers.shift.rawValue | KeyModifiers.shortcutMakers.rawValue)
            capsLockAt = held == 0 ? time : nil
            return Change()
        case .hyper:
            // Down again without its up (a lost one): ForwardedKeys holds each of the four down once.
            capsLockTaken = true
            hyperHeld = true
            return Change(hyper: true)
        }
    }

    /// A short press where Caps Lock is the Mac's: it turns capitals off if a hold turned them on, as on a Mac, else
    /// it switches (true).
    private mutating func switchOrLowercase() -> Bool {
        guard !capitals else { capitals = false; return false }
        return true
    }
}

/// Whether a change of the keyboard selected on this device was made with the hardware keyboard, so that the Mac's
/// input source follows it (CapsLockUse.macFollows; issue #482): iPadOS says which keyboard is selected now
/// (UITextInputMode's notification), not what changed it. It was the hardware keyboard when a press that switches
/// keyboards had just gone down (KeyboardSwitchWait: ⌃Space, Caps Lock), and, whatever the key (Globe is told to no
/// app), while the stream holds the keyboard for a hardware keyboard, with no keyboard drawn to switch on the glass.
/// iPadOS also says it as the stream takes the keyboard and its own last keyboard comes back, so for `settles` after
/// that only a press seen counts.
struct InputSourceFollow {
    /// Seconds after the stream took the keyboard in which a change nobody pressed is iPadOS's own.
    static let settles = 1.0

    private var language: String?
    private var since: Double?

    /// The stream took the keyboard, with this keyboard selected (its primary language).
    mutating func took(_ selected: String?, at time: Double) { language = selected; since = time }
    /// It let go of it.
    mutating func letGo() { since = nil }

    /// iPadOS says `selected` is the keyboard now: the language to tell the Mac, or nil when it is none of the
    /// hardware keyboard's doing, or no change. `pressed`: a switch's press was waited for; `hardware`: the stream
    /// holds the keyboard for a hardware keyboard.
    mutating func changed(to selected: String?, at time: Double, pressed: Bool, hardware: Bool) -> String? {
        guard let selected, TextInputRules.isKeyboard(selected), selected != language else { return nil }
        language = selected
        guard let since else { return nil }
        guard pressed || (hardware && time - since >= Self.settles) else { return nil }
        return InputSource.tag(selected)
    }
}

/// Between two sentences joined into one footnote: a space in English, none in Chinese and Japanese.
private var sentenceGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
