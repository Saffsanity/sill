// The menu bar icon that matches the app icon picked on an iPhone or iPad (issue #495): the names and their drawings held
// to the device's own list, which one shows, what each paired device said, the names on the wire, one connection's word,
// Settings' words, and each drawing in each state at 1x and 2x, judged by its pixels.
import AppKit

var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1 } else { fails += 1; print("FAIL \(name)") } }

// MARK: - The names

check("a drawing for each icon the device's Settings offer, by the same names in the same order",
      MenuBarIcon.allCases.map(\.rawValue) == AppIconChoice.allCases.map(\.rawValue))
check("each by the device's word for it", MenuBarIcon.allCases.map(\.title) == AppIconChoice.allCases.map(\.title))
check("no two alike", Set(MenuBarIcon.allCases.map(\.title)).count == MenuBarIcon.allCases.count
      && MenuBarIcon.allCases.allSatisfy { $0.id == $0.rawValue })
check("the standard is the original, as on the device", MenuBarIcon.standard == .original
      && MenuBarIcon.standard.rawValue == AppIconChoice.standard.rawValue)
for icon in MenuBarIcon.allCases { check("\(icon.rawValue) draws its own", MenuBarIcon(name: icon.rawValue) == icon) }
for unknown in ["neonSign", "", "Original", "retroblue", "AppIconRetroBlue", "retroBlue "] {
    check("a name with no drawing here (\(unknown.debugDescription)) draws the original", MenuBarIcon(name: unknown) == .original)
}

// MARK: - The names on the wire

for choice in AppIconChoice.allCases { check("\(choice.rawValue) travels as it is", AppIconName.clean(choice.rawValue) == choice.rawValue) }
check("a later icon's name travels too", AppIconName.clean("neonSign2") == "neonSign2")
check("40 letters are the most", AppIconName.clean(String(repeating: "a", count: 40)) != nil
      && AppIconName.clean(String(repeating: "a", count: 41)) == nil)
for bad in [nil, "", " ", "retro blue", "retroBlue\n", "../x", "a=b", "é", "original\u{202E}", "🐈", "a-b", "a.b", "a_b"] as [String?] {
    check("\(bad.debugDescription) is no name", AppIconName.clean(bad) == nil)
}

// MARK: - One connection's word (DeviceIconWatch)

do {
    var w = DeviceIconWatch()
    check("nothing said: nothing handed on", w.said(nil, now: 0) == nil && w.name == nil)
    check("the hello's name is handed on", w.said("retroBlue", now: 10) == "retroBlue" && w.name == "retroBlue")
    check("the same name every second is not", (1...5).allSatisfy { w.said("retroBlue", now: 10 + Double($0)) == nil })
    check("a change is, with the first report that carries it", w.said("houseplant", now: 16) == "houseplant")
    check("a change 0.3 s after waits", w.said("original", now: 16.3) == nil && w.name == "houseplant")
    check("for the next report", w.said("original", now: 17) == "original")
    check("a report without a name, or with none, changes nothing", w.said(nil, now: 20) == nil && w.said("a b", now: 21) == nil && w.name == "original")
    check("and the name after it is no change", w.said("original", now: 22) == nil)
    check("an unknown name is handed on as it came", w.said("neonSign", now: 30) == "neonSign")
    check("two reports a second apart are never too close", DeviceIconWatch.spacing < 1 && DeviceIconWatch.spacing >= 0.5)
    // A device that says another name in each of 1,000 reports a second: at most one or two a second go on.
    var busy = DeviceIconWatch(), handed = 0
    for i in 0..<10_000 where busy.said(i % 2 == 0 ? "original" : "windowsill", now: Double(i) / 1000) != nil { handed += 1 }
    check("a device that floods moves nothing faster (\(handed) in 10 s)", (10...12).contains(handed))
}

// MARK: - What each paired device said (DeviceIcons)

