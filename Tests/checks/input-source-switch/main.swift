import Foundation

// InputSourceSwitch (Sources/SillHost/InputSourceSwitch.swift), issue #482: which of the Mac's input sources a device's
// keyboard switch chooses, and how; the shortcut's events; the log line; the TEST ONLY table; and random Macs and iPads:
// after every switch what the iPad sends next is typed as it means it, wherever each began. The sources are macOS's own,
// by the ids, languages, ASCII-capable flags and types Text Input Sources gives for them (read on macOS 27.3, none of
// them turned on for it), but `another`, an input method somebody else made.
// Compiled by ../module.py with KeyStrokes, GestureChords and StreamProtocol's Input, -package-name sill.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias S = InputSourceSwitch
func source(_ id: String, _ name: String, _ languages: [String], latin: Bool = false, method: Bool = false) -> MacInputSource {
    MacInputSource(id: id, name: name, languages: languages, latin: latin, method: method)
}
let abc = source("com.apple.keylayout.ABC", "ABC", ["en", "af", "asa"], latin: true)
let german = source("com.apple.keylayout.German", "German", ["de", "en"], latin: true)
let hex = source("com.apple.keylayout.UnicodeHexInput", "Unicode Hex Input", [""], latin: true)
let vietnamese = source("com.apple.keylayout.Vietnamese", "Vietnamese", ["vi", "acf", "af"], latin: true)
let russian = source("com.apple.keylayout.Russian", "Russian", ["ru", "be", "bg"])
let russianPC = source("com.apple.keylayout.RussianWin", "Russian – PC", ["ru", "be", "bg"])
let pinyin = source("com.apple.inputmethod.SCIM.ITABC", "Pinyin – Simplified", ["zh-Hans"], method: true)
let wubi = source("com.apple.inputmethod.SCIM.WBX", "Wubi – Simplified", ["zh-Hans"], method: true)
let zhuyin = source("com.apple.inputmethod.TCIM.Zhuyin", "Zhuyin – Traditional", ["zh-Hant"], method: true)
let cantonese = source("com.apple.inputmethod.TYIM.Phonetic", "Phonetic – Cantonese", ["yue-Hant"], method: true)
let hiragana = source("com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese", "Hiragana", ["ja"], method: true)
let katakana = source("com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese.Katakana", "Katakana", ["ja"], method: true)
let romaji = source("com.apple.inputmethod.Kotoeri.RomajiTyping.Roman", "Romaji", ["en"], latin: true, method: true)
let korean = source("com.apple.inputmethod.Korean.2SetKorean", "2-Set Korean", ["ko"], method: true)
let telex = source("com.apple.inputmethod.VietnameseIM.VietnameseTelex", "Telex", ["vi"], latin: true, method: true)
/// An input method that says it can type ASCII, as Telex does: it composes all the same.
let another = source("org.example.inputmethod.Chinese", "Another Chinese", ["zh-Hans"], latin: true, method: true)
let all = [abc, german, hex, vietnamese, russian, russianPC, pinyin, wubi, zhuyin, cantonese, hiragana, katakana, romaji, korean, telex, another]
/// Select the previous input source as macOS ships it: ⌃Space.
let controlSpace = HotKey(enabled: true, keyCode: 49, modifiers: 0x40000)

func table(_ sources: [MacInputSource], _ current: MacInputSource, previous: MacInputSource? = nil, latin: MacInputSource? = nil,
           language: MacInputSource? = nil, other: MacInputSource? = nil, capsLock: Bool = true, shortcut: HotKey? = controlSpace) -> MacInputSourceTable {
    MacInputSourceTable(sources: sources, current: current.id, previous: previous?.id, lastLatin: latin?.id, lastForLanguage: language?.id,
                        lastOther: other?.id, capsLockSwitches: capsLock, shortcut: shortcut)
}
let press = S.Method.shortcut(keyCode: 49, flags: 0x40000)
func expect(_ language: String?, _ t: MacInputSourceTable, _ want: S.Outcome, _ what: String, line: Int = #line) {
    let got = S.resolve(language, t)
    check(got == want, "\(what): \(got), expected \(want)", line: line)
}

// MARK: What a source is

check(all.filter(\.plainLatin).map(\.name) == ["ABC", "German", "Unicode Hex Input", "Romaji"], "plain Latin: \(all.filter(\.plainLatin).map(\.name))")
check(all.filter(\.composes) == [pinyin, wubi, zhuyin, cantonese, hiragana, katakana, korean, telex, another], "composing: \(all.filter(\.composes).map(\.name))")

