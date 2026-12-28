import CoreGraphics
import Foundation

// What the host reckons of devices that are only its trackpad (TrackpadSessions.swift): viewers, clicks, held buttons.
var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
final class Connection {}
let connections = (0..<4).map { _ in Connection() }
let ids = connections.map(ObjectIdentifier.init)
let aKey = Data("a".utf8), bKey = Data("b".utf8)      // two pairings
let phone = ids[0], pad = ids[1], back = ids[2], other = ids[3]

// Viewers.
do {
    var c = SessionCounts()
    c.counted(1, trackpadOnly: [phone], known: { _ in false })
    check(c.sessions == 1 && c.pictures == 0, "a trackpad that arrives is a session and at no moment a viewer")
    c.set(phone, trackpadOnly: true)
    check(c.pictures == 0, "its arrival says the same again")
    c.counted(2, trackpadOnly: [phone], known: { $0 == phone })
    check(c.sessions == 2 && c.pictures == 1, "a viewer beside it")
    c.set(phone, trackpadOnly: false)
    check(c.pictures == 2, "it shows the picture again")
    c.counted(2, trackpadOnly: [phone], known: { _ in true })
    check(c.pictures == 2, "a count from before that change does not undo it: a known device says its changes itself")
    c.set(phone, trackpadOnly: true); c.set(phone, trackpadOnly: false)      // as it leaves
    c.counted(1, trackpadOnly: [], known: { _ in true })
    check(c.sessions == 1 && c.pictures == 1, "the trackpad gone, the viewer left")
    c.set(pad, trackpadOnly: true); c.set(phone, trackpadOnly: true)
    check(c.pictures == 0, "never under none")
}

// Clicks.
do {
    let p = CGPoint(x: 100, y: 100), near = CGPoint(x: 106, y: 100), far = CGPoint(x: 120, y: 100)
    func clicks(_ downs: [(CGPoint, Double, Bool)]) -> [Int64] {
        var c = ClickCount()
        return downs.map { c.down(at: $0.0, now: $0.1, moved: $0.2); return c.clicks }
    }
    check(clicks([(p, 1, false), (p, 1.2, false), (p, 1.4, false)]) == [1, 2, 3], "taps in place: double, then triple")
    check(clicks([(p, 1, false), (near, 1.2, false)]) == [1, 2], "a few points off is still in place")
    check(clicks([(p, 1, false), (far, 1.2, false)]) == [1, 1], "too far")
    check(clicks([(p, 1, false), (p, 1.4, false)]) == [1, 1], "too late")
    check(clicks([(p, 1, false), (near, 1.2, true)]) == [1, 1], "moved since the last one: a drag, no double click")
    check(clicks([(p, 1, false), (p, 1.2, true), (p, 1.4, false)]) == [1, 1, 2], "and the row counts on from there")
}

// Another connection of the same device takes over: what the ones before it hold is let go of. Nothing is passed on and
// nothing waits for a device to come back: its new pad has no finger down, so a button kept for it stayed down.
do {
    var c = SessionCounts()
    for id in [phone, pad, back] { c.set(id, trackpadOnly: true) }
    let keys = [phone: aKey, back: aKey, pad: bKey, other: aKey]
    check(c.takenOver(by: back, key: { keys[$0] }) == [phone], "the same device's connection before it, and no other device's")
    check(!c.takenOver(by: back, key: { keys[$0] }).contains(other), "nor its window that shows a picture")
    check(c.takenOver(by: other, key: { keys[$0] }).isEmpty, "one that shows a picture takes no trackpad's buttons away")
    check(c.takenOver(by: pad, key: { keys[$0] }).isEmpty, "a device with one connection")
    check(c.takenOver(by: back, key: { _ in nil }).isEmpty, "no key says that two are the same device")
}

// The wiring, read as text.
let root = ProcessInfo.processInfo.environment["SILL_CHECK_TEXT"] ?? FileManager.default.currentDirectoryPath
func read(_ path: String) -> String { (try? String(contentsOfFile: root + "/" + path, encoding: .utf8)) ?? "" }
/// The lines of `text` from the one with `start` to the one with `end`.
func part(_ text: String, _ start: String, _ end: String) -> String {
    guard let a = text.range(of: start), let b = text.range(of: end, range: a.upperBound..<text.endIndex) else { return "" }
    return String(text[a.lowerBound..<b.upperBound])
}
do {
    let host = read("Sources/SillHost/StreamCoordinator.swift")
    let release = "injector.releaseTrackpadInput(of: "
    check(part(host, "server.onClientConnected = ", "self.privacy.joined(").contains("for old in self.counts.takenOver(by: id, key: { self.routes[$0]?.fingerprint }) { self.\(release)old) }"),
          "a connection that takes over lets go of what the one before it held")
    check(part(host, "let wasTrackpad = ", "self.revoked.remove(id)").contains("if wasTrackpad { self.\(release)id) }"), "a session that ends lets go at once")
    let stop = part(host, "private func stopBluetoothTrackpad(", "trial.radio.stop()")
    check(part(stop, "if trial.radio.active {", "}").contains(release) && stop.components(separatedBy: release).count == 2,
          "a trial that never became active leaves the drag on the normal connection alone")
    check(part(host, "private func acceptBluetoothTrackpad(", "for event in events").contains(release), "its first frame takes over from that connection")
    let remote = part(read("iOSClient/StreamClient+Remote.swift"), "func connectRemotely(", "dialSaved(")
    check(remote.contains("if TrackpadOnlyMode.begin(mac: macID, asked: nil) { trackpadOnlyChanged() }"), "Connect Remotely opens a Mac as that Mac was last used")
    check(read("iOSClient/StreamClient+Trust.swift").contains("if !always, let now, was == nil { TrackpadOnlyMode.set("),
          "only a Mac paired during its session takes that session's mode, no saved one the mode of the Mac before it")
}

print(failures == 0 ? "trackpad-sessions: all \(checks) checks passed" : "trackpad-sessions: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
