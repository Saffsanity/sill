// Open Apps on the Virtual Desktop (Sources/SillHost/VirtualDesktopApps.swift; Noah, 2026-11-29): where a launch from a
// device's Apps list goes, which of an app's windows comes, where it goes on the Virtual Desktop, its way over and back over a
// stand-in Mac (with DesktopWindowLedger's book, so a window brought over comes back with the rest), the wait for a first
// window, the lines, the test host's said apps (SILL_TEST_VD_APPS) and the words both apps show (VirtualDesktopWords). Then
// 20,000 random windows placed and 2,000 random sessions of launches, the person's moves, the Virtual Desktop going and
// returning, against the rules' sentences. Compiled with DesktopWindowLedger.swift, WindowRestore.swift and
// VirtualDesktopWords.swift (Tests/checks/vd-apps/run.sh).
import CoreGraphics
import Foundation

var failures = 0
var passed = 0
func check(_ ok: Bool, _ what: String) {
    if ok { passed += 1 } else { failures += 1 }
    print("\(ok ? "ok  " : "FAIL") \(what)")
}
func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
typealias VA = VirtualDesktopApps

// A MacBook's main display and the Virtual Desktop right of it (an iPad mini's 1218 × 800), each with its visible area.
let mainD = r(0, 0, 1512, 982), mainArea = r(0, 38, 1512, 944)
let vdD = r(1512, 0, 1218, 800), vdArea = r(1512, 25, 1218, 775)
let screens = [mainD, vdD]

// MARK: Where a launch goes

for appsOn in [false, true] {
    for shown in [false, true] {
        for exists in [false, true] {
            let want: VA.Route = appsOn && shown && exists ? .virtualDesktop : .pick
            check(VA.route(appsOn: appsOn, shown: shown, exists: exists) == want,
                  "route: apps \(appsOn ? "on" : "off"), \(shown ? "shown" : "not shown"), \(exists ? "made" : "not made"): \(want)")
        }
    }
}

// MARK: Which window

func w(_ id: CGWindowID, _ f: CGRect, main: Bool = false, standard: Bool = true, full: Bool = false) -> VA.Window {
    VA.Window(id: id, frame: f, main: main, standard: standard, fullScreen: full)
}
let onMain = r(100, 100, 800, 600), onVD = r(1600, 100, 800, 600)
check(VA.choose([], virtualDesktop: vdD, among: screens) == .none, "choose: no window: none (it is opened, its first waited for)")
check(VA.choose([w(1, onMain, standard: false)], virtualDesktop: vdD, among: screens) == .none, "choose: a panel or a splash alone: none")
check(VA.choose([w(1, onMain), w(2, onMain, main: true)], virtualDesktop: vdD, among: screens) == .move(2), "choose: its main window, not the frontmost")
check(VA.choose([w(1, onMain), w(2, onMain)], virtualDesktop: vdD, among: screens) == .move(1), "choose: no main window: the frontmost")
check(VA.choose([w(1, onMain, standard: false), w(2, onMain)], virtualDesktop: vdD, among: screens) == .move(2), "choose: a panel in front is passed over")
check(VA.choose([w(1, onMain, main: true, standard: false), w(2, onMain)], virtualDesktop: vdD, among: screens) == .move(2),
      "choose: a main window that is no standard one is passed over")
check(VA.choose([w(1, onMain, main: true), w(2, onVD)], virtualDesktop: vdD, among: screens) == .there(2),
      "choose: one on the Virtual Desktop already: that one, brought forward, nothing moved")
check(VA.choose([w(1, onVD), w(2, onVD, main: true)], virtualDesktop: vdD, among: screens) == .there(1), "choose: two there: the frontmost of them")
check(VA.choose([w(1, onVD, standard: false), w(2, onMain)], virtualDesktop: vdD, among: screens) == .move(2),
      "choose: a panel on the Virtual Desktop is not the app's window there")
check(VA.choose([w(1, mainD, main: true, full: true), w(2, onMain)], virtualDesktop: vdD, among: screens) == .move(2),
      "choose: its main window in full screen is left; another of its windows moves")
check(VA.choose([w(1, mainD, full: true), w(2, mainD, main: true, full: true)], virtualDesktop: vdD, among: screens) == .fullScreen(2),
      "choose: only windows in full screen on a real screen: never moved, the main one named")
check(VA.choose([w(1, mainD, full: true), w(2, onMain, standard: false)], virtualDesktop: vdD, among: screens) == .fullScreen(1),
      "choose: one in full screen and a panel: the one in full screen named")
check(VA.choose([w(1, vdD, full: true), w(2, onMain, main: true)], virtualDesktop: vdD, among: screens) == .there(1),
      "choose: one in full screen on the Virtual Desktop is there already")
check(VA.choose([w(1, r(1300, 100, 800, 600))], virtualDesktop: vdD, among: screens) == .there(1), "choose: more of it on the Virtual Desktop: there")
check(VA.choose([w(1, r(1000, 100, 800, 600))], virtualDesktop: vdD, among: screens) == .move(1), "choose: more of it on the main display: moved")
check(VA.choose([w(1, r(1112, 100, 800, 600))], virtualDesktop: vdD, among: screens) == .there(1), "choose: half and half: there, as the window server sees it")

