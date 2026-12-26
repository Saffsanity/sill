"""Mutants of Sources/SillHost/AppDatesReader.swift (when the Mac's apps were last used and updated): each changes one place, is
compiled with the check as one module (../module.py) and must make it fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

R = "Sources/SillHost/AppDatesReader.swift"
M = [
    ("another key", R, 'static let key = "appsLastUsed"', 'static let key = "appsUsed"'),
    ("a stored time to come kept", R, "$0.value > 0 && $0.value <= now }", "$0.value > 0 }"),
    ("a stored time before 1970 kept", R, "$0.value > 0 && $0.value <= now }", "$0.value <= now }"),
    ("an app without an identifier", R, "guard let id, !id.isEmpty else { return }", "guard let id else { return }"),
    ("every app kept for good", R, "static let limit = 400", "static let limit = 4000"),
    ("the newest dropped", R, "dates.min(by: { $0.value < $1.value })", "dates.max(by: { $0.value < $1.value })"),
    ("written at every change", R, "static let saveEvery: Double = 300", "static let saveEvery: Double = 0"),
    ("written with nothing new", R, "guard changed, quitting ||", "guard quitting ||"),
    ("quitting writes nothing", R, "guard changed, quitting || savedAt", "guard changed, savedAt"),
    ("the clock put back holds it up", R, ">= Self.saveEvery || now < $0 }", ">= Self.saveEvery }"),
    ("written again and again", R, "        changed = false\n        savedAt = now", "        savedAt = now"),
    ("an answer kept a minute", R, "static let keeps: Double = 2", "static let keeps: Double = 60"),
    ("an answer from later kept", R, "now >= $0 && now - $0 < keeps", "now - $0 < keeps"),
    ("macOS's date alone", R, "[own, theirs, id == front ? now : nil]", "[theirs, id == front ? now : nil]"),
    ("Sill's date alone", R, "[own, theirs, id == front ? now : nil]", "[own, id == front ? now : nil]"),
    ("the app in front not used now", R, "[own, theirs, id == front ? now : nil]", "[own, theirs]"),
    ("the older of the two", R, ".compactMap({ $0 }).max()", ".compactMap({ $0 }).min()"),
    ("used later than now", R, "answer.dates[id] = min(newest, now)", "answer.dates[id] = newest"),
    ("updated later than now", R, "answer.dates[id] = min(at, now)", "answer.dates[id] = at"),
    ("none is macOS's", R, 'if app.path.hasPrefix("/System/") { system.append(id) }', ""),
    ("a link not followed", R, "URL(fileURLWithPath: path).resolvingSymlinksInPath()", "URL(fileURLWithPath: path)"),
    ("its maker's date", R, "info.st_ctimespec.tv_sec", "info.st_mtimespec.tv_sec"),
    ("the folder's date", R, '["Contents/Info.plist", "WrappedBundle/Info.plist", ""]', '[""]'),
    ("an iPhone app by its folder", R, '"WrappedBundle/Info.plist", ', ""),
    ("one without a plist has none", R, '"WrappedBundle/Info.plist", ""]', '"WrappedBundle/Info.plist"]'),
]
sys.exit(0 if module.mutate("app-dates", M, sys.argv[1]) else 1)
