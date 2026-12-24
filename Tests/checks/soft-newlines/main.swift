import Foundation

var passed = 0
var failed = 0

func check(_ condition: Bool, _ label: String, detail: String = "") {
    if condition {
        passed += 1
        print("ok   \(label)")
    } else {
        failed += 1
        print("FAIL \(label)" + (detail.isEmpty ? "" : ": \(detail)"))
    }
}

struct ChatHarness {
    var gate: SoftNewlines.Gate = { var g = SoftNewlines.Gate(); g.enabled = true; return g }()
    var composition = TextComposition()
    var draft = ""
    var submitted: [String] = []
    var sendingTyped = false
    /// Terminal, a password field, Spotlight: ⇧Return runs the line as Return does.
    var terminal = false
    /// Everything the Mac was typed since the last forget, every Return, soft or not, as "\n".
    var transcript = ""
    /// Backspaces sent by anything but the person's own backspace that found the line empty: they would
    /// reach into a line that was sent or ran.
    var strayBackspaces = 0
    var personBackspace = false
    /// An edit wrote on lines the Mac has for good (DictatedLines) since the last forget: the document says them
    /// as revised, the Mac as first typed.
    var rewrote = false
    /// The Mac's side of kind 56 (DictatedBreaks.swift): the asks sent and not yet answered, the field that has
    /// the Mac's keyboard (its number), whether ⇧Return is a new line there, and the guarded edits it dropped.
    var asks: [Int] = []
    var field = 1
    var fieldIsChat = true
    var dropped = 0
    var guardedTyped = 0

    mutating func send(_ event: InputEvent) {
        if TextInputRules.movesCaret(event), !sendingTyped {
            forgetTyped()
        }
        switch event {
        case .text(let s):
            for ch in s {
                if ch == "\n" || ch == "\r" || ch == "\r\n" || ch == "\t" {
                    submitted.append(draft)
                    draft = ""
                    transcript.append(ch == "\t" ? "\t" : "\n")
                } else if ch == "\u{8}" {
                    if draft.isEmpty, !personBackspace { strayBackspaces += 1 }
                    if !draft.isEmpty { draft.removeLast() }
                    if !transcript.isEmpty { transcript.removeLast() }
                } else {
                    draft.append(ch)
                    transcript.append(ch)
                }
            }
        case .key(let usage, let down, let mods):
            if down, usage == 0x28 {
                transcript.append("\n")
                if mods & KeyModifiers.shift.rawValue != 0, !terminal {
                    draft.append("\n")
                } else {
                    submitted.append(draft)
                    draft = ""
                }
            }
        default:
            break
        }
    }

    mutating func apply(_ actions: [SoftNewlines.Action]) {
        for action in actions {
            switch action {
            case .text(let s):
                send(.text(s))
            case .backspaces(let n):
                for _ in 0..<n { send(.text("\u{8}")) }
            case .softNewline:
                sendingTyped = true
                for ev in KeyChord.press(0x28, with: .shift) { send(ev) }
                sendingTyped = false
            case .ask(let id):
                asks.append(id)
            case .guarded(let f, let backspaces, let text):
                // The Mac (LineBreakField.types): typed only while that field has the keyboard and takes ⇧Return
                // as a new line, as DictatedBreak.events says; else dropped, and the device forgets.
                if f == field, fieldIsChat {
                    guardedTyped += 1
                    sendingTyped = true
                    for ev in DictatedBreak(field: f, backspaces: backspaces, text: text).events { send(ev) }
                    sendingTyped = false
                } else {
                    dropped += 1
                    forgetTyped()
                }
            }
        }
    }

    /// The Mac answers every ask sent so far: the field's number where ⇧Return is a new line, else nothing.
    mutating func answer() {
        let pending = asks
        asks = []
        for id in pending { gate.answered(id, field: fieldIsChat && !terminal ? field : nil, in: &composition) }
    }

    mutating func insertDictated(_ text: String, at now: Double) {
        // After a forget this may be the finished text of the phrase the Mac's caret was moved away from
        // (DictatedLines.init(left:)): the document says it whole, the Mac was typed the rest.
        if composition.sent.isEmpty { rewrote = true }
        apply(gate.insertDictated(text, into: &composition, at: now))
    }

    mutating func forgetTyped() {
        guard !sendingTyped else { return }
        if gate.due != nil {
            apply(gate.flushPendingAsHard(in: &composition))
        }
        defer { transcript = ""; rewrote = false }
        guard !composition.sent.isEmpty || composition.isComposing else { return }
        apply(gate.forget(in: &composition))
    }

    mutating func commitComposition() {
        if gate.due != nil {
            apply(gate.flushPendingAsHard(in: &composition))
        }
        guard composition.isComposing else { return }
        apply(gate.commitComposition(in: &composition))
    }

    mutating func insert(_ text: String, at now: Double) {
        apply(gate.insert(text, into: &composition, at: now))
    }

    mutating func replace(_ range: NSRange, with text: String, taken: Int? = nil, at now: Double) {
        let generation = taken ?? composition.generation, old = transcript, had = dropped + guardedTyped
        var flushed = composition
        if gate.hasPendingReturn { _ = flushed.insert("\n") }
        let crosses = gate.enabled && flushed.refusal(range, with: text, taken: generation) == .final
        apply(gate.replace(range, with: text, taken: generation, in: &composition, at: now))
        if crosses { rewrote = true }
        // Not one letter up to the last line break that was final changes on the Mac, whatever the edit.
        if crosses, dropped + guardedTyped == had, let end = old.lastIndex(where: { $0 == "\n" || $0 == "\t" }) {
            if !transcript.hasPrefix(old[...end]) { finalChanged += 1 }
        }
    }

