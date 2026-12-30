// The first-time setup's rules (SetupPolicy), words (SetupCopy) and places (SetupLayout), with the settings they set
// (docs/first-run-setup-plan.md; Noah, 2026-12-26). Built by ../module.py with the files module.txt lists.
import CoreGraphics
import Foundation

var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { passes += 1; print("ok  ", name) } else { fails += 1; print("FAIL", name, detail()) }
}

// MARK: Who sees it

typealias P = SetupPolicy
func launch(_ stored: Int?, _ keys: [String] = [], mac: Bool = false, onMac: Bool = false) -> P.Launch {
    P.launch(stored: stored, keys: keys, savedMac: mac, onMac: onMac)
}
check("nothing of Sill's stored: a new person, and the setup is owed from now on", launch(nil) == .init(shows: true, write: P.owed))
check("iOS's own defaults are nothing of Sill's", launch(nil, ["AppleLanguages", "NSLanguages", "PKKeychainVersionKey", "com.apple.content-rating.AppRating"]) == .init(shows: true, write: 0))
for key in ["Sill.touchMode", "SillCameraCorner", "Sill.tourSeen", "Sill.savedMacs", "Sill.shareClipboard"] {
    check("\(key) stored: someone who uses Sill, passed at once and never shown", launch(nil, ["AppleLanguages", key]) == .init(shows: false, write: P.version))
}
check("a saved Mac alone says so too", launch(nil, [], mac: true) == .init(shows: false, write: P.version))
check("left by quitting: owed still, though Continue stored settings meanwhile", launch(0, ["Sill.setup", "Sill.touchMode"]) == .init(shows: true, write: nil))
check("owed, then an older Sill paired a Mac: not new any more", launch(0, ["Sill.setup", "Sill.savedMacs"], mac: true) == .init(shows: false, write: P.version))
check("passed or done: never again, nothing written", [1, 2, 9].allSatisfy { launch($0, ["Sill.setup"]) == .init(shows: false, write: nil) })
check("done, and every Mac forgotten: not again", launch(P.version, ["Sill.setup", "Sill.savedMacs"]) == .init(shows: false, write: nil))
check("never on a Mac that runs the iPad app, nothing written", [nil, 0, 1].allSatisfy { launch($0, onMac: true) == .init(shows: false, write: nil) })
check("the settings it asks for hold keys the rule sees", [P.key, TouchMode.defaultsKey, TextFieldKeyboard.key, CameraCorner.key].allSatisfy { $0.hasPrefix(P.prefix) })
check("the key and its numbers", P.key == "Sill.setup" && P.owed == 0 && P.version == 1 && P.later == -1)

// Put off: a pairing code opened Sill before the questions were asked.
let used = ["Sill.setup", "Sill.savedMacs", "Sill.touchMode", "Sill.tourSeen"]
check("a pairing code opened Sill first: put off, and the search for a Mac let go", P.gaveWay(asked: false) == P.later && !P.holdsSearch(stored: P.later) && P.holdsSearch(stored: P.owed) && P.holdsSearch(stored: nil))
check("the next launch shows it, whatever the first session paired and stored", launch(P.later, used, mac: true) == .init(shows: true, write: nil)
      && launch(P.later, ["Sill.setup"]) == .init(shows: true, write: nil))
check("put off, never on a Mac either", launch(P.later, used, mac: true, onMac: true) == .init(shows: false, write: nil))
check("someone at the last page, sent to the code by it, had every question: over", P.gaveWay(asked: P.asked(at: .find)) == P.version)
check("and nobody on a page before it", SetupPage.allCases.filter { P.asked(at: $0) } == [.find])
check("back after a minute away with nothing going on: it shows", P.opens(stored: P.later, away: 60, busy: false) && P.opens(stored: P.later, away: 86_400, busy: false) && P.awayLeast == 60)
check("a glance at another app is no opening", !P.opens(stored: P.later, away: 59, busy: false) && !P.opens(stored: P.later, away: 0, busy: false))
check("nor iOS's own question or Control Center over Sill, which never left", !P.opens(stored: P.later, away: nil, busy: false))
check("never over a session, a connection being made or a pairing", !P.opens(stored: P.later, away: 86_400, busy: true))
check("only one that was put off comes so: not one done, not one owed since this launch, nobody who used Sill before", [nil, P.owed, P.version, 9].allSatisfy { !P.opens(stored: $0, away: 86_400, busy: false) })

// Bring Windows to the Desktop: on for new people alone (Noah, 2026-12-30). A device as it is before the first launch of this build,
// that launch (SetupMemory.init's order), then a Mac that says its old Open Apps on the Virtual Desktop.
typealias DP = DesktopPick
func brings(_ setup: Int?, _ keys: [String] = [], mac: Bool = false, onMac: Bool = false, bring: Bool? = nil, seeded: Bool = false, macApps: [Bool?] = []) -> (on: Bool, stored: Bool?) {
    let l = launch(setup, keys, mac: mac, onMac: onMac)
    var bring = bring, seeded = seeded
    if let off = DP.start(usedBefore: P.usedBefore(stored: setup, launch: l), stored: bring) { bring = off; seeded = true }
    for m in macApps { if let v = DP.seed(seeded: seeded, now: bring ?? DP.defaultOn, macApps: m) { bring = v; seeded = true } }
    return (bring ?? DP.defaultOn, bring)
}
let old = ["Sill.savedMacs", "Sill.touchMode"]
check("a new person: on, and nothing of it stored", brings(nil) == (true, nil) && brings(nil, ["AppleLanguages"]) == (true, nil))
check("a new person whose Mac had Open Apps on the Virtual Desktop on: on; off: off", brings(nil, macApps: [true]).on && !brings(nil, macApps: [false]).on)
check("someone who used Sill before the setup, a Mac saved: off, stored", brings(nil, old, mac: true) == (false, false))
check("someone who used it and has no Mac saved: off", brings(nil, ["Sill.touchMode"]) == (false, false))
check("off whatever that Mac's old setting was", [nil, false, true].allSatisfy { !brings(nil, old, mac: true, macApps: [$0]).on } && !brings(nil, old, mac: true, macApps: [false, true]).on)
check("a test build from before the setup that holds a value keeps it", brings(nil, old, mac: true, bring: true, seeded: true) == (true, true) && brings(nil, old, mac: true, bring: false, seeded: true) == (false, false))
for setup in [P.version, P.owed, P.later, 9] {
    for mac in [false, true] {
        check("ran a build with the setup (\(setup)\(mac ? ", a Mac saved" : "")): on stays on, off stays off, nothing chosen stays on",
              brings(setup, used, mac: mac, bring: true, seeded: true) == (true, true) && brings(setup, used, mac: mac, bring: false, seeded: true) == (false, false)
              && brings(setup, used, mac: mac) == (true, nil))
    }
}
check("the launch after the first changes nothing more: turned on by the person, it stays on", brings(P.version, used, mac: true, bring: true, seeded: true, macApps: [false]) == (true, true))
check("off by the person is never turned on by a Mac", !brings(P.version, used, mac: true, bring: false, seeded: false, macApps: [true]).on)
check("the iPad app on a Mac keeps no word of the setup's and is not told apart", brings(nil, old, mac: true, onMac: true) == (true, nil))
check("used before: at the launch that passes them, never for one new, owed, put off or done", P.usedBefore(stored: nil, launch: launch(nil, old, mac: true))
      && !P.usedBefore(stored: nil, launch: launch(nil)) && !P.usedBefore(stored: P.owed, launch: launch(P.owed, used, mac: true))
      && !P.usedBefore(stored: P.version, launch: launch(P.version, used)) && !P.usedBefore(stored: P.later, launch: launch(P.later, used, mac: true)))

/// A person's whole story, from a phone without Sill: each step's opening, and what ends it.
func story(_ steps: [(link: Bool, page: SetupPage)]) -> (shown: [Bool], kept: Int?) {
    var kept: Int?, mac = false, keys: [String] = [], shown: [Bool] = []
    for step in steps {
        let l = launch(kept, keys, mac: mac)
        shown.append(l.shows)
        kept = l.write ?? kept
        if l.shows { kept = step.link ? P.gaveWay(asked: P.asked(at: step.page)) : P.version }
        if step.link { mac = true }
        keys = used
    }
    return (shown, kept)
}
check("a code first, then an ordinary opening, then others: shown there, once", story([(true, .welcome), (false, .welcome), (false, .welcome), (true, .welcome)]) == ([true, true, false, false], P.version))
check("two codes first: at the first ordinary opening after them", story([(true, .welcome), (true, .touch), (false, .welcome), (false, .welcome)]) == ([true, true, true, false], P.version))
check("done, then a code: never again", story([(false, .welcome), (true, .welcome), (false, .welcome)]) == ([true, false, false], P.version))
check("at the last page, then the code: never again", story([(true, .find), (false, .welcome)]) == ([true, false], P.version))

