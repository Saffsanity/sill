"""LaptopKeys.swift's mutants: each must compile and make laptop-keys/main.swift fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "iOSClient/LaptopKeys.swift"
M = [
    ("a shorter hold", F, "static let holdSeconds = FunctionCaps.holdSeconds", "static let holdSeconds = 0.3"),
    # What shows
    ("a finger whose work is over still presses its cap", F, "if case .over = $0.use { return false } else { return true }", "if case .over = $0.use { return true } else { return true }"),
    ("a held modifier unlit", F, "var active: KeyModifiers { latched.union(held) }", "var active: KeyModifiers { latched }"),
    ("fn held is not on", F, "var functionOn: Bool { function != .off || functionHeld }", "var functionOn: Bool { function != .off }"),
    ("the caps change back under the finger", F, "functionOn || presses.values.contains(where: \\.byFunction)", "functionOn"),
    ("the F key's cap never lit", F, "(0x3A...0x45).contains(usage)", "(0x3A...0x45).contains(usage + 40)"),
    # A finger lands
    ("caps switches capitals where the Mac's switches languages", F, "if rules.capsLockSwitches { use = .capsLock(done: false) } else", "if false { use = .capsLock(done: false) } else"),
    ("caps never makes capitals", F, "else { capitals.toggle(); use = .capsLock(done: true) }", "else { use = .capsLock(done: true) }"),
    ("an icon at the touch", F, "if let function, !functionHeld, hold != nil {", "if let function, !functionHeld, hold != nil, tap == .key {"),
    ("fn held waits like fn tapped", F, "if let function, !functionHeld, hold != nil {", "if let function, hold != nil {"),
    ("fn held does what a tap does", F, "(functionHeld ? hold ?? tap : tap) == .icon", "tap == .icon"),
    ("fn changes no arrow", F, "function?.usage ?? LaptopKeyboard.fnUsage(usage)", "function?.usage"),
    ("fn changes no number on an older Mac", F, "function?.usage ?? LaptopKeyboard.fnUsage(usage)", "LaptopKeyboard.fnUsage(usage)"),
    ("fn for every key after it", F, "private mutating func spendFunction() { if function == .latched { function = .off } }", "private mutating func spendFunction() { }"),
    ("a locked fn spent", F, "if function == .latched { function = .off }", "function = .off"),
    # A finger lifts
    ("a modifier held for long latches too", F, "if !used, tapped { (latched, locked) =", "if !used { (latched, locked) ="),
    ("a used modifier latches", F, "if !used, tapped { (latched, locked) =", "if tapped { (latched, locked) ="),
    ("a tap never latches", F, "if !used, tapped { (latched, locked) =", "if !used, tapped, false { (latched, locked) ="),
    ("fn held for long latches", F, "if !used, tapped { function =", "if !used { function ="),
    ("a used fn latches", F, "if !used, tapped { function =", "if tapped { function ="),
    ("fn cannot be let go", F, "function = function == .off ? .latched : .off", "function = .latched"),
    ("a hold on caps switches the language too", F, "if !done { if capitals { capitals = false }", "if true { if capitals { capitals = false }"),
    ("with capitals on a tap switches the language", F, "if capitals { capitals = false } else { out.events = [.inputSource(language: nil)] }", "out.events = [.inputSource(language: nil)]"),
    ("a hold on the Keyboard key puts it away as well", F, "if !done { out.step = .putAway }", "out.step = .putAway"),
    ("a tap on an F cap does nothing with Standard Function Keys", F, "out.events = down + letGo(touch)", "out.events = letGo(touch)"),
    ("the F key of a tap left down", F, "out.events = down + letGo(touch)", "out.events = down"),
    ("a key left down at its lift", F, "        case .key, .over:\n            out.events = letGo(touch)\n", "        case .key, .over: break\n"),
    ("a slid key left down", F, "let out = Out(events: letGo(touch))", "let out = Out()"),
    # Holds
    ("a modifier's own key only with a key", F, "(down ? [] : [hold]) + (rules", "(rules"),
    ("never asked again to lock", F, "(rules.holdToLock && !used ? [lock] : [])\n            case .fn", "([Double]())\n            case .fn"),
    ("locks with the switch off", F, "lock = rules.holdToLock && time >= press.at + ModifierLock.holdSeconds", "lock = time >= press.at + Self.holdSeconds"),
    ("a used modifier locks", F, "                guard lock, !used else { continue }\n                (latched, locked) =", "                guard lock else { continue }\n                (latched, locked) ="),
    ("a used fn locks", F, "                guard lock, !used else { continue }\n                function = .locked\n", "                guard lock else { continue }\n                function = .locked\n"),
    ("a locked one latches or lets go at its lift", F, "latched: latched, locked: locked)\n                markUsed(touch)", "latched: latched, locked: locked)"),
    ("fn locks nothing", F, "                function = .locked\n", ""),
    ("a hold does what a tap does", F, "if held ?? tap == .icon {", "if tap == .icon {"),
    ("an icon's hold pressed again at the lift", F, "                    presses[touch]?.use = .over          // an icon's press is over at once\n", ""),
    ("the F key of a hold left down", F, "                    out.events += down\n                    presses[touch]?.use = use\n", "                    out.events += down\n                    presses[touch]?.use = .over\n"),
    ("a hold on caps does nothing", F, "                guard hold, !done else { continue }\n                capitals.toggle()\n", "                guard hold, !done else { continue }\n"),
    ("a hold on the Keyboard key does nothing", F, "                out.step = .systemKeyboard\n", ""),
    ("no tick for a hold", F, "            out.tick = .hold\n", ""),
    # The trackpad, and going away
    ("a click leaves what is held a tap", F, "        let events = heldDown()\n        for touch in order { markUsed(touch) }\n        return events", "        return heldDown()"),
    ("a click without what is held", F, "        let events = heldDown()\n        for touch in order { markUsed(touch) }\n        return events", "        for touch in order { markUsed(touch) }\n        return []"),
    ("gone with keys down", F, "for touch in order.reversed() { events += letGo(touch) }", ""),
    ("gone with fn on", F, "        presses = [:]\n        order = []\n        function = .off\n", "        presses = [:]\n        order = []\n"),
    # On the Mac
    ("a modifier pressed again for each finger", F, "return holders[usage] == 1 ? [.key(hidUsage: usage, down: true, modifiers: onMac.rawValue)] : []", "return [.key(hidUsage: usage, down: true, modifiers: onMac.rawValue)]"),
    ("a modifier let go under a finger", F, "holders[usage] = count > 1 ? count - 1 : nil\n        return count > 1 ? [] :", "holders[usage] = nil\n        return false ? [] :"),
    ("a latched modifier stays for the next key", F, "guard case .key(let usage, let alone, let capital)? = presses[touch]?.use, !alone.isEmpty else { continue }", "guard case .key(let usage, let alone, let capital)? = presses[touch]?.use, alone.contains(.command), !alone.isEmpty else { continue }"),
    ("held modifiers never pressed", F, "        for touch in order { events += ownKeyDown(touch) }\n", ""),
    ("the same key repeated by a second finger", F, "if case .key(usage, _, _)? = presses[touch]?.use { events += letGo(touch) }", ""),
    ("the latch rides no key", F, "        let alone = latched.subtracting(onMac)\n        for key in alone.keys { events += modifierDown(key.usage) }\n        let capital", "        let alone: KeyModifiers = []\n        let capital"),
    ("capitals in shortcuts", F, "capital && onMac.isDisjoint(with: .shortcutMakers) ? .shift", "capital ? .shift"),
    ("capitals of figures", F, " && rules.legends.isLetter(usage)\n", "\n"),
    ("a US keyboard's letters on every Mac", F, "rules.legends.isLetter(usage)", "LaptopKeyboard.Legends().isLetter(usage)"),
    ("the latch never spent by a key", F, "        latched = ModifierLock.spent(locked: locked)\n        return (events, .key(", "        return (events, .key("),
    ("a lock spent by a key", F, "        latched = ModifierLock.spent(locked: locked)\n        return (events, .key(", "        latched = []\n        return (events, .key("),
    ("the latch never spent by an icon", F, "        latched = ModifierLock.spent(locked: locked)\n        return events\n", "        return events\n"),
    ("an icon without what is latched", F, "modifiers: onMac.rawValue))\n        for key in alone.keys.reversed()", "modifiers: 0))\n        for key in alone.keys.reversed()"),
    ("an icon leaves its modifiers down", F, "        for key in alone.keys.reversed() { events += modifierUp(key.usage) }\n        latched", "        latched"),
    ("a key's own modifiers left down", F, "            for key in alone.keys.reversed() { events += modifierUp(key.usage) }\n            return events", "            return events"),
    ("a capital let go as a small letter", F, "[.key(hidUsage: usage, down: false, modifiers: says(capital: capital))]", "[.key(hidUsage: usage, down: false, modifiers: onMac.rawValue)]"),
    ("a held modifier left down", F, "case .modifier(let usage, _, true): return modifierUp(usage)", "case .modifier: return []"),
]
sys.exit(0 if module.mutate("laptop-keys", M, sys.argv[1]) else 1)
