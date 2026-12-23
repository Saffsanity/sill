import CoreGraphics
import Foundation

// SystemDots (iOSClient/SystemDots.swift): iOS's own dot for a live microphone or camera kept in sight (Noah, 2026-12-23: "The
// dots should show sideways"), over every pose, with the controls and in Full Screen; the bar sideways parted around the Duo's
// camera (BarParting; Noah, the same day); and turning off as smooth as turning on.
var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias S = SystemDots
let bools = [false, true]
let poses: [(DuoPosture.Pose, DuoPosture.Hinge)] = [
    (.unknown, .unknown), (.book, .partiallyOpen), (.laptop, .partiallyOpen), (.flatLandscape, .fullyOpen), (.flatPortrait, .fullyOpen),
    (.closedUpright, .closed), (.closedSide, .closed),
]

// MARK: What Sill asks for

for (pose, hinge) in poses { for full in bools {
    let duo = hinge != .unknown, hides = DuoPosture.hidesStatusBar(pose)
    let live = S.statusBar(live: true, duo: duo, poseHides: hides, fullScreen: full)
    let still = S.statusBar(live: false, duo: duo, poseHides: hides, fullScreen: full)
    let what = "\(pose), Full Screen \(full)"
    check(live != .hidden, "never hidden while the microphone or the camera runs: \(what)")
    check(live == (duo ? .shown : .system), "asked for outright on the Duo, iOS's own choice elsewhere: \(what): \(live)")
    check(still == (hides || full ? .hidden : .system), "neither runs: as before: \(what): \(still)")
}}

// MARK: Over the picture

for (pose, hinge) in poses {
    let inner = DuoPosture(hinge: hinge).onInnerDisplay
    check(S.overPicture(innerDisplay: inner) == inner, "over the picture on the inner display alone: \(pose)")
}
// The window's safe area with the bar shown, as the probe measured it on both displays (DuoPosture.displayInsets).
let displays: [(size: CGSize, inner: Bool)] = [(CGSize(width: 951, height: 669), true), (CGSize(width: 669, height: 951), true),
                                               (CGSize(width: 466, height: 678), false), (CGSize(width: 678, height: 466), false)]
for (size, inner) in displays {
    let shown = DuoPosture.displayInsets(size)!
    let strip = S.strip(held: true, innerDisplay: inner, top: shown.top, leading: shown.leading, trailing: shown.trailing)
    if inner {
        check(strip == S.Strip(top: shown.top, leading: shown.leading, trailing: shown.trailing) && strip != .none, "\(size): the bar's strip: \(strip)")
        check(strip.sides == (size.width > size.height ? 84 : 0) && strip.top == (size.width > size.height ? 0 : 82), "\(size): 84 pt at the side, 82 at the top")
        // Hidden or over the picture, the screen keeps the same room: nothing on it moves as the microphone starts.
        let hidden = DuoPosture.displayInsets(size, statusBarHidden: true)!
        check(hidden.top == 0 && hidden.leading == 0 && hidden.trailing == 0, "\(size): with the bar hidden the whole screen")
    } else {
        check(strip == .none, "\(size): the cover's strip is the camera's, kept as before")
    }
    check(S.strip(held: false, innerDisplay: inner, top: shown.top, leading: shown.leading, trailing: shown.trailing) == .none, "\(size): none while neither runs")
}
check(S.strip(held: true, innerDisplay: true, top: 0, leading: 84, trailing: 0).sides == 84, "the other way round, at the leading side")
check(S.strip(held: true, innerDisplay: true, top: -1, leading: -2, trailing: -3) == .none, "never less than nothing")

// MARK: The camera iOS reports

let real = CGRect(x: 658.6, y: 22.4, width: 62, height: 39.5), sideways = CGSize(width: 951, height: 669), upright = CGSize(width: 669, height: 951)
let box = CGRect(x: 867, y: 0, width: 84, height: 120)
func region(_ r: CGRect, _ used: Bool = false) -> InnerCamera { InnerCamera(frame: r, inUse: used) }
check(DuoPosture.standInCamera(sideways) == real && DuoPosture.standInCamera(upright) == CGRect(x: 22.4, y: 230.4, width: 39.5, height: 62)
      && DuoPosture.standInCamera(CGSize(width: 466, height: 678)) == nil, "the stand-in: what the real Duo reported")