// MARK: To a language typed with the Latin alphabet (the iPad sends its keys)

// The reporter's two: English and Chinese on both. The Mac left on Pinyin would compose the English.
expect("en-US", table([abc, pinyin], pinyin), .change(abc, by: press), "the iPad to English, the Mac on Pinyin")
expect("en-US", table([abc, pinyin], abc), .already(abc), "the iPad to English, the Mac there already")
// Any Latin layout on the Mac stays (never one layout for another), else the last one.
expect("en-US", table([abc, german], german), .already(german), "German stays for an English iPad")
expect("fr-FR", table([abc, pinyin], abc), .already(abc), "ABC stays for a French iPad")
expect("de-DE", table([abc, german, hiragana], hiragana, latin: german), .change(german, by: .select), "back to the Latin one used last")
expect("en", table([abc, german, hiragana], hiragana), .change(abc, by: .select), "none known: the first Latin one")
expect("en", table([romaji, hiragana], hiragana, latin: romaji), .change(romaji, by: press), "a Mac without ABC: its input method's own Romaji")
expect("en", table([hex, russian], russian), .change(hex, by: press), "a layout for no language is Latin")
expect("en", table([russian, hiragana], russian), .nothing("this Mac has no Latin input source"), "a Mac with no Latin source")
expect("en", table([abc, telex], telex, latin: telex), .change(abc, by: press), "back from Telex, though it can type ASCII")
expect("en", table([abc, another], another, latin: another), .change(abc, by: press), "and from any input method that says it can")
expect("en", table([abc, vietnamese], vietnamese, latin: vietnamese), .change(abc, by: press), "and from the Vietnamese layout, whose digits are letters")

// MARK: To any other language (the iPad types it, and sends the text)

// Composed on the iPad: the Mac's own input method could take the Latin letters among it and compose them again.
expect("zh-Hans", table([abc, pinyin], pinyin), .change(abc, by: press), "the iPad to Chinese, the Mac on Pinyin: one of the two composes")
expect("zh-Hans", table([abc, pinyin], abc), .already(abc), "the iPad to Chinese, the Mac on ABC")
for (language, method) in [("zh-Hans", wubi), ("zh-Hans", another), ("zh-Hant", zhuyin), ("yue-Hant", cantonese), ("ja-JP", hiragana), ("ja-JP", katakana), ("ko-KR", korean), ("vi", telex)] {
    expect(language, table([abc, method], method), .change(abc, by: press), "\(language) composed on the iPad, the Mac on \(method.name)")
    expect(language, table([abc, method], abc), .already(abc), "\(language) composed on the iPad, the Mac on ABC and not on \(method.name)")
}
expect("ja", table([abc, pinyin], pinyin), .change(abc, by: press), "whatever the input method is for")
expect("ja", table([abc, german, hiragana], hiragana, latin: german), .change(german, by: .select), "to the Latin one used last")
expect("ja", table([abc, romaji, hiragana], romaji), .already(romaji), "Romaji composes nothing: it stays")
expect("ko", table([russian, korean], korean), .nothing("this Mac has no Latin input source"), "a Mac with none")
// No layout composes: the one selected stays, another script's too.
expect("zh-Hans", table([abc, russian, pinyin], russian), .already(russian), "Chinese composed on the iPad, the Mac on Russian")
// A script the Mac has a layout for: that one, the one selected, the one used last for it, else the first.
expect("ru", table([german, russian], german), .change(russian, by: press), "Russian on both")
expect("ru", table([abc, russian, russianPC], russianPC, language: russian), .already(russianPC), "one Russian layout not swapped for another")
expect("ru", table([abc, russian, russianPC], abc, language: russianPC), .change(russianPC, by: .select), "the Russian one used last")
expect("ru", table([abc, russian, russianPC], abc, language: abc), .change(russian, by: .select), "a word for another language not taken: the first there is")
expect("be", table([german, russian], german), .already(german), "Belarusian: Russian lists it after its own, and is not made for it")
expect("ru", table([abc, pinyin], pinyin), .change(abc, by: press), "no Russian on the Mac: Pinyin gives way")
expect("ru", table([abc, pinyin], abc), .already(abc), "no Russian on the Mac: ABC stays")
expect("vi", table([abc, vietnamese], abc), .change(vietnamese, by: press), "Vietnamese, by its layout")
expect("vi", table([abc, vietnamese, telex], telex, language: telex), .change(vietnamese, by: .select), "and never by Telex")

