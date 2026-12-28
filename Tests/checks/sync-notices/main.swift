import Foundation

// SyncNotices (Sources/StreamProtocol/SyncNotices.swift) on its own: events, words, and the board by a clock of the check's.
var failures = 0, checks = 0
func eq<T: Equatable>(_ a: T, _ b: T, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if a != b { failures += 1; if failures < 40 { print("FAIL (line \(line)): \(what()): got \(a), expected \(b)") } }
}
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) { eq(ok, true, what(), line: line) }
typealias N = SyncNotices
typealias E = SyncNotices.Event
let mac = "Mac mini", device = "iPhone"
func say(_ e: [E]) -> [String] { N.notices(e, mac: mac, device: device).map { $0.text + ($0.detail.map { " | " + $0 } ?? "") } }

// MARK: - What a round did

let steps = [SyncStep(.make, "Test", sha256: ""), SyncStep(.rename, "a.txt", to: "b.txt", sha256: "1"),
             SyncStep(.rename, "notes.txt", to: "notes (iPhone).txt", sha256: "2"), SyncStep(.rename, "Old", to: "New", sha256: "3", folder: true),
             SyncStep(.remove, "gone.txt", sha256: "4"), SyncStep(.remove, "Gone", sha256: "5", folder: true),
             SyncStep(.prune, "Empty", sha256: "6", folder: true), SyncStep(.send, "notes (iPhone).txt", sha256: "2")]
eq(N.steps(steps, sends: ["notes (iPhone).txt", "New"]),
   [E(.added, "Test", folder: true), E(.renamed(to: "b.txt"), "a.txt"), E(.keptBoth(copy: "notes (iPhone).txt"), "notes.txt"),
    E(.renamed(to: "New"), "Old", folder: true), E(.deleted, "gone.txt"), E(.deleted, "Gone", folder: true)],
   "a round's steps: the conflict's copy known by its send, a folder never one, no word of a prune or a send")
eq(N.steps([SyncStep(.rename, "a", sha256: "1")], sends: []), [], "a rename to nothing says nothing")
var unknown = SyncStep(.make, "x", sha256: ""); unknown.op = "sparkle"
eq(N.steps([unknown], sends: []), [], "a step a later Mac knows says nothing")

let did = N.macSteps([SyncStep(.make, "Here", sha256: ""), SyncStep(.remove, "../secret", sha256: "1"), SyncStep(.rename, "a", to: "/b", sha256: "1"),
                      SyncStep(.remove, "In/x", sha256: "1"), SyncStep(.rename, "c", to: "d", sha256: "1")], depth: SyncPaths.maxDepth)
eq(did, [E(.added, "Here", folder: true, onMac: true), E(.deleted, "In/x", onMac: true), E(.renamed(to: "d"), "c", onMac: true)],
   "the Mac's own steps, on the Mac; a path out of the folder is none")
eq(N.macSteps([SyncStep(.remove, "In/x", sha256: "1"), SyncStep(.remove, "x", sha256: "1")], depth: 1), [E(.deleted, "x", onMac: true)],
   "no deeper than this device listed")
eq(N.macSteps((0..<3_000).map { SyncStep(.remove, "f\($0)", sha256: "1") }, depth: 1).count, SyncPolicy.maxEntries, "as many as a folder holds at most")

func move(_ target: String, base: String? = nil) -> SyncMove { SyncMove(name: target, target: target, size: 1, sha256: "1", base: base) }
eq(N.came(move("Test/a.txt"), conflicts: []), E(.added, "Test/a.txt"), "a new file")
eq(N.came(move("a.txt", base: "0"), conflicts: []), E(.updated, "a.txt"), "one in place of the version here")
eq(N.came(move("Notes.txt"), conflicts: [SyncPaths.key("notes.txt")]), nil, "the Mac's version of a conflict: said with the other")
eq(N.sent(["a", "b (iPhone)"], copies: ["b (iPhone)"]), [E(.sent, "a", onMac: true)], "this device's files the Mac kept, but a conflict's copy")

