// PictureSmoothing (iOSClient): the This-device setting for how the picture is scaled, which layer is
// fed the frames (Picture in Picture included), where the renderer draws (pinch zoom included), and the
// shader's filter for each level. Compiled with iOSClient/PictureSmoothing.swift alone (run.sh).
import Foundation
import CoreGraphics

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: String) {
    checks += 1
    if ok { print("ok   \(what)") } else { failures += 1; print("FAIL \(what)") }
}
typealias S = PictureSmoothing

check(S.allCases.map(\.title) == ["Automatic", "None", "Low", "Medium", "High"], "the five levels, in order of smoothing")
check(S.stored(nil) == .automatic, "nothing stored: Automatic")
check(S.stored("") == .automatic && S.stored("ultra") == .automatic, "a value this build does not know: Automatic")
for s in S.allCases { check(S.stored(s.rawValue) == s, "\(s.title) is kept as it was stored") }

check(!S.automatic.usesOwnRenderer, "Automatic keeps the system's video layer")
check(S.allCases.filter(\.usesOwnRenderer) == [.none, .low, .medium, .high], "every other level draws with Sill's own renderer")

check(S.none.filter == .nearest, "None: the nearest pixel")
check(S.low.filter == .bilinear, "Low: bilinear")
check(S.medium.filter == .bicubic, "Medium: bicubic")
check(S.high.filter == .lanczos, "High: Lanczos")
check(S.automatic.filter == nil, "Automatic: no filter of Sill's")
check(Set(S.allCases.compactMap { $0.filter?.shaderMode }) == [0, 1, 2, 3], "each filter has its own shader mode")
check(S.Filter.nearest.shaderMode == 0 && S.Filter.lanczos.shaderMode == 3, "the shader's modes in order of cost")

check(S.footnote.contains("Automatic") && S.footnote.contains("battery"), "the footnote says what Automatic is and what the others cost")
check(S.title == "Picture Smoothing", "the row's title")

// The kernels the shader uses, against their definitions: Catmull-Rom (bicubic) and Lanczos-3.
let F = S.Filter.self
check(S.kernel(.bicubic, 0) == 1 && S.kernel(.bicubic, 1) == 0 && S.kernel(.bicubic, 2) == 0, "bicubic: 1 on its sample, 0 on the others")
check(abs(S.kernel(.bicubic, 0.5) - 0.5625) < 1e-9 && abs(S.kernel(.bicubic, 1.5) - -0.0625) < 1e-9, "bicubic between: 9/16, then -1/16")
check(S.kernel(.lanczos, 0) == 1 && abs(S.kernel(.lanczos, 1)) < 1e-12 && abs(S.kernel(.lanczos, 2)) < 1e-12 && S.kernel(.lanczos, 3) == 0,
      "Lanczos: 1 at 0, 0 at whole numbers and from 3 on")
check(S.kernel(.lanczos, 0.5) > 0.6 && S.kernel(.lanczos, 1.5) < 0 && S.kernel(.lanczos, -0.5) == S.kernel(.lanczos, 0.5), "Lanczos: a negative lobe, and even")
check(F.bicubic.support == 2 && F.lanczos.support == 3, "their reach in source pixels")

// The reference resampler: what one pass of the shader computes for a row.
let flat = [Double](repeating: 0.7, count: 40)
for f in [F.nearest, .bilinear, .bicubic, .lanczos] {
    for n in [13, 40, 97] {
        check(S.resample(flat, to: n, filter: f).allSatisfy { abs($0 - 0.7) < 1e-9 }, "\(f) keeps a flat row flat (40 → \(n))")
    }
}
let ramp = (0..<8).map { Double($0) }
check(S.resample(ramp, to: 8, filter: .nearest) == ramp && S.resample(ramp, to: 8, filter: .bilinear) == ramp, "the same size: nearest and bilinear copy")
check(S.resample(ramp, to: 16, filter: .nearest) == ramp.flatMap { [$0, $0] }, "nearest, twice the size: each pixel twice")
let up = S.resample(ramp, to: 16, filter: .bilinear)
check(abs(up[1] - 0.25) < 1e-9 && abs(up[2] - 0.75) < 1e-9 && up[0] == 0 && up[15] == 7, "bilinear, twice the size: quarter steps, the edges clamped")
let stripes = (0..<64).map { ($0 / 4) % 2 == 0 ? 0.0 : 1.0 }
let between = { (row: [Double]) in row.filter { $0 > 0.05 && $0 < 0.95 }.count }
check(between(S.resample(stripes, to: 68, filter: .nearest)) == 0, "nearest never makes a grey")
check(between(S.resample(stripes, to: 68, filter: .bilinear)) > 0, "bilinear does, at the edges")
let lan = S.resample(stripes, to: 68, filter: .lanczos)
check(lan.contains { $0 < -0.01 } || lan.contains { $0 > 1.01 }, "Lanczos rings past black and white (the shader clamps on output)")
// Shrinking widens the filter by the shrink, so a pattern finer than the output averages out
// instead of aliasing: 1-pixel stripes halved are grey, not a stripe of every other pixel.
let fine = (0..<64).map { Double($0 % 2) }
for f in [F.bilinear, .bicubic, .lanczos] {
    let half = S.resample(fine, to: 32, filter: f).dropFirst(3).dropLast(3)
    check(half.allSatisfy { abs($0 - 0.5) < 0.15 }, "\(f) halving 1-pixel stripes gives grey")
}
check(Set(S.resample(fine, to: 32, filter: .nearest)).count == 1, "nearest halving them keeps one of the two (it aliases, as None should)")

