import Foundation

typealias Inbox = ShareHandoff
let fm = FileManager.default
let env = ProcessInfo.processInfo.environment
let seed = env["SILL_CHECK_SEED"].flatMap(UInt64.init) ?? 466
var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { failures += 1 }
    print(ok ? "ok   \(what)" : "FAIL \(what)")
}

func rejects(_ what: String, _ action: () throws -> Void) {
    do { try action(); check(false, what) } catch { check(true, what) }
}

func names() {
    check(Inbox.name("../../a\\..\\photo.jpg") == "photo.jpg", "only a basename")
    check(Inbox.name(" \0\n.\t.b:a\u{202e}d\u{2028}.pdf. ") == "b-ad.pdf", "controls, direction, dots and colon")
    check(["", ".", "..", " /", ".  .", "\0"].allSatisfy { Inbox.name($0) == "File" }, "empty names")
    check(Inbox.name(".hidden") == "hidden" && Inbox.name("MANIFEST.JSON") == "MANIFEST 2.JSON", "hidden and reserved")
    check(Inbox.name("e\u{301}.jpg").utf8.elementsEqual("é.jpg".utf8), "NFC, byte for byte")
    let long = String(repeating: "😀", count: 130) + ".mov"
    let one = Inbox.name(long), two = Inbox.name(long, taken: [one])
    check(one.utf8.count == 200 && one.hasSuffix(".mov") && two.utf8.count <= 200 && two.hasSuffix(" 2.mov"), "cut before suffix")
    check(Inbox.name("a" + String(repeating: "\u{301}", count: 200) + ".png") == "File.png", "oversize grapheme")

    var state = seed
    func next(_ limit: Int) -> Int {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Int((state >> 32) % UInt64(limit))
    }
    let parts = ["a", " ", ".", "/", "\\", ":", "é", "e\u{301}", "\u{301}", "\u{200b}", "\0", "\r", "\u{85}", "图", "😀", ".heic"]
    for i in 0..<5000 {
        var raw = ""
        for _ in 0..<next(160) { raw += parts[next(parts.count)] }
        let name = Inbox.name(raw)
        let ok = (1...200).contains(name.utf8.count) && !name.hasPrefix(".") && !name.hasSuffix(".")
            && name.rangeOfCharacter(from: .controlCharacters.union(CharacterSet(charactersIn: "/\\:"))) == nil
            && name.utf8.elementsEqual(name.precomposedStringWithCanonicalMapping.utf8) && Inbox.name(name) == name
        if !ok { check(false, "seed \(seed) case \(i) \(raw.debugDescription) became \(name.debugDescription)"); return }
    }
    check(true, "5,000 names, seed \(seed)")
}

