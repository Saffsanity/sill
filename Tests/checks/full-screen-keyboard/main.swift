import CoreGraphics
import Foundation

// FullScreenKeyboard (iOSClient/FullScreenKeyboard.swift, issue #528): the device's keyboard in Full Screen by a swipe in from
// the right edge. The swipe: its band, its corners, EdgeSwipe's rule on the distance from the right edge as RevealEdgePan feeds
// it (a scroll bar's drag, a tap, a press and a stroke further in stay the Mac's), and when it does its work. The layout: the
// row of keys over the keyboard's glass, the black under it, and the picture, on every screen Sill draws, against an
// independent model. Compiled by ../module.py with FullScreenPolicy, DuoPosture, PhonePortraitLayout and CameraCorner.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; if failures <= 60 { print("FAIL (line \(line)): \(what())") } }
}
func near(_ a: CGFloat, _ b: CGFloat, _ e: CGFloat = 0.01) -> Bool { abs(a - b) <= e }
func near(_ a: CGRect, _ b: CGRect, _ e: CGFloat = 0.01) -> Bool { near(a.minX, b.minX, e) && near(a.minY, b.minY, e) && near(a.width, b.width, e) && near(a.height, b.height, e) }
typealias K = FullScreenKeyboard

struct Rng {
    var s: UInt64
    mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}

// MARK: The switch

check(K.switchKey == "Sill.fullScreenKeyboard" && K.defaultOn, "Swipe to Show Keyboard: this device's own, on unless turned off")
check(K.hintsKey == "Sill.fullScreenKeyboardHints" && K.bothHintsSeconds == 4, "its card counted on its own, both cards 4 s")

// MARK: The band and the corners

check(K.band == 16 && K.band < EdgeSwipe.band, "16 pt at the right edge, narrower than the left's 24: the Mac's scroll bars are here")
check(K.reach(free: 0) == 16 && K.reach(free: 9) == 16 && K.reach(free: 59) == 59, "all of the housing's side where no picture is")
check(K.takes(y: 400, height: 874, rowTop: nil), "the middle of the edge")
check(!K.takes(y: 43, height: 874, rowTop: nil) && K.takes(y: 44, height: 874, rowTop: nil), "44 pt at the top are iOS's (Control Center)")
check(!K.takes(y: 831, height: 874, rowTop: nil) && K.takes(y: 830, height: 874, rowTop: nil), "and 44 at the bottom (the Home bar, Quick Note)")
check(K.takes(y: 497, height: 874, rowTop: 497) && !K.takes(y: 498, height: 874, rowTop: 497), "with the keyboard up, over the key row alone")

