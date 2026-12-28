// iOSClient/TextFieldKeyboard.swift on its own: Keyboard for Text Fields (issues #310 and #470).
//   swiftc -O iOSClient/TextFieldKeyboard.swift Tests/checks/text-field-keyboard/main.swift -o .build/checks/text-field-keyboard/check
import CoreGraphics
import Foundation

typealias T = TextFieldKeyboard
var fails = 0, passes = 0
func check(_ ok: Bool, _ name: String) { if ok { passes += 1; print("ok  ", name) } else { fails += 1; print("FAIL", name) } }

let free = T.Situation()

/// A rule with the glue around it (TextFieldKeyboardLink, InputOverlayProxy): a step it asks for is done, as its own.
struct Screen {
    var rule = T()
    var now = 0.0
    var situation = T.Situation()
    var steps: [T.Step] = []

    @discardableResult mutating func act(_ step: T.Step?) -> T.Step? {
        guard let step else { return nil }
        steps.append(step)
        rule.keyboard(up: step == .raise, by: .rule)
        return step
    }
    /// The Mac's word, `s` seconds after the last event.
    @discardableResult mutating func mac(_ inField: Bool, tap: Bool = false, after s: Double = 0.2) -> T.Step? {
        now += s
        return act(rule.heard(inField: inField, tap: tap, at: now, situation))
    }
    /// The person's click in a field, and the Mac's answer.
    @discardableResult mutating func tapField() -> T.Step? { rule.click(); return mac(true, tap: true) }
    @discardableResult mutating func passes(_ s: Double) -> T.Step? { now += s; return act(rule.due(at: now, situation)) }
    /// The Keyboard button.
    mutating func button() { rule.keyboard(up: !rule.up, by: .person) }
    mutating func aside() { rule.keyboard(up: false, by: .aside) }
    mutating func back() { if rule.comesBack { rule.keyboard(up: true, by: .aside) } }
    var up: Bool { rule.up }
}

// MARK: - Up

do {
    var s = Screen()
    check(s.tapField() == .raise && s.up && s.rule.ours, "a tap in a text field brings the keyboard up, and it is the rule's")
    check(s.tapField() == nil && s.up, "another tap in a field: it is up already")
}
do {
    var s = Screen()
    check(s.mac(true) == nil && !s.up, "a field the Mac moved the cursor to by itself brings up none")
    check(s.tapField() == .raise, "a tap in the field that has the cursor already does")
}
do {
    var s = Screen()
    s.rule.click()
    check(s.mac(true) == nil && !s.up, "a click elsewhere that ended with the cursor in a field (the state alone) brings up none")
    check(s.rule.inField, "the state is kept all the same")
}
do {
    var s = Screen()
    check(s.mac(true, tap: true) == nil, "a tap the person did not make here (no click since this screen began) brings up none")
    s.rule.click()
    check(s.mac(false, tap: true) == nil && !s.up, "a tap with no field changes nothing")
}
for (name, change) in [("the switch off", { $0.switchOn = false }), ("a hardware keyboard", { $0.hardwareKeyboard = true }),
                       ("Settings, the Apps list, Menus, the tour or a pairing open", { $0.open = true }),
                       ("Full Screen", { $0.fullScreen = true }), ("Sill's own keyboard in its place", { $0.ownKeyboard = true })]
    as [(String, (inout T.Situation) -> Void)] {
    var s = Screen()
    change(&s.situation)
    check(!s.situation.allows && s.tapField() == nil && !s.up, "never with \(name)")
    check(s.rule.inField, "with \(name) the Mac's word is still kept")
    s.situation = free
    check(s.mac(true) == nil && !s.up, "and once \(name) is over, not by itself")
    check(s.tapField() == .raise, "but at the next tap in a field")
}

// MARK: - Away

