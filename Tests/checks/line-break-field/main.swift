import Foundation

// LineBreakField (Sources/SillHost/LineBreakField.swift) and kind 56 (DictatedBreaks.swift), compiled as one module
// (module.txt, -package-name sill): the Mac's side of Dictated Line Breaks across a chat box's lines.
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias F = LineBreakField
func reading(_ app: String?, _ role: String? = "AXTextArea", _ subrole: String? = nil, secure: Bool = false) -> F.Reading {
    F.Reading(bundleID: app, role: role, subrole: subrole, secureInput: secure)
}

// MARK: - Which fields take ⇧Return as a new line

for app in ["com.tinyspeck.slackmacgap", "com.hnc.Discord", "com.microsoft.teams2", "com.microsoft.teams",
            "net.whatsapp.WhatsApp", "org.whispersystems.signal-desktop"] {
    check(F.takesNewLine(reading(app)), "\(app)'s message field takes ⇧Return as a new line")
    check(!F.takesNewLine(reading(app, "AXTextField")), "\(app)'s single-line field (search) does not")
    check(!F.takesNewLine(reading(app, secure: true)), "\(app) with secure input on anywhere does not")
    check(!F.takesNewLine(reading(app, "AXTextArea", "AXSecureTextField")), "\(app)'s password field does not")
    check(!F.takesNewLine(reading(app, nil)), "\(app) with no role read does not")
}
check(F.chatApps.count == 6, "six apps: \(F.chatApps.sorted())")
for app in ["com.apple.Terminal", "com.googlecode.iterm2", "com.apple.MobileSMS", "ru.keepcoder.Telegram", "com.apple.iWork.Numbers",
            "com.microsoft.Excel", "com.apple.Safari", "com.google.Chrome", "com.apple.dt.Xcode", "com.microsoft.VSCode"] {
    check(!F.takesNewLine(reading(app)), "\(app): ⇧Return may run or send there, or is not known: no")
}
check(!F.takesNewLine(reading(nil)), "no frontmost app: no")
check(!F.takesNewLine(reading("")), "an empty bundle identifier: no")
check(!F.takesNewLine(reading("COM.TINYSPECK.SLACKMACGAP")), "bundle identifiers as they are, not by case")

// MARK: - The field's number

var numbers = F.Numbers()
check(numbers.current == 0, "no number before the first read")
let first = numbers.number(same: true)
check(first == 1, "the first read is 1 even if it says same: \(first)")
check(numbers.number(same: true) == 1, "the same element keeps its number")
check(numbers.number(same: false) == 2, "another element gets a new one")
check(numbers.number(same: false) == 3 && numbers.number(same: true) == 3, "never one used before")

// MARK: - The answer and the guarded edit

check(F.answer((field: 4, takesNewLine: true)) == 4, "an ask in a chat box is answered with the field's number")
check(F.answer((field: 4, takesNewLine: false)) == nil, "anywhere else with nothing")
check(F.answer(nil) == nil, "nothing read (input held back, a synthetic host, no Accessibility): nothing")
check(F.types(edit: 4, read: (field: 4, takesNewLine: true)), "a guarded edit for the field that has the keyboard is typed")
check(!F.types(edit: 4, read: (field: 5, takesNewLine: true)), "for another field (the keyboard moved): dropped")
check(!F.types(edit: 4, read: (field: 4, takesNewLine: false)), "for the same field that no longer takes it (secure input on): dropped")
check(!F.types(edit: 4, read: nil), "with nothing read: dropped")

// MARK: - Kind 56 on the wire