// When the hardware decoder must be made again (iOS invalidates a VTDecompressionSession in the
// background: kVTInvalidSessionErr -12903, kVTVideoDecoderMalfunctionErr -12911) and ask for a
// keyframe via KeyframeRecovery, as opposed to a bad delta (-12909) where the session is still live.
check(S.sessionBroken(-12903) && S.sessionBroken(-12911), "invalidated (-12903) and malfunction (-12911) recreate the decoder")
check(!S.sessionBroken(0) && !S.sessionBroken(-12909) && !S.sessionBroken(-12910), "ok and a bad frame (-12909) keep the decoder")
// A decoder gone (review-071-ios-input, 15; -ios-ui, 7): a new one at a keyframe alone.
check(S.feed(decoderGone: false, isKeyframe: false) == .decode && S.feed(decoderGone: false, isKeyframe: true) == .decode, "the decoder there: every frame to it")
check(S.feed(decoderGone: true, isKeyframe: false) == .wait, "gone: a frame that is no keyframe starts nothing")
check(S.feed(decoderGone: true, isKeyframe: true) == .restart, "gone: a keyframe starts a new one")
do {
    // Sill in the background for 30 s with Stay Connected in the Background on, a moving picture at 60 fps: iOS refuses
    // every decoder there. One keyframe comes meanwhile (another device asked), and one on the way back, which was asked for.
    func away(_ rule: (Bool, Bool) -> S.Feed) -> (made: Int, startedAtOthers: Int, back: Bool) {
        var gone = false, made = 0, others = 0, back = false
        for n in 0..<1_860 {
            let isKeyframe = n == 900 || n == 1_830, inFront = n >= 1_800
            switch rule(gone, isKeyframe) {
            case .decode: if !inFront { gone = true }
            case .wait: break
            case .restart:
                made += 1
                if !isKeyframe { others += 1 }
                gone = !inFront
                if inFront, isKeyframe { back = true }
            }
        }
        return (made, others, back)
    }
    let now = away { S.feed(decoderGone: $0, isKeyframe: $1) }
    check(now.made == 2 && now.startedAtOthers == 0 && now.back, "30 s away: a decoder a keyframe, none between, the picture back with the one asked for: \(now)")
    let before = away { gone, _ in gone ? .restart : .decode }
    check(before.made > 1_700 && before.startedAtOthers > 1_700, "the rule before made one for every frame, at frames it could not start at: \(before)")
}

// Which layer is fed the frames (route): Automatic, or no Metal, is today's path exactly, whatever Picture
// in Picture does; a level draws with Sill's renderer alone, with the system's layer too while Picture in
// Picture is offered (iOS takes that layer's picture as Sill leaves), and the system's alone while it shows.
typealias R = S.Route
for offered in [false, true] {
    for active in [false, true] {
        check(S.route(.automatic, metal: true, pipOffered: offered, pipActive: active) == .systemOnly,
              "Automatic: the system's layer alone (offered \(offered), showing \(active))")
        for level in [S.none, .low, .medium, .high] {
            check(S.route(level, metal: false, pipOffered: offered, pipActive: active) == .systemOnly,
                  "\(level.title) without Metal: the system's layer alone (offered \(offered), showing \(active))")
        }
    }
}
for level in [S.none, .low, .medium, .high] {
    check(S.route(level, metal: true, pipOffered: false, pipActive: false) == R(system: false, own: true),
          "\(level.title): Sill's renderer alone, the system's layer fed nothing")
    check(S.route(level, metal: true, pipOffered: true, pipActive: false) == R(system: true, own: true),
          "\(level.title), Picture in Picture offered: both, so iOS has a picture to take")
    check(S.route(level, metal: true, pipOffered: true, pipActive: true) == .systemOnly
          && S.route(level, metal: true, pipOffered: false, pipActive: true) == .systemOnly,
          "\(level.title), Picture in Picture showing: the system's layer alone")
}
check(S.allCases.allSatisfy { l in [false, true].allSatisfy { o in [false, true].allSatisfy { a in
    S.route(l, metal: true, pipOffered: o, pipActive: a, hdr: true) == .systemOnly } } }, "an HDR picture: the system's layer alone, whatever the level")