// MARK: With no language (the iPad's Caps Lock as the Mac's): from here on the Mac composes

expect(nil, table([abc, pinyin], abc), .change(pinyin, by: press), "Caps Lock from ABC")
expect(nil, table([abc, pinyin], pinyin), .change(abc, by: press), "Caps Lock to ABC")
expect(nil, table([abc, pinyin, hiragana], abc, previous: hiragana, other: hiragana), .change(hiragana, by: press), "from ABC to the last other one")
expect(nil, table([abc, pinyin, hiragana], abc), .change(pinyin, by: .select), "none known: the first other one")
expect(nil, table([abc, german, pinyin], pinyin, previous: german, latin: german), .change(german, by: press), "to the last Latin one")
expect(nil, table([abc, telex], abc, other: telex), .change(telex, by: press), "ABC and Telex")
expect(nil, table([abc, another], another, latin: another), .change(abc, by: press), "from an input method that says it types ASCII")
expect(nil, table([abc, german], abc), .nothing("this Mac has no other input source"), "two Latin layouts: nothing to go to and from")
expect(nil, table([russian, pinyin], russian), .nothing("this Mac has no Latin input source"), "no Latin one to go to")
expect(nil, table([abc, pinyin], abc, capsLock: false), .change(pinyin, by: press), "chosen on the device, whatever the Mac's own Caps Lock does")
expect(nil, table([abc, pinyin, german], abc, latin: abc, other: german), .change(pinyin, by: .select), "a stale word for the last other one, a Latin one, not taken")

// MARK: How

func how(_ t: MacInputSourceTable, to wanted: MacInputSource) -> S.Method { S.method(to: wanted.id, t) }
check(how(table([abc, pinyin], abc), to: pinyin) == press, "two sources: the shortcut can only go to the other")
check(how(table([abc, pinyin], abc, previous: abc), to: pinyin) == press, "whatever was seen before it")
check(how(table([abc, pinyin, wubi], abc, previous: pinyin), to: pinyin) == press, "three: the shortcut goes back to the one seen before")
check(how(table([abc, pinyin, wubi], abc, previous: pinyin), to: wubi) == .select, "and not to another")
check(how(table([abc, pinyin, wubi], abc), to: pinyin) == .select, "none seen yet: selected")
check(how(table([abc, pinyin], abc, shortcut: HotKey(enabled: false, keyCode: 49, modifiers: 0x40000)), to: pinyin) == .select, "the shortcut turned off")
check(how(table([abc, pinyin], abc, shortcut: HotKey(enabled: true, keyCode: HotKey.unbound, modifiers: 0)), to: pinyin) == .select, "the shortcut with no key")
check(how(table([abc, pinyin], abc, shortcut: nil), to: pinyin) == .select, "a macOS that does not say")
check(how(table([abc, pinyin], abc, shortcut: HotKey(enabled: true, keyCode: 79, modifiers: 0x800000 | 0x4000_0000_0000)), to: pinyin)
      == .shortcut(keyCode: 79, flags: 0x800000), "F18: its fn kept, bits that are no modifier's dropped")
check(S.hotKeyID == 60, "Select the previous input source is the window server's 60")
check(MacInputSourceTable(sources: [abc, pinyin], current: "gone").before == nil && table([abc, pinyin, wubi], abc, previous: wubi).before == wubi.id,
      "the one before: the other of two while one of them is selected, else the one seen")

// MARK: The shortcut's events

typealias K = KeyStroke
let control = KeyStrokes.control, shift = KeyStrokes.shift, option = KeyStrokes.option, command = KeyStrokes.command
func steps(_ keyCode: UInt16, _ flags: UInt64, held: UInt64 = 0) -> [S.Step] { S.strokes(keyCode: keyCode, flags: flags, held: held) }
let space = steps(49, control)
check(space.map(\.stroke) == [K(virtualKey: 59, down: true, flags: control), K(virtualKey: 49, down: true, flags: control),
                              K(virtualKey: 49, down: false, flags: control), K(virtualKey: 59, down: false, flags: 0)], "⌃Space as a keyboard presses it: \(space.map(\.stroke))")
