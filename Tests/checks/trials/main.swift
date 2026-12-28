import Foundation

// Trials (iOSClient/Trials.swift): see README.md. Run from the repository's root, for fixtures/.
var failures = 0, cases = 0
func check(_ ok: Bool, _ what: String) {
    cases += 1
    if !ok { failures += 1; print("FAIL \(what)") }
}
func equal<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b, "\(what): \(a), not \(b)") }

let fixtures = "Tests/checks/trials/fixtures/"
let listData = FileManager.default.contents(atPath: fixtures + "list.json")!
let answersData = FileManager.default.contents(atPath: fixtures + "answers.json")!
let day = ISO8601DateFormatter().date(from: "2026-12-28T09:20:00Z")!
func trial(_ id: String, _ draft: Int?, _ about: String = "A thing") -> Trials.Trial {
    .init(id: id, draft: draft, about: about, title: "T \(id)", time: nil, steps: "", wrong: "")
}

// MARK: The list

let book = Trials.book(listData)
check(book != nil, "the list Scripts/trials.py writes is read")
if let book {
    equal(book.tree, .init(name: "test-all-1227g", commit: "f0924a0d6c", made: "December 28, 1:50 AM", mac: "0.7.1 (4580)"), "its tree")
    equal(book.trials.map(\.title), ["Turn it on", "Fold it", "Say whether it feels right"], "its trials")
    equal(book.trials[0].wrong, "The window bar, as before.", "what failure looks like")
    equal(book.trials.map(\.time), ["One minute", nil, nil], "a time only where one was written")
}
check(Trials.book(FileManager.default.contents(atPath: "iOSClient/Trials.json")) == nil, "the repository's own list shows nothing")
check(Trials.book(nil) == nil, "no file, no page")
check(Trials.book(Data("{".utf8)) == nil, "a broken file, no page")
let text = String(decoding: listData, as: UTF8.self)
check(Trials.book(Data(text.replacingOccurrences(of: "\"form\": 1", with: "\"form\": 2").utf8)) == nil, "a later form is not read")
check(Trials.book(Data(text.replacingOccurrences(of: "770-2", with: "770-1").utf8)) == nil, "an id twice is not read: one answer would stand for two trials")

let mixed = [trial("a", 5, "Five"), trial("b", nil, "None"), trial("c", 5, "Five"), trial("d", 6, "")]
let groups = Trials.groups(mixed)
equal(groups.map(\.heading), ["Five #5", "None", "#6"], "a heading is the words, then the number")
equal(groups.map { $0.trials.map(\.id) }, [["a", "c"], ["b"], ["d"]], "each draft's trials together, in order")

// MARK: The answers

let tree = Trials.Tree(name: "t", commit: "c1", made: "today", mac: nil)
var r = Trials.Record(tree: tree, total: 4)
check(!r.unsent, "a new record has nothing to send")
equal(Trials.next(mixed, r), "a", "it opens at the first")
r.say(.pass, of: mixed[0], at: day)
equal(r.answer(mixed[0])?.verdict, .pass, "Pass")
check(r.unsent, "an answer is to send")
equal(Trials.next(mixed, r), "c", "the next to do, in the page's order")
equal(Trials.next(mixed, r, after: "c"), "b", "after the one just answered")
equal(Trials.next(mixed, r, after: "d"), "c", "and round from the top")
r.say(.fail, of: mixed[0], at: day)
equal(r.answer(mixed[0])?.verdict, .fail, "another button changes it")
equal(r.answers.count, 1, "one answer a trial")
r.note("It jumped", of: mixed[0], at: day)
r.say(.fail, of: mixed[0], at: day)
equal(r.answer(mixed[0])?.verdict, nil, "the same button again takes it back")
equal(r.answer(mixed[0])?.note, "It jumped", "and the note stays")
equal(r.done, 0, "a note alone is not done")
equal(Trials.next(mixed, r), "a", "nor is its trial")
r.note("  \n", of: mixed[0], at: day)
equal(r.answers.count, 0, "neither a verdict nor a note: no answer")
check(r.unsent, "taking an answer back is to send too")
let before = r.changes
r.note("", of: mixed[1], at: day)
equal(r.changes, before, "a note that says the same changes nothing")
r.say(.skip, of: mixed[1], at: day)
let sending = r.changes
r.say(.pass, of: mixed[2], at: day)
r.kept(sending)
check(r.unsent, "said while the file was on its way: still to send")
r.kept(r.changes)
check(!r.unsent, "the Mac kept all of it")
r.kept(1)
check(!r.unsent, "an older file's word changes nothing")
var ahead = Trials.Record(tree: tree, total: 1)
ahead.kept(9)
ahead.say(.pass, of: mixed[0], at: day)
check(ahead.unsent, "kept never counts past what was said")
for t in mixed { if r.answer(t)?.verdict == nil { r.say(.pass, of: t, at: day) } }
equal(Trials.next(mixed, r), nil, "all done: none to open")
equal(Trials.next([], r), nil, "no trials: none to open")
equal(Trials.record(Trials.encoded(r)), r, "a record comes back as it was kept")
check(Trials.record(Data("{}".utf8)) == nil, "a broken record is none")
var later = r
later.form = 2
check(Trials.record(Trials.encoded(later)) == nil, "a record in a later form is not read")