// MARK: Where it goes

check(VA.placed(r(356, 210, 800, 600), from: mainArea, to: vdArea) == r(1721, 113, 800, 600),
      "placed: the middle stays the middle (\(VA.placed(r(356, 210, 800, 600), from: mainArea, to: vdArea)))")
check(VA.placed(r(0, 38, 800, 600), from: mainArea, to: vdArea) == r(1512, 25, 800, 600), "placed: top-left stays top-left")
check(VA.placed(r(712, 382, 800, 600), from: mainArea, to: vdArea) == r(1930, 200, 800, 600), "placed: flush right and bottom stay so")
check(VA.placed(r(50, 60, 1400, 900), from: mainArea, to: vdArea) == r(1512, 25, 1218, 775),
      "placed: larger both ways: made to fit, at the area's corner")
check(VA.placed(r(100, 238, 1300, 500), from: mainArea, to: vdArea) == r(1512, 149, 1218, 500),
      "placed: wider only: the width held, the height's share kept (\(VA.placed(r(100, 238, 1300, 500), from: mainArea, to: vdArea)))")
check(VA.placed(r(100, 60, 700, 900), from: mainArea, to: vdArea) == r(1576, 25, 700, 775),
      "placed: taller only: the height held, the width's share kept (\(VA.placed(r(100, 60, 700, 900), from: mainArea, to: vdArea)))")
check(VA.placed(r(50, 60, 1400, 900), from: mainArea, to: r(1512, 24.5, 1218.6, 775.4)) == r(1512, 25, 1218, 775),
      "placed: a visible area of fractions: whole points inside it (\(VA.placed(r(50, 60, 1400, 900), from: mainArea, to: r(1512, 24.5, 1218.6, 775.4))))")
check(VA.placed(r(1600, 100, 800, 600), from: vdArea, to: vdArea) == r(1600, 100, 800, 600), "placed: the same area: as it was")
check(VA.fitted(r(0, 0, 1218, 775), to: vdArea) == false && VA.fitted(r(0, 0, 1219, 775), to: vdArea) && VA.fitted(r(0, 0, 1218, 776), to: vdArea),
      "fitted: only a side larger than the area")

// MARK: The way over and back, over a stand-in Mac

struct Mac: DesktopWindowLedger.Access {
    struct Win {
        var own: CGRect?
        var fullScreen = false
        var leaves = true
        var refuses = false        // Accessibility refuses every write
        var stays = false          // the app keeps it where it is: every write answered, nothing moves
        var fixedSize = false      // it cannot be resized: the size refused, the move done
        var answers = true         // its app answers Accessibility
        var snap: CGFloat = 0      // its app takes it this far right of where it was put
    }
    var wins: [Int: Win] = [:]
    var log: [String] = []
    func area(around rect: CGRect) -> CGRect {
        func overlap(_ d: CGRect) -> CGFloat { let i = d.intersection(rect); return i.isNull ? 0 : i.width * i.height }
        return overlap(vdD) > overlap(mainD) ? vdArea : mainArea
    }
    mutating func frame(_ w: Int) -> CGRect? {
        log.append("frame \(w)")
        guard let x = wins[w], x.answers else { return nil }
        return x.own
    }
    mutating func isFullScreen(_ w: Int) -> Bool { wins[w]?.fullScreen ?? false }
    mutating func isListed(_ w: Int) -> Bool { wins[w]?.own != nil }
    mutating func visibleArea(around rect: CGRect) -> CGRect? { area(around: rect) }
    mutating func setPosition(_ w: Int, _ p: CGPoint) -> WindowRestore.Write { .done }
    mutating func setSize(_ w: Int, _ s: CGSize) -> WindowRestore.Write { .done }
    mutating func put(_ w: Int, at frame: CGRect) -> Bool {
        log.append("put \(w)")
        guard var x = wins[w], let own = x.own, x.answers, !x.refuses else { return false }
        if x.stays { return true }
        if x.fixedSize {
            x.own = CGRect(origin: frame.origin, size: own.size)
            wins[w] = x
            return false
        }
        x.own = frame.offsetBy(dx: x.snap, dy: 0)
        wins[w] = x
        return true
    }
    func name(_ w: Int) -> String { "window \(w)" }
    mutating func leaveFullScreen(_ w: Int) -> Bool {
        log.append("leave \(w)")
        guard var x = wins[w], x.leaves else { return false }
        x.fullScreen = false
        wins[w] = x
        return true
    }
    mutating func goFullScreen(_ w: Int) -> Bool {
        log.append("full \(w)")
        guard var x = wins[w], x.own != nil else { return false }
        x.fullScreen = true
        wins[w] = x
        return true
    }
}

