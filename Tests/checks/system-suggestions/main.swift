import Foundation

// SystemSuggestions (iOSClient/SystemSuggestions.swift): Autocorrect and Suggestions, iOS's own keyboard correcting a text that
// stands on the Mac. Compiled as one module with TextComposition and StreamProtocol (module.txt).
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias S = SystemSuggestions
typealias Turn = S.Turn

// MARK: - The switch and the words

check(S.key == "Sill.systemSuggestions" && !S.defaultOn, "its key, off unless turned on")
check(!S.on(stored: nil) && S.on(stored: true) && !S.on(stored: false) && S.on(stored: "1") && !S.on(stored: "0") && !S.on(stored: 3.5),
      "as stored, a launch argument's string too; anything else is the default")
check(S.Copy.title == "Autocorrect and Suggestions", "its title")
for device in ["iPhone", "iPad"] {
    check(S.Copy.footnote(mac: "Mac mini", device: device) == "Your \(device)’s keyboard suggests words and fixes typos when you type on Mac mini, just like in your other apps. You’ll see a word change on Mac mini right after you type it, and the keyboard gets a little taller. It stays off for passwords, search boxes, Terminal, and code, and with a keyboard connected.", "its footnote")
}
check(S.Copy.olderMac(mac: "Mac mini") == "Mac mini has an older Sill that can’t tell where you’re typing, so this is on for passwords, Terminal, and code too. Update Sill on Mac mini to fix that.", "an older Mac's line")

// MARK: - The place, and what the keyboard is asked for there

func focus(_ place: String?, secure: Bool = false) -> TextFocus { TextFocus(editable: true, secure: secure, place: place) }
check(S.Place.of(nil, says: false) == .unknown && S.Place.of(TextFocus(editable: false), says: false) == .unknown && S.Place.of(focus("code"), says: false) == .unknown,
      "a Mac that does not say it: unknown, whatever came")
check(S.Place.of(nil, says: true) == .none && S.Place.of(TextFocus(editable: false), says: true) == .none, "nothing said yet, or no text field: none")
check(S.Place.of(focus("text"), says: true) == .text && S.Place.of(focus("search"), says: true) == .search
      && S.Place.of(focus("code"), says: true) == .code && S.Place.of(focus("closed"), says: true) == .closed, "the four words")
check(S.Place.of(focus("poem"), says: true) == .closed && S.Place.of(focus(nil), says: true) == .closed, "a later word, or none yet: nothing is corrected there")
check(S.Place.of(focus("text", secure: true), says: true) == .secure && S.Place.of(focus(nil, secure: true), says: true) == .secure, "a password field, whatever else is said")

let full = S.Traits(corrects: true, capitals: true), password = S.Traits(secure: true)
for place in [S.Place.unknown, .none, .text, .search, .code, .closed, .secure] {
    check(S.traits(on: false, hardwareKeyboard: false, place: place) == .bare, "the switch off: Sill's own keyboard (\(place))")
    check(S.traits(on: true, hardwareKeyboard: true, place: place) == .bare, "a hardware keyboard: the same, its slim bar as ever (\(place))")
}
check(S.traits(on: true, hardwareKeyboard: false, place: .text) == full && S.traits(on: true, hardwareKeyboard: false, place: .unknown) == full, "writing, and an older Mac: corrections and capitals")
check(S.traits(on: true, hardwareKeyboard: false, place: .secure) == password, "a password field: iOS's password keyboard, nothing corrected")
for place in [S.Place.none, .search, .code, .closed] {
    check(S.traits(on: true, hardwareKeyboard: false, place: place) == .bare, "none of it in \(place)")
}
check(Set([S.Traits.bare.height, full.height, password.height]).count == 3 && S.Traits.bare.height == "" && full.height == "+bar", "three keyboards, three heights to remember; Sill's own under the names from before")

check(S.wait(from: full, to: .bare, place: .none) == 0.6, "the caret left a field: the keyboard keeps its height a moment")
for place in [S.Place.code, .search, .closed] { check(S.wait(from: full, to: .bare, place: place) == 0, "into \(place): at once") }
check(S.wait(from: full, to: password, place: .secure) == 0 && S.wait(from: .bare, to: full, place: .text) == 0 && S.wait(from: password, to: .bare, place: .none) == 0
      && S.wait(from: .bare, to: .bare, place: .none) == 0, "a password at once, writing at once, out of a password at once")