// MARK: The file for the Mac

if let book {
    var said = Trials.Record(tree: book.tree, total: book.trials.count)
    said.say(.pass, of: book.trials[0], at: day)
    said.note("The key row flashed\nonce", of: book.trials[1], at: day)
    said.say(.fail, of: book.trials[1], at: day.addingTimeInterval(60))
    said.note("Not tonight", of: book.trials[2], at: day.addingTimeInterval(120))
    let results = Trials.Results(said, device: "iPhone19,4", system: "iOS 27.1", app: "0.7.1 (4)", saved: day.addingTimeInterval(187))
    equal(String(decoding: Trials.encoded(results) ?? Data(), as: UTF8.self) + "\n", String(decoding: answersData, as: UTF8.self),
          "the file Scripts/trials.py reads, to the letter")
    equal(Trials.resultsName(results, zone: TimeZone(secondsFromGMT: -18000)!), "Sill Trials f0924a0d6c iPhone19,4 2026-12-28 04.23.07.json", "its name")
    equal(Trials.Copy.text(results), "Trials: test-all-1227g f0924a0d6c, iPhone19,4, iOS 27.1, Sill 0.7.1 (4)\nPass: Turn it on (#770)\n"
          + "Fail: Fold it (#770): The key row flashed\nonce\nNote: Say whether it feels right (#770): Not tonight\n1 not answered", "Copy Answers")
    equal(Trials.Copy.progress(said), "2 of 3 done, 1 failed", "the row's line")
}
equal(Trials.recordName(.init(name: "", commit: "../x:y/z", made: "", mac: nil)), "xyz.json", "a tree's file stays in its folder")
equal(Trials.plain("..."), "unknown", "never an empty name")
equal(Trials.plain("Noah’s Duo"), "Noahs Duo", "plain letters alone")
equal(Trials.plain(String(repeating: "a", count: 90)).count, 40, "a short name")

// MARK: The words

equal(Trials.Copy.progress(.init(tree: tree, total: 8)), "Nothing answered yet, 8 to try", "none yet")
equal(Trials.Copy.progress(r), "All 4 done", "all done")
equal(Trials.Copy.macLine(tree), nil, "no Mac named, no line")
equal(Trials.Copy.sending(false, sends: false, mac: "M", device: "iPhone"), "Your answers go to M as a file when you close this page.", "nothing to send")
equal(Trials.Copy.sending(true, sends: true, mac: "M", device: "iPhone"), "Close this page and your answers go to M as a file.", "to send")
check(Trials.Copy.sending(true, sends: false, mac: "M", device: "iPad").hasPrefix("M isn’t taking files from this iPad right now. Your answers stay here"), "a Mac that takes none")

print(failures == 0 ? "ok   trials: \(cases) cases" : "\(failures) of \(cases) FAILED")
exit(failures == 0 ? 0 : 1)