    /// Edits that changed what was final.
    var finalChanged = 0
    /// Whether the Mac has what the device holds: all of it, or after an edit on lines that were final, all after
    /// them.
    var agrees: Bool {
        if rewrote { return finalChanged == 0 && transcript.hasSuffix(normalizeBreaks(composition.afterFence)) }
        return transcript == normalizeBreaks(composition.sent)
    }

    mutating func select(_ range: NSRange) {
        if gate.hasPendingReturn {
            apply(gate.willSelect(in: &composition))
        }
        composition.select(range)
    }

    mutating func deleteBackward() {
        personBackspace = true
        apply(gate.deleteBackward(in: &composition))
        personBackspace = false
    }

    mutating func setMarked(_ text: String?, selected: NSRange, at now: Double) {
        apply(gate.setMarked(text, selected: selected, in: &composition, at: now))
    }

    mutating func unmark(at now: Double) {
        apply(gate.unmark(in: &composition, at: now))
    }

    mutating func timerFired() {
        apply(gate.flushPendingAsHard(in: &composition))
    }
}

func normalizeBreaks(_ s: String) -> String {
    var out = ""
    for ch in s {
        if ch == "\n" || ch == "\r" || ch == "\r\n" {
            out.append("\n")
        } else {
            out.append(ch)
        }
    }
    return out
}

// 1. Switch metadata & UserDefaults string/bool reading; the words in Settings (the review's finding 3).
do {
    check(SoftNewlines.switchKey == "Sill.dictatedLineBreaks" && SoftNewlines.defaultOn == false,
          "the switch is Sill.dictatedLineBreaks and is off unless turned on")
    check(SoftNewlines.Copy.title == "Dictated Line Breaks" &&
          SoftNewlines.Copy.footnote == "Line breaks in dictated text go to the Mac as Shift-Return, which starts a new line in most chat boxes instead of sending. Return on its own still sends. Not for Terminal or spreadsheets.",
          "Settings names it Dictated Line Breaks, with Noah's footnote")
    check(!SoftNewlines.Copy.footnote.contains("paste") && !SoftNewlines.Copy.title.contains("Soft"),
          "the words promise nothing about pasted text and say no \"soft\"")
    let suiteName = "test.dictatedLineBreaks.\(UUID().uuidString)"
    let suite = UserDefaults(suiteName: suiteName)!
    defer { suite.removePersistentDomain(forName: suiteName) }
    check(!SoftNewlines.isEnabled(in: suite), "unset UserDefaults follows defaultOn (false)")
    suite.set("1", forKey: SoftNewlines.switchKey)
    check(SoftNewlines.isEnabled(in: suite), "launch-argument string \"1\" turns it on")
    suite.set(false, forKey: SoftNewlines.switchKey)
    check(!SoftNewlines.isEnabled(in: suite), "explicit false turns it off")
}

// 2. Single-newline classification & action expansion.
check(SoftNewlines.isSingleNewline("\n") && SoftNewlines.isSingleNewline("\r") && SoftNewlines.isSingleNewline("\r\n"),
      "isSingleNewline matches LF, CR and CRLF")
check(!SoftNewlines.isSingleNewline("") && !SoftNewlines.isSingleNewline("\n\n") && !SoftNewlines.isSingleNewline("a\n"),
      "isSingleNewline rejects empty, double and text-bearing strings")
check(SoftNewlines.actions(for: [.text("\nhi\r\n\r")], soft: true) == [.softNewline, .text("hi"), .softNewline, .softNewline],
      "actions(soft: true) expands LF, CRLF and CR including leading, trailing and consecutive breaks")
check(SoftNewlines.actions(for: [.text("a\r\nb")], soft: false) == [.text("a\r\nb")],
      "actions(soft: false) preserves text verbatim")

// 3. Finding 4: with the key row's shift latched, only "\n" and "\t" go as ⇧Return and ⇧Tab, as before.
check(SoftNewlines.takesLatchedShift("\n") && SoftNewlines.takesLatchedShift("\t"),
      "latched shift: \"\\n\" and \"\\t\" go as ⇧Return and ⇧Tab")
check(!SoftNewlines.takesLatchedShift("\r") && !SoftNewlines.takesLatchedShift("\r\n")
      && !SoftNewlines.takesLatchedShift("\n\n") && !SoftNewlines.takesLatchedShift("a"),
      "latched shift: \"\\r\" and \"\\r\\n\" go as text, as before the switch existed")

// 4. CRLF insert & UTF-16 offset preservation on a later correction after the last break.
do {
    var h = ChatHarness()
    h.insert("before\r\nafter", at: 1.0)
    check(h.submitted.isEmpty && h.draft == "before\nafter" && h.composition.fence == 8,
          "a multi-line insert with CRLF stays in the draft; what came before the break is final")

    var h2 = ChatHarness()
    h2.insert("a\r\nb\nc", at: 1.0)
    check(h2.composition.document.utf16.count == 6,
          "TextComposition preserves exact 6 UTF-16 units for \"a\\r\\nb\\nc\"")
    h2.replace(NSRange(location: 5, length: 1), with: "C", at: 2.0)
    check(h2.submitted.isEmpty && h2.draft == "a\nb\nC",
          "a correction after the last break lands at its UTF-16 offset across a CRLF")
}

