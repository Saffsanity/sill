import Foundation

var checks = 0
var failures = 0
func check(_ ok: Bool, _ name: String) {
    checks += 1
    if !ok { failures += 1 }
    print("\(ok ? "ok" : "FAIL"): \(name)")
}
let none = TextFocus(editable: false)
let text = TextFocus(editable: true)
let secure = TextFocus(editable: true, secure: true)
func focus(_ role: String?, _ subrole: String? = nil, settable: Bool = false,
           editable: Bool? = nil, belongs: Bool = true) -> TextFocus {
    TextFocusPolicy.focused(role: role, subrole: subrole, valueSettable: settable,
                            axEditable: editable, belongsToSource: belongs)
}
for role in ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"] {
    check(focus(role, settable: true) == text, "\(role) with a settable value is editable without optional AXEditable")
    check(focus(role, editable: true) == text, "\(role) saying AXEditable is editable though its value is not settable")
    check(focus(role) == none, "\(role) whose value cannot be set is read-only")
    check(focus(role, settable: true, editable: false) == none, "\(role) saying AXEditable false is read-only")
    check(focus(role, settable: true, belongs: false) == none, "\(role) in another app is none")
}
check(focus("AXGroup", "AXSearchField", settable: true) == text, "search subrole is editable")
check(focus(nil, "AXSecureTextField", settable: true) == secure, "secure subrole forces editable")
check(focus("AXTextField", "AXSecureTextField", settable: true) == secure, "secure text field")
check(focus("AXTextField", "AXSecureTextField") == none, "a read-only secure field is neither editable nor secure")
check(focus(nil, "AXSecureTextField", settable: true, belongs: false) == none, "other-app secure field is neither editable nor secure")
// An editable page (a message being written: an editable body, design mode) is a web area whose value can be set.
check(focus("AXWebArea", settable: true) == text, "an editable page is editable")
check(focus("AXWebArea") == none, "a page is not")
check(focus("AXWebArea", settable: true, editable: false) == none, "nor one that says it is not")
for role in ["AXButton", "AXGroup", "AXStaticText", "AXSlider", "AXIncrementor", "future-role"] {
    check(focus(role) == none, "\(role) alone is none")
    check(focus(role, settable: true) == none, "\(role) settable without AXEditable is none")
    check(focus(role, settable: true, editable: false) == none, "\(role) settable but not editable")
    check(focus(role, editable: true) == none, "\(role) editable but not settable")
    check(focus(role, settable: true, editable: true) == text, "\(role) settable and editable")
    check(focus(role, settable: true, editable: true, belongs: false) == none, "generic field in another app is none")
}
check(focus(nil) == none, "missing focus metadata")
for generation: Int? in [nil, -1, 0, 1, 2, Int.max] {
    check(TextFocusPolicy.takesTextFocus(Hello(textFocus: generation)) == ((generation ?? 0) >= 1),
          "opt-in \(generation.map(String.init) ?? "nil")")
}
var d = TextFocusDebouncer()
check(d.remaining(at: 0) == nil, "no pending observation")
check(d.sample(none, at: 0) == nil, "baseline waits")
check(d.sample(none, at: 0.119) == nil, "119 ms is too early")
check(d.sample(none, at: 0.120) == none, "120 ms sends baseline")
check(d.sample(none, at: 10) == nil && d.remaining(at: 10) == nil, "unchanged baseline never repeats")
check(d.sample(text, at: 11) == nil, "new text waits")
check(d.sample(secure, at: 11.1) == nil, "secure change restarts stability")
check(d.sample(secure, at: 11.21) == nil, "old deadline does not send new candidate")
check(d.sample(secure, at: 11.221) == secure, "secure candidate settles")
check(d.sample(secure, at: 12) == nil, "duplicate secure is silent")
check(d.sample(text, at: 13) == nil, "secure-only change waits")
check(d.sample(text, at: 13.121) == text, "secure-only change sends")
check(d.sample(none, at: 14) == nil, "focus loss waits")
check(d.sample(text, at: 14.05) == nil, "transient focus loss cancelled")
check(d.sample(text, at: 15) == nil && d.remaining(at: 15) == nil, "return to last state is silent")
check(d.sample(none, at: 16) == nil, "second loss waits")
check(d.sample(none, at: 16.121) == none, "stable focus loss sends none")
d = TextFocusDebouncer()
check(d.sample(none, at: 20) == nil && d.sample(none, at: 20.121) == none, "new lifetime resends baseline after withholding")
check(d.settle(text) && d.lastSent == text && d.remaining(at: 21) == nil, "a click settles the state at once, and that is news")
check(!d.settle(text), "the same again is none")
check(d.sample(none, at: 22) == nil && d.sample(none, at: 22.121) == none, "the cursor leaving after it settles as ever")

// MARK: - What Accessibility says of real fields