let home: Set<String> = ["AAAAAA", "BBBBBB", "CCCCCC"]
do {
    var d = DeviceIcons()
    check("none said: no latest, nothing to keep", d.latest == nil && d.saved == [])
    check("one says its icon: it is the latest", d.heard("retroBlue", from: "AAAAAA", paired: home)
          && d.latest == DeviceIcons.Entry(key: "AAAAAA", icon: "retroBlue"))
    check("another connects: it is the latest now", d.heard("windowsill", from: "BBBBBB", paired: home) && d.latest?.key == "BBBBBB")
    check("the latest says it again (a reconnect): nothing changes, nothing is written", !d.heard("windowsill", from: "BBBBBB", paired: home))
    check("the first one back: it is the latest, once in the list", d.heard("retroBlue", from: "AAAAAA", paired: home)
          && d.saved == ["BBBBBB windowsill", "AAAAAA retroBlue"])
    check("the other changes its icon meanwhile: its new one shows", d.heard("glassPhone", from: "BBBBBB", paired: home)
          && d.latest == DeviceIcons.Entry(key: "BBBBBB", icon: "glassPhone") && d.entries.count == 2)
    check("it is removed: the one before it decides again", d.forget("BBBBBB") && d.latest?.key == "AAAAAA")
    check("removing one that said nothing changes nothing", !d.forget("CCCCCC") && d.entries.count == 1)
    check("the last one removed: none", d.forget("AAAAAA") && d.latest == nil)
}
do {
    var d = DeviceIcons(saved: ["AAAAAA retroBlue", "ZZZZZZ original", "BBBBBB windowsill"])
    check("read back in order", d.latest?.key == "BBBBBB" && d.entries.count == 3)
    d.heard("houseplant", from: "CCCCCC", paired: home)
    check("a key no longer paired goes with the next word", d.saved == ["AAAAAA retroBlue", "BBBBBB windowsill", "CCCCCC houseplant"])
    check("as it was saved, so it is read", DeviceIcons(saved: d.saved) == d)
    check("a damaged list gives what is whole in it", DeviceIcons(saved: ["", "AAAAAA", "AAAAAA ", " original", "A B C", "BBBBBB original"]).saved == ["BBBBBB original"])
    check("a key twice: its last word", DeviceIcons(saved: ["AAAAAA original", "BBBBBB original", "AAAAAA retroBlue"]).saved
          == ["BBBBBB original", "AAAAAA retroBlue"])
    check("a name with no drawing here is kept as it came, for the update that brings one",
          DeviceIcons(saved: ["AAAAAA neonSign"]).latest?.icon == "neonSign")
    let many = (0..<50).map { "K\($0) original" }
    check("never more than 32, the last ones", DeviceIcons(saved: many).entries.count == 32 && DeviceIcons(saved: many).latest?.key == "K49")
    var full = DeviceIcons()
    let all = Set((0..<50).map { "K\($0)" })
    for i in 0..<50 { full.heard("original", from: "K\(i)", paired: all) }
    check("nor as they come", full.entries.count == 32 && full.entries.first?.key == "K18" && full.latest?.key == "K49")
}

// 20,000 random steps against the plain rule: the last word of a device still paired.
do {
    struct Random: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s ^ (s >> 29) } }
    var r = Random(s: 495), d = DeviceIcons(), paired: Set<String> = ["D0", "D1", "D2"]
    var said: [(key: String, icon: String)] = []                 // every word still standing, oldest first
    var wrong = 0, quiet = 0
    for _ in 0..<20_000 {
        let key = "D\(Int.random(in: 0..<5, using: &r))", icon = MenuBarIcon.allCases.randomElement(using: &r)!.rawValue
        if Int.random(in: 0..<10, using: &r) == 0 {
            paired.remove(key); d.forget(key); said.removeAll { $0.key == key }
        } else {
            paired.insert(key)
            let before = d
            let changed = d.heard(icon, from: key, paired: paired)
            if changed != (before != d) { wrong += 1 }
            if !changed { quiet += 1 }
            said.removeAll { $0.key == key || !paired.contains($0.key) }
            said.append((key, icon))
        }
        if d.latest?.key != said.last?.key || d.latest?.icon != said.last?.icon || d.saved != said.map({ "\($0.key) \($0.icon)" }) { wrong += 1 }
        if DeviceIcons(saved: d.saved) != d { wrong += 1 }
    }
    check("20,000 random words, removals and pairings: the last word of a device still paired, always (\(wrong) not)", wrong == 0 && quiet > 100)
}

