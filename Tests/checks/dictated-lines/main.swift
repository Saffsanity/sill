import Foundation

// Dictated Line Breaks: each dictated line arrives once (iOSClient/DictatedLines.swift, SoftNewlines.Gate). A model of
// how iOS 27.1 dictates into a view (its UIDictationController, read: docs/steps/2026-12-22-typing-bugs.md) drives the
// gate; a model of the Mac's field takes what goes out. With -D BEFORE the same model against SoftNewlines as it was
// (no DictatedLines) shows Noah's ABAB.

var passed = 0, failed = 0
func check(_ ok: Bool, _ label: String, _ detail: @autoclosure () -> String = "") {
    if ok { passed += 1; print("ok   \(label)") } else { failed += 1; print("FAIL \(label): \(detail())") }
}

/// The Mac's field: a chat box, where ⇧Return is a new line, or Terminal, where it runs the line.
struct Mac {
    var terminal = false
    /// Whether it says a chat box is one (kind 56).
    var says = false
    var draft = ""
    var ran: [String] = []
    /// Backspaces that found nothing before the caret to delete: they would reach into a line that ran.
    var stray = 0
    var edits = 0
    mutating func take(_ event: InputEvent) {
        switch event {
        case .text(let text):
            edits += 1
            for c in text {
                if c == "\u{8}" { if draft.isEmpty { stray += 1 } else { draft.removeLast() } }
                else if c == "\n" || c == "\r" || c == "\r\n" { ran.append(draft); draft = "" }
                else { draft.append(c) }
            }
        case .key(0x28, true, let modifiers):
            edits += 1
            if modifiers & KeyModifiers.shift.rawValue != 0, !terminal { draft.append("\n") } else { ran.append(draft); draft = "" }
        default: break
        }
    }
    /// All it was typed, the lines it ran first.
    var whole: String { (ran + [draft]).joined(separator: "\n") }
}

/// The input view (InputOverlayView) as the text system calls it, and iOS's dictation on top (`first`, `next`,
/// `finish`).
struct Device {
    var gate: SoftNewlines.Gate = { var g = SoftNewlines.Gate(); g.enabled = true; return g }()
    var composition = TextComposition()
    var mac = Mac()
    var now = 1.0
    /// iOS looked for the partial before and did not find it: it stops listening.
    var cancelled = false
    private var partial = ""

    init(terminal: Bool = false, says: Bool = false, on: Bool = true) {
        mac.terminal = terminal
        mac.says = says
        gate.enabled = on
        gate.asks = says || terminal
    }

    private mutating func apply(_ actions: [SoftNewlines.Action]) {
        for action in actions {
            switch action {
            case .text(let text): mac.take(.text(text))
            case .backspaces(let n): for _ in 0..<n { mac.take(.text("\u{8}")) }
            case .softNewline: KeyChord.press(0x28, with: .shift).forEach { mac.take($0) }
            case .ask(let id): gate.answered(id, field: mac.says && !mac.terminal ? 1 : nil, in: &composition)
            case .guarded(let field, let n, let text):
                DictatedBreak(field: field, backspaces: n, text: text).events.forEach { mac.take($0) }
            }
        }
    }
    mutating func insertText(_ text: String) { apply(gate.insert(text, into: &composition, at: now)) }
    mutating func insertDictationResult(_ text: String) { apply(gate.insertDictated(text, into: &composition, at: now)) }
    mutating func replace(_ range: NSRange, _ text: String) {
        apply(gate.replace(range, with: text, taken: composition.generation, in: &composition, at: now))
    }
    /// What waits goes (the input view's timer).
    mutating func timer() { now += 0.3; apply(gate.flushPendingAsHard(in: &composition)) }
    /// A click on the Mac: what was typed is forgotten.
    mutating func click() {
        apply(gate.flushPendingAsHard(in: &composition))
        apply(gate.forget(in: &composition))
    }

    /// Where iOS finds the partial it wrote last: before the caret.
    private func found() -> NSRange? {
        let document = composition.document, length = partial.utf16.count
        guard !partial.isEmpty, document.hasSuffix(partial) else { return nil }
        return NSRange(location: document.utf16.count - length, length: length)
    }
    /// A phrase's next partial result.
    mutating func hears(_ text: String) {
        guard !cancelled else { return }
        now += 0.2
        if partial.isEmpty { insertText(text) } else if let range = found() { replace(range, text) } else { cancelled = true; return }
        partial = text
    }
    /// The phrase finished, all in one turn: taken back, a space where one belongs, the finished text.
    mutating func finishes(_ text: String, space: Bool = false) {
        guard !cancelled else { return }
        now += 0.4
        if let range = found() { replace(range, "") }
        partial = ""
        if space { insertText(" ") }
        insertDictationResult(text)
    }
    mutating func says(_ hypotheses: [String], _ finished: String, space: Bool = false) {
        hypotheses.forEach { hears($0) }
        finishes(finished, space: space)
    }
}

func letters(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "\n" } }

let slack = ["hello", "hello there", "hello there\n", "hello there\nhow", "hello there\nhow are you"]
let terminal = ["echo", "echo one", "echo one\n", "echo one\necho", "echo one\necho two"]

