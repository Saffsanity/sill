// How Settings' menus move, what going back finds, and how the first screen looks (docs/settings-pane-plan.md, "Menus"; Noah,
// 2026-12-22, on his iPhone Duo's cover: "Look is cluttered and looks worse than the old UI. When entering menus, text size
// shifts and it looks unnatural. Another issue is in sub menus the titles are close to the return to main settings button …
// Also going backwards to main settings page doesnt remember your location from before when it should").
// SettingsMotion and SettingsPlace(Memory) from iOSClient/SettingsPlace.swift, played on a model of the pane's rows at the
// Duo's sizes; SettingsLook from iOSClient/SettingsLook.swift; then SettingsPager.swift and HostSettingsPanel.swift (the two
// arguments) as text.
//   swiftc -O iOSClient/SettingsMenus.swift iOSClient/SettingsFavorites.swift iOSClient/SettingsPlace.swift iOSClient/SettingsLook.swift Tests/checks/settings-look/main.swift -o .build/checks/settings-look/check
import Foundation
import CoreGraphics

typealias Place = SettingsPlace
typealias Mark = SettingsPlace.Mark
typealias Seen = SettingsPlace.Seen
typealias Page = SettingsMenus.Page
typealias Look = SettingsLook
var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if !ok { fails += 1; print("FAIL", name) } else { passes += 1; print("ok  ", name) } }
func near(_ a: CGFloat, _ b: CGFloat, _ by: CGFloat = 0.01) -> Bool { abs(a - b) <= by }

// MARK: - A page over the first screen

for width: CGFloat in [320, 382, 466, 594, 678, 669, 951, 1024, 1366] {
    check("\(Int(width)): with no page the first screen is in its place, clear", SettingsMotion.first(width: width, open: false, pull: 0) == 0
          && SettingsMotion.shade(open: false, pull: 0) == 0)
    check("\(Int(width)): under a page it stands three tenths of the width toward the leading edge, darker",
          near(SettingsMotion.first(width: width, open: true, pull: 0), -0.3 * width) && SettingsMotion.shade(open: true, pull: 0) == 0.35)
    check("\(Int(width)): a page nobody draws back is in its place", SettingsMotion.page(width: width, pull: 0) == 0)
    var last = (first: -CGFloat.infinity, page: -CGFloat.infinity, shade: Double.infinity)
    for step in 0...20 {
        let pull = CGFloat(step) / 20
        let first = SettingsMotion.first(width: width, open: true, pull: pull), page = SettingsMotion.page(width: width, pull: pull)
        let shade = SettingsMotion.shade(open: true, pull: pull)
        check("\(Int(width)) drawn back \(pull): the page with the finger, the first screen coming, clearing",
              near(page, width * pull) && first > last.first && page > last.page && shade < last.shade)
        // Never a gap between them: the first screen reaches under the page.
        check("\(Int(width)) drawn back \(pull): no gap between them", first + width >= page - 0.01)
        last = (first, page, shade)
    }
    check("\(Int(width)) drawn all the way: the first screen in its place, clear", near(SettingsMotion.first(width: width, open: true, pull: 1), 0)
          && SettingsMotion.shade(open: true, pull: 1) == 0 && SettingsMotion.page(width: width, pull: 1) == width)
    check("\(Int(width)): past either end is that end", SettingsMotion.page(width: width, pull: 1.4) == width && SettingsMotion.page(width: width, pull: -0.2) == 0
          && near(SettingsMotion.first(width: width, open: true, pull: 1.4), 0)
          && near(SettingsMotion.first(width: width, open: true, pull: -0.2), -0.3 * width))
}
check("the page's edge casts a shadow", SettingsMotion.edge == 12)

// MARK: - A place

func seen(_ top: CGFloat, _ from: CGFloat, _ height: CGFloat = 44, _ room: CGFloat = 500) -> Seen { Seen(top: top, from: from, height: height, room: room) }
check("how far the rows are scrolled", seen(100, 340).scrolled == 240 && seen(12, 12).scrolled == 0)
check("whole in view", seen(0, 300).whole && seen(456, 700).whole && !seen(457, 700).whole && !seen(-1, 300).whole)
check("how far down the room", seen(0, 9).share == 0 && seen(456, 900).share == 1 && near(seen(228, 900).share, 0.5)
      && seen(-20, 300).share == 0 && seen(480, 900).share == 1)
check("a group as tall as the room or taller: its top", seen(30, 300, 500, 500).share == 0 && seen(30, 300, 700, 500).share == 0)

let menu = Mark.menu(.look), full = Mark.row(.fullScreen), stream = Mark.row(.stream), version = Mark.row(.version)
let mute = Mark.favorite(.mute)
check("scrolled down a long list of favorites: the favorite whole in view", Place.left([stream: seen(-300, 12, 200), mute: seen(20, 332), menu: seen(300, 612)])
      == Place(mark: mute, share: seen(20, 332).share))
check("one deleted is no place", {
    var m = SettingsPlaceMemory()
    m.laidOut("a", at: 0)
    for (mark, from) in [(mute, CGFloat(332)), (menu, 612)] { m.stands(mark, seen(from, from), layout: "a", at: 0) }
    for (mark, from) in [(mute, CGFloat(332)), (menu, 612)] { m.stands(mark, seen(from - 312, from), layout: "a", at: 2) }
    let there = m.place?.mark
    m.gone(mute)
    return there == mute && m.place?.mark == menu
}())
check("rows at their top are left nowhere", Place.left([stream: seen(12, 12, 200), full: seen(212, 212)]) == nil && Place.left([:]) == nil)
check("scrolled: the first row whole in view", Place.left([stream: seen(-188, 12, 200), full: seen(12, 212), menu: seen(300, 500)])
      == Place(mark: full, share: seen(12, 212).share))
