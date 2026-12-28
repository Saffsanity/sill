"""Mutants of iOSClient/AppsList.swift and Sources/StreamProtocol/AppDates.swift (the Apps list's favorites and sorts): each changes
one place, is compiled with the check as one module (../module.py) and must make it fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

A = "iOSClient/AppsList.swift"
D = "Sources/StreamProtocol/AppDates.swift"
M = [
    ("another key for the sort", A, 'static let key = "Sill.appsSort"', 'static let key = "Sill.appSort"'),
    ("another first sort", A, "static let standard = AppSort.aToZ", "static let standard = AppSort.lastUsed"),
    ("Last Used asks for the other date", A, "case .lastUsed: return AppDates.used", "case .lastUsed: return AppDates.updated"),
    ("an older Mac's sort by date kept", A, "dates == nil || macHasDates ? self : Self.standard", "self"),
    ("asked with the list closed", A, "open && showsAll && macHasDates ? sort.dates : nil", "showsAll && macHasDates ? sort.dates : nil"),
    ("asked where no All apps shows", A, "open && showsAll && macHasDates ? sort.dates : nil", "open && macHasDates ? sort.dates : nil"),
    ("asked of an older Mac", A, "open && showsAll && macHasDates ? sort.dates : nil", "open && showsAll ? sort.dates : nil"),
    ("asked when sorted by name", A, "open && showsAll && macHasDates ? sort.dates : nil", "open && showsAll && macHasDates ? sort.dates ?? AppDates.used : nil"),
    ("open apps in the other sections too", A, "apps.filter { !open.contains($0.bundleID) }", "apps"),
    ("Sill itself offered", A, ".filter { !SillItself.isIt($0.bundleID) }", ""),
    ("favorites by name", A, "showsFavorites ? favorites.compactMap { byID[$0] } : []", "showsFavorites ? sorted(favorites.compactMap { byID[$0] }, by: .aToZ, dates: nil) : []"),
    ("Show Favorites ignored", A, "showsFavorites ? favorites.compactMap { byID[$0] } : []", "favorites.compactMap { byID[$0] }"),
    ("favorites in All apps too", A, "sorted(closed.filter { !taken.contains($0.bundleID) }, by", "sorted(closed, by"),
    ("Z to A as A to Z", A, "return sort == .zToA ? Array(byName.reversed()) : byName }", "return byName }"),
    ("the other date's answer taken", A, "guard let dates, dates.of == of else { return byName }", "guard let dates, !of.isEmpty else { return byName }"),
    ("no date first", A, "dates.dates[app.bundleID] == nil ? 2 :", "dates.dates[app.bundleID] == nil ? -1 :"),
    ("macOS's own among the others", A, "system.contains(app.bundleID) ? 1 : 0", "0"),
    ("the oldest first", A, "return da != db ? da > db : a.offset < b.offset", "return da != db ? da < db : a.offset < b.offset"),
    ("one time by name, turned round", A, "da > db : a.offset < b.offset", "da > db : a.offset > b.offset"),
    ("a time to come not now", A, "min(Date(timeIntervalSince1970: seconds), now)", "Date(timeIntervalSince1970: seconds)"),
    ("an update's hours", A, 'if sort == .lastUpdated { return String(localized: "Today") }\n', ""),
    ("minutes for two hours", A, "ago < 3600 ?", "ago < 7200 ?"),
    ("no yesterday", A, 'if days == 1 { return "Yesterday" }\n', ""),
    ("a weekday a week back", A, 'days < 7 ? "EEEE"', 'days < 8 ? "EEEE"'),
    ("no year", A, 'sameYear ? "MMM d" : "MMM d, yyyy"', '"MMM d"'),
    ("the choice checked, not what shows", A, "on: s == shown, enabled", "on: s == sort, enabled"),
    ("an older Mac's sorts not dimmed", A, "on: s == shown, enabled: can)", "on: s == shown, enabled: true)"),
    ("not said why", A, "note: can ? nil : Copy.update(mac: mac)", "note: nil"),
    ("edited while hidden", A, "return (sorts, showsFavorites ? [", "return (sorts, macHasDates || showsFavorites || true ? ["),
    ("another key for the favorites", A, 'static let key = "Sill.favoriteApps"', 'static let key = "Sill.favorites"'),
    ("hidden unless turned on", A, "static let showDefaultOn = true", "static let showDefaultOn = false"),
    ("a paired Mac by its name", A, 'id.map { "id:" + $0 } ?? "name:" + name', '"name:" + name'),
    ("the list by name lost at pairing", A, "(id == nil ? nil : all[mac(id: nil, name: name)]) ?? []", "[]"),
    ("a Mac's list outlives it", A, "guard let list = next.removeValue(forKey: mac(id: old, name: \"\"))", "guard let list = next[mac(id: old, name: \"\")]"),
    ("the new record's list lost", A, "if let new, next[mac(id: new, name: \"\")] == nil {", "if let new {"),
    ("a new favorite first", A, "else { return list + [app] }", "else { return [app] + list }"),
    ("put back at the end", A, "next.insert(app, at: after.map { $0 + 1 } ?? 0)", "next.append(app)"),
    ("up is down", A, "let other = at + (up ? -1 : 1)", "let other = at + (up ? 1 : -1)"),
    ("moved beside, not past", A, "next.insert(app, at: up ? place : place + 1)", "next.insert(app, at: place)"),
    ("any word taken", D, "from: payload), AppDates.known.contains(ask.of) else", "from: payload) else"),
    ("an ask of any size", D, "guard payload.count <= 4096, let ask", "guard let ask"),
    ("a date before 1970 kept", D, "$0.value.isFinite && $0.value > 0 &&", "$0.value.isFinite &&"),
    ("a date thousands of years off kept", D, " && $0.value < 1e11 }", " }"),
    ("an older host taken for one that answers", D, "(said ?? 0) >= generation", "(said ?? 1) >= generation"),
    ("a later host taken for an older one", D, "(said ?? 0) >= generation", "said == generation"),
]
sys.exit(0 if module.mutate("apps-list", M, sys.argv[1]) else 1)