// MARK: - Which drawing shows

let none = DeviceIcons(), sunny = DeviceIcons(saved: ["AAAAAA original", "BBBBBB retroSunshine"])
check("following, nothing said yet: the original, as before this", MenuBarIcon.shown(follows: true, chosen: nil, devices: none) == .original)
check("following: the last device's", MenuBarIcon.shown(follows: true, chosen: .windowsill, devices: sunny) == .retroSunshine)
check("following a name with no drawing here: the original",
      MenuBarIcon.shown(follows: true, chosen: .windowsill, devices: DeviceIcons(saved: ["AAAAAA neonSign"])) == .original)
check("not following: the one chosen, whatever a device says", MenuBarIcon.shown(follows: false, chosen: .windowsill, devices: sunny) == .windowsill)
check("not following, nothing chosen: the original", MenuBarIcon.shown(follows: false, chosen: nil, devices: sunny) == .original)

// MARK: - The words

typealias W = MenuBarIcon.Copy
check("whose: \"Sunshine, from iPhone\"; the title alone when nothing says whose",
      W.showing(.retroSunshine, from: "iPhone") == "Sunshine, from iPhone" && W.showing(.original, from: nil) == "Original")
let rule = "The menu bar shows the app icon you chose in Sill on your iPhone or iPad. With more than one, the one that connected last decides."
check("the footnote while it follows: what it shows, and which of several decides", W.footnote(follows: true, said: "retroSunshine") == rule)
check("before any device has said: when it changes", W.footnote(follows: true, said: nil) == rule + " It changes the next time one connects.")
check("for an icon with no drawing here: what shows, and why", W.footnote(follows: true, said: "neonSign")
      == rule + " This version of Sill has no drawing of the icon chosen there, so it shows Original. An update may bring it.")
check("while it does not follow: what the choice is for, whatever was said",
      ["retroSunshine", nil, "neonSign"].allSatisfy { W.footnote(follows: false, said: $0) == "The icon Sill shows in this Mac’s menu bar." })
check("the log: whose it is", W.line(.retroSunshine, follows: true, said: "retroSunshine", from: "iPhone") == "Menu bar icon: Sunshine, as on iPhone.")
check("the log at launch, before the paired devices are read",
      W.line(.retroSunshine, follows: true, said: "retroSunshine", from: nil) == "Menu bar icon: Sunshine, as on the device that connected last.")
check("the log with nothing said", W.line(.original, follows: true, said: nil, from: nil) == "Menu bar icon: Original, until a paired device says its own.")
check("the log for an icon with no drawing here", W.line(.original, follows: true, said: "neonSign", from: "iPad")
      == "Menu bar icon: Original: no drawing here of neonSign, the icon on iPad.")
check("the log for a choice here", W.line(.windowsill, follows: false, said: "retroSunshine", from: nil) == "Menu bar icon: Windowsill, chosen on this Mac.")
check("curly apostrophes, no straight one", [W.follows, W.now, W.choose, W.footnote(follows: false, said: nil), W.footnote(follows: true, said: nil),
      W.footnote(follows: true, said: "neonSign")].allSatisfy { !$0.contains("'") })

// MARK: - The drawings

typealias State = StatusGlyph.State
let g = StatusGlyph.size

/// `icon` in `state` on a display of `scale` pixels a point, over `under` (clear unless given): four bytes a pixel.
func drawn(_ icon: MenuBarIcon, _ state: State, scale: Int, over under: NSColor? = nil) -> (w: Int, h: Int, rgba: [UInt8]) {
    let w = Int(g.width) * scale, h = Int(g.height) * scale
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: w * 4, bitsPerPixel: 32)!
    rep.size = g
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    if let under { under.setFill(); NSRect(origin: .zero, size: g).fill() }
    StatusGlyph.image(state, icon: icon).draw(in: NSRect(origin: .zero, size: g))
    NSGraphicsContext.restoreGraphicsState()
    return (w, h, Array(UnsafeBufferPointer(start: rep.bitmapData!, count: w * h * 4)))
}
func ink(_ icon: MenuBarIcon, _ state: State, scale: Int) -> [Double] {
    let d = drawn(icon, state, scale: scale)
    return stride(from: 3, to: d.rgba.count, by: 4).map { Double(d.rgba[$0]) / 255 }
}
func share(_ a: [Double]) -> Double { a.reduce(0, +) / Double(a.count) }
func apart(_ a: [Double], _ b: [Double]) -> Double { zip(a, b).map { abs($0 - $1) }.reduce(0, +) / Double(a.count) }