/// One finger's stroke on a window `width` wide as RevealEdgePan hands it to the rule: x counted from the right edge.
struct Stroke { var points: [(x: Double, y: Double, t: Double)]; var lifts = true }
func verdict(_ s: Stroke, width: Double, height: Double, free: Double = 0, rowTop: Double? = nil, alone: Bool = true) -> EdgeSwipe.Verdict {
    var rule = EdgeSwipe()
    let first = s.points[0]
    let band = K.takes(y: first.y, height: height, rowTop: rowTop) ? K.reach(free: free) : -1
    if rule.began(x: width - first.x, y: first.y, t: first.t, band: band, alone: alone).decided { return rule.verdict }
    for p in s.points.dropFirst() { if rule.moved(x: width - p.x, y: p.y, t: p.t).decided { return rule.verdict } }
    if s.lifts, let last = s.points.last { return rule.ended(x: width - last.x, y: last.y, t: last.t) }
    return rule.tick(t: (s.points.last?.t ?? 0) + 1)
}
/// A straight stroke from `x`, `y` by `dx`, `dy` in `n` samples of 8 ms.
func line(_ x: Double, _ y: Double, _ dx: Double, _ dy: Double, n: Int = 12, step: Double = 0.008) -> Stroke {
    Stroke(points: (0...n).map { (x + dx * Double($0) / Double(n), y + dy * Double($0) / Double(n), Double($0) * step) })
}
let w = 402.0, h = 874.0
for from in [0.0, 1, 5, 9, 16] {
    check(verdict(line(w - from, 440, -120, 6), width: w, height: h) == .swipe, "in from \(from) pt: the swipe")
}
check(verdict(line(w - 16.5, 440, -120, 0), width: w, height: h) == .notASwipe(.outsideBand), "from 16.5 pt in: the Mac's at once")
check(verdict(line(w - 40, 440, -120, 0), width: 874, height: 402, free: 59) == .notASwipe(.outsideBand), "a window as wide as it says, not as the stroke hopes")
check(verdict(line(874 - 50, 200, -120, 0), width: 874, height: 402, free: 59) == .swipe, "an iPhone on its side: from anywhere in the housing's side")
// The Mac's scroll bar at the right edge: a drag of it is up or down, a click a tap, a press still.
for dy in [-200.0, 200] { check(verdict(line(w - 4, 440, 0, dy), width: w, height: h) != .swipe, "a scroll bar dragged \(dy < 0 ? "up" : "down") is the Mac's") }
check(verdict(line(w - 4, 440, -9, 160), width: w, height: h) != .swipe, "and dragged a little askew")
check(verdict(Stroke(points: [(w - 3, 300, 0), (w - 3.5, 300.5, 0.09)]), width: w, height: h) == .notASwipe(.lifted), "a tap at the edge is a click")
check(verdict(Stroke(points: [(w - 3, 300, 0), (w - 3, 300, 0.31)], lifts: false), width: w, height: h) == .notASwipe(.tooLong), "a press there is a press")
check(verdict(line(w - 5, 440, -70, 71), width: w, height: h) == .notASwipe(.steep) && verdict(line(w - 5, 440, -71, 70), width: w, height: h) == .swipe, "no steeper than 45°")
check(verdict(line(w - 12, 440, 12, 0), width: w, height: h) != .swipe, "a stroke off the edge is not one")
check(verdict(line(w - 5, 440, -100, 0), width: w, height: h, alone: false) == .notASwipe(.secondTouch), "nor one of two fingers")
check(verdict(line(w - 5, 20, -100, 100), width: w, height: h) == .notASwipe(.outsideBand), "a stroke from the top corner is iOS's")
check(verdict(line(w - 5, 860, -90, -80), width: w, height: h) == .notASwipe(.outsideBand), "and one from the bottom corner")
check(verdict(line(w - 5, 520, -100, 0), width: w, height: h, rowTop: 497) == .notASwipe(.outsideBand), "on the key row a slide is the row's")
check(EdgeSwipe().numbers(edge: "right") == "no samples", "the console's numbers before any")
do {
    var rule = EdgeSwipe(); _ = rule.began(x: 3, y: 100, t: 0, band: 16); _ = rule.moved(x: 14, y: 104, t: 0.05)
    check(rule.numbers(edge: "right") == "landed 3.0 pt from the right edge (y 100), last seen 11.0 pt further in and 4.0 pt below it, 50 ms", "and after: \(rule.numbers(edge: "right"))")
}
// 20,000 random strokes against the rule in words: lands in the band, clear of the corners and the row, sets off left within 45°
// by 0.3 s.
var rng = Rng(s: 528), swipes = 0, notOnes = 0
for _ in 0..<20_000 {
    let width = 320 + rng.unit() * 800, height = 320 + rng.unit() * 800, free = rng.below(3) == 0 ? rng.unit() * 90 : 0
    let row: Double? = rng.below(3) == 0 ? height * (0.4 + rng.unit() * 0.4) : nil
    let from = rng.unit() * 70, y = rng.unit() * height, angle = rng.unit() * 2 * .pi, length = rng.unit() * 200, pace = 0.002 + rng.unit() * 0.02
    let s = line(width - from, y, cos(angle) * length, sin(angle) * length, n: 14, step: pace)
    let got = verdict(s, width: width, height: height, free: free, rowTop: row)
    var want = from <= max(16, free) && y >= 44 && y <= height - 44 && row.map { y <= $0 } != false
    if want {
        // The first sample 8 pt away on either axis decides, if it came by 0.3 s.
        let first = s.points.first { max(abs($0.x - s.points[0].x), abs($0.y - s.points[0].y)) >= 8 }
        if let p = first, p.t <= 0.3, s.points[0].x - p.x > 0, abs(p.y - s.points[0].y) <= s.points[0].x - p.x { want = true } else { want = false }
    }
    if (got == .swipe) != want { check(false, "from \(from), angle \(angle), length \(length), free \(free): \(got), want \(want)") }
    if want { swipes += 1 } else { notOnes += 1 }
}
check(swipes > 400 && notOnes > 10_000, "20,000 random strokes: \(swipes) the swipe, \(notOnes) not")

// MARK: When it does its work