for language in ["en-US", "de-DE", "fr-FR", "es-MX", "ru-RU", "el-GR", "sr-Latn"] { check(S.gathers(full, language: language, dictating: false), "\(language) is typed as it is") }
for language in ["ko-KR", "ja-JP", "zh-Hans", "zh-Hant", "vi-VN", "haw-US", "th-TH", "emoji", "dictation"] { check(!S.gathers(full, language: language, dictating: false), "\(language) keeps its own way") }
check(!S.gathers(full, language: nil, dictating: false) && !S.gathers(full, language: "en-US", dictating: true) && !S.gathers(.bare, language: "en-US", dictating: false)
      && !S.gathers(password, language: "en-US", dictating: false), "no keyboard known, dictation, and a place without corrections: as ever")
var asked = 0
_ = S.gathers(.bare, language: { asked += 1; return "en" }(), dictating: { asked += 1; return false }())
check(asked == 0, "with the switch off iOS is asked nothing more")

check(S.asksPlaces(on: true, listTextFocus: 2) && S.asksPlaces(on: true, listTextFocus: 3) && !S.asksPlaces(on: true, listTextFocus: 1)
      && !S.asksPlaces(on: true, listTextFocus: nil) && !S.asksPlaces(on: false, listTextFocus: 2), "the kind of place asked of a Mac that says it, with the switch on")
check(S.macChecks(2) && S.macChecks(5) && !S.macChecks(1) && !S.macChecks(nil), "a checked correction only to a Mac that takes one")

// MARK: - One turn's edits as one

func sent(_ onMac: String, _ edits: [TextComposition.Output], checks: Bool = true, allowed: Bool = true) -> Turn.Sent? {
    var turn = Turn(onMac: onMac)
    edits.forEach { turn.take($0) }
    return turn.flush(checks: checks, allowed: allowed)
}
check(sent("", []) == nil && Turn().isEmpty, "nothing done, nothing sent")
check(sent("ab", [.text("c")]) == .text("c") && sent("", [.text("c"), .text("d")]) == .text("cd"), "typed: as text")
check(sent("abc", [.backspaces(1)]) == .backspaces(1) && sent("", [.backspaces(2)]) == .backspaces(2), "the person's own backspaces, past what was typed here too")
check(sent("ab", [.text("c"), .backspaces(1)]) == nil, "typed and taken back in one turn: nothing")
check(sent("I saw teh", [.backspaces(2), .text("he"), .text(" ")]) == .checked(after: " teh", backspaces: 2, text: "he ", otherwise: " "),
      "a word mended as the space is pressed: \(String(describing: sent("I saw teh", [.backspaces(2), .text("he"), .text(" ")])))")
check(sent("I saw teh", [.backspaces(1), .backspaces(1), .backspaces(1), .text("the"), .text(" ")]) == .checked(after: " teh", backspaces: 2, text: "he ", otherwise: " "),
      "the same, deleted letter by letter and typed anew: one correction, from the first letter that differs")
