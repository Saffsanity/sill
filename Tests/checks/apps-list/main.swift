// AppsList (iOSClient/AppsList.swift) and the wire's AppDates: see README.md.
import Foundation

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
func app(_ name: String) -> AppInfo { AppInfo(name: name, bundleID: name.lowercased()) }
func names(_ apps: [AppInfo]) -> String { apps.map(\.name).joined(separator: " ") }

// MARK: The sort

let apps = ["Notes", "Mail", "Chess", "app 10", "App 2", "Pages"].map(app)
check(names(AppsList.sorted(apps, by: .aToZ, dates: nil)) == "App 2 app 10 Chess Mail Notes Pages", "A to Z, as Finder sorts names")
check(names(AppsList.sorted(apps, by: .zToA, dates: nil)) == "Pages Notes Mail Chess app 10 App 2", "Z to A, turned round")
let used = AppDates(of: "used", dates: ["mail": 100, "chess": 300, "pages": 300, "gone": 900])
check(names(AppsList.sorted(apps, by: .lastUsed, dates: used)) == "Chess Pages Mail App 2 app 10 Notes",
      "Last Used: the newest first, two of one time by name, those without a date last, A to Z")
let updated = AppDates(of: "updated", dates: ["mail": 900, "chess": 900, "notes": 500, "pages": 100], system: ["mail", "chess", "app 2"])
check(names(AppsList.sorted(apps, by: .lastUpdated, dates: updated)) == "Notes Pages Chess Mail App 2 app 10",
      "Last Updated: macOS's own after the others, those without a date last, macOS's or not")
check(names(AppsList.sorted(apps, by: .lastUsed, dates: nil)) == "App 2 app 10 Chess Mail Notes Pages", "no answer yet: by name")
check(names(AppsList.sorted(apps, by: .lastUsed, dates: updated)) == "App 2 app 10 Chess Mail Notes Pages", "the other date's answer is not this one's")

check(AppSort.stored(nil) == .aToZ && AppSort.stored("mostUsed") == .aToZ, "nothing stored, or a later word: A to Z")
check(AppSort.allCases.allSatisfy { AppSort.stored($0.rawValue) == $0 }, "each is stored and read back")
check(AppSort.allCases.map(\.rawValue) == ["aToZ", "zToA", "lastUsed", "lastUpdated"] && AppSort.key == "Sill.appsSort", "as stored: never changed")
check(AppSort.allCases.map(\.dates) == [nil, nil, "used", "updated"], "which date each needs")
check(AppSort.allCases.map { $0.shown(macHasDates: false) } == [.aToZ, .zToA, .aToZ, .aToZ]
      && AppSort.allCases.allSatisfy { $0.shown(macHasDates: true) == $0 }, "an older Mac shows A to Z for a sort by date alone")
for sort in AppSort.allCases { for open in [false, true] { for all in [false, true] { for has in [false, true] {
    let want = open && all && has ? (sort == .lastUsed ? "used" : sort == .lastUpdated ? "updated" : nil) : nil
    check(AppSort.asks(open: open, showsAll: all, sort: sort, macHasDates: has) == want, "asks: \(sort), open \(open), all \(all), dates \(has)")
} } } }

// MARK: The sections

let mac = ["Books", "Calendar", "Chess", "Mail", "Music", "Notes"].map(app)
var s = AppsList.sections(apps: mac, open: ["mail"], favorites: ["music", "mail", "away", "calendar"], showsFavorites: true, sort: .aToZ, dates: nil)
check(names(s.favorites) == "Music Calendar", "Favorites: in the person's order, none that is open or not on the Mac now")
check(names(s.all) == "Books Chess Notes", "All apps: the rest, none that is open")
s = AppsList.sections(apps: mac, open: ["mail"], favorites: ["music", "mail"], showsFavorites: false, sort: .zToA, dates: nil)
check(s.favorites.isEmpty && names(s.all) == "Notes Music Chess Calendar Books", "Show Favorites off: every closed app is in All apps")
s = AppsList.sections(apps: mac, open: [], favorites: ["notes", "books"], showsFavorites: true, sort: .zToA, dates: nil)
check(names(s.favorites) == "Notes Books" && names(s.all) == "Music Mail Chess Calendar", "the sort is All apps' alone")
s = AppsList.sections(apps: mac + [app("Notes")], open: [], favorites: ["notes"], showsFavorites: true, sort: .aToZ, dates: nil)
check(names(s.favorites) == "Notes" && !names(s.all).contains("Notes"), "an app the Mac lists twice is a favorite once")