var mac = Mac()
mac.wins[1] = Mac.Win(own: r(356, 210, 800, 600))
mac.wins[2] = Mac.Win(own: r(100, 100, 800, 600), refuses: true)
mac.wins[3] = Mac.Win(own: r(100, 100, 800, 600), stays: true)
mac.wins[4] = Mac.Win(own: r(50, 60, 1400, 900), fixedSize: true)
mac.wins[5] = Mac.Win(own: nil)
mac.wins[6] = Mac.Win(own: r(100, 100, 800, 600), answers: false)
mac.wins[10] = Mac.Win(own: r(300, 300, 400, 300), snap: 5)
var homes = VA.Homes()
check(VA.bring(1, 1, virtualDesktop: vdD, area: vdArea, screens: screens, on: &mac, homes: &homes) == .moved(r(1721, 113, 800, 600)),
      "bring: moved over, at the same share, read back")
check(homes.home(1) == r(356, 210, 800, 600), "bring: where it was kept")
check(VA.bring(2, 2, virtualDesktop: vdD, area: vdArea, screens: screens, on: &mac, homes: &homes) == .refused
      && homes.home(2) == nil && mac.wins[2]?.own == r(100, 100, 800, 600), "bring: Accessibility refuses: refused, nothing kept, where it was")
check(VA.bring(3, 3, virtualDesktop: vdD, area: vdArea, screens: screens, on: &mac, homes: &homes) == .refused && homes.home(3) == nil,
      "bring: the app keeps it where it is (every write answered): refused, judged by where it is")
check(VA.bring(4, 4, virtualDesktop: vdD, area: vdArea, screens: screens, on: &mac, homes: &homes) == .moved(r(1512, 25, 1400, 900))
      && homes.home(4) == r(50, 60, 1400, 900), "bring: one that cannot be resized refuses the fit and still goes, at the area's corner")
check(VA.bring(5, 5, virtualDesktop: vdD, area: vdArea, screens: screens, on: &mac, homes: &homes) == .gone, "bring: closed meanwhile: gone")
check(VA.bring(6, 6, virtualDesktop: vdD, area: vdArea, screens: screens, on: &mac, homes: &homes) == .gone && homes.home(6) == nil,
      "bring: its app does not answer: gone, nothing kept")
check(VA.bring(10, 10, virtualDesktop: vdD, area: vdArea, screens: screens, on: &mac, homes: &homes) == .moved(r(1738, 218, 400, 300))
      && homes.home(10) == r(300, 300, 400, 300), "bring: where its app took it, read back")
mac.wins[1]?.own = r(1721, 113, 800, 600)
// Window 7, left on the Virtual Desktop by the person; window 8 brought earlier and moved off it on the Mac since; window 9
// brought and now in full screen there.
mac.wins[7] = Mac.Win(own: r(1600, 100, 500, 400))
homes.brought(8, from: r(10, 50, 300, 300))
mac.wins[8] = Mac.Win(own: r(200, 200, 300, 300))
mac.wins[9] = Mac.Win(own: r(1700, 200, 600, 400), fullScreen: true)
homes.brought(9, from: r(500, 400, 600, 400))
var book = DesktopWindowLedger.Book<Int>()
mac.log = []
let out = VA.moveAllOut([1, 4, 7, 9, 10].map { (id: CGWindowID($0), w: $0) }, homes: &homes, area: vdArea, mainArea: mainArea, on: &mac, into: &book)
check(out.moved == 1 && out.of == 1 && out.home == 4, "out: four brought over went back where they were, the one left there to the main display (\(out))")
check(mac.wins[1]?.own == r(356, 210, 800, 600), "out: window 1 where it was")
check(mac.wins[4]?.own == r(50, 60, 1400, 900), "out: the one that cannot be resized where it was, its size its own")
check(mac.wins[9]?.own == r(500, 400, 600, 400) && mac.wins[9]?.fullScreen == false, "out: one in full screen there left it first, then went back")
check((mac.log.firstIndex(of: "leave 9") ?? 99) < (mac.log.firstIndex(of: "frame 9") ?? -1), "out: full screen left before its frame is read")
check(mac.wins[7]?.own == DesktopWindowLedger.place(r(1600, 100, 500, 400), from: vdArea, to: mainArea), "out: the one left there at the main display's share")
check(Set(homes.frames.keys) == [1, 4, 9, 10], "out: window 8, moved off it on the Mac, forgotten; the others kept for the next time")
check(book.count == 5 && book.items[1]?.entry == DesktopWindowLedger.Entry(was: r(1721, 113, 800, 600), area: vdArea, put: r(356, 210, 800, 600)),
      "out: each kept in the book, what it was there and where it went")
check(book.items[10]?.entry.put == r(305, 300, 400, 300) && mac.wins[10]?.own == r(305, 300, 400, 300),
      "out: where its app took it on the way home, read back for the book")