// Read on macOS 27.3 from AppKit's own fields and a WKWebView's (docs/steps/2026-12-21-text-focus.md): role, subrole, whether
// the value can be set, and whether typing goes into it.
let read: [(String, String?, String?, Bool, TextFocus)] = [
    ("NSTextField", "AXTextField", nil, true, text), ("NSSecureTextField", "AXTextField", "AXSecureTextField", true, secure),
    ("NSSearchField", "AXTextField", "AXSearchField", true, text), ("NSComboBox", "AXComboBox", nil, true, text),
    ("NSTokenField", "AXTextField", nil, true, text), ("NSTextView", "AXTextArea", nil, true, text),
    ("NSTextField that can only be selected", "AXStaticText", nil, false, none), ("NSTextView, read-only", "AXTextArea", nil, false, none),
    ("NSComboBox, not editable", "AXComboBox", nil, false, none), ("NSPopUpButton", "AXPopUpButton", nil, false, none),
    ("NSButton", "AXButton", nil, false, none), ("a scroll bar", "AXScrollBar", nil, true, none),
    ("input", "AXTextField", nil, true, text), ("input type=search", "AXTextField", "AXSearchField", true, text),
    ("input type=password", "AXTextField", "AXSecureTextField", true, secure), ("input type=number", "AXTextField", nil, true, text),
    ("input readonly", "AXTextField", nil, false, none), ("textarea", "AXTextArea", nil, true, text),
    ("textarea readonly", "AXTextArea", nil, false, none), ("contenteditable", "AXTextArea", nil, true, text),
    ("a paragraph in it", "AXGroup", nil, true, none), ("role=combobox", "AXComboBox", nil, true, text),
    ("input type=range", "AXSlider", nil, true, none), ("input type=checkbox", "AXCheckBox", nil, false, none),
    ("select", "AXPopUpButton", nil, false, none), ("a page", "AXWebArea", nil, false, none),
    ("a page in design mode", "AXWebArea", nil, true, text),
]
for (name, role, subrole, settable, want) in read {
    let look = TextFocusLook(focus: .element(.init(role: role, subrole: subrole, valueSettable: settable)))
    check(TextFocusPolicy.state(look, assumed: false) == want, "\(name): \(want.editable ? want.secure ? "a password field" : "a text field" : "no text field")")
}

// MARK: - The state of a look

func element(_ role: String?, settable: Bool = true, subrole: String? = nil, frame: CGRect? = nil) -> TextFocusLook.Focus {
    .element(.init(role: role, subrole: subrole, valueSettable: settable, frame: frame))
}
check(TextFocusPolicy.state(TextFocusLook(focus: .noAnswer), assumed: true) == nil, "an app that does not answer changes nothing")
check(TextFocusPolicy.state(TextFocusLook(), assumed: false) == none, "an app that names no element: no field")
check(TextFocusPolicy.state(TextFocusLook(), assumed: true) == text, "but where the last click was on its text")
check(TextFocusPolicy.state(TextFocusLook(secureInput: true), assumed: true) == secure, "a password there, by what the Mac keeps from every other app")
check(TextFocusPolicy.state(TextFocusLook(secureInput: true), assumed: false) == none, "secure input alone (a terminal's own setting) is no field")
check(TextFocusPolicy.state(TextFocusLook(terminal: true), assumed: false) == text, "a terminal that says nothing takes typing")
check(TextFocusPolicy.state(TextFocusLook(focus: element("AXTextArea", settable: false), terminal: true), assumed: false) == text,
      "Terminal's text, which says its value cannot be set")
check(TextFocusPolicy.state(TextFocusLook(focus: element("AXTextArea", settable: false), terminal: true, secureInput: true), assumed: false) == secure,
      "a password there, while the terminal keeps what is typed from every other app")
check(TextFocusPolicy.state(TextFocusLook(focus: element("AXButton", settable: false), terminal: true), assumed: false) == none, "not a button of a terminal's")
check(TextFocusPolicy.state(TextFocusLook(focus: element("AXTextField"), terminal: true), assumed: false) == text, "its search field as anyone's")
check(TextFocusPolicy.terminals.contains("com.apple.Terminal") && TextFocusPolicy.terminals.contains("com.googlecode.iterm2")
      && !TextFocusPolicy.terminals.contains("com.apple.TextEdit"), "Terminal and iTerm2 are terminals, TextEdit is not")

// MARK: - What lies under a click

typealias Under = TextFocusLook.Under
check(TextFocusPolicy.under(role: "AXStaticText", isField: true) == .field && TextFocusPolicy.under(role: nil, isField: true) == .field, "the field's own text")
check(TextFocusPolicy.under(role: "AXLink", isField: true) == .field, "a link in a text being written is part of it")
check(TextFocusPolicy.under(role: "AXLink", isField: false) == .control, "any other link is a control")
for role in ["AXButton", "AXMenuButton", "AXPopUpButton", "AXCheckBox", "AXRadioButton", "AXSlider", "AXIncrementorArrow", "AXScrollBar", "AXMenuItem"] {
    check(TextFocusPolicy.under(role: role, isField: true) == .control && TextFocusPolicy.under(role: role, isField: false) == .control,
          "\(role) is a control, inside a field too (its ×, its arrow)")
}
check(TextFocusPolicy.under(role: "AXGroup", isField: false) == .other && TextFocusPolicy.under(role: nil, isField: false) == .unknown, "anything else, and no answer")

// MARK: - A click judged