// What Find your Mac says.
check("no Mac: it looks, and iOS asks; put off before, iOS has asked", SetupFinds.of(macs: [], holdsSearch: true) == .asks && SetupFinds.of(macs: [], holdsSearch: false) == .looks)
check("a Mac this device is paired with is found, whatever the search does", [true, false].allSatisfy { SetupFinds.of(macs: ["Mac mini"], holdsSearch: $0) == .known(["Mac mini"]) }
      && SetupFinds.known(["Mac mini"]).knows && !SetupFinds.asks.knows && !SetupFinds.looks.knows)

// MARK: The pages

let seven: [SetupPage] = [.welcome, .touch, .keyboard, .sound, .icon, .camera, .find]
let six: [SetupPage] = [.welcome, .touch, .keyboard, .sound, .icon, .find]
check("without the desktop's, seven where the camera has a style and six elsewhere", P.pages(icon: true, camera: true, desktop: false, again: false) == seven
      && P.pages(icon: true, camera: false, desktop: false, again: false) == six)
let eight: [SetupPage] = [.welcome, .touch, .keyboard, .sound, .desktop, .icon, .camera, .find]
check("the Desktop page fifth of eight; seven where the camera has no style", P.desktopOffered && P.pages(icon: true, camera: true, again: false) == eight
      && P.pages(icon: true, camera: false, again: false) == eight.filter { $0 != .camera })
check("in a run from Settings too, where the Mac's switch can be turned", P.pages(icon: true, camera: true, desktop: true, again: true) == [.touch, .keyboard, .sound, .desktop, .icon, .camera]
      && P.pages(icon: true, camera: false, desktop: false, again: true) == [.touch, .keyboard, .sound, .icon])
check("which is Settings' own rule: a paired session, a Mac that has it and can make it, or has it on", P.desktopNow(on: false, paired: true, available: true) && P.desktopNow(on: false, paired: true, available: nil)
      && P.desktopNow(on: true, paired: true, available: false) && !P.desktopNow(on: false, paired: true, available: false)
      && !P.desktopNow(on: nil, paired: true, available: true) && !P.desktopNow(on: true, paired: false, available: true))
check("its answer is kept on this device", P.desktopKey == "Sill.setupDesktop")
check("from Settings: no Welcome, no Find your Mac", P.pages(icon: true, camera: true, again: true) == Array(eight.dropFirst().dropLast())
      && P.pages(icon: true, camera: false, again: true) == [.touch, .keyboard, .sound, .desktop, .icon])
check("no icon page where iOS cannot change it", P.pages(icon: false, camera: false, again: false) == [.welcome, .touch, .keyboard, .sound, .desktop, .find])
check("the pages change under a page that stays: it stays", seven.allSatisfy { P.settled($0, in: seven) == $0 } && P.settled(.find, in: six) == .find)
check("the camera's page goes under it: the icon's", P.settled(.camera, in: six) == .icon)
check("both go: the sound's", P.settled(.camera, in: [.welcome, .touch, .keyboard, .sound, .find]) == .sound)
check("Welcome in a run from Settings: its first", P.settled(.welcome, in: P.pages(icon: true, camera: false, again: true)) == .touch)

// MARK: Where each page starts

let fresh = SetupPicks(touch: nil, mac: nil, keyboard: nil, muted: false, desktop: nil, iconName: nil, camera: nil, again: false)
check("a new person starts on each page's first choice", fresh == SetupPicks() && fresh.touch == .direct && fresh.keyboardByItself && !fresh.muted
      && fresh.icon == .original && fresh.camera == CameraCorner.defaultStyle)
check("By Itself is selected at the start and nothing more: Sill's own default stays off, for who never sees the setup and for Not Now", !TextFieldKeyboard.defaultOn
      && !SetupPicks(touch: nil, mac: nil, keyboard: nil, muted: false, desktop: nil, iconName: nil, camera: nil, again: true).keyboardByItself)
check("quit after Continue on When I Ask: it is still picked", !SetupPicks(touch: nil, mac: nil, keyboard: false, muted: false, desktop: nil, iconName: nil, camera: nil, again: false).keyboardByItself)
let mine = SetupPicks(touch: "trackpad", mac: 2, keyboard: true, muted: true, desktop: nil, iconName: "AppIconHouseplant", camera: "ripples", again: true)
check("from Settings, on what is so now", mine.touch == .trackpad && mine.keyboardByItself && mine.muted && mine.icon == .houseplant && mine.camera == .ripples)
check("Native Touch chosen shows, whatever the Mac offers", [nil, 0, 1, 2].allSatisfy { SetupPicks(touch: "native", mac: $0, keyboard: nil, muted: false, desktop: nil, iconName: nil, camera: nil, again: true).touch == .native })
check("nothing chosen, with a Mac: what Touch Mode then is", [nil, 0, 1, 2].allSatisfy {
    SetupPicks(touch: nil, mac: $0, keyboard: nil, muted: false, desktop: nil, iconName: nil, camera: nil, again: true).touch == TouchMode.stored(nil, mac: $0) })
check("a word this build does not know: Direct Touch", SetupPicks(touch: "later", mac: 2, keyboard: nil, muted: false, desktop: nil, iconName: nil, camera: nil, again: false).touch == .direct)

// MARK: The buttons

/// The whole way with Continue on every page: what is stored, in order, and how it ends.
func through(_ pages: [SetupPage], _ picks: SetupPicks, again: Bool = false, _ press: (inout SetupRun) -> (SetupWrite?, SetupRun.Next)) -> (writes: [SetupWrite], end: SetupRun.Next, pages: [SetupPage]) {
    var run = SetupRun(page: pages[0], again: again, picks: SetupPicks()), writes: [SetupWrite] = [], seen = [pages[0]]
    run.picks = picks
    for _ in 0..<20 {
        let (write, next) = press(&run)
        if let write { writes.append(write) }
        guard case .page(let page) = next else { return (writes, next, seen) }
        run.go(to: page)
        seen.append(page)
    }
    return (writes, .over(done: false), seen)
}
var other = mine
other.keyboardByItself = false
let go = through(seven, other) { let w = $0.write; return (w, $0.confirmed(in: seven)) }
check("Continue on every page: each choice stored, once, in the pages' order",
      go.writes == [.touch(.trackpad), .keyboard(false), .mute(true), .icon(.houseplant), .camera(.ripples)] && go.pages == seven)
check("its last page starts the search, so iOS asks with the reason on screen", go.end == .search)
let start = through(six, SetupPicks()) { let w = $0.write; return (w, $0.confirmed(in: six)) }
var desk = SetupRun(page: .desktop, again: false, picks: SetupPicks())
check("the Desktop page: A Virtual Desktop at the start, and Continue keeps it for the Mac", SetupPicks().ownDesktop && fresh.ownDesktop && desk.write == .desktop(own: true) && desk.confirmed(in: eight) == .page(.icon))
desk.go(to: .desktop)
desk.picks.ownDesktop = false
check("Just Your Mac’s Screens is kept as well: a choice", desk.write == .desktop(own: false))
check("Not Now there takes the pick back", desk.declined(in: eight) == .page(.icon) && desk.picks.ownDesktop && desk.kept.ownDesktop)
check("quit after Continue: what was picked", !SetupPicks(touch: nil, mac: nil, keyboard: nil, muted: false, desktop: false, iconName: nil, camera: nil, again: false).ownDesktop
      && SetupPicks(touch: nil, mac: nil, keyboard: nil, muted: false, desktop: true, iconName: nil, camera: nil, again: false).ownDesktop)