for r in FileReason.allCases {
    let one = N.problems(r.rawValue, byMac: true, ["a", "b"])
    if [.noRoom, .cantSave, .stalled].contains(r) { eq(one, [E(.failed(r.rawValue, byMac: true), "a"), E(.failed(r.rawValue, byMac: true), "b")], "\(r): each file") }
    else { eq(one, [], "\(r): no fault of a person's") }
    eq(N.refused(r.rawValue), [.tooMany, .cantSave].contains(r) ? [E(.stopped(r.rawValue), "")] : [], "\(r): a round refused")
}
eq(N.problems("sparkle", byMac: false, ["a"]) + N.refused("sparkle"), [], "a reason this build does not know")

// MARK: - The words

eq(say([E(.added, "a.txt")]), ["Added “a.txt” to the Sill Folder."], "a file")
eq(say([E(.added, "Test/a.txt")]), ["Added “a.txt” to Sill Folder › Test."], "a file in a folder")
eq(say([E(.added, "A/B/a.txt")]), ["Added “a.txt” to Sill Folder › A › B."], "two deep")
eq(say([E(.added, "A/B/C/a.txt")]), ["Added “a.txt” to Sill Folder › … › C."], "deeper: the last always")
eq(say([E(.added, "Test", folder: true)]), ["Added the folder “Test” to the Sill Folder."], "an empty folder")
eq(say([E(.added, "Test", folder: true), E(.added, "Test/a.txt")]), ["Added the folder “Test” with 1 item to the Sill Folder."], "a folder and its file: one thing")
eq(say([E(.added, "Test", folder: true), E(.added, "Test/In", folder: true), E(.added, "Test/In/a.txt")]),
   ["Added the folder “Test” with 2 items to the Sill Folder."], "a folder in it too")
eq(say([E(.deleted, "Test", folder: true), E(.deleted, "Test/In/a.txt")]), ["Deleted the folder “Test” from the Sill Folder."], "a file however deep in it")
eq(say([E(.added, "Test", folder: true), E(.added, "Tester.txt")]), ["Added 2 items to the Sill Folder."], "a name that only begins like it is not in it")
eq(say((1...400).map { E(.added, "f\($0)") }), ["Added 400 items to the Sill Folder."], "400 at once: one notice")
eq(say([E(.added, "Test/a"), E(.added, "test/b")]), ["Added 2 items to Sill Folder › Test."], "the folder both are in, by its key")
eq(say([E(.added, "A/a"), E(.added, "B/b")]), ["Added 2 items to the Sill Folder."], "in two folders")
eq(say([E(.added, "A/B/a"), E(.added, "A/C/b")]), ["Added 2 items to Sill Folder › A."], "in two folders of one")
eq(say([E(.updated, "Test/a.txt")]), ["Updated “a.txt” in Sill Folder › Test."], "a newer version")
eq(say([E(.updated, "a"), E(.updated, "b")]), ["Updated 2 files in the Sill Folder."], "two")
eq(say([E(.deleted, "Test", folder: true)]), ["Deleted the folder “Test” from the Sill Folder."], "a folder deleted")
eq(say([E(.deleted, "Test/a.txt")]), ["Deleted “a.txt” from Sill Folder › Test."], "a file deleted")
eq(say([E(.deleted, "a"), E(.deleted, "b")]), ["Deleted 2 items from the Sill Folder."], "two deleted")
eq(say([E(.renamed(to: "Trial"), "Test", folder: true)]), ["Renamed the folder “Test” to “Trial” in the Sill Folder."], "a folder renamed")
eq(say([E(.renamed(to: "T/b"), "T/a")]), ["Renamed “a” to “b” in Sill Folder › T."], "a file renamed")
eq(say([E(.renamed(to: "c"), "a"), E(.renamed(to: "d"), "b")]), ["Renamed 2 items in the Sill Folder."], "two renamed")
eq(say([E(.renamed(to: "Test/a.txt"), "a.txt")]), ["Moved “a.txt” to Sill Folder › Test."], "moved into a folder")
eq(say([E(.renamed(to: "a.txt"), "Test/a.txt")]), ["Moved “a.txt” from “Test” to the Sill Folder."], "moved to the top: from where")
eq(say([E(.renamed(to: "Test/b.txt"), "a.txt")]), ["Moved “a.txt” to Sill Folder › Test as “b.txt”."], "moved under a new name")
eq(say([E(.renamed(to: "T/a"), "a"), E(.renamed(to: "T/b"), "b")]), ["Moved 2 items to Sill Folder › T."], "two moved to one place")
eq(say([E(.renamed(to: "T/a"), "a"), E(.renamed(to: "U/b"), "b")]), ["Moved 2 items in the Sill Folder."], "two moved to two places")
eq(say([E(.deleted, "z"), E(.added, "a"), E(.added, "b"), E(.updated, "c"), E(.renamed(to: "e"), "d"), E(.renamed(to: "T/f"), "f")]),
   ["Sill Folder: 2 added, 1 updated, 1 renamed, 1 moved, 1 deleted."], "a mixed burst in one line")