check(space.map(\.wait) == [0, S.gap, S.gap, 0], "Space held for a gap, and ⌃ for one after it: \(space.map(\.wait))")
check(S.gap >= 0.003 && S.gap <= 0.05, "the gap is past the 3 ms macOS takes both ups for one, and no wait a hand would notice: \(S.gap)")
check(steps(49, control | shift | option | command).map(\.stroke.virtualKey) == [59, 56, 58, 55, 49, 49, 55, 58, 56, 59], "four modifiers, let go in reverse")
// ⌃ is still down on the iPad, from its own ⌃Space: its key is left to it, and what comes after leaves it held.
let held = steps(49, control, held: control)
check(held.map(\.stroke) == [K(virtualKey: 49, down: true, flags: control), K(virtualKey: 49, down: false, flags: control)], "⌃ held already: \(held.map(\.stroke))")
check(held.last?.wait == S.gap, "its own up may be next, so the gap is kept for it")
// Another modifier held is not in the shortcut's key, and is back after it.
let other = steps(49, control, held: shift)
check(other.map(\.stroke.flags) == [shift | control, control, shift | control, shift], "⇧ held by a device: the key carries ⌃ alone, and ⇧ is left: \(other.map(\.stroke.flags))")
check(steps(79, 0x800000).map(\.stroke) == [K(virtualKey: 79, down: true, flags: 0x800000), K(virtualKey: 79, down: false, flags: 0)], "F18: fn on its down alone")

// MARK: The log line

func says(_ language: String?, _ outcome: S.Outcome, _ want: String, line: Int = #line) {
    let got = S.line(language, outcome)
    check(got == "Input source: " + want, "\(got), expected Input source: \(want)", line: line)
}
says("en-US", .change(abc, by: press), "a device's keyboard is now en-US: ABC (key 49, control)")
says("en", .already(german), "a device's keyboard is now en: already German")
says("ru", .change(russian, by: .select), "a device's keyboard is now ru: Russian (selected)")
says("zh-Hans", .change(abc, by: press), "a device's keyboard is now zh-Hans: ABC (key 49, control), as the device sends the text itself")
says("zh-Hans", .change(abc, by: .select), "a device's keyboard is now zh-Hans: ABC (selected), as the device sends the text itself")
says("ja", .already(abc), "a device's keyboard is now ja: already ABC, as the device sends the text itself")
says(nil, .change(pinyin, by: .select), "a device pressed Caps Lock: Pinyin – Simplified (selected)")
says("ko", .nothing("this Mac has no Latin input source"), "a device's keyboard is now ko: nothing changes, this Mac has no Latin input source")

// MARK: Languages

for l in ["en-US", "de", "fr-CA", "sr-Latn", "tr", "pt-BR", "nb"] { check(S.typesLatin(l), "\(l) types the Latin alphabet") }
for l in ["zh-Hans", "zh-Hant", "yue-Hant", "ja", "ko", "ru", "sr", "el", "ar", "he", "hi", "th", "vi", "haw", "emoji", ""] { check(!S.typesLatin(l), "\(l) does not") }
check(S.same("zh-Hans", "zh-Hans-CN") && S.same("zh", "zh-Hans") && S.same("yue-Hant", "zh-Hant-HK") && !S.same("zh-Hans", "zh-Hant") && !S.same("ja", "ko")
      && !S.same("", "") && S.same("vi", "vi-VN"), "one language to a keyboard")

// MARK: TEST ONLY