check("one cut at the top is not it", Place.left([full: seen(-10, 212), menu: seen(300, 522)]) == Place(mark: menu, share: seen(300, 522).share))
check("none whole (a group taller than the room): the one that reaches in, at the top",
      Place.left([stream: seen(-300, 12, 200), full: seen(-100, 212, 900)]) == Place(mark: full, share: 0))
check("scrolled past everything known: nowhere", Place.left([stream: seen(-300, 12, 200)]) == nil)
check("half a point is a rounding, not a scroll", Place.left([full: seen(11.6, 12)]) == nil && Place.left([full: seen(10, 12)]) != nil)
check("rows that fit (no scroll view) say nothing", Place.left([full: seen(-10, 212, 44, 0), menu: seen(30, 212, 44, 0)]) == nil)
check("a menu tapped among scrolled rows: where it stood", Place.opening(.look, [menu: seen(300, 722)]) == Place(mark: menu, share: seen(300, 722).share))
check("tapped with the rows at their top: only brought into view", Place.opening(.look, [menu: seen(300, 300)]) == Place(mark: menu, share: nil))
check("a menu never seen (opened by a key): brought into view", Place.opening(.look, [:]) == Place(mark: menu, share: nil)
      && Place.opening(.look, [menu: seen(300, 722, 44, 0)]) == Place(mark: menu, share: nil))

// MARK: - The pane's rows, as a model

/// One screen's rows in one layout: each mark's top from the first row's and its height, the scroll view's height; what a
/// finger, a layout and `ScrollViewReader.scrollTo` do to how far they are scrolled.
struct Pane {
    let key: String
    let room: CGFloat
    var rows: [(mark: Mark, from: CGFloat, height: CGFloat)] = []
    var length: CGFloat = 0
    var scrolled: CGFloat = 0
    var most: CGFloat { max(0, length - room) }

    init(_ key: String, room: CGFloat, card: CGFloat, notes: CGFloat, menu height: CGFloat) {
        self.key = key
        self.room = room
        var y: CGFloat = 12
        func add(_ mark: Mark, _ h: CGFloat) { rows.append((mark, y, h)); y += h }
        add(.row(.notices), 0)
        add(.row(.stream), card + notes)
        add(.row(.fullScreen), 98)
        y += 28
        for page in Page.allCases where page != .pencil { add(.menu(page), height); y += 0.5 }
        y += 12
        add(.row(.version), 30)
        length = y
    }

    func seen(_ mark: Mark) -> Seen {
        let r = rows.first { $0.mark == mark }!
        return Seen(top: r.from - scrolled, from: r.from, height: r.height, room: most > 0 ? room : 0)
    }
    func tell(_ memory: inout SettingsPlaceMemory, at time: Double) { for r in rows { memory.stands(r.mark, seen(r.mark), layout: key, at: time) } }
    mutating func drag(to y: CGFloat) { scrolled = min(max(y, 0), most) }
    /// `ScrollViewReader.scrollTo`: the mark's point at `share` of its height on the room's point at the same share; nil, the
    /// least scroll that shows it whole.
    mutating func go(_ place: Place?) {
        guard let place, let r = rows.first(where: { $0.mark == place.mark }) else { return }
        if let share = place.share { drag(to: r.from + share * r.height - share * room) } else {
            if r.from < scrolled { drag(to: r.from) } else if r.from + r.height > scrolled + room { drag(to: r.from + r.height - room) }
        }
    }
}
// The current look at the Duo's sizes, about as the photos measure it: the cover upright and sideways, the inner screen
// upright (every row but the last few in view) and the book pose, whose trailing page has the menus.
func cover() -> Pane { Pane("cover", room: 515, card: 133, notes: 128, menu: 64) }
func side() -> Pane { Pane("side", room: 303, card: 133, notes: 88, menu: 56) }
func inner() -> Pane { Pane("inner", room: 788, card: 133, notes: 88, menu: 56) }
func tall() -> Pane { Pane("tall", room: 2000, card: 133, notes: 88, menu: 56) }

/// A finger scrolls the rows to `y` in thirty steps from `time`.
func scroll(_ pane: inout Pane, to y: CGFloat, _ memory: inout SettingsPlaceMemory, from time: Double) {
    let start = pane.scrolled
    for step in 1...30 {
        pane.drag(to: start + (y - start) * CGFloat(step) / 30)
        pane.tell(&memory, at: time + Double(step) / 60)
    }
}
/// The pane laid out as `next` at `time`, its scroll view made anew at its top (a fold) or at the same distance down (a turn
/// in one column), then back where the memory says, as SettingsPlaceKeeper does it.
func layOut(_ next: Pane, keeping: CGFloat? = nil, _ memory: inout SettingsPlaceMemory, at time: Double) -> Pane {
    var pane = next
    if let keeping { pane.drag(to: keeping) }
    pane.tell(&memory, at: time)
    memory.laidOut(pane.key, at: time)
    pane.go(memory.place)
    pane.tell(&memory, at: time + 0.02)
    return pane
}
func whole(_ pane: Pane, _ mark: Mark) -> Bool { pane.most == 0 || pane.seen(mark).whole }

for page in Page.allCases where page != .pencil {
    let mark = Mark.menu(page)
    // Scrolled so the menu is in view, tapped; closed and folded any way; back.
    for down: CGFloat in [40, 200, 330, 470] {
        var memory = SettingsPlaceMemory()
        var pane = cover()
        pane.tell(&memory, at: 0)
        let row = pane.rows.first { $0.mark == mark }!
        scroll(&pane, to: row.from - down, &memory, from: 2)
        let left = pane.scrolled
        guard pane.seen(mark).whole else { continue }
        memory.opens(page)
        for (n, next) in [side(), inner(), tall(), side()].enumerated() {
            pane = layOut(next, keeping: n % 2 == 0 ? pane.scrolled : nil, &memory, at: 10 + Double(n))
            check("\(page), left \(Int(down)) down the cover, laid out as \(next.key): its row whole in view", whole(pane, mark))
        }
        pane = layOut(cover(), &memory, at: 20)
        check("\(page), left \(Int(down)) down the cover, four layouts later the cover again: exactly where it was", near(pane.scrolled, left, 0.5))
    }
}