eq(say([E(.added, "a"), E(.added, "a")]), ["Added “a” to the Sill Folder."], "the same twice is one")
eq(say([]), [], "nothing")
eq(say([E(.keptBoth(copy: "T/notes (Test).txt"), "T/notes.txt")]),
   ["Kept both versions of “notes.txt” in Sill Folder › T. | This iPhone’s is “notes (Test).txt”."], "both versions kept")
eq(say([E(.keptBoth(copy: "a (x)"), "a"), E(.keptBoth(copy: "b (x)"), "b")]),
   ["Kept both versions of 2 files in the Sill Folder. | This iPhone’s have its name in brackets."], "of two files")
eq(say([E(.failed("noRoom", byMac: false), "a")]), ["There isn’t enough room on this iPhone to sync “a”."], "no room here")
eq(say([E(.failed("noRoom", byMac: true), "a"), E(.failed("noRoom", byMac: true), "b")]), ["There isn’t enough room on Mac mini to sync 2 files."], "no room there, two files")
eq(say([E(.failed("cantSave", byMac: true), "T/a")]), ["Sill couldn’t save “a” in the Sill Folder on Mac mini."], "not saved there")
eq(say([E(.failed("stalled", byMac: true), "a")]), ["Syncing “a” stopped moving. Sill tries again."], "stalled")
eq(say([E(.failed("noRoom", byMac: false), "a"), E(.failed("noRoom", byMac: true), "b")]).count, 2, "each side's fault its own")
eq(say([E(.stopped("cantSave"), "")]), ["Sill couldn’t make the Sill Folder on Mac mini, so nothing syncs."], "no folder there")
eq(say([E(.stopped("tooMany"), "")]), [SyncCopy.deviceLine(.refused("tooMany"), mac: mac)], "too many: the Settings line's own words")
eq(say([E(.sent, "Test/a.txt", onMac: true)]), ["Copied “a.txt” to Sill Folder › Test on Mac mini."], "this device's file on the Mac")
eq(say([E(.deleted, "Test", folder: true, onMac: true)]), ["Deleted the folder “Test” from the Sill Folder on Mac mini."], "its deletion there")
eq(say([E(.added, "H", folder: true, onMac: true), E(.sent, "H/n", onMac: true), E(.deleted, "g", onMac: true)]),
   ["Sill Folder on Mac mini: 2 copied, 1 deleted."], "its changes there in one line")
eq(say([E(.sent, "s", onMac: true), E(.added, "a"), E(.keptBoth(copy: "n (x)"), "n"), E(.failed("stalled", byMac: false), "f")]),
   ["Syncing “f” stopped moving. Sill tries again.", "Kept both versions of “n” in the Sill Folder. | This iPhone’s is “n (x)”.",
    "Added “a” to the Sill Folder.", "Copied “s” to the Sill Folder on Mac mini."], "a fault first, then a conflict, then here, then there")
eq(N.notices([E(.keptBoth(copy: "b"), "a"), E(.stopped("tooMany"), ""), E(.added, "c")], mac: mac, device: device).map(\.kind), [.problem, .both, .change], "their kinds")