do {
    var s = Screen()
    s.tapField()
    check(s.mac(false) == nil && s.up && s.rule.leavesAt.map { abs($0 - s.now - T.wait) < 1e-9 } == true, "the cursor left: the keyboard waits \(T.wait) s")
    check(s.passes(0.3) == nil && s.up, "0.3 s later it is still up")
    check(s.passes(0.1) == .lower && !s.up, "0.4 s later it goes")
    check(s.rule.leavesAt == nil && s.passes(5) == nil, "once")
}
do {
    var s = Screen()
    s.tapField(); s.mac(false)
    check(s.mac(true, after: 0.3) == nil && s.rule.leavesAt == nil && s.passes(3) == nil && s.up, "the cursor back in a field in time: it stays")
}
do {
    var s = Screen()
    s.tapField(); s.mac(false); s.mac(false, after: 0.3)
    check(s.passes(0.1) == .lower, "the Mac saying it again does not put the wait off")
}
do {
    var s = Screen()
    s.button()
    check(s.up && !s.rule.ours, "a keyboard from the Keyboard button is the person's")
    s.tapField()
    s.mac(false)
    check(s.rule.leavesAt == nil && s.passes(5) == nil && s.up, "and stays when the cursor leaves the field")
}
do {
    var s = Screen()
    s.tapField()
    s.mac(false)
    s.situation.switchOn = false
    check(s.passes(0.4) == nil && s.up, "the switch turned off meanwhile: nothing is put away any more")
    check(s.rule.leavesAt == nil, "and the clock has stopped")
}
do {
    // From one field to another whose page answers late: the first has been gone too long.
    var s = Screen()
    s.tapField()
    s.rule.click(); s.mac(false)
    check(s.passes(0.4) == .lower, "a click elsewhere, no field so far: it goes")
    check(s.mac(true, tap: true, after: 0.6) == .raise && s.up, "the Mac then says that click was in a field: it comes back, with no other")
}
do {
    var s = Screen()
    s.mac(false)
    check(s.rule.leavesAt == nil && s.passes(1) == nil, "no field before, none now: nothing to do")
}
check(T.wait >= 0.25 && T.wait <= 1, "the wait is short, and long enough for a page that draws its field anew")

// MARK: - Never against the person

do {
    var s = Screen()
    s.tapField()
    s.button()
    check(!s.up, "put away with the Keyboard button")
    check(s.mac(false) == nil && s.mac(true) == nil && !s.up, "the cursor leaving and coming back by itself brings it back never")
    check(s.mac(true, tap: true) == nil && !s.up, "nor the Mac's late answer to a tap made before")
    check(s.tapField() == .raise && s.up, "the next tap in a field does")
}
do {
    var s = Screen()
    s.tapField(); s.mac(false); s.button(); s.button()
    check(s.up && !s.rule.ours && s.passes(5) == nil && s.up, "put away and up again by hand while it waited to go: the person's now, it stays")
}
do {
    var s = Screen()
    s.tapField()
    s.mac(false)
    s.button()
    check(s.rule.leavesAt == nil && s.passes(1) == nil && s.steps == [.raise], "put away by hand while it waited to go: nothing more happens")
    check(s.rule.comesBack, "and nothing of the rule's was put aside")
}

// MARK: - Put aside and brought back (Settings, the tour, a pairing, Full Screen)

do {
    var s = Screen()
    s.tapField(); s.aside()
    check(!s.up && s.rule.comesBack, "put aside while the cursor is in the field: it comes back")
    s.back()
    check(s.up && s.rule.ours, "and is the rule's again")
    s.mac(false)
    check(s.passes(0.4) == .lower, "so it goes when the cursor leaves")
}
do {
    var s = Screen()
    s.tapField(); s.aside(); s.mac(false)
    check(!s.rule.comesBack, "the cursor left meanwhile: it does not come back")
    s.back()
    check(!s.up && s.tapField() == .raise, "and the next tap in a field brings it up")
}
do {
    var s = Screen()
    s.button(); s.aside(); s.mac(true); s.mac(false)
    check(s.rule.comesBack, "the person's own comes back wherever the cursor is")
    s.back()
    check(s.up && !s.rule.ours, "and is theirs still")
    s.tapField(); s.mac(false)
    check(s.passes(1) == nil && s.up, "so it stays")
}
do {
    var s = Screen()
    s.tapField(); s.aside(); s.back(); s.button(); s.button()
    check(s.up && !s.rule.ours, "aside, back, away and up by hand: the person's")
    s.aside(); s.mac(false)
    check(s.rule.comesBack, "and nothing of the rule's is left in what comes back")
}

// MARK: - Spotlight