check(book.items[9]?.entry.fullScreen == true && book.items[1]?.entry.fullScreen == false, "out: that it was in full screen there kept, of it alone")
// One a device brought, in full screen there and left alone on the Mac: back in full screen as the Virtual Desktop returns,
// taken out of it before the moves (`full`) or by them.
for before in [false, true] {
    var m = Mac(), hs = VA.Homes(), b = DesktopWindowLedger.Book<Int>()
    m.wins[1] = Mac.Win(own: r(1700, 200, 600, 400), fullScreen: !before)
    m.wins[2] = Mac.Win(own: r(1600, 100, 500, 400), fullScreen: !before)
    hs.brought(1, from: r(500, 400, 600, 400))
    let went = VA.moveAllOut([1, 2].map { (id: CGWindowID($0), w: $0) }, homes: &hs, area: vdArea, mainArea: mainArea, on: &m, into: &b,
                             full: before ? [1, 2] : [])
    let n = DesktopWindowLedger.bringBack(&b, area: vdArea, on: &m)
    check(went.home == 1 && went.moved == 1 && n.back == 2 && n.again == 2 && m.wins[1]?.fullScreen == true && m.wins[2]?.fullScreen == true
          && m.wins[1]?.own == r(1700, 200, 600, 400), "back: one a device brought and one left there, both in full screen again (\(n))")
}
check(VA.homeLine(out.home) == "Virtual Desktop: 4 windows opened on it from a device went back where they were.", "out: the line")
// The Virtual Desktop returns: each back to its place there, as every window left on it.
mac.wins[9]?.own = r(800, 400, 600, 400)        // the person moved window 9 on the Mac meanwhile
let back = DesktopWindowLedger.bringBack(&book, area: vdArea, on: &mac)
check(mac.wins[1]?.own == r(1721, 113, 800, 600) && mac.wins[7]?.own == r(1600, 100, 500, 400),
      "back: windows 1 and 7 at their places on it again (\(back))")
check(mac.wins[9]?.own == r(800, 400, 600, 400), "back: window 9, moved on the Mac meanwhile, the person's")
check(mac.wins[10]?.own.map { DesktopWindowLedger.isOn($0, vdD, among: screens) } == true, "back: window 10, its app's 5 points and all, on it again")
// …and goes again: window 1 home again, window 9 (on the Mac) forgotten.
var book2 = DesktopWindowLedger.Book<Int>()
// Under a window in full screen no list has the others: it is asked out first, then every one of them goes.
let covered = VA.uncovered([(id: CGWindowID(9), w: 9)], then: [1, 9, 7].map { (id: CGWindowID($0), w: $0) })
check(covered.map(\.id) == [9, 1, 7] && covered.map(\.w) == [9, 1, 7], "out of full screen first: it, then the others the list has then, each once")
check(VA.uncovered([(id: CGWindowID(9), w: 9)], then: [(id: CGWindowID, w: Int)]()).map(\.id) == [9], "one on no list for a moment is kept")
let again = VA.moveAllOut([1, 7].map { (id: CGWindowID($0), w: $0) }, homes: &homes, area: vdArea, mainArea: mainArea, on: &mac, into: &book2)
check(again.home == 1 && mac.wins[1]?.own == r(356, 210, 800, 600) && Set(homes.frames.keys) == [1],
      "again: window 1 back where it was before it was ever opened there; the rest forgotten (\(again))")
// Refused on the way back home: left to macOS, not in the book.
mac.wins[1]?.own = r(1721, 113, 800, 600)
mac.wins[1]?.refuses = true
var book3 = DesktopWindowLedger.Book<Int>()
let refusedOut = VA.moveAllOut([(id: CGWindowID(1), w: 1)], homes: &homes, area: vdArea, mainArea: mainArea, on: &mac, into: &book3)
check(refusedOut.home == 0 && book3.isEmpty && mac.wins[1]?.own == r(1721, 113, 800, 600), "out: one that refuses its way home: left to macOS")
mac.wins[1]?.refuses = false
mac.wins[1]?.fullScreen = true
mac.wins[1]?.leaves = false
check(VA.goHome(1, 1, home: r(356, 210, 800, 600), area: vdArea, on: &mac, into: &book3) == .fullScreen, "home: one that will not leave full screen: left")
mac.wins[1]?.fullScreen = false
mac.wins[1]?.answers = false
check(VA.goHome(1, 1, home: r(356, 210, 800, 600), area: vdArea, on: &mac, into: &book3) == .gone, "home: its app not answering: gone")
var h2 = VA.Homes()
h2.brought(3, from: r(1, 2, 3, 4)); h2.brought(3, from: r(5, 6, 7, 8))
check(h2.home(3) == r(5, 6, 7, 8), "homes: brought again from elsewhere: home is where it was this time")
h2.keep([4])
check(h2.isEmpty, "homes: keep only those still there")
check(VA.homeLine(0) == nil && VA.homeLine(1) == "Virtual Desktop: 1 window opened on it from a device went back where it was.", "the home line")

// MARK: The wait for a first window

