import CoreGraphics
import Foundation

// CreaseStrip (iOSClient/CreaseStrip.swift): the strip of controls in the iPhone Duo's crease over Laptop Keyboard, against the
// approved mockups' numbers (place D, then B, "A taller strip with bigger icons", 2026-12-27); what a finger anywhere in its room is for, and that none of that room is the
// picture's, the keyboard's or the trackpad's; its trial places; Aa's ruler; the words; and the wiring, as text. Compiled by
// ../module.py.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; if failures <= 60 { print("FAIL (line \(line)): \(what())") } }
}
func near(_ a: CGFloat, _ b: CGFloat, _ e: CGFloat = 0.01) -> Bool { abs(a - b) <= e }
typealias C = CreaseStrip
typealias K = LaptopKeyboard

// MARK: When

check(C.switchKey == "Sill.creaseStrip" && C.defaultOn, "Controls in the Crease: this device's own, on unless turned off")
for bits in 0..<256 {
    let s = K.Situation(switchOn: bits & 1 != 0, folded: bits & 2 != 0, controlsHidden: bits & 4 != 0, systemKeyboard: bits & 8 != 0,
                        hardwareKeyboard: bits & 16 != 0, controller: bits & 32 != 0, tour: bits & 64 != 0, away: bits & 128 != 0)
    check(C.shows(switchOn: true, keyboard: s) == s.shows && !C.shows(switchOn: false, keyboard: s), "\(s): with Laptop Keyboard, its switch on")
}

// MARK: Where: the half folded Duo, 669 by 951, the fold from 455.5 to 495.5, the picture's pane to 447

let size = CGSize(width: 669, height: 951), pane = CGRect(x: 8, y: 8, width: 653, height: 439), line: CGFloat = 475.5
func place(_ trial: C.Trial = C.Trial()) -> C.Place { C.Place(line: line, width: size.width, sides: 14, pictureFoot: pane.maxY, trial: trial) }
/// All that hears a finger, as it has been since the first strip: no picture, key or trackpad gave anything for the taller one.
let room = CGRect(x: 0, y: 447, width: 669, height: 64.5)
/// What is under it: the board, all its surface hears (LaptopKeyboardView's `above`, 5 under it), and the trackpad.
func board(_ p: C.Place) -> CGRect { CGRect(x: 0, y: p.keysTop - C.toKeys / 2, width: size.width, height: C.toKeys / 2 + K.height + 5) }
func pad(_ p: C.Place) -> CGRect { let y = p.keysTop + K.height + 10; return CGRect(x: 14, y: y, width: 641, height: size.height - 22 - y) }
do {
    let p = place()
    check(p.strip == CGRect(x: 14, y: 451, width: 641, height: 58), "the strip as drawn, 4 under the picture, its foot where it was: \(p.strip)")
    check(p.keysTop == 514 && p.touch == room && p.low == 0, "the keys 11 lower, 64.5 points for a finger: \(p)")
    check(abs(p.strip.midY - room.midY) < 1, "its icons in the middle of a finger's room: \(p.strip.midY)")
    check(pad(p).height == 181, "181 points of trackpad: \(pad(p))")
    let other = C.Place(line: 600, width: 500, sides: 20, pictureFoot: 580)
    check(other.strip == CGRect(x: 20, y: 584, width: 460, height: 49.5) && other.keysTop == 638.5 && other.touch == CGRect(x: 0, y: 580, width: 500, height: 56), "under any line, on any screen, shorter where the picture ends lower: \(other)")
    let far = C.Place(line: 600, width: 500, sides: 20, pictureFoot: 300)
    check(far.strip == CGRect(x: 20, y: 575.5, width: 460, height: 58) && far.touch.minY == 300, "and no taller where it ends far over it: \(far)")
}

// MARK: The trial

for (text, shift, height, low) in [(nil, 0, nil, 0), ("", 0, nil, 0), ("drawn", 0, nil, 0), ("down6", 6, nil, 0), ("up4", -4, nil, 0), ("down6,tall46", 6, 46, 0),
                                   (" Tall46 , up2 ", -2, 46, 0), ("down400", 12, nil, 0), ("up400", -8, nil, 0), ("tall4", 0, 40, 0), ("tall400", 0, 70, 0), ("low8", 0, nil, 8),
                                   ("low400,down4", 4, nil, 10), ("down-6,low-6", 0, nil, 0), ("downnan,tallinf,lownan", 0, nil, 0), ("6,36", 0, nil, 0)] as [(String?, CGFloat, CGFloat?, CGFloat)] {
    let t = C.Trial(text)
    check(t.shift == shift && t.height == height && t.low == low, "\(text ?? "nothing"): \(t)")
}
check(C.Trial.key == "Sill.creaseStripTrial", "the trial's key, which TRIAL.md names")