typealias Tap = TextFocusPolicy.Tap
let box = CGRect(x: 100, y: 200, width: 300, height: 24), page = CGRect(x: 100, y: 200, width: 600, height: 500)
let inBox = CGPoint(x: 150, y: 210), away = CGPoint(x: 900, y: 40)
func judge(_ focus: TextFocusLook.Focus, _ under: Under = .unknown, cursor: Bool = false, at click: CGPoint = inBox, terminal: Bool = false,
           secureInput: Bool = false, last: Bool = false) -> Tap {
    TextFocusPolicy.tap(TextFocusLook(focus: focus, terminal: terminal, secureInput: secureInput, under: under, textCursor: cursor), at: click, last: last)
}
for last in [false, true] {
    let later: Tap = last ? .no : .wait
    check(judge(element("AXTextField", frame: box), .field, last: last) == .inField(text), "in the field, as the app says (last look \(last))")
    check(judge(element("AXTextField", subrole: "AXSecureTextField", frame: box), .field, last: last) == .inField(secure), "a password field")
    check(judge(element("AXTextField", frame: box), .control, last: last) == later, "on a button in or over it: not in the field")
    check(judge(element("AXTextField", settable: false, frame: box), .field, cursor: true, last: last) == later, "a read-only field")
    check(judge(element("AXWebArea", settable: false, frame: page), .other, cursor: true, last: last) == later, "text on a page that takes none")
    check(judge(element("AXTextField", frame: box), last: last) == .inField(text), "nothing said of what is under it: in the field's frame")
    check(judge(element("AXTextField", frame: box), at: CGPoint(x: 92, y: 230), last: last) == .inField(text), "a finger's width outside it")
    check(judge(element("AXTextField", frame: box), at: CGPoint(x: 80, y: 210), last: last) == later, "further out: not")
    check(judge(element("AXTextField", frame: box), .other, at: away, last: last) == later, "elsewhere, while the cursor stays in a field (a toolbar, a list)")
    check(judge(element("AXTextField", frame: box), .other, cursor: true, at: away, last: last) == later, "on other text, while the cursor stays in a field (a message read)")
    check(judge(element("AXTextArea", frame: page), .other, last: last) == later, "in a large text's frame without the text cursor: what lies over it")
    check(judge(element("AXTextArea", frame: page), .other, cursor: true, last: last) == .inField(text), "with it: in the text")
    check(judge(element("AXWebArea", frame: page), .other, last: last) == later && judge(element("AXWebArea", frame: page), .other, cursor: true, last: last) == .inField(text),
          "an editable page likewise")
    for frame: CGRect? in [nil, .zero, CGRect(x: 5000, y: 0, width: 1, height: 16), CGRect(x: 0, y: 0, width: 600, height: 1)] {
        check(judge(element("AXTextArea", frame: frame), .other, cursor: true, last: last) == .inField(text), "a hidden text area (a code editor's): by the text cursor")
        check(judge(element("AXTextArea", frame: frame), .other, last: last) == later, "and not without it")
    }
    check(judge(.noAnswer, cursor: true, last: last) == later, "an app that does not answer")
    check(judge(.unnamed, last: last) == later, "an app that says nothing, no text cursor")
    check(judge(.unnamed, cursor: true, last: last) == (last ? .inField(text) : .wait), "an app that says nothing: by the text cursor, at the last look alone")
    check(judge(.unnamed, cursor: true, secureInput: true, last: last) == (last ? .inField(secure) : .wait), "a password there")
    check(judge(.unnamed, cursor: true, terminal: true, last: last) == .inField(text), "a terminal that says nothing, at once")
    check(judge(.unnamed, terminal: true, last: last) == later, "not on its title bar")
    check(judge(element("AXTextArea", settable: false, frame: page), .other, cursor: true, terminal: true, last: last) == .inField(text), "in Terminal's text")
}
check(TextFocusPolicy.looks == TextFocusPolicy.looks.sorted() && TextFocusPolicy.looks[0] >= 0.05 && TextFocusPolicy.looks.count >= 5
      && (1.2...2.5).contains(TextFocusPolicy.looks.last!), "the looks after a click: never at once, several, over within a couple of seconds")
check(TextFocusPolicy.missed(TextFocusLook(focus: element("AXTextArea", settable: false), textCursor: true)) == "AXTextArea", "for the log: a text that says it takes none, by its role")
check(TextFocusPolicy.missed(TextFocusLook(focus: element("AXLayoutArea"), textCursor: true)) == "AXLayoutArea"
      && TextFocusPolicy.missed(TextFocusLook(focus: element(nil, settable: false), textCursor: true)) == "no role", "and a text that is none Sill knows, by its own")
for look in [TextFocusLook(focus: element("AXTextArea", settable: false)), TextFocusLook(focus: element("AXTextArea"), textCursor: true), TextFocusLook(textCursor: true),
             TextFocusLook(focus: element("AXTextArea", settable: false), terminal: true, textCursor: true)] {
    check(TextFocusPolicy.missed(look) == nil, "and nothing of a click on no text, in a field, in an app that says nothing, in Terminal")
}

// MARK: - Clicks

var clicks = TextFocusClicks<String>()
func press(_ action: PointerAction, _ x: CGFloat, _ y: CGFloat = 100, by device: String = "a") -> CGPoint? {
    clicks.took(.pointer(action, x: 0, y: 0), at: CGPoint(x: x, y: y), by: device)
}
check(press(.leftDown, 100) == nil && press(.leftUp, 100) == CGPoint(x: 100, y: 100), "down and up: a click, where it went down")
check(press(.leftUp, 100) == nil, "an up alone is none")
check(press(.leftDown, 100) == nil && press(.move, 104) == nil && press(.leftUp, 110) == CGPoint(x: 100, y: 100), "a hand that is not still")
check(press(.leftDown, 100) == nil && press(.leftUp, 140) == nil, "a drag is none")
check(press(.rightDown, 100) == nil && press(.rightUp, 100) == nil, "the right button is none")
check(press(.leftDown, 100) == nil && press(.leftDown, 200, by: "b") == nil && press(.leftUp, 100) == CGPoint(x: 100, y: 100)
      && press(.leftUp, 200, by: "b") == CGPoint(x: 200, y: 100), "each device's own")