// MARK: The words of a date

var day = Calendar(identifier: .gregorian)
day.timeZone = TimeZone(identifier: "America/New_York")!
func at(_ text: String) -> Date { let f = DateFormatter(); f.calendar = day; f.timeZone = day.timeZone; f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; return f.date(from: text)! }
let now = at("2026-12-23 15:00:00")      // a Wednesday
func when(_ text: String, _ sort: AppSort = .lastUsed) -> String? { AppsList.when(at(text).timeIntervalSince1970, sort: sort, now: now, calendar: day) }
for (time, want, wantUpdated) in [("2026-12-23 14:59:30", "Now", "Today"), ("2026-12-23 14:59:00", "1 min. ago", "Today"), ("2026-12-23 14:00:01", "59 min. ago", "Today"),
                                  ("2026-12-23 14:00:00", "1 hr. ago", "Today"), ("2026-12-23 00:00:00", "15 hr. ago", "Today"), ("2026-12-22 23:59:59", "Yesterday", "Yesterday"),
                                  ("2026-12-21 12:00:00", "Monday", "Monday"), ("2026-12-17 00:00:00", "Thursday", "Thursday"), ("2026-12-16 23:00:00", "Dec 16", "Dec 16"),
                                  ("2026-01-01 00:00:00", "Jan 1", "Jan 1"), ("2025-12-31 23:00:00", "Dec 31, 2025", "Dec 31, 2025"), ("2026-12-23 15:20:00", "Now", "Today"), ("2026-12-25 09:00:00", "Now", "Today")] {
    check(when(time) == want, "\(time) used: \(when(time) ?? "nil"), not \(want)")
    check(when(time, .lastUpdated) == wantUpdated, "\(time) updated: \(when(time, .lastUpdated) ?? "nil"), not \(wantUpdated)")
}
check(AppsList.when(nil, sort: .lastUsed, now: now, calendar: day) == nil && when("2026-12-22 12:00:00", .aToZ) == nil && when("2026-12-22 12:00:00", .zToA) == nil,
      "no words without a date, nor by name")

// MARK: The menu

var menu = AppsList.menu(sort: .lastUsed, showsFavorites: true, macHasDates: true, mac: "Mac mini")
check(menu.sorts.map(\.title) == ["A to Z", "Z to A", "Last Used", "Last Updated"] && menu.sorts.map(\.on) == [false, false, true, false]
      && menu.sorts.allSatisfy { $0.enabled && $0.note == nil } && menu.sorts.map(\.does) == AppSort.allCases.map { .sort($0) }, "the four sorts, the one chosen checked")
check(menu.favorites.map(\.title) == ["Show Favorites", "Edit Favorites"] && menu.favorites.map(\.on) == [true, false] && menu.favorites.map(\.does) == [.show, .edit], "then the favorites'")
menu = AppsList.menu(sort: .lastUsed, showsFavorites: false, macHasDates: false, mac: "Mac mini")
check(menu.sorts.map(\.on) == [true, false, false, false] && menu.sorts.map(\.enabled) == [true, true, false, false]
      && menu.sorts.map(\.note) == [nil, nil, "Update Sill on Mac mini", "Update Sill on Mac mini"], "an older Mac: the two by date dimmed, with why; what shows is checked")
check(menu.favorites.map(\.title) == ["Show Favorites"] && menu.favorites.map(\.on) == [false], "favorites hidden: nothing to edit")

// MARK: Favorites