check(StreamMessageKind.dictatedBreak.rawValue == 56, "kind 56")
check(StreamMessageKind(rawValue: 56) == .dictatedBreak, "56 is dictatedBreak")
check(DictatedBreak.generation == 1 && DictatedBreak.maxEdit == 4_000, "generation 1, edits up to 4,000")
func json<T: Encodable>(_ value: T) -> String { String(decoding: Wire.encode(value), as: UTF8.self) }
check(json(DictatedBreak(ask: 7)) == #"{"ask":7}"#, "an ask: \(json(DictatedBreak(ask: 7)))")
check(json(DictatedBreak(answer: 7, field: 3)).contains(#""answer":7"#) && json(DictatedBreak(answer: 7, field: 3)).contains(#""field":3"#)
      && json(DictatedBreak(answer: 7)) == #"{"answer":7}"#, "an answer with a field, and one without")
let edit = Wire.decode(DictatedBreak.self, from: Data(#"{"field":3,"backspaces":2,"text":"a\nb","later":true}"#.utf8))
check(edit == DictatedBreak(field: 3, backspaces: 2, text: "a\nb"), "an edit decodes, a later field skipped")
check(edit?.isEdit == true && edit?.events.count == 2 + 1 + 4 + 1, "it is an edit: two backspaces, a, ⇧Return, b")
check(!DictatedBreak(field: 3).isEdit, "a field alone is no edit")
check(!DictatedBreak(field: 3, backspaces: -1, text: "a").isEdit, "negative backspaces are no edit")
check(!DictatedBreak(field: 3, backspaces: 4_001).isEdit && DictatedBreak(field: 3, backspaces: 4_000).isEdit,
      "backspaces past the limit are no edit, at it one")
check(!DictatedBreak(field: 3, text: String(repeating: "x", count: 4_001)).isEdit, "text past the limit is no edit")
check(DictatedBreak(field: 3, text: String(repeating: "x", count: 4_000)).isEdit, "text at the limit is one")
check(!DictatedBreak(ask: 1, field: 3, text: "a").isEdit && !DictatedBreak(answer: 1, field: 3, text: "a").isEdit
      && !DictatedBreak(field: 3, text: "a", dropped: 3).isEdit, "an ask, an answer or a drop is no edit")
check(DictatedBreak(field: 1, text: "x\ry\r\nz").events.filter { $0 == DictatedBreak.shiftReturn[1] }.count == 2,
      "\"\\r\" and \"\\r\\n\" are a ⇧Return each")
check(DictatedBreak.shiftReturn == [.key(hidUsage: 0xE1, down: true, modifiers: 1 << 17), .key(hidUsage: 0x28, down: true, modifiers: 1 << 17),
                                    .key(hidUsage: 0x28, down: false, modifiers: 1 << 17), .key(hidUsage: 0xE1, down: false, modifiers: 0)],
      "⇧Return: shift down, Return down and up with shift, shift up")

var list = WindowList(macName: "Mac", windows: [], active: .desktop)
check(!json(list).contains("dictatedBreaks"), "a list from a host without it leaves the key out")
list.dictatedBreaks = DictatedBreak.generation
check(json(list).contains(#""dictatedBreaks":1"#), "a host that takes kind 56 says dictatedBreaks 1")
check(Wire.decode(WindowList.self, from: Wire.encode(list))?.dictatedBreaks == 1, "and it decodes")
let older = Wire.decode(WindowList.self, from: Wire.encode(WindowList(macName: "Mac", windows: [], active: .desktop)))
check(older != nil && older?.dictatedBreaks == nil, "an older host's list decodes with it nil")

// A checked correction (generation 2; its rules are text-focus's): the wire's own form, and what a host from before makes of it.
let checked = DictatedBreak(backspaces: 2, text: "he ", after: " teh", otherwise: " ")
let checkedKeys = (try? JSONSerialization.jsonObject(with: Wire.encode(checked))) as? [String: Any] ?? [:]
check(Set(checkedKeys.keys) == ["after", "backspaces", "otherwise", "text"] && Wire.decode(DictatedBreak.self, from: Wire.encode(checked)) == checked, "its keys: \(json(checked))")
check(!checked.isEdit && checked.events.isEmpty, "it is no guarded edit: a host that does not know it types none of it")
check(!json(DictatedBreak(ask: 7)).contains("after") && json(DictatedBreak(dropped: DictatedBreak.checkedDropped)) == #"{"dropped":0}"#, "nothing of it in the others; its drop is 0")
list.dictatedBreaks = DictatedBreak.checkedGeneration
check(json(list).contains(#""dictatedBreaks":2"#), "a host that takes it says 2")
// Generation 3, a word picked on the device: one key more, left out by everything before.
let picked = DictatedBreak(backspaces: 2, text: "he ", after: " teh", blind: true)
check(json(picked).contains(#""blind":true"#) && Wire.decode(DictatedBreak.self, from: Wire.encode(picked)) == picked && !json(checked).contains("blind") && !json(DictatedBreak(blind: false)).contains("blind"), "its key: \(json(picked))")
struct CheckedOf2: Decodable, Equatable { var after: String?; var backspaces: Int?; var text: String?; var otherwise: String? }
check(Wire.decode(CheckedOf2.self, from: Wire.encode(picked)) == CheckedOf2(after: " teh", backspaces: 2, text: "he "), "a host of 2 would read the correction in it")
list.dictatedBreaks = DictatedBreak.completionGeneration
check(json(list).contains(#""dictatedBreaks":3"#), "a host that takes it says 3")

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
