// The Settings Tour's rules, played (run.sh says what for). Pure: nothing of the app runs.
import CoreGraphics
import Foundation

var passed = 0, failed = 0
func check(_ what: String, _ ok: Bool, line: Int = #line) {
    if ok { passed += 1 } else { failed += 1; print("FAIL \(line): \(what)") }
}
typealias P = SettingsTourPolicy
typealias T = SettingsTourTopic
typealias F = SettingsTourFacts

// MARK: - Who is offered it, and once

for setup in [nil, SetupPolicy.owed, SetupPolicy.version] as [Int?] {
    check("everyone, who has used Sill for long too (setup \(setup.map(String.init) ?? "none"))", P.offers(stored: nil, setup: setup, settled: true, firstScreen: true))
    check("once: not after it was offered, nor after it was taken", ![P.offered, P.taken, 7].contains { P.offers(stored: $0, setup: setup, settled: true, firstScreen: true) })
}
check("not while the setup waits for the next opening", !P.offers(stored: nil, setup: SetupPolicy.later, settled: true, firstScreen: true))
check("not while the Mac's settings are on their way: nothing comes in over the rows", !P.offers(stored: nil, setup: nil, settled: false, firstScreen: true))
check("not where Settings opens at a row", !P.offers(stored: nil, setup: nil, settled: true, firstScreen: false))
check("the Mac's settings are here", P.settled(macSettings: true, connectedFor: nil) && P.settled(macSettings: true, connectedFor: 0))
check("a Mac that sends none is waited for as long as Settings waits", !P.settled(macSettings: false, connectedFor: nil) && !P.settled(macSettings: false, connectedFor: 1.99)
      && P.settled(macSettings: false, connectedFor: 2))
check("shown is offered, started is taken, whatever was before", P.kept(nil, after: .shown) == 1 && P.kept(nil, after: .started) == 2 && P.kept(1, after: .started) == 2)
check("never less than it was: taken from About and Help, then Settings opened again", P.kept(2, after: .shown) == 2 && P.kept(1, after: .shown) == 1)
check("the three are what is stored", P.key == "Sill.settingsTour" && P.offered == 1 && P.taken == 2)
check("one line on an iPhone's side (375, 402, 440 tall) and the closed Duo's (466)", [320, 375, 402, 440, 466, 519].allSatisfy { P.oneLine(height: $0) })
check("the whole offer upright, on an iPad and the open Duo", ![520, 647, 669, 678, 744, 834, 951, 1376].contains { P.oneLine(height: $0) })

// MARK: - The cards here

/// A Mac with all of 0.8's; an older one, whose settings come all the same; one that sends none.
let new = TourMac(camera: true, microphone: true, getFiles: true, games: true, runsKeys: true), old = TourMac(older: true)
func facts(duo: Bool = false, iPad: Bool = false, mac: TourMac = new, unlock: String? = nil, skipped: [SetupPage] = [], _ change: (inout F) -> Void = { _ in }) -> F {
    var f = F()
    f.here.duo = duo
    f.here.iPad = iPad
    f.here.aroundCamera = duo
    f.here.macHasSound = true
    f.here.virtualDesktop = true
    f.here.awayFromHome = true
    f.here.clipboard = true
    f.here.setup = true
    f.here.appIcon = true
    f.here.camera = true
    f.here.microphone = true
    f.here.getFiles = mac.getFiles
    f.here.syncFolder = mac.getFiles
    f.here.unlock = !mac.older
    f.mac = mac
    f.unlockName = unlock ?? "Face ID"
    f.skipped = skipped
    change(&f)
    return f
}
check("an iPhone", P.steps(facts()) == [.favorites, .calls, .keyRow, .clipboard, .games, .files, .unlock])
check("an iPad", P.steps(facts(iPad: true, unlock: "Touch ID")) == [.favorites, .calls, .keyRow, .clipboard, .games, .files, .unlock])
check("an iPhone Duo: Laptop Keyboard in the clipboard's place", P.steps(facts(duo: true)) == [.favorites, .calls, .keyRow, .laptop, .games, .files, .unlock])
check("an older Mac: what it cannot do is left out, and Away from home has Unlock's place", P.steps(facts(mac: old)) == [.favorites, .keyRow, .clipboard, .away]
      && P.steps(facts(duo: true, mac: old)) == [.favorites, .keyRow, .laptop, .away])