func disk() throws {
    let root = URL(fileURLWithPath: env["SILL_CHECK_SCRATCH"] ?? NSTemporaryDirectory())
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? fm.removeItem(at: root) }
    let inbox = try Inbox(container: root)
    let other = root.appendingPathComponent("another")
    try fm.createDirectory(at: other, withIntermediateDirectories: false)
    try fm.createSymbolicLink(at: other.appendingPathComponent("ShareInbox"), withDestinationURL: root)
    rejects("symlinked inbox") { _ = try Inbox(container: other) }
    let staging = root.appendingPathComponent("ShareInbox/staging")
    let pending = root.appendingPathComponent("ShareInbox/pending")
    let out = root.appendingPathComponent("out")
    let file = root.appendingPathComponent("original")
    let bytes = Data([0, 1, 255])
    try bytes.write(to: file)
    let link = root.appendingPathComponent("link")
    try fm.createSymbolicLink(at: link, withDestinationURL: file)
    var draft = try inbox.begin()
    rejects("empty share") { try inbox.commit(draft) }
    for (what, url) in [("folder", root), ("symlink", link), ("web", URL(string: "https://invalid.example/file")!),
                        ("remote file", URL(string: "file://server" + file.path)!),
                        ("parent component", URL(string: root.absoluteString + "another/../original")!),
                        ("query", file.appending(queryItems: [.init(name: "x", value: "y")]))] {
        rejects(what) { try draft.add(url, as: "bad") }
    }
    try draft.add(file, as: "../photo.jpg")
    try draft.add(file, as: "photo.jpg")
    try draft.add(file, as: "Photo.JPG")
    try draft.add(file, as: "manifest.json")
    let staged = try fm.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil)[0]
    check(try inbox.first() == nil, "unfinished staging invisible")
    check(!fm.fileExists(atPath: staged.appendingPathComponent("manifest.json").path), "no manifest until commit")
    let fresh = try inbox.begin()
    try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3601)], ofItemAtPath: staged.path)
    try inbox.cleanStaging()
    check(!fm.fileExists(atPath: staged.path), "abandoned staging removed")
    check(try fm.contentsOfDirectory(atPath: staging.path).count == 1, "fresh staging survives")
    fresh.cancel()
    check(try fm.contentsOfDirectory(atPath: staging.path).isEmpty, "cancel removes only the draft")

    func put(_ names: [String], at time: Double) throws {
        var d = try inbox.begin()
        for name in names { try d.add(file, as: name) }
        try inbox.commit(d, now: Date(timeIntervalSince1970: time))
    }
    try put(["later.mov"], at: 1000)
    try put(["../photo.jpg", "photo.jpg", "Photo.JPG", "manifest.json"], at: 999)
    check(try fm.contentsOfDirectory(atPath: staging.path).isEmpty, "commit moves out of staging")
    guard let batch = try Inbox(container: root).first() else { check(false, "reopen pending"); return }
    let folder = batch.urls[0].deletingLastPathComponent()
    let manifest = folder.appendingPathComponent("manifest.json")
    check(folder.deletingLastPathComponent().path == pending.path && fm.fileExists(atPath: manifest.path), "published with manifest")
    check(batch.urls.map(\.lastPathComponent) == ["photo.jpg", "photo 2.jpg", "Photo 3.JPG", "manifest 2.json"], "FIFO and duplicate names")
    let saved = try Data(contentsOf: manifest)
    func skips(_ reason: String) throws {
        check(try inbox.first()?.urls.first?.lastPathComponent == "later.mov", "skip " + reason)
    }
    let json = String(decoding: saved, as: UTF8.self)
    for (reason, text) in [("malformed JSON", "{"), ("empty manifest", "[]"),
                           ("path traversal", json.replacingOccurrences(of: "photo.jpg", with: "../../../original")),
                           ("duplicate entry", json.replacingOccurrences(of: "photo 2.jpg", with: "photo.jpg")),
                           ("oversized manifest", String(repeating: " ", count: 270000) + json)] {
        try Data(text.utf8).write(to: manifest)
        try skips(reason)
    }
    let outside = root.appendingPathComponent("outside.json")
    try saved.write(to: outside)
    try fm.removeItem(at: manifest)
    try fm.createSymbolicLink(at: manifest, withDestinationURL: outside)
    try skips("linked manifest")
    try fm.removeItem(at: manifest)
    try saved.write(to: manifest)
    try fm.removeItem(at: batch.urls[0])
    try fm.createSymbolicLink(at: batch.urls[0], withDestinationURL: file)
    try skips("symlink to original")
    rejects("no claim of a replaced file") { _ = try inbox.claim(batch, into: out) }
    try fm.removeItem(at: batch.urls[0])
    try Data([1]).write(to: batch.urls[0])
    try skips("truncated file")
    try bytes.write(to: batch.urls[0])
    try fm.createSymbolicLink(at: out, withDestinationURL: other)
    rejects("symlinked outbox") { _ = try inbox.claim(batch, into: out) }
    try fm.removeItem(at: out)
    check(batch.isPending, "failed claim leaves the batch pending")
    let claimed = try inbox.claim(batch, into: out)
    check(!batch.isPending, "a stale question is no longer eligible")
    check(try fm.contentsOfDirectory(atPath: claimed[0].deletingLastPathComponent().path).count == 4, "no manifest to send")
    check(try claimed.allSatisfy { try Data(contentsOf: $0) == bytes } && !fm.fileExists(atPath: folder.path), "claim takes every file")
    rejects("no second claim") { _ = try inbox.claim(batch, into: out) }
    try inbox.discard(batch)
    guard let later = try inbox.first() else { check(false, "next share"); return }
    try inbox.discard(later)
    try inbox.discard(later)
    check(try inbox.first() == nil && fm.fileExists(atPath: file.path), "discard twice, original intact")

    var waiting = try inbox.begin()
    try waiting.add(file, as: "waiting")
    for i in 0..<32 { try put(["x"], at: Double(i)) }
    rejects("full queue on begin") { _ = try inbox.begin() }
    rejects("full queue at commit") { try inbox.commit(waiting) }
    waiting.cancel()
}

print("share-handoff seed \(seed)")
names()
check(Inbox.fits(count: 499, total: 99_999_999_999, adding: 1), "last file and byte")
check(!Inbox.fits(count: 500, total: 0, adding: 0), "501 files")
check(!Inbox.fits(count: 1, total: 1, adding: 100_000_000_000) && !Inbox.fits(count: 0, total: 0, adding: .max), "aggregate and file limits")
do { try disk() } catch { check(false, "disk: \(error)") }
print("share-handoff: \(failures) failed, seed \(seed)")
exit(failures == 0 ? 0 : 1)