// 5. A voice keyboard streaming token by token ("line 1", "\n", "line 2", "\n", "\n", "line 3"): one draft.
do {
    var h = ChatHarness()
    h.insert("First line", at: 10.000)
    h.insert("\n", at: 10.012)          // a Return on its own from UITextDocumentProxy
    h.insert("Second line", at: 10.025) // its next words 13 ms later: the Return was a dictated break
    h.insert("\n", at: 10.035)
    h.insert("\n", at: 10.042)          // a new paragraph: both wait together
    h.insert("Third line", at: 10.055)
    check(h.submitted.isEmpty && h.draft == "First line\nSecond line\n\nThird line",
          "a voice keyboard's token stream with line breaks stays in one draft",
          detail: "submitted=\(h.submitted), draft=\(h.draft.debugDescription)")

    h.insert("\n", at: 12.000)
    h.timerFired()
    check(h.submitted == ["First line\nSecond line\n\nThird line"] && h.draft.isEmpty
          && h.composition.fence == h.composition.sent.utf16.count,
          "a Return on its own after the stream sends the whole message once")
}

// 6. Finding 1: a Return tapped or pressed by hand always sends, however fast the next key, however busy Sill is.
do {
    // "ok", Return, then "n" handled 1 ms later (Sill's main thread was busy, or two thumbs were fast).
    var h = ChatHarness()
    h.insert("o", at: 0.000)
    h.insert("k", at: 0.025)
    h.insert("\n", at: 0.065)
    check(h.gate.hasPendingReturn && h.submitted.isEmpty, "a Return on its own from the text system waits")
    h.insert("n", at: 0.066)
    check(h.submitted == ["ok"] && h.draft == "n" && !h.gate.hasPendingReturn,
          "a single character right after a Return: the Return sends", detail: "submitted=\(h.submitted) draft=\(h.draft.debugDescription)")

    // An input method's first letter (Pinyin, Japanese kana) right after.
    var hm = ChatHarness()
    hm.insert("ok", at: 1.000)
    hm.insert("\n", at: 1.010)
    hm.setMarked("n", selected: NSRange(location: 1, length: 0), at: 1.011)
    check(hm.submitted == ["ok"], "an input method's single letter right after a Return: the Return sends")

    // An emoji (one character, several scalars) right after.
    var he = ChatHarness()
    he.insert("ok", at: 1.000)
    he.insert("\n", at: 1.010)
    he.insert("👍🏽", at: 1.012)
    check(he.submitted == ["ok"] && he.draft == "👍🏽", "an emoji right after a Return: the Return sends")

    // Two Returns tapped fast, then a key.
    var h2 = ChatHarness()
    h2.insert("ok", at: 1.000)
    h2.insert("\n", at: 1.010)
    h2.insert("\n", at: 1.020)
    h2.insert("a", at: 1.030)
    check(h2.submitted == ["ok", ""] && h2.draft == "a", "two Returns then a key: both Returns send")

    // A backspace right after (the review's nit: #440 cancelled the Return, so it never went).
    var hb = ChatHarness()
    hb.insert("abc", at: 1.0)
    hb.insert("\n", at: 2.0)
    hb.deleteBackward()
    check(!hb.gate.hasPendingReturn && hb.submitted == ["abc"] && hb.draft.isEmpty,
          "a backspace right after a Return: the Return sends first, then the backspace, as with the switch off")

    // A correction right after.
    var hr = ChatHarness()
    hr.insert("send", at: 2.0)
    hr.insert("\n", at: 3.000)
    hr.replace(NSRange(location: 0, length: 4), with: "Send", at: 3.010)
    check(hr.submitted == ["send"] && hr.draft.isEmpty && !hr.gate.hasPendingReturn,
          "a correction right after a Return: the Return sends, the correction across it is refused")

    // A stale correction right after: the Return still sends.
    var hs = ChatHarness()
    hs.insert("old", at: 1.0)
    let staleGen = hs.composition.generation
    hs.forgetTyped()
    hs.draft = ""
    hs.insert("send", at: 2.0)
    hs.insert("\n", at: 3.000)
    hs.replace(NSRange(location: 0, length: 3), with: "OLD", taken: staleGen, at: 3.010)
    check(hs.submitted == ["send"] && hs.draft.isEmpty, "a stale correction right after a Return: the Return sends")

    // A hardware Return's press: at once, no wait.
    var hk = ChatHarness()
    hk.insert("ok", at: 1.000)
    hk.gate.expectsHandReturn = true
    hk.insert("\n", at: 1.010)
    check(hk.submitted == ["ok"] && !hk.gate.hasPendingReturn, "a hardware Return pressed goes at once")
    hk.insert("\n", at: 1.011)
    check(hk.gate.hasPendingReturn && !hk.gate.expectsHandReturn, "the press counts for one Return only")
    check(SoftNewlines.isReturnKey(0x28) && SoftNewlines.isReturnKey(0x58) && !SoftNewlines.isReturnKey(0x2B)
          && !SoftNewlines.isReturnKey(0x2C), "Return and the keypad's Enter are Returns; Tab and Space are not")

    // Two characters or more right after: a voice keyboard's next words.
    check(SoftNewlines.isStreamedFollowUp("ab") && SoftNewlines.isStreamedFollowUp("第二行")
          && !SoftNewlines.isStreamedFollowUp("a") && !SoftNewlines.isStreamedFollowUp("e\u{301}")
          && !SoftNewlines.isStreamedFollowUp("\r\n") && !SoftNewlines.isStreamedFollowUp(""),
          "two characters or more follow a dictated break; one character is a key")

    // Fast two-thumb typing where nothing follows the Return.
    var hf = ChatHarness()
    hf.insert("o", at: 0.000)
    hf.insert("k", at: 0.025)
    hf.insert("\n", at: 0.065)
    hf.timerFired()
    check(hf.submitted == ["ok"] && hf.draft.isEmpty && hf.composition.fence == 3,
          "\"ok\" + Return with nothing after it sends after the wait")

    // A later edit past the window: the Return went first.
    var hl = ChatHarness()
    hl.insert("one", at: 1.000)
    hl.insert("\n", at: 2.000)
    hl.setMarked(nil, selected: NSRange(location: 0, length: 0), at: 2.030)
    check(hl.gate.pendingReturnAt == 2.000, "setMarked(nil) keeps the Return's wait as it was")
    hl.insert("two words", at: 2.060)
    check(hl.submitted == ["one"] && hl.draft == "two words", "words 60 ms after a Return: the Return sends")

    // Selection while a Return waits.
    var hsel = ChatHarness()
    hsel.insert("abc", at: 1.0)
    hsel.insert("\n", at: 2.0)
    hsel.select(NSRange(location: 2, length: 1))
    check(hsel.submitted == ["abc"] && !hsel.gate.hasPendingReturn,
          "a selection while a Return waits sends the Return first")
}