check("a Mac that sends no settings: this device's own", P.steps(facts(mac: old) { $0.here.macSettings = false; $0.here.clipboard = false }) == [.favorites, .keyRow])
check("no Face ID here, or a Mac that is not paired: Away from home", P.steps(facts { $0.unlockName = nil }).last == .away && P.steps(facts { $0.here.unlock = false }).last == .away)
check("neither: no such card", !P.steps(facts { $0.unlockName = nil; $0.here.awayFromHome = false }).contains { $0 == .away || $0 == .unlock })
check("one of the two shared is enough for the calls", P.steps(facts(mac: TourMac(camera: true))).contains(.calls) && P.steps(facts(mac: TourMac(microphone: true))).contains(.calls)
      && !P.steps(facts(mac: TourMac(getFiles: true, games: true))).contains(.calls))
check("the clipboard only where its row is", !P.steps(facts { $0.here.clipboard = false }).contains(.clipboard))
check("no files where the row is hidden", !P.steps(facts { $0.here.getFiles = false }).contains(.files) && !P.steps(facts(mac: TourMac(games: true)) { $0.here.getFiles = true }).contains(.files))
check("no games with a Mac that takes no controller", !P.steps(facts(mac: TourMac(camera: true))).contains(.games))

// MARK: - The questions passed over

let all = SetupSkips.questions
check("the setup's questions, in its order", all == [.touch, .keyboard, .sound, .desktop, .icon, .camera] && all == SetupPage.allCases.filter { all.contains($0) })
check("who went through the setup, or had Sill before there was one, has no such card", !P.steps(facts()).contains(.skipped))
for page in all {
    check("\(page.rawValue) passed over: one card more, the last", P.steps(facts(duo: true, skipped: [page])) == P.steps(facts(duo: true)) + [.skipped])
}
check("and one card for all of them", P.steps(facts(duo: true, skipped: all)).filter { $0 == .skipped }.count == 1 && P.steps(facts(duo: true, skipped: all)).last == .skipped)
check("only those Settings has a row for here: an iPad has no camera to draw round", P.questions(facts(iPad: true, skipped: all)) == [.touch, .keyboard, .sound, .desktop, .icon])
check("a Mac without the Virtual Desktop or sound", P.questions(facts(duo: true, skipped: all) { $0.here.virtualDesktop = false; $0.here.macHasSound = false }) == [.touch, .keyboard, .icon, .camera])
check("a Mac that sends no settings", !P.questions(facts(skipped: all) { $0.here.macSettings = false }).contains(.desktop))
check("nothing left of them here: no card", !P.steps(facts(skipped: [.camera])).contains(.skipped) && !P.steps(facts(skipped: [.icon]) { $0.here.appIcon = false }).contains(.skipped))
check("the iPad app on a Mac has no setup to run again", !P.steps(facts(skipped: all) { $0.here.setup = false; $0.here.touchMode = false }).contains(.skipped))
check("in the setup's order, however they were stored", P.questions(facts(duo: true, skipped: all.reversed())) == all)

// What the setup keeps of them.
let pages = SetupPolicy.pages(icon: true, camera: true, again: false), noCamera = SetupPolicy.pages(icon: true, camera: false, again: false)
func after(_ s: [SetupPage], _ p: SetupPage, _ go: Bool, again: Bool = false, _ among: [SetupPage] = pages) -> [SetupPage] { SetupSkips.after(s, p, continued: go, pages: among, again: again) }
check("Not Now on Welcome passes every question over, and no page that asks nothing", after([], .welcome, false) == all && after([], .welcome, false, noCamera) == all.filter { $0 != .camera })
check("Not Now on one passes that one over", all.allSatisfy { after([], $0, false) == [$0] })
check("Continue takes it out again: back, and on", all.allSatisfy { p in after(all, p, true) == all.filter { $0 != p } })
check("Welcome's and Find your Mac's own Continue change nothing", after([.sound], .welcome, true) == [.sound] && after([.sound], .find, true) == [.sound] && after([.sound], .find, false) == [.sound])
check("run again from Settings: Continue takes one out, Not Now leaves them as they are", after(all, .touch, true, again: true) == Array(all.dropFirst())
      && all.allSatisfy { after([], $0, false, again: true).isEmpty } && after([.icon], .icon, false, again: true) == [.icon])