check("Continue on what was there stores it too: a choice was made", start.writes == [.touch(.direct), .keyboard(true), .mute(false), .icon(.original)])
let five = P.pages(icon: true, camera: true, desktop: false, again: true)
// Set Up Sill Again's Desktop page: the switch of this session's Mac.
for on in [true, false] {
    var now = SetupRun(page: .desktop, again: true, picks: SetupPicks(touch: nil, mac: nil, keyboard: nil, muted: false, desktop: on, iconName: nil, camera: nil, again: true))
    let pages = P.pages(icon: true, camera: true, again: true)
    check("from Settings, a Mac's desktops \(on ? "with" : "without") a Virtual Desktop: the page starts so, and Continue on it changes nothing", now.picks.ownDesktop == on && now.write == nil && now.confirmed(in: pages) == .page(.icon))
    now.picks.ownDesktop = !on
    check("the other card picked: the Mac is told", now.write == .desktop(own: !on))
    _ = now.confirmed(in: pages)
    check("told once: Back and Continue change nothing more", now.write == nil)
}
let re = through(five, mine, again: true) { let w = $0.write; return (w, $0.confirmed(in: five)) }
check("from Settings the last page is the end, done", re.end == .over(done: true) && re.pages == five && re.writes.count == 5)
let no = through(Array(seven.dropFirst()), mine) { (nil, $0.declined(in: seven)) }
check("Not Now all the way: to the end, not done", no.end == .over(done: false) && no.pages == Array(seven.dropFirst()))
var run = SetupRun(page: .welcome, again: false, picks: SetupPicks())
check("Not Now on Welcome ends it", run.declined(in: seven) == .over(done: false))
check("Set Up Sill asks nothing and stores nothing", run.write == nil && run.confirmed(in: seven) == .page(.touch))
run.go(to: .touch)
run.picks.touch = .native
check("Not Now takes the pick back and goes on", run.declined(in: seven) == .page(.keyboard) && run.picks.touch == .direct && run.kept == SetupPicks())
run.picks.touch = .trackpad
run.go(to: .touch)
_ = run.confirmed(in: seven)
run.go(to: .touch)
run.picks.touch = .native
_ = run.declined(in: seven)
check("after Continue and Back, Not Now leaves what Continue stored", run.picks.touch == .trackpad && run.kept.touch == .trackpad)
for page in seven where page != .welcome && page != .find {
    var one = SetupRun(page: page, again: false, picks: SetupPicks())
    one.picks = other
    _ = one.declined(in: seven)
    var expected = other
    expected.take(page, from: SetupPicks())
    check("Not Now on \(page.rawValue): that page's pick alone is taken back", one.picks == expected && one.picks != other)
    one = SetupRun(page: page, again: false, picks: SetupPicks())
    one.picks = other
    _ = one.confirmed(in: seven)
    var kept = SetupPicks()
    kept.take(page, from: other)
    check("Continue on \(page.rawValue) keeps that page's alone", one.kept == kept && one.kept != SetupPicks())
}
check("Find your Mac stores nothing", SetupRun(page: .find, again: false, picks: mine).write == nil)
check("Back: the page before, none on the first", SetupRun(page: .welcome, again: false, picks: mine).back(in: seven) == nil
      && SetupRun(page: .touch, again: false, picks: mine).back(in: seven) == .welcome && SetupRun(page: .find, again: false, picks: mine).back(in: six) == .icon
      && SetupRun(page: .find, again: false, picks: mine).back(in: seven) == .camera && SetupRun(page: .touch, again: true, picks: mine).back(in: five) == nil)

// MARK: The words, as Noah approved them

typealias C = SetupCopy
let titles: [SetupPage: String] = [.welcome: "Welcome to Sill", .touch: "How do you want to touch your Mac?", .keyboard: "When should the keyboard come up?",
                                   .sound: "Play your Mac’s sound here?", .icon: "Choose Sill’s icon", .camera: "Pick a style around the camera", .find: "Find your Mac"]
for page in seven { check("\(page.rawValue)'s title", C.title(page, device: "iPhone") == titles[page]) }
for d in ["iPhone", "iPad"] {
    check("the desktop's on an \(d)", C.title(.desktop, device: d) == "Which desktop for this \(d)?" && C.body(.desktop, device: d) == "Single windows work either way."
          && C.desktop(own: true, device: d) == .init(name: "A Virtual Desktop", sentence: "An extra desktop, sized for this \(d). Your Mac’s screens don’t show it.",
                                                      note: "It shows first. Tap Desktop again for your Mac’s screens. All your devices can use it.")
          && C.desktop(own: false, device: d) == .init(name: "Just Your Mac’s Screens", sentence: "What’s on your Mac, made smaller to fit.", note: "Tap Desktop to see them.")
          && C.desktopWaits(again: false, knows: false) == "Your Mac takes this when you first connect.")
    check("with a Mac paired already, and from Settings, on an \(d)", C.desktopWaits(again: false, knows: true) == "Your Mac takes this when you next connect."
          && [true, false].allSatisfy { C.desktopWaits(again: true, knows: $0) == "Your Mac changes when you continue." }
          && C.desktop(own: true, device: d, first: false).note == "Tap Desktop to go between it and your Mac’s screens. All your devices can use it."
          && C.desktop(own: true, device: d, first: false).sentence == C.desktop(own: true, device: d).sentence && C.desktop(own: false, device: d, first: false) == C.desktop(own: false, device: d))
    let one = SetupFinds.known(["MacBook Pro"]), three = SetupFinds.known(["MacBook Pro", "Mac mini", "iMac"])
    check("a Mac found, on an \(d)", C.title(.find, device: d, finds: one) == "Sill found your Mac" && C.body(.find, device: d, finds: one) == "Tap it on the next screen to connect."
          && C.Mac.known(["MacBook Pro"], device: d) == ("MacBook Pro", "Paired with this \(d)."))
    check("and three, on an \(d)", C.title(.find, device: d, finds: three) == "Sill found your Macs" && C.body(.find, device: d, finds: three) == "Tap one on the next screen to connect."
          && C.Mac.known(["MacBook Pro", "Mac mini", "iMac"], device: d) == ("MacBook Pro", "And 2 more paired with this \(d)."))
    check("put off with no Mac, on an \(d): iOS has asked, so nothing says that it will", C.title(.find, device: d, finds: .looks) == "Find your Mac" && C.body(.find, device: d, finds: .looks) == "Sill looks for your Mac on your Wi‑Fi network.")
    check("the other pages say what they say, on an \(d)", SetupPage.allCases.filter { $0 != .find }.allSatisfy { C.title($0, device: d, finds: one) == C.title($0, device: d) && C.body($0, device: d, finds: one) == C.body($0, device: d) })
    check("a Mac that kept its own desktops, on an \(d)", C.Kept.title(mac: "MacBook Pro") == "MacBook Pro kept its own setting" && C.Kept.title(mac: "") == "Your Mac kept its own setting" && C.Kept.close == "Close"
          && C.Kept.body(device: d) == "Someone already chose the desktops there, so this \(d) has no extra one. To add it, turn on Virtual Desktop in Settings.")
    check("Welcome's words on an \(d)", C.body(.welcome, device: d) == "Your Mac’s windows, on this \(d). A few choices first. They take about a minute, and you can change each one later in Settings.")
    check("the sound's on an \(d)", C.sound(muted: false, device: d) == .init(name: "Play It Here", sentence: "You hear what you stream on this \(d).", note: "Your Mac keeps playing it too. Sound from your Mac is in beta.")
          && C.sound(muted: true, device: d) == .init(name: "Keep It Quiet", sentence: "Only your Mac plays it.", note: "This turns on Mute for this \(d) alone."))
    check("Settings' words on an \(d)", C.settingsFootnote(device: d) == "Short tours of Sill’s controls and Settings on this \(d), what’s new, and Sill’s first questions again."
          && C.settingsHint(device: d) == "Asks Sill’s first questions for this \(d) again.")
}
check("Find your Mac's", C.body(.find, device: "iPhone") == "Sill looks for your Mac on your Wi‑Fi network. iOS asks you to allow that next."
      && C.Mac.name == "Sill for Mac" && C.Mac.sentence == "Free at getsill.app. Your Mac needs it too." && C.Mac.send == "Send Link"
      && C.Mac.tour == "When your Mac’s picture first shows, a short tour points out the controls.")
check("and on an iPad it is iPadOS that asks", C.body(.find, device: "iPad") == "Sill looks for your Mac on your Wi‑Fi network. iPadOS asks you to allow that next.")
// Every sentence with a device in it, on an iPad: never its other device, never the other system's name.
do {
    let d = "iPad", picks = SetupPicks()
    var said = SetupPage.allCases.flatMap { [C.title($0, device: d), C.body($0, device: d) ?? "", C.picture($0, picks, device: d)] }
    said += [true, false].flatMap { [C.sound(muted: $0, device: d), C.desktop(own: $0, device: d), C.keyboard(byItself: $0)] }.flatMap { [$0.name, $0.sentence, $0.note] }
    said += C.touchOrder.map(C.touch).flatMap { [$0.name, $0.sentence, $0.note] } + AppIconChoice.allCases.map { C.iconNote($0).rest } + CameraCorner.order.map(C.cameraNote)
    said += [C.Mac.sentence, C.Mac.tour, C.Mac.known(["Mac mini"], device: d).sentence, C.Mac.known(["Mac mini", "iMac"], device: d).sentence, C.settingsHint(device: d), C.settingsFootnote(device: d)]
    let slips = said.filter { $0.contains("iPhone") || $0.contains("iOS") }
    check("no sentence of an iPad's setup says iPhone or iOS", slips.isEmpty, "\(slips)")
}
check("no words under the other titles", eight.filter { C.body($0, device: "iPad") != nil } == [.welcome, .desktop, .find])
check("the touch page's order", C.touchOrder == [.direct, .native, .trackpad] && Set(C.touchOrder) == Set(TouchMode.allCases))
check("Direct Touch: Noah's sentence, Recommended", C.touch(.direct) == .init(name: "Direct Touch", sentence: "Tap, drag, and pinch to zoom the entire screen. Three-finger gestures also supported.",
                                                                             badge: .recommended, note: "Drag to scroll. Touch and hold to right-click."))
check("Native Touch: Experimental, and where it is offered", C.touch(.native).badge == .experimental && C.touch(.native).sentence == "Uses Apple’s limited touchscreen APIs to allow pinching inside of apps. Where your Mac offers it."
      && C.touch(.native).note == "It needs macOS 27.3 or later on your Mac, and some apps don’t act on touches. Where your Mac doesn’t offer it, Sill uses Direct Touch.")