// 7. Finding 1, random: typing by hand alone (single characters, Returns, backspaces, input-method letters) at
// any speed, the wait's timer firing in time or late (a busy main thread): every Return sends.
do {
    var hand = RNG(state: 0x0D1C_7A7E_2026_1215)
    var failure: String?
    sessions: for session in 0..<3_000 {
        var h = ChatHarness()
        var now = 1.0
        var returns = 0
        for _ in 0..<30 {
            now += [0.0005, 0.010, 0.030, 0.044, 0.050, 0.200][hand.int(6)]
            if h.gate.hasPendingReturn, hand.int(2) == 0 { h.timerFired() }
            switch hand.int(6) {
            case 0, 1: h.insert(hand.pick(["a", "Z", "1", ".", " ", "é", "👍🏽", "你"]), at: now)
            case 2: h.insert(hand.pick(["\n", "\r", "\r\n"]), at: now); returns += 1
            case 3: h.deleteBackward()
            case 4: h.gate.expectsHandReturn = true; h.insert("\n", at: now); returns += 1
            default:
                h.setMarked(hand.pick(["n", "ㄋ", "か"]), selected: NSRange(location: 1, length: 0), at: now)
                h.unmark(at: now)
            }
        }
        h.timerFired()
        if h.submitted.count != returns {
            failure = "session \(session): \(returns) Returns, \(h.submitted.count) sent"
            break sessions
        }
    }
    check(failure == nil, "3,000 random sessions typed by hand: every Return sends", detail: failure ?? "")
}

// 8. Finding 2: no correction crosses a line break that has gone out. In Terminal ⇧Return runs the line.
do {
    // The review's case: a voice keyboard types two commands in one go, then polishes the whole draft.
    var t = ChatHarness()
    t.terminal = true
    t.insert("echo one\necho two", at: 1.0)
    check(t.submitted == ["echo one"] && t.draft == "echo two", "Terminal: the first line ran at the dictated break")
    t.replace(NSRange(location: 0, length: 17), with: "Echo one\necho two.", at: 1.5)
    check(t.submitted == ["echo one"] && t.draft == "echo two." && t.strayBackspaces == 0,
          "Terminal: a correction across the break changes the last line alone: nothing is typed or run a second time",
          detail: "ran=\(t.submitted) line=\(t.draft.debugDescription) stray=\(t.strayBackspaces)")
    t.replace(NSRange(location: 9, length: 9), with: "echo 2", at: 1.6)
    check(t.submitted == ["echo one"] && t.draft == "echo 2" && t.strayBackspaces == 0,
          "Terminal: a correction after the last break still goes")

    // The same, streamed token by token.
    var ts = ChatHarness()
    ts.terminal = true
    ts.insert("echo one", at: 1.000)
    ts.insert("\n", at: 1.010)
    ts.insert("echo two", at: 1.020)
    ts.replace(NSRange(location: 0, length: 17), with: "Echo one\necho two.", at: 1.5)
    check(ts.submitted == ["echo one"] && ts.draft == "echo two." && ts.strayBackspaces == 0,
          "Terminal, streamed: a correction across the break changes the last line alone")

    // Multi-line marked text committed, then corrected across its break.
    var tm = ChatHarness()
    tm.terminal = true
    tm.setMarked("ls\npwd", selected: NSRange(location: 6, length: 0), at: 1.0)
    tm.unmark(at: 1.1)
    tm.replace(NSRange(location: 0, length: 6), with: "LS\npwd", at: 1.2)
    check(tm.submitted == ["ls"] && tm.draft == "pwd" && tm.strayBackspaces == 0,
          "Terminal: a composition's break is final once committed")

    // In a chat box that did not say it is one: the lines before the break keep their first words, the last is polished.
    var c = ChatHarness()
    c.insert("echo one\necho two", at: 1.0)
    c.replace(NSRange(location: 0, length: 17), with: "Echo one\necho two.", at: 1.5)
    check(c.submitted.isEmpty && c.draft == "echo one\necho two.",
          "chat box: of a correction across a dictated break only the last line's part goes")
    var co = ChatHarness()
    co.gate.enabled = false
    co.insert("echo one\necho two", at: 1.0)
    co.replace(NSRange(location: 0, length: 17), with: "Echo one\necho two.", at: 1.5)
    check(co.submitted == ["echo one"] && co.draft == "echo two", "the switch off refuses it whole, as before")
}

// 9. Whole-document correction & Korean cross-fence retype after an already-submitted hard Return.
do {
    var h = ChatHarness()
    h.insert("one", at: 1.0)
    h.insert("\n", at: 2.0)
    h.timerFired()
    h.insert("tow", at: 3.0)
    h.replace(NSRange(location: 0, length: 7), with: "one\ntwo", at: 3.5)
    check(h.submitted == ["one"] && h.draft == "two",
          "whole-document correction after hard Return preserves fenced prefix and fixes \"tow\" -> \"two\"")

    var kr = ChatHarness()
    kr.insert("한글", at: 1.0)
    kr.insert("\n", at: 2.0)
    kr.timerFired()
    kr.insert("ㅎ", at: 3.0)
    kr.select(NSRange(location: 2, length: 2))
    kr.deleteBackward()
    kr.insert("\n하", at: 3.1)
    check(kr.submitted == ["한글"] && kr.draft == "하",
          "Korean cross-fence retype after hard Return preserves syllable \"하\" without resending")
}

