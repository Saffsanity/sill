import CoreGraphics
import Foundation

// SystemDots (iOSClient/SystemDots.swift): what of Sill makes way for what iOS draws on the iPhone Duo while the microphone or a
// camera runs, and when nothing does; and the bar sideways parted around the inner display's pill (BarParting; Noah, 2026-12-23).
var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias S = SystemDots
typealias Pose = DuoPosture.Pose
let bools = [false, true]
let poses: [(Pose, DuoPosture.Hinge)] = [
    (.unknown, .unknown), (.book, .partiallyOpen), (.laptop, .partiallyOpen), (.flatLandscape, .fullyOpen), (.flatPortrait, .fullyOpen),
    (.closedUpright, .closed), (.closedSide, .closed),
]

// MARK: What makes way, case by case

/// What Sill does from what runs: as StreamScreen asks it.
func way(mic: Bool = false, camera: Bool = false, front: Bool = true, _ pose: Pose, bar: Bool = true) -> (bar: Bool, picture: Bool) {
    let hinge = poses.first { $0.0 == pose }!.1
    return (S.partsBar(pill: S.pill(cameraRuns: camera, front: front), pose: pose, barShows: bar),
            S.disc(dot: S.dot(microphoneRuns: mic, cameraRuns: camera), hinge: hinge))
}
check(way(camera: true, .flatLandscape).bar && way(camera: true, .book).bar, "the front camera, the inner display sideways, flat or half folded: the bar parts")
check(!way(camera: true, front: false, .flatLandscape).bar && !way(camera: true, front: false, .book).bar, "the back camera: the bar stays")
check(!way(mic: true, .flatLandscape).bar && !way(mic: true, .book).bar, "the microphone alone: the bar stays")
check(way(mic: true, camera: true, .flatLandscape).bar && !way(mic: true, camera: true, front: false, .flatLandscape).bar, "the microphone beside a camera changes nothing")
check(!way(camera: true, .flatPortrait).bar && !way(camera: true, .laptop).bar, "upright: the bar stays")
check(!way(camera: true, .closedSide).bar && !way(camera: true, .closedUpright).bar, "on the cover: the bar stays, its front camera's too")
check(!way(camera: true, .flatLandscape, bar: false).bar && !way(camera: true, .book, bar: false).bar, "in Full Screen there is no bar to part")
check(!way(camera: true, .unknown).bar, "another device: the bar stays")
check(!way(.flatLandscape).bar && !way(front: true, .book).bar, "nothing runs, Front only chosen: the bar stays")
for (pose, hinge) in poses { for mic in bools { for camera in bools { for front in bools { for bar in bools {
    let w = way(mic: mic, camera: camera, front: front, pose, bar: bar)
    check(w.picture == (hinge == .closed && (mic || camera)), "the picture makes way on the cover alone, for either, whichever camera: \(pose) \(mic) \(camera) \(front) \(bar)")
    check(w.bar == ([.flatLandscape, .book].contains(pose) && camera && front && bar), "the bar in one case alone: \(pose) \(mic) \(camera) \(front) \(bar)")
    check(!(w.bar && w.picture), "never both")
} } } } }
check(S.lingers >= 1 && S.lingers <= 3, "way made past the camera's own half second, and no longer than a moment")

// MARK: The camera iOS reports

let real = CGRect(x: 658.6, y: 22.4, width: 62, height: 39.5), sideways = CGSize(width: 951, height: 669), upright = CGSize(width: 669, height: 951)
let box = CGRect(x: 867, y: 0, width: 84, height: 120)
check(DuoPosture.standInCamera(sideways) == real && DuoPosture.standInCamera(upright) == CGRect(x: 22.4, y: 230.4, width: 39.5, height: 62)
      && DuoPosture.standInCamera(CGSize(width: 466, height: 678)) == nil, "the stand-in: what the real Duo reported")