do {
    var s = Screen()
    check(s.act(s.rule.spotlight(s.situation)) == .raise && s.up && s.rule.ours, "Spotlight opened from here brings the keyboard up at once")
    check(s.mac(true) == nil && s.up, "the Mac then says its field")
    s.mac(false)
    check(s.passes(0.4) == .lower && !s.up, "Spotlight gone: the keyboard goes")
}
do {
    var s = Screen()
    s.act(s.rule.spotlight(s.situation))
    check(s.act(s.rule.spotlight(s.situation)) == .lower && !s.up, "Spotlight closed the same way takes it away again")
    check(s.act(s.rule.spotlight(s.situation)) == .raise, "and opened again brings it back")
}
do {
    var s = Screen()
    s.act(s.rule.spotlight(s.situation)); s.tapField()
    check(s.act(s.rule.spotlight(s.situation)) == nil && s.up, "after a tap in a field the button leaves the keyboard alone")
}
do {
    var s = Screen()
    s.button()
    check(s.act(s.rule.spotlight(s.situation)) == nil && s.up && !s.rule.ours, "a keyboard the person has up stays theirs")
    check(s.act(s.rule.spotlight(s.situation)) == nil && s.up, "whichever way Spotlight goes")
}
do {
    var s = Screen()
    s.situation.hardwareKeyboard = true
    check(s.act(s.rule.spotlight(s.situation)) == nil && !s.up, "none with a hardware keyboard")
}

// MARK: - 40,000 random sessions

struct Generator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state &+= 0x9E37_79B9_7F4A_7C15; var z = state; z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB; return z ^ (z >> 31) }
}
var g = Generator(state: 310_470)
var broken: [String: Int] = [:]
func holds(_ ok: Bool, _ promise: String) { if !ok { broken[promise, default: 0] += 1 } }
var raises = 0, lowers = 0
for _ in 0..<40_000 {
    var s = Screen()
    // What the promises are judged by, kept apart from the rule.
    var clickedSinceHand = false, theirs = false, lastSaidField = false, asideWas: Bool?
    for _ in 0..<Int.random(in: 4...24, using: &g) {
        let wasUp = s.up
        var step: T.Step?
        var asked = "", tap = false
        switch Int.random(in: 0..<11, using: &g) {
        case 0, 1: s.rule.click(); clickedSinceHand = true; asked = "click"
        case 2, 3:
            let field = Bool.random(using: &g)
            tap = field && Bool.random(using: &g)
            step = s.mac(field, tap: tap, after: Double.random(in: 0.01...0.6, using: &g))
            lastSaidField = field; asked = "mac"
        case 4: step = s.passes(Double.random(in: 0.05...0.8, using: &g)); asked = "clock"
        case 5:
            theirs = !s.up
            if s.up { clickedSinceHand = false }
            s.button(); asked = "button"
        case 6: if s.up { asideWas = theirs; s.aside(); asked = "aside" }
        case 7:
            if let was = asideWas, !s.up {
                let wanted = s.rule.comesBack
                holds(!was || wanted, "a person's own keyboard put aside always comes back")
                s.back()
                if s.up { theirs = was }
                asideWas = nil
            }
        case 8: step = s.act(s.rule.spotlight(s.situation)); asked = "spotlight"
        case 9: s.situation.switchOn.toggle()
        default:
            switch Int.random(in: 0..<3, using: &g) {
            case 0: s.situation.hardwareKeyboard.toggle()
            case 1: s.situation.open.toggle()
            default: s.situation.fullScreen.toggle()
            }
        }
        if step == .raise {
            raises += 1
            theirs = false; asideWas = nil
            holds(!wasUp, "it raises only a keyboard that is down")
            holds(s.situation.allows, "it raises only where it may")
            holds(asked == "spotlight" || (asked == "mac" && tap && clickedSinceHand),
                  "it raises only for the person's click in a field since they last put it away, or for Spotlight")
        }
        if step == .lower {
            lowers += 1
            holds(wasUp && !theirs, "it lowers only a keyboard it brought up")
            holds(asked == "spotlight" || !lastSaidField, "it lowers only with the cursor out of every field")
        }
        if s.up { asideWas = nil }
        holds(s.rule.up == s.up && s.rule.ours == (s.up && !theirs), "whose the keyboard is")
        holds(s.rule.leavesAt == nil || (s.up && s.rule.ours && !s.rule.inField), "it waits only with a keyboard of its own and no field")
    }
}
check(broken.isEmpty, "40,000 random sessions keep every promise: \(broken)")
check(raises > 10_000 && lowers > 3_000, "and exercise both steps (\(raises) up, \(lowers) away)")

