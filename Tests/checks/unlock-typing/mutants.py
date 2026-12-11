"""UnlockTyping mutants (Sources/StreamProtocol/UnlockTyping.swift, and LockPolicy.lockScreenUpNow): each must
compile and make unlock-typing/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
U = "Sources/StreamProtocol/UnlockTyping.swift"
L = "Sources/SillHost/LockPolicy.swift"
GUARD = "guard locked, screenLockedNow, !unlocking else { return .unlocked }"
M = [
    # The decision: every witness must say locked.
    ("typed by the settled reading alone (the race again)", U, GUARD, "guard locked, !unlocking else { return .unlocked }"),
    ("typed while unlocking", U, GUARD, "guard locked, screenLockedNow else { return .unlocked }"),
    ("typed by the fresh witnesses alone", U, GUARD, "guard screenLockedNow, !unlocking else { return .unlocked }"),
    ("typed off console", U, "if offConsole { return .offConsole }", ""),
    ("typed for an unpaired session", U, "guard paired else { return .notPaired }", ""),
    ("typed an invalid password", U, "guard isValid(password) else { return .invalid }", ""),
    ("no spacing", U, "if let last = lastTypedAt, now >= last, now - last < spacing { return .tooSoon }", ""),
    ("spacing up to its end", U, "now - last < spacing { return .tooSoon }", "now - last <= spacing { return .tooSoon }"),
    ("a clock set back holds it off", U, "if let last = lastTypedAt, now >= last, now - last < spacing", "if let last = lastTypedAt, now - last < spacing"),
    ("spacing 1 s", U, "public static let spacing: Double = 2", "public static let spacing: Double = 1"),
    # The keys.
    ("the field not cleared", U, ".key(hidUsage: deleteUsage, down: true, modifiers: 0),\n                .key(hidUsage: deleteUsage, down: false, modifiers: 0),\n", ""),
    ("⌘ left down", U, ".key(hidUsage: commandUsage, down: false, modifiers: 0),\n", ""),
    ("⌘ carried into Delete", U, ".key(hidUsage: deleteUsage, down: true, modifiers: 0)", ".key(hidUsage: deleteUsage, down: true, modifiers: commandFlag)"),
    ("Return not sent", U, ".key(hidUsage: returnUsage, down: true, modifiers: 0),\n                .key(hidUsage: returnUsage, down: false, modifiers: 0)]", "]"),
    ("typed though invalid", U, "guard isValid(password) else { return [] }", ""),
    ("the wrong Return", U, "public static let returnUsage: UInt16 = 40", "public static let returnUsage: UInt16 = 88"),
    # The password's rule.
    ("length in bytes", U, "password.count <= maxLength", "password.utf8.count <= maxLength"),
    ("control characters allowed", U, "$0.value < 0x20 || $0.value == 0x7F", "$0.value == 0x7F"),
    ("255 characters", U, "public static let maxLength = 256", "public static let maxLength = 255"),
    # The wire.
    ("a result's raw value changed", U, "        case offConsole\n", "        case offConsole = \"otherUser\"\n"),
    ("kind 52", "Sources/StreamProtocol/StreamMessage.swift", "case unlockTyping = 51", "case unlockTyping = 52"),
    # lockScreenUpNow: nothing unknown counts as locked.
    ("another user's console up", L, "guard console == .thisUser else { return false }", ""),
    ("an unreadable screen up", L, "if screenWitnessed, screen != .locked { return false }", "if screenWitnessed, screen == .unlocked { return false }"),
    ("a test reading overrides the screen", L, "if screenWitnessed, screen != .locked { return false }\n        if let test", "if let test"),
    ("any test reading up", L, "if let test { return test == .screenLocked }", "if test != nil { return true }"),
    ("nothing said, up", L, "        return screenWitnessed\n    }", "        return true\n    }"),
]
sys.exit(0 if module.mutate("unlock-typing", M, sys.argv[1]) else 1)