// 10. Literal U+2028, marked text CRLF + emoji, Tab fencing, and the switch off.
do {
    for mode in [false, true] {
        var h = ChatHarness()
        h.gate.enabled = mode
        h.insert("A\u{2028}B", at: 1.0)
        check(h.submitted.isEmpty && h.draft == "A\u{2028}B",
              "literal U+2028 stays Unicode text when enabled=\(mode)")
    }

    var hm = ChatHarness()
    hm.setMarked("A\r\n😀B\n", selected: NSRange(location: 3, length: 0), at: 1.0)
    check((hm.composition.marked! as NSString).substring(from: 3) == "😀B\n",
          "marked text with CRLF before emoji keeps UTF-16 caret at emoji boundary")
    hm.unmark(at: 1.1)
    check(hm.submitted.isEmpty && hm.draft == "A\n😀B\n" && hm.composition.fence == hm.composition.sent.utf16.count,
          "unmark commits multi-line marked text with dictated breaks, final up to the last")

    var ht = ChatHarness()
    ht.insert("field1\tline1\nline2", at: 1.0)
    check(ht.submitted == ["field1"] && ht.draft == "line1\nline2" && ht.composition.fence == 13,
          "a Tab inside dictated text still moves on; the break after it stays in the draft")

    var hd = ChatHarness()
    hd.gate.enabled = false
    hd.insert("line 1\nline 2", at: 1.0)
    hd.replace(NSRange(location: 7, length: 6), with: "two\r\nthree", at: 2.0)
    check(hd.submitted == ["line 1", "two"] && hd.draft == "three",
          "when off, embedded LF and CRLF send Returns")

    var ho = ChatHarness()
    ho.gate.enabled = false
    ho.insert("ok", at: 1.0)
    ho.insert("\n", at: 1.001)
    check(ho.submitted == ["ok"] && !ho.gate.hasPendingReturn, "when off, a Return goes at once")
}