// MARK: - The field in view, on a screen on its side

typealias L = TextFieldLift
// The Duo's inner display on its side: a pane from 82 to 661, a keyboard from 330 to the screen's foot.
let pane = CGRect(x: 8, y: 82, width: 935, height: 579)
func keys(_ top: Double, width: Double = 951, foot: Double = 669) -> CGRect { CGRect(x: 0, y: top, width: width, height: foot - top) }
func up(_ tapped: Double?, _ keyboard: CGRect? = keys(330)) -> Double { L.lift(tapped: tapped, pane: pane, keyboard: keyboard) }
check(up(nil) == 0 && up(500, nil) == 0, "no tap in a field, or no keyboard: the picture stays")
check(up(100) == 0 && up(330 - 82 - L.clearance) == 0, "a field that shows over the keyboard: it stays")
check(up(330 - 82 - L.clearance + 1) == 1, "one that would be a point too low: a point up")
check(up(400) == 82 + 400 + L.clearance - 330, "a field under the keyboard: up until it shows, with the room under it")
check(up(570) == 661 - 330, "one at the foot of the picture: the picture's foot on the keyboard, no further")
check(up(300.3) == (82 + 300.3 + L.clearance - 330).rounded(.up), "in whole points")
check(up(560, keys(620)) == 661 - 620 && up(400, keys(620)) == 0, "a hardware keyboard's bar alone moves it for what it covers")
check(up(400, keys(661)) == 0 && up(400, keys(700, foot: 800)) == 0, "a keyboard under the pane covers nothing of it")
check(up(400, keys(82)) == 0 && up(400, keys(20)) == 0, "one over all of it leaves nothing to show it in")
check(up(400, CGRect(x: 300, y: 330, width: 320, height: 339)) == 0, "a small keyboard afloat moves nothing")
check(up(400, keys(330, foot: 560)) == 0, "nor one that ends over the picture's foot")
check(up(400, keys(330, width: 800)) == up(400), "one drawn narrower than the pane, beside the cover's camera, does")
check(L.clearance >= 20 && L.clearance <= 60, "room for the rest of the field and a line under it")
// iOS's suggestions over the keyboard, 44 pt more of it (Autocorrect and Suggestions), coming and going under a tapped field.
check(up(400, keys(330 - 44)) == up(400) + 44 && up(100, keys(330 - 44)) == 0 && up(570, keys(330 - 44)) == 661 - 330 + 44, "a keyboard taller by the suggestions: up by as much, where the field needs it")
for tapped in stride(from: 0.0, through: 579, by: 7) { for top in stride(from: 90.0, through: 660, by: 19) {
    let y = up(tapped, keys(top))
    if y < 0 || y > 661 - top + 1 || (y > 0 && 82 + tapped - y > top) { check(false, "a tap at \(tapped) with the keyboard at \(top): \(y)") }
} }

// MARK: - Whose a touch is while the picture is up

check(L.takesTouch(at: 0, lifted: 0) && L.takesTouch(at: 300, lifted: 0), "nothing moved: every row of a view over the picture is its own")
check(!L.takesTouch(at: 0, lifted: 216) && !L.takesTouch(at: 215.5, lifted: 216), "moved up 216 points: the rows past the pane's top take nothing")
check(L.takesTouch(at: 216, lifted: 216) && L.takesTouch(at: 500, lifted: 216), "from the pane's top down they are the view's")
// Noah's Duo on its side, 2026-12-25: the keyboard from 428, a field tapped at the picture's foot.
let duo = up(540, keys(428))
check(duo == 82 + 540 + L.clearance - 428 && duo > 82, "there the picture goes up 230 points: further than the bar is tall")
check(!L.takesTouch(at: 41 - (82 - duo), lifted: duo), "the bar's Keyboard button, 41 points down the screen, is not the picture's then")
check(!L.takesTouch(at: 78 - (82 - duo), lifted: duo), "nor the margin between the bar and the picture")
check(L.takesTouch(at: 100 - (82 - duo), lifted: duo), "and a touch 18 points into the pane is, at the row drawn there")
let mine = L.Moved(), other = L.Moved()       // two of Sill's windows on an iPad, a pane each
check(mine.points == 0 && mine.takesTouch(at: 0), "no pane is moved before it says so")
mine.up(by: 216)
check(mine.points == 216 && !mine.takesTouch(at: 215) && mine.takesTouch(at: 216), "a pane moved up keeps the rows that still show, no more")
check(other.points == 0 && other.takesTouch(at: 0) && other.takesTouch(at: 100), "another window's picture, not moved, keeps its first rows")
other.up(by: 0)
check(!mine.takesTouch(at: 100), "nor does the other's layout, as it comes, put the picture back over the first one's bar")
other.up(by: 120)
check(mine.points == 216 && other.points == 120, "each by its own move")
mine.up(by: 0)
check(mine.takesTouch(at: 0) && !other.takesTouch(at: 100), "the keyboard gone: back, and the other as it was")
mine.up(by: -5)
check(mine.points == 0, "never down")