check(K.pull == 40 && K.flickSpeed == 300 && K.flickTravel == 12, "40 pt in, or a flick of 300 pt/s after 12")
check(!K.fires(travel: 39.9, speed: 0, lifted: false) && K.fires(travel: 40, speed: 0, lifted: false), "at 40 pt, the finger still there")
check(K.fires(travel: 12, speed: 300, lifted: true) && !K.fires(travel: 11, speed: 900, lifted: true) && !K.fires(travel: 30, speed: 299, lifted: true), "a flick at its lift")
check(!K.fires(travel: 20, speed: 900, lifted: false), "a quick finger not before its lift or 40 pt")
check(!K.fires(travel: 30, speed: -500, lifted: true), "one that goes back out does nothing")

// MARK: Where everything goes: the mockups' own numbers

/// The Duo's cover in Full Screen: the camera's hole and the two rooms clear of it (CameraCorner.fullScreenRooms).
func cover(upright: Bool) -> CameraCorner.FullScreenRooms {
    upright ? .init(screen: CGRect(x: 0, y: 0, width: 466, height: 678), hole: CGRect(x: 391.7, y: 21.3, width: 53, height: 53),
                    under: CGRect(x: 0, y: 74.3, width: 466, height: 603.7), beside: CGRect(x: 0, y: 0, width: 391.7, height: 678), upright: true)
            : .init(screen: CGRect(x: 0, y: 0, width: 678, height: 466), hole: CGRect(x: 21.3, y: 21.3, width: 53, height: 53),
                    under: CGRect(x: 0, y: 74.3, width: 678, height: 391.7), beside: CGRect(x: 74.3, y: 0, width: 603.7, height: 466), upright: false)
}
let wide = CGSize(width: 1920, height: 1080)
do {
    let c = cover(upright: true), shown = CameraCorner.fullScreenPicture(c, video: wide)
    let l = K.Layout(K.Screen(size: c.screen.size, right: 84, hole: c.hole, glass: 413), rooms: [c.under, c.beside], video: wide, shown: shown)
    check(near(l.row, CGRect(x: 14, y: 359, width: 438, height: 44)), "the cover upright: the row over the keyboard, to the screen's edge under the camera: \(l.row)")
    check(!l.arrows && near(l.key, CGRect(x: 14 + 6 * (55.714 + 8), y: 359, width: 55.714, height: 44)), "seven caps, the Keyboard key last: \(l.key)")
    check(near(l.caps, CGRect(x: 14, y: 359, width: 438 - 55.714 - 8, height: 44)), "the six before it: \(l.caps)")
    check(l.picture.map { near($0, CGRect(x: 0, y: 80, width: 466, height: 262.125)) } == true, "the picture moved up whole, as in the mockup: \(l.picture as Any)")
}
do {
    let c = cover(upright: false), shown = CameraCorner.fullScreenPicture(c, video: wide)
    let l = K.Layout(K.Screen(size: c.screen.size, left: 84, hole: c.hole, glass: 273), rooms: [c.under, c.beside], video: wide, shown: shown)
    check(near(l.row, CGRect(x: 14, y: 225, width: 650, height: 44)) && l.arrows, "the cover on its side: ten caps and the Keyboard key: \(l.row)")
    check(near(l.key.width, (650 - 60) / 11), "each \(l.key.width) pt wide")
    check(near(l.ground, CGRect(x: 0, y: 219, width: 678, height: 247)), "the black from 6 pt over the row to the foot: \(l.ground)")
    check(l.picture == nil, "the picture stays where it is")
}
// The half folded Duo: iOS's English keyboard from 555, the row under the fold; Pinyin's and the emoji's from 506, over it.
do {
    let fold = CGRect(x: 0, y: 455.5, width: 669, height: 40), room = CGRect(x: 0, y: 0, width: 669, height: 951)
    let shown = CGRect(x: 0, y: 287.3, width: 669, height: 376.3)
    let english = K.Layout(K.Screen(size: room.size, glass: 555, fold: fold), rooms: [room], video: wide, shown: shown)
    check(near(english.row, CGRect(x: 14, y: 501, width: 641, height: 44)) && english.arrows, "under the fold: \(english.row)")
    check(english.picture.map { near($0.maxY, 485, 1.01) && near($0.width, 669) } == true, "the picture 16 pt over it: \(english.picture as Any)")
    let emoji = K.Layout(K.Screen(size: room.size, glass: 506, fold: fold), rooms: [room], video: wide, shown: shown)
    check(emoji.row.maxY <= 455.5 - 4 && emoji.row.maxY > 450, "no room under the fold: over it, never on the crease: \(emoji.row)")
    let flat = K.Layout(K.Screen(size: room.size, glass: 506), rooms: [room], video: wide, shown: shown)
    check(near(flat.row.maxY, 496), "open flat the same keyboard has the row right over it: \(flat.row)")
}