// The rows scrolled, no menu opened.
var memory = SettingsPlaceMemory()
var pane = cover()
pane.tell(&memory, at: 0)
check("a pane just opened: its top", memory.place == nil)
scroll(&pane, to: 420, &memory, from: 2)
check("scrolled: the first row whole in view", memory.place?.mark == .menu(.picture) || memory.place?.mark == .menu(.sound))
let at420 = pane.scrolled, scrolledMemory = memory
pane = layOut(tall(), &memory, at: 5)
check("unfolded where everything fits: nothing scrolls", pane.scrolled == 0)
let where420 = memory.place
memory.stands(stream, Seen(top: 12, from: 12, height: 300, room: 0), layout: "tall", at: 5.9)
check("a row there grown a little later: nothing scrolled, so nothing left", memory.place == where420 && where420 != nil)
memory.stands(stream, Seen(top: 2, from: 12, height: 300, room: 0), layout: "tall", at: 5.95)
check("rows that fit, pulled a little by a finger: nothing left there either", memory.place == where420)
do {
    // A row that first says where it stands once that layout has settled, as a long page's last ones may.
    var late = scrolledMemory
    late.laidOut("taller", at: 5)
    late.stands(stream, Seen(top: 12, from: 12, height: 300, room: 0), layout: "taller", at: 5.9)
    check("a row heard late where everything fits: nothing scrolled, so nothing left", late.place == where420)
}
pane = layOut(cover(), &memory, at: 6)
check("folded again without a touch: where it was, not the top", near(pane.scrolled, at420, 0.5))
pane = layOut(side(), keeping: pane.scrolled, &memory, at: 7)
let sideways = pane.scrolled
pane = layOut(cover(), keeping: pane.scrolled, &memory, at: 7.2)
check("turned and back at once: where it was", near(pane.scrolled, at420, 0.5) && sideways > 0)

// What a new layout says of itself is not the person's.
memory = SettingsPlaceMemory()
pane = cover()
pane.tell(&memory, at: 0)
scroll(&pane, to: 420, &memory, from: 2)
let kept = memory.place
var fresh = inner()
fresh.tell(&memory, at: 9)
check("a new layout at its top changes nothing", memory.place == kept && kept != nil)
fresh.drag(to: 60)
fresh.tell(&memory, at: 9 + SettingsPlaceMemory.settle - 0.05)
check("nor what it scrolls while it settles", memory.place == kept)
fresh.drag(to: 20)
fresh.tell(&memory, at: 9 + SettingsPlaceMemory.settle + 0.05)
check("a scroll after that does", memory.place != kept)
check("the settling covers the pane's motions", SettingsPlaceMemory.settle > 0.45 && SettingsPlaceMemory.settle < 1)

// A menu's place holds until the rows are scrolled again.
memory = SettingsPlaceMemory()
pane = cover()
pane.tell(&memory, at: 0)
scroll(&pane, to: 500, &memory, from: 2)
memory.opens(.files)
let files = memory.place
check("a menu opened: its row", files?.mark == .menu(.files))
pane.tell(&memory, at: 5)
check("back, untouched: still it", memory.place == files)
scroll(&pane, to: 0, &memory, from: 6)
check("then scrolled to the top: the top", memory.place == nil)
pane = layOut(side(), keeping: 0, &memory, at: 9)
check("and a turn stays there", pane.scrolled == 0)

// Settings closed and opened: another opening is another layout, the same place.
memory = SettingsPlaceMemory()
pane = cover()
pane.tell(&memory, at: 0)
scroll(&pane, to: 500, &memory, from: 2)
memory.opens(.recording)
let closedAt = pane.scrolled
struct Opening: Hashable { let n: Int; let key: String }
var reopened = cover()
for r in reopened.rows { memory.stands(r.mark, reopened.seen(r.mark), layout: Opening(n: 2, key: "cover"), at: 60) }
memory.laidOut(Opening(n: 2, key: "cover"), at: 60)
reopened.go(memory.place)
check("Settings opened again: where it was left", near(reopened.scrolled, closedAt, 0.5) && reopened.scrolled > 0)

// MARK: - Opened again as it was closed: each scroll view begins where its rows stood (SettingsStarts)