let spec = #"{"sources":[{"id":"abc","name":"ABC","languages":["en"],"latin":true},{"id":"py","languages":["zh-Hans"],"latin":false,"method":true}],"current":"abc","capsLock":true,"shortcut":"49:0x40000"}"#
if let t = S.testTable(spec) {
    check(t.sources == [source("abc", "ABC", ["en"], latin: true), source("py", "py", ["zh-Hans"], method: true)] && t.current == "abc" && t.capsLockSwitches && t.shortcut == controlSpace, "the table as written: \(t)")
    expect(nil, t, .change(source("py", "py", ["zh-Hans"], method: true), by: press), "and it resolves")
} else { check(false, "the TEST ONLY table parses") }
check(S.testTable(spec.replacingOccurrences(of: "49:0x40000", with: "off"))?.shortcut?.enabled == false, "a shortcut that is off")
check(S.testTable(#"{"sources":[{"id":"abc","languages":["en"],"latin":true}],"current":"abc"}"#).map { $0.shortcut == nil && !$0.capsLockSwitches } == true, "no word of either")
for bad in ["", "abc", "{}", spec.replacingOccurrences(of: #""current":"abc""#, with: #""current":"gone""#), spec.replacingOccurrences(of: "49:0x40000", with: "ctrl-space")] {
    check(S.testTable(bad) == nil, "ignored: \(bad.prefix(60))")
}

// MARK: Random Macs and iPads

struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state &+= 0x9E3779B97F4A7C15; var z = state; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
}
var rng = Seeded(state: 482)
let deviceLanguages = ["en-US", "de-DE", "zh-Hans", "zh-Hant", "yue-Hant", "ja-JP", "ko-KR", "ru", "el", "vi"]
/// What a source types, as a person would say it.
func types(_ s: MacInputSource) -> String { s.plainLatin ? "Latin" : s.languages[0] }
for session in 0..<4000 {
    let sources = Array(all.shuffled(using: &rng).prefix(Int.random(in: 1...6, using: &rng)))
    var current = sources.randomElement(using: &rng)!, previous: MacInputSource? = nil, lastOther: MacInputSource? = current.plainLatin ? nil : current
    let shortcut: HotKey? = [controlSpace, nil, HotKey(enabled: false, keyCode: 49, modifiers: 0x40000)].randomElement(using: &rng)!
    for turn in 0..<Int.random(in: 1...12, using: &rng) {
        // Someone at the Mac switches it now and then.
        if Int.random(in: 0..<4, using: &rng) == 0, let s = sources.randomElement(using: &rng), s != current {
            previous = current; current = s
            if !s.plainLatin { lastOther = s }
        }
        let language = Int.random(in: 0..<5, using: &rng) == 0 ? nil : deviceLanguages.randomElement(using: &rng)!
        let t = table(sources, current, previous: previous, latin: sources.filter(\.latin).randomElement(using: &rng),
                      language: Bool.random(using: &rng) ? sources.randomElement(using: &rng) : nil, other: lastOther, capsLock: true, shortcut: shortcut)
        let outcome = S.resolve(language, t), before = current
        switch outcome {
        case .already(let s): check(s == current, "session \(session).\(turn): already on \(s.name), on \(current.name)")
        case .nothing: break
        case .change(let s, let method):
            check(sources.contains(s) && s != current, "session \(session).\(turn): to one of the Mac's others")
            if method == press {
                // The Mac's own shortcut: what it would select is what was wanted.
                let goes = sources.count == 2 ? sources.first { $0 != current } : previous
                check(goes == s, "session \(session).\(turn): the shortcut goes to \(goes?.name ?? "nothing known"), \(s.name) was wanted")
                check(shortcut == controlSpace, "session \(session).\(turn): pressed only while it is on")
            }
            previous = current; current = s
            if !s.plainLatin { lastOther = s }
        }
        if let language {
            let latin = sources.contains(where: \.plainLatin)
            if S.typesLatin(language) {
                // Its keys: typed plainly, and no Latin layout swapped for another.
                check(latin ? current.plainLatin : current == before, "session \(session).\(turn): the iPad on \(language), the Mac on \(current.name)")
                if before.plainLatin { check(current == before, "session \(session).\(turn): one Latin layout swapped for another") }
            } else {
                // Its text: under the Mac's own layout for it, else under what leaves it alone, and changed only for that.
                let own = sources.contains { !$0.composes && S.isFor(language, $0) }
                if own { check(!current.composes && S.isFor(language, current), "session \(session).\(turn): \(language), the Mac on \(current.name)") }
                else if !before.composes { check(current == before, "session \(session).\(turn): \(language): \(before.name) left it alone already") }
                else { check(latin ? current.plainLatin : current == before, "session \(session).\(turn): \(language), the Mac on \(current.name)") }
                if latin || own { check(!current.composes, "session \(session).\(turn): \(language) composed again by \(current.name)") }
            }
        } else if case .change = outcome {
            check(types(before) != types(current) && (before.plainLatin || current.plainLatin), "session \(session).\(turn): Caps Lock goes to and from the Latin one")
        }
        if case .change = S.resolve(language, table(sources, current, previous: previous, other: lastOther)), language != nil {
            check(false, "session \(session).\(turn): the same word twice changes nothing more")
        }
    }
}

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