check("Trackpad", C.touch(.trackpad) == .init(name: "Trackpad", sentence: "The picture is your Mac’s trackpad.", note: "Drag to move the pointer and tap to click. Drag two fingers to scroll."))
check("the badges' words", C.Badge.recommended.title == "Recommended" && C.Badge.experimental.title == "Experimental")
check("the keyboard's", C.keyboard(byItself: true) == .init(name: "By Itself", sentence: "When you tap a text field on your Mac.", note: "It goes away when you leave the field. Not in Full Screen or with a keyboard connected.")
      && C.keyboard(byItself: false) == .init(name: "When I Ask", sentence: "You bring it up with the Keyboard button.", note: "The keyboard stays away until you ask for it."))
func iconLine(_ i: AppIconChoice) -> String { C.iconNote(i).name + C.iconNote(i).rest }
check("the icons' lines", iconLine(.original) == "Original. Sill’s own icon." && iconLine(.houseplant) == "Houseplant. Your Home Screen changes when you continue."
      && iconLine(.windowsill) == "Windowsill · by joannou. Your Home Screen changes when you continue."
      && AppIconChoice.allCases.allSatisfy { ($0.author != nil) == iconLine($0).contains(" · by ") })
check("the camera's lines", C.cameraNote(.none) == "Nothing is drawn around the camera." && C.cameraNote(.macBattery) == "Your Mac’s charge. It never moves. With a Mac that has no battery, Dots shows instead."
      && [CameraCorner.Style.ripples, .dots, .sunRays].allSatisfy { C.cameraNote($0) == "It moves only while your Mac’s picture is on screen, and stands still in Low Power Mode." && $0.moves })
check("the buttons", C.go(.welcome, last: false, again: false) == "Set Up Sill" && C.go(.touch, last: false, again: false) == "Continue" && C.go(.find, last: true, again: false) == "Continue"
      && C.go(.icon, last: true, again: true) == "Done" && C.go(.icon, last: false, again: true) == "Continue" && C.notNow == "Not Now" && C.back == "Back" && C.settingsTitle == "Set Up Sill Again")
check("VoiceOver's step, and a card's words", C.step(2, of: 7) == "Step 2 of 7" && C.touch(.trackpad).spoken == "Trackpad. The picture is your Mac’s trackpad."
      && C.touch(.direct).spoken == "Direct Touch, Recommended. Tap, drag, and pinch to zoom the entire screen. Three-finger gestures also supported.")
/// Every sentence there is, for what holds of all.
func sentences(_ d: String) -> [String] {
    var all = eight.map { C.title($0, device: d) } + eight.compactMap { C.body($0, device: d) } + [C.desktopWaits(again: false, knows: false), C.desktopWaits(again: false, knows: true), C.desktopWaits(again: true, knows: true), C.Kept.title(mac: ""), C.Kept.body(device: d),C.settingsTitle, C.settingsHint(device: d), C.settingsFootnote(device: d), C.Mac.sentence, C.Mac.tour, C.Mac.send]
    for c in C.touchOrder.map(C.touch) + [true, false].map(C.keyboard) + [true, false].map({ C.sound(muted: $0, device: d) }) + [true, false].map({ C.desktop(own: $0, device: d) }) { all += [c.name, c.sentence, c.note, c.spoken] }
    for macs in [["Mac mini"], ["Mac mini", "iMac"]] { all += [C.title(.find, device: d, finds: .known(macs)), C.body(.find, device: d, finds: .known(macs)) ?? "", C.Mac.known(macs, device: d).sentence] }
    all += [C.body(.find, device: d, finds: .looks) ?? "", C.desktop(own: true, device: d, first: false).note]
    all += AppIconChoice.allCases.map(iconLine) + CameraCorner.order.map(C.cameraNote)
    for page in eight {
        var picks = SetupPicks()
        all.append(C.picture(page, picks, device: d))
        for mode in TouchMode.allCases { picks.touch = mode; all.append(C.picture(page, picks, device: d)) }
        picks.keyboardByItself = false; picks.muted = true; picks.ownDesktop = false
        all.append(C.picture(page, picks, device: d))
    }
    return all
}
check("no straight apostrophe, no em dash, no version of Sill's", (sentences("iPhone") + sentences("iPad")).allSatisfy { !$0.contains("'") && !$0.contains("—") && !$0.contains("Sill 0") && !$0.contains("Sill 1") })
check("the desktop is never called a Virtual Display", (sentences("iPhone") + sentences("iPad")).allSatisfy { !$0.contains("Virtual Display") })
check("an iPad never reads iPhone, an iPhone never iPad but for the icon of that name", !sentences("iPad").contains { $0.contains("iPhone") }
      && !sentences("iPhone").contains { $0.contains("iPad") && !$0.contains("iPad Desktop") })
check("each picture says what is picked", {
    var a = SetupPicks(), b = SetupPicks()
    b.touch = .native; a.touch = .trackpad
    var k = SetupPicks(); k.keyboardByItself = false; k.muted = true
    var screens = SetupPicks(); screens.ownDesktop = false
    return Set([SetupPicks(), a, b].map { C.picture(.touch, $0, device: "iPad") }).count == 3 && C.picture(.keyboard, k, device: "iPad") != C.picture(.keyboard, SetupPicks(), device: "iPad")
        && C.picture(.sound, k, device: "iPad") != C.picture(.sound, SetupPicks(), device: "iPad")
        && C.picture(.desktop, screens, device: "iPad") != C.picture(.desktop, SetupPicks(), device: "iPad")
}())

// MARK: Where it goes

typealias L = SetupLayout
struct Screen { let name: String; let size: CGSize; let safe: L.Safe; var pose = DuoPosture.Pose.unknown; var fold: CGRect? = nil; let kind: L.Kind }
func phone(_ w: CGFloat, _ h: CGFloat, top: CGFloat = 59, bottom: CGFloat = 34) -> [Screen] {
    [Screen(name: "iPhone \(Int(w))×\(Int(h))", size: CGSize(width: w, height: h), safe: .init(top: top, bottom: bottom), kind: .phone),
     Screen(name: "iPhone \(Int(h))×\(Int(w)) on its side", size: CGSize(width: h, height: w), safe: .init(leading: bottom > 0 ? top : 0, bottom: bottom > 0 ? 21 : 0, trailing: bottom > 0 ? top : 0), kind: .side)]
}
let flat = CGSize(width: 951, height: 669), standing = CGSize(width: 669, height: 951)
var screens = phone(390, 844, top: 47) + phone(393, 852) + phone(402, 874, top: 62) + phone(420, 912, top: 68) + phone(430, 932) + phone(440, 956, top: 62) + phone(375, 667, top: 20, bottom: 0) + phone(375, 812, top: 50)
screens += [
    Screen(name: "Duo closed", size: CGSize(width: 466, height: 678), safe: .init(bottom: 34, trailing: 84), pose: .closedUpright, kind: .cover),
    Screen(name: "Duo closed, right to left", size: CGSize(width: 466, height: 678), safe: .init(leading: 84, bottom: 34), pose: .closedUpright, kind: .cover),
    Screen(name: "Duo closed on its side", size: CGSize(width: 678, height: 466), safe: .init(leading: 84, bottom: 34), pose: .closedSide, kind: .side),
    Screen(name: "Duo closed on its other side", size: CGSize(width: 678, height: 466), safe: .init(bottom: 34, trailing: 84), pose: .closedSide, kind: .side),
    Screen(name: "Duo open", size: flat, safe: .init(bottom: 34), pose: .flatLandscape, fold: DuoPosture.standInFold(flat), kind: .book),
    Screen(name: "Duo open with the status bar's strip", size: flat, safe: .init(bottom: 34, trailing: 84), pose: .flatLandscape, fold: DuoPosture.standInFold(flat), kind: .book),
    Screen(name: "Duo as a book", size: flat, safe: .init(bottom: 34), pose: .book, fold: DuoPosture.standInFold(flat), kind: .book),
    Screen(name: "Duo as a laptop", size: standing, safe: .init(bottom: 34), pose: .laptop, fold: DuoPosture.standInFold(standing), kind: .tall),
    Screen(name: "Duo open upright", size: standing, safe: .init(top: 82, bottom: 34), pose: .flatPortrait, fold: DuoPosture.standInFold(standing), kind: .tall)]