let long = String(repeating: "x", count: 60) + ".mov"
eq(N.short(long).count, 40, "a long name cut to its limit")
check(N.short(long).hasSuffix(".mov") && N.short(long).contains("…"), "its middle left out, its end kept")
eq(N.short(String(repeating: "y", count: 40)).count, 40, "one at the limit whole")
check(!N.short(String(repeating: "y", count: 40)).contains("…"), "and not cut")
eq(N.notices([E(.added, "A/B/c.txt")], mac: mac, device: device)[0].spoken, "Added “c.txt” to Sill Folder, A, B.", "as VoiceOver says a place")
eq(N.notices([E(.keptBoth(copy: "b"), "a")], mac: mac, device: device)[0].spoken, "Kept both versions of “a” in the Sill Folder. This iPhone’s is “b”.", "with its second line")

func files(_ t: Int, _ paths: [String], updates: Int = 0, total: UInt64 = 100, written: UInt64 = 0) -> N.Moving {
    N.Moving(transfer: t, paths: paths, updates: updates, total: total, written: written)
}
eq(N.moving(files(1, ["T/a.mov"], written: 42)), N.Notice(.moving, "Adding “a.mov” to Sill Folder › T", detail: "42%", fraction: 0.42), "a file on its way")
eq(N.moving(files(1, ["a", "b"])).text, "Adding 2 files to the Sill Folder", "two")
eq(N.moving(files(1, ["a"], updates: 1)).text, "Updating “a” in the Sill Folder", "a newer version on its way")
eq(N.moving(files(1, ["a", "b"], updates: 1)).text, "Syncing 2 files in the Sill Folder", "one new, one newer")
eq(N.moving(files(1, ["a"], written: 42)).spoken, "Adding “a” to the Sill Folder", "its percentage is VoiceOver's value, not its words")
eq([files(1, ["a"], total: 0), files(1, ["a"], total: 1000, written: 999), files(1, ["a"], total: 10, written: 12)].map(\.percent), [0, 99, 100], "percents")

eq(N.ownTitle(device: "iPad"), "Include This iPad’s Changes", "the second switch")
eq(Set([(false, false), (true, false), (true, true)].map { N.footnote(on: $0.0, own: $0.1, mac: mac, device: device) }).count, 3, "a footnote for each state")
eq(N.footnote(on: false, own: true, mac: mac, device: device), N.footnote(on: false, own: false, mac: mac, device: device), "off is off")
check(N.footnote(on: true, own: true, mac: mac, device: device).contains("made on this iPhone"), "its own changes said")

// MARK: - The board

/// A board and its clock, looked at as StreamClient does.
struct Rig {
    var b = N.Board()
    var free = true
    var again: Double?
    mutating func look(_ t: Double) -> String? { again = b.look(now: t, free: free, mac: mac, device: device); return b.shown?.text }
    /// What `look` shows now, and it is on the screen from now.
    mutating func see(_ t: Double) -> String? { let s = look(t); if let n = b.shown { b.seen(n.id, true, now: t); _ = look(t) }; return s }
}
let a = E(.added, "a"), b2 = E(.added, "b"), addedA = "Added “a” to the Sill Folder.", two = "Added 2 items to the Sill Folder."

