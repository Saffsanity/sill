"""Mutants of KeyboardTrapRules.swift (iOSClient): each changes it in one place and must make the check (main.swift) fail.
usage: mutants.py [NAME-PREFIX ...]   (only the mutants whose names begin so; all of them without)"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))
OUT = os.path.join(ROOT, ".build", "checks", "keyboard-trap")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "iOSClient/KeyboardTrapRules.swift")
orig = open(SRC, encoding="utf-8").read()
RUNS = "func runs(at time: Double) -> Bool { on && frames && (up || time < until) }"
MUTANTS = [
    # The switches.
    ("S1 another key than Debug Mode's", 'static let switchKey = "debugMode"', 'static let switchKey = "debugmode"'),
    ("S2 a launch argument's string not read", "        case let text as String: return NSString(string: text).boolValue\n", ""),
    ("S3 the pane's Bool not read", "        case let number as NSNumber: return number.boolValue\n", ""),
    ("S4 nothing stored is on", "        default: return fallback\n", "        default: return true\n"),
    ("S5 the link's argument renamed", 'static let framesKey = "SillKeyboardTrapFrames"', 'static let framesKey = "SillKeyboardTrapFrame"'),
    # When the display link runs.
    ("R1 a link with Debug Mode off", RUNS, RUNS.replace("on && frames", "frames")),
    ("R2 a link though none is wanted", RUNS, RUNS.replace("on && frames && ", "on && ")),
    ("R3 a link at rest", RUNS, RUNS.replace("(up || time < until)", "true")),
    ("R4 no link while a keyboard is up", RUNS, RUNS.replace("(up || time < until)", "(time < until)")),
    ("R5 no link after a keyboard went", RUNS, RUNS.replace("(up || time < until)", "up")),
    ("R6 a hide counts as a keyboard up", "            up = !hiding && height > 1\n", "            up = height > 1\n"),
    ("R7 a line with no height counts as up", "            up = !hiding && height > 1\n", "            up = !hiding\n"),
    ("R8 a point's height counts as up", "            up = !hiding && height > 1\n", "            up = !hiding && height > 0\n"),
    ("R9 a report is no sign", "            up = !hiding && height > 1\n            until = max(until, time + Self.tail)\n", "            up = !hiding && height > 1\n"),
    ("R10 a sign runs nothing", "        mutating func sign(at time: Double) {\n            until = max(until, time + Self.tail)\n", "        mutating func sign(at time: Double) {\n"),
    ("R11 a sign cuts a mark's time short", "        mutating func sign(at time: Double) {\n            until = max(until, time + Self.tail)\n", "        mutating func sign(at time: Double) {\n            until = time + Self.tail\n"),
    ("R12 a mark runs nothing", "            until = max(until, time + Trim.after)\n", ""),
    ("R14 a tail of ten seconds", "static let tail = 1.5", "static let tail = 10.0"),
    ("R15 no tail", "static let tail = 1.5", "static let tail = 0.0"),
    ("R16 turned on again, an old keyboard still counts", "            if now != on { up = false; until = -Double.infinity }\n", ""),
    ("R17 the link's wish forgets the keyboard", "            if now != on { up = false; until = -Double.infinity }\n", "            up = false; until = -Double.infinity\n"),
    ("R18 recorded with Debug Mode off", "        var records: Bool { on }", "        var records: Bool { true }"),
    ("R19 Debug Mode never taken", "            on = now\n", ""),
    ("R20 the link's wish never taken", "            frames = wanted\n", ""),
    # What a refresh says.
    ("C1 what did not change is written again", "        for (key, value) in new where old[key] != value { all.append((key, value)) }\n", "        for (key, value) in new { all.append((key, value)) }\n"),
    ("C2 what is gone is not said", "        for key in old.keys where new[key] == nil { all.append((key, nil)) }\n", ""),
    ("C3 in no order", "        return all.sorted { $0.key < $1.key }\n", "        return all\n"),
    ("C4 a still keyboard writes a line", "        guard !changes.isEmpty else { return nil }\n", ""),
    ("C5 a bar in a value parts the line", 'text.replacingOccurrences(of: "|", with: "/")', 'text'),
    ("C6 a line break in a value", '.replacingOccurrences(of: "\\n", with: " ")', ''),
    ("C7 an equals sign in a key", '        if key { out = out.replacingOccurrences(of: "=", with: ":") }\n', ''),
    ("C8 a key read as gone", '        if key, out.hasSuffix(" gone") { out += "." }\n', ''),
    ("C9 the uptime to a hundredth", 'String(format: "f %.4f #%d | ", uptime, number)', 'String(format: "f %.2f #%d | ", uptime, number)'),
    ("C10 a broken line read as a refresh", "            } else {\n                return nil\n            }\n        }\n        return (uptime, number, changes)", "            }\n        }\n        return (uptime, number, changes)"),
    ("C11 a place to whole points", "let rounded = (value * 2).rounded() / 2", "let rounded = value.rounded()"),
    # The console's lines.
    ("K1 what was typed goes in", 'static let never = ["textinput", "hwkey", "clipboard", "input", "dictation"]', 'static let never = ["hwkey", "clipboard", "input", "dictation"]'),
    ("K2 every key goes in", 'static let never = ["textinput", "hwkey", "clipboard", "input", "dictation"]', 'static let never = ["textinput", "clipboard", "input", "dictation"]'),
    ("K3 the clipboard goes in", 'static let never = ["textinput", "hwkey", "clipboard", "input", "dictation"]', 'static let never = ["textinput", "hwkey", "input", "dictation"]'),
    ("K14 the input script goes in", 'static let never = ["textinput", "hwkey", "clipboard", "input", "dictation"]', 'static let never = ["textinput", "hwkey", "clipboard", "dictation"]'),
    ("K15 what was dictated goes in", 'static let never = ["textinput", "hwkey", "clipboard", "input", "dictation"]', 'static let never = ["textinput", "hwkey", "clipboard", "input"]'),
    ("K4 every line goes in", "            return prefixes.contains(where: line.hasPrefix)\n", "            return true\n"),
    ("K5 what never goes in is not looked at", "            guard !never.contains(where: line.hasPrefix), !line.hasPrefix(echo) else { return false }\n", "            guard !line.hasPrefix(echo) else { return false }\n"),
    ("K6 the recorder's echo goes in twice", "            guard !never.contains(where: line.hasPrefix), !line.hasPrefix(echo) else { return false }\n", "            guard !never.contains(where: line.hasPrefix) else { return false }\n"),
    ("K7 any word that begins with keyboard", '["keyboard:", "keyboard ", "text field:"', '["keyboard", "text field:"'),
    ("K8 the fold's lines left out", '"keys:", "duo:", "pip:"', '"keys:", "pip:"'),
    ("K9 the picture's lines left out", '"pip:", "display:", "full screen:"', '"pip:", "full screen:"'),
    ("K10 every line is a sign", '            takes(line) && (line.hasPrefix("keyboard") || line.hasPrefix("text field:"))', '            takes(line)'),
    ("K11 a line that stays out is a sign", '            takes(line) && (line.hasPrefix("keyboard") || line.hasPrefix("text field:"))', '            line.hasPrefix("keyboard") || line.hasPrefix("text field:") || line.contains("keyboard")'),
    ("K12 a text field's line is no sign", ' && (line.hasPrefix("keyboard") || line.hasPrefix("text field:"))', ' && line.hasPrefix("keyboard")'),
    ("K13 a line of any length", 'static func written(_ line: String) -> String { "c " + String(line.prefix(longest)) }', 'static func written(_ line: String) -> String { "c " + line }'),
    # Marks, and what a trim keeps.
    ("T1 nothing kept before a mark", "static let before = 6.0", "static let before = 0.0"),
    ("T2 two seconds before a mark", "static let before = 6.0", "static let before = 2.0"),
    ("T3 nothing kept after a mark", "static let after = 2.0", "static let after = 0.0"),
    ("T4 the newest mark not kept whole", "                guard first || bytes <= room else { continue }\n", "                guard bytes <= room else { continue }\n"),
    ("T5 every mark kept, whatever the room", "                guard first || bytes <= room else { continue }\n", ""),
    ("T6 the oldest marks first", "            for index in lines.indices.reversed() where isMark(lines[index]) {", "            for index in lines.indices where isMark(lines[index]) {"),
    ("T7 the oldest of the rest kept", "            for index in lines.indices.reversed() where !keep[index] {", "            for index in lines.indices where !keep[index] {"),
    ("T8 all of the rest kept", "                guard bytes <= rest else { break }\n", ""),
    ("T9 none of the rest kept", "                rest -= bytes\n                keep[index] = true\n", "                rest -= bytes\n"),
    ("T10 a launch's header lost", "                if let own = header { out.append(own); header = nil }\n", ""),
    ("T11 a header kept with no line under it", "                if line.hasPrefix(\"====\") { header = line; continue }\n", "                if line.hasPrefix(\"====\") { out.append(line); continue }\n"),
    ("T12 no line says what went", "                if dropped > 0 { out.append(\"\\(gap) \\(dropped) lines trimmed here\"); dropped = 0 }\n", "                dropped = 0\n"),
    ("T13 an earlier trim's count forgotten", "                if line.hasPrefix(gap) { dropped += gapCount(line); continue }\n", "                if line.hasPrefix(gap) { continue }\n"),
    ("T14 a mark's seconds on one side only", "                    if delta >= -before, delta <= after {", "                    if delta >= 0, delta <= after {"),
    ("T15 every line is a mark", "            return line.dropFirst(19).hasPrefix(mark)\n", "            return true\n"),
    ("T16 MARK anywhere in a line", "            return line.dropFirst(19).hasPrefix(mark)\n", "            return line.contains(mark)\n"),
    ("T17 the year never turns", "            if delta < -year / 2 { delta += year }\n", ""),
    ("T18 nor back", "            if delta > year / 2 { delta -= year }\n", ""),
    ("T19 a month's days wrong", "[0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334]", "[0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 335]"),
    ("T20 a thirteenth month read", "month >= 1, month <= 12 else { return nil }", "month >= 1, month <= 13 else { return nil }"),
    ("T21 the milliseconds lost", "+ minute * 60 + second + milli / 1000", "+ minute * 60 + second"),
    ("T22 a line of digits elsewhere read as a time", "text[2] == 45, text[5] == 32, text[8] == 58, text[11] == 58, text[14] == 46", "text[5] == 32, text[8] == 58, text[11] == 58, text[14] == 46"),
    ("T23 the room for marks unbounded", "                room -= bytes\n", ""),
    # A mark's video.
    ("V1 a video longer than iOS keeps", "static let seconds = 12.0", "static let seconds = 20.0"),
    ("V2 a video shorter than the record's seconds", "static let seconds = 12.0", "static let seconds = 5.0"),
    ("V3 the record itself goes with the old videos", '            let clips = names.filter { $0.hasPrefix("keyboard-flash-") && $0.hasSuffix(".mp4") }.sorted()', '            let clips = names.filter { $0.hasPrefix("keyboard-flash") }.sorted()'),
    ("V4 anything that is a video goes", '            let clips = names.filter { $0.hasPrefix("keyboard-flash-") && $0.hasSuffix(".mp4") }.sorted()', '            let clips = names.filter { $0.hasSuffix(".mp4") }.sorted()'),
    ("V5 one video too many kept", "            return Array(clips.dropLast(max(0, kept - 1)))", "            return Array(clips.dropLast(max(0, kept)))"),
    ("V6 the newest go", "            return Array(clips.dropLast(max(0, kept - 1)))", "            return Array(clips.dropFirst(max(0, kept - 1)))"),
    ("V7 names that do not sort", 'String(format: "%03d", number)', 'String(number)'),
]
only = sys.argv[1:]
chosen = [m for m in MUTANTS if not only or any(m[0].startswith(word) for word in only)]
exe = os.path.join(OUT, "mutant")
caught = 0
for name, old, new in chosen:
    n = orig.count(old)
    if n != 1:
        print(f"{name}: NOT APPLIED (pattern found {n} times)"); continue
    path = os.path.join(OUT, "KeyboardTrapRules.swift")
    open(path, "w", encoding="utf-8").write(orig.replace(old, new))
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", "-O", "-D", "DEBUG", path, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    r = subprocess.run([exe, os.path.join(ROOT, "iOSClient")], capture_output=True, text=True, timeout=900)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(chosen)} mutants caught")
sys.exit(0 if caught == len(chosen) else 1)