for (w, h) in [(744.0, 1133.0), (820, 1180), (834, 1210), (1032, 1376)] {
    screens += [Screen(name: "iPad \(Int(w))×\(Int(h))", size: CGSize(width: w, height: h), safe: .init(top: 32, bottom: 20), kind: .tall),
                Screen(name: "iPad \(Int(h))×\(Int(w)) on its side", size: CGSize(width: h, height: w), safe: .init(top: 32, bottom: 20), kind: .book)]
}
for (w, h, kind) in [(375.0, 1133.0, L.Kind.phone), (507, 744, .phone), (590, 820, .phone), (639, 744, .tall), (694, 834, .tall), (500, 480, .phone), (700, 500, .side), (320, 568, .phone), (560, 400, .phone), (620, 400, .side)] {
    screens.append(Screen(name: "window \(Int(w))×\(Int(h))", size: CGSize(width: w, height: h), safe: .init(top: 32, bottom: 20), kind: kind))
}
for s in screens {
    let l = L(size: s.size, safe: s.safe, pose: s.pose, fold: s.fold), all = CGRect(origin: .zero, size: s.size)
    let parts = [l.top, l.column] + (l.picture.map { [$0] } ?? [])
    check("\(s.name): \(s.kind.rawValue)", l.kind == s.kind, l.kind.rawValue)
    check("\(s.name): everything on the screen, and of a size", parts.allSatisfy { all.contains($0) && $0.width >= 200 && $0.height >= 44 }, "\(parts)")
    check("\(s.name): nothing over anything else", !l.top.intersects(l.column) && l.picture.map { !$0.intersects(l.column) && !$0.intersects(l.top) } ?? true, "\(parts)")
    check("\(s.name): clear of what iOS keeps at the top", parts.allSatisfy { $0.minY >= s.safe.top || l.kind == .side })
    check("\(s.name): the picture shares the column of a narrow screen and of one that stands flat", (l.picture == nil) == (l.kind == .phone || l.kind == .cover || l.kind == .tall && s.pose != .laptop))
    if let fold = s.fold, s.pose != .flatPortrait { check("\(s.name): nothing on the fold", parts.allSatisfy { !$0.intersects(fold) }, "\(parts)") }
    check("\(s.name): a split where it stands flat and wide alone, at the middle, with the picture's own half as wide as before", (l.split != nil) == (l.kind == .tall && s.pose != .laptop)
          && l.split.map { abs(l.column.minY + $0 - 28 - s.size.height / 2) < 0.5 && abs(l.column.width + 2 * l.pictureOver - (s.size.width - 96)) < 0.5 } ?? (l.pictureOver == 0))
    if l.picture == nil { check("\(s.name): nothing of the picture is cut at the sides of what scrolls", l.column.minX - l.spills <= min(48, l.column.minX + l.pictureLeading - l.pictureOver) - 12 && l.column.maxX + l.spills >= s.size.width - 48 + 12) }
    if s.kind != .cover { check("\(s.name): the words clear of the sides iOS keeps", l.column.minX >= s.safe.leading && l.column.maxX <= s.size.width - s.safe.trailing && l.top.maxX <= s.size.width - s.safe.trailing) }
}
let cover = L(size: CGSize(width: 466, height: 678), safe: .init(bottom: 34, trailing: 84), pose: .closedUpright)
let camera = CGRect(x: 384, y: 0, width: 82, height: SetupLayout.pillEnd)
check("the cover: Back, the marks and the picture beside the camera, the words under it, as wide as the screen", !cover.top.intersects(camera) && cover.column.maxX - cover.pictureTrailing <= camera.minX
      && cover.column.minY + cover.wordsFrom >= camera.maxY && cover.column.width == 418 && cover.pictureLeading == 0)
let mirrored = L(size: CGSize(width: 466, height: 678), safe: .init(leading: 84, bottom: 34), pose: .closedUpright)
check("the cover, the camera at the leading edge: the other way round", mirrored.top.minX == 98 && mirrored.pictureLeading == 74 && mirrored.pictureTrailing == 0 && mirrored.wordsFrom == cover.wordsFrom)
check("elsewhere the words may start at the top", L(size: CGSize(width: 390, height: 844), safe: .init(top: 47, bottom: 34)).wordsFrom == 0)
let side = L(size: CGSize(width: 678, height: 466), safe: .init(leading: 84, bottom: 34), pose: .closedSide)
check("the cover on its side: the picture beside the camera, in its middle", side.picture!.minX >= 84)
check("Not Now beside the button where the screen is short or wide", screens.allSatisfy { s in
    let l = L(size: s.size, safe: s.safe, pose: s.pose, fold: s.fold)
    return l.beside == (l.kind == .tall || l.kind == .side || (l.kind != .book && s.size.height < 760)) && l.short == ((l.kind == .phone || l.kind == .cover) && s.size.height < 760)
})
check("the names alone on a low screen", screens.allSatisfy { let l = L(size: $0.size, safe: $0.safe, pose: $0.pose, fold: $0.fold); return l.sentences == (l.kind != .side) && l.buttonHeight == (l.kind == .side ? 44 : 54) })
check("four icons to a row, six on a wide low page, each a fingertip at the least", screens.allSatisfy { s in
    let l = L(size: s.size, safe: s.safe, pose: s.pose, fold: s.fold), n = CGFloat(l.iconsAcross)
    return (l.iconsAcross == 6) == ((l.kind == .tall || l.kind == .side || l.kind == .phone && s.size.width > s.size.height) && l.column.width >= 320) && (l.iconsAcross == 6 || l.iconsAcross == 4) && (l.column.width - 10 * (n - 1)) / n >= 44
})
check("the title's sizes", L(size: CGSize(width: 390, height: 844), safe: .init()).titleSize == 34 && cover.titleSize == 30 && side.titleSize == 25
      && L(size: flat, safe: .init()).titleSize == 38 && L(size: standing, safe: .init()).titleSize == 36)
check("the picture: what the words leave, or none", L.pictureHeight(room: 600, words: 400) == 200 && L.pictureHeight(room: 600, words: 536) == 64 && L.pictureHeight(room: 600, words: 537) == 0 && L.pictureHeight(room: 600, words: 900) == 0)
// "For the duo in portrait open, you shouldn't have to scroll" (Noah, 2026-12-26): flat, the words keep to their half while they fit it, in
// its middle; longer ones start higher, up to the whole column, and the picture is what is above them. Which text is how tall only the
// screen knows: next/first-run-build/scratch/measure asks it for every page (docs/first-run-setup-plan.md).
func parts(_ room: CGFloat, _ words: CGFloat, _ split: CGFloat?) -> [CGFloat] { let p = L.parts(room: room, words: words, split: split); return [p.picture, p.words] }
check("in their half's middle, the picture its own half", parts(700, 200, 400) == [348, 450] && parts(700, 300, 400) == [348, 400])
check("taller than it: as low as they go, a smaller picture above", parts(700, 400, 400) == [274, 300] && parts(700, 301, 400) == [373, 399])
check("no picture smaller than a thumb, and never above the column", parts(700, 611, 400) == [0, 89] && parts(700, 610, 400) == [64, 90] && parts(700, 900, 400) == [0, 0])
check("sharing a narrow column: what the words leave", parts(600, 400, nil) == [200, 200] && parts(600, 900, nil) == [0, 0])
check("the Duo open upright: the whole column over the buttons, nearly twice the laptop pose's half", {
    let flat = L(size: standing, safe: .init(top: 82, bottom: 34), pose: .flatPortrait, fold: DuoPosture.standInFold(standing)), laptop = L(size: standing, safe: .init(bottom: 34), pose: .laptop, fold: DuoPosture.standInFold(standing))
    return flat.room(stacked: false) > 600 && laptop.room(stacked: false) < 360
}())
typealias F = SetupLayout.Fit
check("a page says as much as fits: as drawn, smaller, the names alone with the picked one's sentence under them, the names alone", F.allCases == [.full, .snug, .brief, .least]
      && F.allCases.map(\.sentences) == [true, true, false, false] && F.allCases.map(\.note) == [true, true, true, false] && F.allCases.map(\.tight) == [false, true, true, true] && F.full.title == 1
      && zip(F.allCases, F.allCases.dropFirst()).allSatisfy { $0.title >= $1.title })
check("with larger text it keeps every sentence and scrolls", F.scrolls == [.full, .snug] && F.scrolls.allSatisfy { $0.sentences && $0.note })
check("the picked one's sentence is never lost to a low screen but the lowest", C.touch(.native).line(whole: true) == C.touch(.native).sentence + " " + C.touch(.native).note && C.touch(.native).line(whole: false) == C.touch(.native).note)
// Nothing is cut off at the bottom of an iPhone held upright (Noah, 2026-12-26): the buttons are kept whole on the screen, with the
// largest text too, and the words have room to be read and scrolled above them.
let smallest = Screen(name: "iPhone SE, Display Zoom", size: CGSize(width: 320, height: 568), safe: .init(top: 20), kind: .phone)
for s in screens + [smallest] where s.kind == .phone && s.size.height > s.size.width || s.kind == .cover {
    let l = L(size: s.size, safe: s.safe, pose: s.pose, fold: s.fold)
    for stacked in [!l.beside, true] {
        let foot = l.foot(stacked: stacked), room = l.room(stacked: stacked)
        check("\(s.name)\(stacked ? ", the buttons one over the other" : ""): both buttons whole above the bottom, the words' room over them",
              foot >= (stacked ? 98 : 54) && room + foot + L.footGap <= l.column.height + 0.01 && l.column.maxY <= s.size.height - (s.safe.bottom > 0 ? 14 : 0) && room >= 260, "foot \(foot), room \(room)")
    }
}
// Their foot by the mockup: four points into the home bar's room, twenty above the edge of an iPhone with a Home button. Over the
// stream the page is told the home bar's room (rules.py): without it the buttons stood ten points lower than in the first run.
for s in screens where s.kind == .phone && s.size.height > s.size.width && s.name.hasPrefix("iPhone") {
    let l = L(size: s.size, safe: s.safe, pose: s.pose, fold: s.fold)
    check("\(s.name): the buttons end where the mockup has them", s.size.height - l.column.maxY == (s.safe.bottom > 0 ? 30 : 20), "\(s.size.height - l.column.maxY)")
}

