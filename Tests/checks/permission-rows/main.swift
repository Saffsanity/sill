// Checks RemovableVolumesPermission (Sources/SillMenuBar/RemovableVolumesPermission.swift; AGENT-RULES
// rule 16, Noah, 2026-11-29: every permission has its row in Settings › Permissions): what the row says
// in each of macOS's answers, its words, where its button goes, and the files section's warning while
// Removable Volumes is refused. Compiled alone with swiftc, build.sh:
//   swiftc -O Sources/SillMenuBar/RemovableVolumesPermission.swift Tests/checks/permission-rows/main.swift

import Foundation

typealias P = RemovableVolumesPermission
var checks = 0, failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL line \(line): \(what())") }
}
func same<T: Equatable>(_ got: T, _ want: T, _ what: String, line: Int = #line) {
    check(got == want, "\(what): got \(got), want \(want)", line: line)
}

// TCC's preflight: 0 allowed, 1 refused, 2 (or anything else) not yet asked; no preflight, no answer.
same(P.access(preflight: 0), .allowed, "preflight 0")
same(P.access(preflight: 1), .denied, "preflight 1")
same(P.access(preflight: 2), .notAsked, "preflight 2")
same(P.access(preflight: 3), .notAsked, "preflight 3")
same(P.access(preflight: -1), .notAsked, "preflight -1")
same(P.access(preflight: nil), .unknown, "no preflight")

// The row's right side in each state: the others' "Allowed"; refused, the orange triangle and the
// button to Files & Folders; not yet asked, plain words and no button (Sill is not listed there until
// macOS has asked); no answer, the button without the triangle.
same(P.status(.allowed), .allowed, "allowed")
same(P.status(.denied), .button("Open System Settings…", warning: true), "refused")
same(P.status(.notAsked), .words("Not asked yet"), "not asked")
same(P.status(.unknown), .button("Open System Settings…", warning: false), "no answer")
for access in [P.Access.allowed, .denied, .notAsked, .unknown] {
    if case .button(let title, _) = P.status(access) { same(title, P.openSettings, "\(access)'s button") }
}

// Its words, in the form of Screen Recording's and Accessibility's: the name macOS gives it, one line
// of what it is for, sentence case, typographic quotes and the ellipsis character.
same(P.title, "Removable Volumes", "title (Files & Folders' own name)")
same(P.explanation, "Lets Sill show the apps on your external drives on your iPhone or iPad, and save files from devices to a folder on one. macOS asks the first time Sill needs it.", "explanation")
check(P.explanation.hasPrefix("Lets Sill "), "the explanation starts as the other rows' do")
same(P.allowed, "Allowed", "allowed word (PermissionRow's)")
same(P.openSettings, "Open System Settings…", "button (PermissionRow's once asked)")
same(P.notAsked, "Not asked yet", "not asked")
for (name, text) in [("title", P.title), ("explanation", P.explanation), ("button", P.openSettings), ("not asked", P.notAsked),
                     ("files", P.filesRefused)] {
    check(!text.contains("'") && !text.contains("\"") && !text.contains("..."), "\(name): typographic quotes and …")
}
// Privacy & Security › Files & Folders, where Removable Volumes is.
same(P.anchor, "Privacy_FilesAndFolders", "the button's place in System Settings")

// A files folder on another disk: a path under /Volumes/, by the path alone.
check(P.onAnotherDisk("/Volumes/Stick/From iPad"), "a folder on a drive")
check(P.onAnotherDisk("/Volumes/Stick"), "a drive's top")
check(!P.onAnotherDisk("/Volumes/"), "/Volumes/ itself")
check(!P.onAnotherDisk("/Volumes"), "/Volumes itself")
check(!P.onAnotherDisk("/Users/noah/Downloads/Sill"), "a folder in the home folder")
check(!P.onAnotherDisk("/VolumesX/Stick"), "a folder whose name starts as /Volumes does")
check(!P.onAnotherDisk("/Users/noah/Volumes/Stick"), "a Volumes folder inside the home folder")
check(!P.onAnotherDisk(nil), "Downloads › Sill (nil)")