check(press(.leftDown, 100) == nil, "down"); clicks.left("a")
check(press(.leftUp, 100) == nil, "a device that left finishes none")
check(clicks.took(.text("a"), at: .zero, by: "a") == nil && clicks.took(.scroll(x: 0, y: 0, dx: 0, dy: 1), at: .zero, by: "a") == nil, "typing and scrolling are none")

// MARK: - The tracker, against made-up apps

typealias Tracker = TextFocusTracker<String>
/// A Mac with one app in front: looks are made when the tracker asks for one and every half second, as the watcher does.
struct Mac {
    var app: Int32 = 7
    var tracker = Tracker()
    var now = 0.0
    var sent: [Tracker.Send] = []
    /// What a look finds, by the time and the click it is for.
    var look: (Double, CGPoint?) -> TextFocusLook
    init(_ look: @escaping (Double, CGPoint?) -> TextFocusLook) { self.look = look }
    mutating func run(_ seconds: Double) {
        let end = now + seconds
        while true {
            let due = min(tracker.next(at: now).map { now + $0 } ?? .infinity, (now / 0.5 + 1e-9).rounded(.down) * 0.5 + 0.5)
            guard due <= end + 1e-9 else { break }
            now = max(due, now + 1e-6)
            let click = tracker.judging
            sent += tracker.took(look(now, click), app: app, of: click, at: now)
        }
        now = end
    }
    mutating func click(_ place: CGPoint, by device: String = "duo") { tracker.clicked(at: place, by: device, at: now) }
    mutating func take() -> [Tracker.Send] { defer { sent = [] }; return sent }
}
let idle = TextFocusLook(focus: element("AXWebArea", settable: false, frame: page), under: .other)
let inField = TextFocusLook(focus: element("AXTextField", frame: box), under: .field, textCursor: true)

do {
    var mac = Mac { _, _ in idle }
    mac.run(2)
    check(mac.take() == [.state(none)], "nothing in a field: said once, to every device")
    mac.look = { _, _ in inField }
    mac.run(2)
    check(mac.take() == [.state(text)] && mac.tracker.current == text, "an app moves the cursor to a field by itself: the state, and no tap")
    mac.click(inBox); mac.run(3)
    check(mac.take() == [.tap(text, "duo")], "a click in the field that has the cursor already: a tap for the device that made it, no new state")
    mac.click(inBox); mac.click(inBox, by: "pad"); mac.run(3)
    check(mac.take() == [.tap(text, "pad")], "of two at once the newest is judged")
    mac.click(away); mac.look = { _, _ in TextFocusLook(focus: element("AXTextField", frame: box), under: .other) }; mac.run(3)
    check(mac.take() == [], "a click elsewhere that leaves the cursor where it is: nothing")
    mac.look = { _, _ in idle }; mac.run(1)
    check(mac.take() == [.state(none)], "the cursor leaves: the state")
}
do {
    // What the app says lies under the click is its own word: a field that gives no frame, or one drawn elsewhere (a page
    // scrolled meanwhile), counts all the same, text cursor or not.
    for frame in [nil, page.offsetBy(dx: 4000, dy: 0), box.offsetBy(dx: 0, dy: 300)] as [CGRect?] {
        let look = TextFocusLook(focus: element("AXTextArea", frame: frame), under: .field)
        check(TextFocusPolicy.tap(look, at: inBox, last: false) == .inField(text), "under the click is the field, says the app: in it, its frame \(frame.map { "\($0)" } ?? "not given")")
    }
}
do {
    // A click moves the cursor 0.3 s later.
    var mac = Mac { _, _ in idle }
    mac.run(1); _ = mac.take()
    let began = mac.now
    mac.look = { t, _ in t - began < 0.3 ? idle : inField }
    mac.click(inBox); mac.run(0.25)
    check(mac.take() == [], "a slow app: not yet")
    mac.run(0.3)
    check(mac.take() == [.tap(text, "duo"), .state(text)], "then the tap at once, and the state for every device, without the wait")
    mac.run(2)
    check(mac.take() == [], "and neither again")
}
do {
    var mac = Mac { _, _ in idle }
    mac.run(1); _ = mac.take()
    mac.click(inBox); mac.run(1.9)
    check(mac.take() == [] && mac.tracker.judging == nil, "a click that puts no cursor anywhere is over after the last look")
    mac.look = { _, _ in inField }; mac.run(1)
    check(mac.take() == [.state(text)], "a field the app moves to later is the app's doing: no tap")
}
do {
    // The look that was out when the click came, and one before the app had it.
    var mac = Mac { _, _ in inField }
    mac.run(1); _ = mac.take()
    mac.click(inBox)
    check(mac.tracker.took(inField, app: 7, of: nil, at: mac.now + 0.2) == [], "a look begun before the click does not judge it")
    check(mac.tracker.took(inField, app: 7, of: inBox, at: mac.now + 0.01) == [], "nor one the app cannot have had the click for")
    check(mac.tracker.took(inField, app: 7, of: inBox, at: mac.now + 0.08) == [.tap(text, "duo")], "the first that is due does")
}
do {
    var mac = Mac { _, _ in idle }
    mac.run(1); _ = mac.take()
    mac.click(inBox); mac.tracker.left("duo"); mac.look = { _, _ in inField }; mac.run(1)
    check(mac.take() == [.state(text)], "a device that left is told no tap")
}
do {
    // An app that says nothing of its contents, whose text cursor shows over its text.
    let silentText = TextFocusLook(textCursor: true), silent = TextFocusLook()
    var mac = Mac { _, click in click == inBox ? silentText : silent }
    mac.run(1); _ = mac.take()
    mac.click(inBox); mac.run(1.6)
    check(mac.take() == [], "an app that says nothing has its time to say more")
    mac.run(0.2)
    check(mac.take() == [.tap(text, "duo"), .state(text)], "then its text cursor decides")
    mac.run(5)
    check(mac.take() == [], "and the cursor is taken to stay there")
    mac.click(inBox); mac.run(0.1)
    check(mac.take() == [.tap(text, "duo")], "the next tap on its text is known at once")
    mac.click(away); mac.run(0.5)
    check(mac.take() == [.state(none)], "a click elsewhere in it takes the cursor away")
    mac.click(inBox); mac.run(2); _ = mac.take()
    mac.app = 8; mac.run(1)
    check(mac.take() == [.state(none)], "and so does another app in front")
}
do {
    // An app that hangs while the cursor is in its field.
    var mac = Mac { _, _ in inField }
    mac.run(1); _ = mac.take()
    mac.look = { _, _ in TextFocusLook(focus: .noAnswer) }; mac.run(10)
    check(mac.take() == [] && mac.tracker.current == text, "an app that hangs changes nothing")
}
do {
    var mac = Mac { _, _ in inField }
    mac.run(1); _ = mac.take()
    mac.click(inBox); mac.tracker.reset()
    check(mac.tracker.judging == nil && mac.tracker.current == none && mac.tracker.next(at: mac.now) == nil, "another source: everything forgotten, the click too")
    mac.run(1)
    check(mac.take() == [.state(text)], "and what is so there said afresh, though it is the same")
}
do {
    // A text that says it takes none.
    var mac = Mac { _, _ in TextFocusLook(focus: element("AXTextArea", settable: false, frame: page), under: .field, textCursor: true) }
    mac.run(1); _ = mac.take()
    var missed: [String] = []
    mac.click(inBox)
    for _ in 0..<20 { mac.run(0.1); if let m = mac.tracker.missed { missed.append(m) } }
    check(mac.take() == [] && Set(missed) == ["AXTextArea"], "a tap on text that says it takes none: no tap, its role for the log")
    mac.run(1)
    check(mac.tracker.missed == nil, "once")
}