// MARK: What is on it

func layout(_ c: C.Contents, width: CGFloat = 641) -> C.Layout { C.Layout(width: width, c) }
let full = C.Contents(menus: true, textSize: true, recording: false, toggles: [.microphone, .camera, .flip])
do {
    let l = layout(full)
    check(l.icons.map(\.item) == [.apps, .menus, .textSize, .desktop, .toggle(.microphone), .toggle(.camera), .settings], "in order, Flip in Camera's hold: \(l.icons)")
    check(l.slot == 56 && l.icons.map(\.x) == [0, 281, 337, 393, 461, 517, 585], "56 points each: \(l.slot), \(l.icons.map(\.x))")
    check(l.windows == 68...269, "three windows and more than half of a fourth: \(l.windows)")
    check(l.lines == [62, 275, 455, 579], "a line between two groups: \(l.lines)")
    // With the Sound key, and Aa hidden where it can do nothing, as many icons.
    check(C.mark == 36 && C.icon == 32 && C.height >= C.mark + 2 && C.slots.upperBound - C.icon >= 20, "bigger icons, their lit ground on the strip")
    var recording = full; recording.recording = true
    check(layout(recording).icons.map(\.item) == [.apps, .menus, .textSize, .desktop, .stop, .toggle(.microphone), .toggle(.camera), .settings], "Stop while recording")
    check(layout(recording).slot == 50 && layout(recording).windows == 62...243, "and the icons nearer each other: \(layout(recording).slot), \(layout(recording).windows)")
    var plain = C.Contents(menus: false, textSize: false)
    check(layout(plain).icons.map(\.item) == [.apps, .desktop, .settings] && layout(plain).windows == 68...505, "no menus, no Aa, no mic or camera: the windows have their room")
    plain.toggles = [.camera, .flip]
    check(layout(plain).icons.map(\.item) == [.apps, .desktop, .toggle(.camera), .settings], "Camera alone")
    check(l.slides(3) == 0 && l.slides(4) == 4 * 56 - 201 + 26, "four slide, and the last clears the fade: \(l.slides(4))")
    check(layout(plain).slides(6) == 0, "six stand still where little else is on it")
}

// MARK: A finger anywhere in its room

for bits in 0..<32 {
    let c = C.Contents(menus: bits & 1 != 0, textSize: bits & 2 != 0, recording: bits & 4 != 0,
                       toggles: PhoneKeyRow.toggles(microphone: bits & 8 != 0, camera: bits & 16 != 0))
    let l = layout(c)
    check(l.icons.first?.item == .apps && l.icons.last?.item == .settings && l.x(.settings) == 641 - l.slot, "\(c): Apps and Settings at the ends")
    check(l.slot >= 44 && l.slot <= 56 && l.windows.upperBound - l.windows.lowerBound >= 3.5 * l.slot, "\(c): \(l.slot) points each, and room for three windows and half of one")
    for icon in l.icons { if let cell = l.cell(icon.item, side: 14) { check(cell.upperBound - cell.lowerBound >= l.slot, "\(icon.item): 44 points at least") } }
    for count in [0, 1, 3, 6, 14] {
        for slid in Set([0, l.slides(count) / 2, l.slides(count)]) {
            var nothing = 0
            for x in stride(from: CGFloat(-14), to: 655, by: 0.5) {
                let got = l.target(at: x, side: 14, windows: count, slid: slid)
                // Worked out here on its own: the icon whose slot this is, the ends as far as the screen's side.
                let icon = l.icons.first { x >= $0.x && x < $0.x + l.slot }?.item ?? (x < 0 ? .apps : x >= 641 ? .settings : nil)
                let index = Int(floor((x - l.slot - 12 + slid) / l.slot))
                let want: C.Layout.Target = icon.map { .item($0) } ?? (x >= l.slot + 12 && x < l.windows.upperBound && index < count ? .window(index) : .nothing)
                // On the very line between two icons, either.
                let onEdge = l.icons.contains { $0.x == x || $0.x + l.slot == x }
                check(got == want || onEdge, "\(c), \(count) windows slid \(slid), at \(x): \(got), want \(want)")
                if got == .nothing { nothing += 1 }
                for gap in l.lines where abs(x - gap) < 5.5 { check(got == .nothing, "between two groups, at \(x): nothing, not \(got)") }
            }
            check(nothing >= 2 * 11 * l.lines.count, "\(nothing) half points of nothing")
        }
    }
}

// MARK: A miss never reaches the Mac: the whole room is the strip's, at every trial's place