// 11. 5,000 seeded random multi-paragraph dictation, token-streamed newlines, composition and chat sessions,
// half of them in Terminal: what the Mac was typed matches what the device holds, and no edit but the
// person's own backspace ever reaches into a line that was sent or ran.
struct RNG {
    var state: UInt64
    mutating func next() -> UInt64 {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return state
    }
    mutating func int(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func pick<T>(_ items: [T]) -> T { items[int(items.count)] }
}

// No lone "\r" here: one typed at the end of an edit and a "\n" at the start of the next make one character
// in what the device holds and two Returns on the Mac, which this comparison cannot tell apart (section 7 and
// the CRLF cases above cover a lone "\r").
let chunks = ["hello", " world", "你好", "👋🏽", "e\u{301}", "a\nb", "o\r\nt", "p1\n\np2\r\np3", "\nleading", "trailing\r\n", "lit\u{2028}sep"]
let singleBreaks = ["\n", "\r\n"]
var rng = RNG(state: 0x50F7_2026_1126)
var randomFailure: String?

outer: for session in 0..<5_000 {
    var h = ChatHarness()
    h.gate.enabled = rng.int(5) != 0
    h.terminal = rng.int(2) == 0
    var now = 1.0
    for step in 0..<25 {
        let op = rng.int(9)
        switch op {
        case 0...2:
            now += rng.int(2) == 0 ? 0.015 : 0.120
            h.insert(rng.pick(chunks), at: now)
        case 3:
            now += rng.int(2) == 0 ? 0.015 : 0.120
            h.insert(rng.pick(singleBreaks), at: now)
            if h.gate.hasPendingReturn && rng.int(2) == 0 {
                now += 0.060
                h.timerFired()
            }
        case 4, 5:
            if !h.gate.hasPendingReturn, !h.composition.isComposing {
                let ns = h.composition.document as NSString
                if ns.length > 0 {
                    let a = rng.int(ns.length + 1)
                    let b = rng.int(ns.length + 1)
                    let lo = min(a, b), hi = max(a, b)
                    let r = ns.rangeOfComposedCharacterSequences(for: NSRange(location: lo, length: max(hi - lo, 0)))
                    if r.location + r.length <= ns.length {
                        now += 0.020
                        h.replace(r, with: rng.pick(chunks), at: now)
                    }
                }
            }
        case 6:
            now += 0.020
            h.deleteBackward()
        case 7:
            now += 0.020
            let m = rng.pick(["pin\r\nyin", "ㄋㄧˇ", "a\nb"])
            h.setMarked(m, selected: NSRange(location: (m as NSString).length, length: 0), at: now)
            if rng.int(2) == 0 {
                now += 0.015
                h.unmark(at: now)
            }
        default:
            now += 0.080
            h.forgetTyped()
            h.draft = ""
        }

        if h.strayBackspaces != 0 {
            randomFailure = "session \(session) step \(step): an edit reached into a line that was sent or ran"
            break outer
        }
        if !h.gate.hasPendingReturn && !h.composition.isComposing {
            let expected = normalizeBreaks(h.composition.sent)
            if !h.agrees {
                randomFailure = "session \(session) step \(step): the Mac has \(h.transcript.debugDescription), the device \(expected.debugDescription)"
                break outer
            }
        }
    }
}
check(randomFailure == nil, "5,000 random dictation, token-stream, chat and Terminal sessions", detail: randomFailure ?? "")

// Standalone CRLF pending Return keeps its exact 2-unit UTF-16 length on a later correction.
do {
    var h = ChatHarness()
    h.insert("A", at: 1.000)
    h.insert("\r\n", at: 1.005)
    h.insert("Bb", at: 1.010)
    h.replace(NSRange(location: 3, length: 1), with: "C", at: 1.020)
    check(h.composition.sent == "A\r\nCb" && h.draft == "A\nCb" && h.submitted.isEmpty,
          "a held CRLF keeps UTF-16 offsets across a later correction",
          detail: "sent=\(h.composition.sent.debugDescription) draft=\(h.draft.debugDescription)")
}

// Empty insert clears marked text.
do {
    var h = ChatHarness()
    h.setMarked("pin", selected: NSRange(location: 3, length: 0), at: 1.0)
    h.insert("", at: 1.1)
    check(!h.composition.isComposing && h.composition.marked == nil,
          "insert(\"\") clears marked text instead of leaving composition stuck")
}

// Focus loss (commitComposition) and caret-moving click (forgetTyped) keep multi-line marked text in one draft.
do {
    var h = ChatHarness()
    h.setMarked("line 1\nline 2", selected: NSRange(location: 13, length: 0), at: 1.0)
    h.commitComposition()
    check(h.draft == "line 1\nline 2" && h.submitted.isEmpty && !h.composition.isComposing,
          "commitComposition sends multi-line marked text with dictated breaks")

    var h2 = ChatHarness()
    h2.setMarked("para 1\npara 2", selected: NSRange(location: 13, length: 0), at: 2.0)
    h2.forgetTyped()
    check(h2.draft == "para 1\npara 2" && h2.submitted.isEmpty && h2.composition.sent.isEmpty && !h2.composition.isComposing,
          "forgetTyped commits multi-line marked text with dictated breaks before forgetting")
}

// 12. A Return on its own over a selection is the person's: it goes as Return (the mutant of e706dd1b's run that
// no case caught).
do {
    var h = ChatHarness()
    h.insert("hello", at: 1.0)
    h.select(NSRange(location: 1, length: 2))
    h.insert("\n", at: 1.5)
    check(h.submitted == ["h"] && h.draft == "lo", "a Return over a selection sends, as Return",
          detail: "sent=\(h.submitted) draft=\(h.draft.debugDescription)")
}

// 13. Dictation's own call (insertDictationResult, which no key reaches): every line break in it is dictated, a
// Return on its own too, at once and however small its pieces; a Return through insertText is still the
// keyboard's and goes by its own rule.
do {
    var h = ChatHarness()
    h.insertDictated("first line", at: 1.0)
    h.insertDictated("\n", at: 1.4)
    check(!h.gate.hasPendingReturn && h.submitted.isEmpty && h.draft == "first line\n",
          "dictation's own Return on its own is a line break at once, nothing held")
    h.insertDictated("I", at: 2.0)
    h.insertDictated("\r\n", at: 3.0)
    h.insertDictated("ok", at: 3.5)
    check(h.submitted.isEmpty && h.draft == "first line\nI\nok", "dictation's slow, one-character pieces stay one draft",
          detail: "sent=\(h.submitted) draft=\(h.draft.debugDescription)")
    h.insert("\n", at: 4.0)
    h.timerFired()
    check(h.submitted == ["first line\nI\nok"], "a Return through insertText while dictating is the keyboard's: it sends")

    var off = ChatHarness()
    off.gate.enabled = false
    off.insertDictated("a\nb", at: 1.0)
    check(off.submitted == ["a"] && off.draft == "b", "switch off: dictation's own call types as insertText did")

    var held = ChatHarness()
    held.insert("x", at: 1.0)
    held.insert("\n", at: 1.010)
    held.insertDictated("y", at: 1.020)
    check(held.submitted == ["x"] && held.draft == "y", "a keyboard Return held before dictation's call goes by its own rule: one character after it, it sends")
}

// 14. The Mac says where ⇧Return went (kind 56). In a chat box: a correction across the line breaks goes, as one
// guarded edit for that field, so dictation's capitals and full stops reach the lines before a break.
do {
    var c = ChatHarness()
    c.gate.asks = true
    c.insert("hello there\nhow are you", at: 1.0)
    check(c.asks.count == 1 && c.draft == "hello there\nhow are you", "a dictated break to a Mac that answers asks once")
    c.answer()
    check(c.gate.openField == 1 && c.composition.fence == 0, "the Mac's yes opens the break: nothing before it is final")
    c.replace(NSRange(location: 0, length: 23), with: "Hello there.\nHow are you?", at: 1.5)
    check(c.submitted.isEmpty && c.draft == "Hello there.\nHow are you?" && c.guardedTyped == 1 && c.strayBackspaces == 0,
          "chat box: the correction across the break goes, guarded, and nothing is sent",
          detail: "draft=\(c.draft.debugDescription) guarded=\(c.guardedTyped)")
    check(normalizeBreaks(c.composition.sent) == c.transcript, "the Mac has what the device holds after a guarded correction")
    c.replace(NSRange(location: 0, length: 5), with: "Hi", at: 1.6)
    check(c.draft == "Hi there.\nHow are you?" && c.guardedTyped == 2, "it stays open for the next correction")
    c.replace(NSRange(location: 21, length: 1), with: "!", at: 1.7)
    check(c.draft == "Hi there.\nHow are you!" && c.guardedTyped == 2, "a correction after the last break goes as any does, unguarded")
    c.insert("\n", at: 2.0)
    c.timerFired()
    check(c.submitted == ["Hi there.\nHow are you!"], "Return on its own still sends the whole message")
    c.replace(NSRange(location: 0, length: 2), with: "Yo", at: 2.5)
    check(c.submitted == ["Hi there.\nHow are you!"] && c.draft.isEmpty && c.strayBackspaces == 0,
          "after a Return that sent, no correction crosses it")

    // The Mac's no, an older Mac, Terminal: nothing opens, as before.
    var n = ChatHarness()
    n.gate.asks = true
    n.fieldIsChat = false
    n.insert("one\ntwo", at: 1.0)
    n.answer()
    n.replace(NSRange(location: 0, length: 7), with: "One\ntwo", at: 1.5)
    check(n.gate.openField == nil && n.guardedTyped == 0 && n.submitted.isEmpty && n.draft == "one\ntwo",
          "the Mac's no: a correction across the break is refused, as before")
    var t = ChatHarness()
    t.gate.asks = true
    t.terminal = true
    t.insert("echo one\necho two", at: 1.0)
    t.answer()
    t.replace(NSRange(location: 0, length: 17), with: "Echo one\necho two.", at: 1.5)
    check(t.submitted == ["echo one"] && t.draft == "echo two." && t.strayBackspaces == 0 && t.guardedTyped == 0,
          "Terminal (the Mac says no): nothing is typed or run a second time")
    var o = ChatHarness()
    o.insert("one\ntwo", at: 1.0)
    check(o.asks.isEmpty, "an older Mac is asked nothing")
    var offAsk = ChatHarness()
    offAsk.gate.enabled = false
    offAsk.gate.asks = true
    offAsk.insert("one\ntwo", at: 1.0)
    check(offAsk.asks.isEmpty && offAsk.submitted == ["one"], "switch off: nothing asked, a Return as before")
    var tab = ChatHarness()
    tab.gate.asks = true
    tab.insert("name\tvalue\nnext", at: 1.0)
    check(tab.asks.isEmpty, "an edit with a Tab of its own asks nothing: it stays final")
    var hard = ChatHarness()
    hard.gate.asks = true
    hard.insert("ok", at: 1.0)
    hard.insert("\n", at: 1.010)
    hard.insert("z", at: 1.020)
    check(hard.asks.isEmpty, "a Return that went as Return asks nothing")
}

// 15. The answer comes late, or about another field: never across what another field or a Return made final.
do {
    // An answer after the composition forgot (a click): nothing opens.
    var f = ChatHarness()
    f.gate.asks = true
    f.insert("one\ntwo", at: 1.0)
    f.forgetTyped()
    f.draft = ""
    f.insert("three", at: 1.2)
    f.answer()
    check(f.gate.openField == nil, "an answer about a document forgotten since opens nothing")

    // A Return typed before the answer comes: what it sent stays final.
    var r = ChatHarness()
    r.gate.asks = true
    r.insert("one\ntwo", at: 1.0)
    r.insert("\n", at: 1.1)
    r.timerFired()
    r.answer()
    r.replace(NSRange(location: 0, length: 3), with: "One", at: 1.5)
    check(r.submitted == ["one\ntwo"] && r.draft.isEmpty && r.guardedTyped == 0 && r.strayBackspaces == 0,
          "an answer after a Return that sent opens nothing before it")

    // Open in field 1; the Mac's keyboard moves to field 2 (a chat box too) by the Mac's own doing: a break there
    // is answered with field 2, which never opens field 1's lines.
    var m = ChatHarness()
    m.gate.asks = true
    m.insert("a1\na2", at: 1.0)
    m.answer()
    m.field = 2
    m.draft = ""
    m.insert("b1\nb2", at: 1.2)
    m.answer()
    check(m.gate.openField == 1 && m.composition.fence > 0, "another field's yes does not open the first field's lines")

    // Open in field 1, then the Mac's keyboard goes to Terminal by the Mac's own doing: the guarded correction is
    // dropped, typed nowhere, and the device forgets.
    var d = ChatHarness()
    d.gate.asks = true
    d.insert("ls\npwd", at: 1.0)
    d.answer()
    d.field = 2
    d.fieldIsChat = false
    d.terminal = true
    d.draft = ""
    let before = d.transcript
    d.replace(NSRange(location: 0, length: 6), with: "LS\npwd", at: 1.5)
    check(d.dropped == 1 && d.submitted.isEmpty && d.draft.isEmpty && d.composition.sent.isEmpty && before == "ls\npwd",
          "the field changed: the Mac drops the correction, nothing is typed or run, and the device forgets",
          detail: "dropped=\(d.dropped) ran=\(d.submitted) sent=\(d.composition.sent.debugDescription)")

    // The person's backspaces take back a Return that sent, down to where an older ask's edit ended: its yes,
    // coming now, opens nothing (the line before went with the message).
    var b = ChatHarness()
    b.gate.asks = true
    b.insert("a\nb", at: 1.0)
    b.insert("\n", at: 1.1)
    b.timerFired()
    b.deleteBackward()
    b.deleteBackward()
    b.answer()
    b.replace(NSRange(location: 0, length: 2), with: "A\n", at: 1.5)
    check(b.gate.openField == nil && b.guardedTyped == 0 && b.strayBackspaces == 0 && b.submitted == ["a\nb"],
          "an ask from before a Return that sent and the person's backspaces opens nothing",
          detail: "open=\(String(describing: b.gate.openField)) guarded=\(b.guardedTyped) stray=\(b.strayBackspaces)")

    // Two edits asked before either answer comes: both open, the later first, then the earlier.
    var two = ChatHarness()
    two.gate.asks = true
    two.insert("one\ntwo", at: 1.0)
    two.insert(" more\nthree", at: 1.2)
    check(two.asks.count == 2, "two edits, two asks")
    two.answer()
    check(two.composition.fence == 0 && two.gate.openField == 1, "both open once both answers came: \(two.composition.fence)")
    two.replace(NSRange(location: 0, length: 3), with: "One", at: 1.5)
    check(two.draft == "One\ntwo more\nthree" && two.guardedTyped == 1 && two.submitted.isEmpty,
          "a correction of the first line goes, guarded", detail: two.draft.debugDescription)

    // An earlier edit's yes waits for the later one's: it never opens the later edit's breaks before the Mac
    // said where those went.
    var w = ChatHarness()
    w.gate.asks = true
    w.insert("one\ntwo", at: 1.0)
    w.insert(" more\nthree", at: 1.2)
    let wIDs = w.asks
    w.asks = []
    w.gate.answered(wIDs[0], field: 1, in: &w.composition)
    check(w.composition.fence == 13 && w.gate.openField == nil, "a yes for the first edit alone opens nothing yet: \(w.composition.fence)")
    w.gate.answered(wIDs[1], field: nil, in: &w.composition)
    check(w.composition.fence == 13 && w.gate.openField == nil, "the second's no: nothing ever opens")

    // The earlier edit's yes names another field than the later one's: only the later edit's breaks open.
    var x = ChatHarness()
    x.gate.asks = true
    x.insert("one\ntwo", at: 1.0)
    x.insert(" more\nthree", at: 1.2)
    let xIDs = x.asks
    x.asks = []
    x.gate.answered(xIDs[0], field: 2, in: &x.composition)
    x.gate.answered(xIDs[1], field: 1, in: &x.composition)
    check(x.gate.openField == 1 && x.composition.fence == 4, "another field's yes before it stays closed: \(x.composition.fence)")

    // A yes kept from a document forgotten since never opens the new one's lines, where its edit happened to end.
    var g = ChatHarness()
    g.gate.asks = true
    g.insert("ab\ncd", at: 1.0)
    g.insert("e\nf", at: 1.1)
    let gOld = g.asks
    g.asks = []
    g.gate.answered(gOld[0], field: 1, in: &g.composition)
    g.forgetTyped()
    g.draft = ""
    g.insert("xy\nz", at: 2.0)
    g.insert("w\nv", at: 2.1)
    let gNew = g.asks
    g.asks = []
    g.gate.answered(gNew[0], field: nil, in: &g.composition)
    g.gate.answered(gNew[1], field: 1, in: &g.composition)
    check(g.composition.fence == 3 && g.gate.openField == 1, "an old document's yes opens nothing in the new: \(g.composition.fence)")

    // The wire's ⇧Return is the device's own.
    check(DictatedBreak.shiftReturn == KeyChord.press(0x28, with: .shift), "kind 56's ⇧Return is KeyChord.press(Return, shift)")
    let e = DictatedBreak(field: 3, backspaces: 2, text: "a\r\nb\nc")
    check(e.events == [.text("\u{8}"), .text("\u{8}"), .text("a")] + DictatedBreak.shiftReturn + [.text("b")]
          + DictatedBreak.shiftReturn + [.text("c")], "a guarded edit types its backspaces, then its text, breaks as ⇧Return")
    check(!DictatedBreak(ask: 1).isEdit && !DictatedBreak(field: 3).isEdit
          && !DictatedBreak(field: 3, backspaces: DictatedBreak.maxEdit + 1).isEdit
          && DictatedBreak(field: 3, backspaces: DictatedBreak.maxEdit).isEdit
          && DictatedBreak(ask: 1).events.isEmpty, "only a field with backspaces or text, within the limit, is an edit")
}

// 16. 3,000 seeded random chat and Terminal sessions with a Mac that answers kind 56 at random moments: what the
// Mac was typed matches what the device holds, nothing reaches into a line that was sent or ran, and in
// Terminal no correction is ever guarded.
var rng2 = RNG(state: 0x0554_2026_1215)
var askFailure: String?
asking: for session in 0..<3_000 {
    var h = ChatHarness()
    h.gate.asks = true
    h.terminal = rng2.int(3) == 0
    h.fieldIsChat = !h.terminal
    var now = 1.0
    for step in 0..<25 {
        switch rng2.int(10) {
        case 0...2:
            now += rng2.int(2) == 0 ? 0.015 : 0.120
            if rng2.int(2) == 0 { h.insert(rng2.pick(chunks), at: now) } else { h.insertDictated(rng2.pick(chunks + singleBreaks), at: now) }
        case 3:
            now += rng2.int(2) == 0 ? 0.015 : 0.120
            h.insert(rng2.pick(singleBreaks), at: now)
            if h.gate.hasPendingReturn && rng2.int(2) == 0 { now += 0.060; h.timerFired() }
        case 4, 5:
            if !h.gate.hasPendingReturn, !h.composition.isComposing {
                let ns = h.composition.document as NSString
                if ns.length > 0 {
                    let a = rng2.int(ns.length + 1), b = rng2.int(ns.length + 1)
                    let r = ns.rangeOfComposedCharacterSequences(for: NSRange(location: min(a, b), length: abs(a - b)))
                    if r.location + r.length <= ns.length {
                        now += 0.020
                        h.replace(r, with: rng2.pick(chunks), at: now)
                    }
                }
            }
        case 6:
            now += 0.020
            h.deleteBackward()
        case 7, 8:
            h.answer()
        default:
            now += 0.080
            h.forgetTyped()
            h.draft = ""
        }
        if h.strayBackspaces != 0 {
            askFailure = "session \(session) step \(step): an edit reached into a line that was sent or ran"
            break asking
        }
        if h.terminal && h.guardedTyped + h.dropped > 0 {
            askFailure = "session \(session) step \(step): a correction was guarded in Terminal"
            break asking
        }
        if !h.gate.hasPendingReturn && !h.composition.isComposing && !h.agrees {
            askFailure = "session \(session) step \(step): the Mac has \(h.transcript.debugDescription), the device \(normalizeBreaks(h.composition.sent).debugDescription)"
            break asking
        }
    }
}
check(askFailure == nil, "3,000 random sessions with a Mac that answers kind 56", detail: askFailure ?? "")

print("soft-newlines: \(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