// MARK: Every screen, against the model

struct Device { var name: String; var size: CGSize; var top: CGFloat; var side: CGFloat; var bottom: CGFloat; var keyboards: [CGFloat] }
let devices = [
    Device(name: "an SE", size: CGSize(width: 375, height: 667), top: 20, side: 0, bottom: 0, keyboards: [216, 260]),
    Device(name: "an SE on its side", size: CGSize(width: 667, height: 375), top: 0, side: 0, bottom: 0, keyboards: [162, 206]),
    Device(name: "Display Zoom's 320", size: CGSize(width: 320, height: 693), top: 47, side: 0, bottom: 34, keyboards: [291, 335]),
    Device(name: "a 17 Pro", size: CGSize(width: 402, height: 874), top: 62, side: 0, bottom: 34, keyboards: [301, 345]),
    Device(name: "a 17 Pro on its side", size: CGSize(width: 874, height: 402), top: 0, side: 62, bottom: 21, keyboards: [209, 253]),
    Device(name: "a Pro Max", size: CGSize(width: 440, height: 956), top: 62, side: 0, bottom: 34, keyboards: [320, 364]),
    Device(name: "an iPad mini", size: CGSize(width: 744, height: 1133), top: 0, side: 0, bottom: 20, keyboards: [337, 69, 392]),
    Device(name: "an iPad mini on its side", size: CGSize(width: 1133, height: 744), top: 0, side: 0, bottom: 20, keyboards: [422, 69]),
    Device(name: "a 13-inch iPad", size: CGSize(width: 1032, height: 1376), top: 0, side: 0, bottom: 20, keyboards: [403, 69]),
    Device(name: "the Duo open flat", size: CGSize(width: 669, height: 951), top: 0, side: 0, bottom: 20, keyboards: [396, 445]),
    Device(name: "the Duo open flat on its side", size: CGSize(width: 951, height: 669), top: 0, side: 0, bottom: 20, keyboards: [352, 400]),
]
let videos = [CGSize(width: 1920, height: 1080), CGSize(width: 1512, height: 982), CGSize(width: 3440, height: 1440), CGSize(width: 1200, height: 1600),
              CGSize(width: 1206, height: 2436), CGSize(width: 1000, height: 1000), CGSize.zero, CGSize(width: 2000, height: 300)]