var trials = [C.Trial()]
for shift in stride(from: C.Trial.shifts.lowerBound, through: C.Trial.shifts.upperBound, by: 1) {
    for height in [nil] + Array(stride(from: C.Trial.heights.lowerBound, through: C.Trial.heights.upperBound, by: 5)) {
        for low in [0, C.Trial.lows.upperBound] { var t = C.Trial(); t.shift = shift; t.height = height; t.low = low; trials.append(t) }
    }
}
for t in trials {
    let p = place(t)
    check(near(p.strip.maxY, 509 + t.shift) && near(p.strip.height, min(t.height ?? 99, 58 + t.shift)) && p.keysTop == 514 + t.shift, "\(t): where it says, as tall as there is room, the keys under it: \(p)")
    check(p.low <= t.low && p.strip.midY + p.low + C.mark / 2 <= p.strip.maxY && (p.low == t.low || p.strip.height < 58), "\(t): the icons on it: \(p.low)")
    check(p.touch.minY == pane.maxY && !p.touch.intersects(pane), "\(t): the picture ends where it begins")
    check(near(p.touch.maxY, board(p).minY) && !p.touch.intersects(board(p)), "\(t): the keys' own room begins where it ends")
    check(!p.touch.intersects(pad(p)) && pad(p).height >= 150, "\(t): the trackpad is under it, \(pad(p).height) points of it")
    check(p.touch.minX == 0 && p.touch.width == size.width && p.touch.contains(p.strip), "\(t): from side to side, the strip in it")
    check(p.touch.height >= 44, "\(t): \(p.touch.height) points for a finger")
    check(p.strip.minY >= pane.maxY + 4, "\(t): never over the picture, nor against it")
}

// MARK: A window's hold

for (index, dx, want) in [(1, 0, 1), (1, 27, 1), (1, 29, 2), (1, -29, 0), (1, -400, 0), (4, 113, 6), (4, 900, 6)] as [(Int, CGFloat, Int)] {
    check(C.slid(from: index, by: dx, count: 7, slot: 56) == want, "held on \(index), slid \(dx): \(C.slid(from: index, by: dx, count: 7, slot: 56))")
}
check(C.slid(from: 1, by: 23, count: 7, slot: 44) == 2 && C.slid(from: 0, by: 0, count: 0, slot: 56) == 0, "no windows")
for x in stride(from: CGFloat(0), through: 669, by: 7) {
    let r = C.card(over: x, width: 669, pictureFoot: 447)
    check(r.minX >= 14 && r.maxX <= 655 && r.maxY == 442 && r.size == C.card && r.maxY < 455.5, "the card over \(x): \(r)")
    if x > 125, x < 540 { check(near(r.midX, x), "in the middle over its icon") }
}

// MARK: Aa's ruler

for bits in 0..<32 {
    let c = C.Contents(menus: bits & 1 != 0, textSize: true, recording: bits & 2 != 0, toggles: PhoneKeyRow.toggles(microphone: bits & 4 != 0, camera: bits & 8 != 0))
    let l = layout(c), offered = bits & 16 != 0, finger = l.x(.textSize)! + l.slot / 2
    let start = l.slot + 12 + 18, end = 641 - l.slot - 12 - 18
    for from in TextScale.detents(offered: offered) {
        let r = C.Ruler(l, side: 14, from: from, offered: offered), all = TextScale.detents(offered: offered), last = all[all.count - 1]
        check(r.detents == all && r.value(0, offered: offered) == from, "\(c): from \(from)")
        check(near(r.x(from), finger) || (r.x(from) < finger ? near(r.x(last), end) : near(r.x(all[0]), start)), "\(c), \(from): under the finger, or beside it only for want of room: \(r)")
        check(r.x(all[0]) >= start - 0.01 && r.x(last) <= end + 0.01, "\(c), \(from): between Apps and Settings: \(r.x(all[0])) to \(r.x(last))")
        check(r.step >= 60 - 0.01 && r.step <= 76, "\(c), \(from): \(r.step) points a step")
        check(r.right >= 24 && r.right <= r.step && r.left >= 60 - 0.01 && r.left <= r.step, "\(c), \(from): a finger goes \(r.right) right, \(r.left) left for one")
        check(r.value(0, offered: offered) == from, "a finger that stays changes nothing")
        for (n, to) in all.enumerated() {
            let steps = CGFloat(n - all.firstIndex(of: from)!), dx = steps * (steps < 0 ? r.left : r.right)
            check(finger + dx > -14 && finger + dx < 655, "\(c), \(from) to \(to): a finger stays on the screen: \(finger + dx)")
            check(r.value(dx, offered: offered) == to && r.value(dx + 0.4 * (steps < 0 ? r.left : r.right), offered: offered) == to, "\(from) to \(to)")
        }
        check(r.value(9_999, offered: offered) == last && r.value(-9_999, offered: offered) == all[0], "no farther than its ends")
    }
}
do {
    let r = C.Ruler(layout(full), side: 14, from: 1, offered: true)
    check(near(r.anchor, 365) && r.step == 76 && r.right == r.step, "at 1×, under the finger and as long as the room: \(r)")
}