// 1. Noah's two tries (2026-12-22): "hello there new line how are you" in Slack, "echo one new line echo two" in
// Terminal.
do {
    var d = Device()
    d.says(slack, "Hello there\nhow are you")
    #if BEFORE
    print("BEFORE Slack:    \(d.mac.whole.debugDescription)")
    #endif
    check(d.mac.draft == "hello there\nhow are you" && d.mac.ran.isEmpty && !d.cancelled, "Slack: each line once, nothing sent", d.mac.whole.debugDescription)
    check(d.mac.stray == 0 && d.composition.document == "Hello there\nhow are you", "the text system reads its own finished text", d.composition.document.debugDescription)

    var s = Device(says: true)
    s.says(slack, "Hello there.\nHow are you?")
    check(s.mac.draft == "Hello there.\nHow are you?" && s.mac.ran.isEmpty, "Slack, the Mac says it is a chat box: the finished text whole", s.mac.whole.debugDescription)

    var t = Device(terminal: true)
    t.says(terminal, "echo one\necho two")
    #if BEFORE
    print("BEFORE Terminal: \(t.mac.whole.debugDescription)")
    #endif
    check(t.mac.ran == ["echo one"] && t.mac.draft == "echo two" && t.mac.stray == 0, "Terminal: echo one ran once, echo two waits", "\(t.mac.ran) \(t.mac.draft)")
}

// 2. What the finished text changes, and what it does not.
do {
    var d = Device()
    slack.forEach { d.hears($0) }
    let before = d.mac.edits
    d.finishes(slack.last!)
    check(d.mac.edits == before, "a finished text that says the same sends nothing", "\(d.mac.edits - before) edits")

    var p = Device()
    p.says(slack, "Hello there.\nHow are you?")
    check(p.mac.draft == "hello there\nHow are you?", "the line before the break stays as first typed, the last is finished", p.mac.whole.debugDescription)

    var one = Device()
    one.says(["hello", "hello there"], "Hello there.")
    check(one.mac.whole == "Hello there.", "no line break: as before", one.mac.whole)

    var words = Device()
    words.says(["hello there new", "hello there new line", "hello there\nhow"], "hello there\nhow are you")
    check(words.mac.draft == "hello there\nhow are you", "the words \"new line\" become the break", words.mac.whole.debugDescription)

    var three = Device(terminal: true)
    three.says(["one two", "one two\nthree four", "one two\nthree four\nfive six"], "One two.\nThree four.\nFive six.")
    check(three.mac.ran == ["one two", "three four"] && three.mac.draft == "Five six.", "three lines, each once", three.mac.whole.debugDescription)

    var heard = Device(terminal: true)
    heard.says(["echo won", "echo won\necho too"], "echo one\necho two")
    check(heard.mac.ran == ["echo won"] && heard.mac.draft == "echo two" && !heard.cancelled, "a word of the first line heard better: that line stays, the last is right", heard.mac.whole.debugDescription)

    var revised = Device()
    revised.says(["hello there\n", "Hello there\nhow", "Hello, there\nhow are"], "Hello, there.\nHow are you?")
    check(revised.mac.draft == "hello there\nHow are you?" && !revised.cancelled, "a partial that revises the first line: iOS goes on listening", revised.mac.whole.debugDescription)

    var gone = Device(terminal: true)
    gone.says(["make it", "make it\n", "make it\na new line"], "make it a new line")
    check(gone.mac.ran == ["make it"] && letters(gone.mac.draft) == "anewline", "the break was words after all: nothing typed twice", gone.mac.whole.debugDescription)
}

// 3. More than one phrase, and what comes between.
do {
    var d = Device()
    d.says(slack, "Hello there.\nHow are you?")
    d.says(["i am", "i am fine\nthanks"], "I am fine.\nThanks", space: true)
    check(d.mac.draft == "hello there\nHow are you?i am fine\nThanks" && d.composition.document == "Hello there.\nHow are you? I am fine.\nThanks",
          "a second phrase with a line break: its line is final before iOS types the space before it", d.mac.whole.debugDescription)
    d.says(["bye"], "Bye", space: true)
    check(d.mac.draft.hasSuffix("\nThanks Bye"), "a phrase with no line break has its space", d.mac.whole.debugDescription)
    var c = Device(says: true)
    c.says(slack, "Hello there.\nHow are you?")
    c.says(["i am", "i am fine\nthanks"], "I am fine.\nThanks", space: true)
    check(c.mac.draft == "Hello there.\nHow are you? I am fine.\nThanks", "in a chat box the Mac knows, the second phrase has its space too", c.mac.whole.debugDescription)

    var back = Device()
    back.says(["first line\nsecond", "first line\nsecond line"], "")
    back.timer()
    check(back.mac.draft == "first line\n" && back.mac.stray == 0, "a phrase taken back with nothing in its place: the last line goes", back.mac.whole.debugDescription)

    var wait = Device()
    slack.forEach { wait.hears($0) }
    wait.replace(NSRange(location: 0, length: slack.last!.utf16.count), "")
    check(wait.mac.draft == slack.last!, "what was taken back waits for the finished text", wait.mac.whole.debugDescription)
    #if !BEFORE
    check(wait.gate.due == wait.now + DictatedLines.wait, "at most DictatedLines.wait")
    #endif
    wait.timer()
    check(wait.mac.draft == "hello there\n", "then it goes", wait.mac.whole.debugDescription)

    var click = Device(terminal: true)
    terminal.forEach { click.hears($0) }
    click.click()
    click.finishes("echo one\necho two and three")
    check(click.mac.whole == "echo one\necho two and three", "a click before the finished text: what the Mac has is not typed again", click.mac.whole.debugDescription)

    var key = Device()
    slack.forEach { key.hears($0) }
    key.click()
    key.insertText("a")
    key.finishes("ok")
    check(key.mac.whole == "hello there\nhow are youaok", "a key after the click: the finished text is new", key.mac.whole.debugDescription)

    var hand = Device()
    hand.says(slack, "Hello there.\nHow are you?")
    hand.now += 1
    hand.insertText("\n")
    hand.timer()
    check(hand.mac.ran == ["hello there\nHow are you?"] && hand.mac.draft.isEmpty, "a Return by hand after it sends", hand.mac.whole.debugDescription)
}