check(sent("I saw teh", [.backspaces(3), .text("the ")]) == .checked(after: " teh", backspaces: 2, text: "he ", otherwise: " "), "the same, the space with the word")
check(sent("teh", [.backspaces(2), .text("he"), .text("\n")]) == .checked(after: "teh", backspaces: 2, text: "he\n", otherwise: "\n"), "the first word typed, and Return: the Return goes whatever becomes of the word")
check(sent("I saw hel", [.text("lo ")]) == .text("lo "), "a suggestion that finishes the word is typing")
check(sent("helo", [.backspaces(1), .text("lo ")]) == .checked(after: "helo", backspaces: 1, text: "lo ", otherwise: " "), "a suggestion that changes it is a correction")
check(sent("I saw helloo", [.backspaces(6), .text("hello")]) == .checked(after: " helloo", backspaces: 1, text: "", otherwise: ""), "one letter too many")
check(sent("word ", [.backspaces(1), .text(". ")]) == .checked(after: "word ", backspaces: 1, text: ". ", otherwise: ""), "a full stop for two spaces: \(String(describing: sent("word ", [.backspaces(1), .text(". ")])))")
check(sent("say i", [.backspaces(1), .text("I"), .text(" ")]) == .checked(after: " i", backspaces: 1, text: "I ", otherwise: " "), "i to I")
check(sent("it’s teh", [.backspaces(4 + 4), .text("it’s the")]) == .checked(after: " teh", backspaces: 2, text: "he", otherwise: ""), "two words handed over, one changed")
check(sent("dont", [.backspaces(4), .text("don’t"), .text(",")]) == .checked(after: "dont", backspaces: 1, text: "’t,", otherwise: ","), "an apostrophe added, and a comma")
check(sent("I can’r", [.backspaces(1), .text("t")]) == .checked(after: " can’r", backspaces: 1, text: "t", otherwise: ""), "an apostrophe is part of its word")
check(sent("héllo wörld", [.backspaces(2), .text("dl")]) == .checked(after: " wörld", backspaces: 2, text: "dl", otherwise: ""), "characters, not units")
check(sent("a teh", [.backspaces(3), .text("the"), .text(" "), .text("x")]) == .checked(after: " teh", backspaces: 2, text: "he x", otherwise: " x"), "what is typed after it goes either way")
check(sent("a teh", [.backspaces(3), .text("the"), .text(" x"), .backspaces(1)]) == .checked(after: " teh", backspaces: 2, text: "he ", otherwise: " "), "and is taken back first")
check(sent("ab teh", [.backspaces(2), .text("he "), .text("")], allowed: false) == .refused(otherwise: " "), "a place that takes none now: what was pressed alone")
check(sent("ab teh", [.backspaces(1)], allowed: false) == .backspaces(1) && sent("ab", [.text("c")], allowed: false) == .text("c"), "typing goes there as ever")
check(sent("I saw teh", [.backspaces(2), .text("he"), .text(" ")], checks: false) == .rewrite(backspaces: 2, text: "he "), "a Mac that cannot look: one plain rewrite, as short")
check(sent("ab", [.backspaces(4), .text("x")]) == .rewrite(backspaces: 4, text: "x") && sent("ab", [.backspaces(4), .text("x")], allowed: false) == .rewrite(backspaces: 4, text: "x"),
      "past what was typed here: the person's own")
let long = String(repeating: "a", count: 400)
if case .checked(let after, _, _, _)? = sent(long, [.backspaces(1), .text("b")]) { check(after.count <= DictatedBreak.maxAfter && after.count > 100, "a word without an end: compared as far as the wire carries (\(after.count))") }
else { check(false, "a long word's correction goes") }
check(sent("teh " + long, [.backspaces(400), .text("b")]) == .refused(otherwise: ""), "more taken back than the wire compares: not sent")

// Every checked correction the wire takes, and what it leaves on the Mac.
var generator = SystemRandomNumberGenerator()
func applied(_ events: [InputEvent], to text: String) -> String {
    var out = text
    for case .text(let t) in events { for c in t { if c == "\u{8}" { if !out.isEmpty { out.removeLast() } } else { out.append(c) } } }
    return out
}
let letters = Array("ab ’.\n")
var corrections = 0
for _ in 0..<30_000 {
    let known = String((0..<Int.random(in: 0...9, using: &generator)).map { _ in letters.randomElement(using: &generator)! })
    let gone = Int.random(in: 0...known.count, using: &generator)
    let first = String((0..<Int.random(in: 0...5, using: &generator)).map { _ in letters.randomElement(using: &generator)! })
    let then = String((0..<Int.random(in: 0...2, using: &generator)).map { _ in letters.randomElement(using: &generator)! })
    let want = String(known.dropLast(gone)) + first + then
    var turn = Turn(onMac: known)
    if gone > 0 { turn.take(.backspaces(gone)) }
    if !first.isEmpty { turn.take(.text(first)) }
    if !then.isEmpty { turn.take(.text(then)) }
    var mac = known
    switch turn.flush(checks: true, allowed: true) {
    case nil: break
    case .text(let t): mac = applied([.text(t)], to: mac)
    case .backspaces(let n): mac = String(mac.dropLast(n))
    case .rewrite: check(false, "never unchecked to a Mac that checks: \(known.debugDescription) - \(gone) + \(first.debugDescription)")
    case .refused: check(false, "never refused where it is allowed")
    case .checked(let after, let backspaces, let text, let otherwise):
        corrections += 1
        let wire = DictatedBreak(backspaces: backspaces, text: text, after: after, otherwise: otherwise)
        check(wire.isChecked && known.hasSuffix(after), "a correction the Mac takes, for what was typed here: \(after.debugDescription) of \(known.debugDescription)")
        check(applied(wire.checkedEvents(matches: false), to: "x") == "x" + otherwise, "dropped: what was pressed alone, nothing deleted")
        mac = applied(wire.checkedEvents(matches: true), to: mac)
    }
    check(mac == want && turn.onMac == want, "the Mac has what iOS has: \(mac.debugDescription), wanted \(want.debugDescription)")
}
check(corrections > 5_000, "among them \(corrections) corrections")