let verbose = CommandLine.arguments.contains("-v")
for scale in [1, 2] {
    var inks: [MenuBarIcon: [State: [Double]]] = [:]
    let w = Int(g.width) * scale, h = Int(g.height) * scale
    for icon in MenuBarIcon.allCases {
        for state in State.allCases {
            let a = ink(icon, state, scale: scale)
            inks[icon, default: [:]][state] = a
            let s = share(a), name = "\(icon.rawValue) \(state) at \(scale)x"
            if verbose { print("\(name): ink \(String(format: "%.3f", s))") }
            check("\(name): neither a trace nor a blob (\(String(format: "%.2f", s)) of it inked)", (0.12...0.62).contains(s))
            // Solid somewhere: a drawing of greys alone would wash out in the bar.
            let solid = a.filter { $0 > 0.95 }.count
            if verbose { print("\(name): \(solid) pixels inked through") }
            check("\(name): inked through somewhere (\(solid) pixels)", solid >= 16 * scale)
            // Not cut off: only the badge reaches the image's last row and column.
            let edge = (0..<h).flatMap { y in (0..<w).filter { x in x == 0 || y == 0 || x == w - 1 || y == h - 1 }.map { x in (x, y) } }
            let worst = edge.filter { state != .attention || ($0.0 < w / 2 || $0.1 < h / 2) }.map { a[$0.1 * w + $0.0] }.max() ?? 0
            // An outline may reach into the last pixel, never through it: a part of a 1x pixel is less of a 2x one.
            check("\(name): whole, nothing cut at the image's edge (\(String(format: "%.2f", worst)))", worst <= (scale == 1 ? 0.75 : 0.6))
        }
        for (i, one) in State.allCases.enumerated() {
            for other in State.allCases.dropFirst(i + 1) {
                let d = apart(inks[icon]![one]!, inks[icon]![other]!)
                if verbose { print("\(icon.rawValue) \(one)/\(other) at \(scale)x: \(String(format: "%.4f", d))") }
                check("\(icon.rawValue) at \(scale)x: \(one) and \(other) differ (\(String(format: "%.4f", d)))", d >= 0.008)
            }
        }
    }
    for state in State.allCases {
        for (i, one) in MenuBarIcon.allCases.enumerated() {
            for other in MenuBarIcon.allCases.dropFirst(i + 1) {
                let d = apart(inks[one]![state]!, inks[other]![state]!)
                if verbose { print("\(one.rawValue)/\(other.rawValue) \(state) at \(scale)x: \(String(format: "%.4f", d))") }
                check("\(state) at \(scale)x: \(one.rawValue) and \(other.rawValue) are two drawings (\(String(format: "%.3f", d)))", d >= 0.08)
            }
        }
    }
}
// Each drawing's own marks: points of the image, at 2x, inked through or clear.
let marks: [(icon: MenuBarIcon, what: String, state: State, x: CGFloat, y: CGFloat, inked: Bool)] = [
    (.original, "the iPad's screen, empty", .idle, 10.5, 7.8, false), (.original, "its window", .streaming, 10.5, 7.8, true),
    (.community, "the phone in front of the Mac", .idle, 14.75, 15.9, true), (.community, "a gap round it", .idle, 8.3, 12.25, false),
    (.community2, "the keyboard under the Mac", .idle, 10.5, 13.7, true), (.community2, "the phone round both", .idle, 2.75, 9, true),
    (.windowsill, "the cat", .idle, 14.6, 12.5, true), (.windowsill, "its window lit", .streaming, 6, 9, true),
    (.windowsill, "the cat dark in it", .streaming, 14.6, 12.5, false), (.windowsill, "the sill", .streaming, 10.5, 15.9, true),
    (.ipadDesktop, "the Dock's first tile", .idle, 6.75, 12.75, true), (.ipadDesktop, "the menus", .idle, 6.5, 4.5, true),
    (.laptopFold, "a key", .idle, 10.55, 12.35, true), (.laptopFold, "the trackpad", .idle, 10.5, 14.55, true),
    (.glassPhone, "its island", .idle, 10.1, 3.8, true), (.glassPhone, "its window", .streaming, 10.5, 9, true),
    (.retroBlue, "its foot", .idle, 8.5, 15.8, true), (.retroBlue, "the player", .idle, 14.5, 12, true), (.retroBlue, "the player's screen", .idle, 16.8, 10.5, false),
    (.retroBlue, "no player under the badge", .attention, 14.5, 9, false),
    (.retroSunshine, "its button", .idle, 4.75, 11.5, true), (.retroSunshine, "the player", .idle, 14.5, 12, true),
    (.houseplant, "the pot", .idle, 16.1, 13, true), (.houseplant, "a leaf", .idle, 16.1, 4.4, true), (.houseplant, "its window lit", .streaming, 6, 9, true),
    (.houseplant, "its window dark", .idle, 6, 11, false),
    (.pointAndTouch, "the pointer", .idle, 12.3, 11.5, true), (.pointAndTouch, "a gap round it", .streaming, 10.7, 10, false),
    (.pointAndTouch, "no pointer under the badge", .attention, 12.3, 11, false), (.pointAndTouch, "its window lit", .streaming, 6, 9, true),
]
for m in marks {
    let a = ink(m.icon, m.state, scale: 2), at = a[Int(m.y * 2) * Int(g.width) * 2 + Int(m.x * 2)]
    check("\(m.icon.rawValue) \(m.state): \(m.what) (\(String(format: "%.2f", at)))", m.inked ? at > 0.8 : at < 0.1)
}
check("a mark for every icon", Set(marks.map(\.icon)) == Set(MenuBarIcon.allCases))
for icon in MenuBarIcon.allCases {
    let image = StatusGlyph.image(.idle, icon: icon)
    check("\(icon.rawValue): a template of 21 × 18 points, so the bar inks it", image.isTemplate && image.size == g && image.accessibilityDescription == "Sill")
    for state in State.allCases {
        let d = drawn(icon, state, scale: 2)
        check("\(icon.rawValue) \(state): black ink alone", stride(from: 0, to: d.rgba.count, by: 4).allSatisfy { d.rgba[$0] == 0 && d.rgba[$0 + 1] == 0 && d.rgba[$0 + 2] == 0 })
        // What is cut out of a drawing shows what is behind the image, never a hole in it.
        let over = drawn(icon, state, scale: 2, over: NSColor(deviceRed: 1, green: 0, blue: 0, alpha: 1))
        check("\(icon.rawValue) \(state) over red: no hole through it", stride(from: 3, to: over.rgba.count, by: 4).allSatisfy { over.rgba[$0] == 255 })
    }
    // The badge: the same dot at the lower right of each, its middle inked and a ring round it clear.
    let a = ink(icon, .attention, scale: 2), w = Int(g.width) * 2
    let d = g.height * 0.42, cx = (g.width - d / 2) * 2, cy = (g.height - d / 2) * 2
    func at(_ radius: CGFloat, _ degrees: CGFloat) -> Double {
        let x = Int(cx + cos(degrees * .pi / 180) * radius * 2), y = Int(cy + sin(degrees * .pi / 180) * radius * 2)
        return a[y * w + x]
    }
    check("\(icon.rawValue): the badge at the lower right", at(0, 0) == 1 && stride(from: 0, to: 360, by: 30).allSatisfy { at(d / 2 - 1, $0) > 0.95 })
    check("\(icon.rawValue): cut out of the drawing", stride(from: 180, through: 270, by: 15).allSatisfy { at(d / 2 + 0.75, $0) < 0.05 })
}

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
