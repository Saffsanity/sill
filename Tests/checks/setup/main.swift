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
check("the key and its numbers", P.key == "Sill.setup" && P.owed == 0 && P.version == 1)

// MARK: The pages

let seven: [SetupPage] = [.welcome, .touch, .keyboard, .sound, .icon, .camera, .find]
let six: [SetupPage] = [.welcome, .touch, .keyboard, .sound, .icon, .find]
check("seven where the camera has a style", P.pages(icon: true, camera: true, again: false) == seven)
check("six elsewhere", P.pages(icon: true, camera: false, again: false) == six)
check("from Settings: no Welcome, no Find your Mac", P.pages(icon: true, camera: true, again: true) == [.touch, .keyboard, .sound, .icon, .camera]
      && P.pages(icon: true, camera: false, again: true) == [.touch, .keyboard, .sound, .icon])
check("no icon page where iOS cannot change it", P.pages(icon: false, camera: false, again: false) == [.welcome, .touch, .keyboard, .sound, .find])
check("the pages change under a page that stays: it stays", seven.allSatisfy { P.settled($0, in: seven) == $0 } && P.settled(.find, in: six) == .find)
check("the camera's page goes under it: the icon's", P.settled(.camera, in: six) == .icon)
check("both go: the sound's", P.settled(.camera, in: [.welcome, .touch, .keyboard, .sound, .find]) == .sound)
check("Welcome in a run from Settings: its first", P.settled(.welcome, in: P.pages(icon: true, camera: false, again: true)) == .touch)

// MARK: Where each page starts

let fresh = SetupPicks(touch: nil, mac: nil, keyboard: nil, muted: false, iconName: nil, camera: nil)
check("a new person starts on what Sill does", fresh == SetupPicks() && fresh.touch == .direct && !fresh.keyboardByItself && !fresh.muted
      && fresh.icon == .original && fresh.camera == CameraCorner.defaultStyle)
let mine = SetupPicks(touch: "trackpad", mac: 2, keyboard: true, muted: true, iconName: "AppIconHouseplant", camera: "ripples")
check("from Settings, on what is so now", mine.touch == .trackpad && mine.keyboardByItself && mine.muted && mine.icon == .houseplant && mine.camera == .ripples)
check("Native Touch chosen shows, whatever the Mac offers", [nil, 0, 1, 2].allSatisfy { SetupPicks(touch: "native", mac: $0, keyboard: nil, muted: false, iconName: nil, camera: nil).touch == .native })
check("nothing chosen, with a Mac: what Touch Mode then is", [nil, 0, 1, 2].allSatisfy {
    SetupPicks(touch: nil, mac: $0, keyboard: nil, muted: false, iconName: nil, camera: nil).touch == TouchMode.stored(nil, mac: $0) })
check("a word this build does not know: Direct Touch", SetupPicks(touch: "later", mac: 2, keyboard: nil, muted: false, iconName: nil, camera: nil).touch == .direct)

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
let go = through(seven, mine) { let w = $0.write; return (w, $0.confirmed(in: seven)) }
check("Continue on every page: each choice stored, once, in the pages' order",
      go.writes == [.touch(.trackpad), .keyboard(true), .mute(true), .icon(.houseplant), .camera(.ripples)] && go.pages == seven)
check("its last page starts the search, so iOS asks with the reason on screen", go.end == .search)
let start = through(six, SetupPicks()) { let w = $0.write; return (w, $0.confirmed(in: six)) }
check("Continue on what was there stores it too: a choice was made", start.writes == [.touch(.direct), .keyboard(false), .mute(false), .icon(.original)])
let five = P.pages(icon: true, camera: true, again: true)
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
    one.picks = mine
    _ = one.declined(in: seven)
    var expected = mine
    expected.take(page, from: SetupPicks())
    check("Not Now on \(page.rawValue): that page's pick alone is taken back", one.picks == expected && one.picks != mine)
    one = SetupRun(page: page, again: false, picks: SetupPicks())
    one.picks = mine
    _ = one.confirmed(in: seven)
    var kept = SetupPicks()
    kept.take(page, from: mine)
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
for page in seven { check("\(page.rawValue)'s title", C.title(page) == titles[page]) }
for d in ["iPhone", "iPad"] {
    check("Welcome's words on an \(d)", C.body(.welcome, device: d) == "Your Mac’s windows, on this \(d). A few choices first. They take about a minute, and you can change each one later in Settings.")
    check("the sound's on an \(d)", C.sound(muted: false, device: d) == .init(name: "Play It Here", sentence: "You hear what you stream on this \(d).", note: "Your Mac keeps playing it too. Sound from your Mac is in beta.")
          && C.sound(muted: true, device: d) == .init(name: "Keep It Quiet", sentence: "Only your Mac plays it.", note: "This turns on Mute for this \(d) alone."))
    check("Settings' words on an \(d)", C.settingsFootnote(device: d) == "A short tour of Sill’s controls on this \(d), what’s new, and Sill’s first questions again."
          && C.settingsHint(device: d) == "Asks Sill’s first questions for this \(d) again.")
}
check("Find your Mac's", C.body(.find, device: "iPhone") == "Sill looks for your Mac on your Wi‑Fi network. iOS asks you to allow that next."
      && C.Mac.name == "Sill for Mac" && C.Mac.sentence == "Free at getsill.app. Your Mac needs it too." && C.Mac.send == "Send Link"
      && C.Mac.tour == "When your Mac’s picture first shows, a short tour points out the controls.")