// Turn after turn, and an edit that went another way.
var turns = Turn(onMac: "")
for c in "I saw teh" { turns.take(.text(String(c))); check(turns.flush(checks: true, allowed: true) == .text(String(c)), "a key a turn: \(c)") }
turns.take(.backspaces(3)); turns.take(.text("the")); turns.take(.text(" "))
check(turns.flush(checks: true, allowed: true) == .checked(after: " teh", backspaces: 2, text: "he ", otherwise: " ") && turns.onMac == "I saw the ", "then the space")
check(turns.isEmpty && turns.flush(checks: true, allowed: true) == nil, "and nothing twice")
turns.went(backspaces: 1, text: "\nab")
check(turns.onMac == "I saw the\nab", "an edit that went another way is followed")
turns.went(backspaces: 100, text: "z")
check(turns.onMac == "z", "past its start too")
check(Turn(onMac: String(repeating: "x", count: 3_000)).onMac.count == Turn.keep, "no more kept than that")

// MARK: - The input view's own document, through TextComposition

/// iOS, the input view and a Mac: iOS types, then mends the word at the space, as `replace` or letter by letter.
func session(_ word: String, _ better: String, press: String, byLetters: Bool, macChanges: (String) -> String = { $0 }) -> (mac: String, dropped: Bool) {
    var composition = TextComposition(), turn = Turn(), mac = "Dear Ann, "
    var dropped = false
    func go() {
        switch turn.flush(checks: true, allowed: true) {
        case nil: break
        case .text(let t): mac = applied([.text(t)], to: mac)
        case .backspaces(let n): mac = String(mac.dropLast(n))
        case .rewrite(let n, let t): mac = String(mac.dropLast(n)) + t
        case .refused(let t): mac += t
        case .checked(let after, let n, let text, let otherwise):
            let edit = DictatedBreak(backspaces: n, text: text, after: after, otherwise: otherwise)
            dropped = !mac.hasSuffix(after)
            mac = applied(edit.checkedEvents(matches: !dropped), to: mac)
        }
    }
    for c in "saw " + word { composition.insert(String(c)).forEach { turn.take($0) }; go() }
    mac = macChanges(mac)
    if byLetters {
        for _ in word { composition.deleteBackward().forEach { turn.take($0) } }
        composition.insert(better).forEach { turn.take($0) }
    } else {
        composition.replace(NSRange(location: 4, length: word.utf16.count), with: better).forEach { turn.take($0) }
    }
    composition.insert(press).forEach { turn.take($0) }
    go()
    return (mac, dropped)
}
for byLetters in [false, true] {
    check(session("teh", "the", press: " ", byLetters: byLetters) == ("Dear Ann, saw the ", false), "mended (\(byLetters))")
    check(session("teh", "the", press: " ", byLetters: byLetters, macChanges: { String($0.dropLast(3)) + "the" }) == ("Dear Ann, saw the ", true), "the Mac's app mended it first: ours is dropped, the space stays (\(byLetters))")
    check(session("teh", "ten", press: " ", byLetters: byLetters, macChanges: { _ in "" }) == (" ", true), "the caret is elsewhere: nothing deleted there (\(byLetters))")
}

// MARK: - A text that goes on (SentenceLead)

check(SentenceLead.wanted(full, empty: false) && !SentenceLead.wanted(full, empty: true) && !SentenceLead.wanted(.bare, empty: false) && !SentenceLead.wanted(password, empty: false),
      "a text goes on from another but in an empty field; without capitals there is nothing to hide")
let off = SentenceLead(), lead = SentenceLead(on: true)
check(off.shown.isEmpty && off.length == 0 && lead.shown == ", " && lead.length == 2, "two characters, or none")
check(!".!?\n".contains(SentenceLead.text.first!) && SentenceLead.text.hasSuffix(" ") && !SentenceLead.text.contains { $0.isLetter }, "no sentence's end, no word, and a word may begin after it")
for (a, b) in [(0, 0), (0, 3), (2, 1)] {
    let range = NSRange(location: a, length: b)
    check(off.toSystem(range) == range && off.fromSystem(range) == range, "off, every offset is itself")
    check(lead.toSystem(range) == NSRange(location: a + 2, length: b) && lead.fromSystem(lead.toSystem(range)) == range, "on, there and back")
}
check(lead.fromSystem(NSRange(location: 0, length: 2)) == NSRange(location: 0, length: 0) && lead.fromSystem(NSRange(location: 1, length: 4)) == NSRange(location: 0, length: 3)
      && lead.fromSystem(NSRange(location: 0, length: 0)) == NSRange(location: 0, length: 0), "a range that starts before what was typed: its part of it")
