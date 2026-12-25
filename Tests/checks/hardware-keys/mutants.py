"""HardwareKeyMap.swift's mutants, and ForwardedKeys.hyper's (issues #549 and #482): each must compile and make
hardware-keys/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "iOSClient/HardwareKeyMap.swift"
K = "iOSClient/KeyChords.swift"
M = [
    # Use Option as ⌘
    ("⌥ is ⌘ unless chosen otherwise", F, "static let standard = OptionAsCommand.off", "static let standard = OptionAsCommand.both"),
    ("the left ⌥ chosen, the right one goes", F, "case .left: return [0xE2: 0xE3]", "case .left: return [0xE6: 0xE7]"),
    ("the right ⌥ as the left ⌘", F, "case .right: return [0xE6: 0xE7]", "case .right: return [0xE6: 0xE3]"),
    ("both: the right one forgotten", F, "case .both: return [0xE2: 0xE3, 0xE6: 0xE7]", "case .both: return [0xE2: 0xE3]"),
    ("the key itself still ⌥", F, "sent = option.commands[usage] ?? usage", "sent = usage"),
    ("⌥ comes up as itself, ⌘ left down on the Mac", F, "Change.Key(usage: options.removeValue(forKey: usage) ?? usage, modifiers: 0)", "Change.Key(usage: usage, modifiers: 0)"),
    ("a key with it carries no ⌘", F, "                flags |= KeyModifiers.command.rawValue\n", ""),
    ("a key with it carries ⌥ too (⌥⌘Space)", F, "                if commands.count == options.count { flags &= ~KeyModifiers.option.rawValue }\n", ""),
    ("the other ⌥ lost while one is ⌘", F, "if commands.count == options.count { flags &= ~KeyModifiers.option.rawValue }", "flags &= ~KeyModifiers.option.rawValue"),
    ("the other ⌥ is ⌘ too", F, "let commands = options.filter { $0.key != $0.value }", "let commands = option == .off ? [:] : options"),
    ("an ⌥ never seen, both chosen: ⌥", F, "if options.isEmpty ? option == .both : !commands.isEmpty {", "if !commands.isEmpty {"),
    ("an ⌥ never seen, one chosen: ⌘", F, "options.isEmpty ? option == .both", "options.isEmpty ? option != .off"),
    # What Caps Lock is
    ("Caps Lock stays on the device unless chosen", F, "static let standard = CapsLockUse.automatic", "static let standard = CapsLockUse.device"),
    ("Hyper on a Mac running the iPad app", F, "{ isiOSAppOnMac ? .device : stored }", "{ stored }"),
    ("the Mac follows where Caps Lock stays on the device", F, "self == .automatic || self == .hyper", "self != .mac"),
    ("the Mac does not follow with Hyper", F, "self == .automatic || self == .hyper", "self == .automatic"),
    ("Automatic: a Mac that takes no switch", F, "return mac.takesInputSource && mac.capsLockSwitches && macTypes && !deviceSwitches() ? .mac : .iPadOS", "return mac.capsLockSwitches && macTypes && !deviceSwitches() ? .mac : .iPadOS"),
    ("Automatic: a Mac whose Caps Lock does not switch loses capitals", F, "return mac.takesInputSource && mac.capsLockSwitches && macTypes && !deviceSwitches() ? .mac : .iPadOS", "return mac.takesInputSource && macTypes && !deviceSwitches() ? .mac : .iPadOS"),
    ("Automatic: while the iPad composes", F, "&& macTypes && !deviceSwitches()", "&& !deviceSwitches()"),
    ("Automatic: the iPad's own switch taken from it", F, "&& macTypes && !deviceSwitches()", "&& macTypes"),
    ("the Mac's: an older Mac's too", F, "case .mac: return mac.takesInputSource ? .mac : .iPadOS", "case .mac: return .mac"),
    ("the Mac's: only where the Mac's own Caps Lock switches", F, "case .mac: return mac.takesInputSource ? .mac : .iPadOS", "case .mac: return mac.takesInputSource && mac.capsLockSwitches ? .mac : .iPadOS"),
    ("the Mac types all with every choice", F, "{ use == .mac && mac.takesInputSource }", "{ mac.takesInputSource }"),
    ("the Mac types all on one that cannot be switched", F, "{ use == .mac && mac.takesInputSource }", "{ use == .mac }"),
    # The switch
    ("Caps Lock switches as it goes down", F, "            capsLockAt = held == 0 ? time : nil\n            return Change()", "            capsLockAt = nil\n            return Change(switchesMac: held == 0)"),
    ("Caps Lock with ⇧ switches", F, "capsLockAt = held == 0 ? time : nil", "capsLockAt = time"),
    ("a hold switches", F, "if time - went >= Self.hold { capitals = true } else { change.switchesMac = switchOrLowercase() }", "change.switchesMac = switchOrLowercase()"),
    ("half a second is an hour", F, "static let hold = 0.5", "static let hold = 5.0"),
    ("a quick press is a hold", F, "static let hold = 0.5", "static let hold = 0.05"),
    ("a press cancelled switches", F, "                if cancelled { return change }\n", ""),
    ("the first letter before the switch: no switch", F, "            capsLockAt = nil\n            change.switchesMac = switchOrLowercase()\n        }\n        var sent", "            capsLockAt = nil\n        }\n        var sent"),
    ("the first letter before the switch: switched twice", F, "        if capsLockAt != nil {\n            capsLockAt = nil\n", "        if capsLockAt != nil {\n"),
    ("capitals never turned off", F, "        guard !capitals else { capitals = false; return false }\n", "        guard !capitals else { return false }\n"),
    ("a press that turns capitals off switches too", F, "guard !capitals else { capitals = false; return false }", "guard !capitals else { capitals = false; return true }"),
    ("iPadOS's own state makes capitals where Caps Lock is the Mac's", F, "case .mac: flags = capitals ? flags | KeyModifiers.capsLock.rawValue : flags & ~KeyModifiers.capsLock.rawValue", "case .mac: break"),
    ("a hold makes no capitals", F, "case .mac: flags = capitals ? flags | KeyModifiers.capsLock.rawValue : flags & ~KeyModifiers.capsLock.rawValue", "case .mac: flags &= ~KeyModifiers.capsLock.rawValue"),
    ("a hold's capitals only while iPadOS's are on", F, "if capitals || flags & KeyModifiers.capsLock.rawValue != 0 {", "if flags & KeyModifiers.capsLock.rawValue != 0 {"),
    ("Caps Lock's up handed to iPadOS", F, "            guard capsLockTaken else { return", "            guard capsLockTaken, hyperHeld else { return"),
    ("Caps Lock kept from iPadOS where it is its own", F, "        case .iPadOS:\n            return Change(key: Change.Key(usage: Self.capsLock,", "        case .iPadOS:\n            if !capsLockTaken { return Change() }\n            return Change(key: Change.Key(usage: Self.capsLock,"),
    # The Hyper key
    ("Hyper without ⇧", F, "static let hyper: KeyModifiers = [.control, .shift, .option, .command]", "static let hyper: KeyModifiers = [.control, .option, .command]"),
    ("the key under it plain", F, "        if hyperHeld { flags |= Self.hyper.rawValue }\n", ""),
    ("capitals after Hyper", F, "            case .hyper: flags &= ~KeyModifiers.capsLock.rawValue\n", "            case .hyper: break\n"),
    ("Hyper never comes up", F, "            if hyperHeld { hyperHeld = false; change.hyper = false }\n", "            if hyperHeld { hyperHeld = false }\n"),
    ("its flags stay after it", F, "            if hyperHeld { hyperHeld = false; change.hyper = false }\n", "            if hyperHeld { change.hyper = false }\n"),
    ("Hyper's keys down twice", K, "            guard !down.contains(key.usage) else { return nil }\n            down.append(key.usage)\n            hyperKeys", "            down.append(key.usage)\n            hyperKeys"),
    ("held after the keyboard was let go", F, "        capsLockTaken = false\n        hyperHeld = false\n    }", "        capsLockTaken = false\n    }"),
    ("a switch after the keyboard was let go", F, "        options = [:]\n        capsLockAt = nil\n        capsLockTaken = false\n", "        options = [:]\n"),
    ("Hyper's keys let go of one the keyboard holds", K, "            guard !down.contains(key.usage) else { return nil }\n            down.append(key.usage)\n            hyperKeys", "            if !down.contains(key.usage) { down.append(key.usage) }\n            hyperKeys"),
    ("Hyper's keys never remembered", K, "            hyperKeys.append(key.usage)\n", ""),
    ("Hyper's keys come up in the order pressed", K, "return hyperKeys.reversed().compactMap { ended($0) }", "return hyperKeys.compactMap { ended($0) }"),
    ("Hyper's keys remembered after they came up", K, "            defer { hyperKeys.removeAll() }\n", ""),
    # When the Mac follows
    ("said twice, followed twice", F, "TextInputRules.isKeyboard(selected), selected != language else { return nil }", "TextInputRules.isKeyboard(selected) else { return nil }"),
    ("Emoji followed", F, "guard let selected, TextInputRules.isKeyboard(selected), selected != language", "guard let selected, selected != language"),
    ("the on-screen globe followed", F, "guard pressed || (hardware && time - since >= Self.settles) else { return nil }", "guard pressed || time - since >= Self.settles else { return nil }"),
    ("the Globe key not followed", F, "guard pressed || (hardware && time - since >= Self.settles) else { return nil }", "guard pressed else { return nil }"),
    ("iPadOS's own change as the stream takes over followed", F, "guard pressed || (hardware && time - since >= Self.settles) else { return nil }", "guard pressed || hardware else { return nil }"),
    ("a press not enough by itself", F, "guard pressed || (hardware && time - since >= Self.settles) else { return nil }", "guard hardware && time - since >= Self.settles else { return nil }"),
    ("followed while Settings has the keyboard", F, "    mutating func letGo() { since = nil }", "    mutating func letGo() {}"),
    ("the keyboard before not kept", F, "        language = selected\n        guard let since", "        guard let since"),
    ("anything goes out as a language", F, "return InputSource.tag(selected)", "return selected"),
    # The words
    ("which ⌥ is which swapped", F, 'case .left: return kept + sentenceGap + String(localized: "The left Option key is ⌘ on \\(mac): ⌥Space is ⌘Space, ⌥Tab is ⌘Tab. The right one is still Option.")', 'case .left: return kept + sentenceGap + String(localized: "The right Option key is ⌘ on \\(mac): ⌥Space is ⌘Space, ⌥Tab is ⌘Tab. The left one is still Option.")'),
    ("Automatic and the Mac's named the wrong way round", F, ["case .automatic: return String(localized: \"Automatic\")", "case .mac: return String(localized: \"Language on the Mac\")"], ["case .automatic: return \"Language on the Mac\"", "case .mac: return \"Automatic\""]),
    ("a stored choice renamed (a later build forgets it)", F, "    case device\n", "    case device = \"capitals\"\n"),
]
sys.exit(0 if module.mutate("hardware-keys", M, sys.argv[1]) else 1)