// MARK: - The test host's made-up app

let picture = CGRect(x: 0, y: 0, width: 1000, height: 500)
let script = "field 0.1,0.1,0.4,0.05;password 0.1,0.3,0.4,0.05;area 0.1,0.5,0.8,0.4;readonly 0.6,0.1,0.3,0.05;silent 0.6,0.3,0.3,0.05;@6 1;@8 0"
let app = TextFocusTestApp(script, picture: picture)
check(app?.fields.count == 5 && app?.moves == [.init(at: 6, to: 1), .init(at: 8, to: 0)], "the made-up fields and the app's own moves")
for bad in ["", "field", "field 1,2,3", "button 0.1,0.1,0.1,0.1", "@1 1", "field 0.1,0.1,0.1,0.1;@x 1", "field 0.1,0.1,0.1,0.1;@1 2", "field 0.1,0.1,0.1,0.1;@1 -1"] {
    check(TextFocusTestApp(bad, picture: picture) == nil, "refused: \"\(bad)\"")
}
check(TextFocusTestApp.read(synthetic: true, picture: picture, environment: [:]) == (nil, nil), "unset: no app and no line")
check(TextFocusTestApp.read(synthetic: false, picture: picture, environment: [TextFocusTestApp.variable: script]).app == nil
      && TextFocusTestApp.read(synthetic: false, picture: picture, environment: [TextFocusTestApp.variable: script]).line?.contains("ignored") == true, "never on a real host")
if var app {
    check(app.cursor(at: 1) == 0 && app.cursor(at: 7) == 1 && app.cursor(at: 9) == 0, "the app's own moves")
    app.click(at: CGPoint(x: 150, y: 160), at: 1)
    check(app.cursor(at: 1.05) == 0 && app.cursor(at: 1.2) == 2, "a click moves the cursor 0.1 s later")
    check(TextFocusPolicy.state(app.look(at: 1.2, click: nil), assumed: false) == secure, "to the password field")
    check(TextFocusPolicy.tap(app.look(at: 1.2, click: CGPoint(x: 150, y: 160)), at: CGPoint(x: 150, y: 160), last: false) == .inField(secure), "and is judged in it")
    app.click(at: CGPoint(x: 20, y: 20), at: 2)
    check(app.cursor(at: 2.2) == 0, "a click on nothing takes it away")
    app.click(at: CGPoint(x: 650, y: 160), at: 3)
    check(app.look(at: 3.2, click: CGPoint(x: 650, y: 160)) == TextFocusLook(textCursor: true), "a silent one shows its text cursor and says nothing")
    app.click(at: CGPoint(x: 650, y: 60), at: 4)
    check(TextFocusPolicy.state(app.look(at: 4.2, click: nil), assumed: false) == none, "a read-only one takes none")
}

// MARK: - The kind of place (TextPlacePolicy), for a device that asks