/// Settings opened as `n` with `panes` (one, or the two around a fold) in `shape`: where each begins, as the scroll views are made.
func openAgain(_ starts: inout SettingsStarts, _ n: Int, _ shape: String, _ panes: [Pane]) -> [CGFloat] {
    panes.map { p in
        starts.laidOut(n, shape)
        return (starts.start(p.key) ?? 0) * p.most
    }
}
/// What the scroll views say of themselves once they stand there, and after each scroll.
func say(_ starts: inout SettingsStarts, _ panes: [Pane]) {
    for p in panes where p.most > 0 { starts.stands(p.key, scrolled: p.scrolled); starts.goes(p.key, furthest: p.most) }
}
do {
    var starts = SettingsStarts()
    check("the first opening: at its top, and its rows not known to scroll", openAgain(&starts, 1, "a", [cover()]) == [0] && !starts.scrolls("cover") && !starts.begins)
    pane = cover()
    say(&starts, [pane])
    pane.drag(to: 300); say(&starts, [pane])
    _ = openAgain(&starts, 1, "a", [pane])
    check("drawn again as it is used: still the first opening", !starts.begins && starts.start("cover") == nil)
    let again = openAgain(&starts, 2, "a", [cover()])
    check("opened again, the same size: where its rows stood, and nothing scrolled there", near(again[0], 300, 0.5) && starts.begins && starts.scrolls("cover"))
    say(&starts, [pane])
    check("asked again while it is open, whatever its rows do: the same", { pane.drag(to: 40); say(&starts, [pane]); return near((starts.start("cover") ?? 0) * pane.most, 300, 0.5) }())
    check("a third time: where the second left them", near(openAgain(&starts, 3, "a", [cover()])[0], 40, 0.5))
    say(&starts, [cover()])
    check("left at their top: the top, and known to scroll", openAgain(&starts, 4, "a", [cover()]) == [0] && starts.start("cover") == nil && starts.begins && starts.scrolls("cover"))
    pane.drag(to: 9_999); say(&starts, [pane])
    check("left at their end: the end, no further", near(openAgain(&starts, 5, "a", [cover()])[0], pane.most, 0.5) && starts.start("cover") == 1)
    say(&starts, [pane])
    check("folded while it is open: by the row, as SettingsPlaceMemory has it", openAgain(&starts, 5, "b", [inner()]) == [0] && !starts.begins && !starts.scrolls("inner") && !starts.scrolls("cover"))
    var other = inner(); other.drag(to: 25); say(&starts, [other])
    check("a row of the layout before, heard late, is known for one", !starts.isNow(5, "a") && !starts.isNow(4, "b") && starts.isNow(5, "b"))
    check("closed there and opened there: where they stood there", near(openAgain(&starts, 6, "b", [inner()])[0], 25, 0.5) && starts.begins)
    check("closed there and opened in another shape: by the row", openAgain(&starts, 7, "a", [cover()]) == [0] && !starts.begins)
    // Around the fold two scroll views, each its own place.
    var left = side(), right = cover()
    _ = openAgain(&starts, 8, "book", [left, right]); left.drag(to: 200); right.drag(to: 90); say(&starts, [left, right])
    let two = openAgain(&starts, 9, "book", [side(), cover()])
    check("two around a fold: each its own", near(two[0], 200, 0.5) && near(two[1], 90, 0.5))
    // Rows that fit have no scroll view and say nothing.
    _ = openAgain(&starts, 10, "tall", [tall()]); say(&starts, [tall()])
    check("rows that fit: looked at again whether they do", openAgain(&starts, 11, "tall", [tall()]) == [0] && !starts.scrolls("tall"))
    _ = openAgain(&starts, 12, "a", [cover()]); say(&starts, [cover()])
    _ = openAgain(&starts, 13, "a", [tall()])          // fewer rows: they fit, and nothing is said
    _ = openAgain(&starts, 14, "a", [cover()])
    check("rows that scrolled once and fitted since: looked at again too", starts.begins && !starts.scrolls("cover"))
}

// Opened with the rows at their top, and the menu in view there: the top, on a screen that shows it there too.
memory = SettingsPlaceMemory()
pane = inner()
pane.tell(&memory, at: 0)
memory.opens(.picture)
pane = layOut(cover(), &memory, at: 5)
check("a menu tapped at the top, still in view at the top of another screen: the top", pane.scrolled == 0)
memory = SettingsPlaceMemory()
pane = inner()
pane.tell(&memory, at: 0)
memory.opens(.connection)
pane = layOut(cover(), &memory, at: 5)
check("one that is not in view there: as far as shows it, no further", pane.seen(.menu(.connection)).whole
      && near(pane.seen(.menu(.connection)).top + pane.seen(.menu(.connection)).height, pane.room, 0.5))

// A fold's halves scroll apart; the half that did not move leaves nothing of an older layout.
memory = SettingsPlaceMemory()
pane = cover()
pane.tell(&memory, at: 0)
scroll(&pane, to: 300, &memory, from: 2)
check("in one column: Full Screen's group or a menu", memory.place != nil)
for at in [5.0, 5.7] { memory.stands(full, seen(220, 220, 98, 400), layout: "book", at: at) }
memory.stands(.menu(.touch), seen(168, 168, 72, 400), layout: "book", at: 5)
memory.stands(.menu(.touch), seen(100, 168, 72, 400), layout: "book", at: 7)
check("the menus' half scrolled: a menu, not what the other half was in one column", memory.place?.mark == .menu(.touch))
memory.stands(.menu(.touch), seen(168, 168, 72, 400), layout: "book", at: 8)
check("and back to its top: the top", memory.place == nil)

// A layout that leaves a row where it was does not tell it again: it stands as before.
memory = SettingsPlaceMemory()
memory.stands(.menu(.files), seen(200, 500), layout: "narrow", at: 0)
memory.laidOut("wide", at: 5)
memory.opens(.files)
check("a menu tapped that this layout never told: as the one before had it", memory.place == Place(mark: .menu(.files), share: seen(200, 500).share))

memory = SettingsPlaceMemory()
pane = cover()
pane.tell(&memory, at: 0)
scroll(&pane, to: 300, &memory, from: 2)
memory.forget()
check("another page's rows: nothing kept", memory.place == nil)

// MARK: - The looks

// The look Sill has until Noah picks one: his pick changes `standard` and this line.
check("the look Sill has: C, on trial in the fixes test build (Noah has not picked yet)", Look.standard == .c && Look.shown == .c)
check("four looks", Look.allCases == [.current, .a, .b, .c])
let everyMenu = Page.allCases, phoneMenus = everyMenu.filter { $0 != .pencil }
let words = ["Virtual Display", "encoding speed", "smoothing", "full screen"]
for look in Look.allCases {
    for menus in [everyMenu, phoneMenus, phoneMenus.filter { $0 != .look && $0 != .files }, [.about], []] {
        check("\(look): every menu that shows, once, in the menus' order (\(menus.count))", look.cards(menus).flatMap { $0 } == menus)
        check("\(look): no empty card (\(menus.count))", look.cards(menus).allSatisfy { !$0.isEmpty })
    }
    check("\(look): one card of menus, or four by subject", look.cards(everyMenu).count == (look == .b ? 4 : 1))
    check("\(look): the heading where a menu has words under its name, and only there", look.heading == !look.lines(words).isEmpty)
    check("\(look): nothing to say of a menu, no line", look.lines([]).isEmpty)
    check("\(look): Full Screen in the everyday card in b alone", look.fullScreenInCard == (look == .b))
    check("\(look): something under the card, at most two notes", (1...2).contains(look.notes.count))
    check("\(look): Full Screen's words, today's but in c its one line", look.fullScreenNote(whole: "Hides Sill’s controls.")
          == (look == .c ? "Swipe in from the left edge to come back." : "Hides Sill’s controls."))
}
check("the notes", Look.current.notes == [.quality, .applies] && Look.a.notes == [.quality] && Look.b.notes == [.now] && Look.c.notes == [.now])
check("the test build's: all of it, on as many lines as it takes", Look.current.lines(words) == ["Virtual Display, encoding speed, smoothing, full screen"])
check("a and b: nothing under a menu's name", Look.a.lines(words).isEmpty && Look.b.lines(words).isEmpty)
check("c: all of it, then without the last, and so on to the first alone",
      Look.c.lines(words) == ["Virtual Display, encoding speed, smoothing, full screen", "Virtual Display, encoding speed, smoothing",
                              "Virtual Display, encoding speed", "Virtual Display"])