// MARK: The device in the pictures: the one in the hand

typealias D = SetupDevice
extension SetupDevice {
    static let island = iPhone(.island, .upright), notch = iPhone(.notch, .upright), home = iPhone(.home, .upright), islandSide = iPhone(.island, .topLeft), notchSide = iPhone(.notch, .topLeft), homeSide = iPhone(.home, .topLeft)
    /// Neither of an iPhone's or an iPad's cases.
    var duo: Bool { switch self { case .iPhone, .iPad: return false; default: return true } }
}
/// The hand that holds an iPad of so many points, two pixels each.
func holding(_ size: CGSize, model: String = "") -> D.Hand { .init(model: model, pixels: CGSize(width: 2 * size.width, height: 2 * size.height), hold: size.width > size.height ? .topLeft : .upright) }
func drawn(_ s: Screen) -> D { L(size: s.size, safe: s.safe, pose: s.pose, fold: s.fold, pad: s.name.hasPrefix("iPad"), hand: holding(s.size)).device }
let hand: [(String, D)] = [("iPhone 393×852", .island), ("iPhone 852×393 on its side", .islandSide), ("iPhone 402×874", .island), ("iPhone 874×402 on its side", .islandSide), ("iPhone 420×912", .island), ("iPhone 440×956", .island),
                           ("iPhone 390×844", .notch), ("iPhone 844×390 on its side", .notchSide), ("iPhone 375×812", .notch), ("iPhone 375×667", .home), ("iPhone 667×375 on its side", .homeSide), ("Duo closed", .cover),
                           ("Duo closed, right to left", .cover), ("Duo closed on its side", .coverSide), ("Duo closed on its other side", .coverSideHingeUp), ("Duo open", .open), ("Duo open with the status bar's strip", .open),
                           ("Duo as a book", .book), ("Duo as a laptop", .laptop), ("Duo open upright", .openUpright), ("iPad 744×1133", .iPad(.mini, .upright)), ("iPad 1133×744 on its side", .iPad(.mini, .topLeft)),
                           ("iPad 820×1180", .iPad(.eleven, .upright)), ("iPad 834×1210", .iPad(.elevenPro, .upright)), ("iPad 1376×1032 on its side", .iPad(.thirteenPro, .topLeft)), ("iPad 1032×1376", .iPad(.thirteenPro, .upright))]
for (name, device) in hand {
    guard let s = screens.first(where: { $0.name == name }) else { check("a screen named \(name)", false); continue }
    check("\(name): drawn as itself", drawn(s) == device, "\(drawn(s))")
}
check("a narrow window of an iPad held sideways: the iPad as it is held", D.of(size: CGSize(width: 507, height: 744), safe: .init(top: 32, bottom: 20), pose: .unknown, pad: true, hand: holding(CGSize(width: 1133, height: 744))) == .iPad(.mini, .topLeft)
      && D.of(size: CGSize(width: 1133, height: 500), safe: .init(top: 32), pose: .unknown, pad: true, hand: holding(CGSize(width: 744, height: 1133))) == .iPad(.mini, .upright))
func isPad(_ w: CGFloat, _ h: CGFloat, _ model: String, _ pad: D.Pad) -> Bool { D.pad(.init(model: model, pixels: CGSize(width: w, height: h))) == pad && D.pad(.init(model: model, pixels: CGSize(width: h, height: w))) == pad }
check("each iPad by its screen's own pixels, either way", isPad(1488, 2266, "iPad16,2", .mini) && isPad(1512, 2316, "", .mini) && isPad(1640, 2360, "iPad15,7", .eleven) && isPad(1640, 2360, "iPad16,9", .eleven) && isPad(1668, 2388, "iPad14,3", .eleven)
      && isPad(1668, 2420, "iPad17,2", .elevenPro) && isPad(2048, 2732, "iPad16,11", .thirteen) && isPad(2064, 2752, "iPad17,4", .thirteenPro))
check("the iPads with a Home button, the 12.9-inch one of 2017 among them", isPad(1536, 2048, "iPad11,1", .home) && isPad(1620, 2160, "iPad12,2", .home) && isPad(1668, 2224, "iPad11,3", .home) && isPad(2048, 2732, "iPad7,1", .home))
check("an iPad of later years: the nearest one", isPad(1660, 2430, "iPad21,1", .elevenPro) && isPad(2070, 2760, "", .thirteenPro) && D.pad(.init()) == .mini)
func notched(_ model: String, _ hold: D.Hold = .upright) -> D { hold == .upright ? D.of(size: CGSize(width: 390, height: 844), safe: .init(top: 47, bottom: 34), pose: .unknown, pad: false, hand: .init(model: model))
    : D.of(size: CGSize(width: 844, height: 390), safe: .init(leading: 47, bottom: 21, trailing: 47), pose: .unknown, pad: false, hand: .init(model: model, hold: hold)) }
check("the wide notch up to the iPhone 12, the narrow one since", ["iPhone11,8", "iPhone12,1", "iPhone13,2", "iPhone13,2 simulator"].allSatisfy { notched($0) == .iPhone(.wideNotch, .upright) } && ["iPhone14,5", "iPhone14,7", "iPhone17,5", "iPhone18,5", ""].allSatisfy { notched($0) == .notch })
check("an iPhone on its side has its top where it is held", notched("iPhone14,5", .topLeft) == .notchSide && notched("iPhone14,5", .topRight) == .iPhone(.notch, .topRight) && notched("iPhone14,5", .upright) == .notch)
for d in D.allCases {
    let f = d.face, screen = CGRect(origin: .zero, size: f.screen), cells = f.rows.flatMap { r in r.cells.map { CGRect(x: $0.x, y: r.y, width: $0.width, height: r.height) } }
    let parts = [f.picture] + cells + (f.trackpad.map { [$0] } ?? [])
    check("\(d): all of Sill's screen on its screen, nothing over another", parts.allSatisfy { screen.contains($0) } && !parts.indices.contains { i in parts.indices.contains { $0 > i && parts[$0].intersects(parts[i]) } }, "\(parts)")
    check("\(d): the Desktop button is one of its buttons, never the first (Apps)", f.rows.indices.contains(f.desktop.row) && f.rows[f.desktop.row].cells.indices.contains(f.desktop.cell) && f.desktop.cell > 0)
    check("\(d): held as it is", (f.screen.width > f.screen.height) == { switch d { case .iPhone(_, let hold), .iPad(_, let hold): return hold != .upright; case .coverSide, .coverSideHingeUp, .open, .book: return true; default: return false } }())
    // Where it stands: whole on each picture's grid, clear of the Mac, larger than a thumbnail.
    let grid = CGRect(x: 0, y: 0, width: 360, height: 240), (beside, mac, m) = d.besideMac, macRect = CGRect(x: mac.x, y: mac.y, width: D.macSize.width * m, height: D.macSize.height * m)
    check("\(d): beside the Mac, whole and clear of it", grid.contains(beside.bounds) && grid.contains(macRect) && beside.bounds.minX - macRect.maxX >= 8 && beside.bounds.height >= 80, "\(beside.bounds) \(macRect)")
    check("\(d): its picture and trackpad inside it", beside.bounds.contains(beside.picture) && beside.trackpad.map { beside.bounds.contains($0) } ?? (f.trackpad == nil) && beside.bounds.contains(beside.middle))
    let own = d.ownDesktop, s = min(1, 74 / own.height)
    check("\(d): a desktop of its picture's shape, clear of the device", abs(own.width / own.height - f.picture.width / f.picture.height) < 0.001 && min(84, beside.bounds.minX - 28 - own.width * s) >= 14, "\(own)")
    check("\(d): looks for the Mac left of it", grid.contains(d.looking.bounds) && d.looking.bounds.maxX + 12 < 216)
    let (w, turn) = d.welcome, a = abs(turn) * .pi / 180, b = w.bounds
    let across = b.width * cos(a) + b.height * sin(a), down = b.height * cos(a) + b.width * sin(a)
    check("\(d): on Welcome whole at the right, its foot on the reflection's line", b.midX - across / 2 >= 90 && abs(b.midX + across / 2 - 352) < 0.5 && abs(b.midY + down / 2 - 312) < 0.5 && b.midY - down / 2 >= 60, "\(b) \(turn)")
}
check("the laptop's lower half lies towards you: as wide at the fold as the upper, wider at the front", D.Face.bend(0, D.Face.fold) == CGPoint(x: 0, y: D.Face.fold) && D.Face.bend(0, 951).x < -50 && D.Face.bend(669, 951).x > 720 && D.Face.bend(0, 951).y < 951)