var waits = VA.Waits()
waits.ask("com.b", at: 1, by: "iPad mini")
waits.ask("com.a", at: 0, by: "iPhone")
check(waits.bundleIDs == ["com.a", "com.b"] && waits.asked["com.b"]?.device == "iPad mini", "waits: in name order, each with its device")
check(waits.expire(at: 29.99).isEmpty, "waits: none ends before its 30 s")
check(waits.expire(at: 30) == ["com.a"] && waits.bundleIDs == ["com.b"], "waits: one ends at its 30 s, taken out")
waits.ask("com.b", at: 20, by: "iPad mini")
check(waits.expire(at: 31).isEmpty && waits.expire(at: 50) == ["com.b"], "waits: asked again, waited for afresh")
waits.ask("com.c", at: 0, by: "x")
waits.took("com.c")
check(waits.isEmpty, "waits: took: waited for no more")
waits.ask("com.z", at: 0, by: "x"); waits.ask("com.y", at: 0, by: "x")
check(waits.expire(at: 3, seconds: 3) == ["com.y", "com.z"], "waits: a test host's own seconds")
waits.ask("com.z", at: 0, by: "x"); waits.ask("com.y", at: 0, by: "x")
check(waits.clear() == ["com.y", "com.z"] && waits.isEmpty, "waits: cleared (the lock, the Virtual Desktop gone), in name order")
check(VA.Waits.seconds == 30, "waits: 30 s")

// MARK: The lines

check(VA.openingLine(app: "Notes", device: "iPad mini") == "Virtual Desktop: opening Notes there for iPad mini; its first window goes onto it when it appears.",
      "the opening line")
check(VA.movedLine(app: "Mail", from: r(40, 60, 1600, 1000), to: r(1512, 25, 1218, 775), fitted: true, device: "iPad mini")
      == "Virtual Desktop: Mail's window moved onto it for iPad mini, from (40,60,1600×1000) to (1512,25,1218×775), made to fit.", "the moved line, fitted")
check(VA.movedLine(app: "Mail", from: r(1, 2, 3, 4), to: r(5, 6, 7, 8), fitted: false, device: "iPhone").hasSuffix("to (5,6,7×8)."), "the moved line, as it was")
check(VA.thereLine(app: "Mail", device: "iPad mini") == "Virtual Desktop: Mail's window is on it already; brought forward for iPad mini.", "the line for one there")
check(VA.pickedLine(app: "Keynote", why: .refused) == "Virtual Desktop: Keynote's window stays where it is (Accessibility did not move it there); picked it as before.",
      "the picked line, refused")
check(VA.pickedLine(app: "Pages", why: .noAccessibility) == "Virtual Desktop: Pages's window stays where it is (Sill needs Accessibility to move windows); picked it as before.",
      "the picked line, no Accessibility")
check(VA.pickedLine(app: "Numbers", why: .fullScreen) == "Virtual Desktop: Numbers's window stays where it is (its window is in full screen); picked it as before.",
      "the picked line, full screen")
check(VA.expiredLine(app: "Pages", seconds: 30) == "Virtual Desktop: Pages showed no window within 30 s; one it opens later stays where macOS puts it.",
      "the wait's line")
check(VA.goneBeforeLine(app: "Pages") == "Virtual Desktop: it went before Pages's window came; that window stays where macOS puts it.", "gone before its window")
check(VA.lookedAwayLine(app: "Pages") == "Virtual Desktop: no device looks at it any more; Pages's window stays where macOS put it.",
      "the devices look elsewhere as its window comes, at none of the Desktop's stops")

// MARK: TEST ONLY: a test host's said apps (SILL_TEST_VD_APPS)

do {
    let f = VA.TestApps.parse("A:open:10x10@0,0:nofull;B:open:10x10@0,0:stays;C:open:10x10@0,0")
    check(f?.mac.noFullScreen == [9001] && f?.mac.stays == [9002] && f?.mac.fullScreen == [], "test apps: one without full screen, one that says yes and stays")
}
let spec = "Notes:closed:1100x700@200,150:1.5; Mail:open:1600x1000@40,60;Pages:closed:never;Keynote:open:1280x800@100,100:refuses;Numbers:open:1512x982@0,0:full;wait=3"
let said = VA.TestApps.read(environment: ["SILL_TEST_VD_APPS": spec], testHost: true, on: true)
check(said.apps?.apps.map(\.name) == ["Notes", "Mail", "Pages", "Keynote", "Numbers"] && said.apps?.wait == 3, "test apps: five and the wait")
check(said.line == "Test apps: Notes (closed), Mail (open), Pages (closed), Keynote (open), Numbers (open) said, never opened, moved or activated (SILL_TEST_VD_APPS); the wait for a first window 3 s.",
      "test apps: the line (\(said.line ?? "nil"))")