check("no words under the other titles", seven.filter { C.body($0, device: "iPad") != nil } == [.welcome, .find])
check("the touch page's order", C.touchOrder == [.direct, .native, .trackpad] && Set(C.touchOrder) == Set(TouchMode.allCases))
check("Direct Touch: Noah's sentence, Recommended", C.touch(.direct) == .init(name: "Direct Touch", sentence: "Tap, drag, and pinch to zoom the entire screen. Three-finger gestures also supported.",
                                                                             badge: .recommended, note: "Drag to scroll. Touch and hold to right-click."))
check("Native Touch: Experimental, and where it is offered", C.touch(.native).badge == .experimental && C.touch(.native).sentence == C.nativeTouch.rawValue + " Where your Mac offers it."
      && C.touch(.native).note == "It needs macOS 27.3 or later on your Mac, and some apps don’t act on touches. Where your Mac doesn’t offer it, Sill uses Direct Touch.")
check("Native Touch's sentence, the two Noah picks from", C.NativeTouchWords.allCases.map(\.rawValue) == ["Your Mac sees a touchscreen, so you can pinch and scroll inside apps.",
                                                                                                        "Uses Apple’s touchscreen APIs to allow pinching inside of apps."])
check("Trackpad", C.touch(.trackpad) == .init(name: "Trackpad", sentence: "The picture is your Mac’s trackpad.", note: "Drag to move the pointer and tap to click. Drag two fingers to scroll."))
check("the badges' words", C.Badge.recommended.rawValue == "Recommended" && C.Badge.experimental.rawValue == "Experimental")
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
    var all = seven.map(C.title) + seven.compactMap { C.body($0, device: d) } + [C.settingsTitle, C.settingsHint(device: d), C.settingsFootnote(device: d), C.Mac.sentence, C.Mac.tour, C.Mac.send]
    for c in C.touchOrder.map(C.touch) + [true, false].map(C.keyboard) + [true, false].map({ C.sound(muted: $0, device: d) }) { all += [c.name, c.sentence, c.note, c.spoken] }
    all += AppIconChoice.allCases.map(iconLine) + CameraCorner.order.map(C.cameraNote)
    for page in seven {
        var picks = SetupPicks()
        all.append(C.picture(page, picks, device: d))
        for mode in TouchMode.allCases { picks.touch = mode; all.append(C.picture(page, picks, device: d)) }
        picks.keyboardByItself = true; picks.muted = true
        all.append(C.picture(page, picks, device: d))
    }
    return all
}
check("no straight apostrophe, no em dash, no version of Sill's", (sentences("iPhone") + sentences("iPad")).allSatisfy { !$0.contains("'") && !$0.contains("—") && !$0.contains("Sill 0") && !$0.contains("Sill 1") })
check("an iPad never reads iPhone, an iPhone never iPad but for the icon of that name", !sentences("iPad").contains { $0.contains("iPhone") }
      && !sentences("iPhone").contains { $0.contains("iPad") && !$0.contains("iPad Desktop") })
check("each picture says what is picked", {
    var a = SetupPicks(), b = SetupPicks()
    b.touch = .native; a.touch = .trackpad
    var k = SetupPicks(); k.keyboardByItself = true; k.muted = true
    return Set([SetupPicks(), a, b].map { C.picture(.touch, $0, device: "iPad") }).count == 3 && C.picture(.keyboard, k, device: "iPad") != C.picture(.keyboard, SetupPicks(), device: "iPad")
        && C.picture(.sound, k, device: "iPad") != C.picture(.sound, SetupPicks(), device: "iPad")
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
    check("\(s.name): the picture shares the column of a narrow screen alone", (l.picture == nil) == (l.kind == .phone || l.kind == .cover))
    if let fold = s.fold { check("\(s.name): nothing on the fold", parts.allSatisfy { !$0.intersects(fold) } || l.kind == .tall && !l.column.intersects(fold) && !l.picture!.intersects(fold), "\(parts)") }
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
    return (l.iconsAcross == 6) == ((l.kind == .tall || l.kind == .side) && l.column.width >= 320) && (l.iconsAcross == 6 || l.iconsAcross == 4) && (l.column.width - 10 * (n - 1)) / n >= 44
})
check("the title's sizes", L(size: CGSize(width: 390, height: 844), safe: .init()).titleSize == 34 && cover.titleSize == 30 && side.titleSize == 25
      && L(size: flat, safe: .init()).titleSize == 38 && L(size: standing, safe: .init()).titleSize == 36)
check("the picture: what the words leave, or none", L.pictureHeight(room: 600, words: 400) == 200 && L.pictureHeight(room: 600, words: 528) == 72 && L.pictureHeight(room: 600, words: 529) == 0 && L.pictureHeight(room: 600, words: 900) == 0)

print("setup: \(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