// MARK: The iPhone Duo's own shape (Noah, 2026-12-27: "The duo has one edge that's squared and one edge that's rounded")

/// Which corners of `path` are there within `inset` of `rect`'s: top left, top right, bottom right, bottom left.
func square(_ path: CGPath, _ rect: CGRect, _ inset: CGFloat) -> [Bool] {
    let r = rect.insetBy(dx: inset, dy: inset)
    return [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)].map { path.contains($0) }
}
func part(_ b: DeviceBody, _ kind: DeviceBody.Part.Kind) -> CGPath { b.parts.first { $0.kind == kind }!.path }
let closed: [(D, DeviceBody.Side, [Bool])] = [(.cover, .left, [true, false, false, true]), (.coverSide, .bottom, [false, false, true, true]), (.coverSideHingeUp, .top, [true, true, false, false])]
for (d, hinge, corners) in closed {
    let b = d.face.body, all = CGRect(origin: .zero, size: b.screen), spine = b.spine!, lens = b.lens!
    check("\(d): square where the hinge is, round where it opens: the frame, the front and the screen", b == .closed(hinge: hinge) && b.screen == d.face.screen
          && square(part(b, .shell), b.shellRect, 4) == corners && square(part(b, .front), b.frontRect, 8) == corners && square(b.glassPath, all, 10) == corners,
          "\(square(part(b, .shell), b.shellRect, 4)) \(square(b.glassPath, all, 10))")
    let beside: Bool, far: Bool
    switch hinge {
    case .left: (beside, far) = (spine.maxX == b.shellRect.minX, lens.midX > all.midX)
    case .bottom: (beside, far) = (spine.minY == b.shellRect.maxY, lens.midY < all.midY)
    case .right: (beside, far) = (spine.minX == b.shellRect.maxX, lens.midX < all.midX)
    case .top: (beside, far) = (spine.maxY == b.shellRect.minY, lens.midY > all.midY)
    }
    check("\(d): the hinge's spine along the square side, the camera on the far one", beside && far && d.face.parts.contains { $0.kind == .spine } && b.whole == b.shellRect.union(spine))
}
func near(_ a: CGRect, _ b: CGRect) -> Bool { abs(a.minX - b.minX) < 0.2 && abs(a.minY - b.minY) < 0.2 && abs(a.width - b.width) < 0.2 && abs(a.height - b.height) < 0.2 }
check("the drawn camera is where iOS says the cover's is", [D.cover, .coverSide].allSatisfy { near($0.face.body.lens!, DuoPosture.standInOcclusions($0.face.screen, boxBottom: nil)![0]) }
      && near(D.coverSideHingeUp.face.body.lens!, CGRect(x: 611.7, y: 399.7, width: 37, height: 37)))
for d in [D.open, .book, .openUpright, .laptop] {
    let b = d.face.body
    check("\(d): the open Duo, its four corners round alike, the hinge's line in its frame", b == .open(sideways: b.screen.width > b.screen.height) && b.screen == d.face.screen && b.spine == nil && b.lens == nil && b.seams.count == 2
          && square(part(b, .shell), b.shellRect, 12) == [false, false, false, false] && square(b.glassPath, CGRect(origin: .zero, size: b.screen), 10) == [false, false, false, false])
}
check("the buttons and the seams stand on the frame's edge", (closed.map(\.0) + [D.open, .openUpright]).allSatisfy { d in let b = d.face.body
    return b.buttons.count == 3 && (b.buttons + b.seams).allSatisfy { $0.intersects(b.shellRect) && !$0.insetBy(dx: 0.5, dy: 0.5).intersects(CGRect(origin: .zero, size: b.screen)) } && b.buttons.allSatisfy { !b.shellRect.contains($0) } })
check("a half open one is two halves, each turned to you", [D.book, .laptop].allSatisfy { $0.face.glass.count == 2 && $0.face.parts.filter { $0.kind == .shell }.count == 2 } && D.open.face.glass.count == 1
      && D.Face.leaf(0, 0).y < -10 && D.Face.leaf(0, 669).y > 679 && D.Face.leaf(0, 0).x > 20 && abs(D.Face.leaf(951, 0).x + D.Face.leaf(0, 0).x - 951) < 0.01 && D.Face.leaf(D.Face.fold, 100) == CGPoint(x: D.Face.fold, y: 100))
for d in D.allCases {
    let f = d.face, seen = f.parts.reduce(CGRect.null) { $0.union($1.path.boundingBoxOfPath) }
    check("\(d): its size counts all that is drawn of it, but the buttons' 3 points", f.whole.insetBy(dx: -3.6, dy: -3.6).contains(seen), "\(f.whole) \(seen)")
}

// MARK: An iPhone's and an iPad's own shape (Noah, 2026-12-27: "Make sure you look at all of the other device types and ensure that they are accurate as well.")

/// What Apple says of a model each drawing stands for: millimetres and pixels to the inch; then its screen's corner in the Simulator.
let apple: [(name: String, body: DeviceBody, width: CGFloat, height: CGFloat, points: CGFloat, corner: CGFloat)] = [
    ("iPhone 17", .iPhone(.island), 71.5, 149.6, 460.0 / 3, 62), ("iPhone 14", .iPhone(.notch), 71.5, 146.7, 460.0 / 3, 47), ("iPhone 12", .iPhone(.wideNotch), 71.5, 146.7, 460.0 / 3, 47),
    ("iPhone SE", .iPhone(.home), 67.3, 138.4, 163, 0), ("iPad mini", .iPad(.mini), 134.8, 195.4, 163, 21.5), ("iPad Air 11-inch", .iPad(.eleven), 178.5, 247.6, 132, 18),
    ("iPad Pro 11-inch", .iPad(.elevenPro), 177.5, 249.7, 132, 30), ("iPad Air 13-inch", .iPad(.thirteen), 214.9, 280.6, 132, 18), ("iPad Pro 13-inch", .iPad(.thirteenPro), 215.5, 281.6, 132, 30),
    ("iPad with a Home button", .iPad(.home), 174.1, 250.6, 132, 0)]
for m in apple {
    let b = m.body, w = m.width / 25.4 * m.points, h = m.height / 25.4 * m.points
    check("\(m.name): as wide and as high round its screen as the real one, to 2 points", abs(b.whole.width - w) <= 2 && abs(b.whole.height - h) <= 2, "\(b.whole.size), Apple's \(w) by \(h)")
    check("\(m.name): its screen's corners, four alike, in a rounder frame", b.glass == .init(topLeft: m.corner, topRight: m.corner, bottomRight: m.corner, bottomLeft: m.corner) && b.shell.topLeft > m.corner
          && Set([b.shell.topLeft, b.shell.topRight, b.shell.bottomRight, b.shell.bottomLeft]).count == 1 && b.spine == nil && b.seams.isEmpty && b.lens == nil)
}
let alone = DeviceBody.iPhone(.home)
check("an island, a notch or a Home button: one of them, on its own iPhone", D.Phone.allCases.allSatisfy { p in let b = DeviceBody.iPhone(p)
    return (b.island != nil) == (p == .island) && (b.notch != nil) == (p == .notch || p == .wideNotch) && (b.home != nil) == (p == .home) && (b.slot != nil) == (p == .home) })