typealias P = TextPlacePolicy
let nobody = P.Lists()
func at(_ role: String?, in app: String?, subrole: String? = nil, readable: Bool = true, empty: Bool = false, page inPage: Bool = false,
        terminal: Bool = false, frame: CGRect? = box) -> TextFocusLook {
    TextFocusLook(focus: element(role, subrole: subrole, frame: frame), terminal: terminal,
                  details: .init(app: app, caretReadable: readable, empty: empty, inPage: inPage))
}
for app in ["com.apple.Notes", "com.apple.mail", "com.tinyspeck.slackmacgap", nil] {
    check(P.place(at("AXTextArea", in: app), nobody) == "text" && P.place(at("AXTextField", in: app), nobody) == "text", "writing in \(app ?? "an app without a name"): text")
    check(P.place(at("AXTextArea", in: app, readable: false), nobody) == "closed", "the same where the app does not say where its cursor is: closed")
}
for app in ["com.apple.dt.Xcode", "com.microsoft.VSCode", "com.jetbrains.intellij", "com.jetbrains.pycharm.ce", "dev.zed.Zed", "com.sublimetext.4", "com.apple.Terminal", "com.googlecode.iterm2"] {
    check(P.isCode(app) && P.place(at("AXTextArea", in: app), nobody) == "code", "\(app): code")
    check(P.place(at("AXTextField", in: app, subrole: "AXSearchField"), nobody) == "code", "\(app)'s search box too")
}
check(!P.isCode(nil) && !P.isCode("com.jetbrain") && !P.isCode("com.apple.TextEdit"), "nothing else is")
check(P.place(at("AXTextArea", in: "com.example.shell", terminal: true), nobody) == "code", "a terminal by the watcher's own word")
check(P.place(at("AXTextField", in: "com.apple.Notes", subrole: "AXSearchField"), nobody) == "search" && P.place(at("AXSearchField", in: "com.apple.Notes"), nobody) == "search"
      && P.place(at("AXComboBox", in: "com.apple.Notes"), nobody) == "search" && P.place(at("AXTextField", in: P.spotlight), nobody) == "search", "search boxes, a box with a list, Spotlight")
for app in ["com.apple.Safari", "com.google.Chrome"] {
    check(P.place(at("AXTextField", in: app), nobody) == "search", "\(app)'s address bar: a search box")
    check(P.place(at("AXTextField", in: app, page: true), nobody) == "text" && P.place(at("AXTextArea", in: app), nobody) == "text", "a page's own fields in \(app) are not")
}
check(P.place(at("AXTextArea", in: "com.google.Chrome", frame: CGRect(x: 0, y: 0, width: 1, height: 1)), nobody) == "closed"
      && P.place(at("AXTextArea", in: "com.google.Chrome", frame: CGRect(x: 0, y: 0, width: 300, height: 2)), nobody) == "closed"
      && P.place(at("AXTextArea", in: "com.google.Chrome", frame: nil), nobody) == "text", "a page's hidden text area is closed; one without a frame is not hidden")
check(P.place(TextFocusLook(details: .init(app: "com.example.game")), nobody) == "closed" && P.place(TextFocusLook(focus: element("AXTextArea")), nobody) == "closed",
      "an app that says nothing, and a look without the details")
// A person's own lists.
let own = P.Lists(off: ["com.apple.Notes", "com.both"], on: ["com.apple.dt.Xcode", "com.apple.Terminal", "com.both"])
check(own.choice("com.apple.Notes") == false && own.choice("com.apple.Terminal") == true && own.choice("com.apple.mail") == nil && own.choice(nil) == nil && own.choice("com.both") == false, "off wins over on")
check(P.place(at("AXTextArea", in: "com.apple.Notes"), own) == "code", "an app a person turned off")
check(P.place(at("AXTextArea", in: "com.apple.dt.Xcode"), own) == "text" && P.place(at("AXTextArea", in: "com.apple.Terminal", terminal: true), own) == "text", "one they turned on")
check(P.place(at("AXTextField", in: "com.apple.dt.Xcode", subrole: "AXSearchField"), own) == "search" && P.place(at("AXTextArea", in: "com.apple.dt.Xcode", readable: false), own) == "closed", "its search box, and a place that cannot be read, stay")
// What a focus becomes with it.
check(P.placed(text, inField, nobody) == text, "nobody asks: as ever")
check(P.placed(text, at("AXTextArea", in: nil, empty: true), nobody) == TextFocus(editable: true, place: "text", empty: true) && P.placed(text, at("AXTextArea", in: nil), nobody) == TextFocus(editable: true, place: "text"), "asked: the word, and an empty field")
check(P.placed(secure, at("AXTextField", in: "com.apple.Notes"), nobody) == secure && P.placed(none, at("AXButton", in: "com.apple.Notes"), nobody) == none, "a password field and no field: nothing more is said")
check(TextFocus(editable: true, secure: true, place: "text").place == nil, "nor can it be said on the wire")
check(P.placed(text.tapped, at("AXTextArea", in: nil), nobody).tap == true, "a tap stays one")
do {
    var mac = Mac { _, _ in at("AXTextArea", in: "com.apple.Notes", empty: true, frame: box) }
    mac.run(1)
    check(mac.take() == [.state(TextFocus(editable: true, place: "text", empty: true))], "the state with its kind")
    mac.look = { _, _ in at("AXTextArea", in: "com.apple.Notes", frame: box) }; mac.run(1)
    check(mac.take() == [.state(TextFocus(editable: true, place: "text"))], "something written: said once")
    mac.click(inBox); mac.look = { _, _ in at("AXTextArea", in: "com.apple.dt.Xcode", frame: box) }; mac.run(1)
    check(mac.take().first == .state(TextFocus(editable: true, place: "code")) || mac.tracker.current.place == "code", "another kind of place, though a text field it was and is")
    mac.tracker.lists = own; mac.tracker.reset()
    check(mac.tracker.lists == own, "a person's lists outlive a source")
    var look = at("AXTextArea", in: "com.apple.Notes"); look.under = .field
    var one = Mac { _, _ in look }
    one.click(inBox); one.run(0.2)
    check(one.take().contains(.tap(TextFocus(editable: true, place: "text"), "duo")), "a tap says it too")
}