if let t = said.apps {
    check(t.apps.map(\.id) == [9001, 9002, 9003, 9004, 9005] && t.app("me.saffer.sill.test.notes")?.after == 1.5
          && t.app("me.saffer.sill.test.pages")?.frame == nil && t.app("me.saffer.sill.test.mail")?.frame == r(40, 60, 1600, 1000),
          "test apps: ids, bundle IDs no app has, frames and seconds")
    check(Set(t.mac.frames.keys) == [9002, 9004, 9005] && t.mac.refuses == [9004] && t.mac.fullScreen == [9005],
          "test apps: the open ones on screen, refusing and in full screen as said")
    check(t.windows("me.saffer.sill.test.mail") == [VA.Window(id: 9002, frame: r(40, 60, 1600, 1000), main: true)]
          && t.windows("me.saffer.sill.test.notes").isEmpty, "test apps: an open app's window, a closed one's none")
    var m = t
    check(m.appear("me.saffer.sill.test.notes") && m.mac.frames[9001] == r(200, 150, 1100, 700) && !m.appear("me.saffer.sill.test.pages"),
          "test apps: a closed app's window appears; one that never shows one does not")
    m.mac.screens = screens
    check(m.mac.visibleArea(around: r(100, 100, 10, 10)) == r(0, 33, 1512, 949) && m.mac.visibleArea(around: r(1600, 100, 10, 10)) == r(1512, 33, 1218, 767),
          "test apps: each said display's visible area under a 33-point menu bar")
    check(!m.mac.put(9004, at: r(1600, 100, 10, 10)) && m.mac.frames[9004] == r(100, 100, 1280, 800) && m.mac.setPosition(9004, .zero) == .refused(-25200),
          "test apps: one that refuses keeps its frame")
    check(m.mac.put(9999, at: r(0, 0, 1, 1)), "test apps: no such window: nothing left to move")
    check(m.mac.leaveFullScreen(9005) && !m.mac.isFullScreen(9005), "test apps: full screen left when asked")
    check(m.windows(on: vdD, among: screens).isEmpty && m.windows(on: mainD, among: screens).map(\.id) == [9001, 9002, 9004, 9005],
          "test apps: the windows on a display, in window ID order")
    var homes3 = VA.Homes()
    check(VA.bring(9002, 9002, virtualDesktop: vdD, area: r(1512, 33, 1218, 767), screens: screens, on: &m.mac, homes: &homes3)
          == .moved(r(1512, 33, 1218, 767)), "test apps: the said window brought over through the same rule, made to fit")
}
// One of one size, and one running without a window (Noah's Calculator and Dock cases, 2026-12-24).
if var t = VA.TestApps.parse("Calculator:closed:230x408@200,150:1:fixed;Maps:open:900x600@40,60:fixed;Safari:bare:1100x700@200,150:2") {
    check(t.apps.map(\.fixed) == [true, true, false] && t.apps.map(\.bare) == [false, false, true] && t.apps.map(\.open) == [false, true, false]
          && t.app("me.saffer.sill.test.safari")?.after == 2 && t.mac.fixed == [9002], "test apps: of one size, and running without a window")
    check(!t.mac.put(9002, at: r(100, 100, 1000, 700)) && t.mac.frames[9002] == r(100, 100, 900, 600)
          && t.mac.setSize(9002, CGSize(width: 1000, height: 700)) == .refused(-25200) && t.mac.put(9002, at: r(5, 6, 900, 600)) && t.mac.frames[9002] == r(5, 6, 900, 600),
          "test apps: one of one size takes a place and no other size")
    check(t.appear("me.saffer.sill.test.safari") && t.mac.frames[9003] == r(200, 150, 1100, 700), "test apps: one without a window shows one when asked")
} else { check(false, "test apps: of one size, or without a window: parsed") }
check(VA.TestApps.read(environment: ["SILL_TEST_VD_APPS": "Safari:bare:1100x700@200,150:2"], testHost: true, on: true).line?.hasPrefix("Test apps: Safari (without a window) said") == true,
      "test apps: one without a window, said so")
check(VA.TestApps.asBeforeLine(app: "Notes") == "Test apps: Notes picked as before: its first window would stream alone (TEST ONLY: nothing opened or picked).",
      "test apps: picked as before, said")
for bad in ["Notes", "Notes:open", "Notes:open:1100x700", "Notes:open:0x700@1,1", "Notes:open:1100x700@a,1", "Notes:open:1100x700@1,1:bounce",
            "Notes:closed:never:2", "Notes:closed:1100x700@200,150", "Notes:closed:1100x700@200,150:61", "Notes:closed:1100x700@200,150:-1",
            "No tes:open:1100x700@1,1", "Notes:open:1100x700@1,1;notes:open:1100x700@1,1", "wait=0;Notes:closed:never", "wait=121;Notes:closed:never",
            "wait=3", "Notes:shut:never", ":open:1100x700@1,1", "Notes:open:1100x700@1,1,2",
            "Notes:closed:1100x700@200,150:1:full", "Notes:bare:never", "Notes:bare:1100x700@200,150"] {
    check(VA.TestApps.parse(bad) == nil, "test apps: \(bad) refused whole")
}
check(VA.TestApps.read(environment: [:], testHost: true, on: true).apps == nil && VA.TestApps.read(environment: [:], testHost: true, on: true).line == nil,
      "test apps: nothing without the variable, and no line")
check(VA.TestApps.read(environment: ["SILL_TEST_VD_APPS": spec], testHost: false, on: true).apps == nil
      && VA.TestApps.read(environment: ["SILL_TEST_VD_APPS": spec], testHost: true, on: false).apps == nil
      && VA.TestApps.read(environment: ["SILL_TEST_VD_APPS": spec], testHost: true, on: false).line?.hasSuffix("(SILL_TEST_VIRTUAL_DESKTOP=1).") == true,
      "test apps: only on a test host whose Virtual Desktop is said, a line otherwise")
