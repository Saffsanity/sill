"""OwnFieldKeys.swift's mutants, and the wiring's: each must make own-field-keys/main.swift fail.
usage: mutants.py ROOT"""
import contextlib, glob, io, os, re, shutil, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
ROOT = sys.argv[1]
F = "iOSClient/OwnFieldKeys.swift"
RULE = [(name, F, old, new) for name, old, new in [
    # When
    ("the keys wherever a field is", "var typing: Bool { takesPlace && field != nil }", "var typing: Bool { field != nil }"),
    ("the keys with no field", "var typing: Bool { takesPlace && field != nil }", "var typing: Bool { takesPlace }"),
    ("two keyboards after the hold", "var shows: Bool { typing && !systemAsked }", "var shows: Bool { typing }"),
    ("Sill's keyboard stays under iOS's", "var systemShows: Bool { typing && systemAsked }", "var systemShows: Bool { false }"),
    ("iOS's keyboard as well", "var bringsSystem: Bool { !takesPlace || systemAsked }", "var bringsSystem: Bool { true }"),
    ("no keyboard at all without Laptop Keyboard", "var bringsSystem: Bool { !takesPlace || systemAsked }", "var bringsSystem: Bool { systemAsked }"),
    ("the hold brings nothing", "var bringsSystem: Bool { !takesPlace || systemAsked }", "var bringsSystem: Bool { !takesPlace }"),
    ("the Apps list under the keys", "keys.shows || field.typing", "field.typing"),
    ("the Apps list under the keys its field brings", "keys.shows || field.typing", "keys.shows"),
    # Whose a key is
    ("a field's keys to the Mac", "guard !typing else { return .field }", ""),
    ("words to the Mac", "return typing ? .field : .mac }", "return .mac }"),
    ("a key left down on the Mac", "if down.remove(usage) != nil { return .mac }", "if down.remove(usage) != nil, !typing { return .mac }"),
    ("the Mac told of a key it never had", "return typing ? .field : .nobody", "return typing ? .field : .mac"),
    ("the Mac's keys forgotten", "                down.insert(usage)\n", ""),
    # Keys
    ("⌃ and a letter types", "guard modifiers.isDisjoint(with: .control) else { return nil }", ""),
    ("⌥ jumps a letter", "option ? (kind == .secret ? .all : .word) : .letter", "option ? (kind == .secret ? .all : .letter) : .letter"),
    ("⌘ jumps a letter", "let unit: Unit = command ? .all :", "let unit: Unit = command ? .letter :"),
    ("a password's words told", "kind == .secret ? .all : .word", ".word"),
    ("⌘return submits", "case 0x28: return command || option ? nil : .submit", "case 0x28: return .submit"),
    ("return types", "case 0x28: return command || option ? nil : .submit", 'case 0x28: return command || option ? nil : .insert("\\n")'),
    ("esc does nothing", "case 0x29: return .leave", "case 0x29: return nil"),
    ("delete goes on", "case 0x2A: return .delete(.back, unit)", "case 0x2A: return .delete(.on, unit)"),
    ("forward delete goes back", "case 0x4C: return .delete(.on, unit)", "case 0x4C: return .delete(.back, unit)"),
    ("← never selects", "case 0x50: return .move(.back, unit, select: shift)", "case 0x50: return .move(.back, unit, select: false)"),
    ("→ goes back", "case 0x4F: return .move(.on, unit, select: shift)", "case 0x4F: return .move(.back, unit, select: shift)"),
    ("no home", "case 0x52, 0x4A:", "case 0x52:"),
    ("no end", "case 0x51, 0x4D:", "case 0x51:"),
    ("↑ never selects", "return .move(.back, .all, select: shift)", "return .move(.back, .all, select: false)"),
    ("⌘⌥A selects", "return option ? nil : shortcut(", "return shortcut("),
    ("⌥ and a letter types", "guard !option else { return nil }", ""),
    ("letters in a code", "if kind == .digits { return digit(usage).map(Edit.insert) }", ""),
    ("no space", 'if usage == 0x2C { return .insert(" ") }', ""),
    ("shift does nothing", ".insert(shift ? pair.shifted : pair.bare)", ".insert(pair.bare)"),
    ("0 is 10", "String((usage - 0x1D) % 10)", "String(usage - 0x1D)"),
    ("a digit beside the row", "(0x1E...0x27).contains(usage) ? String", "(0x1D...0x27).contains(usage) ? String"),
    ("shortcuts by a US keyboard's places", "switch (latin ? own :", "switch (false ? own :"),
    ("no shortcuts in Russian", 'latin ? own : KeyLegends.us[usage]?.bare ?? ""', "own"),
    ("a password copied", "return kind == .secret ? nil : .copy", "return .copy"),
    ("a password cut", "return kind == .secret ? nil : .cut", "return .cut"),
    ("⇧⌘Z undoes", 'case ("z", true): return .redo', 'case ("z", true): return .undo'),
    # Repeats
    ("letters repeat", "if let edit, OwnField.repeats.contains(usage) {", "if let edit {"),
    ("nothing repeats", "if let edit, OwnField.repeats.contains(usage) {", "if let edit, false {"),
    ("repeats at once", "static let firstRepeat = 0.45", "static let firstRepeat = 0.06"),
    ("repeats slowly", "static let nextRepeat = 0.06", "static let nextRepeat = 0.2"),
    ("a second key lets the first go on", "                rest()\n                let edit", "                let edit"),
    ("never let go", "                if usage == held { rest() }\n", ""),
    ("any key's release ends it", "if usage == held { rest() }", "rest()"),
    ("shift types", "guard KeyModifiers.flag(forKey: usage) == nil else { return nil }\n                rest()", "rest(); if KeyModifiers.flag(forKey: usage) != nil { return .leave }"),
    ("an empty word", "return text.isEmpty ? nil : .insert(text)", "return .insert(text)"),
    ("before its time", "guard let at = next, time >= at - 0.001 else { return nil }", "guard let at = next else { return nil }"),
    # The cursor
    ("a selection never goes on", "if let last, last.range == selected { self = last } else { self.init(", "do { self.init("),
    ("a selection made by hand is the last one", "if let last, last.range == selected {", "if let last {"),
    ("an arrow on a selection goes one further", "if !select, unit == .letter, !range.isEmpty {", "if !select, unit == .letter, false {"),
    ("⌘ on a selection goes to its end", "if !select, unit == .letter, !range.isEmpty {", "if !select, !range.isEmpty {"),
    ("← goes to a selection's end", "way == .back ? range.lowerBound : range.upperBound", "range.upperBound"),
    ("shift selects nothing", "Caret(from: select ? from : to, at: to)", "Caret(from: to, at: to)"),
    ("delete takes a word beside what is selected", "range.isEmpty ? Caret(from: at,", "true ? Caret(from: at,"),
    ("half an emoji", "String(letter).utf16.count", "1"),
    ("from inside a character, one too far back", "stops.firstIndex { $0 >= from }", "stops.lastIndex { $0 <= from }"),
    ("from inside a character, one too far on", "stops.lastIndex { $0 <= from }", "stops.firstIndex { $0 >= from }"),
    ("past the start", "i = max(0, i - 1)", "i = i - 1 < 0 ? letters.count : i - 1"),
    ("past the end", "i = min(letters.count, i + 1)", "i = i + 1 > letters.count ? 0 : i + 1"),
    ("a figure is no word", "c.isLetter || c.isNumber", "c.isLetter"),
    ("a word back stops at a comma", "            while i > 0, !word(letters[i - 1]) { i -= 1 }\n", ""),
    ("a word on stops at a comma", "            while i < letters.count, !word(letters[i]) { i += 1 }\n", ""),
    # Where
    ("the keys under the strip", "let top = strip ? under : edge + LaptopKeyboard.top", "let top = edge + LaptopKeyboard.top"),
    ("on the fold", "min(screen.height, max(0, fold.maxY.rounded(.up)))", "min(screen.height, max(0, fold.minY.rounded(.up)))"),
    ("over the strip", "strip ? under - CreaseStrip.toKeys / 2 : edge", "edge"),
    ("not where the screen is", "y: screen.minY + top,", "y: top,"),
    ("over the trackpad with the Apps list", "keysOnly ? keys.maxY + Self.under : max(", "false ? keys.maxY + Self.under : max("),
    ("the rows under the keys", "keysOnly ? keys.maxY + Self.under : max(keys.maxY + Self.under, screen.maxY)", "keys.maxY + Self.under"),
    ("the strip's try not followed", "pictureFoot: 0, trial: trial)", "pictureFoot: 0)"),
    ("an iPad's keys as small as the Duo's", "keyHeight = LaptopKeyboard.keyHeight(width: across, room: screen.height - top - below)", "keyHeight = LaptopKeyboard.keyHeight"),
    ("no room left for the trackpad's margins", "room: screen.height - top - below)", "room: screen.height)"),
    ("no room between", "min(foot + gap - keys, top - least)", "min(foot - keys, top - least)"),
    ("off the top", "min(foot + gap - keys, top - least)", "foot + gap - keys"),
    ("down again", "max(0, min(foot + gap - keys, top - least))", "min(foot + gap - keys, top - least)"),
]]
WIRING = [
    ("the keys' window takes the cursor", "OwnFieldKeyboard.swift", "override var canBecomeKey: Bool { false }", "override var canBecomeKey: Bool { true }"),
    ("iOS's keyboard whatever the rule says", "OwnFieldKeyboard.swift", "let none = !now.bringsSystem", "let none = false"),
    ("drawn again without Laptop Keyboard", "OwnFieldKeyboard.swift", "now.field = now.takesPlace ? field.map(Self.kind) : nil", "now.field = field.map(Self.kind)"),
    ("a password's keys light up", "OwnFieldKeyboard.swift", "hidesTouches: board.situation.field == .secret", "hidesTouches: false"),
    ("the caps light up all the same", "LaptopKeyboardView.swift", "pressed = hidesTouches ? [] : keys.pressed", "pressed = keys.pressed"),
    ("the stream's keys go to the Mac", "PortraitStreamScreen.swift", "send: { event in OwnFieldBoard.shared.fromStream(event) { client.sendFromKeyRow($0) } },", "send: { client.sendFromKeyRow($0) },"),
    ("two keyboards on the stream", "PortraitStreamScreen.swift", "systemKeyboard: keyboardShown || ownFields.situation.systemShows,", "systemKeyboard: keyboardShown,"),
    ("the stream screen says nothing", "StreamScreen.swift", ".modifier(OwnFieldPlace(screen: ownFieldScreen(geo,", ".modifier(Nothing(screen: ownFieldScreen(geo,"),
    ("the trackpad covered", "StreamScreen.swift", "keysOnly: keyboardTakers.subtracting([.drawer]).isEmpty)", "keysOnly: false)"),
    ("the connect screen says nothing", "ContentView.swift", "        .modifier(ConnectFields())\n", ""),
    ("the connect screen knows no iPad", "OwnFieldKeyboard.swift", "LaptopScreen.place(geo.size, fold: posture.info(in: geo.size))", "posture.info(in: geo.size).horizontalBand"),
    ("the stream screen knows no iPad", "StreamScreen.swift", "ownFieldScreen(geo, fold: layout == .portrait ? LaptopScreen.place(geo.size, fold: posed.info(in: geo.size)) : nil)", "ownFieldScreen(geo, fold: layout == .portrait ? posed.info(in: geo.size).horizontalBand : nil)"),
    ("small keys drawn on an iPad", "OwnFieldKeyboard.swift", "keyHeight: place.keyHeight, ", ""),
    ("the trials' rows under the keys", "TrialsPage.swift", "                .modifier(ClearOfKeyboard(top: ownFields.top))\n", ""),
    ("a trial's note not met", "TrialsPage.swift", "                    .typedOnLaptopKeyboard()\n", ""),
    ("Settings' rows under the keys", "HostSettingsPanel.swift", "{ ownFields.top ?? keyboardTop }", "{ keyboardTop }"),
    ("the Apps list's search not met", "StreamScreen.swift", "                .typedOnLaptopKeyboard()\n", ""),
    ("Settings' search not met", "SettingsSearchView.swift", "                .typedOnLaptopKeyboard()\n", ""),
    ("this device's name not met", "HostSettingsPanel.swift", "                .typedOnLaptopKeyboard()\n", ""),
    ("the pairing's fields not met", "AddMacCard.swift", "            .typedOnLaptopKeyboard()\n", ""),
]