check(InnerCamera.among([region(real)], size: sideways) == region(real), "not in use, with the status bar hidden: the one region")
check(InnerCamera.among([region(box, true), region(real, true)], size: sideways) == region(real, true), "in use, beside the status bar's box")
check(InnerCamera.among([region(CGRect(x: 535, y: 0, width: 134, height: 82), true), region(CGRect(x: 21, y: 215.7, width: 37, height: 58))], size: upright)?.frame.minX == 21, "upright, the simulator's")
check(InnerCamera.among([region(box, true)], size: sideways) == nil && InnerCamera.among([], size: sideways) == nil, "the status bar's box is no camera")
check(InnerCamera.among([region(CGRect(x: 100, y: 100, width: 90, height: 90)), region(real)], size: sideways) == region(real), "the smallest")
for edge in [CGRect(x: 0, y: 9, width: 9, height: 9), CGRect(x: 9, y: 0, width: 9, height: 9), CGRect(x: 942, y: 9, width: 9, height: 9), CGRect(x: 9, y: 660, width: 9, height: 9)] {
    check(InnerCamera.among([region(edge)], size: sideways) == nil, "at the screen's edge: \(edge)")
}

// MARK: The bar parted around it

/// The parted bar's buttons, laid out from the rule's numbers as the bar's row is (TopBar), from Apps to Settings; the thumbnails'
/// room between the first two.
func laid(_ p: BarParting, width: CGFloat, padding: CGFloat = 22, gap: CGFloat = 12, button: CGFloat = 66, before: Int, after: Int = 2) -> (frames: [CGRect], strip: CGFloat) {
    var x = width - p.trailing, frames: [CGRect] = []
    for i in 0..<after { x -= button; frames.insert(CGRect(x: x, y: 10, width: button, height: 66), at: 0); x -= i == after - 1 ? gap + p.pillGap : gap }
    for i in 1...before { x -= button; frames.insert(CGRect(x: x, y: 10, width: button, height: 66), at: 0); x -= gap + (p.pastFold == i ? p.foldGap : 0) }
    let apps = CGRect(x: padding, y: 10, width: button, height: 66)
    return ([apps] + frames, x - apps.maxX - gap)
}
func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 0.05 }
func part(_ camera: CGRect? = real, statusBar: Bool = true, box: CGFloat = 84, before: Int, fold: CGRect? = nil, width: CGFloat = 951) -> BarParting? {
    BarParting.place(width: width, height: 86, camera: camera, statusBar: statusBar, box: box, padding: 22, gap: 12, buttonWidth: 66, thumbWidth: 104, before: before, fold: fold)
}
let crease = CGRect(x: 455.5, y: 0, width: 40, height: 669)
check(BarParting.clear == 8 && BarParting.leastClear == 4 && BarParting.boxBlank == 6, "8 pt on each side of the pill")
// The Duo open flat on its side, the Desktop streaming (Menus, Aa, Keyboard, Spotlight), as on Noah's screenshot.
if let p = part(before: 4) {
    let (f, strip) = laid(p, width: 951, before: 4)
    check(near(f[4].maxX, 650.6) && near(f[5].minX, 728.6), "Spotlight ends 8 before the pill, Desktop starts 8 after it: \(f[4].maxX), \(f[5].minX)")
    check(near(f[6].minX, 806.6) && near(f[6].maxX, 872.6), "Settings 12 on, clear of the clock and its ring (876): \(f[6])")
    check(zip(f[1...4], f[2...4]).allSatisfy { near($1.minX - $0.maxX, 12) }, "everything before it 12 apart: \(f)")
    check(near(f[1].minX, 350.6) && near(strip, 238.6), "the thumbnails' room narrower, two of them whole: \(strip)")
    check(p.pastFold == nil && p.foldGap == 0, "flat, no fold in the way")
} else { check(false, "the bar parts on the inner display, flat") }
// The book pose: Keyboard and Spotlight between the fold and the pill, Aa and Menus before the fold.
if let p = part(before: 4, fold: crease) {
    let (f, strip) = laid(p, width: 951, before: 4)
    check(p.pastFold == 2 && near(f[3].minX, 506.6) && near(f[2].maxX, 443.5) && near(f[1].minX, 299.5), "nothing on the fold: \(f)")
    check(near(strip, 187.5) && near(f[4].maxX, 650.6) && near(f[5].minX, 728.6), "a whole thumbnail, the pill's gaps as flat: \(strip)")
} else { check(false, "the bar parts in the book pose") }
// Before iOS has said how wide its strip is, the same place: one move, not two.
check(part(box: 0, before: 4) == part(before: 4), "the same before the status bar is there")
// Without a status bar: Desktop and Settings where they are at rest.
if let p = part(statusBar: false, box: 0, before: 4) {
    let f = laid(p, width: 951, before: 4).frames
    check(p.trailing == 22 && near(f[5].minX, 785) && near(f[4].maxX, 650.6), "no status bar: the two after it stay: \(f)")
} else { check(false, "the bar parts without a status bar") }
check(part(nil, before: 4) == nil, "no parting where the camera is not known")
check(part(CGRect(x: 230.4, y: 607, width: 62, height: 39.5), before: 4) == nil, "nor with the display the other way round, the camera under the picture")
check(part(CGRect(x: 230.4, y: 22.4, width: 62, height: 39.5), before: 4) == nil, "nor where no whole thumbnail would be left")
check(part(CGRect(x: 677.3, y: 21, width: 58, height: 37), before: 4) == nil, "nor where Settings would reach the clock (the simulator's camera)")
check(part(CGRect(x: 480, y: 22, width: 62, height: 39), before: 4, fold: crease) == nil, "nor with the fold where Spotlight would be")
check(part(before: 0) == nil && part(before: 4, width: 700) == nil, "nor with nothing before it, nor past the screen")
if let p = part(CGRect(x: 655.6, y: 20, width: 68, height: 44), before: 4) {
    let f = laid(p, width: 951, before: 4).frames
    check(near(655.6 - f[4].maxX, 5.4) && near(f[5].minX - 723.6, 5.4) && f[6].maxX <= 873.01, "a wider pill: closer, the same on both sides: \(f)")
} else { check(false, "a pill 6 pt wider still parts the bar") }
// Every place and size a camera could have, every number of buttons, folded and flat, with a status bar and without.
var parted = 0, wrong = 0
for x in stride(from: CGFloat(300), through: 800, by: 1.7) { for w in [CGFloat(37), 58, 62, 70] { for before in 1...4 { for fold in [nil, crease] { for bar in bools {
    let c = CGRect(x: x, y: 22, width: w, height: 39.5)
    guard let p = part(c, statusBar: bar, box: bar ? 84 : 0, before: before, fold: fold) else { continue }
    parted += 1
    let (f, strip) = laid(p, width: 951, before: before), last = f[before], first = f[before + 1]
    let ordered = zip(f, f.dropFirst()).allSatisfy { $1.minX - $0.maxX > 11.99 }
    let clearOf = f.allSatisfy { r in !r.intersects(c) && (fold.map { !r.intersects($0) } ?? true) }
    let gap = c.minX - last.maxX
    let even = gap > 3.99 && gap < 8.01 && (bar ? near(first.minX - c.maxX, gap) : first.minX - c.maxX > gap - 0.01)
    if !(ordered && clearOf && even && strip >= 119.99 && f.last!.maxX <= (bar ? 873.01 : 929.01)) { wrong += 1; if wrong < 4 { check(false, "camera \(c), \(before) before, fold \(fold != nil), status bar \(bar): \(f), \(strip)") } }
} } } } }
check(parted > 2_000 && wrong == 0, "\(parted) parted bars, \(wrong) wrong")