check("c: each a line of its own, the first letter a capital", Look.c.lines(["the tour", "What’s New"]) == ["The tour, What’s New", "The tour"])
check("c: a name with a comma in it never cut there", Look.c.lines(["Trackpad Speed", "Hold, Then Drag"]) == ["Trackpad Speed, Hold, Then Drag", "Trackpad Speed"])
for page in everyMenu {
    var here = SettingsMenus.Here()
    here.macHasSound = true; here.camera = true; here.microphone = true; here.iPad = true; here.appIcon = true; here.sendFiles = true
    let items = SettingsMenus.summaryItems(page, here, device: "iPhone"), lines = Look.c.lines(items)
    check("c, \(page): begins with the whole of the test build's line, ends with its first words alone",
          lines.first == SettingsMenus.summary(page, here, device: "iPhone") && lines.first == Look.current.lines(items).first && lines.count == items.count
          && lines.last == items.first.map { SettingsMenus.capitalized($0) })
}
check("b's four cards", Look.b.cards(everyMenu) == [[.picture, .sound], [.touch, .bar, .keyboard, .controllers, .pencil], [.files, .recording], [.connection, .look, .about]])
check("b on an iPhone: the same without the Pencil", Look.b.cards(phoneMenus)[1] == [.touch, .bar, .keyboard, .controllers])
check("every menu in one subject", Look.subjects.flatMap { $0 } == everyMenu)

let applies = Look.applies(device: "iPhone", mac: "Mac mini")
check("Frame Rate is this device's own, the rest every device's",
      applies == "Frame Rate is for this iPhone. The others apply to every device streaming from Mac mini. The stream restarts for a moment.")
check("a rate this row offers over the Mac's limit: it raises that for every device",
      Look.applies(device: "iPhone", mac: "Mac mini", limit: 60)
      == "Frame Rate is for this iPhone, but one above Mac mini’s limit, 60 fps, raises that limit for every device. The others apply to every device streaming from Mac mini. The stream restarts for a moment.")
check("Picture and Display has no Frame Rate, and its note names none",
      Look.appliesAbove(mac: "Mac mini") == "The settings above apply to every device streaming from Mac mini. The stream restarts for a moment.")
let fast = "Ultra and Extreme need the USB cable or very fast Wi-Fi; if the picture lags, step down."
func now(_ fps: Int, _ fastLink: Bool, _ shows: String?) -> String {
    Look.qualityNow(fps: fps, fastLink: fastLink, fastLinkNote: fast, showsNote: shows, applies: applies)
}
check("nothing to say of what is chosen: only that every device gets it", now(60, false, nil) == applies && now(30, false, nil) == applies)
check("120 fps, shown: the rate it takes", now(120, false, nil) == "At 120 fps the stream gets twice Quality’s rate. " + applies)
check("80 fps, shown: a third more, by the bits it really gets", now(80, false, nil) == "At 80 fps the stream gets a third more than Quality’s rate. " + applies)
check("a rate set by hand on the Mac: no share claimed", now(100, false, nil) == "At 100 fps the stream gets more than Quality’s rate. " + applies)
check("120 fps, not shown here: what this device shows instead", now(120, false, "This iPhone shows up to 60 fps.") == "This iPhone shows up to 60 fps. " + applies)
check("a quality that needs the cable: that", now(60, true, nil) == fast + " " + applies)
check("all of it, in order", now(120, true, "This iPhone shows up to 60 fps.") == fast + " This iPhone shows up to 60 fps. " + applies)

// MARK: - The two files that draw it, as text

func source(_ n: Int, _ path: String) -> String {
    let args = CommandLine.arguments
    return (try? String(contentsOfFile: args.count > n ? args[n] : path, encoding: .utf8)) ?? ""
}
let pager = source(1, "iOSClient/SettingsPager.swift"), panel = source(2, "iOSClient/HostSettingsPanel.swift")
let streamScreen = source(3, "iOSClient/StreamScreen.swift")
let client = source(4, "iOSClient/StreamClient.swift")
check("the sources read", pager.count > 5_000 && panel.count > 10_000 && streamScreen.count > 10_000 && client.count > 100_000)
/// The code of a declaration, from its first line to the next blank line at its own depth.
func part(_ text: String, _ from: String, to: String) -> String {
    guard let a = text.range(of: from), let b = text.range(of: to, range: a.upperBound..<text.endIndex) else { return "" }
    return String(text[a.lowerBound..<b.lowerBound])
}
let pagerBody = part(pager, "struct SettingsPager: View {", to: "/// The shadow a page's leading edge casts")
check("the first screen is always there, the page over it", pagerBody.contains("ZStack(alignment: .topLeading) {\n            first\n")
      && pagerBody.contains("if let page, let over {\n                over\n") && !pagerBody.contains("first\n                .id(") && !panel.contains(".id(page)"))