def wiring():
    """The check built once, run over a copy of the app's files with one changed."""
    caught = 0
    with tempfile.TemporaryDirectory() as t:
        exe, copy = os.path.join(t, "check"), os.path.join(t, "iOSClient")
        ok, log = module.build("own-field-keys", ROOT, exe)
        if not ok:
            raise SystemExit(log[:600])
        os.mkdir(copy)
        for f in glob.glob(os.path.join(ROOT, "iOSClient", "*.swift")):
            shutil.copy(f, copy)
        os.environ["SILL_CHECK_SOURCES"] = copy
        if module.run(exe)[0] != 0:
            raise SystemExit("the wiring check fails unchanged")
        for name, f, old, new in WIRING:
            path = os.path.join(copy, f)
            text = open(path).read()
            if text.count(old) != 1:
                print(f"NOT APPLIED {name}: pattern found {text.count(old)} times", flush=True)
                continue
            open(path, "w").write(text.replace(old, new))
            code, _ = module.run(exe)
            open(path, "w").write(text)
            caught += code != 0
            print(f"{'caught' if code else 'MISSED'} {name}", flush=True)
        del os.environ["SILL_CHECK_SOURCES"]
    print(f"wiring: {caught} of {len(WIRING)}")
    return caught


wired = wiring()
class Tee(io.StringIO):
    def write(self, s):
        sys.__stdout__.write(s if "mutants caught" not in s else ""); sys.__stdout__.flush()
        return super().write(s)
with contextlib.redirect_stdout(Tee()) as said:
    module.mutate("own-field-keys", RULE, ROOT)
ruled = int(re.search(r"(\d+) of \d+ mutants caught", said.getvalue()).group(1))
print(f"\n{ruled + wired} of {len(RULE) + len(WIRING)} mutants caught")
sys.exit(0 if ruled + wired == len(RULE) + len(WIRING) else 1)
