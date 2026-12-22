import Foundation

// WindowsByID (Sources/StreamProtocol/WindowsByID.swift): a window that another program lists twice, macOS for Sill for Mac or
// a Mac for a device, is taken once, and ends neither (issue #380's search for what could end Sill as this Mac's displays
// change). Then the places that key a list of windows by their ID, read as text.

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    checks += 1
    if !ok { failures += 1; print("FAIL \(what())") }
}

let twice = WindowsByID.first([(7, "a"), (9, "b"), (7, "c")] as [(UInt32, String)], id: { $0.0 })
check(twice.count == 2 && twice[7]?.1 == "a" && twice[9]?.1 == "b", "two windows of one ID: the first")
check(WindowsByID.first([(UInt32, String)](), id: { $0.0 }).isEmpty, "none: none")
for _ in 0..<2_000 {
    let ids = (0..<Int.random(in: 0...30)).map { _ in UInt32.random(in: 0...20) }
    let windows = Array(ids.enumerated()), byID = WindowsByID.first(windows, id: { $0.element })
    check(Set(byID.keys) == Set(ids) && byID.allSatisfy { id, w in ids.firstIndex(of: id) == w.offset }, "every ID once, the first of each: \(ids)")
}

func source(_ path: String) -> String { (try? String(contentsOfFile: path, encoding: .utf8)) ?? "" }      // run from the repository's root
let catalog = source("Sources/SillHost/WindowCatalog.swift"), device = source("iOSClient/StreamClient.swift")
check(catalog.components(separatedBy: "WindowsByID.first(").count == 3 && !catalog.contains("uniqueKeysWithValues"),
      "the Mac's catalog keys no list of windows by an ID it takes for unique")
check(device.contains("let byID = WindowsByID.first(windows, id: \\.id)") && !device.contains("Dictionary(uniqueKeysWithValues: windows"),
      "nor does the device what a Mac sent it")

print("windows-by-id: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