check("read back in order, once, unknown names let go", SetupSkips.read(["icon", "touch", "hologram", "icon", "welcome"]) == [.touch, .icon] && SetupSkips.read(nil).isEmpty)
var run = SetupRun(page: .welcome, again: false, picks: SetupPicks())
check("a run starts with none", run.skipped.isEmpty)
_ = run.confirmed(in: pages); run.go(to: .touch)
_ = run.declined(in: pages); run.go(to: .keyboard)
_ = run.confirmed(in: pages); run.go(to: .sound)
_ = run.declined(in: pages)
check("a run keeps those it passed over", run.skipped == [.touch, .sound])
run.go(to: .touch); _ = run.confirmed(in: pages)
check("and lets one go that is answered after all", run.skipped == [.sound])
var left = SetupRun(page: .welcome, again: false, picks: SetupPicks(), skipped: [.icon])
check("those of an earlier run stay", left.skipped == [.icon])
_ = left.declined(in: pages)
check("the whole setup left on Welcome", left.skipped == all)
check("kept under a name of Sill's", SetupSkips.key == "Sill.setupSkipped")

// MARK: - What each card lights is there

let many: [F] = [false, true].flatMap { duo in [new, old, TourMac(camera: true), TourMac(microphone: true, runsKeys: true), TourMac(getFiles: true, games: true)].flatMap { mac in
    ["Face ID", nil].flatMap { name in [[], [.icon], all].flatMap { skipped in [true, false].map { settings in
        facts(duo: duo, mac: mac, skipped: skipped) { $0.unlockName = name; $0.here.macSettings = settings; $0.unlockOn = !settings; $0.laptopOn = settings }
    } } } } }
check("the kinds of device and Mac played", many.count == 120)
for f in many {
    let steps = P.steps(f)
    check("Favorites first, the questions passed over last, each once, in order", steps.first == .favorites && (!steps.contains(.skipped) || steps.last == .skipped)
          && steps == T.allCases.filter(steps.contains) && Set(steps).count == steps.count && steps.count <= 9)
    for topic in steps {
        let lit = P.targets(topic, f)
        check("\(topic.rawValue): lights something, no more than two", (1...2).contains(lit.count) && Set(lit).count == lit.count)
        for target in lit {
            switch target {
            case .row(let row):
                check("\(topic.rawValue): \(row.rawValue) shows here", SettingsMenus.shows(row, f.here))
                check("\(topic.rawValue): \(row.rawValue) is on the page it opens", topic.page.map { SettingsMenus.content($0, f.here).mac.contains(row) || SettingsMenus.content($0, f.here).device.contains(row) }
                      ?? SettingsMenus.firstScreen(f.here).mac.contains(row))
            case .setting(let setting):
                check("\(topic.rawValue): \(setting.rawValue) shows here, on its page", SettingsMenus.shows(setting, f.here) && setting.menu == topic.page)
            }
        }
        check("\(topic.rawValue): its page has a menu here", topic.page.map { SettingsMenus.menus(f.here).contains($0) } ?? true)
    }
}
check("the calls' rows: those this Mac takes", P.targets(.calls, facts()) == [.row(.camera), .row(.microphone)] && P.targets(.calls, facts(mac: TourMac(camera: true))) == [.row(.camera)]
      && P.targets(.calls, facts(mac: TourMac(microphone: true))) == [.row(.microphone)])
check("the files' rows: the Sill Folder where there is one", P.targets(.files, facts()) == [.row(.getFiles), .row(.syncFolder)] && P.targets(.files, facts { $0.here.syncFolder = false }) == [.row(.getFiles)])
check("the pages in their menus' order, so the tour never goes back", {
    let order = T.allCases.compactMap(\.page).map { SettingsMenus.Page.allCases.firstIndex(of: $0)! }
    return order == order.sorted()
}())

// MARK: - The run

check("no cards, no run", SettingsTourRun([]) == nil)
let walk = SettingsTourRun([.favorites, .keyRow, .away])!
check("from the first", walk.at == .favorites && walk.count == 3 && walk.back == nil && !walk.isLast)
check("on, and back", walk.next?.at == .keyRow && walk.next?.back == walk && walk.next?.next?.at == .away)
check("to the end and no further", walk.next?.next?.isLast == true && walk.next?.next?.next == nil)
check("from a card of its own, else the first", SettingsTourRun([.favorites, .keyRow], at: .keyRow)?.index == 1 && SettingsTourRun([.favorites, .keyRow], at: .games)?.index == 0)