typealias F = FavoriteApps
check(F.key == "Sill.favoriteApps" && F.showKey == "Sill.showFavorites" && F.showDefaultOn, "as stored; shown unless turned off")
check(F.decode(nil).isEmpty && F.decode(["a": 1]).isEmpty && F.decode(["id:A": ["x"]]) == ["id:A": ["x"]], "what is stored, or nothing")
var all = F.setting(["mail"], in: [:], id: nil, name: "Mac mini")
check(all == ["name:Mac mini": ["mail"]] && F.list(all, id: nil, name: "Mac mini") == ["mail"] && F.list(all, id: nil, name: "Studio").isEmpty, "a Mac not paired, by its name")
check(F.list(all, id: "A", name: "Mac mini") == ["mail"], "paired since: the list it had")
all = F.setting(["notes"], in: all, id: "A", name: "Mac mini")
check(F.list(all, id: "A", name: "Renamed") == ["notes"] && F.list(all, id: nil, name: "Mac mini") == ["mail"], "a paired Mac by its identity, whatever its name")
check(F.list(F.setting([], in: all, id: "A", name: "Mac mini"), id: "A", name: "Mac mini").isEmpty, "the last one taken out: none, not the older list")
check(F.moving(from: "A", to: nil, in: all) == ["name:Mac mini": ["mail"]], "forgotten with the Mac")
check(F.moving(from: "A", to: "B", in: all) == ["name:Mac mini": ["mail"], "id:B": ["notes"]], "paired anew: the list goes along")
check(F.moving(from: "A", to: "B", in: ["id:A": ["x"], "id:B": ["y"]]) == ["id:B": ["y"]], "never over one the new record has")
check(F.moving(from: "C", to: "B", in: all) == all, "a Mac with none: nothing changes")

check(F.toggled("c", in: ["a", "b"]) == ["a", "b", "c"] && F.toggled("a", in: ["a", "b"]) == ["b"], "in at the end, out")
let before = ["a", "b", "c", "d"]
check(F.toggled("c", in: ["a", "b", "d"], before: before) == before, "put back while editing: in its place")
check(F.toggled("a", in: ["b", "c", "d"], before: before) == before && F.toggled("d", in: ["a", "b", "c"], before: before) == before, "the first and the last too")
check(F.toggled("c", in: ["a", "d", "new"], before: before) == ["a", "c", "d", "new"] && F.toggled("new", in: ["a", "d"], before: before) == ["a", "d", "new"], "beside the ones still there; a new one at the end")

check(F.moved("b", up: true, in: before, shown: before) == ["b", "a", "c", "d"] && F.moved("b", up: false, in: before, shown: before) == ["a", "c", "b", "d"], "one place up, one down")
check(F.moved("a", up: true, in: before, shown: before) == nil && F.moved("d", up: false, in: before, shown: before) == nil && F.moved("x", up: true, in: before, shown: before) == nil,
      "nothing past the ends, nor for one that is none")
check(F.moved("d", up: true, in: before, shown: ["a", "d"]) == ["d", "a", "b", "c"] && F.moved("a", up: false, in: before, shown: ["a", "d"]) == ["b", "c", "d", "a"], "past the ones not shown")
// Sill for Mac itself, which a Mac from before lists among its apps: never offered, starred or not (2026-12-27).
let withSill = [AppInfo(name: "Sill", bundleID: "me.saffer.sill.mac"), AppInfo(name: "Notes", bundleID: "notes")]
for starred in [[], ["me.saffer.sill.mac", "notes"]] {
    let s = AppsList.sections(apps: withSill, open: [], favorites: starred, showsFavorites: true, sort: .aToZ, dates: nil)
    check((s.favorites + s.all).map(\.bundleID) == ["notes"], "Sill itself offered as an app to open")
}

var random = SystemRandomNumberGenerator()
for _ in 0..<2000 {
    let list = Array("abcdefgh").map(String.init).shuffled(using: &random)
    let shown = list.filter { _ in Bool.random(using: &random) }
    guard let one = shown.randomElement(using: &random) else { continue }
    let up = Bool.random(using: &random), at = shown.firstIndex(of: one)!
    var want = shown
    let other = at + (up ? -1 : 1)
    if shown.indices.contains(other) { want.swapAt(at, other) }
    let got = F.moved(one, up: up, in: list, shown: shown)
    check((got == nil) == (want == shown) && (got ?? list).filter(shown.contains) == want && Set(got ?? list) == Set(list) && (got ?? list).count == list.count,
          "\(one) \(up ? "up" : "down") in \(list), shown \(shown): \(got ?? [])")
}

// MARK: What the list on screen asks for at every draw (2026-12-30)