// MARK: - A checked correction (CaretCheck)

typealias C = CaretCheck
check(C.judge(.text("I saw teh"), after: " teh", last: false) == .matches && C.judge(.text(" teh"), after: " teh", last: true) == .matches, "what stands there is what was typed: typed")
check(C.judge(.text("I saw te"), after: " teh", last: false) == .wait && C.judge(.text("I saw the"), after: " teh", last: true) == .no, "not yet: looked at again; not by the last look: dropped")
check(C.judge(.selection, after: "a", last: false) == .wait && C.judge(.selection, after: "a", last: true) == .no, "something selected: the same")
check(C.judge(.unreadable, after: "a", last: false) == .no, "an app that does not say: dropped at once")
// A word picked on the device (blind), and a field's own completion.
check(C.judge(.unreadable, after: "a", blind: true, last: false) == .matches, "a picked word, in a field that cannot be read: typed as ever")
check(C.judge(.noAnswer, after: "a", blind: true, last: false) == .no && C.judge(.noAnswer, after: "a", last: false) == .no, "nobody to ask, or no answer in time: nothing, blind or not")
check(C.judge(.text("ab"), after: "a", blind: true, last: true) == .no && C.judge(.selection, after: "a", blind: true, last: true) == .no && C.judge(.text("ab"), after: "a", blind: true, last: false) == .wait, "blind never where it was read")
check(C.judge(.completed("so teh"), after: " teh", last: false) == .completed && C.judge(.completed("so te"), after: " teh", last: false) == .wait && C.judge(.completed("so the"), after: " teh", last: true) == .no, "before a completion it must match too")
func completion(_ role: String?, _ from: Int, _ count: Int, _ length: Int?, bar: Bool = false) -> Bool { C.isCompletion(role: role, from: from, count: count, length: length, addressBar: bar) }
for role in ["AXTextField", "AXComboBox", "AXSearchField"] { check(completion(role, 3, 10, 13), "\(role): from the cursor to the end") }
check(!completion("AXTextField", 3, 4, 13), "a selection in the middle is the person's")
check(!completion("AXTextArea", 3, 10, 13) && !completion(nil, 3, 10, 13), "nor one in a text of many lines")
check(!completion("AXTextField", 0, 13, 13) && !completion("AXTextField", 3, 0, 3), "nor everything, nor nothing")
check(!completion("AXTextField", 3, 10, nil) && completion("AXTextField", 3, 10, nil, bar: true) && completion("AXTextField", 3, 10, 40, bar: true), "where the length is not said, an address bar's alone, which may say more than it shows")
check(!completion("AXTextArea", 3, 10, 13, bar: true) && !completion("AXTextField", 0, 13, 13, bar: true), "and there too not a page's text, nor all of it")
check(P.isAddressBar(app: "com.apple.Safari", role: "AXTextField", inPage: false) && !P.isAddressBar(app: "com.apple.Safari", role: "AXTextField", inPage: true)
      && !P.isAddressBar(app: "com.apple.Safari", role: "AXTextArea", inPage: false) && !P.isAddressBar(app: "com.apple.Notes", role: "AXTextField", inPage: false) && !P.isAddressBar(app: nil, role: "AXTextField", inPage: false), "a browser's own field of one line")
check(P.isHidden(CGRect(x: 0, y: 0, width: 1, height: 1)) && P.isHidden(CGRect(x: 0, y: 0, width: 300, height: 2)) && !P.isHidden(box) && !P.isHidden(nil), "a hidden text area is not read")
check(!C.ends("anything", with: "") && !C.ends("", with: "a") && !C.ends("eh", with: "teh") && !C.ends("teh ", with: "teh"), "nothing to compare, too little, or something after it: no")
check(C.ends("don\u{2019}t", with: "don't") && C.ends("don't", with: "don\u{2019}t") && C.ends("\u{201C}hi\u{201D}", with: "\"hi\"") && C.ends("a\u{A0}b", with: "a b"), "the Mac's curly quotes and fixed spaces are the same characters")
check(!C.ends("Teh", with: "teh") && !C.ends("—a", with: "--a"), "a capital or a dash is not")
check(C.looks == C.looks.sorted() && C.looks[0] == 0 && C.looks.last! + 0.02 < C.hold && C.hold <= 0.3, "looked at at once, the last look before other input goes on, and that within 0.3 s")
let correction = DictatedBreak(backspaces: 2, text: "he ", after: " teh", otherwise: " ")
check(correction.isChecked && !correction.isEdit && correction.checkedEvents(matches: true) == [.text("\u{8}"), .text("\u{8}"), .text("he ")]
      && correction.checkedEvents(matches: false) == [.text(" ")], "what it types, and what goes where it does not match")
check(correction.checkedEvents(matches: true, completed: true) == [.text("\u{8}"), .text("\u{8}"), .text("\u{8}"), .text("he ")] && correction.checkedEvents(matches: false, completed: true) == [.text(" ")],
      "a completion goes first, with one backspace, and only where it matches")