check(VA.TestApps.read(environment: ["SILL_TEST_VD_APPS": "Notes"], testHost: true, on: true).line?.hasPrefix("SILL_TEST_VD_APPS=Notes ignored:") == true,
      "test apps: a spec that does not parse: ignored, said")

// MARK: The words (VirtualDesktopWords: the device's, for a Mac on Sill 0.7.x; the Mac's row went on 2026-12-15)

check(VirtualDesktopWords.appsRow == "Open Apps on the Virtual Desktop", "the device's row")
check(VirtualDesktopWords.appsPanelFootnote(virtualDesktopOn: true)
      == "An app you open from the Apps list while you’re on the Virtual Desktop opens there. One that’s open already moves its window over, and back when the Virtual Desktop goes.",
      "the device's footnote, the Virtual Desktop on")
check(VirtualDesktopWords.appsPanelFootnote(virtualDesktopOn: false) == "With Virtual Desktop on, an app you open from the Apps list while you’re on it opens there.",
      "the device's footnote, the Virtual Desktop off")

// MARK: 20,000 random windows placed

var seeded: UInt64 = 0x5EED_0D0C_A7E5
func next() -> Double {
    seeded = seeded &* 6364136223846793005 &+ 1442695040888963407
    return Double(seeded >> 11) / Double(1 << 53)
}
func rnd(_ a: Double, _ b: Double) -> CGFloat { CGFloat(a + (b - a) * next()) }
var placedBad: [String] = []
for i in 0..<20_000 {
    let from = r(rnd(-3000, 3000).rounded(), rnd(0, 60).rounded(), rnd(800, 3000).rounded(), rnd(600, 1700).rounded())
    let to = r(rnd(-3000, 6000), rnd(0, 60), rnd(540, 4096), rnd(540, 4096))
    let f = r(from.minX + rnd(-200, Double(from.width)), from.minY + rnd(-100, Double(from.height)), rnd(100, 3000).rounded(), rnd(100, 2000).rounded())
    let p = VA.placed(f, from: from, to: to)
    let w = min(f.width, to.width.rounded(.down)), h = min(f.height, to.height.rounded(.down))
    var why: [String] = []
    if p.width != w || p.height != h { why.append("size \(p.size) not \(w)×\(h)") }
    if p.minX != p.minX.rounded() || p.minY != p.minY.rounded() { why.append("not whole points") }
    // Inside the area each way (to a point's rounding), the corner at its corner where it was held.
    if p.minX < to.minX - 0.5 || p.maxX > to.maxX + 0.5 || p.minY < to.minY - 0.5 || p.maxY > to.maxY + 0.5 { why.append("outside \(to)") }
    if f.width > to.width.rounded(.down), p.minX != to.minX.rounded() { why.append("a held width not at the corner") }
    // The same share of the room each way, for a window inside its own area that fits the new one.
    if from.contains(f), f.width < from.width, f.width <= to.width.rounded(.down) - 1 {
        let s0 = (f.minX - from.minX) / (from.width - f.width), s1 = (p.minX - to.minX) / (to.width - p.width)
        if abs(s0 - s1) * (to.width - p.width) > 0.51 { why.append("share \(s0) → \(s1)") }
    }
    if !why.isEmpty, placedBad.count < 5 { placedBad.append("#\(i) \(f) \(from) → \(to): \(p) \(why)") }
}
check(placedBad.isEmpty, "20,000 random windows placed: its size, whole points, inside the area, at its corner where held, the same share "
      + (placedBad.isEmpty ? "" : "\(placedBad)"))

// MARK: 2,000 random sessions