check(S.allCases.allSatisfy { l in [false, true].allSatisfy { o in [false, true].allSatisfy { a in
    let r = S.route(l, metal: true, pipOffered: o, pipActive: a); return r.system || r.own } } }, "never neither")

// A change of route keeps the picture on screen until the path that takes over has a frame (never black for the
// keyframe's wait): every pair of the three routes there are.
let own = R(system: false, own: true), both = R(system: true, own: true), sys = R.systemOnly
// Whose picture is on screen: the system layer's count of the frames it showed is Stats for Nerds' only then (review-071-ios-ui, 5).
check(sys.systemDraws && !own.systemDraws && !both.systemDraws, "the system layer's own count counts only while its picture is the one on screen")
typealias H = S.Handover
check(S.handover(from: sys, to: own) == H(keepSystem: true, keepOwn: false), "Automatic to a level: the system's picture stays until the renderer draws")
check(S.handover(from: own, to: sys) == H(keepSystem: false, keepOwn: true), "a level to Automatic: the renderer's picture stays until the system's layer shows one")
check(S.handover(from: sys, to: both) == H(keepSystem: false, keepOwn: false), "the system's layer still fed: nothing to keep")
check(S.handover(from: both, to: own) == H(keepSystem: false, keepOwn: false), "the renderer already drawing: nothing to keep")
check(S.handover(from: both, to: sys) == H(keepSystem: false, keepOwn: false), "Picture in Picture's start: the system's layer already has its picture")
check(S.handover(from: own, to: both) == H(keepSystem: false, keepOwn: false), "the renderer goes on: nothing to keep")
for r in [own, both, sys] { check(S.handover(from: r, to: r) == H(keepSystem: false, keepOwn: false), "no change: nothing kept (\(r))") }