check("only the iPads that have one have a Home button", D.Pad.allCases.allSatisfy { p in let b = DeviceBody.iPad(p); return (b.home != nil) == (p == .home) && b.island == nil && b.notch == nil && b.eye != nil })
check("the island as iOS reports an iPhone 17's: in the middle, 14 from the top", DeviceBody.iPhone(.island).island.map { abs($0.midX - 201) < 0.01 && $0.minY == 14 && $0.width == 125.4 && $0.height == 36.7 } ?? false)
let narrow = DeviceBody.iPhone(.notch).notch!.boundingBoxOfPath, wider = DeviceBody.iPhone(.wideNotch).notch!.boundingBoxOfPath
check("the notch from the screen's top edge, in its middle, the older one wider", narrow.minY == 0 && wider.minY == 0 && abs(narrow.midX - 195) < 0.01 && abs(wider.midX - 195) < 0.01 && abs(narrow.width - 176) < 0.01 && abs(wider.width - 222) < 0.01 && narrow.maxY == 34 && wider.maxY == 32)
check("a Home button's iPhone: beyond the screen, the slot on the far side", alone.home!.minY > 667 && alone.home!.maxY < alone.shellRect.maxY && alone.home!.midX == 187.5 && alone.slot!.maxY < 0 && alone.shellRect.contains(alone.slot!))
/// How many buttons stand out of the left, the right and the top edge.
func edges(_ b: DeviceBody) -> [Int] { [b.buttons.filter { $0.minX < b.shellRect.minX }.count, b.buttons.filter { $0.maxX > b.shellRect.maxX }.count, b.buttons.filter { $0.minY < b.shellRect.minY }.count, b.buttons.filter { $0.maxY > b.shellRect.maxY }.count] }
check("an iPhone's buttons: three at the left, one at the right", D.Phone.allCases.allSatisfy { edges(.iPhone($0)) == [3, 1, 0, 0] })
check("an iPad's: two at the right and one on top; the mini's all on top", D.Pad.allCases.allSatisfy { edges(.iPad($0)) == ($0 == .mini ? [0, 0, 3, 0] : [0, 2, 1, 0]) })
for d in D.allCases where !d.duo {
    let b = d.face.body, up: DeviceBody, hold: D.Hold
    switch d { case .iPhone(let p, let h): (up, hold) = (.iPhone(p), h); case .iPad(let p, let h): (up, hold) = (.iPad(p), h); default: continue }
    let e = edges(up)
    check("\(d): the same device, turned as it is held", b == up.held(hold) && edges(b) == (hold == .upright ? e : hold == .topLeft ? [e[2], e[3], e[1], e[0]] : [e[3], e[2], e[0], e[1]]), "\(edges(b))")
    let top = b.island ?? b.notch?.boundingBoxOfPath ?? b.home.map { CGRect(x: b.screen.width - $0.maxX, y: b.screen.height - $0.maxY, width: $0.width, height: $0.height) }
    if let top { check("\(d): its top where it is held", hold == .upright ? top.midY < 60 : hold == .topLeft ? top.midX < 60 : top.midX > b.screen.width - 60) }
    check("\(d): nothing of Sill's under its island or notch, its round corners taken in", (b.island ?? b.notch?.boundingBoxOfPath).map { cut in !d.face.picture.intersects(cut) && !d.face.rows.contains { r in r.cells.contains { CGRect(x: $0.x, y: r.y, width: $0.width, height: r.height).intersects(cut) } } } ?? true)
    check("\(d): the Home button, the slot and the camera are drawn, on the front beside the screen", [b.home, b.slot, b.eye].compactMap { $0 }.allSatisfy { b.frontRect.contains($0) && !$0.intersects(CGRect(origin: .zero, size: b.screen)) }
          && d.face.parts.filter { [.home, .slot, .eye].contains($0.kind) }.count == [b.home, b.slot, b.eye].compactMap { $0 }.count)
}
check("a larger iPad shows more windows beside the same buttons", D.iPad(.thirteenPro, .topLeft).face.rows[0].cells.count > D.iPad(.mini, .topLeft).face.rows[0].cells.count && D.iPad(.thirteen, .upright).face.rows[0].cells.count > D.iPad(.mini, .upright).face.rows[0].cells.count)

// MARK: Around the camera: the app's own style where the app puts it, both ways

let duo = SetupCamera.duo!
check("the Duo closed, upright and on its side", duo.upright.device == .cover && duo.sideways.device == .coverSide && [D.cover, .coverSide, .coverSideHingeUp, .open, .book, .openUpright, .laptop].allSatisfy { SetupCamera.of($0) == duo })
check("upright: a halo round iOS's pill down to the picture's bottom, the words under it", duo.upright.place.pill != nil && abs(duo.upright.place.area.maxY - D.cover.face.picture.maxY) < 0.01 && duo.upright.place.area.minX == 384 && duo.upright.place.words != nil)
check("on its side: round the lens, down to the bar's bottom", duo.sideways.place.pill == nil && duo.sideways.place.area == CGRect(x: 0, y: 0, width: 84, height: D.coverSide.face.picture.minY))
let isle = SetupCamera.island!
check("an iPhone with an island, upright and on its side", isle.upright.device == .island && isle.sideways.device == .islandSide && [D.island, .islandSide].allSatisfy { SetupCamera.of($0) == isle })
check("upright: the band round the island down to the picture, no words", isle.upright.place.halo == .lying && isle.upright.place.words == nil && abs(isle.upright.place.area.maxY - D.island.face.picture.minY) < 0.01)
check("on its side: the strip beside the controls, the whole height, the words under the island", isle.sideways.place.halo == .both && isle.sideways.place.area == CGRect(x: 0, y: 0, width: 62, height: 402) && isle.sideways.place.words != nil
      && D.islandSide.face.rows[0].cells[0].x >= 62 && D.islandSide.face.picture.minX >= 62)
check("the upright one ends behind the one in front", isle.upright.foot.map { $0 > isle.sideways.at.y && $0 < isle.sideways.at.y + isle.sideways.size.height * isle.sideways.scale } == true && duo.upright.foot == nil)
for (name, c) in [("the Duo", duo), ("an iPhone", isle)] {
    let grid = CGRect(origin: .zero, size: SetupCamera.grid), front = c.sideways.whole
    check("\(name): on its side whole on the picture, in front", grid.contains(front) && (c.upright.foot != nil ? c.upright.whole.minY >= 0 && c.upright.whole.maxX <= grid.maxX : grid.contains(c.upright.whole)) && !c.closer.intersects(c.upright.whole), "\(front) \(c.upright.whole)")
    let place = c.upright.place.area, shown = CGRect(x: c.upright.at.x + place.minX * c.upright.scale, y: c.upright.at.y + place.minY * c.upright.scale, width: place.width * c.upright.scale, height: (c.upright.place.pill ?? place).maxY * c.upright.scale)
    check("\(name): upright its camera clear of the one in front and of the closer view", grid.contains(shown) && !shown.intersects(front) && !shown.intersects(c.closer), "\(shown) \(front)")
    let from = CGRect(x: c.from.x, y: c.from.y, width: c.closer.width / c.closerScale, height: c.closer.height / c.closerScale)
    check("\(name): the closer view is larger and holds the camera", c.closerScale > c.sideways.scale && from.contains(c.sideways.place.lens) && CGRect(origin: .zero, size: c.sideways.size).contains(from) && !c.closer.intersects(front))
    check("\(name): and is marked where it is", front.contains(c.marked) && abs(c.marked.width / c.marked.height - c.closer.width / c.closer.height) < 0.001)
}
check("no such picture where there is no such page", D.allCases.allSatisfy { d in if case .iPhone(.island, _) = d { return SetupCamera.of(d) == isle }; return SetupCamera.of(d) == (d.duo ? duo : nil) })
check("the page is offered on the Duo and on an iPhone whose island iOS reports", CameraCorner.offers(duo: true, island: nil) && !CameraCorner.offers(duo: false, island: nil)
      && CameraCorner.offers(duo: false, island: CameraIsland.standIn(inset: 62, edge: .top, size: CGSize(width: 402, height: 874))))
check("and starts on the Mac Battery (Noah, 2026-12-26)", SetupPicks().camera == .macBattery)
// The whole of it on an iPhone (Noah, 2026-12-27: "The setups camera page should open with Start Mac Batteries selected").
let away: CameraIsland? = CameraIsland.now([CameraIsland.Region(frame: CGRect(x: 103, y: 0, width: 184, height: 45), leading: 11, bottom: 11, trailing: 11)],
                                           size: CGSize(width: 390, height: 844), kept: nil, last: nil, lastSize: nil).island
for (what, island) in [("a notch", away), ("no island", nil)] {
    check("\(what): no page for it, at first or from Settings", [true, false].allSatisfy { !P.pages(icon: true, camera: CameraCorner.offers(duo: false, island: island), again: $0).contains(.camera) })
}
func cameraRun(_ stored: String?, again: Bool = false) -> SetupRun {
    SetupRun(page: .camera, again: again, picks: SetupPicks(touch: nil, mac: nil, keyboard: nil, muted: false, desktop: nil, iconName: nil, camera: stored, again: again))
}
var untouched = cameraRun(nil)
check("nothing chosen: it opens on the Mac Battery, and Continue stores it", untouched.picks.camera == .macBattery && untouched.write == .camera(.macBattery)
      && untouched.confirmed(in: seven) == .page(.find) && untouched.kept.camera == .macBattery)
untouched = cameraRun(nil)
untouched.picks.camera = .none
check("None picked there is stored too", untouched.write == .camera(.none))
check("Not Now goes back to the Mac Battery, which shows then", untouched.declined(in: seven) == .page(.find) && untouched.picks.camera == .macBattery)
check("what Continue stored shows as Dots with a Mac that has no battery or does not say, as nothing chosen does", [MacBattery.noBattery, nil].allSatisfy {
    CameraCorner.shown(.macBattery, battery: $0) == .dots && CameraCorner.shown(CameraCorner.stored(nil), battery: $0) == .dots })
for style in CameraCorner.Style.allCases {
    for again in [true, false] {
        var run = cameraRun(style.rawValue, again: again)
        check("\(style) chosen before is where it opens, again \(again)", run.picks.camera == style && run.write == .camera(style))
        run.picks.camera = style == .dots ? .none : .dots
        _ = run.declined(in: again ? five : seven)
        check("\(style) chosen before, and Not Now: still that", run.picks.camera == style && run.kept.camera == style)
    }
}

print("setup: \(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
