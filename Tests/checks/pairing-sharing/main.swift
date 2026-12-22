import AppKit
import Foundation

// Checks PairingWindowSharing (Sources/SillMenuBar, issue #108): whether screen sharing (Screen
// Sharing, Apple Remote Desktop, VNC apps) shows the pairing window. Settings › Devices' "Show the
// pairing window to screen sharing" decides it alone: hidden while off, as before the switch; shown
// while on, whoever opened the window, the Mac's user from the menu or a pane, or a device by asking
// (a Mac used only through Screen Sharing pairs through the window a device's tap opens). Then what
// the window server is told for each answer (`windowSharingType`, which PairDeviceWindowController
// sets on the window): `.none` hidden, `.readOnly`, AppKit's default, shown. And the Log's lines,
// which never carry a code. Pure: AppKit is imported for `NSWindow.SharingType` alone, so it runs
// with no window and no screen.

var failures = 0
var checks = 0
func check<T: Equatable>(_ desc: String, _ got: T, _ want: T) {
    checks += 1
    if got == want { print("ok: \(desc)"); return }
    failures += 1
    print("FAIL: \(desc): got \(got), want \(want)")
}

// The switch off, the default: hidden, as the window always was before it.
check("off, a window the Mac's user opened (the menu, a pane, New Code) → hidden",
      PairingWindowSharing.pairingWindow(switchOn: false, byDevice: false), .hidden)
check("off, a window a device's ask opened → hidden",
      PairingWindowSharing.pairingWindow(switchOn: false, byDevice: true), .hidden)

// The switch on: shown, whoever opened it.
check("on, a window the Mac's user opened → shown",
      PairingWindowSharing.pairingWindow(switchOn: true, byDevice: false), .shown)
check("on, a window a device's ask opened → shown (the device's tap is how a Mac seen over Screen Sharing pairs)",
      PairingWindowSharing.pairingWindow(switchOn: true, byDevice: true), .shown)

// One window through a session, asked as PairDeviceWindowController asks (as the window is made,
// before any offer: no opener yet; as each offer shows; at each change of the switch): every answer
// follows the switch alone, so a window open when it changes follows it, and an offer from the
// other opener changes nothing.
var switchOn = false
var byDevice = false
let steps: [(String, () -> Void, PairingWindowSharing)] = [
    ("made with the switch off", {}, .hidden),
    ("a device asks: its offer shows", { byDevice = true }, .hidden),
    ("the switch on while that window is open", { switchOn = true }, .shown),
    ("the Mac's user opens a window over it", { byDevice = false }, .shown),
    ("a device asks again while it is open", { byDevice = true }, .shown),
    ("the switch off while it is open", { switchOn = false }, .hidden),
    ("the Mac's user's offer again", { byDevice = false }, .hidden),
    ("the switch on with the window closed, then a device's ask", { switchOn = true; byDevice = true }, .shown),
]
for (what, change, want) in steps {
    change()
    check("one window: \(what)", PairingWindowSharing.pairingWindow(switchOn: switchOn, byDevice: byDevice), want)
}

// What the window server is told: the part of the rule that reaches Screen Sharing. A swap here
// would hide the window with the switch on and show it with the switch off, every case above
// passing. By name, since `NSWindow.SharingType` prints its type's name alone.
func sharingName(_ type: NSWindow.SharingType) -> String {
    switch type {
    case .none: "none"
    case .readOnly: "readOnly"
    default: "rawValue \(type.rawValue)"
    }
}
check("hidden → NSWindow.SharingType.none (Screen Sharing and other remote viewers leave the window out)",
      sharingName(PairingWindowSharing.hidden.windowSharingType), "none")
check("shown → NSWindow.SharingType.readOnly (AppKit's default: shown as any window is)",
      sharingName(PairingWindowSharing.shown.windowSharingType), "readOnly")

// The Log's lines: what the switch does, in the house words, and never a code (no digit at all).
let onLine = PairingWindowSharing.line(on: true)
let offLine = PairingWindowSharing.line(on: false)
check("the line when it turns on",
      onLine, "Pairing window: shown to screen sharing (Settings › Devices); anyone who can see this Mac’s screen remotely can read its code.")
check("the line when it turns off", offLine, "Pairing window: hidden from screen sharing (Settings › Devices).")
check("the two lines differ", onLine == offLine, false)
check("neither line carries a digit (never a code)",
      (onLine + offLine).contains(where: { $0.isNumber }), false)

// The menu's "‹device› Wants to Pair" (#502, #515): its note while the window is hidden, none while shown.
check("the request's note while hidden", PairingWindowSharing.requestNote(switchOn: false), "Hidden from screen sharing.")
check("no note while shown", PairingWindowSharing.requestNote(switchOn: true), nil)

// The notice in the pairing window's place (#502, #515): there while that window is up and left out of screen sharing alone.
check("the window up and hidden: the notice", PairingWindowSharing.noticeShows(windowUp: true, sharing: .hidden), true)
check("shown to screen sharing: none", PairingWindowSharing.noticeShows(windowUp: true, sharing: .shown), false)
check("no window up: none", PairingWindowSharing.noticeShows(windowUp: false, sharing: .hidden), false)
check("it carries no digit (never a code)", (PairingWindowSharing.noticeTitle + PairingWindowSharing.noticeLine).contains(where: \.isNumber), false)
check("it names the switch and where it is", PairingWindowSharing.noticeLine.contains("“Show the pairing window to screen sharing” in Sill’s Settings › Devices"), true)
// The switch's own words, read from the pane, so the notice never sends anyone after a switch by another name.
let pane = (try? String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../Sources/SillMenuBar/DevicesPane.swift"),
                        encoding: .utf8)) ?? ""
check("the switch has that name", pane.contains("Toggle(\"Show the pairing window to screen sharing\""), true)
// Behind the pairing window it never shows on the Mac: its square corners inside the other's round ones, for any radius up to
// 48 points (macOS 27's largest windows have 26), at that window's sizes.
for size in [CGSize(width: 440, height: 600), CGSize(width: 440, height: 380), CGSize(width: 440, height: 720)] {
    let window = CGRect(origin: CGPoint(x: 300, y: 200), size: size), notice = PairingWindowSharing.noticeFrame(behind: window)
    for radius in stride(from: 0.0, through: 48, by: 4) {
        // The notice's corner against the arc's centre, `radius` in from both edges.
        let dx = max(0, window.minX + radius - notice.minX), dy = max(0, window.minY + radius - notice.minY)
        check("\(Int(size.height)) points tall, corners of \(Int(radius)): covered", dx * dx + dy * dy <= radius * radius && window.contains(notice), true)
    }
    check("and wide enough to read (\(Int(notice.width)) points)", notice.width >= 400, true)
}
// The Log's line as the window shows: where, and who can see it.
check("the line as it shows, hidden", PairingWindowSharing.shownLine(switchOn: false, screen: "DELL U2723QE"),
      "Pairing window: up on “DELL U2723QE”, and left out of screen sharing (Settings › Devices).")
check("the line as it shows, shown", PairingWindowSharing.shownLine(switchOn: true, screen: "DELL U2723QE"),
      "Pairing window: up on “DELL U2723QE”, and in screen sharing (Settings › Devices).")
check("a Mac with no screen", PairingWindowSharing.shownLine(switchOn: false, screen: nil), "Pairing window: up on no screen, and left out of screen sharing (Settings › Devices).")

print(failures == 0 ? "PASS: \(checks) checks" : "FAIL: \(failures) of \(checks) checks")
exit(failures == 0 ? 0 : 1)