check("nothing inside either is animated by the slide, but a pager in it, which stills its own", pagerBody.contains(".still(!moves)") && pager.contains("    var moves = false\n") && pagerBody.contains(".still(!nests)")
      && pager.contains("        #endif\n        return transaction { if on { $0.animation = nil } }\n")
      && panel.contains("nests: page == .connection || page == .bar, covered: !deep.isEmpty || keyRowShown || tourRun != nil)") && panel.contains("nests: nests, covered: deep.count > i + 1))"))
check("a swipe back is the page's on top", pagerBody.contains("SettingsBackSwipe(active: open && !covered, moved:"))
check("and the slide itself is outside that", pagerBody.range(of: ".still(!moves)\n                .overlay {") != nil
      && pagerBody.contains(".still(!nests)\n                    .background { Palette.bar.ignoresSafeArea(edges: .vertical) }"))
check("nothing that moves reaches for the safe area beside it", !pager.contains("edges: .horizontal") && !pager.contains(".ignoresSafeArea()")
      && panel.components(separatedBy: ".ignoresSafeArea(edges: .horizontal)").count == 2
      && panel.contains("back: goBack, held: heldPull,\n                          nests: page == .connection || page == .bar, covered: !deep.isEmpty || keyRowShown || tourRun != nil)\n")
      && panel.contains("                .allowsHitTesting(tourRun == nil)\n                .accessibilityHidden(tourRun != nil || addingFavorites && layout.arrangement != .twoColumns)\n                .overlay(alignment: .topLeading) { adder(layout, topInset: geo.safeAreaInsets.top) }\n                .ignoresSafeArea(edges: .horizontal)\n"))
// The words stood in their places while the ground came up behind them (Noah, 2026-12-23: "The background loads in too slowly
// when accessing Settings"): `.move`, `.offset` or padding moves what a `still` screen draws at once and its ground slowly.
check("a page and the first screen under it move as they are drawn, not as they are laid out",
      pager.contains("content.modifier(MovedWhole(x: x, y: 0).ignoredByLayout())")
      && pager.contains("struct MovedWhole: GeometryEffect {") && !pager.contains(".move(edge:") && !pager.contains(".offset(") && !pager.contains(".padding(.leading, x)"))
check("a page comes in from the trailing edge", pagerBody.contains("insertion: .modifier(active: Standing(x: width), identity: Standing(x: 0)),"))
check("each frame of a move is drawn", pager.contains("get { AnimatablePair(x, y) }\n        set { x = newValue.first; y = newValue.second }"))
check("Settings comes up and goes down the same way, ground and rows as one",
      pager.contains(".modifier(active: MovedWhole(x: 0, y: travel).ignoredByLayout(), identity: MovedWhole(x: 0, y: 0).ignoredByLayout())")
      && streamScreen.contains("(reduceMotion ? AnyTransition.opacity : MovedWhole.rising(SettingsPane.travel(height: height, topInset: topInset))).lettingGo")
      && streamScreen.contains(".transition(settingsTransition(height: geo.size.height, topInset: insets.top))"))
// Settings moves at the screen's full rate as everything of Sill's does (Tests/checks/full-rate); a frame of it is late where the
// screen under it is drawn anew.
check("under Settings nothing is published that only the screen under it shows",
      client.contains("        get { linkSecond.stats }\n        set { linkSecond.stats = newValue }\n")
      && client.contains("if underSettings { waitingThumbnails[window] = image } else { thumbnails[window] = image }")
      && client.contains("                self.showThumbnail(image, of: windowID)\n")
      && client.contains("if !self.underSettings || self.windows != list.windows { self.windows = list.windows }")
      && client.contains("if !self.underSettings || self.active != list.active { self.active = list.active }"))
check("and the windows' pictures that came meanwhile are shown once it has gone", client.contains("if !came.isEmpty { thumbnails.merge(came) { $1 } }")
      && streamScreen.contains(".modifier(SettingsCovers(client: client, open: settingsOpen, quickOpened: quickOpenShown))")
      && pager.contains("{ if opening == left { client.underSettings = false } }")
      && pager.contains(".onDisappear { client.underSettings = false }") && pager.contains("static let gone = 2.0"))
let scroller = part(panel, "    private func part<Content: View>(", to: "    // MARK: Header and foot (pinned)")
check("a scroll view's width and its rows' are said", scroller.contains(".frame(width: column.width, alignment: .leading)")
      && scroller.contains(".frame(width: scroll.width)\n            .padding(.leading, scroll.minX - page.minX)\n            .padding(.trailing, page.maxX - scroll.maxX)"))
check("the page's background is whole, so nothing of the first screen shows through", pagerBody.contains(".background { Palette.bar.ignoresSafeArea(edges: .vertical) }"))
check("the first screen under a page takes no touch and is not read", pagerBody.contains(".allowsHitTesting(!open)") && pagerBody.contains(".accessibilityHidden(open)"))
// SwiftUI keeps a page that leaves, touches and all, until its animation is over (Noah, 2026-12-24: "touch takes a second to start
// working when switching panels … Only when switching to the main settings").
check("gone back from, a page leaves the touches to the first screen at once", pagerBody.contains("identity: Standing(x: 0))).lettingGo\n")
      && pager.contains("combined(with: .modifier(active: TakesTouches(on: false), identity: TakesTouches(on: true)))") && pager.contains("content.allowsHitTesting(on)"))
check("the pane, a page and going back move alike, over when they look it", pager.contains("        #endif\n        return .settling(duration: SettingsPane.openSeconds)\n")
      && panel.contains("reduceMotion ? .easeOut(duration: 0.2) : .settingsMove }") && streamScreen.contains("withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .settingsMove) {"))
