import Foundation

// DictationRecord (iOSClient/DictationRecord.swift), compiled as a Debug build compiles it (module.txt, -D DEBUG):
// the shape of what the text system sends, never a character of it.
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias R = DictationRecord

check(R.shape("hello") == (5, 0, false), "five characters, no break")
check(R.shape("\n") == (1, 1, true) && R.shape("\r\n") == (1, 1, true) && R.shape("\r") == (1, 1, true), "a Return on its own, \\r\\n one")
check(R.shape("a\nb\r\nc") == (5, 2, false), "two breaks among other text")
check(R.shape("👋🏽e\u{301}") == (2, 0, false), "characters by grapheme")
check(R.shape("") == (0, 0, false), "nothing")

R.clear()
R.note("insertText", text: "hi\n", mode: "en-US", expected: false, at: 10.0)
R.note("insertDictationResult 2 phrases", text: "\n", mode: "dictation", expected: true, at: 10.25)
R.note("replace", text: "Hi.", range: 3, mode: nil, expected: false, at: 10.3)
check(R.entries.count == 3, "three calls kept")
let lines = R.entries.map(R.line)
check(lines[0] == "start · insertText · chars 3 · breaks 1 · mode en-US", "first: \(lines[0])")
check(lines[1] == "+250ms · insertDictationResult 2 phrases · chars 1 · return alone · mode dictation · dictation expected", "second: \(lines[1])")
check(lines[2] == "+50ms · replace · chars 3 · range 3 · mode none", "third: \(lines[2])")
let copied = R.text(header: "Dictation record: test")
check(copied.hasPrefix("Dictation record: test\nstart · insertText") && copied.components(separatedBy: "\n").count == 4, "the copy: a header, then a line a call")

// Never a character of the text: random texts, every line and the copy checked for each letter of them.
var state: UInt64 = 0x0554_D1C7
func next(_ n: Int) -> Int { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return Int(state % UInt64(n)) }
let pieces = ["Q", "Z", "x", "你", "好", "ㄋ", "👋🏽", "é", "ß", "\n", "\r\n", "\t", "!", "Ж", "ש", "😀", "j", "K"]
var leak: String?
R.clear()
for i in 0..<3_000 {
    var text = ""
    for _ in 0..<(1 + next(12)) { text += pieces[next(pieces.count)] }
    R.note(["insertText", "replace", "setMarkedText", "insertDictationResult 1 phrases"][next(4)], text: text, range: next(5),
           mode: "en-US", expected: next(2) == 0, at: Double(i) * 0.01)
    let line = R.line(R.entries.last!)
    let fixed = Set("start · insertText replace setMarkedText insertDictationResult phrases chars breaks return alone range mode en-US dictation expected +ms 0123456789")
    for ch in text where !fixed.contains(ch) && line.contains(ch) { leak = "\(text.debugDescription) → \(line)"; break }
    if leak != nil { break }
}
check(leak == nil, "3,000 random texts: no line holds a character of the text")
if let leak { print("     \(leak)") }
R.note("the newest", mode: nil, expected: false, at: 99)
check(R.entries.count == R.capacity && R.capacity == 600 && R.entries.last?.call == "the newest",
      "at most 600 calls kept, the oldest going first: \(R.entries.count)")
let copy = R.text(header: "h")
check(!copy.contains("你") && !copy.contains("👋") && !copy.contains("Ж") && !copy.contains("Q"), "nor the copy")
R.clear()
check(R.entries.isEmpty && R.text(header: "h") == "h", "cleared: nothing")
R.note("deleteBackward", mode: "en-US", expected: false, at: 1)
check(R.line(R.entries[0]) == "start · deleteBackward · mode en-US", "a call with no text: \(R.line(R.entries[0]))")
R.clear()
for i in 0..<5 { R.note("read", range: 12, mode: "en-US", expected: false, at: Double(i)) }
R.note("read", range: 3, mode: "en-US", expected: false, at: 5)
R.note("read", range: 3, mode: "en-US", expected: false, at: 6)
R.note("insertText", text: "a", mode: "en-US", expected: false, at: 7)
R.note("insertText", text: "b", mode: "en-US", expected: false, at: 8)
check(R.entries.count == 4 && R.line(R.entries[0]) == "start · read ×5 · range 12 · mode en-US"
      && R.entries[1].repeats == 2 && R.entries[2].repeats == 1 && R.entries[3].repeats == 1,
      "reads of one range in a row are one line; text is never folded: \(R.entries.map(R.line))")

// A line that goes to the Mac twice (Noah, 2026-12-22: ABAB), told by its letters' count alone.
func again(_ typed: [(String, Int, Double)]) -> [Int?] {
    R.clear()
    return typed.map { R.sent($0.0, erased: $0.1, at: $0.2) }
}
check(again([("hello there", 0, 1), ("\n", 0, 1), ("how are you", 0, 2), ("Hello, there", 0, 3), ("\n", 0, 3)]) == [nil, nil, nil, nil, 10],
      "the first line again, after the second and with other capitals: its 10 letters")
check(again([("hello there\nhow are you\n", 0, 1), ("something else\n", 0, 2)]) == [nil, nil], "different lines: nothing")
check(again([("yes\nyes\n", 0, 1)]) == [nil], "a short line may be said twice")
check(again([("hello there\n", 0, 1), ("hello thx", 0, 2), ("ere\n", 1, 3)]) == [nil, nil, 10], "backspaces counted")
check(again([("hello there\n", 0, 1), ("hello there\n", 0, 90)]) == [nil, nil], "a minute later it is another message")
R.clear()
check(R.sent("hello there\n", at: 1) == nil && { R.clear(); return R.sent("hello there\n", at: 2) == nil }(), "cleared with the record")
R.clear()

check(R.Copy.button == "Copy Dictation Record", "the button: \(R.Copy.button)")
check(R.Copy.footnote(12).contains("never the words") && R.Copy.footnote(12).contains("12 so far"), "the footnote counts the calls and says no words")

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