// MARK: - Where the card stands

struct Screen { let name: String; let page: CGRect; let bottom: CGFloat; var bend: CGRect? = nil; let height: CGFloat }
let screens = [
    Screen(name: "iPhone", page: CGRect(x: 0, y: 0, width: 402, height: 812), bottom: 34, height: 812),
    Screen(name: "iPhone SE", page: CGRect(x: 0, y: 0, width: 375, height: 647), bottom: 0, height: 647),
    Screen(name: "iPhone on its side", page: CGRect(x: 0, y: 0, width: 750, height: 402), bottom: 21, height: 402),
    Screen(name: "Duo closed", page: CGRect(x: 0, y: 0, width: 382, height: 678), bottom: 0, height: 678),
    Screen(name: "Duo closed on its side", page: CGRect(x: 0, y: 0, width: 594, height: 466), bottom: 0, height: 466),
    Screen(name: "Duo open", page: CGRect(x: 0, y: 0, width: 669, height: 951), bottom: 20, height: 951),
    Screen(name: "Duo like a laptop", page: CGRect(x: 0, y: 0, width: 669, height: 951), bottom: 20, bend: CGRect(x: 0, y: 455.5, width: 669, height: 40), height: 951),
    Screen(name: "Duo like a book, left", page: CGRect(x: 0, y: 0, width: 455.5, height: 669), bottom: 20, height: 669),
    Screen(name: "Duo like a book, right", page: CGRect(x: 495.5, y: 0, width: 455.5, height: 669), bottom: 20, height: 669),
    Screen(name: "iPad, right", page: CGRect(x: 605, y: 0, width: 605, height: 810), bottom: 20, height: 810),
]
var placed = 0
for s in screens {
    let room = P.Room(page: s.page, bottomInset: s.bottom, bend: s.bend)
    check("\(s.name): inside its page, off the edges and the home indicator", room.x == s.page.minX + 16 && room.width == s.page.width - 32 && room.top == 16
          && room.bottom == s.page.height - max(16, s.bottom))
    for ax in [false, true] {
        let w = P.width(room, height: s.height, accessibilityText: ax)
        check("\(s.name): no wider than its page", w <= room.width && w >= min(room.width, 343))
        for top in stride(from: CGFloat(80), through: s.page.height - 60, by: 24) {
            for tall in [CGFloat(44), 96, 200, 420] {
                for second in [CGFloat(0), 90] {
                    let first = CGRect(x: s.page.minX + 16, y: top, width: s.page.width - 32, height: tall)
                    let rows = [first] + (second > 0 ? [CGRect(x: first.minX, y: first.maxY, width: first.width, height: second)] : [])
                    guard let lit = P.lit(rows, room: room) else { check("\(s.name): something lit", false); continue }
                    check("\(s.name): lit from the first row's top, within the rows", lit.minY == top && lit.maxY <= rows.last!.maxY && lit.minX == first.minX && lit.height >= min(44, tall))
                    for h in stride(from: CGFloat(150), through: 700, by: 110) {
                        placed += 1
                        let p = P.place(card: CGSize(width: w, height: h), lit: lit, room: room), c = p.card
                        let label = "\(s.name) ax \(ax) top \(top) tall \(tall)+\(second) card \(h): \(c)"
                        check("inside the room: \(label)", c.minX >= room.x - 0.01 && c.maxX <= room.x + room.width + 0.01 && c.minY >= room.top - 0.01 && c.maxY <= room.bottom + 0.01)
                        check("beside what it lights, or said to cover it: \(label)", p.coversTargets || !c.intersects(lit))
                        check("no taller than asked, no less than it needs where it has it: \(label)", c.height <= h + 0.01 && (p.coversTargets || c.height >= min(h, P.none) - 0.01))
                        if let tail = p.tail {
                            check("its tail on the straight edge, at the lit part: \(label)", tail.x >= c.minX + 28 - 0.01 && tail.x <= c.maxX - 28 + 0.01
                                  && (tail.edge == .up ? abs(c.minY - lit.maxY - 12) < 0.01 : abs(lit.minY - c.maxY - 12) < 0.01))
                        }
                        if let bend = s.bend, c.minY < bend.maxY, c.maxY > bend.minY, lit.maxY + 12 < bend.maxY, !p.coversTargets, p.tail?.edge == .up {
                            check("over the fold only where there is no room under it: \(label)", room.bottom - bend.maxY - 12 < min(h, P.least))
                        }
                        check("placed again as tall as it was given, it stays: \(label)", P.place(card: CGSize(width: w, height: c.height), lit: lit, room: room) == p || p.tail?.edge == .down || s.bend != nil)
                    }
                }
            }
        }
    }
}
check("the places tried: \(placed)", placed > 20_000)
let phone = P.Room(page: screens[0].page, bottomInset: 34), side = P.Room(page: screens[2].page, bottomInset: 21)
check("both rows where the card fits under them", P.lit([CGRect(x: 16, y: 200, width: 370, height: 90), CGRect(x: 16, y: 290, width: 370, height: 90)], room: phone) == CGRect(x: 16, y: 200, width: 370, height: 180))
check("on its side the first alone, the card under it", P.lit([CGRect(x: 75, y: 110, width: 600, height: 80), CGRect(x: 75, y: 190, width: 600, height: 80)], room: side) == CGRect(x: 75, y: 110, width: 600, height: 80))
check("a tall group there is lit as far as leaves the card its room", P.lit([CGRect(x: 75, y: 110, width: 600, height: 240)], room: side) == CGRect(x: 75, y: 110, width: 600, height: 381 - 12 - 176 - 110))
check("and never less than a row", P.lit([CGRect(x: 75, y: 180, width: 600, height: 240)], room: side)?.height == 52)
check("low on a page that does not scroll: the card over it, all of it lit", {
    let lit = P.lit([CGRect(x: 16, y: 600, width: 370, height: 90)], room: phone)!, p = P.place(card: CGSize(width: 360, height: 220), lit: lit, room: phone)
    return lit.height == 90 && p.card == CGRect(x: 21, y: 368, width: 360, height: 220) && p.tail == TourTail(edge: .down, x: 201)
}())
check("under it where both fit", P.place(card: CGSize(width: 360, height: 220), lit: CGRect(x: 16, y: 300, width: 370, height: 90), room: phone)
      == TourPlacement(card: CGRect(x: 21, y: 402, width: 360, height: 220), tail: TourTail(edge: .up, x: 201)))