// The files section's warning: only while refused, and only for a folder on another disk.
let drive = "/Volumes/Stick/From iPad", home = "/Users/noah/Desktop/From iPad"
same(P.filesWarning(folderPath: drive, access: .denied),
     "If this folder is on an external drive, Sill can’t save files there. Allow Removable Volumes in Settings › Permissions.",
     "refused, a folder on a drive")
for access in [P.Access.allowed, .notAsked, .unknown] {
    same(P.filesWarning(folderPath: drive, access: access), nil, "\(access), a folder on a drive")
}
for access in [P.Access.allowed, .denied, .notAsked, .unknown] {
    same(P.filesWarning(folderPath: home, access: access), nil, "\(access), a folder in the home folder")
    same(P.filesWarning(folderPath: nil, access: access), nil, "\(access), Downloads › Sill")
}
check(P.filesRefused.contains(P.title) && P.filesRefused.contains("Settings › Permissions"),
      "the warning names the row and where it is")

// Game Controllers (ControllerPermission, docs/game-controller-plan.md): Apple's approval, not a person's switch.
typealias C = ControllerPermission
check(C.status(canMake: true) == .allowed, "a version that can make controllers: Allowed")
check(C.status(canMake: false) == .words("Not in this version"), "one that can't: plain words")
same(C.title, "Game Controllers", "the row's title")
check(C.explanation.hasPrefix("Lets games on this Mac see a controller connected to your iPhone or iPad.")
      && C.explanation.contains("Apple’s approval") && !C.explanation.contains("'"), "the row's line, with typographic quotes")
same(C.openSettings, "Open System Settings…", "the button, with the ellipsis character")
same(C.settingsURL, "x-apple.systempreferences:com.apple.Game-Controller-Settings.extension", "the button's place: Game Controllers")
same(C.toggle, "Use iPhone and iPad controllers (beta)", "the switch")
check(C.footnote.hasPrefix("Beta.") && C.footnote.contains("paired") && C.footnote.contains("Never while this Mac is locked."), "the footnote")
same(C.line(on: false, canMake: false, players: ["1: iPad (Pad)"]), nil, "off: no line")
same(C.line(on: true, canMake: true, players: []), nil, "on, nobody playing: no line")
same(C.line(on: true, canMake: false, players: []),
     "This version of Sill can’t make game controllers: it needs Apple’s approval (Settings › Permissions).", "on, a version that can't")
same(C.line(on: true, canMake: true, players: ["1: iPad (Xbox Wireless Controller)"]), "Player 1: iPad (Xbox Wireless Controller).", "one player")
same(C.line(on: true, canMake: true, players: ["1: iPad (A)", "2: iPhone (B)"]), "Players 1: iPad (A); 2: iPhone (B).", "two players")
check(C.lineWarns(on: true, canMake: false) && !C.lineWarns(on: true, canMake: true) && !C.lineWarns(on: false, canMake: false),
      "only the missing approval warns")

// Native Touch (NativeTouchPermission): the first of the three that is missing, in this order.
typealias N = NativeTouchPermission
check(N.status(canMake: true, macOSTakesIt: true, accessibility: true) == .allowed, "native touch: all three there: Allowed")
check(N.status(canMake: false, macOSTakesIt: false, accessibility: false) == .words("Not in this version"), "native touch: a version that can't comes first")
check(N.status(canMake: true, macOSTakesIt: false, accessibility: false) == .words("Needs a newer macOS"), "native touch: then macOS")
check(N.status(canMake: true, macOSTakesIt: true, accessibility: false) == .words("Needs Accessibility"), "native touch: then Accessibility")
same(N.title, "Native Touch", "native touch: the row's title")
check(N.explanation.contains("as touches, not as a mouse") && N.explanation.contains("Apple’s approval") && !N.explanation.contains("'")
      && !N.explanation.contains("27"), "native touch: the row's line, with typographic quotes and no version number")
same(N.openSettings, C.openSettings, "native touch: the button's words are Game Controllers'")

print(failures == 0 ? "ok   permission-rows: \(checks) checks" : "FAIL permission-rows: \(failures) of \(checks) checks failed")
exit(failures == 0 ? 0 : 1)