// Where the renderer draws (plan).
func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 1e-9 }
let pane = CGSize(width: 400, height: 300)
let fitted = CGRect(x: 0, y: 25, width: 400, height: 250)       // a 16:10 picture letterboxed in a 4:3 pane
if let p = S.plan(bounds: pane, screenScale: 2, videoRect: fitted, zoomScale: 1, visible: CGRect(origin: .zero, size: pane)) {
    check(p.layerFrame == CGRect(origin: .zero, size: pane) && p.drawable == CGSize(width: 800, height: 600),
          "unzoomed: the layer is the whole view, the drawable its pixels")
    check(p.picture == CGRect(x: 0, y: 50, width: 800, height: 500) && (p.x0, p.x1, p.y0, p.y1) == (0, 800, 50, 550),
          "unzoomed: the picture where the system's layer draws it, black above and below")
    let a = p.across(sourceRows: 1000), d = p.down()
    check(a.viewport == CGRect(x: 0, y: 0, width: 800, height: 1000) && a.origin == .zero && a.size == CGSize(width: 800, height: 1000),
          "unzoomed: the first pass across the picture's width, every source row")
    check(d.viewport == CGRect(x: 0, y: 50, width: 800, height: 500) && d.origin == CGPoint(x: 0, y: 50) && near(d.size.height, 500),
          "unzoomed: the second pass down into the picture's rect")
} else { check(false, "unzoomed: a plan") }
// One for one: a picture as large as its pixels samples every source pixel at its centre, so nothing blurs.
if let p = S.plan(bounds: CGSize(width: 400, height: 250), screenScale: 2, videoRect: CGRect(x: 0, y: 0, width: 400, height: 250),
                  zoomScale: 1, visible: CGRect(x: 0, y: 0, width: 400, height: 250)) {
    let a = p.across(sourceRows: 500), d = p.down()
    let acrossWhole = (0..<800).allSatisfy { i in
        S.Plan.sourceCentre(i, origin: a.origin.x, size: a.size.width, sourcePixels: 800) == Double(i) }
    let downWhole = (50..<450).allSatisfy { i in
        S.Plan.sourceCentre(i, origin: d.origin.y, size: d.size.height, sourcePixels: 500) == Double(i) }
    check(acrossWhole && downWhole, "one for one: every output pixel samples its own source pixel's centre (no blur at 1:1)")
} else { check(false, "one for one: a plan") }
// The picture's edges on whole pixels, unzoomed: a rect a hair off them is not drawn a hair larger.
if let p = S.plan(bounds: pane, screenScale: 2, videoRect: CGRect(x: 10.3, y: 0.2, width: 379.4, height: 299.6), zoomScale: 1,
                  visible: CGRect(origin: .zero, size: pane)) {
    check(p.picture == CGRect(x: 21, y: 0, width: 758, height: 600), "unzoomed: the picture's edges rounded to whole pixels")
    check(p.x0 == 21 && p.across(sourceRows: 600).origin == .zero && p.across(sourceRows: 600).viewport.width == 758
          && p.down().origin == CGPoint(x: 21, y: 0),
          "off the view's left edge: the intermediate starts at the picture's first column, the second pass reads it from there")
} else { check(false, "edges: a plan") }
// Zoomed 2×: the layer is the part that shows, its drawable the pane's pixels, the picture at twice its size.
if let p = S.plan(bounds: pane, screenScale: 2, videoRect: CGRect(origin: .zero, size: pane), zoomScale: 2,
                  visible: CGRect(x: 100, y: 75, width: 200, height: 150)) {
    check(p.layerFrame == CGRect(x: 100, y: 75, width: 200, height: 150) && p.drawable == CGSize(width: 800, height: 600),
          "2×: the layer is the part that shows, as many pixels as the pane")
    check(p.picture == CGRect(x: -400, y: -300, width: 1600, height: 1200) && (p.x0, p.x1, p.y0, p.y1) == (0, 800, 0, 600),
          "2×: the picture at twice its size, reaching past the drawable")
    let a = p.across(sourceRows: 600), d = p.down()
    check(a.viewport.width == 800 && a.origin == CGPoint(x: -400, y: 0) && a.size.width == 1600,
          "2×: the first pass only over the columns that show")
    check(d.origin == CGPoint(x: 0, y: -300) && d.viewport == CGRect(x: 0, y: 0, width: 800, height: 600),
          "2×: the second pass from the intermediate's first column, down from the picture's top")
    check(S.Plan.sourceCentre(0, origin: a.origin.x, size: a.size.width, sourcePixels: 800) == 199.75,
          "2×: the first column samples a quarter source pixel inside the visible part's left edge, as twice the size does")
} else { check(false, "2×: a plan") }
// Zoomed 5×, the most: the drawable is still the pane's pixels, never 25 times them.
if let p = S.plan(bounds: pane, screenScale: 3, videoRect: CGRect(origin: .zero, size: pane), zoomScale: 5,
                  visible: CGRect(x: 160, y: 120, width: 80, height: 60)) {
    check(p.drawable == CGSize(width: 1200, height: 900), "5×: the drawable is the pane's pixels")
} else { check(false, "5×: a plan") }
// Zoomed into the letterbox's edge: the black above the picture stays black.
if let p = S.plan(bounds: pane, screenScale: 2, videoRect: fitted, zoomScale: 2, visible: CGRect(x: 0, y: 0, width: 200, height: 150)) {
    check(p.picture == CGRect(x: 0, y: 100, width: 1600, height: 1000) && (p.x0, p.x1, p.y0, p.y1) == (0, 800, 100, 600)
          && p.down().viewport == CGRect(x: 0, y: 100, width: 800, height: 500),
          "2× at the top edge: drawn from the picture's top, the letterbox above black")
} else { check(false, "letterbox: a plan") }
check(S.plan(bounds: .zero, screenScale: 2, videoRect: fitted, zoomScale: 1, visible: .zero) == nil
      && S.plan(bounds: pane, screenScale: 2, videoRect: .zero, zoomScale: 1, visible: CGRect(origin: .zero, size: pane)) == nil,
      "no view or no picture yet: no plan (nothing drawn)")
check(S.plan(bounds: pane, screenScale: 2, videoRect: fitted, zoomScale: 2, visible: CGRect(x: 0, y: 0, width: 200, height: 20)) == nil,
      "zoomed into the letterbox alone: no plan (black)")

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
