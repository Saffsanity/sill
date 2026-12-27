import CoreGraphics
import Foundation

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: String) {
    checks += 1
    if !ok { failures += 1; print("FAIL \(what)") }
}

// MARK: The door

check(SillItself.bundleID == "me.saffer.sill.mac", "Sill's own bundle ID")
for id in ["me.saffer.sill.mac", "ME.Saffer.Sill.Mac"] {
    check(SillItself.isIt(id), "\(id) is Sill")
    check(OwnApp.refuses(id, own: "me.saffer.sill.mac") && OwnApp.refuses(id, own: nil) && OwnApp.refuses(id, own: "com.example.host"), "\(id) refused, whatever this process is")
}
for id in ["com.apple.Notes", "me.saffer.sill", "me.saffer.sill.mac.camera", "me.saffer.sill.macs", "me.saffer.other", ""] {
    check(!SillItself.isIt(id) && !OwnApp.refuses(id, own: "me.saffer.sill.mac") && !OwnApp.refuses(id, own: nil), "\(id) is another app")
}
check(OwnApp.refuses("com.example.host", own: "com.example.host") && OwnApp.refuses("com.example.HOST", own: "com.example.host"), "this process under another name")
check(OwnApp.showsDesktop(brings: true, streaming: true) && OwnApp.showsDesktop(brings: true, streaming: false), "an ask to bring it shows the Desktop")
check(OwnApp.showsDesktop(brings: false, streaming: false), "one to open it does where nothing shows")
check(!OwnApp.showsDesktop(brings: false, streaming: true), "and takes no picture away")
let line = OwnApp.refusedLine(device: "Noah's iPhone")
check(line.contains("Noah's iPhone") && line.contains("Sill itself") && !line.contains("\n"), "one line, with the device")

// MARK: Accessibility, with stand-ins for macOS's calls

/// What a stand-in was asked: the real one makes an element, and everything after goes through that element.
var made: [pid_t] = []
func make(_ pid: pid_t) -> String { made.append(pid); return "app \(pid)" }
let own: pid_t = 500
check(OwnApp.element(own, own: own, make) == nil && made.isEmpty, "Sill's own process never reaches Accessibility")
check(OwnApp.element(501, own: own, make) == "app 501" && made == [501], "another app's does, once")
made = []
check(OwnApp.element(getpid(), make) == nil && made.isEmpty, "this process is the own one unless said")
check(OwnApp.element(getpid() + 1, make) != nil, "and no other")
var random = SystemRandomNumberGenerator()
made = []
for _ in 0..<5000 {
    let own = pid_t.random(in: 1...20, using: &random), pid = pid_t.random(in: 1...20, using: &random), before = made.count
    let got = OwnApp.element(pid, own: own, make)
    check((got == nil) == (pid == own) && made.count == before + (pid == own ? 0 : 1), "\(pid) asked by \(own)")
}

check(OwnApp.asksFocus(front: 501, own: own, ownKey: false), "another app in front: asked what has the keyboard")
check(!OwnApp.asksFocus(front: own, own: own, ownKey: false), "Sill in front: nobody")
check(!OwnApp.asksFocus(front: 501, own: own, ownKey: true), "a window of Sill's with the keyboard over another app: nobody")
check(!OwnApp.asksFocus(front: getpid(), ownKey: false), "this process is the own one unless said")

let settings = (pid: own, frame: CGRect(x: 100, y: 100, width: 400, height: 300)), notes = (pid: pid_t(501), frame: CGRect(x: 0, y: 0, width: 1000, height: 800))
check(OwnApp.asksWhatLies(at: CGPoint(x: 50, y: 50), own: own, windows: [settings, notes]), "beside Sill's window")
check(!OwnApp.asksWhatLies(at: CGPoint(x: 200, y: 200), own: own, windows: [settings, notes]), "on it")
check(!OwnApp.asksWhatLies(at: CGPoint(x: 200, y: 200), own: own, windows: [notes, settings]), "and where it lies behind another")
check(OwnApp.asksWhatLies(at: CGPoint(x: 200, y: 200), own: own, windows: [notes]) && OwnApp.asksWhatLies(at: .zero, own: own, windows: []), "with no window of Sill's")

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