do {   // One change: said once nothing more came for 2 s, for 5 s on the screen.
    var r = Rig()
    eq(r.look(0), nil, "nothing happened"); eq(r.again, nil, "and nothing to look at again")
    r.b.add([a], now: 0)
    eq(r.look(0), nil, "gathered first"); eq(r.again, 2, "for two seconds")
    eq(r.see(2), addedA, "then said"); eq(r.again, 7, "for five")
    eq(r.look(6.9), addedA, "still there"); eq(r.look(7), nil, "gone"); eq(r.again, nil, "and at rest")
}
do {   // A burst is one notice; one that never pauses is said after 10 s.
    var r = Rig()
    r.b.add([a], now: 0); _ = r.look(0); r.b.add([b2], now: 1.5)
    eq(r.look(2), nil, "more came"); eq(r.again, 3.5, "two seconds after the last"); eq(r.look(3.5), two, "both in one")
    var s = Rig()
    for i in 0...9 { s.b.add([E(.added, "f\(i)")], now: Double(i)); eq(s.look(Double(i)), nil, "never quiet") }
    eq(s.again, 10, "ten seconds at most"); eq(s.look(10), "Added 10 items to the Sill Folder.", "said all the same")
}
do {   // A first sync of 1,200 files in three transfers: one notice, with no gap in the files' line.
    var r = Rig()
    let all = (0..<1_200).map { "f\($0)" }
    var t = 0.0, words: [String] = []
    for (n, part) in [Array(all[0..<500]), Array(all[500..<1_000]), Array(all[1_000...])].enumerated() {
        r.b.move(files(n, part), now: t); _ = r.look(t)
        t += 2; r.b.move(files(n, part, written: 20), now: t); words.append(r.see(t) ?? "-")
        t += 8; r.b.add(part.map { E(.added, $0) }, now: t); r.b.move(nil, now: t); words.append(r.see(t) ?? "-")
        t += 3; words.append(r.look(t) ?? "-")         // the next listing's round
    }
    eq(words, ["Adding 500 files to the Sill Folder", "Adding 500 files to the Sill Folder", "Adding 500 files to the Sill Folder",
               "Adding 500 files to the Sill Folder", "Adding 500 files to the Sill Folder", "Adding 500 files to the Sill Folder",
               "Adding 200 files to the Sill Folder", "Added 1,200 items to the Sill Folder.", "Added 1,200 items to the Sill Folder."],
       "the line through all three, then one notice")
}
do {   // A full transfer with nothing after it: said after 20 s, or 2 s after a round finds nothing to do.
    let part = (0..<500).map { "f\($0)" }, said = "Added 500 items to the Sill Folder."
    var r = Rig()
    r.b.move(files(1, part), now: 0); r.b.add(part.map { E(.added, $0) }, now: 1); r.b.move(nil, now: 1)
    eq(r.look(1), nil, "more may come"); eq(r.again, 21, "for twenty seconds"); eq(r.look(20.9), nil, "still"); eq(r.look(21), said, "none came")
    r = Rig()
    r.b.move(files(1, part), now: 0); r.b.add(part.map { E(.added, $0) }, now: 1); r.b.move(nil, now: 1); r.b.settled(now: 4)
    eq(r.look(4), nil, "a round with nothing to do"); eq(r.again, 6, "two seconds more"); eq(r.look(6), said, "none came")
    r.b.settled(now: 7); eq(r.look(7), said, "a round after it changes nothing")
}
do {   // A big file: its line after 1.5 s, one notice whose percentage moves, and its end at once in its place.
    var r = Rig()
    r.b.move(files(1, ["big"]), now: 0)
    eq(r.look(0), nil, "not at once"); eq(r.again, 1.5, "after a second and a half")
    r.b.move(files(1, ["big"], written: 5), now: 1); eq(r.look(1), nil, "not yet"); eq(r.again, 1.5, "counted from its start")
    eq(r.see(1.5), "Adding “big” to the Sill Folder", "its line"); let id = r.b.shown?.id
    r.b.move(files(1, ["big"], written: 42), now: 30); eq(r.look(30), "Adding “big” to the Sill Folder", "moves on")
    eq(r.b.shown?.detail, "42%", "its percentage"); eq(r.b.shown?.id, id, "the same notice")
    r.b.add([E(.added, "big")], now: 60); eq(r.look(60), "Adding “big” to the Sill Folder", "placed, not yet over")
    r.b.move(nil, now: 60); eq(r.look(60), "Added “big” to the Sill Folder.", "its end at once, in the line's place")
    check(r.b.shown?.id != id, "a notice of its own")
}
do {   // A small or a fast file: no line of its own.
    var r = Rig()
    r.b.move(files(1, ["s"]), now: 0); r.b.move(files(1, ["s"], written: 60), now: 1.5)
    eq(r.look(1.5), nil, "as good as over: no line for a blink")
    r.b.move(files(1, ["s"], written: 100), now: 9); eq(r.look(9), nil, "every byte here: none")
    r.b.add([E(.added, "s")], now: 9); r.b.move(nil, now: 9); eq(r.look(9), nil, "gathered as any"); eq(r.look(11), "Added “s” to the Sill Folder.", "said")
    r = Rig(); r.b.move(files(1, ["empty"], total: 0), now: 0); eq(r.look(3), nil, "nothing to write: no line")
    r = Rig(); r.b.move(files(1, ["s"]), now: 0); r.b.move(files(1, ["s"], written: 40), now: 1.5)
    eq(r.look(1.5), "Adding “s” to the Sill Folder", "as long again to go: its line")
}
do {   // A transfer that stopped with its line up, nothing placed: the line goes, and nothing hurries later.
    var r = Rig()
    r.b.move(files(1, ["s"]), now: 0); eq(r.see(2), "Adding “s” to the Sill Folder", "its line"); r.b.move(nil, now: 3)
    eq(r.look(3), nil, "gone with it"); r.b.add([a], now: 4); eq(r.look(4), nil, "a later change is gathered as any"); eq(r.look(6), addedA, "and said")
}
do {   // Hidden: gone for that transfer, whose end is still said; the next has its own.
    var r = Rig()
    r.b.move(files(1, ["big"]), now: 0); eq(r.see(2), "Adding “big” to the Sill Folder", "its line")
    r.b.hide(); eq(r.look(2), nil, "hidden"); r.b.move(files(1, ["big"], written: 50), now: 10); eq(r.look(10), nil, "stays so")
    r.b.add([a], now: 11); eq(r.look(15), nil, "one of its files here: said with the rest at its end")
    r.b.add([E(.added, "big")], now: 20); r.b.move(nil, now: 20); eq(r.look(20), nil, "in no hurry"); eq(r.see(22), two, "its end is said")
    r.b.hide(); eq(r.look(22), two, "only the files' line hides")
    _ = r.look(27); r.b.move(files(2, ["next"]), now: 30); eq(r.look(32), "Adding “next” to the Sill Folder", "the next transfer's line")
}
do {   // Its time runs only on the screen; one read is done.
    var r = Rig()
    r.b.add([a], now: 0); eq(r.see(2), addedA, "said"); let id = r.b.shown!.id
    r.b.seen(id, false, now: 3); eq(r.look(3), addedA, "a second on the screen: not read yet"); eq(r.look(100), addedA, "it waits")
    r.b.seen(id, true, now: 100); _ = r.look(100); eq(r.again, 104, "the rest of its five"); eq(r.look(103.9), addedA, "there"); eq(r.look(104), nil, "gone")
    r = Rig(); r.b.add([a], now: 0); _ = r.see(2); r.b.seen(r.b.shown!.id, false, now: 4); eq(r.look(4), nil, "two seconds read: not said again")
    r = Rig(); r.b.add([a], now: 0); _ = r.see(2); r.b.seen(r.b.shown!.id, false, now: 3); eq(r.look(302), nil, "a change nobody came back to in five minutes")
    r = Rig(); r.b.add([a], now: 0); _ = r.see(2); r.b.seen(r.b.shown!.id, true, now: 5); eq(r.look(7), nil, "said twice to be there: its time is one")
    r = Rig(); r.b.add([a], now: 0); _ = r.see(2); r.b.seen(99, false, now: 5); eq(r.look(6), addedA, "another notice's word changes nothing")
}
do {   // Never on the screen: said again with what came meanwhile.
    var r = Rig()
    r.b.add([a], now: 0); eq(r.look(2), addedA, "said, seen by nobody"); r.b.add([b2], now: 3)
    eq(r.look(4), addedA, "gathered"); eq(r.look(5), two, "both, in one")
    eq(r.see(5), two, "on the screen"); r.b.add([E(.added, "c")], now: 6); eq(r.look(8), two, "one seen has its time first")
    eq(r.look(10), "Added “c” to the Sill Folder.", "then the next, alone")
}
do {   // Another chip has the place.
    var r = Rig(); r.free = false
    r.b.add([a], now: 0); eq(r.look(2), nil, "waits"); eq(r.again, 3, "asked every second"); r.free = true; eq(r.look(3), addedA, "its turn")
    r.free = false; eq(r.look(3.5), nil, "never seen, the place taken: it waits again"); r.free = true; eq(r.look(4.5), addedA, "and comes back")
    r.b.seen(r.b.shown!.id, true, now: 5); r.free = false; eq(r.look(6), addedA, "one on the screen is the view's to hide")
    r = Rig(); r.b.move(files(1, ["big"]), now: 0); _ = r.see(2); r.free = false; eq(r.look(3), nil, "the files' line gives way"); eq(r.again, 4, "and asks again")
    r.free = true; eq(r.look(4), "Adding “big” to the Sill Folder", "and is back")
}
do {   // How long what waits is kept.
    var r = Rig(); r.free = false
    r.b.add([a, E(.keptBoth(copy: "n (x)"), "n"), E(.failed("noRoom", byMac: false), "f")], now: 0); eq(r.look(300), nil, "five minutes on"); r.free = true
    eq(r.look(301), "There isn’t enough room on this iPhone to sync “f”.", "a fault waits until it is seen")
    r.b.seen(r.b.shown!.id, true, now: 301); eq(r.look(308.9), "There isn’t enough room on this iPhone to sync “f”.", "for eight seconds")
    eq(r.see(309), "Kept both versions of “n” in the Sill Folder.", "and a conflict after it"); eq(r.look(317), nil, "the change is too old")
    r = Rig(); r.b.add([E(.keptBoth(copy: "n (x)"), "n")], now: 0); _ = r.see(2); r.b.seen(r.b.shown!.id, false, now: 3)
    eq(r.look(2_000), "Kept both versions of “n” in the Sill Folder.", "one that left before it was read waits as long as it takes")
}
do {   // Nothing said twice: a document that saves itself, a fault each round meets.
    var r = Rig(); let up = E(.updated, "doc")
    r.b.add([up], now: 0); eq(r.see(2), "Updated “doc” in the Sill Folder.", "saved"); eq(r.look(7), nil, "said")
    r.b.add([up], now: 30); eq(r.look(32), nil, "saved again within the minute: nothing"); r.b.add([up], now: 62); eq(r.see(64), "Updated “doc” in the Sill Folder.", "a minute on: said")
    r = Rig(); let bad = E(.failed("cantSave", byMac: true), "f")
    r.b.add([bad], now: 0); _ = r.see(2); eq(r.look(10), nil, "a fault said"); r.b.add([bad], now: 100); eq(r.look(102), nil, "the next round's: nothing")
    r.b.clear(); r.b.add([bad], now: 200); eq(r.look(202), nil, "nor after a new session"); r.b.add([bad], now: 602); eq(r.look(604) != nil, true, "ten minutes on: said")
    r = Rig(); r.b.add([a], now: 0); _ = r.see(2); _ = r.look(7); r.b.add([a], now: 8); eq(r.look(10), addedA, "added again is news")
}
do {   // The switches, and the session's end.
    let own = E(.sent, "s", onMac: true)
    var r = Rig(); r.b.add([own], now: 0); eq(r.look(2), nil, "this device's own changes: not said unless asked for")
    r.b.set(on: true, own: true); r.b.add([own], now: 3); eq(r.look(5), "Copied “s” to the Sill Folder on Mac mini.", "asked for")
    r = Rig(); r.b.set(on: true, own: true); r.b.add([own, a], now: 0); r.b.set(on: true, own: false); eq(r.see(2), addedA, "turned off meanwhile: only the Mac's"); eq(r.look(7), nil, "and nothing after it")
    r = Rig(); r.b.add([E(.failed("noRoom", byMac: true), "f")], now: 0); eq(r.look(2) != nil, true, "a fault with this device's file is said all the same")
    r = Rig(); r.b.add([a], now: 0); _ = r.see(2); r.b.set(on: false, own: false); eq(r.look(3), nil, "turned off: gone at once"); eq(r.again, nil, "and at rest")
    r.b.add([a], now: 4); r.b.move(files(1, ["big"]), now: 4); eq(r.look(9), nil, "off: nothing"); r.b.set(on: true, own: false); eq(r.look(10), nil, "on again: nothing from before")
    r = Rig(); r.b.add([a], now: 0); r.b.move(files(1, ["x"]), now: 0); r.b.clear(); eq(r.look(5), nil, "the session over: nothing left"); check(r.b.on, "its switch kept")
    r.b.add([a], now: 6); _ = r.look(8); let first = r.b.shown!.id; r.b.clear(); r.b.add([a], now: 9); _ = r.look(11)
    check(r.b.shown!.id > first, "a number never used twice")
}