check("nothing lit: in the middle, no tail", P.place(card: CGSize(width: 360, height: 200), lit: nil, room: phone) == TourPlacement(card: CGRect(x: 21, y: 297, width: 360, height: 200), tail: nil))
check("nothing measured yet, nothing lit", P.lit([], room: phone) == nil && P.lit([.null, .zero], room: phone) == nil)
let laptop = P.Room(page: screens[6].page, bottomInset: 20, bend: screens[6].bend)
check("folded like a laptop, the card goes under the fold", P.place(card: CGSize(width: 360, height: 220), lit: CGRect(x: 34, y: 200, width: 600, height: 90), room: laptop).card.minY == 507.5)
check("and stays over it where it fits there", P.place(card: CGSize(width: 360, height: 140), lit: CGRect(x: 34, y: 200, width: 600, height: 90), room: laptop).card.minY == 302)
check("wide cards on a low screen, wider at the largest text", P.width(side, height: 402, accessibilityText: false) == 480 && P.width(phone, height: 812, accessibilityText: false) == 360
      && P.width(P.Room(page: screens[5].page, bottomInset: 20), height: 951, accessibilityText: true) == 560)
check("the room under a page's rows holds a card on every screen", screens.allSatisfy { P.roomUnder(height: $0.height) >= min(400, $0.height * 0.5) && P.roomUnder(height: $0.height) <= 400 } && P.roomUnder(height: -5) == 0)
check("a lit row stands near the top of its list", (0.05...0.2).contains(P.anchor))

// MARK: - The words