check(lead.isBackspace(NSRange(location: 1, length: 1), with: "") && lead.isBackspace(NSRange(location: 0, length: 2), with: ""), "a deletion before what was typed is a backspace")
check(!lead.isBackspace(NSRange(location: 1, length: 2), with: "") && !lead.isBackspace(NSRange(location: 1, length: 1), with: "x") && !lead.isBackspace(NSRange(location: 2, length: 0), with: "")
      && !off.isBackspace(NSRange(location: 0, length: 0), with: "") && !off.isBackspace(NSRange(location: 0, length: 1), with: ""), "nothing else is")
check(lead.own(", hello", for: NSRange(location: 0, length: 5)) == "hello" && lead.own(" hello", for: NSRange(location: 1, length: 5)) == "hello"
      && lead.own("hello", for: NSRange(location: 0, length: 5)) == "hello" && lead.own(", hello", for: NSRange(location: 2, length: 5)) == ", hello"
      && off.own(", hello", for: NSRange(location: 0, length: 5)) == ", hello", "a replacement without those characters again")

// MARK: - The wiring, as text

let app = FileManager.default.currentDirectoryPath + "/iOSClient/"
func text(_ file: String) -> String { (try? String(contentsOfFile: app + file, encoding: .utf8)) ?? "" }
let view = text("InputOverlay.swift"), glue = text("SystemSuggestionsLink.swift"), client = text("StreamClient.swift")
let link = text("TextFieldKeyboardLink.swift"), panel = text("HostSettingsPanel.swift")
check(view.components(separatedBy: "        applyInputViews(automatic: automatic)\n        applyKeyTraits()\n").count == 3, "a keyboard is asked for right before it comes up, as the first responder's or in the place of the one with nothing drawn")
check(view.contains("        sendTurn()\n        defer {\n            if keyTraits != .bare { sendTurn(); turn = SystemSuggestions.Turn(); leadChanged() }"),
      "what this turn typed goes before the caret moves, and nothing typed before is corrected after")
check(view.contains("if gathers, gather(action, &capitals) { continue }\n            sendTurn()"), "anything that is no typing waits for the turn's")
check(view.contains("DuoPosture.keyboardReloadWait(now: Self.now(), animationEnds: animationEnds), view.isMidInput ? Self.midInputWait : 0"),
      "the keyboard on screen changes outside its own animation, and never while something is composed or dictated")
check(view.contains("if keyTraits.secure, !actions.isEmpty {"), "nothing typed in a password field is kept")
check(view.contains("@objc var spellCheckingType: UITextSpellCheckingType = .no") && view.contains("@objc var inlinePredictionType: UITextInlinePredictionType = .no")
      && view.contains("@objc var smartQuotesType: UITextSmartQuotesType = .no") && view.contains("@objc var smartDashesType: UITextSmartDashesType = .no")
      && view.contains("@objc var autocorrectionType: UITextAutocorrectionType = .no") && view.contains("@objc var autocapitalizationType: UITextAutocapitalizationType = .none"),
      "Sill's own keyboard is asked for as ever")
check(glue.contains("hardwareKeyboard: proxy.policy.attached"), "a hardware keyboard is the proxy's word")
let took = link.range(of: "proxy.suggestions.took(said)"), raise = link.range(of: "act(rule.heard(")
check(took != nil && raise != nil && took!.lowerBound < raise!.lowerBound, "the place is taken in before a keyboard comes up for it")
check(link.contains("let focus = StreamClient.textFieldKeyboardOn ? said : said.state"), "with Keyboard for Text Fields off a tap brings up and moves nothing")
check(client.contains("textFocusPlaces = false\n        textFocusStopped = false\n        updateTextFocusAsk()"), "a new connection is asked anew")
check(panel.contains("client.updateTextFocusAsk()\n                client.onTextField?(.suggestionsSwitched)"), "the switch asks the Mac, and the keyboard follows")

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