check(DictatedBreak(backspaces: 2, text: "he ", after: " teh", blind: true).isChecked && DictatedBreak(blind: false).blind == nil, "a picked word's is one too")
check(!DictatedBreak(backspaces: 5, text: "x", after: " teh").isChecked && DictatedBreak(backspaces: 4, text: "x", after: " teh").isChecked, "never more taken back than is compared")
check(!DictatedBreak(backspaces: 0, text: "x", after: "teh").isChecked && !DictatedBreak(backspaces: -1, text: "x", after: "teh").isChecked && !DictatedBreak(text: "x", after: "teh").isChecked, "nothing taken back is no correction")
check(!DictatedBreak(backspaces: 1, text: "x").isChecked && !DictatedBreak(field: 3, backspaces: 1, text: "x", after: "a").isChecked && !DictatedBreak(ask: 1, backspaces: 1, after: "a").isChecked
      && !DictatedBreak(answer: 1, backspaces: 1, after: "a").isChecked && !DictatedBreak(backspaces: 1, dropped: 0, after: "a").isChecked, "nor is anything else of kind 56")
let much = String(repeating: "x", count: 201)
check(!DictatedBreak(backspaces: 1, after: much).isChecked && DictatedBreak(backspaces: 1, after: String(much.dropLast())).isChecked
      && !DictatedBreak(backspaces: 1, text: String(repeating: "x", count: 4_001), after: "a").isChecked && !DictatedBreak(backspaces: 1, after: "a", otherwise: much).isChecked, "within its limits")
check(DictatedBreak(backspaces: 5, text: "x", after: "a", otherwise: "y").checkedEvents(matches: true).isEmpty && DictatedBreak(backspaces: 1, text: "", after: "a").checkedEvents(matches: true) == [.text("\u{8}")]
      && DictatedBreak(backspaces: 1, text: "b\n", after: "a").checkedEvents(matches: true).last == .text("b\n"), "one that is none types nothing; an empty text nothing; a Return is a Return")
check(DictatedBreak.generation == 1 && DictatedBreak.checkedGeneration == 2 && DictatedBreak.completionGeneration == 3 && DictatedBreak.checkedDropped == 0, "said as 2, and 3 with a picked word, answered as 0")

// The made-up app takes typing.
if var typing = TextFocusTestApp("field 0.1,0.1,0.4,0.05;mends 0.1,0.3,0.4,0.05;code 0.1,0.5,0.4,0.05;search 0.1,0.7,0.4,0.05;silent 0.6,0.3,0.3,0.05;@0 1", picture: picture) {
    check(typing.look(at: 1, click: nil).details == nil && typing.look(at: 1, click: nil, places: true).details?.empty == true, "asked for the kind alone, an empty field")
    typing.type("teh", at: 1)
    check(typing.before(9, at: 1.01) == .text("") && typing.before(9, at: 1.06) == .text("teh") && typing.before(2, at: 2) == .text("eh"), "what is typed is there a moment later")
    typing.type("\u{8}\u{8}he ", at: 2)
    check(typing.text(at: 3) == "the " && typing.look(at: 3, click: nil, places: true).details?.empty == false, "backspaces too")
    typing.click(at: CGPoint(x: 150, y: 160), at: 4); typing.type("teh ", at: 5)
    check(typing.text(at: 6) == "the ", "an app that corrects by itself, in a field of its own")
    for (y, kind) in [(260, "code"), (360, "search")] {
        typing.click(at: CGPoint(x: 150, y: y), at: 7 + Double(y))
        check(P.placed(text, typing.look(at: 8 + Double(y), click: nil, places: true), nobody).place == kind, "its \(kind)")
    }
    typing.click(at: CGPoint(x: 650, y: 160), at: 1_000)
    check(typing.before(3, at: 1_001) == .unreadable, "a silent one cannot be read")
} else { check(false, "the new kinds are taken") }

// An address bar on it, and somebody at the Mac: the edits of a picked word as the host types them.
if var bar = TextFocusTestApp("completes 0.1,0.1,0.4,0.05;field 0.1,0.3,0.4,0.05;@0 1;+9 p", picture: picture) {
    func edit(_ b: DictatedBreak, at: Double) -> C.Verdict {
        let verdict = C.judge(bar.before(b.after!.count, at: at), after: b.after!, blind: b.blind == true, last: true)
        for case .text(let s) in b.checkedEvents(matches: verdict != .no, completed: verdict == .completed) { bar.type(s, at: at) }
        return verdict
    }
    bar.type("hel", at: 1)
    check(bar.before(9, at: 2) == .completed("hel") && bar.written(at: 2).added == "lo.example", "it completes, and what it added is selected")
    check(edit(DictatedBreak(backspaces: 2, text: "at ", after: "hel", blind: true), at: 3) == .completed && bar.written(at: 4) == ("hat ", ""), "a word put there: nothing of the completion stays: \(bar.written(at: 4))")
    check(edit(DictatedBreak(backspaces: 3, text: "el", after: "hat ", otherwise: "\u{8}", blind: true), at: 5) == .matches && bar.text(at: 6) == "hel", "and back: \(bar.text(at: 6))")
    bar.type("\u{8}", at: 7)
    check(bar.written(at: 8) == ("hel", ""), "a delete takes a completion alone, and none comes after it")
    check(bar.text(at: 10) == "help" && edit(DictatedBreak(backspaces: 1, text: "llo ", after: "hel", blind: true), at: 11) == .no && bar.text(at: 12) == "help", "a letter typed at the Mac: nothing is replaced")
} else { check(false, "an address bar and somebody at the Mac are taken") }
check(TextFocusTestApp("field 0.1,0.1,0.4,0.05;+x p", picture: picture) == nil && TextFocusTestApp("field 0.1,0.1,0.4,0.05;+-1 p", picture: picture) == nil, "a word at no time is refused")

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