check("the page comes with the finger, its rows still", pagerBody.contains("moved: { pull = CGFloat($0) }") && pagerBody.contains(".scrollDisabled(pull > 0)"))
check("let go, it goes the rest of the way and no further", pagerBody.contains("removal: .modifier(active: Standing(x: width - SettingsMotion.page(width: width, pull: drawn)),"))
check("a page gone while a finger held it leaves the next one in its place", pagerBody.contains(".onChange(of: open) { _, open in if !open { pull = 0 } }"))
check("Reduce Motion: nothing slides", pagerBody.contains("if fades { return .opacity.lettingGo }") && pagerBody.contains("let drawn = fades ? 0 : pull")
      && pagerBody.contains(".standing(at: fades ? 0 : SettingsMotion.first("))
check("each row known by its place, but the menus' group by its menus", panel.contains(".modifier(SettingsMark(row == .menus || row == .favorites ? nil : .row(row)))")
      && panel.contains(".modifier(SettingsMark(.menu(p)))"))
check("the rows go back to their place whenever they are laid out again", scroller.contains(".settingsPlace(screen, reader)")
      && pager.contains("onAppear { screen.place.restore(reader, in: screen.layout) }") && pager.contains(".onChange(of: screen.layout) { _, layout in screen.place.restore(reader, in: layout) }"))
check("but not scrolled there as Settings comes up again: their scroll view is made there, or every opening is at half the screen's rate",
      pager.contains("if Self.canBegin, starts.begins { return }\n        guard let place = memory.place else { return }")
      && scroller.contains(".settingsStart(screen)\n") && scroller.contains("screen = screen.scrolling(scroll)")
      && pager.contains("defaultScrollAnchor(screen.place.start(screen).at.map { UnitPoint(x: 0.5, y: $0) }, for: .initialOffset)")
      && pager.contains("{ $0.contentSize.height - $0.containerSize.height } action: { _, furthest in\n                    screen.place.goes(furthest, in: screen)"))
check("nor made twice to see whether they fit, once they are known to scroll",
      panel.contains("if offersTour || screen.place.start(screen.scrolling(scroll)).scrolls {\n            scrolling\n        } else {\n            ViewThatFits(in: .vertical) {"))
check("a menu's place noted as it opens, the page's own begun afresh", panel.contains("firstPlace.opens(p)\n        pagePlace.forget()\n")
      && panel.contains("        jump = 1\n        withAnimation(pageMotion) { page = p }"))
check("the first screen's place kept for as long as this device stays connected", pager.contains("kept.connected == client.connectedAt { return kept.keeper }"))
check("the page's note is the page's own, and the first screen's says a limit only where the row has a rate over it",
      part(panel, "    @ViewBuilder private var appliesNote: some View {", to: "\n    }\n").contains("SettingsLook.appliesAbove(mac: mac)")
      && panel.contains("limit: limit.flatMap { l in client.frameRates.contains { $0 > l } ? l : nil })"))
check("Fill the Picture says when windows come to the Desktop instead, under its row and in the search",
      part(panel, "    private func fillPictureNote(on: Bool) -> String {", to: "\n    }\n").contains("client.bringsToDesktop ? sentenceGap + String(localized: \"\\(DesktopPick.row) is on, so windows come to the Desktop and this changes nothing.\")")
      && panel.contains("Footnote(text: fillPictureNote(on: fills), top: 0)") && panel.contains("return [fillPictureNote(on: "))
check("the looks asked in one place each", panel.contains("let look = SettingsLook.shown") && panel.contains("let notes = SettingsLook.shown.notes")
      && panel.contains("SettingsLook.shown.fullScreenNote(whole: FullScreenPolicy.Copy.footnote)"))
check("a menu's line the first that fits here, measured again as the text grows, and read whole",
      panel.contains("ViewThatFits(in: .horizontal) { ForEach(lines, id: \\.self) { Text($0) } }.id(typeSize)") && panel.contains(".accessibilityLabel(whole)"))
let header = part(pager, "struct SettingsPageHeader<Done: View>: View {", to: "#if DEBUG")
check("a page's name on a line of its own, its gap SettingsPane's, growing with the text", header.contains("@ScaledMetric(relativeTo: .title3) private var gap = SettingsPane.titleGap")
      && header.contains("VStack(alignment: .leading, spacing: gap) {") && header.contains(".lineLimit(2)\n                    .fixedSize(horizontal: false, vertical: true)"))
check("one header for every page, whatever the look or the screen", panel.components(separatedBy: "SettingsPageHeader(title: deep?.title ?? page.title, way: deep?.back ?? SettingsMenus.back, hint: deep?.backHint ?? SettingsMenus.backHint, words: words, focus: $headerFocus, name: deep.map(HeaderFocus.deep) ?? .page, back: goBack) { doneButton }").count == 2
      && !header.contains("SettingsLook"))
check("Done on the way back's line, where the first screen has it", header.contains("Text(verbatim: \"\\u{200B}\").font(.title3.weight(.semibold))"))

// MARK: - Two pages side by side (SettingsBook; Noah, 2026-12-25)

// The row of pages laid out for the level it goes to and drawn from the one it came from: at the move's first frame every page
// stands where it was, at its last where it is laid out, and in between all of them together.
for turn in [495.5, 475.5, 566.5, 688] as [CGFloat] {
    for (from, to) in [(0, 1), (1, 2), (2, 3), (3, 2), (2, 1), (1, 0), (0, 2)] as [(CGFloat, CGFloat)] {
        for page in stride(from: CGFloat(0), through: 4, by: 1) {
            func drawn(_ at: CGFloat) -> CGFloat { (page - to) * turn + SettingsMotion.strip(level: to, at: at, turn: turn) }
            let whole = [0, 0.25, 0.5, 1].allSatisfy { p in abs(drawn(from + (to - from) * p) - (page - from - (to - from) * p) * turn) < 0.001 }
            check("\(turn) a page, \(from) to \(to), page \(page): from where it stood to where it is laid out", whole
                  && abs(drawn(from) - (page - from) * turn) < 0.001 && abs(drawn(to) - (page - to) * turn) < 0.001)
        }
    }
}
for (width, turn) in [(951, 495.5), (951, 475.5), (1133, 566.5), (1376, 688)] as [(CGFloat, CGFloat)] {
    check("\(width) wide: the pages stay under the finger, to a page and no further",
          [0, 40, 80, 300].allSatisfy { abs(SettingsMotion.strip(pull: $0 / width, width: width, turn: turn) * turn - $0) < 0.001 }
          && SettingsMotion.strip(pull: 0.9, width: width, turn: turn) == 1 && SettingsMotion.strip(pull: -0.1, width: width, turn: turn) == 0)
}
check("no page's way, nothing drawn", SettingsMotion.strip(pull: 0.5, width: 900, turn: 0) == 0)