// MARK: - What the Mac is told

check(T.ask(hostSays: true, switchOn: true, stopped: false) == (nil, false), "the switch on: a connection starts on, nothing to say")
check(T.ask(hostSays: true, switchOn: false, stopped: false) == (.stop, true), "off: stop")
check(T.ask(hostSays: true, switchOn: false, stopped: true) == (nil, true), "off, and told: nothing again")
check(T.ask(hostSays: true, switchOn: true, stopped: true) == (.on, false), "on again: go on")
for on in [true, false] { for stopped in [true, false] {
    check(T.ask(hostSays: false, switchOn: on, stopped: stopped) == (nil, false), "an older Mac is told nothing (switch \(on), stopped \(stopped))")
} }

// MARK: - The switches and the words

check(T.key == "Sill.textFieldKeyboard" && !T.defaultOn, "Keyboard for Text Fields: its key, off unless turned on")
check(!T.on(stored: nil) && T.on(stored: true) && !T.on(stored: false), "never set: off; set, either way: as set")
check(!T.on(stored: "0") && T.on(stored: "1") && !T.on(stored: Date(timeIntervalSince1970: 0)), "a launch argument's string; anything else is the default")
check(T.Copy.title == "Keyboard for Text Fields", "its title")
check(T.Copy.footnote(mac: "Mac mini") == "Tap a text field on Mac mini and the keyboard comes up by itself. It goes away when you leave the field. Not in Full Screen or with a keyboard connected.", "its footnote")
check(T.Copy.olderMac(mac: "Mac mini") == "Update Sill on Mac mini to use this.", "an older Mac's line")

// MARK: - The wiring, as text

let folder = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "iOSClient"
func text(_ file: String) -> String { (try? String(contentsOfFile: folder + "/" + file, encoding: .utf8)) ?? "" }
let link = text("TextFieldKeyboardLink.swift"), proxy = text("InputOverlay.swift"), screen = text("StreamScreen.swift")
let client = text("StreamClient.swift"), panel = text("HostSettingsPanel.swift")
check(link.contains("hardwareKeyboard: proxy.policy.attached") && link.contains("open: !proxy.policy.takers.isEmpty") && link.contains("fullScreen: fullScreen"),
      "the situation is the proxy's own, and Full Screen's")
check(screen.contains("""
                if open, overlay.textFields.rule.ours {
                    let searches = AppDrawer.searchesOnOpen(personsKeyboardUp: false, overlay: overlay, client: client)
                    drawerSearchPending = searches
                    if !searches { overlay.byItself(up: false) }
"""), "a keyboard that came up by itself goes to the Apps list's search box, or goes")
// Laptop Keyboard's place (Noah, 2026-12-27). `ownKeyboard` was in the rule from the start and nothing set it.
let laptop = text("LaptopKeyboardView.swift")
check(link.contains("ownKeyboard: ownKeyboard)"), "the situation says whether Laptop Keyboard is the keyboard here")
check(laptop.contains(".onChange(of: now.takesPlace, initial: true) { _, takes in overlay.textFields.ownKeyboard = takes }\n            .onChange(of: now.clears, initial: true) { _, clears in if clears { overlay.makeWay() } }"),
      "which its place says, before a keyboard that is up goes")
check(screen.contains(".modifier(LaptopKeyboardPlace(overlay: overlay, folded: layout == .portrait && LaptopScreen.place(geo.size, fold: posed.info(in: geo.size)) != nil,"),
      "for the whole stream screen, by the pose as it is without Full Screen (LaptopFlat: open flat as the laptop pose too; LaptopScreen: an iPad upright)")