// MARK: Apps opens without iOS's keyboard

for on in [false, true] { for up in [false, true] {
    check(!AppsKeyboard.opensReady(switchOn: on, up: up, attached: false, searches: true, ownKeyboard: true), "Apps from the crease, Keyboard When Apps Opens \(on): no keyboard of iOS's")
} }

// MARK: The words

check(C.Copy.title == "Controls in the Crease"
      && C.Copy.footnote == "Puts your apps, open windows, menus, mic, camera, and settings right in the crease, so you don’t have to put the keyboard away to get to them.", "the switch's words")
check(C.Copy.titleIPad == "Controls Above the Keys"
      && C.Copy.footnoteIPad == "Puts your apps, open windows, menus, mic, camera, and settings right above the keys, so you don’t have to put the keyboard away to get to them.", "and an iPad's, which has no crease")
let words: [(C.Item, String)] = [(.apps, "Apps"), (.menus, "Menus"), (.textSize, "Text size"), (.desktop, "Desktop"), (.stop, "Stop"), (.toggle(.microphone), "Mic"),
                                 (.toggle(.camera), "Camera"), (.settings, "Settings")]
for (item, word) in words { check(C.Copy.word(item) == word, "\(item): \(C.Copy.word(item))") }

// MARK: The wiring, as text (run from the repository's root)

func text(_ file: String) -> String { (try? String(contentsOfFile: "iOSClient/" + file, encoding: .utf8)) ?? "" }
let view = text("CreaseStripView.swift"), screen = text("PortraitStreamScreen.swift"), keys = text("LaptopKeyboardView.swift"), panel = text("HostSettingsPanel.swift")
/// Where each of `parts` begins, in that order, once each.
func inOrder(_ all: String, _ parts: [String]) -> Bool {
    var from = all.startIndex
    for part in parts {
        guard let found = all.range(of: part, range: from..<all.endIndex) else { return false }
        from = found.upperBound
    }
    return true
}
check(inOrder(view, ["ZStack(alignment: .topLeading) {", "CreaseSink()", "CreaseGround(", "windows(layout)", "ForEach(layout.icons"]), "the ground for misses under every icon")
check(view.contains("proxy.scrollTo(id, anchor: .center)"), "the window on the picture is never under the fade")
check(inOrder(view, ["final class Sink: UIView", "isMultipleTouchEnabled = true", "override func touchesBegan", "override func touchesMoved", "override func touchesEnded", "override func touchesCancelled"])
      && !view.contains("super.touches"), "which takes every touch and hands none on")
check(!view.contains("sendInput") && !view.contains("sendFromKeyRow"), "nothing on the strip sends the Mac a click or a key")
check(screen.contains("creaseStrip(crease)\n                        .placed(crease.touch, in: size)"), "the strip's room is Place's")
check(screen.contains("CreaseStrip.Place(line: band.midY, width: size.width, sides: metrics.padSide, pictureFoot: split.picture - DuoPosture.paneInset, trial: .now)"), "hung from the middle of the fold")
check(screen.contains("keysTop: crease.map { $0.keysTop - split.controls }") && screen.contains("laptop ? keysTop ?? creaseOver + LaptopKeyboard.top : metrics.padTop"), "the keys begin where it says")
check(screen.contains("above: crease ? CreaseStrip.toKeys / 2 : LaptopKeyboard.top") && keys.contains("reach = EdgeInsets(top: above,"), "and hear nothing over that")
check(screen.contains("openApps: { toggleDrawer() }") && screen.components(separatedBy: "drawerOpen.toggle()").count == 2 && !view.contains("toggleKeyboard"),
      "Apps goes the Apps button's way, which asks AppsKeyboard, and nothing here asks for iOS's keyboard")
check(view.contains("lit: settingsOpen, room,") && !view.contains("Full Screen\""), "Settings is a tap alone")
check(inOrder(panel, ["one(.laptopKeyboard)", "if laptopKeyboard {", "one(.creaseStrip)", "if laptopKeyboard {", "Footnote(text: folds ? CreaseStrip.Copy.footnote : CreaseStrip.Copy.footnoteIPad)"]) && panel.contains("Toggle(isOn: $creaseStrip)"), "the switch under Laptop Keyboard, while that is on")

check(view.contains("toggles: soundKey ? share.shown : share.shown.filter { $0 != .sound }") && inOrder(view, ["case .toggle(.sound):", "sound(room, share.sound ?? .off)", "SoundMenu(share: share)", "share.tap(.sound)"]),
      "Sound as in the key row: with Sound Key alone, its tap, and its menu at a hold")

print("crease-strip: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