let kept = AppsList.Kept()
var many = (0..<120).map { app("App \($0 * 37 % 120)") }
func asked(_ apps: [AppInfo]? = nil, open: Set<String> = ["app 3"], favorites: [String] = ["app 9"], shows: Bool = true, sort: AppSort = .lastUsed, dates: AppDates? = used) -> AppsList.Sections {
    let got = kept.sections(apps: apps ?? many, open: open, favorites: favorites, showsFavorites: shows, sort: sort, dates: dates)
    check(got == AppsList.sections(apps: apps ?? many, open: open, favorites: favorites, showsFavorites: shows, sort: sort, dates: dates), "kept, and right: \(sort)")
    return got
}
_ = asked()
check(kept.sorts == 1, "sorted as the list opens")
for _ in 0..<50 { _ = asked() }
check(kept.sorts == 1, "and not at a letter typed, or at news of the Mac's that is none of it: \(kept.sorts)")
_ = asked(open: ["app 4"]); _ = asked(open: ["app 4"], favorites: []); _ = asked(open: ["app 4"], favorites: [], shows: false)
_ = asked(open: ["app 4"], favorites: [], shows: false, sort: .aToZ); _ = asked(open: ["app 4"], favorites: [], shows: false, sort: .aToZ, dates: nil)
check(kept.sorts == 6, "again for another open app, favorite, Show Favorites, sort or answer of the Mac's: \(kept.sorts)")
many.append(app("New one"))
check(asked(open: ["app 4"], favorites: [], shows: false, sort: .aToZ, dates: nil).all.last?.name == "New one" && kept.sorts == 7, "and for a new app")

do {
    var utc = Calendar(identifier: .gregorian), tokyo = utc
    utc.timeZone = TimeZone(identifier: "UTC")!; tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
    let now = Date(timeIntervalSince1970: 1_766_000_000), then = 1_766_000_000 - 20 * 86400.0 - 4 * 3600       // Nov 27, 15:33 UTC
    let was = AppsList.formattersMade
    let words = (0..<120).compactMap { _ in AppsList.when(then, sort: .lastUsed, now: now, calendar: utc) }
    check(words.count == 120 && Set(words) == ["Nov 27"] && AppsList.formattersMade - was <= 1, "120 dates by one formatter: \(Set(words)), \(AppsList.formattersMade - was) made")
    check(AppsList.when(then, sort: .lastUsed, now: now, calendar: tokyo) == "Nov 28" && AppsList.when(then, sort: .lastUsed, now: now, calendar: utc) == "Nov 27", "and another time zone's by its own")
}
// The rows: those in view alone.
if let text = try? String(contentsOfFile: "iOSClient/StreamScreen.swift", encoding: .utf8), let drawer = text.range(of: "struct AppDrawer: View {"), let end = text.range(of: "struct FavoriteMenu", range: drawer.upperBound..<text.endIndex) {
    let list = text[drawer.upperBound..<end.lowerBound]
    check(list.contains("LazyVStack(spacing: 6) {\n                        if !openApps.isEmpty {"), "the Apps list makes only the rows in view (LazyVStack)")
    check(list.contains("kept.sections(") && !list.contains("AppsList.sections("), "and sorts through Kept")
} else { check(false, "AppDrawer in iOSClient/StreamScreen.swift, from the repository's root") }

// MARK: The wire

check(AppDatesAsk.read(Data(#"{"of":"used"}"#.utf8))?.of == "used" && AppDatesAsk.read(Wire.encode(AppDatesAsk(of: "updated")))?.of == "updated"
      && AppDatesAsk.read(Data(#"{"of":"used","later":1}"#.utf8)) != nil, "an ask, and one with a later key")
check(AppDatesAsk.read(Data(#"{"of":"opened"}"#.utf8)) == nil && AppDatesAsk.read(Data("{}".utf8)) == nil && AppDatesAsk.read(Data()) == nil
      && AppDatesAsk.read(Data(#"{"of":"used"}"#.utf8) + Data(repeating: 0x20, count: 4096)) == nil, "another word, none, nothing or too much: no ask")
check(AppDates.read(Data(#"{"of":"used","dates":{"a":5,"b":-1,"c":0,"d":2e11,"e":9.5}}"#.utf8)) == AppDates(of: "used", dates: ["a": 5, "e": 9.5]), "an answer, less what is no time")
check(AppDates.read(Data(#"{"of":"opened","dates":{}}"#.utf8)) == nil && AppDates.read(Data("[]".utf8)) == nil, "no answer")
check(String(decoding: Wire.encode(AppDates(of: "used", dates: ["a": 1_766_000_000])), as: UTF8.self).contains("1766000000") && AppDates.read(Wire.encode(updated)) == updated, "whole seconds; round-tripped")
check(AppDates.hostTakes(1) && AppDates.hostTakes(2) && !AppDates.hostTakes(nil) && !AppDates.hostTakes(0) && AppDates.generation == 1, "which host takes an ask")

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