// MARK: Turning on and off, each one change

/// What the screen is laid out by at one moment: the picture's own edges, the strip, whether the bar is parted.
struct Look: Equatable { var picture: CGRect; var strip: S.Strip; var way: Bool; var parting: BarParting? }
/// One moment: Sill's own word that a camera runs, iOS's that its region is in use, and iOS's status bar's strip.
struct Moment { var live, camera, bar: Bool }
func looks(_ moments: [Moment], _ size: CGSize) -> [Look] {
    var was = false
    return moments.map { m in
        let i = DuoPosture.displayInsets(size, statusBarHidden: !m.bar)!
        was = S.held(was: was, live: m.live, camera: m.camera, statusBar: max(i.top, i.leading, i.trailing) > 0)
        let strip = S.strip(held: was, innerDisplay: true, top: i.top, leading: i.leading, trailing: i.trailing)
        let over = S.overPicture(innerDisplay: true)
        let picture = CGRect(x: over ? 0 : i.leading, y: over ? 0 : i.top, width: size.width - (over ? 0 : i.leading + i.trailing), height: size.height - (over ? 0 : i.top))
        return Look(picture: picture, strip: strip, way: was,
                    parting: was ? part(DuoPosture.standInCamera(size), box: strip.trailing, before: 4, width: size.width) : nil)
    }
}
/// Every order the three can change in, one after another.
func orders(from a: Bool) -> [[Moment]] {
    [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]].map { order in
        var now = Moment(live: a, camera: a, bar: a), all = [now]
        for i in order { if i == 0 { now.live = !a } else if i == 1 { now.camera = !a } else { now.bar = !a }; all.append(now) }
        return all
    }
}
for size in [sideways, upright] {
    // Sill's own word comes first both ways: the switch is turned here, and iOS follows.
    for m in orders(from: true) where !m[1].live {
        let l = looks(m, size)
        check(Set(l.map { "\($0.picture)" }).count == 1, "off, \(size): the picture's frame never changes: \(l.map(\.picture))")
        check(zip(l, l.dropFirst()).filter { $0.way != $1.way }.count == 1 && l.last!.way == false, "off: way made until the last of iOS's has gone, then once: \(l.map(\.way))")
        check(zip(l, l.dropFirst()).filter { $0.parting != $1.parting }.count == (size == sideways ? 1 : 0), "off: the bar moves once: \(l.map(\.parting))")
        check((l.first!.parting != nil) == (size == sideways) && l.last!.parting == nil && l.last!.strip == .none, "off: from parted to rest")
    }
    for m in orders(from: false) where m[1].live {
        let l = looks(m, size)
        check(Set(l.map { "\($0.picture)" }).count == 1, "on, \(size): the picture's frame never changes")
        check(zip(l, l.dropFirst()).filter { $0.parting != $1.parting }.count == (size == sideways ? 1 : 0) && l[1].way, "on: the bar moves once, at once: \(l.map(\.parting))")
    }
}
// The connect screen's status bar, on its way out as the stream screen comes, makes no way for itself.
check(!S.held(was: false, live: false, camera: false, statusBar: true), "a status bar alone starts nothing")
check(looks([Moment(live: false, camera: false, bar: true), Moment(live: false, camera: false, bar: false)], upright).allSatisfy { !$0.way && $0.strip == .none && $0.picture.minY == 0 }, "nor moves the picture")
check(S.held(was: false, live: false, camera: true, statusBar: false), "another use of the camera iOS shows makes way too")

// MARK: The console's line

check(S.line(microphone: true, camera: false, asked: .shown, homeIndicatorFades: true, pose: "flat-landscape", fullScreen: true)
      == "dots: the microphone runs; asked iOS for the status bar shown, the home indicator fading (flat-landscape, Full Screen)", "the microphone, Full Screen")
check(S.line(microphone: false, camera: true, asked: .system, homeIndicatorFades: false, pose: "unknown", fullScreen: false)
      == "dots: the camera runs; asked iOS for nothing about the status bar, the home indicator as it is (unknown)", "the camera on another device")
check(S.line(microphone: true, camera: true, asked: .shown, homeIndicatorFades: false, pose: "book", fullScreen: false).hasPrefix("dots: the microphone and the camera run; "), "both")
check(S.line(microphone: false, camera: false, asked: .hidden, homeIndicatorFades: false, pose: "book", fullScreen: false)
      == "dots: neither the microphone nor the camera runs; asked iOS for the status bar hidden, the home indicator as it is (book)", "neither")

print("system-dots: \(checks) checks, \(failures) failures")
exit(failures == 0 ? 0 : 1)
