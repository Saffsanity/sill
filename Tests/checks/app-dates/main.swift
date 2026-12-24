// AppDatesReader and AppUseRecord (Sources/SillHost/AppDatesReader.swift): see README.md.
import Foundation

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
let fm = FileManager.default
let scratch = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SILL_CHECK_SCRATCH"]!)
let now = Date().timeIntervalSince1970

// MARK: Last Used

let places = ["a": "/A.app", "b": "/B.app", "c": "/C.app", "d": "/D.app"]
let macOS: (String) -> Date? = { ["/A.app": Date(timeIntervalSince1970: 500), "/B.app": Date(timeIntervalSince1970: 900)][$0] }
var got = AppDatesReader.read("used", places: places, noted: ["a": 700.9, "b": 100, "c": 300, "x": 5], front: nil, now: 1000, macOS: macOS)
check(got == AppDates(of: "used", dates: ["a": 700, "b": 900, "c": 300]), "the newer of macOS's date and Sill's, whole; none with neither, none of an app not listed: \(got)")
got = AppDatesReader.read("used", places: places, noted: [:], front: "d", now: 1000.5, macOS: macOS)
check(got.dates == ["a": 500, "b": 900, "d": 1000] && got.system == nil, "the app in front is used now: \(got)")
check(AppDatesReader.read("used", places: places, noted: ["a": 5000], front: nil, now: 1000, macOS: macOS).dates["a"] == 1000, "never later than now")

// MARK: Last Updated

func make(_ path: String, plist: String?) -> String {
    let app = scratch.appendingPathComponent(path)
    try! fm.createDirectory(at: app, withIntermediateDirectories: true)
    if let plist {
        let file = app.appendingPathComponent(plist)
        try! fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! Data("<plist/>".utf8).write(to: file)
        // As its maker built it: the modification date of 1979.
        try! fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 315_550_800)], ofItemAtPath: file.path)
    }
    return app.path
}
func changed(_ path: String) -> Double { var i = stat(); _ = stat(path, &i); return Double(i.st_ctimespec.tv_sec) }
let mac = make("Mac.app", plist: "Contents/Info.plist"), phone = make("Phone.app", plist: "WrappedBundle/Info.plist"), bare = make("Bare.app", plist: nil)
// A second later something else in the apps changes (the folder's own date), and the date stays the plist's.
let plists = [changed(mac + "/Contents/Info.plist"), changed(phone + "/WrappedBundle/Info.plist")]
Thread.sleep(forTimeInterval: 1.1)
for app in [mac, phone] { try! Data().write(to: URL(fileURLWithPath: app + "/later")) }
got = AppDatesReader.read("updated", places: ["mac": mac, "phone": phone, "bare": bare, "gone": scratch.path + "/Gone.app"], noted: ["mac": 5], front: "bare",
                          now: Date().timeIntervalSince1970)
check(got.dates["mac"] == plists[0] && got.dates["phone"] == plists[1], "the change time of the Info.plist, an iPhone app's inside the app it wraps: \(got)")
check(abs((got.dates["mac"] ?? 0) - now) < 60 && changed(mac) > plists[0], "put here now, whatever its modification date and the folder's later change")
check(got.dates["bare"] == changed(bare) && got.dates["gone"] == nil && got.dates.count == 3, "one without a plist by its folder; one gone, none")
check(got.of == "updated" && got.system == [], "none of these is part of macOS")
check(AppDatesReader.read("updated", places: ["mac": mac], noted: [:], front: nil, now: 1000).dates == ["mac": 1000], "never later than now")
let link = scratch.appendingPathComponent("Link.app").path
try! fm.createSymbolicLink(atPath: link, withDestinationPath: "/System/Library/CoreServices/Finder.app")
got = AppDatesReader.read("updated", places: ["f": "/System/Library/CoreServices/Finder.app", "l": link, "mac": mac], noted: [:], front: nil, now: now + 10)
check(got.system == ["f", "l"] && got.dates["f"] != nil && got.dates["f"] == got.dates["l"], "macOS's own, through a link too: \(got)")

for (at, time, want) in [(nil, 10.0, false), (10.0, 10, true), (10, 11.9, true), (10, 12, false), (10, 9, false)] as [(Double?, Double, Bool)] {
    check(AppDatesReader.fresh(readAt: at, now: time) == want, "read at \(at.map { "\($0)" } ?? "never"), at \(time): \(want ? "again" : "anew")")
}

// MARK: What Sill keeps

var record = AppUseRecord(stored: ["a": 100.0, "b": "no", "c": 5000.0, "d": -1.0], now: 1000)
check(record.dates == ["a": 100], "stored: dates alone, none to come")
check(AppUseRecord(now: 1000).dates.isEmpty && AppUseRecord.key == "appsLastUsed", "nothing stored")
check(record.toSave(at: 1000) == nil && record.toSave(at: 1000, quitting: true) == nil, "nothing new, nothing written")
record.note("b", at: 1000.7); record.note(nil, at: 1001); record.note("", at: 1001)
check(record.dates == ["a": 100, "b": 1000], "an app in front, whole; one without an identifier is none")
check(record.toSave(at: 1001) == ["a": 100, "b": 1000], "the first is written at once")
record.note("b", at: 1100)
check(record.toSave(at: 1300) == nil && record.toSave(at: 1301) == ["a": 100, "b": 1100], "then every five minutes at most")
record.note("a", at: 1302)
check(record.toSave(at: 1303) == nil && record.toSave(at: 1303, quitting: true) == ["a": 1302, "b": 1100] && record.toSave(at: 1304, quitting: true) == nil, "and as Sill quits, once")
record.note("a", at: 1305)
check(record.toSave(at: 900) != nil, "the clock put back holds nothing up")
var many = AppUseRecord(now: 0)
for i in 1...450 { many.note("app\(i)", at: Double(i)) }
check(many.dates.count == 400 && many.dates["app50"] == nil && many.dates["app51"] == 51 && many.dates["app450"] == 450, "the newest 400")

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