check(S.innerCamera([real], size: sideways) == real && S.innerCamera([box, real], size: sideways) == real, "alone, and beside the status bar's box")
check(S.innerCamera([CGRect(x: 535, y: 0, width: 134, height: 82), CGRect(x: 21, y: 215.7, width: 37, height: 58)], size: upright)?.minX == 21, "upright, the simulator's")
check(S.innerCamera([box], size: sideways) == nil && S.innerCamera([], size: sideways) == nil, "the status bar's box is no camera")
check(S.innerCamera([CGRect(x: 100, y: 100, width: 90, height: 90), real], size: sideways) == real, "the smallest")
for edge in [CGRect(x: 0, y: 9, width: 9, height: 9), CGRect(x: 9, y: 0, width: 9, height: 9), CGRect(x: 942, y: 9, width: 9, height: 9), CGRect(x: 9, y: 660, width: 9, height: 9)] {
    check(S.innerCamera([edge], size: sideways) == nil, "at the screen's edge: \(edge)")
}

// MARK: The bar parted around it

/// The parted bar's buttons, laid out from the rule's numbers as the bar's row is (TopBar), from Apps to Settings; the thumbnails'
/// room between the first two.
func laid(_ p: BarParting, width: CGFloat, padding: CGFloat = 22, gap: CGFloat = 12, button: CGFloat = 66, before: Int, after: Int = 2) -> (frames: [CGRect], strip: CGFloat) {
    var x = width - padding - p.endGap, frames: [CGRect] = []
    for i in 0..<after { x -= button; frames.insert(CGRect(x: x, y: 10, width: button, height: 66), at: 0); x -= i == after - 1 ? gap + p.pillGap : gap }
    for i in 1...before { x -= button; frames.insert(CGRect(x: x, y: 10, width: button, height: 66), at: 0); x -= gap + (p.pastFold == i ? p.foldGap : 0) }
    let apps = CGRect(x: padding, y: 10, width: button, height: 66)
    return ([apps] + frames, x - apps.maxX - gap)
}
func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 0.05 }
func part(_ camera: CGRect? = real, before: Int, fold: CGRect? = nil, width: CGFloat = 951) -> BarParting? {
    BarParting.place(width: width, height: 86, camera: camera, padding: 22, gap: 12, buttonWidth: 66, thumbWidth: 104, before: before, fold: fold)
}
let crease = CGRect(x: 455.5, y: 0, width: 40, height: 669)
check(BarParting.leastClear == 4, "never nearer than 4 pt to the pill")
// The Duo open flat on its side, the Desktop streaming (Menus, Aa, Keyboard, Spotlight), as on Noah's screenshot.
if let p = part(before: 4) {
    let (f, strip) = laid(p, width: 951, before: 4)
    check(near(real.minX - f[4].maxX, 12) && near(f[5].minX - real.maxX, 12), "12 between the pill and the button on each side, the bar's own gap: \(f)")
    check(near(f[6].minX - f[5].maxX, 12), "Settings 12 after Desktop: \(f)")
    check(near(f[6].maxX, 876.6) && near(p.endGap, 52.4), "the room left after Settings: \(f[6].maxX), \(p.endGap)")
    check(zip(f[1...4], f[2...4]).allSatisfy { near($1.minX - $0.maxX, 12) }, "everything before it 12 apart: \(f)")
    check(near(f[1].minX, 346.6) && near(strip, 234.6), "the thumbnails' room narrower, two of them whole: \(strip)")
    check(p.pastFold == nil && p.foldGap == 0, "flat, no fold in the way")
} else { check(false, "the bar parts on the inner display, flat") }
// The book pose: Keyboard and Spotlight between the fold and the pill, Aa and Menus before the fold.
if let p = part(before: 4, fold: crease) {
    let (f, strip) = laid(p, width: 951, before: 4)
    check(p.pastFold == 2 && near(f[3].minX, 502.6) && near(f[2].maxX, 443.5) && near(f[1].minX, 299.5), "nothing on the fold: \(f)")
    check(near(strip, 187.5) && near(f[4].maxX, 646.6) && near(f[5].minX, 732.6), "a whole thumbnail, the pill's gap as flat: \(strip)")
} else { check(false, "the bar parts in the book pose") }
check(part(nil, before: 4) == nil, "no parting where the camera is not known")
check(part(CGRect(x: 230.4, y: 607, width: 62, height: 39.5), before: 4) == nil, "nor with the display the other way round, the camera under the picture")
check(part(CGRect(x: 658.6, y: 607, width: 62, height: 39.5), before: 4) == nil, "nor for any camera below the bar")
check(part(CGRect(x: 230.4, y: 22.4, width: 62, height: 39.5), before: 4) == nil, "nor where no whole thumbnail would be left")
check(part(CGRect(x: 677.3, y: 21, width: 58, height: 37), before: 4) != nil, "the simulator's camera too")
check(part(CGRect(x: 730, y: 22, width: 62, height: 39), before: 4) == nil, "nor where no room for two buttons is left after the pill")
check(part(CGRect(x: 480, y: 22, width: 62, height: 39), before: 4, fold: crease) == nil, "nor with the fold where Spotlight would be")
check(part(CGRect(x: 420, y: 22, width: 20, height: 39), before: 1, fold: crease) == nil, "nor with Desktop on the fold")
check(part(before: 0) == nil && part(before: 4, width: 700) == nil, "nor with nothing before it, nor past the screen")
if let p = part(CGRect(x: 717, y: 20, width: 62.6, height: 44), before: 4) {
    let f = laid(p, width: 951, before: 4).frames
    check(near(717 - f[4].maxX, 5.4) && near(f[5].minX - 779.6, 5.4), "a pill near Desktop's place at rest: closer, the same on both sides: \(f)")
    check(near(f[6].maxX, 929), "and Settings at the bar's end, not past it: \(f)")
} else { check(false, "a pill 5.4 pt from Desktop still parts the bar") }
// Every place and size a camera could have, every number of buttons, folded and flat.
var parted = 0, wrong = 0
for x in stride(from: CGFloat(300), through: 800, by: 1.7) { for w in [CGFloat(37), 58, 62, 70] { for before in 1...4 { for fold in [nil, crease] {
    let c = CGRect(x: x, y: 22, width: w, height: 39.5)
    guard let p = part(c, before: before, fold: fold) else { continue }
    parted += 1
    let (f, strip) = laid(p, width: 951, before: before), last = f[before], first = f[before + 1]
    let ordered = zip(f, f.dropFirst()).allSatisfy { $1.minX - $0.maxX > 11.99 }      // no two nearer than at rest
    let clearOf = f.allSatisfy { r in !r.intersects(c) && (fold.map { !r.intersects($0) } ?? true) }
    let gap = c.minX - last.maxX
    // The same on both sides, the bar's gap; less only where the two after it then end at the bar's end, as Settings does at rest.
    let even = near(first.minX - c.maxX, gap) && (near(gap, 12) ? p.endGap > -0.01 : gap > 3.99 && gap < 12 && near(p.endGap, 0))
    let after = near(f.last!.minX - first.maxX, 12) && f.last!.maxX < 929.01
    if !(ordered && clearOf && even && after && strip >= 119.99) { wrong += 1; if wrong < 4 { check(false, "camera \(c), \(before) before, fold \(fold != nil): \(f), \(strip)") } }
} } } }
check(parted > 1_000 && wrong == 0, "\(parted) parted bars, \(wrong) wrong")

// MARK: The console's line

check(S.line(dot: true, pill: true, pose: .flatLandscape, barShows: true) == "dots: iOS's dot, the front camera's (flat-landscape): the bar parts", "the bar's")
check(S.line(dot: true, pill: false, pose: .closedSide, barShows: false) == "dots: iOS's dot (closed-side, Full Screen): the picture keeps clear of the cover's disc", "the cover's")
check(S.line(dot: true, pill: true, pose: .flatPortrait, barShows: true).hasSuffix("(flat-portrait): nothing makes way")
      && S.line(dot: false, pill: false, pose: .closedUpright, barShows: true) == "dots: none (closed-upright): nothing makes way", "nothing's")

print("system-dots: \(checks) checks, \(failures) failures")
exit(failures == 0 ? 0 : 1)
