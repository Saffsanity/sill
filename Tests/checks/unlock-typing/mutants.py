"""UnlockTyping mutants (Sources/StreamProtocol/UnlockTyping.swift, and LockPolicy.lockScreenUpNow): each must
compile and make unlock-typing/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
U = "Sources/StreamProtocol/UnlockTyping.swift"
L = "Sources/SillHost/LockPolicy.swift"
K = "Sources/SillHost/UnlockKeys.swift"
GUARD = "guard locked, screenLockedNow, !unlocking else { return .unlocked }"
M = [
    # The follow: still locked only when every witness says so, past 5 s.
    ("still locked within 5 s", U, "        return elapsed >= stillLockedAfter ? .stillLocked : nil", "        return .stillLocked"),
    ("still locked while unlocking", U, "        if unlocking || !screenLockedNow || !locked { return .unlocking }", "        if !screenLockedNow || !locked { return .unlocking }"),
    ("still locked though a fresh witness says unlocked", U, "        if unlocking || !screenLockedNow || !locked { return .unlocking }", "        if unlocking || !locked { return .unlocking }"),
    ("still locked though the settled reading is not", U, "        if unlocking || !screenLockedNow || !locked { return .unlocking }", "        if unlocking || !screenLockedNow { return .unlocking }"),
    ("followed for ever", U, "        guard elapsed >= 0, elapsed < followFor else { return nil }", "        guard elapsed >= 0 else { return nil }"),
    ("the follow 2 s", U, "    public static let stillLockedAfter: Double = 5", "    public static let stillLockedAfter: Double = 2"),
    ("the follow never sent", U, "        self.token = token; self.result = result.rawValue; self.follow = follow?.rawValue",
     "        self.token = token; self.result = result.rawValue; self.follow = nil"),
    ("the list's generation 1 still", U, "    public static let generation = 2\n", "    public static let generation = 1\n"),
    # The decision: every witness must say locked.
    ("typed by the settled reading alone (the race again)", U, GUARD, "guard locked, !unlocking else { return .unlocked }"),
    ("typed while unlocking", U, GUARD, "guard locked, screenLockedNow else { return .unlocked }"),
    ("typed by the fresh witnesses alone", U, GUARD, "guard screenLockedNow, !unlocking else { return .unlocked }"),
    ("typed off console", U, "if offConsole { return .offConsole }", ""),
    ("typed for an unpaired session", U, "guard paired else { return .notPaired }", ""),
    ("the first answers left to the last", U, "        if let first = refusedFirst(allowed: allowed, paired: paired, password: password) { return first }\n", ""),
    ("the pairing asked before the switch", U, "        guard allowed else { return .off }\n        guard paired else { return .notPaired }\n", "        guard paired else { return .notPaired }\n        guard allowed else { return .off }\n"),
    ("a line for every refusal", U, "        lastSaidAt.map { now < $0 || now - $0 >= refusalLineSpacing } ?? true", "        true"),
    ("a refusal never said", U, "        lastSaidAt.map { now < $0 || now - $0 >= refusalLineSpacing } ?? true", "        lastSaidAt.map { now < $0 || now - $0 >= refusalLineSpacing } ?? false"),
    ("a megabyte taken for a password", U, "    public static let maxPayload = 8192", "    public static let maxPayload = 1 << 20"),
    ("the longest password cut off", U, "    public static let maxPayload = 8192", "    public static let maxPayload = 1024"),
    ("typed an invalid password", U, "guard isValid(password) else { return .invalid }", ""),
    ("no spacing", U, "if let last = lastTypedAt, now >= last, now - last < spacing { return .tooSoon }", ""),
    ("spacing up to its end", U, "now - last < spacing { return .tooSoon }", "now - last <= spacing { return .tooSoon }"),
    ("a clock set back holds it off", U, "if let last = lastTypedAt, now >= last, now - last < spacing", "if let last = lastTypedAt, now - last < spacing"),
    ("spacing 1 s", U, "public static let spacing: Double = 2", "public static let spacing: Double = 1"),
    # The Mac's switch, Caps Lock, an untypable password.
    ("typed with the switch off", U, "guard allowed else { return .off }", ""),
    ("typed an untypable password", U, "guard typable else { return .untypable }", ""),
    ("typed with Caps Lock on", U, "guard !capsLock else { return .capsLock }", ""),
    ("Caps Lock said before an unlocked Mac", U, "        guard !capsLock else { return .capsLock }\n        return .typed", "        return .typed"),
    # The keys (UnlockKeys).
    ("the field not cleared", K, "            Event(virtualKey: deleteKey, down: true, flags: 0, character: nil),\n            Event(virtualKey: deleteKey, down: false, flags: 0, character: nil),\n", ""),
    ("⌘ left down", K, "            Event(virtualKey: commandKey, down: false, flags: 0, character: nil),\n", ""),
    ("⌘ carried into Delete", K, "Event(virtualKey: deleteKey, down: true, flags: 0, character: nil)", "Event(virtualKey: deleteKey, down: true, flags: commandFlag, character: nil)"),
    ("Return not sent", K, "        out.append(Event(virtualKey: returnKey, down: true, flags: 0, character: nil))\n", ""),
    ("the wrong Return", K, "static let returnKey: UInt16 = 36", "static let returnKey: UInt16 = 76"),
    ("Shift not pressed as a key", K, "                out.append(Event(virtualKey: shiftKey, down: true, flags: flags, character: nil))\n", ""),
    ("Shift left down", K, "                out.append(Event(virtualKey: shiftKey, down: false, flags: flags, character: nil))\n", ""),
    ("Option not pressed as a key", K, "                out.append(Event(virtualKey: optionKey, down: true, flags: flags, character: nil))\n", ""),
    ("Option's flag kept after its up", K, "                flags &= ~optionFlag\n", ""),
    ("a capital without its flag", K, "            out.append(Event(virtualKey: press.virtualKey, down: true, flags: flags, character: character))", "            out.append(Event(virtualKey: press.virtualKey, down: true, flags: 0, character: character))"),
    ("no character on the event", K, "            out.append(Event(virtualKey: press.virtualKey, down: true, flags: flags, character: character))", "            out.append(Event(virtualKey: press.virtualKey, down: true, flags: flags, character: nil))"),
    ("an untypable character skipped", K, "            guard let press = table[character] else { return nil }", "            guard let press = table[character] else { continue }"),
    ("⌘A always kVK_ANSI_A", K, "table[\"a\"].flatMap { $0.modifiers == 0 ? $0.virtualKey : nil } ?? ansiA", "ansiA"),
    ("⌘A with a Shifted a", K, "table[\"a\"].flatMap { $0.modifiers == 0 ? $0.virtualKey : nil } ?? ansiA", "table[\"a\"]?.virtualKey ?? ansiA"),
    # The table (fewest modifiers, the keypad, the order) is LayoutKeys': its mutants are typed-keys' (#556).
    # The password's rule.
    ("length in bytes", U, "password.count <= maxLength", "password.utf8.count <= maxLength"),
    ("control characters allowed", U, "$0.value < 0x20 || $0.value == 0x7F", "$0.value == 0x7F"),
    ("255 characters", U, "public static let maxLength = 256", "public static let maxLength = 255"),
    # The wire.
    ("a result's raw value changed", U, "        case offConsole\n", "        case offConsole = \"otherUser\"\n"),
    ("a new result's raw value changed", U, "        case untypable\n", "        case untypable = \"layout\"\n"),
    ("kind 51 renumbered (250, kept for the mutants)", "Sources/StreamProtocol/StreamMessage.swift", "case unlockTyping = 51", "case unlockTyping = 250"),
    # lockScreenUpNow: nothing unknown counts as locked.
    ("another user's console up", L, "guard console == .thisUser else { return false }", ""),
    ("an unreadable screen up", L, "if screenWitnessed, screen != .locked { return false }", "if screenWitnessed, screen == .unlocked { return false }"),
    ("a test reading overrides the screen", L, "if screenWitnessed, screen != .locked { return false }\n        if let test", "if let test"),
    ("any test reading up", L, "if let test { return test == .screenLocked }", "if test != nil { return true }"),
    ("nothing said, up", L, "        return screenWitnessed\n    }", "        return true\n    }"),
]
sys.exit(0 if module.mutate("unlock-typing", M, sys.argv[1]) else 1)
