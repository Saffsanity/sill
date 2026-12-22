"""The rules of the keys after a keyboard switch (KeyboardSwitchWait and KeyTyping in iOSClient/TextComposition.swift, with
the Mac's KeyRepeat), changed in one place each: every one must compile and make keyboard-switch/main.swift fail. The wait's
own rules one by one: Tests/checks/text-composition (W1 to W49). usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "iOSClient/TextComposition.swift"
R = "Sources/SillHost/KeyRepeat.swift"
M = [
    ("Caps Lock that made capitals is waited for (#534's defect)", F, "if now != (capitals ?? false) { self.since = nil }", "_ = now"),
    ("only capitals going on count", F, "if now != (capitals ?? false) { self.since = nil }", "if now { self.since = nil }"),
    ("any key after Caps Lock ends the wait (#513 again)", F, "if now != (capitals ?? false) { self.since = nil }", "self.since = nil"),
    ("a key judged before iPadOS dealt with Caps Lock", F, "            guard time - since >= Self.settles else { return }\n", ""),
    ("no wait after a switch at all (#513)", F, "if !macRepeats || latched || switching { return .text }", "if !macRepeats || latched { return .text }"),
    ("a letter typed as it is says nothing", F, "        if recent(at: time) { latin = true }\n", ""),
    ("a held letter stays text, and never repeats", F, "        shared.append(key)\n        return .key(key.usage)\n", "        return .text\n"),
    ("a letter let go goes down on the Mac for good", F, "        guard key.upAt == nil else { return .text }\n", ""),
    ("iPadOS's repeats typed beside the Mac's", F, "        if shared.contains(where: { $0.letter == text }) { return .again }\n", ""),
    ("one that comes after the release typed", F, "static let echo: Double = 0.3", "static let echo: Double = 0.0"),
    ("a key overtakes one still to be typed", F, " || given.contains { time >= $0.at && time - $0.at < Self.patience }", ""),
    ("a held key's release kept from the text system", F, "        shared[i].upAt = time\n        return true\n", "        shared[i].upAt = time\n        return false\n"),
    ("a key UIKit has another script's character for tells nothing", F, "letter = latin ? characters : String(UnicodeScalar(UInt8(usage - 0x04) + 97))", "letter = latin ? characters : nil"),
    ("Vietnamese's letter taken for a Latin keyboard's", F, "modifiers & any == 0, !languages().contains(where: KeyTyping.composesLatin) {", "modifiers & any == 0 {"),
    ("in Latin, the keyboard before still asked", F, "func inLatin(at time: Double) -> Bool { recent(at: time) && latin }", "func inLatin(at time: Double) -> Bool { recent(at: time) && latin && false }"),
    ("typed text stops no repeat on the Mac", R, "package mutating func stop() { held = nil }", "package mutating func stop() { }"),
]
if __name__ == "__main__":
    sys.exit(0 if module.mutate("keyboard-switch", M, sys.argv[1]) else 1)