// Windows on the main display and the Virtual Desktop; apps picked from the Apps list (bring), some refusing, some keeping
// themselves where they are, some that cannot be resized; the person moving windows on the Mac; the Virtual Desktop going
// (moveAllOut) and returning (bringBack). Judged against the rules' sentences.
var sessionBad: [String] = []
var counts = (brought: 0, refused: 0, home: 0, back: 0, theirs: 0, forgotten: 0)
for s in 0..<2_000 {
    var m = Mac()
    var homes = VA.Homes()
    var book = DesktopWindowLedger.Book<Int>()
    var onVD = true
    var brought: [Int: CGRect] = [:]       // the model: each window brought over and where it was
    let n = 2 + Int(next() * 5)
    for id in 1...n {
        var x = Mac.Win(own: r(rnd(0, 900).rounded(), rnd(38, 500).rounded(), rnd(200, 1500).rounded(), rnd(150, 900).rounded()))
        switch Int(next() * 8) {
        case 0: x.refuses = true
        case 1: x.stays = true
        case 2: x.fixedSize = true
        default: break
        }
        if next() < 0.25, var f = x.own { f.origin = CGPoint(x: 1512 + rnd(0, 300).rounded(), y: rnd(25, 200).rounded()); x.own = f }
        m.wins[id] = x
    }
    func fail(_ what: String) { if sessionBad.count < 5 { sessionBad.append("session \(s): \(what)") } }
    for _ in 0..<(4 + Int(next() * 12)) {
        let id = 1 + Int(next() * Double(n))
        switch Int(next() * 10) {
        case 0...4 where onVD:
            // An app picked from the Apps list: its window brought over, unless it is there already.
            guard let f = m.wins[id]?.own else { continue }
            if DesktopWindowLedger.isOn(f, vdD, among: screens) { continue }
            let got = VA.bring(CGWindowID(id), id, virtualDesktop: vdD, area: vdArea, screens: screens, on: &m, homes: &homes)
            let x = m.wins[id]!
            if x.refuses || x.stays {
                if got != .refused || homes.home(CGWindowID(id)) != brought[id] { fail("window \(id) refused, yet \(got)") }
                counts.refused += 1
            } else if case .moved(let took) = got {
                if !DesktopWindowLedger.isOn(took, vdD, among: screens) { fail("window \(id) said moved, not on it") }
                if !x.fixedSize, !vdArea.insetBy(dx: -0.5, dy: -0.5).contains(took) { fail("window \(id) outside the area: \(took)") }
                if homes.home(CGWindowID(id)) != f { fail("window \(id): its home not where it was") }
                brought[id] = f
                counts.brought += 1
            } else {
                fail("window \(id) not moved: \(got)")
            }
        case 5...6:
            // The person moves a window on the Mac (onto the other display, or along this one).
            guard var x = m.wins[id], var f = x.own else { continue }
            f.origin = next() < 0.5 || !onVD ? CGPoint(x: rnd(0, 700).rounded(), y: rnd(38, 400).rounded())
                                             : CGPoint(x: 1512 + rnd(0, 400).rounded(), y: rnd(25, 300).rounded())
            x.own = f; m.wins[id] = x
        case 7...8 where onVD:
            // The Virtual Desktop goes: the windows on it out.
            let there = (1...n).filter { m.wins[$0]?.own.map { DesktopWindowLedger.isOn($0, vdD, among: screens) } == true }
            let before = there.map { (id: $0, f: m.wins[$0]!.own!) }
            let out = VA.moveAllOut(there.map { (id: CGWindowID($0), w: $0) }, homes: &homes, area: vdArea, mainArea: mainArea, on: &m, into: &book)
            for (id, _) in before {
                let x = m.wins[id]!
                if let home = brought[id] {
                    if !x.refuses, !x.stays, !WindowRestore.same(x.own!.origin, home.origin) { fail("window \(id) not back where it was: \(x.own!) not \(home)") }
                    if !x.refuses, !x.stays { counts.home += 1 }
                } else if !x.refuses, !x.stays, !x.fixedSize, x.own!.width <= mainArea.width, x.own!.height <= mainArea.height,
                          !mainArea.insetBy(dx: -0.5, dy: -0.5).contains(x.own!) {
                    fail("window \(id), left there, not inside the main display's area: \(x.own!)")
                }
            }
            for id in brought.keys where !there.contains(id) { brought[id] = nil; counts.forgotten += 1 }
            if Set(homes.frames.keys.map { Int($0) }) != Set(brought.keys) { fail("homes \(homes.frames.keys.sorted()) not the model's \(brought.keys.sorted())") }
            if out.of != there.count - before.filter({ brought[$0.id] != nil }).count { fail("counted \(out.of) of the rest, not \(there.count)") }
            onVD = false
        case 9 where !onVD:
            // It returns: each window Sill moved off, still where Sill put it, back to its place there.
            let kept = book.count
            var untouched: [Int: CGRect] = [:]
            for (id, item) in book.items {
                if let own = m.wins[item.handle]?.own, WindowRestore.same(own, item.entry.put) { untouched[Int(id)] = item.entry.was }
            }
            _ = DesktopWindowLedger.bringBack(&book, area: vdArea, on: &m)
            for (id, was) in untouched {
                let x = m.wins[id]!
                if !x.refuses, !x.stays, !x.fixedSize, !WindowRestore.same(x.own!, was) { fail("window \(id) not back at its place: \(x.own!) not \(was)") }
                if !x.refuses, !x.stays, !x.fixedSize { counts.back += 1 }
            }
            counts.theirs += kept - untouched.count
            onVD = true
        default:
            break
        }
    }
}
check(sessionBad.isEmpty, "2,000 random sessions: brought over and on it, inside its area, home kept; refused where refused; back where it was as it "
      + "goes; the rest to the main display; brought windows moved off it forgotten; back to their places when it returns "
      + "(\(counts.brought) brought, \(counts.refused) refused, \(counts.home) went home, \(counts.back) came back, \(counts.theirs) left as the person's, "
      + "\(counts.forgotten) forgotten) " + (sessionBad.isEmpty ? "" : "\(sessionBad)"))
check(counts.brought > 1_000 && counts.refused > 100 && counts.home > 300 && counts.back > 100 && counts.theirs > 10 && counts.forgotten > 10,
      "every rule exercised in the sessions (\(counts))")

print("\(passed) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