func fitted(_ v: CGSize, _ r: CGRect) -> CGRect {
    let v = v.width > 0 && v.height > 0 ? v : CGSize(width: 16, height: 10)
    let s = min(r.width / v.width, r.height / v.height)
    return CGRect(x: r.midX - v.width * s / 2, y: r.midY - v.height * s / 2, width: v.width * s, height: v.height * s)
}
/// What must hold of any layout.
func judge(_ l: K.Layout, _ s: K.Screen, rooms: [CGRect], video: CGSize, shown: CGRect, _ at: String) {
    let upright = s.size.height > s.size.width
    let foot = s.glass ?? s.size.height - s.bottom
    check(l.row.height == 44 && l.row.maxY <= foot - (upright ? 10 : 4) + 0.001, "\(at): the row's 44 pt over the keyboard: \(l.row), \(foot)")
    if s.fold == nil { check(l.row.maxY > foot - (upright ? 10 : 4) - 1, "\(at): and right over it: \(l.row), \(foot)") }
    if let fold = s.fold { check(l.row.maxY <= fold.minY || l.row.minY >= fold.maxY, "\(at): the row on the crease: \(l.row)") }
    check(l.row.minX >= 14 && l.row.maxX <= s.size.width - 14 + 0.001, "\(at): the row's margins: \(l.row)")
    if s.hole == nil { check(l.row.minX >= s.left && l.row.maxX <= s.size.width - s.right + 0.001, "\(at): the row under the housing: \(l.row)") }
    if let hole = s.hole { check(!l.row.intersects(hole), "\(at): the row at the camera: \(l.row)") }
    let n: CGFloat = l.arrows ? 11 : 7, gap: CGFloat = upright ? 8 : 6
    let one = (l.row.width - (n - 1) * gap) / n
    check(near(l.key.width, one) && near(l.key.maxX, l.row.maxX) && near(l.caps.minX, l.row.minX) && near(l.caps.maxX + gap, l.key.minX)
          && l.key.minY == l.row.minY && l.caps.height == 44 && l.key.height == 44, "\(at): \(n) equal caps: \(l.caps), \(l.key)")
    check(l.arrows == ((l.row.width - 10 * gap) / 11 >= 44), "\(at): the arrows where all eleven are 44 pt wide: \(l.arrows), \(l.row.width)")
    check(near(l.ground, CGRect(x: 0, y: l.row.minY - 6, width: s.size.width, height: s.size.height - l.row.minY + 6)), "\(at): the black: \(l.ground)")
    guard upright else { check(l.picture == nil, "\(at): on its side the picture moved"); return }
    let limit = l.row.minY - 16
    guard let p = l.picture else { check(shown.maxY <= limit + 0.51, "\(at): the picture left under the row: \(shown), \(limit)"); return }
    let shape = video.width > 0 && video.height > 0 ? video.width / video.height : 1.6
    check(shown.maxY > limit, "\(at): a picture clear of the row moved")
    check(near(p.width / p.height, shape, 0.001 * shape), "\(at): the picture's shape: \(p)")
    check(p.maxY <= limit + 0.01, "\(at): the picture over the row: \(p), \(limit)")
    check(p.width <= shown.width + 0.01, "\(at): never larger than it was: \(p), \(shown)")
    check(rooms.contains { p.minX >= $0.minX - 0.01 && p.maxX <= $0.maxX + 0.01 && p.minY >= $0.minY - 0.01 }, "\(at): inside a room of its own: \(p)")
    if let hole = s.hole { check(!p.insetBy(dx: 0.02, dy: 0.02).intersects(hole), "\(at): clear of the camera: \(p)") }
    // The largest there is: of its shape in each room over the row, never larger than it was.
    let most = rooms.map { r -> CGFloat in
        let over = CGRect(x: r.minX, y: r.minY, width: r.width, height: max(0, min(r.maxY, limit) - r.minY))
        return over.height > 0 ? min(fitted(video, over).width, shown.width) : 0
    }.max() ?? 0
    check(near(p.width, most, 0.05), "\(at): as large as fits: \(p.width), \(most)")
    // One made smaller stands under where it was, as far as its room goes.
    if rooms.count == 1 {
        let middle = min(max(shown.midX, rooms[0].minX + p.width / 2), rooms[0].maxX - p.width / 2)
        check(near(p.midX, middle, 0.51), "\(at): not under itself: \(p), \(shown)")
    }
    // Moved no further than it had to: across not at all while its size is kept, up to the row or the room's top.
    if near(p.width, shown.width), rooms.count == 1 {
        check(near(p.minX, shown.minX, 0.51), "\(at): moved across: \(p), \(shown)")
        check(p.maxY > limit - 1.01 || near(p.minY, rooms[0].minY), "\(at): moved up too far: \(p), \(limit)")
    }
}
var layouts = 0
for d in devices {
    for keyboard in d.keyboards {
        for video in videos {
            let room = CGRect(x: d.side, y: d.top, width: d.size.width - 2 * d.side, height: d.size.height - d.top)
            let s = K.Screen(size: d.size, left: d.side, right: d.side, glass: d.size.height - keyboard, bottom: d.bottom)
            let shown = fitted(video, room)
            judge(K.Layout(s, rooms: [room], video: video, shown: shown), s, rooms: [room], video: video, shown: shown, "\(d.name), keyboard \(keyboard), \(video)")
            layouts += 1
        }
    }
    // A keyboard afloat (an iPad's): the row at the foot, over the home indicator.
    let s = K.Screen(size: d.size, left: d.side, right: d.side, bottom: d.bottom)
    let l = K.Layout(s, rooms: [CGRect(origin: .zero, size: d.size)], video: wide, shown: fitted(wide, CGRect(origin: .zero, size: d.size)))
    check(near(l.row.maxY, d.size.height - d.bottom - (s.upright ? 10 : 4), 1), "\(d.name): no keyboard at the foot: the row there: \(l.row)")
}
for upright in [true, false] {
    let c = cover(upright: upright)
    for glass in stride(from: CGFloat(230), through: 440, by: 10) {
        for video in videos {
            let shown = CameraCorner.fullScreenPicture(c, video: video.width > 0 ? video : CGSize(width: 16, height: 10))
            let s = K.Screen(size: c.screen.size, left: upright ? 0 : 84, right: upright ? 84 : 0, hole: c.hole, glass: glass)
            judge(K.Layout(s, rooms: [c.under, c.beside], video: video, shown: shown), s, rooms: [c.under, c.beside], video: video, shown: shown, "the cover \(upright ? "upright" : "on its side"), glass \(glass), \(video)")
            layouts += 1
        }
    }
}
// On the cover the row beside the camera keeps to the safe area, under or over it to the screen's edge.
do {
    let c = cover(upright: false)
    let beside = K.Layout(K.Screen(size: c.screen.size, left: 84, hole: c.hole, glass: 100), rooms: [c.under], video: wide, shown: c.under)
    check(beside.row.minX == 84 && beside.row.maxX == 664, "a row beside the camera starts past it, and ends as ever: \(beside.row)")
    let turned = K.Layout(K.Screen(size: c.screen.size, right: 84, hole: CGRect(x: 603.7, y: 21.3, width: 53, height: 53), glass: 100), rooms: [c.under], video: wide, shown: c.under)
    check(turned.row.minX == 14 && turned.row.maxX == 594, "turned the other way round, the other side: \(turned.row)")
    // The camera under the keyboard: nothing of it is beside the row.
    let below = K.Layout(K.Screen(size: c.screen.size, right: 84, hole: CGRect(x: 603.7, y: 391.7, width: 53, height: 53), glass: 273), rooms: [c.under], video: wide, shown: c.under)
    check(below.row.minX == 14 && below.row.maxX == 664, "with the camera under the keyboard the row goes from side to side: \(below.row)")
}
// A picture smaller than its room (a small window) only moves: it never grows for the keyboard.
do {
    let room = CGRect(x: 0, y: 62, width: 402, height: 812), small = CGRect(x: 100, y: 500, width: 200, height: 112.5)
    let l = K.Layout(K.Screen(size: CGSize(width: 402, height: 874), glass: 573), rooms: [room], video: wide, shown: small)
    check(l.picture.map { near($0.width, 200) && near($0.minX, 100) && near($0.maxY, l.row.minY - 16, 1.01) } == true, "a small picture moved up as it is: \(l.picture as Any)")
}
// Random screens, keyboards, folds and shapes.
for _ in 0..<20_000 {
    let size = CGSize(width: 320 + rng.unit() * 1100, height: 320 + rng.unit() * 1100)
    let side = rng.below(3) == 0 ? CGFloat(rng.unit() * 70) : 0, top = CGFloat(rng.unit() * 62)
    let room = CGRect(x: side, y: top, width: size.width - 2 * side, height: size.height - top)
    let video = CGSize(width: 200 + rng.unit() * 4000, height: 200 + rng.unit() * 3000)
    var s = K.Screen(size: size, left: side, right: side, bottom: CGFloat(rng.unit() * 34))
    if rng.below(8) != 0 { s.glass = size.height * CGFloat(0.45 + rng.unit() * 0.5) }
    if rng.below(4) == 0, s.upright { s.fold = CGRect(x: 0, y: (size.height * 0.48).rounded(), width: size.width, height: 40) }
    let shown = fitted(video, room)
    let l = K.Layout(s, rooms: [room], video: video, shown: shown)
    guard l.row.minY - 16 > top + 1 else { continue }
    judge(l, s, rooms: [room], video: video, shown: shown, "a random screen \(size), \(video), \(s)")
    layouts += 1
}
check(layouts > 15_000, "\(layouts) layouts")
let tiny = K.Layout(K.Screen(size: CGSize(width: 40, height: 60), glass: 30), rooms: [CGRect(x: 0, y: 0, width: 40, height: 60)], video: wide, shown: CGRect(x: 0, y: 20, width: 40, height: 22))
check(tiny.picture == nil && tiny.key.width == 0, "a screen with no room for any of it: no picture placed, nothing of negative width: \(tiny)")

// MARK: The words

check(K.Copy.title == "Swipe to Show Keyboard", "the switch")
check(K.Copy.footnote == "In Full Screen, swipe in from the right edge to bring up the keyboard. The same swipe puts it away.", "the line that teaches it")
check(K.Copy.hintTitle == "Need the keyboard?" && K.Copy.hintLine == "Swipe in from the right edge.", "the card")
check(K.Copy.action(shown: false) == "Show the Keyboard" && K.Copy.action(shown: true) == "Hide the Keyboard", "VoiceOver's action")

print("full-screen-keyboard: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
