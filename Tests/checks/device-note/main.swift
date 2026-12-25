import Foundation

// DeviceNote (Sources/SillHost/DeviceNote.swift), with StreamProtocol: a device's own line in the Mac's log
// (ClientStats.note, issue #472): a paired device's alone, one clean line; and the field on the wire, which a device before
// it leaves out and a host before it skips.

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    checks += 1
    if !ok { failures += 1; print("FAIL \(what())") }
}

let note = "Full Screen: the controls came back by themselves (the window no longer fills the screen)."
check(DeviceNote.line(note, device: "iPad (iPad16,3)", paired: true) == "client iPad (iPad16,3) says: \(note)", "a paired device's line")
check(DeviceNote.line(note, device: "iPad", paired: false) == nil, "one that is not paired says nothing here")
check(DeviceNote.line(nil, device: "iPad", paired: true) == nil, "no note: no line")
for empty in ["", "   ", "\n\t", "\u{200B}\u{202E}"] { check(DeviceNote.line(empty, device: "iPad", paired: true) == nil, "nothing to read in it: no line") }
// A line break would forge a line of the log's, a bidirectional override would turn one round.
let forged = DeviceNote.line("a\n2026-12-21 09:00:00.000 Unlocked:\u{202E} this Mac", device: "iPad", paired: true)
check(forged == "client iPad says: a 2026-12-21 09:00:00.000 Unlocked: this Mac", "one line, whatever is in it (\(forged ?? "nil"))")
let long = DeviceNote.line(String(repeating: "x", count: 5_000), device: "iPad", paired: true)
check(long?.count == "client iPad says: ".count + DeviceNote.limit && DeviceNote.limit == 200, "200 characters at most")

// The wire: additive. A report without it has no key, so an older host reads what it always did; one with it reads back.
var stats = ClientStats(fps: 60, frameAgeMs: 12, rttMs: 4, device: "iPad")
let plain = String(decoding: Wire.encode(stats), as: UTF8.self)
check(!plain.contains("note"), "no note, no key: \(plain)")
stats.note = note
let sent = Wire.encode(stats)
check(Wire.decode(ClientStats.self, from: sent)?.note == note, "read back")
struct Older: Codable { var fps: Int; var frameAgeMs: Int; var rttMs: Int; var device: String }
check(Wire.decode(Older.self, from: sent)?.device == "iPad", "a host from before it skips the key")
check(Wire.decode(ClientStats.self, from: Data(#"{"fps":60,"frameAgeMs":12,"rttMs":4,"device":"iPhone"}"#.utf8)).map { $0.note == nil } == true, "a device from before it has none")

print("device-note: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