// MARK: - 3,000 random sessions

struct Rng: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) } }
var rng = Rng(s: 22_12_2026)
let names = ["a", "b.txt", "T", "T/a", "T/U", "T/U/c", "V/W/X/d", long]
func randomEvent() -> E {
    let p = names.randomElement(using: &rng)!, q = names.randomElement(using: &rng)!, onMac = Bool.random(using: &rng)
    let what: E.What = [.added, .updated, .renamed(to: q), .deleted, .keptBoth(copy: p + " (x)"), .sent, .failed(["noRoom", "cantSave", "stalled"].randomElement(using: &rng)!, byMac: onMac),
                        .stopped("tooMany")].randomElement(using: &rng)!
    return E(what, p, folder: Bool.random(using: &rng), onMac: onMac)
}
for session in 0..<3_000 {
    var b = N.Board(), t = 0.0, transfer = 0, on: Int?, seen: Set<String> = [], owed: Set<String> = [], looks = 0, bad: String?
    let owns = Bool.random(using: &rng)
    b.set(on: true, own: owns)
    var again: Double?
    func turn(_ free: Bool, screen: Bool) {
        looks += 1
        again = b.look(now: t, free: free, mac: mac, device: device)
        if let n = b.shown {
            if n.text.isEmpty || (n.kind != .moving && !n.text.hasSuffix(".")) || n.text.contains("  ") || n.text.contains("“”") { bad = "words: \(n.text)" }
            if on != n.id, screen { b.seen(n.id, true, now: t); on = n.id; seen.insert(n.text); again = b.look(now: t, free: free, mac: mac, device: device) }
        } else { on = nil }
        if let again, again < t + 0.009 { bad = "looks again in no time: \(again) at \(t)" }
        if again == nil, b.shown.map({ $0.kind != .moving }) ?? false, on != nil { bad = "a notice that never goes" }
    }
    for _ in 0..<Int.random(in: 1...25, using: &rng) {
        t += [0.05, 0.4, 1, 3, 30].randomElement(using: &rng)!
        switch Int.random(in: 0..<5, using: &rng) {
        case 0, 1:
            let e = (0..<Int.random(in: 1...6, using: &rng)).map { _ in randomEvent() }
            for x in e { if case .stopped = x.what { owed.insert(SyncCopy.deviceLine(.refused("tooMany"), mac: mac)) } }
            b.add(e, now: t)
        case 2: transfer += 1; b.move(files(transfer, ["m"], written: UInt64.random(in: 0...100, using: &rng)), now: t)
        case 3: b.move(nil, now: t)
        default: b.settled(now: t)
        }
        turn(Int.random(in: 0..<4, using: &rng) > 0, screen: true)
        if let s = b.shown, on == nil { bad = "shown, not on the screen: \(s.text)" }
    }
    b.move(nil, now: t); looks = 0; turn(true, screen: true)
    while let next = again, looks < 200 { t = next; turn(true, screen: true) }
    if b.shown != nil { bad = "never at rest: \(b.shown!.text)" }
    if looks >= 200 { bad = "looks without end" }
    if !owed.isSubset(of: seen) { bad = "a fault never seen" }
    eq(bad, nil, "session \(session)")
}

print("sync-notices: \(checks - failures)/\(checks) checks passed")
exit(failures == 0 ? 0 : 1)