let bookFile = source(5, "iOSClient/SettingsBook.swift")
let book = part(bookFile, "struct SettingsBook: View {", to: "// MARK: - The row that is open")
check("each page laid out at rest at once, its controls not animated, and drawn along with all the others",
      book.contains("                    .offset(x: page.x)\n                    .still()\n                    .modifier(Turned(at: CGFloat(level) - drawn, level: CGFloat(level), turn: fades ? 0 : turn).ignoredByLayout())\n")
      && book.contains("        get { at }\n        set { at = newValue }\n") && book.contains("SettingsMotion.strip(level: level, at: at, turn: turn), y: 0)"))
check("right to left: SwiftUI turns the pages' places and their slide round, nothing here does it again",
      !book.contains("layoutDirection") && !pager.contains("layoutDirection == .rightToLeft ? -x"))
check("right to left: the way back and the rows' chevrons point the way the pages go", pager.contains("Image(systemName: \"chevron.backward\")")
      && panel.contains("Image(systemName: \"chevron.forward\")") && !pager.contains("\"chevron.left\"") && !panel.contains("\"chevron.right\""))
check("the room of the header over the list of menus is a header's, the Mac's name unseen in it", panel.contains(
      "case .menus: headerRow(words: words, done: false, focus: .unseen).opacity(0).allowsHitTesting(false).accessibilityHidden(true)\n")
      && panel.contains("        .fixedSize(horizontal: false, vertical: true)\n    }\n\n    private func leafName("))
check("the way back comes in once the Mac's name has slid from under it", header.contains(".animation(shows > 0 ? .easeOut(duration: 0.16).delay(0.14) : .easeOut(duration: 0.1), value: shows > 0)"))
check("nothing over the middle: no ground, no shade, no edge of a page's own", !book.contains("Palette.") && !book.contains("PageEdge") && !book.contains("Color.")
      && !book.contains("Rectangle(") && !book.contains(".background {"))
check("a page kept while what opened from it is open, known by what it is", book.contains("ForEach(Array(pages.enumerated()), id: \\.element.id) { i, page in"))
check("a page comes in with the row and goes out with it, touches let go", book.contains("Standing(x: CGFloat(jump) * turn), identity: Standing(x: 0)),")
      && book.contains("removal: .modifier(active: Standing(x: (1 - drawn) * turn), identity: Standing(x: 0))).lettingGo\n") && book.contains(".transition(turning(drawn))"))
check("Reduce Motion: nothing slides, a finger draws nothing", book.contains("if fades { return .opacity.lettingGo }") && book.contains("        guard !fades else { return }\n        pull = Pull("))
check("only the two pages in view are touched and read", book.contains(".allowsHitTesting(i >= level)") && book.contains(".accessibilityHidden(i < level)"))
check("the swipe back, on any page but the start; what it drew is nothing once a page back", book.contains("SettingsBackSwipe(active: level > 0 && !covered, moved: { draw(CGFloat($0)) }, settle: settle, back: back)")
      && book.contains("let drawn = pull.level == level ? pull.share : 0") && book.contains(".scrollDisabled(drawn > 0)"))
check("the way back and Done over the pages, the way back only with a menu open", book.contains("bar(level > 0 ? 1 - (level == 1 ? drawn : 0) : 0)\n                .zIndex(100)")
      && header.contains(".disabled(shows == 0)\n        .accessibilityHidden(shows == 0)"))
check("two pages where the layout has them, else one list, the same menu open in both", panel.contains("        if l.arrangement == .twoColumns {\n") && panel.contains("first: AnyView(book(l)), over: keyRowEditor(l),") && panel.contains("nests: true, covered: tourRun != nil, moves: true)\n        } else {\n            SettingsPager(page: page,")
      && panel.contains("x: l.stands(i - level), view: AnyView(leafPage(l, leaf, leads: i <= level, on: i == level))") && panel.contains("width: l.span.width, turn: l.turn, jump: jump,"))
check("a turn from one list to two pages leaves neither fading over the other",
      panel.contains("                .transaction(value: layout.arrangement) { $0.animation = nil }\n"))
check("another menu from the list on the left: its page at once, no slide", panel.contains("        guard page == nil else { page = p; return }\n        jump = 1\n"))
check("Connection Test from the first page's warning comes two pages on", panel.contains("jump = page == nil ? 2 : 1\n"))
check("a page's scroll place its own wherever it stands", panel.contains("opened: leaf == .first ? l.macScroll : l.deviceScroll)") && pager.contains("let at = opened ?? scroll\n"))
check("the open menu marked in the list, Connection Test and All Figures in theirs, only on two pages",
      panel.contains(".modifier(OpenRow(open: page == p, first: p == card.first, last: p == card.last))") && panel.contains(".modifier(OpenRow(open: !deep.isEmpty))")
      && panel.contains("figuresOpen: deep.contains(.figures)") && bookFile.contains("let shown = open && marks\n") && book.contains(".environment(\\.settingsMarks, true)")
      && bookFile.contains("static let defaultValue = false"))
check("Recording's Stop on the left page, whichever that is", panel.contains("                .opacity(on ? 1 : 0)\n                .allowsHitTesting(on)\n"))

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