func words(_ t: T, _ f: F = facts(), mac: String = "Mac mini", device: String = "iPhone", voiceOver: Bool = false) -> TourCopy { P.copy(t, f, mac: mac, device: device, voiceOver: voiceOver) }
func said(_ c: TourCopy) -> [String] { [c.title] + c.rows.map(\.text) }
let S: [(T, F, [String], [String])] = [
    (.favorites, facts(), ["star", "magnifyingglass"],
     ["Keep Your Favorites Up Front", "Add a Favorite puts any setting right here, so you don’t have to go looking for it.", "Search settings, at the top, finds everything else."]),
    (.calls, facts(), ["video", "checkmark"],
     ["Take Calls With This iPhone", "Share Camera and Share Microphone let FaceTime, Zoom and other apps on Mac mini use this iPhone’s.", "In the app on your Mac, choose Sill Camera and Sill Microphone."]),
    (.calls, facts(mac: TourMac(camera: true)), ["video", "checkmark"],
     ["Take Calls With This iPhone", "Share Camera lets FaceTime, Zoom and other apps on Mac mini use this iPhone’s camera.", "In the app on your Mac, choose Sill Camera."]),
    (.calls, facts(mac: TourMac(microphone: true)), ["mic", "checkmark"],
     ["Take Calls With This iPhone", "Share Microphone lets FaceTime, Zoom and other apps on Mac mini use this iPhone’s microphone.", "In the app on your Mac, choose Sill Microphone."]),
    (.keyRow, facts(), ["keyboard", "square.stack.3d.up"],
     ["Make the Key Row Yours", "Key Row changes the keys you see above the trackpad: which ones, in what order and how wide.", "Some keys run your shortcuts on Mac mini, move its windows or switch its speakers."]),
    (.keyRow, facts(mac: old), ["keyboard"], ["Make the Key Row Yours", "Key Row changes the keys you see above the trackpad: which ones, in what order and how wide."]),
    (.laptop, facts(duo: true), ["laptopcomputer", "plus"],
     ["Fold It Like a Laptop", "Laptop Keyboard turns the lower half into Mac keys and a trackpad when your iPhone is folded like a laptop.",
      "Turn it on and you’ll see more: Controls in the Crease, Use When Open Flat and Swipe to Type."]),
    (.laptop, facts(duo: true) { $0.laptopOn = true }, ["laptopcomputer", "plus"],
     ["Fold It Like a Laptop", "Laptop Keyboard turns the lower half into Mac keys and a trackpad when your iPhone is folded like a laptop.",
      "It’s on. Under it are Controls in the Crease, Use When Open Flat and Swipe to Type."]),
    (.clipboard, facts(), ["doc.on.clipboard", "hand.tap"],
     ["Copy There, Paste Here", "With Share Clipboard on, what you copy on Mac mini is ready to paste on this iPhone.", "To go the other way, copy something here, tap Paste, then press ⌘V on your Mac."]),
    (.games, facts(), ["gamecontroller", "dpad"],
     ["Play Your Mac’s Games", "Game Controller: connect one to this iPhone and play on Mac mini.", "Touch Controller puts the sticks and buttons on your screen when you don’t have one with you."]),
    (.files, facts(), ["square.and.arrow.down", "folder"],
     ["Get Files From Your Mac", "Get Files: pick them on Mac mini and they’re saved on this iPhone.", "Sync the Sill Folder keeps one folder the same on both."]),
    (.files, facts { $0.here.syncFolder = false }, ["square.and.arrow.down"], ["Get Files From Your Mac", "Get Files: pick them on Mac mini and they’re saved on this iPhone."]),
    (.unlock, facts(), ["faceid", "globe"],
     ["Unlock Your Mac With Face ID", "Turn this on, and when Mac mini is locked you can unlock it from here with Face ID.",
      "Away from home, higher up on this page, says how this iPhone reaches Mac mini when you’re out."]),
    (.unlock, facts(unlock: "Touch ID") { $0.unlockOn = true; $0.here.awayFromHome = false }, ["touchid"], ["Unlock Your Mac With Touch ID", "When Mac mini is locked, you can unlock it from here with Touch ID."]),
    (.away, facts(mac: old), ["globe"], ["Use Your Mac From Anywhere", "Away from home says how this iPhone reaches Mac mini when you’re out."]),
    (.skipped, facts(duo: true, skipped: all), ["hand.tap", "keyboard", "speaker.slash", "rectangle.dashed", "app.badge"],
     ["The Questions You Skipped", "Touch Mode: touch what you see, or use the picture as a trackpad.", "Keyboard for Text Fields: have the keyboard come up by itself.",
      "Mute: keep your Mac’s sound off this iPhone.", "Virtual Desktop: an extra desktop, sized for this iPhone.", "App Icon and Around the Camera: pick the ones you like."]),
    (.skipped, facts(skipped: [.icon]), ["app.badge"], ["The Questions You Skipped", "App Icon: pick the one you like."]),
    (.skipped, facts(duo: true, skipped: [.camera, .sound]), ["speaker.slash", "camera"], ["The Questions You Skipped", "Mute: keep your Mac’s sound off this iPhone.", "Around the Camera: pick the one you like."]),
]
for (topic, f, symbols, expected) in S {
    let c = words(topic, f)
    check("\(topic.rawValue): \(said(c))", said(c) == expected)
    check("\(topic.rawValue): its symbols \(c.rows.map(\.symbol))", c.rows.map(\.symbol) == symbols)
}
check("every card's words are looked at", Set(S.map(\.0)) == Set(T.allCases))
check("the names in bold", words(.calls).rows.map { $0.spans.filter(\.strong).map(\.text) } == [["Share Camera", "Share Microphone"], ["Sill Camera", "Sill Microphone"]]
      && words(.unlock).rows[0].spans.filter(\.strong).map(\.text) == ["Face ID"])