check(proxy.contains("if shown, textFields.ownKeyboard { return }") && proxy.contains("func makeWay() { change(\"Laptop Keyboard's place\", by: .rule) { $0.madeWay() } }"),
      "nothing put aside comes back over it, and what is up makes way")
check(screen.contains("ownKeyboard: overlay.textFields.ownKeyboard)"), "the Apps list takes no keyboard by itself there")
check(panel.contains("TextFieldKeyboard.Copy.footnote(mac: mac) + laptopKeyboardLine(folds ? laptopFlat ? LaptopFlat.Copy.textFields : LaptopKeyboard.Copy.textFields : LaptopKeyboard.Copy.textFieldsIPad)")
      && panel.contains("AppsKeyboard.Copy.footnote + laptopKeyboardLine(folds ? laptopFlat ? LaptopFlat.Copy.apps : LaptopKeyboard.Copy.apps : LaptopKeyboard.Copy.appsIPad)")
      && panel.contains("laptopKeyboard && offersLaptopKeyboard ? sentenceGap + line : \"\""), "both switches say so, on a Duo and an iPad with Laptop Keyboard on alone, each in its own words")
check(proxy.contains("textFields.keyboard(up: policy.isOwn, by: mover)"), "the proxy tells every change of the person's keyboard")
check(proxy.contains("if shown, !textFields.rule.comesBack { return }"), "a text field's keyboard whose field is gone is not brought back")
check(proxy.contains("\"taken down\", by: .aside)") && proxy.contains("\"put aside with the controls\", by: .aside)") && proxy.contains("by: .rule)"),
      "who moved it is said: put aside, or by itself")
check(screen.contains("client.onTextField = { [weak proxy] in proxy?.textFields.took($0) }"), "the stream screen hands the session's words on")
check(screen.contains("overlay.putKeyboardAside()\n        overlay.textFields.fullScreen = true") && screen.contains("overlay.textFields.fullScreen = false\n        if keyboardBeforeHide"),
      "Full Screen puts it aside, says so, and says when it is over")
check(client.contains("hello.textFocus = TextFocus.generation") && client.contains("receiveTextFocus(data)") && client.contains("textFieldInput(event)")
      && client.contains("if input.phase == PenInput.up { onTextField?(.click(place)) }"), "the hello, the Mac's word, and a click of every kind")
check(client.contains("textFocusStopped = false\n        updateTextFocusAsk()"), "a new connection is told of a switch that is off")
check(screen.contains(".modifier(TextFieldInView(overlay.textFields))") && link.contains(".offset(y: -lift)"), "the picture and the input view move together, on its side alone")
check(panel.contains(".onChange(of: textFieldKeyboard) { _, _ in client.updateTextFocusAsk() }"), "the switch tells the Mac at once")
check(link.contains("@State private var moved = TextFieldLift.Moved()") && link.contains(".environment(\\.movedPane, moved)\n            .transformEnvironment(\\.trackpadFollow) { $0.pane = moved }\n            .offset(y: -lift)")
      && link.contains(".onChange(of: lift, initial: true) { _, now in moved.up(by: now) }"), "each pane says how far it moved, at every change, to the views in it alone")
let padFile = text("TrackpadView.swift"), sinkFile = text("TouchPadView.swift")
let asks = "        if let movedPane, !movedPane.takesTouch(at: point.y) { return false }"
check(proxy.contains(asks + "\n        return super.point(inside: point, with: event)") && proxy.contains("        uiView.movedPane = context.environment.movedPane\n"),
      "the picture's input view takes no touch in the rows that left its pane")
check(padFile.contains("        if overPicture, let pane = picture.pane, !pane.takesTouch(at: point.y) { return false }") && padFile.contains("environment.trackpadFollow\n"),
      "nor Trackpad mode's pad over the picture")
check(sinkFile.contains("            movedPane?.takesTouch(at: point.y) != false && super.point(inside: point, with: event)")
      && sinkFile.contains("{ view.movedPane = context.environment.movedPane }"), "nor the touch controller's sink")
check(![link, proxy, padFile, sinkFile, text("TextFieldKeyboard.swift")].contains { $0.contains("static var moved") || $0.contains("TextFieldLift.moved") },
      "no one move for the whole app: an iPad can show two windows")

print("\(passes) checks passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