// 4. The switch off: exactly what it was, the refused removal and all (the brief: nothing changes there).
do {
    var off = Device(terminal: true, on: false)
    off.says(terminal, "echo one\necho two")
    check(off.mac.ran == ["echo one", "echo twoecho one"] && off.mac.draft == "echo two", "the switch off is as it was", off.mac.whole.debugDescription)
}

#if !BEFORE
// 5. Where what is still to be typed begins (`rest`).
func rest(_ text: String, _ lines: String) -> String { String(decoding: Array(text.utf16)[DictatedLines.rest(of: text, after: lines)...], as: UTF16.self) }
do {
    check(rest("Hello there.\nHow are you?", "hello there\n") == "How are you?", "capitals and full stops aside")
    check(rest("Don’t go.\nStay", "dont go\n") == "Stay", "an apostrophe is no word's end")
    check(rest("你好。\n再见", "你好\n") == "再见", "Chinese")
    check(rest("something else", "hello there\n") == "something else", "nothing shared: all of it")
    check(rest("", "hello\n") == "" && rest("hello", "") == "hello", "nothing on either side")
    check(rest("e\u{301}t\u{e9} 😀\nfin", "été 😀\n") == "fin", "accents and emoji, in UTF-16")
    check(rest("one\n\ntwo", "one\n\n") == "two", "a paragraph's two breaks")
    check(rest("hello there how are you", "hello there\n") == "how are you", "the break gone from the text: after the words")
    check(rest("Echo two. And three", "echo two") == " And three", "a word goes with its full stop, the space after it is still to be typed")
    check(DictatedLines.isBlank("") && DictatedLines.isBlank(" ") && !DictatedLines.isBlank("\n") && !DictatedLines.isBlank("a"), "blank: nothing or spaces")
}
#endif

// 6. 4,000 random phrases, dictated word by word with capitals, full stops, a word heard better in the last line and
// line breaks anywhere, in a chat box that says so, one that does not, and Terminal: each line once.
struct RNG { var state: UInt64
    mutating func int(_ n: Int) -> Int { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return Int(state % UInt64(n)) } }
do {
    var rng = RNG(state: 0x2026_1222_ABAB), failure: String?
    let words = ["hello", "there", "how", "are", "you", "echo", "one", "two", "the", "meeting", "is", "at", "noon", "don't", "你好", "été", "42"]
    sessions: for session in 0..<4_000 {
        let place = rng.int(3)
        var d = Device(terminal: place == 0, says: place == 1)
        var said = ""
        for phrase in 0..<(1 + rng.int(3)) {
            var spoken = "", hypotheses: [String] = []
            for i in 0..<(1 + rng.int(9)) {
                if i > 0 { spoken += rng.int(4) == 0 ? "\n" : " " }
                spoken += words[rng.int(words.count)]
                if rng.int(6) == 0 { spoken += "." }
                hypotheses.append(rng.int(4) == 0 ? spoken.capitalized : spoken)
            }
            let finished = rng.int(2) == 0 ? spoken : spoken.capitalized + "."
            d.says(hypotheses, finished, space: phrase > 0)
            said += (phrase > 0 ? " " : "") + finished
            if d.cancelled || d.mac.stray > 0 || letters(d.mac.whole) != letters(said) || d.composition.document != said {
                failure = "session \(session): said \(said.debugDescription), the Mac has \(d.mac.whole.debugDescription), stray \(d.mac.stray)\(d.cancelled ? ", iOS stopped listening" : "")"
                break sessions
            }
            if place == 1, d.mac.draft != said { failure = "session \(session), a chat box: \(d.mac.draft.debugDescription) for \(said.debugDescription)"; break sessions }
        }
    }
    check(failure == nil, "4,000 random phrases: every line once, in order", failure ?? "")
}

print("dictated-lines: \(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