check("on an iPad", words(.calls, device: "iPad").title == "Take Calls With This iPad" && words(.clipboard, device: "iPad").rows[0].text.hasSuffix("on this iPad."))
check("where it is, for VoiceOver", words(.favorites).hint == "On the first page of Settings." && words(.games).hint == "On the page Game Controllers.")
check("a Mac without a name yet", words(.games, mac: "").rows[0].text == "Game Controller: connect one to this iPhone and play on your Mac.")
check("a Mac's name is its own, whatever is in it", {
    let spans = words(.games, mac: "A **big** Mac").rows[0].spans
    return spans.filter(\.strong).map(\.text) == ["Game Controller"] && spans.map(\.text).joined().replacingOccurrences(of: "\u{2060}", with: "") == "Game Controller: connect one to this iPhone and play on A **big** Mac."
}())
var mostRows = 0, mostWords = 0
for f in many {
    for voiceOver in [false, true] {
        for topic in P.steps(f) {
            let c = words(topic, f, voiceOver: voiceOver)
            mostRows = max(mostRows, c.rows.count)
            check("\(topic.rawValue): a title, a line or more, no subtitle", !c.title.isEmpty && !c.rows.isEmpty && c.subtitle == nil && c.badge == nil)
            for row in c.rows {
                mostWords = max(mostWords, row.text.split(separator: " ").count)
                check("a sentence: \(row.text)", row.text.hasSuffix(".") && !row.text.contains("**") && !row.text.contains("%") && row.spoken == row.text && !row.symbol.isEmpty)
                check("no version number and no name of a model: \(row.text)", row.text.range(of: #"\d\.\d"#, options: .regularExpression) == nil && !row.text.contains("AI"))
                if voiceOver { check("no gesture VoiceOver keeps for itself: \(row.text)", !row.text.lowercased().contains(" tap ") && !row.text.lowercased().contains("swipe the")) }
            }
        }
    }
}
check("five lines at most (\(mostRows)), 22 words a line (\(mostWords))", mostRows == 5 && mostWords <= 22)
check("the offer", P.Copy.question == "Want a quick tour of Settings?" && P.Copy.offer == "It points out the good stuff that’s easy to miss. You can always find it later in About and Help."
      && P.Copy.notNow == "Not Now" && P.Copy.showMe == "Show Me")
check("its row's name and hint", TourPolicy.settingsTourTitle == "Settings Tour" && P.Copy.hint(device: "iPad") == "Shows what’s in Settings on this iPad.")
check("Skip's hint, and Set Up Sill", P.Copy.skipHint == "Ends the tour. Settings Tour in About and Help shows it again." && P.Copy.setUp == "Set Up Sill"
      && P.Copy.setUpHint(device: "iPhone") == SetupCopy.settingsHint(device: "iPhone"))

print("settings tour: \(passed) of \(passed + failed) hold")
exit(failed == 0 ? 0 : 1)
